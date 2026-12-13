import 'package:sqflite/sqflite.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/sync/conflict_resolution_service.dart';
import '../../../../core/sync/sync_outbox_item.dart';
import '../../../../core/sync/sync_outbox_repository.dart';
import '../models/task_model.dart';

/// Transactional local-first SQLite operations for one-time tasks.
class TasksLocalDatasource {
  TasksLocalDatasource({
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

  Future<List<TaskModel>> getTasks(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'tasks',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      orderBy: 'priority DESC, created_at DESC',
    );
    return rows.map(TaskModel.fromMap).toList();
  }

  Future<void> insertOrReplaceTask(TaskModel task) async {
    final db = await _db;
    final row = task.toMap();
    if (task.syncPending == 0) {
      await db.insert(
        'tasks',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }

    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'tasks',
        where: 'id = ? AND user_id = ?',
        whereArgs: [task.id, task.userId],
        limit: 1,
      );
      final isNew = existingRows.isEmpty;
      final basePayload = isNew ? null : existingRows.first;

      await txn.insert(
        'tasks',
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _outbox.enqueueInTransaction(
        txn,
        userId: task.userId,
        entity: 'tasks',
        recordId: task.id,
        operationType: task.isDeleted == 1
            ? SyncOperationType.delete
            : (isNew ? SyncOperationType.create : SyncOperationType.update),
        payload: row,
        basePayload: basePayload,
        baseVersion: task.version,
      );
    });
    await DatabaseHelper.flushPersistence();
    DatabaseHelper.recordLocalSaveTimestamp();
  }

  Future<void> softDeleteTask(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'tasks',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final existing = TaskModel.fromMap(rows.single);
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
        'tasks',
        updatedRow,
        where: 'id = ? AND user_id = ?',
        whereArgs: [id, existing.userId],
      );
      await _outbox.enqueueInTransaction(
        txn,
        userId: existing.userId,
        entity: 'tasks',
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

  Future<void> markTaskSynced(TaskModel task) =>
      DatabaseHelper.markSnapshotSynced(
        'tasks',
        task.toMap(),
        (row) => TaskModel.fromMap(row).toMap(),
      );

  Future<ConflictResolutionOutcome> mergeRemoteTask(TaskModel task) =>
      _conflictResolver.mergeRemoteRecord(
        table: 'tasks',
        remoteRow: task.toMap(),
      );

  Future<List<TaskModel>> getPendingTasks({String? userId}) async {
    final db = await _db;
    final rows = await db.query(
      'tasks',
      where: userId != null
          ? 'sync_pending = 1 AND user_id = ?'
          : 'sync_pending = 1',
      whereArgs: userId != null ? [userId] : null,
    );
    return rows.map(TaskModel.fromMap).toList();
  }
}
