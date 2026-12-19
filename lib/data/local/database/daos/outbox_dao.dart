import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/tables/sync_tables.dart';

part 'outbox_dao.g.dart';

class OutboxSummary {
  const OutboxSummary({
    required this.pendingCount,
    required this.processingCount,
    required this.failedCount,
    required this.conflictCount,
  });

  static const OutboxSummary empty = OutboxSummary(
    pendingCount: 0,
    processingCount: 0,
    failedCount: 0,
    conflictCount: 0,
  );

  final int pendingCount;
  final int processingCount;
  final int failedCount;
  final int conflictCount;

  int get totalUnresolved =>
      pendingCount + processingCount + failedCount + conflictCount;

  bool get hasPendingWork => totalUnresolved > 0;
}

@DriftAccessor(tables: [OutboxOperations, SyncMetadata, ConflictRecords])
class OutboxDao extends DatabaseAccessor<AppDatabase> with _$OutboxDaoMixin {
  OutboxDao(super.db);

  /// Inserts an idempotent outbox record. Callers MUST invoke this inside the
  /// same `db.transaction` as the local entity mutation.
  Future<void> enqueueOperation({
    required String operationId,
    required String userId,
    required String entityType,
    required String entityId,
    required String operationType,
    required String payloadJson,
    int? baseServerVersion,
    DateTime? baseUpdatedAt,
    DateTime? createdAt,
  }) async {
    final now = (createdAt ?? DateTime.now()).toUtc();
    await into(outboxOperations).insert(
      OutboxOperationsCompanion.insert(
        operationId: operationId,
        userId: userId,
        entityType: entityType,
        entityId: entityId,
        operationType: operationType,
        payloadJson: payloadJson,
        baseServerVersion: Value(baseServerVersion),
        baseUpdatedAt: Value(baseUpdatedAt?.toUtc()),
        createdAt: now,
      ),
    );
  }

  Stream<OutboxSummary> watchSummary(String userId) {
    final query = select(outboxOperations)
      ..where(
        (t) => t.userId.equals(userId) & t.status.equals('completed').not(),
      );
    return query.watch().map((rows) {
      var pending = 0;
      var processing = 0;
      var failed = 0;
      var conflict = 0;
      for (final row in rows) {
        switch (row.status) {
          case 'pending':
            pending++;
          case 'processing':
            processing++;
          case 'failed':
            failed++;
          case 'conflict':
            conflict++;
        }
      }
      return OutboxSummary(
        pendingCount: pending,
        processingCount: processing,
        failedCount: failed,
        conflictCount: conflict,
      );
    });
  }

  Future<int> countUnresolved(String userId) async {
    final rows =
        await (select(outboxOperations)..where(
              (t) =>
                  t.userId.equals(userId) & t.status.equals('completed').not(),
            ))
            .get();
    return rows.length;
  }

  static const Map<String, int> _dependencyPriority = {
    'user_preferences': 0,
    'category': 1,
    'routine': 1,
    'habit': 2,
    'goal': 2,
    'habit_log': 3,
    'goal_habit': 3,
    'reminder': 3,
    'achievement': 3,
  };

  /// Recovers any rows stranded in `processing` (e.g., due to process crash)
  /// back to `pending` before a push cycle begins.
  Future<int> recoverStaleProcessing(String userId) {
    return (update(outboxOperations)..where(
          (t) => t.userId.equals(userId) & t.status.equals('processing'),
        ))
        .write(const OutboxOperationsCompanion(status: Value('pending')));
  }

  /// Returns due `pending` operations ordered deterministically by entity
  /// dependency tier and creation timestamp (§10.4).
  Future<List<OutboxOperation>> getPendingForUser(
    String userId, {
    DateTime? now,
    int limit = 50,
  }) async {
    final effectiveNow = (now ?? DateTime.now()).toUtc();
    final rows =
        await (select(outboxOperations)
              ..where(
                (t) =>
                    t.userId.equals(userId) &
                    t.status.equals('pending') &
                    (t.nextRetryAt.isNull() |
                        t.nextRetryAt.isSmallerOrEqualValue(effectiveNow)),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm(
                  expression: const CustomExpression<int>('rowid'),
                  mode: OrderingMode.asc,
                ),
              ])
              ..limit(limit * 2))
            .get();

    // Preserve exact SQLite insertion sequence within equal timestamps using
    // rowid fallback via list index order before dependency tier grouping.
    final indexByOpId = <String, int>{
      for (var i = 0; i < rows.length; i++) rows[i].operationId: i,
    };

