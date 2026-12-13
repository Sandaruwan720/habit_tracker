import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import 'sync_outbox_item.dart';

/// Persistent transactional outbox & per-owner sync cursor repository.
class SyncOutboxRepository {
  SyncOutboxRepository({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => DatabaseHelper.database);

  final Future<Database> Function() _dbProvider;
  static const _uuid = Uuid();

  Future<Database> get _db => _dbProvider();

  static int _entityOrder(String entity) {
    switch (entity) {
      case 'user_profiles':
        return 0;
      case 'user_preferences':
        return 1;
      case 'habits':
        return 2;
      case 'tasks':
        return 3;
      case 'habit_logs':
        return 4;
      default:
        return 5;
    }
  }

  /// Enqueues or coalesces an operation inside the same SQLite transaction as
  /// the domain write so local data and sync tasks are strictly atomic.
  Future<void> enqueueInTransaction(
    Transaction txn, {
    required String userId,
    required String entity,
    required String recordId,
    required SyncOperationType operationType,
    required Map<String, Object?> payload,
    Map<String, Object?>? basePayload,
    required int baseVersion,
    DateTime? now,
  }) async {
    final ts = (now ?? DateTime.now()).toUtc().toIso8601String();
    final existingPending = await txn.query(
      'sync_outbox',
      where: 'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?)',
      whereArgs: [
        userId,
        entity,
        recordId,
        SyncQueueStatus.pending.value,
        SyncQueueStatus.authRequired.value,
      ],
      orderBy: 'created_at DESC',
      limit: 1,
    );

    if (existingPending.isNotEmpty) {
      final prev = existingPending.first;
      final opId = prev['operation_id'] as String;
      final prevOp =
          SyncOperationType.fromString(prev['operation_type'] as String);

      // Coalescing CREATE -> DELETE before first upload: cancel cleanly.
      if (prevOp == SyncOperationType.create &&
          operationType == SyncOperationType.delete) {
        await txn.delete(
          'sync_outbox',
          where: 'operation_id = ?',
          whereArgs: [opId],
        );
        return;
      }

      // Coalescing CREATE -> UPDATE retains CREATE semantics for the server.
      final effectiveOp = (prevOp == SyncOperationType.create &&
              (operationType == SyncOperationType.update ||
                  operationType == SyncOperationType.upsert))
          ? SyncOperationType.create
          : operationType;

      // Preserve the earliest clean base_payload snapshot across repeated updates.
      final existingBase = prev['base_payload'] as String?;
      final resolvedBase = existingBase ??
          (basePayload != null ? jsonEncode(basePayload) : null);

      await txn.update(
        'sync_outbox',
        {
          'operation_type': effectiveOp.value,
          'payload': jsonEncode(payload),
          'base_payload': resolvedBase,
          'base_version': baseVersion,
          'status': SyncQueueStatus.pending.value,
          'updated_at': ts,
          'next_retry_at': null,
          'last_error': null,
        },
        where: 'operation_id = ?',
        whereArgs: [opId],
      );
      return;
    }

    await txn.insert('sync_outbox', {
      'operation_id': _uuid.v4(),
      'record_id': recordId,
      'user_id': userId,
      'entity': entity,
      'operation_type': operationType.value,
      'payload': jsonEncode(payload),
      'base_payload': basePayload != null ? jsonEncode(basePayload) : null,
      'base_version': baseVersion,
      'created_at': ts,
      'updated_at': ts,
      'last_attempted_at': null,
      'status': SyncQueueStatus.pending.value,
      'retry_count': 0,
      'last_error': null,
      'next_retry_at': null,
    });
  }

  /// Recovers any tasks stuck in `syncing` after an unexpected app termination.
  Future<void> recoverInterruptedSyncing(String userId) async {
    final db = await _db;
    await db.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.pending.value,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'user_id = ? AND status = ?',
      whereArgs: [userId, SyncQueueStatus.syncing.value],
    );
  }

  /// Returns due pending operations in parent-first dependency order.
  Future<List<SyncOutboxItem>> getDuePendingItems(
    String userId, {
    DateTime? now,
    int limit = 25,
  }) async {
    final db = await _db;
    final refIso = (now ?? DateTime.now()).toUtc().toIso8601String();
    final rows = await db.query(
      'sync_outbox',
      where:
          'user_id = ? AND status = ? AND (next_retry_at IS NULL OR next_retry_at <= ?)',
      whereArgs: [userId, SyncQueueStatus.pending.value, refIso],
      orderBy: 'created_at ASC',
      limit: limit * 2,
    );
    final items = rows.map(SyncOutboxItem.fromMap).toList()
      ..sort((a, b) {
        final depCmp =
            _entityOrder(a.entity).compareTo(_entityOrder(b.entity));
        if (depCmp != 0) return depCmp;
        return a.createdAt.compareTo(b.createdAt);
      });
    return items.length > limit ? items.sublist(0, limit) : items;
  }

