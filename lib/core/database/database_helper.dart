import 'dart:async';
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
  static const int _dbVersion = 5;
  static const Uuid _uuid = Uuid();

  static Database? _db;
  static Future<Database>? _initFuture;
  static DatabaseFactory? _activeFactory;
  static String? _activeDbPath;
  static String? _lastInitError;
  static DateTime? _lastLocalSaveAt;
  static bool _isTesting = false;

  /// Whether the database has been initialized and is currently open.
  static bool get isInitialized => _db != null;

  /// Active database path or web database identifier.
  static String get activeDatabasePath => _activeDbPath ?? _dbName;

  /// Timestamp of the last confirmed local write.
  static DateTime? get lastLocalSaveAt => _lastLocalSaveAt;

  /// Error recorded if local persistent storage failed to initialize.
  static String? get lastInitError => _lastInitError;

  /// Human-readable storage backend name for diagnostics.
  static String get storageBackendLabel {
    if (_isTesting) return 'SQLite FFI (Automated Test)';
    if (kIsWeb) return 'IndexedDB via sqflite_common_ffi_web (WASM)';
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return 'SQLite FFI (${Platform.operatingSystem})';
    }
    return 'Native SQLite (${Platform.operatingSystem})';
  }

  /// Whether persistent storage initialized without falling back to memory.
  static bool get isPersistentStorageAvailable =>
      _db != null && _lastInitError == null && !_isTesting;

  static void recordLocalSaveTimestamp() {
    _lastLocalSaveAt = DateTime.now().toUtc();
  }

  /// Returns the singleton database, initialising it safely on first call.
  static Future<Database> get database async {
    if (_db != null) return _db!;
    _initFuture ??= _init().whenComplete(() {
      _initFuture = null;
    });
    _db = await _initFuture!;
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
    _isTesting = true;
    _lastInitError = null;
    _activeFactory = factory;
    _activeDbPath = dbPath;
    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: _onConfigure,
        onCreate: onCreateOverride ?? _onCreate,
        onUpgrade: onUpgradeOverride ?? _onUpgrade,
      ),
    );
    return _db!;
  }

  /// Re-opens an existing database file with the current schema version (used to
  /// verify v1/v2 -> v5 non-destructive migrations in tests).
  static Future<Database> reopenWithFactory(
    DatabaseFactory factory,
    String dbPath,
  ) async {
    await close();
    _isTesting = true;
    _lastInitError = null;
    _activeFactory = factory;
    _activeDbPath = dbPath;
    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _db!;
  }

  // ---------------------------------------------------------------------------
  // Initialisation
  // ---------------------------------------------------------------------------

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<Database> _init() async {
    try {
      _isTesting = false;
      final factory = _databaseFactory;
      _activeFactory = factory;
      if (kIsWeb) {
        // Ensure global sqflite callers also resolve through the persistent WASM factory.
        databaseFactory = factory;
        _activeDbPath = _dbName;
      } else {
        _activeDbPath = path.join(await factory.getDatabasesPath(), _dbName);
      }

      final db = await factory.openDatabase(
        _activeDbPath!,
        options: OpenDatabaseOptions(
          version: _dbVersion,
          onConfigure: _onConfigure,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
      _lastInitError = null;
      return db;
    } catch (e) {
      _lastInitError = e.toString();
      rethrow;
    }
  }

  /// Ensures buffered IndexedDB writes on Flutter Web are flushed before
  /// reporting save success or refreshing the page.
  static Future<void> flushPersistence() async {
    if (!kIsWeb || _isTesting) return;
    final factory = _activeFactory;
    final dbPath = _activeDbPath;
    if (factory == null || dbPath == null) return;
    try {
      await factory.readDatabaseBytes(dbPath);
    } catch (e) {
      _lastInitError = 'Web IndexedDB flush failed: $e';
      rethrow;
    }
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
        id              TEXT PRIMARY KEY,
        user_id         TEXT NOT NULL,
        name            TEXT NOT NULL,
        description     TEXT,
        color           INTEGER DEFAULT 4284717203,
        icon            TEXT    DEFAULT 'check_circle',
        frequency       TEXT    DEFAULT 'daily',
        target_count    INTEGER DEFAULT 1,
        created_at      TEXT NOT NULL,
        updated_at      TEXT NOT NULL,
        deleted_at      TEXT,
        last_synced_at  TEXT,
        server_revision INTEGER NOT NULL DEFAULT 0,
        is_deleted      INTEGER DEFAULT 0,
        sync_pending    INTEGER DEFAULT 1,
        version         INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // habit_logs --------------------------------------------------------------
    batch.execute('''
      CREATE TABLE habit_logs (
        id              TEXT PRIMARY KEY,
        habit_id        TEXT NOT NULL,
        user_id         TEXT NOT NULL,
        completed_at    TEXT NOT NULL,
        note            TEXT,
        updated_at      TEXT NOT NULL,
        deleted_at      TEXT,
        last_synced_at  TEXT,
        server_revision INTEGER NOT NULL DEFAULT 0,
        is_deleted      INTEGER DEFAULT 0,
        sync_pending    INTEGER DEFAULT 1,
        version         INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (habit_id) REFERENCES habits(id)
      )
    ''');

    // tasks -------------------------------------------------------------------
    batch.execute('''
      CREATE TABLE tasks (
        id              TEXT PRIMARY KEY,
        user_id         TEXT NOT NULL,
        title           TEXT NOT NULL,
        description     TEXT,
        priority        INTEGER DEFAULT 2,
        due_on          TEXT,
        completed_at    TEXT,
        status          TEXT    DEFAULT 'pending',
        created_at      TEXT NOT NULL,
        updated_at      TEXT NOT NULL,
        deleted_at      TEXT,
        last_synced_at  TEXT,
        server_revision INTEGER NOT NULL DEFAULT 0,
        is_deleted      INTEGER DEFAULT 0,
        sync_pending    INTEGER DEFAULT 1,
        version         INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // Indices -----------------------------------------------------------------
    batch.execute('CREATE INDEX idx_habits_user ON habits(user_id)');
    batch.execute('CREATE INDEX idx_habits_sync ON habits(sync_pending)');
    batch.execute('CREATE INDEX idx_logs_habit ON habit_logs(habit_id)');
    batch.execute('CREATE INDEX idx_logs_user ON habit_logs(user_id)');
    batch.execute('CREATE INDEX idx_logs_sync ON habit_logs(sync_pending)');
    batch.execute(
        'CREATE UNIQUE INDEX idx_logs_unique_occurrence '
        'ON habit_logs(user_id, habit_id, completed_at) WHERE is_deleted = 0');
    batch.execute(
        'CREATE INDEX idx_tasks_user_status ON tasks(user_id, status, due_on)');
    batch.execute('CREATE INDEX idx_tasks_sync ON tasks(sync_pending)');

    await batch.commit();
    await _createSyncInfrastructure(db);
    await _createProfileAndPreferencesTables(db);
  }

  static Future<void> _createProfileAndPreferencesTables(
      DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_profiles (
        id                          TEXT PRIMARY KEY,
        user_id                     TEXT NOT NULL UNIQUE,
        email                       TEXT NOT NULL DEFAULT '',
        full_name                   TEXT,
        display_name                TEXT,
        username                    TEXT,
        bio                         TEXT,
        date_of_birth               TEXT,
        gender                      TEXT,
        phone_number                TEXT,
        country                     TEXT,
        motivation_statement        TEXT,
        avatar_path                 TEXT,
        local_avatar_path           TEXT,
        local_avatar_bytes          TEXT,
        avatar_upload_status        TEXT NOT NULL DEFAULT 'none',
        avatar_updated_at           TEXT,
        previous_remote_avatar_path TEXT,
        is_profile_private          INTEGER NOT NULL DEFAULT 1,
        account_created_at          TEXT,
        created_at                  TEXT NOT NULL,
        updated_at                  TEXT NOT NULL,
        is_deleted                  INTEGER NOT NULL DEFAULT 0,
        sync_pending                INTEGER NOT NULL DEFAULT 1,
        version                     INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_preferences (
        id                             TEXT PRIMARY KEY,
        user_id                        TEXT NOT NULL UNIQUE,
        theme_mode                     TEXT NOT NULL DEFAULT 'dark',
        accent_color_key               TEXT NOT NULL DEFAULT 'indigo',
        language_code                  TEXT NOT NULL DEFAULT 'en',
        week_start                     INTEGER NOT NULL DEFAULT 1,
        use_24_hour_format             INTEGER NOT NULL DEFAULT 0,
        date_format                    TEXT NOT NULL DEFAULT 'MMM d, y',
        time_zone                      TEXT NOT NULL DEFAULT 'UTC',
        default_reminder_time          TEXT NOT NULL DEFAULT '09:00',
        daily_reset_hour               INTEGER NOT NULL DEFAULT 0,
        weekly_target_mode             TEXT NOT NULL DEFAULT 'calendar',
        monthly_target_mode            TEXT NOT NULL DEFAULT 'calendar',
        default_dashboard_view         TEXT NOT NULL DEFAULT 'today',
        habit_sort_order               TEXT NOT NULL DEFAULT 'created_asc',
        show_streaks                   INTEGER NOT NULL DEFAULT 1,
        show_progress_percent          INTEGER NOT NULL DEFAULT 1,
        notifications_enabled          INTEGER NOT NULL DEFAULT 0,
        daily_habit_reminders          INTEGER NOT NULL DEFAULT 1,
        weekly_progress_reminders      INTEGER NOT NULL DEFAULT 1,
        monthly_progress_summaries     INTEGER NOT NULL DEFAULT 0,
        incomplete_habit_reminders     INTEGER NOT NULL DEFAULT 1,
        streak_reminders               INTEGER NOT NULL DEFAULT 1,
        goal_achievement_notifications INTEGER NOT NULL DEFAULT 1,
        quiet_hours_enabled            INTEGER NOT NULL DEFAULT 0,
        quiet_hours_start              TEXT NOT NULL DEFAULT '22:00',
        quiet_hours_end                TEXT NOT NULL DEFAULT '07:00',
        notification_sound             INTEGER NOT NULL DEFAULT 1,
        notification_vibration         INTEGER NOT NULL DEFAULT 1,
        auto_sync_enabled              INTEGER NOT NULL DEFAULT 1,
        wifi_only_sync                 INTEGER NOT NULL DEFAULT 0,
        app_lock_enabled               INTEGER NOT NULL DEFAULT 0,
        biometrics_enabled             INTEGER NOT NULL DEFAULT 0,
        created_at                     TEXT NOT NULL,
        updated_at                     TEXT NOT NULL,
        is_deleted                     INTEGER NOT NULL DEFAULT 0,
        sync_pending                   INTEGER NOT NULL DEFAULT 1,
        version                        INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  static Future<void> _createSyncInfrastructure(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        operation_id      TEXT PRIMARY KEY,
        record_id         TEXT NOT NULL,
        user_id           TEXT NOT NULL,
        entity            TEXT NOT NULL,
        operation_type    TEXT NOT NULL,
        payload           TEXT NOT NULL,
        base_payload      TEXT,
        base_version      INTEGER NOT NULL DEFAULT 1,
        created_at        TEXT NOT NULL,
        updated_at        TEXT NOT NULL,
        last_attempted_at TEXT,
        status            TEXT NOT NULL DEFAULT 'pending',
        retry_count       INTEGER NOT NULL DEFAULT 0,
        last_error        TEXT,
        next_retry_at     TEXT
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
        user_id         TEXT PRIMARY KEY,
        cursor_at       TEXT NOT NULL,
        cursor_revision INTEGER NOT NULL DEFAULT 0,
        updated_at      TEXT NOT NULL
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

    if (oldVersion < 4) {
      await _createProfileAndPreferencesTables(db);
    }

    if (oldVersion < 5) {
      await db.transaction((txn) async {
        for (final table in const ['habits', 'habit_logs', 'tasks']) {
          await _addColumnIfMissing(
            txn,
            table: table,
            column: 'deleted_at',
            definition: 'TEXT',
          );
          await _addColumnIfMissing(
            txn,
            table: table,
            column: 'last_synced_at',
            definition: 'TEXT',
          );
          await _addColumnIfMissing(
            txn,
            table: table,
            column: 'server_revision',
            definition: 'INTEGER NOT NULL DEFAULT 0',
          );
        }
        await _addColumnIfMissing(
          txn,
          table: 'user_preferences',
          column: 'wifi_only_sync',
          definition: 'INTEGER NOT NULL DEFAULT 0',
        );
        await _addColumnIfMissing(
          txn,
          table: 'sync_outbox',
          column: 'base_payload',
          definition: 'TEXT',
        );
        await _addColumnIfMissing(
          txn,
          table: 'sync_outbox',
          column: 'last_attempted_at',
          definition: 'TEXT',
        );
        await _addColumnIfMissing(
          txn,
          table: 'sync_cursors',
          column: 'cursor_revision',
          definition: 'INTEGER NOT NULL DEFAULT 0',
        );
        await txn.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_logs_unique_occurrence '
          'ON habit_logs(user_id, habit_id, completed_at) WHERE is_deleted = 0',
        );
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

  /// Deletes all locally stored records belonging to [userId] exclusively
  /// during permanent account deletion. Never call on normal sign-out.
  static Future<void> deleteLocalUserData(String userId) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in const [
        'habit_logs',
        'habits',
        'tasks',
        'user_profiles',
        'user_preferences',
        'sync_outbox',
        'sync_cursors',
        'sync_conflicts',
      ]) {
        await txn.delete(table, where: 'user_id = ?', whereArgs: [userId]);
      }
    });
  }

  /// Returns summarized local SQLite record counts and queue health for [userId].
  static Future<LocalStorageStats> getLocalStorageStats(String userId) async {
    final db = await database;
    Future<int> countWhere(String table, String where) async {
      final rows = await db.rawQuery(
        'SELECT COUNT(*) AS cnt FROM $table WHERE $where',
        [userId],
      );
      return (rows.first['cnt'] as num?)?.toInt() ?? 0;
    }

    final habitsCount = await countWhere('habits', 'user_id = ? AND is_deleted = 0');
    final logsCount =
        await countWhere('habit_logs', 'user_id = ? AND is_deleted = 0');
    final tasksCount = await countWhere('tasks', 'user_id = ? AND is_deleted = 0');
    final profilesCount =
        await countWhere('user_profiles', 'user_id = ? AND is_deleted = 0');
    final preferencesCount =
        await countWhere('user_preferences', 'user_id = ? AND is_deleted = 0');

    final outboxPendingRows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM sync_outbox WHERE user_id = ? AND status IN ('pending', 'syncing', 'auth_required')",
      [userId],
    );
    final pendingOutboxCount =
        (outboxPendingRows.first['cnt'] as num?)?.toInt() ?? 0;

    final outboxFailedRows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM sync_outbox WHERE user_id = ? AND status = 'failed'",
      [userId],
    );
    final failedOutboxCount =
        (outboxFailedRows.first['cnt'] as num?)?.toInt() ?? 0;

    final nextRetryRows = await db.query(
      'sync_outbox',
      columns: ['next_retry_at'],
      where: "user_id = ? AND status = 'pending' AND next_retry_at IS NOT NULL",
      whereArgs: [userId],
      orderBy: 'next_retry_at ASC',
      limit: 1,
    );
    final nextRetryRaw = nextRetryRows.isNotEmpty
        ? nextRetryRows.first['next_retry_at'] as String?
        : null;

    final lastErrRows = await db.query(
      'sync_outbox',
      columns: ['last_error'],
      where: 'user_id = ? AND last_error IS NOT NULL',
      whereArgs: [userId],
      orderBy: 'updated_at DESC',
      limit: 1,
    );
    final lastError = lastErrRows.isNotEmpty
        ? lastErrRows.first['last_error'] as String?
        : null;

    return LocalStorageStats(
      habitsCount: habitsCount,
      logsCount: logsCount,
      tasksCount: tasksCount,
      profilesCount: profilesCount,
      preferencesCount: preferencesCount,
      pendingOutboxCount: pendingOutboxCount,
      failedOutboxCount: failedOutboxCount,
      nextScheduledRetryAt:
          nextRetryRaw != null ? DateTime.tryParse(nextRetryRaw) : null,
      lastOutboxError: lastError,
    );
  }

  /// Non-destructive verification reading SQLite integrity & persistent storage.
  static Future<DatabaseVerificationResult> verifyDatabase() async {
    final checkedAt = DateTime.now().toUtc();
    try {
      final db = await database;
      await flushPersistence();
      final pragmaRows = await db.rawQuery('PRAGMA integrity_check');
      final integrityMsg = pragmaRows.isNotEmpty
          ? (pragmaRows.first.values.first?.toString() ?? 'ok')
          : 'ok';
      final ok = integrityMsg.toLowerCase() == 'ok';
      bool fileExists = true;
      if (_activeFactory != null &&
          _activeDbPath != null &&
          _activeDbPath != inMemoryDatabasePath) {
        fileExists = await _activeFactory!.databaseExists(_activeDbPath!);
      }
      return DatabaseVerificationResult(
        isHealthy: ok && fileExists,
        isInitialized: _db != null,
        isPersistent: _activeDbPath != inMemoryDatabasePath &&
            _lastInitError == null &&
            fileExists,
        backend: storageBackendLabel,
        databasePath: activeDatabasePath,
        integrityResult: integrityMsg,
        checkedAt: checkedAt,
      );
    } catch (e) {
      return DatabaseVerificationResult(
        isHealthy: false,
        isInitialized: _db != null,
        isPersistent: false,
        backend: storageBackendLabel,
        databasePath: activeDatabasePath,
        integrityResult: 'error',
        errorMessage: e.toString(),
        checkedAt: checkedAt,
      );
    }
  }

  /// Closes the database — call during app teardown if needed.
  static Future<void> close() async {
    await _db?.close();
    _db = null;
    _initFuture = null;
  }
}

/// Summary of locally persisted SQLite records and queue status for a single user.
class LocalStorageStats {
  const LocalStorageStats({
    this.habitsCount = 0,
    this.logsCount = 0,
    this.tasksCount = 0,
    this.profilesCount = 0,
    this.preferencesCount = 0,
    this.pendingOutboxCount = 0,
    this.failedOutboxCount = 0,
    this.nextScheduledRetryAt,
    this.lastOutboxError,
  });

  final int habitsCount;
  final int logsCount;
  final int tasksCount;
  final int profilesCount;
  final int preferencesCount;
  final int pendingOutboxCount;
  final int failedOutboxCount;
  final DateTime? nextScheduledRetryAt;
  final String? lastOutboxError;

  int get totalRecords =>
      habitsCount + logsCount + tasksCount + profilesCount + preferencesCount;
}

/// Non-destructive local SQLite health verification result.
class DatabaseVerificationResult {
  const DatabaseVerificationResult({
    required this.isHealthy,
    required this.isInitialized,
    required this.isPersistent,
    required this.backend,
    required this.databasePath,
    required this.integrityResult,
    required this.checkedAt,
    this.errorMessage,
  });

  final bool isHealthy;
  final bool isInitialized;
  final bool isPersistent;
  final String backend;
  final String databasePath;
  final String integrityResult;
  final DateTime checkedAt;
  final String? errorMessage;
}