    final sorted = [...rows]
      ..sort((a, b) {
        final pa = _dependencyPriority[a.entityType] ?? 99;
        final pb = _dependencyPriority[b.entityType] ?? 99;
        if (pa != pb) {
          return pa.compareTo(pb);
        }
        return (indexByOpId[a.operationId] ?? 0).compareTo(
          indexByOpId[b.operationId] ?? 0,
        );
      });

    if (sorted.length <= limit) {
      return sorted;
    }
    return sorted.take(limit).toList(growable: false);
  }

  Future<List<OutboxOperation>> getAllForUser(String userId) {
    return (select(outboxOperations)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Stream<List<OutboxOperation>> watchRecentForUser(
    String userId, {
    int limit = 30,
  }) {
    return (select(outboxOperations)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(limit))
        .watch();
  }

  Future<Set<String>> getUnresolvedEntityKeys(String userId) async {
    final rows =
        await (select(outboxOperations)..where(
              (t) =>
                  t.userId.equals(userId) & t.status.equals('completed').not(),
            ))
            .get();
    return {for (final r in rows) '${r.entityType}:${r.entityId}'};
  }

  Future<void> markProcessing(String operationId) async {
    await (update(outboxOperations)
          ..where((t) => t.operationId.equals(operationId)))
        .write(const OutboxOperationsCompanion(status: Value('processing')));
  }

  Future<void> markCompleted(String operationId) async {
    await (update(
      outboxOperations,
    )..where((t) => t.operationId.equals(operationId))).write(
      OutboxOperationsCompanion(
        status: const Value('completed'),
        processedAt: Value(DateTime.now().toUtc()),
        lastError: const Value(null),
      ),
    );
  }

  Future<void> markConflict({
    required String operationId,
    required String errorMessage,
  }) async {
    await (update(
      outboxOperations,
    )..where((t) => t.operationId.equals(operationId))).write(
      OutboxOperationsCompanion(
        status: const Value('conflict'),
        lastError: Value(errorMessage),
      ),
    );
  }

  Future<void> markFailed({
    required String operationId,
    required String errorMessage,
    DateTime? nextRetryAt,
    bool isPermanent = false,
  }) async {
    final existing = await (select(
      outboxOperations,
    )..where((t) => t.operationId.equals(operationId))).getSingleOrNull();
    if (existing == null) {
      return;
    }
    await (update(
      outboxOperations,
    )..where((t) => t.operationId.equals(operationId))).write(
      OutboxOperationsCompanion(
        status: Value(isPermanent ? 'failed' : 'pending'),
        attemptCount: Value(existing.attemptCount + 1),
        nextRetryAt: Value(nextRetryAt?.toUtc()),
        lastError: Value(errorMessage),
      ),
    );
  }

  /// Resets temporary backoff or failed statuses back to immediately due `pending`
  /// so a user-initiated retry or schema repair can reprocess queued mutations.
  Future<int> resetRetryableOperations(
    String userId, {
    bool includePermanentFailed = false,
  }) {
    return (update(outboxOperations)..where((t) {
          final base = t.userId.equals(userId);
          return includePermanentFailed
              ? base & (t.status.equals('pending') | t.status.equals('failed'))
              : base & t.status.equals('pending');
        }))
        .write(
          const OutboxOperationsCompanion(
            status: Value('pending'),
            nextRetryAt: Value(null),
          ),
        );
  }

  Future<void> resolveEntityOperationsCompleted({
    required String userId,
    required String entityType,
    required String entityId,
  }) async {
    await (update(outboxOperations)..where(
          (t) =>
              t.userId.equals(userId) &
              t.entityType.equals(entityType) &
              t.entityId.equals(entityId) &
              t.status.equals('completed').not(),
        ))
        .write(
          OutboxOperationsCompanion(
            status: const Value('completed'),
            processedAt: Value(DateTime.now().toUtc()),
            lastError: const Value(null),
          ),
        );
  }

  Future<SyncMetadataData?> getSyncMetadata(String userId) {
    return (select(
      syncMetadata,
    )..where((t) => t.userId.equals(userId))).getSingleOrNull();
  }

  Stream<SyncMetadataData?> watchSyncMetadata(String userId) {
    return (select(
      syncMetadata,
    )..where((t) => t.userId.equals(userId))).watchSingleOrNull();
  }

  Future<void> upsertSyncMetadata(SyncMetadataCompanion companion) async {
    await into(syncMetadata).insertOnConflictUpdate(companion);
  }

  /// Acquires an exclusive per-user database lease lock (§10.4) to guarantee
  /// two workers do not push or pull for the same account concurrently.
  Future<bool> tryAcquireSyncLock({
    required String userId,
    required String lockOwner,
    Duration leaseDuration = const Duration(seconds: 90),
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toUtc();
    final expiresAt = current.add(leaseDuration);

    return db.transaction(() async {
      final existing = await getSyncMetadata(userId);
      final currentOwner = existing?.syncLockOwner;
      final currentExpiry = existing?.syncLockExpiresAt?.toUtc();

      final heldByOther =
          currentOwner != null &&
          currentOwner != lockOwner &&
          currentExpiry != null &&
          currentExpiry.isAfter(current);

      if (heldByOther) {
        return false;
      }

      await upsertSyncMetadata(
        SyncMetadataCompanion(
          userId: Value(userId),
          lastPullCursor: Value(existing?.lastPullCursor),
          lastPushAt: Value(existing?.lastPushAt),
          lastSuccessfulSyncAt: Value(existing?.lastSuccessfulSyncAt),
          syncLockOwner: Value(lockOwner),
          syncLockExpiresAt: Value(expiresAt),
          lastError: Value(existing?.lastError),
          updatedAt: Value(current),
        ),
      );
      return true;
    });
  }

  Future<void> renewSyncLock({
    required String userId,
    required String lockOwner,
    Duration leaseDuration = const Duration(seconds: 90),
    DateTime? now,
  }) async {
    final current = (now ?? DateTime.now()).toUtc();
    await (update(syncMetadata)..where(
          (t) => t.userId.equals(userId) & t.syncLockOwner.equals(lockOwner),
        ))
        .write(
          SyncMetadataCompanion(
            syncLockExpiresAt: Value(current.add(leaseDuration)),
            updatedAt: Value(current),
          ),
        );
  }

  Future<void> releaseSyncLock({
    required String userId,
    required String lockOwner,
    DateTime? now,
  }) async {
    final current = (now ?? DateTime.now()).toUtc();
    await (update(syncMetadata)..where(
          (t) => t.userId.equals(userId) & t.syncLockOwner.equals(lockOwner),
        ))
        .write(
          SyncMetadataCompanion(
            syncLockOwner: const Value(null),
            syncLockExpiresAt: const Value(null),
            updatedAt: Value(current),
          ),
        );
  }

  Future<void> recordSyncProgress({
    required String userId,
    DateTime? lastPullCursor,
    bool clearPullCursor = false,
    DateTime? lastPushAt,
    DateTime? lastSuccessfulSyncAt,
    String? lastError,
    bool clearError = false,
    DateTime? now,
  }) async {
    final current = (now ?? DateTime.now()).toUtc();
    await db.transaction(() async {
      final existing = await getSyncMetadata(userId);
      await upsertSyncMetadata(
        SyncMetadataCompanion(
          userId: Value(userId),
          lastPullCursor: clearPullCursor
              ? const Value(null)
              : Value(lastPullCursor ?? existing?.lastPullCursor),
          lastPushAt: Value(lastPushAt ?? existing?.lastPushAt),
          lastSuccessfulSyncAt: Value(
            lastSuccessfulSyncAt ?? existing?.lastSuccessfulSyncAt,
          ),
          syncLockOwner: Value(existing?.syncLockOwner),
          syncLockExpiresAt: Value(existing?.syncLockExpiresAt),
          lastError: clearError
              ? const Value(null)
              : Value(lastError ?? existing?.lastError),
          updatedAt: Value(current),
        ),
      );
    });
  }

  Stream<List<ConflictRecord>> watchUnresolvedConflicts(String userId) {
    return (select(conflictRecords)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.resolutionStatus.equals('unresolved'),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<List<ConflictRecord>> getUnresolvedConflicts(String userId) {
    return (select(conflictRecords)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.resolutionStatus.equals('unresolved'),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Future<ConflictRecord?> getConflictById(String userId, String conflictId) {
    return (select(conflictRecords)
          ..where((t) => t.userId.equals(userId) & t.id.equals(conflictId)))
        .getSingleOrNull();
  }

  Future<void> upsertConflictRecord(ConflictRecordsCompanion companion) async {
    await into(conflictRecords).insertOnConflictUpdate(companion);
  }

  Future<void> markConflictResolved({
    required String userId,
    required String conflictId,
    required String resolutionStatus,
    String? detail,
  }) async {
    final now = DateTime.now().toUtc();
    await (update(
      conflictRecords,
    )..where((t) => t.userId.equals(userId) & t.id.equals(conflictId))).write(
      ConflictRecordsCompanion(
        resolutionStatus: Value(resolutionStatus),
        resolutionDetail: Value(detail),
        resolvedAt: Value(now),
      ),
    );
  }
}