  Future<void> markSyncing(String operationId) async {
    final db = await _db;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.syncing.value,
        'last_attempted_at': nowIso,
        'updated_at': nowIso,
      },
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  /// Marks an outbox operation as confirmed synced and clears `sync_pending`
  /// on the domain row ONLY if no newer outbox item was queued while uploading.
  Future<void> markSynced(SyncOutboxItem item) async {
    final db = await _db;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.update(
        'sync_outbox',
        {
          'status': SyncQueueStatus.synced.value,
          'updated_at': nowIso,
          'last_error': null,
          'next_retry_at': null,
        },
        where: 'operation_id = ?',
        whereArgs: [item.operationId],
      );

      final newerPending = await txn.query(
        'sync_outbox',
        columns: ['operation_id'],
        where:
            'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?, ?)',
        whereArgs: [
          item.userId,
          item.entity,
          item.recordId,
          SyncQueueStatus.pending.value,
          SyncQueueStatus.syncing.value,
          SyncQueueStatus.authRequired.value,
        ],
        limit: 1,
      );

      if (newerPending.isEmpty) {
        final updateMap = <String, Object?>{'sync_pending': 0};
        if (item.entity == 'habits' ||
            item.entity == 'habit_logs' ||
            item.entity == 'tasks') {
          updateMap['last_synced_at'] = nowIso;
        }
        await txn.update(
          item.entity,
          updateMap,
          where: 'id = ? AND user_id = ? AND version <= ?',
          whereArgs: [item.recordId, item.userId, item.baseVersion],
        );
      }
    });
    await DatabaseHelper.flushPersistence();
  }

  Future<void> scheduleRetry(
    String operationId, {
    required int retryCount,
    required DateTime nextRetryAt,
    required String error,
    SyncQueueStatus status = SyncQueueStatus.pending,
  }) async {
    final db = await _db;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'sync_outbox',
      {
        'status': status.value,
        'retry_count': retryCount,
        'next_retry_at': nextRetryAt.toUtc().toIso8601String(),
        'last_attempted_at': nowIso,
        'last_error': error,
        'updated_at': nowIso,
      },
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  Future<void> markFailed(
    String operationId, {
    required int retryCount,
    required String error,
  }) async {
    final db = await _db;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.failed.value,
        'retry_count': retryCount,
        'last_attempted_at': nowIso,
        'last_error': error,
        'next_retry_at': null,
        'updated_at': nowIso,
      },
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  /// Releases auth-paused items once a valid session is restored.
  Future<void> releaseAuthRequired(String userId) async {
    final db = await _db;
    await db.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.pending.value,
        'next_retry_at': null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'user_id = ? AND status = ?',
      whereArgs: [userId, SyncQueueStatus.authRequired.value],
    );
  }

  /// Re-queues prior schema/RLS/setup failures once on startup so previously
  /// failed operations recover automatically after server migrations run,
  /// without discarding local data or clearing the queue.
  Future<int> recoverRetryableFailedOnStartup(String userId) async {
    final db = await _db;
    return db.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.pending.value,
        'next_retry_at': null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: "user_id = ? AND status = ? AND ("
          "last_error LIKE '%RLS%' OR "
          "last_error LIKE '%permission%' OR "
          "last_error LIKE '%not migrated%' OR "
          "last_error LIKE '%schema%' OR "
          "last_error LIKE '%42501%' OR "
          "last_error LIKE '%PGRST20%'"
          ")",
      whereArgs: [userId, SyncQueueStatus.failed.value],
    );
  }

  /// Resets failed or deferred items back to immediate pending on manual retry.
  Future<void> retryFailedAndDeferred(String userId) async {
    final db = await _db;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.pending.value,
        'next_retry_at': null,
        'updated_at': nowIso,
      },
      where: 'user_id = ? AND status IN (?, ?, ?)',
      whereArgs: [
        userId,
        SyncQueueStatus.failed.value,
        SyncQueueStatus.pending.value,
        SyncQueueStatus.authRequired.value,
      ],
    );
  }

  Future<SyncQueueCounts> getCounts(String userId) async {
    final db = await _db;
    final rows = await db.rawQuery(
      'SELECT status, COUNT(*) AS cnt FROM sync_outbox '
      'WHERE user_id = ? AND status != ? GROUP BY status',
      [userId, SyncQueueStatus.synced.value],
    );
    int pending = 0;
    int syncing = 0;
    int failed = 0;
    int conflict = 0;
    int authRequired = 0;
    for (final row in rows) {
      final status = row['status'] as String?;
      final cnt = (row['cnt'] as num?)?.toInt() ?? 0;
      if (status == SyncQueueStatus.pending.value) pending = cnt;
      if (status == SyncQueueStatus.syncing.value) syncing = cnt;
      if (status == SyncQueueStatus.failed.value) failed = cnt;
      if (status == SyncQueueStatus.conflict.value) conflict = cnt;
      if (status == SyncQueueStatus.authRequired.value) authRequired = cnt;
    }
    return SyncQueueCounts(
      pending: pending,
      syncing: syncing,
      failed: failed,
      conflict: conflict,
      authRequired: authRequired,
    );
  }

  Future<List<SyncOutboxItem>> getAllItemsForUser(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'sync_outbox',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at ASC',
    );
    return rows.map(SyncOutboxItem.fromMap).toList();
  }

  Future<void> cleanupConfirmedSynced(
    String userId, {
    Duration retention = const Duration(days: 7),
  }) async {
    final db = await _db;
    final cutoff = DateTime.now().toUtc().subtract(retention).toIso8601String();
    await db.delete(
      'sync_outbox',
      where: 'user_id = ? AND status = ? AND updated_at < ?',
      whereArgs: [userId, SyncQueueStatus.synced.value, cutoff],
    );
  }

  Future<bool> hasFailedParentHabit(String userId, String habitId) async {
    final db = await _db;
    final rows = await db.query(
      'sync_outbox',
      columns: ['operation_id'],
      where: 'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?, ?)',
      whereArgs: [
        userId,
        'habits',
        habitId,
        SyncQueueStatus.pending.value,
        SyncQueueStatus.syncing.value,
        SyncQueueStatus.failed.value,
      ],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // ── Per-owner durable cursors ──────────────────────────────────────────────

  Future<String?> getCursor(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'sync_cursors',
      columns: ['cursor_at'],
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['cursor_at'] as String?;
  }

  Future<void> saveCursor(String userId, DateTime cursorAt) async {
    final db = await _db;
    await db.insert(
      'sync_cursors',
      {
        'user_id': userId,
        'cursor_at': cursorAt.toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
