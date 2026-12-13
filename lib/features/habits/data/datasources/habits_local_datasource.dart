import 'package:sqflite/sqflite.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/sync/conflict_resolution_service.dart';
import '../../../../core/sync/sync_outbox_item.dart';
import '../../../../core/sync/sync_outbox_repository.dart';
import '../models/habit_model.dart';

/// Transactional local-first SQLite datasource for habits and completion logs.
class HabitsLocalDatasource {
  HabitsLocalDatasource({
    Future<Database> Function()? dbProvider,
    SyncOutboxRepository? outbox,
    ConflictResolutionService? conflictResolver,
  })  : _dbProvider = dbProvider ?? (() => DatabaseHelper.database),
        _outbox = outbox ?? SyncOutboxRepository(dbProvider: dbProvider),
        _conflictResolver = conflictResolver ??
            ConflictResolutionService(dbProvider: dbProvider);

  final Future<Database> Function() _dbProvider;
  final SyncOutboxRepository _outbox;
  final ConflictResolutionService _conflictResolver;

  Future<Database> get _db => _dbProvider();

  // ── Habits ─────────────────────────────────────────────────────────────────

  Future<List<HabitModel>> getHabits(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'habits',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      orderBy: 'created_at ASC',
    );
    return rows.map(HabitModel.fromMap).toList();
  }

  Future<void> insertOrReplaceHabit(HabitModel habit) async {
    final db = await _db;
    final row = habit.toMap();
    if (habit.syncPending == 0) {
      await db.insert(
        'habits',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }

    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'habits',
        where: 'id = ? AND user_id = ?',
        whereArgs: [habit.id, habit.userId],
        limit: 1,
      );
      final isNew = existingRows.isEmpty;
      final basePayload = isNew ? null : existingRows.first;

      await txn.insert(
        'habits',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _outbox.enqueueInTransaction(
        txn,
        userId: habit.userId,
        entity: 'habits',
        recordId: habit.id,
        operationType: habit.isDeleted == 1
            ? SyncOperationType.delete
            : (isNew ? SyncOperationType.create : SyncOperationType.update),
        payload: row,
        basePayload: basePayload,
        baseVersion: habit.version,
      );
    });
    await DatabaseHelper.flushPersistence();
    DatabaseHelper.recordLocalSaveTimestamp();
  }

  Future<void> softDeleteHabit(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'habits',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final existing = HabitModel.fromMap(rows.single);
      final nextVersion = existing.version + 1;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final updatedRow = {
        ...existing.toMap(),
        'is_deleted': 1,
        'deleted_at': nowIso,
        'sync_pending': 1,
        'updated_at': nowIso,
        'version': nextVersion,
      };
      await txn.update(
        'habits',
        updatedRow,
        where: 'id = ? AND user_id = ?',
        whereArgs: [id, existing.userId],
      );
      await _outbox.enqueueInTransaction(
        txn,
        userId: existing.userId,
        entity: 'habits',
        recordId: id,
        operationType: SyncOperationType.delete,
        payload: updatedRow,
        basePayload: existing.toMap(),
        baseVersion: nextVersion,
      );
    });
    await DatabaseHelper.flushPersistence();
    DatabaseHelper.recordLocalSaveTimestamp();
  }

  Future<void> markHabitSynced(HabitModel habit) =>
      DatabaseHelper.markSnapshotSynced(
        'habits',
        habit.toMap(),
        (row) => HabitModel.fromMap(row).toMap(),
      );

  Future<ConflictResolutionOutcome> mergeRemoteHabit(HabitModel habit) =>
      _conflictResolver.mergeRemoteRecord(
        table: 'habits',
        remoteRow: habit.toMap(),
      );

  Future<List<HabitModel>> getPendingHabits({String? userId}) async {
    final db = await _db;
    final rows = await db.query(
      'habits',
      where: userId != null
          ? 'sync_pending = 1 AND user_id = ?'
          : 'sync_pending = 1',
      whereArgs: userId != null ? [userId] : null,
    );
    return rows.map(HabitModel.fromMap).toList();
  }

  // ── Habit Logs ─────────────────────────────────────────────────────────────

  Future<List<HabitLogModel>> getLogs(
    String habitId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await _db;
    String where = 'habit_id = ? AND is_deleted = 0';
    final args = <dynamic>[habitId];
    if (from != null) {
      where += ' AND completed_at >= ?';
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where += ' AND completed_at <= ?';
      args.add(to.toIso8601String());
    }
    final rows = await db.query(
      'habit_logs',
      where: where,
      whereArgs: args,
      orderBy: 'completed_at DESC',
    );
    return rows.map(HabitLogModel.fromMap).toList();
  }

  Future<List<HabitLogModel>> getLogsForUser(
    String userId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final db = await _db;
    String where = 'user_id = ? AND is_deleted = 0';
    final args = <dynamic>[userId];
    if (from != null) {
      where += ' AND completed_at >= ?';
      args.add(from.toIso8601String());
    }
    if (to != null) {
      where += ' AND completed_at <= ?';
      args.add(to.toIso8601String());
    }
    final rows = await db.query(
      'habit_logs',
      where: where,
      whereArgs: args,
      orderBy: 'completed_at DESC',
    );
    return rows.map(HabitLogModel.fromMap).toList();
  }

  Future<void> insertOrReplaceLog(HabitLogModel log) async {
    final db = await _db;
    final row = log.toMap();
    if (log.syncPending == 0) {
      await db.insert(
        'habit_logs',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }

    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'habit_logs',
        where: 'id = ? AND user_id = ?',
        whereArgs: [log.id, log.userId],
        limit: 1,
      );
      final isNew = existingRows.isEmpty;
      final basePayload = isNew ? null : existingRows.first;

      await txn.insert(
        'habit_logs',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _outbox.enqueueInTransaction(
        txn,
        userId: log.userId,
        entity: 'habit_logs',
        recordId: log.id,
        operationType: log.isDeleted == 1
            ? SyncOperationType.delete
            : (isNew ? SyncOperationType.create : SyncOperationType.update),
        payload: row,
        basePayload: basePayload,
        baseVersion: log.version,
      );
    });
    await DatabaseHelper.flushPersistence();
    DatabaseHelper.recordLocalSaveTimestamp();
  }

  Future<void> softDeleteLog(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'habit_logs',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final existing = HabitLogModel.fromMap(rows.single);
      final nextVersion = existing.version + 1;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final updatedRow = {
        ...existing.toMap(),
        'is_deleted': 1,
        'deleted_at': nowIso,
        'sync_pending': 1,
        'updated_at': nowIso,
        'version': nextVersion,
      };
      await txn.update(
        'habit_logs',
        updatedRow,
        where: 'id = ? AND user_id = ?',
        whereArgs: [id, existing.userId],
      );
      await _outbox.enqueueInTransaction(
        txn,
        userId: existing.userId,
        entity: 'habit_logs',
        recordId: id,
        operationType: SyncOperationType.delete,
        payload: updatedRow,
        basePayload: existing.toMap(),
        baseVersion: nextVersion,
      );
    });
    await DatabaseHelper.flushPersistence();
    DatabaseHelper.recordLocalSaveTimestamp();
  }

  Future<void> markLogSynced(HabitLogModel log) =>
      DatabaseHelper.markSnapshotSynced(
        'habit_logs',
        log.toMap(),
        (row) => HabitLogModel.fromMap(row).toMap(),
      );

  Future<ConflictResolutionOutcome> mergeRemoteLog(HabitLogModel log) =>
      _conflictResolver.mergeRemoteRecord(
        table: 'habit_logs',
        remoteRow: log.toMap(),
      );

  Future<List<HabitLogModel>> getPendingLogs({String? userId}) async {
    final db = await _db;
    final rows = await db.query(
      'habit_logs',
      where: userId != null
          ? 'sync_pending = 1 AND user_id = ?'
          : 'sync_pending = 1',
      whereArgs: userId != null ? [userId] : null,
    );
    return rows.map(HabitLogModel.fromMap).toList();
  }
}
