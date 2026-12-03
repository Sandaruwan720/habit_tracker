import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWeb;
import 'package:uuid/uuid.dart';

/// Manages the local SQLite database lifecycle, migrations, and transactional helpers.
class DatabaseHelper {
  DatabaseHelper._();

  static const String _dbName = 'habit_flow.db';
  static const int _dbVersion = 3;
  static const Uuid _uuid = Uuid();

  static Database? _db;

  /// Returns the singleton database, initialising it on first call.
  static Future<Database> get database async {
    _db ??= await _init();
    return _db!;
  }

  /// Injects an isolated database instance (e.g., in-memory `sqflite_common_ffi`)
  /// for automated offline/sync tests.
  static Future<Database> openForTesting({
    required DatabaseFactory factory,
    String dbPath = inMemoryDatabasePath,
    int version = _dbVersion,
    OnDatabaseCreateFn? onCreateOverride,
    OnDatabaseVersionChangeFn? onUpgradeOverride,
  }) async {
    await close();
    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onCreate: onCreateOverride ?? _onCreate,
        onUpgrade: onUpgradeOverride ?? _onUpgrade,
      ),
    );
    return _db!;
  }

  /// Re-opens an existing database file with the current schema version (used to
  /// verify v1/v2 -> v3 non-destructive migrations in tests).
  static Future<Database> reopenWithFactory(
    DatabaseFactory factory,
    String dbPath,
  ) async {
    await close();
    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _db!;
  }

  // ---------------------------------------------------------------------------
  // Initialisation
  // ---------------------------------------------------------------------------

  static Future<Database> _init() async {
    final factory = _databaseFactory;
    final databasePath = path.join(await factory.getDatabasesPath(), _dbName);
    return factory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  static DatabaseFactory get _databaseFactory {
    if (kIsWeb) {
      return databaseFactoryFfiWeb;
    }

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      return databaseFactoryFfi;
    }

    return databaseFactory;
  }

  // ---------------------------------------------------------------------------
  // Schema
  // ---------------------------------------------------------------------------

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    // habits ------------------------------------------------------------------
    batch.execute('''
      CREATE TABLE habits (
        id            TEXT PRIMARY KEY,
        user_id       TEXT NOT NULL,
        name          TEXT NOT NULL,
        description   TEXT,
        color         INTEGER DEFAULT 4284717203,
        icon          TEXT    DEFAULT 'check_circle',
        frequency     TEXT    DEFAULT 'daily',
        target_count  INTEGER DEFAULT 1,
        created_at    TEXT NOT NULL,
        updated_at    TEXT NOT NULL,
        is_deleted    INTEGER DEFAULT 0,
        sync_pending  INTEGER DEFAULT 1,
        version       INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // habit_logs --------------------------------------------------------------
    batch.execute('''
      CREATE TABLE habit_logs (
        id            TEXT PRIMARY KEY,
        habit_id      TEXT NOT NULL,
        user_id       TEXT NOT NULL,
        completed_at  TEXT NOT NULL,
        note          TEXT,
        updated_at    TEXT NOT NULL,
        is_deleted    INTEGER DEFAULT 0,
        sync_pending  INTEGER DEFAULT 1,
        version       INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (habit_id) REFERENCES habits(id)
      )
    ''');

    // tasks -------------------------------------------------------------------
    batch.execute('''
      CREATE TABLE tasks (
        id            TEXT PRIMARY KEY,
        user_id       TEXT NOT NULL,
        title         TEXT NOT NULL,
        description   TEXT,
        priority      INTEGER DEFAULT 2,
        due_on        TEXT,
        completed_at  TEXT,
        status        TEXT    DEFAULT 'pending',
        created_at    TEXT NOT NULL,
        updated_at    TEXT NOT NULL,
        is_deleted    INTEGER DEFAULT 0,
        sync_pending  INTEGER DEFAULT 1,
        version       INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // Indices -----------------------------------------------------------------
    batch.execute('CREATE INDEX idx_habits_user ON habits(user_id)');
    batch.execute('CREATE INDEX idx_habits_sync ON habits(sync_pending)');
    batch.execute('CREATE INDEX idx_logs_habit ON habit_logs(habit_id)');
    batch.execute('CREATE INDEX idx_logs_user ON habit_logs(user_id)');
    batch.execute('CREATE INDEX idx_logs_sync ON habit_logs(sync_pending)');
    batch.execute(
        'CREATE INDEX idx_tasks_user_status ON tasks(user_id, status, due_on)');
    batch.execute('CREATE INDEX idx_tasks_sync ON tasks(sync_pending)');

    await batch.commit();
    await _createSyncInfrastructure(db);
  }

  static Future<void> _createSyncInfrastructure(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        operation_id   TEXT PRIMARY KEY,
        record_id      TEXT NOT NULL,
        user_id        TEXT NOT NULL,
        entity         TEXT NOT NULL,
        operation_type TEXT NOT NULL,
        payload        TEXT NOT NULL,
        base_version   INTEGER NOT NULL DEFAULT 1,
        created_at     TEXT NOT NULL,
        updated_at     TEXT NOT NULL,
        status         TEXT NOT NULL DEFAULT 'pending',
        retry_count    INTEGER NOT NULL DEFAULT 0,
        last_error     TEXT,
        next_retry_at  TEXT
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_outbox_due '
      'ON sync_outbox(user_id, status, next_retry_at, created_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_outbox_record '
      'ON sync_outbox(user_id, entity, record_id, status)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_cursors (
        user_id    TEXT PRIMARY KEY,
        cursor_at  TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_conflicts (
        id             TEXT PRIMARY KEY,
        user_id        TEXT NOT NULL,
        entity         TEXT NOT NULL,
        record_id      TEXT NOT NULL,
        local_payload  TEXT NOT NULL,
        remote_payload TEXT NOT NULL,
        resolution     TEXT NOT NULL,
        detected_at    TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_conflicts_user '
      'ON sync_conflicts(user_id, detected_at)',
    );
  }

  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS tasks (
          id            TEXT PRIMARY KEY,
          user_id       TEXT NOT NULL,
          title         TEXT NOT NULL,
          description   TEXT,
          priority      INTEGER DEFAULT 2,
          due_on        TEXT,
          completed_at  TEXT,
          status        TEXT    DEFAULT 'pending',
          created_at    TEXT NOT NULL,
          updated_at    TEXT NOT NULL,
          is_deleted    INTEGER DEFAULT 0,
          sync_pending  INTEGER DEFAULT 1
        )
      ''');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_tasks_user_status ON tasks(user_id, status, due_on)');
      await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_tasks_sync ON tasks(sync_pending)');
    }

    if (oldVersion < 3) {
      await db.transaction((txn) async {
        await _addColumnIfMissing(
          txn,
          table: 'habits',
          column: 'version',
          definition: 'INTEGER NOT NULL DEFAULT 1',
        );
        await _addColumnIfMissing(
          txn,
          table: 'habit_logs',
          column: 'version',
          definition: 'INTEGER NOT NULL DEFAULT 1',
        );
        await _addColumnIfMissing(
          txn,
          table: 'tasks',
          column: 'version',
          definition: 'INTEGER NOT NULL DEFAULT 1',
        );
        await txn.execute(
            'CREATE INDEX IF NOT EXISTS idx_logs_user ON habit_logs(user_id)');

        await _createSyncInfrastructure(txn);

        // Non-destructively backfill any pending v1/v2 records into sync_outbox.
        for (final entity in const ['habits', 'habit_logs', 'tasks']) {
          final pendingRows = await txn.query(
            entity,
            where: 'sync_pending = 1',
          );
          for (final row in pendingRows) {
            final recordId = row['id'] as String;
            final userId = row['user_id'] as String;
            final existing = await txn.query(
              'sync_outbox',
              columns: ['operation_id'],
              where: 'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?, ?)',
              whereArgs: [userId, entity, recordId, 'pending', 'syncing', 'failed'],
            );
            if (existing.isNotEmpty) continue;
            final now = DateTime.now().toUtc().toIso8601String();
            final isDeleted = ((row['is_deleted'] as num?)?.toInt() ?? 0) == 1;
            final version = (row['version'] as num?)?.toInt() ?? 1;
            await txn.insert('sync_outbox', {
              'operation_id': _uuid.v4(),
              'record_id': recordId,
              'user_id': userId,
              'entity': entity,
              'operation_type': isDeleted ? 'delete' : 'upsert',
              'payload': jsonEncode(row),
              'base_version': version,
              'created_at': (row['updated_at'] as String?) ?? now,
              'updated_at': now,
              'status': 'pending',
              'retry_count': 0,
              'last_error': null,
              'next_retry_at': null,
            });
          }
        }
      });
    }
  }

  static Future<void> _addColumnIfMissing(
    DatabaseExecutor db, {
    required String table,
    required String column,
    required String definition,
  }) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final exists = cols.any((c) => c['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  // A push can finish after another edit has been saved. Acknowledge only the
  // exact snapshot sent to Supabase, even if both edits share a timestamp.
  static Future<void> markSnapshotSynced(
    String table,
    Map<String, Object?> snapshot,
    Map<String, Object?> Function(Map<String, Object?> row) normalize,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      await markSnapshotSyncedInTxn(txn, table, snapshot, normalize);
    });
  }

  static Future<void> markSnapshotSyncedInTxn(
    Transaction txn,
    String table,
    Map<String, Object?> snapshot,
    Map<String, Object?> Function(Map<String, Object?> row) normalize,
  ) async {
    final rows = await txn.query(
      table,
      where: 'id = ? AND user_id = ? AND sync_pending = 1',
      whereArgs: [snapshot['id'], snapshot['user_id']],
    );
    if (rows.isEmpty || !mapEquals(snapshot, normalize(rows.single))) return;
    await txn.update(
      table,
      {'sync_pending': 0},
      where: 'id = ? AND user_id = ?',
      whereArgs: [snapshot['id'], snapshot['user_id']],
    );
  }

  static Future<void> mergeRemoteRow(
    String table,
    Map<String, Object?> row,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        table,
        columns: ['user_id', 'sync_pending'],
        where: 'id = ?',
        whereArgs: [row['id']],
      );
      if (rows.isEmpty) {
        await txn.insert(table, row);
      } else if (rows.single['sync_pending'] == 0 &&
          rows.single['user_id'] == row['user_id']) {
        await txn.update(
          table,
          row,
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    });
  }

  /// Closes the database — call during app teardown if needed.
  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
