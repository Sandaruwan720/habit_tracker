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

  Future<List<OutboxOperation>> getPendingForUser(
    String userId, {
    int limit = 50,
  }) {
    final now = DateTime.now().toUtc();
    return (select(outboxOperations)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.status.equals('pending') &
                (t.nextRetryAt.isNull() |
                    t.nextRetryAt.isSmallerOrEqualValue(now)),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
          ..limit(limit))
        .get();
  }

  Future<List<OutboxOperation>> getAllForUser(String userId) {
    return (select(outboxOperations)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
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

  Future<SyncMetadataData?> getSyncMetadata(String userId) {
    return (select(
      syncMetadata,
    )..where((t) => t.userId.equals(userId))).getSingleOrNull();
  }

  Future<void> upsertSyncMetadata(SyncMetadataCompanion companion) async {
    await into(syncMetadata).insertOnConflictUpdate(companion);
  }
}
