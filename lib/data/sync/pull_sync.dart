import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/sync/sync_lock.dart';
import 'package:habitflow/data/sync/sync_models.dart';

class PullSyncResult {
  const PullSyncResult({
    this.pulledCount = 0,
    this.skippedPendingCount = 0,
    this.nextCursor,
  });

  final int pulledCount;
  final int skippedPendingCount;
  final DateTime? nextCursor;
}

/// Paginated keyset pull engine that fetches incremental updates and tombstones
/// per entity type, applies each page transactionally while preserving unsynced
/// local mutations, and advances the cursor only after all tables complete (§10.5).
class PullSyncEngine {
  PullSyncEngine({
    required this.outboxDao,
    required this.store,
    required this.remote,
  });

  final OutboxDao outboxDao;
  final SyncLocalStore store;
  final RemoteSyncDataSource remote;

  Future<PullSyncResult> pullChanges({
    required String userId,
    required DatabaseSyncLock lock,
    int pageSize = 100,
  }) async {
    final metadata = await outboxDao.getSyncMetadata(userId);
    final initialCursor = metadata?.lastPullCursor?.toUtc();

    var pulledTotal = 0;
    var skippedTotal = 0;
    DateTime? maxSeenUpdatedAt = initialCursor;

    for (final entityType in SyncEntityOrdering.orderedEntityTypes) {
      DateTime? tableUpdatedAfter = initialCursor;
      String? afterId;

      while (true) {
        await lock.renew(userId);
        final page = await remote.pullPage(
          userId: userId,
          entityType: entityType,
          updatedAfter: tableUpdatedAfter,
          afterId: afterId,
          limit: pageSize,
        );

        if (page.rows.isNotEmpty) {
          final applied = await store.applyPulledPage(
            userId: userId,
            entityType: entityType,
            rows: page.rows,
          );
          pulledTotal += applied.appliedCount;
          skippedTotal += applied.skippedPendingCount;

          for (final row in page.rows) {
            final tsRaw = row['updated_at']?.toString();
            final parsedTs = tsRaw == null
                ? null
                : DateTime.tryParse(tsRaw)?.toUtc();
            if (parsedTs != null &&
                (maxSeenUpdatedAt == null ||
                    parsedTs.isAfter(maxSeenUpdatedAt))) {
              maxSeenUpdatedAt = parsedTs;
            }
          }
        }

        if (!page.hasMore || page.rows.isEmpty) {
          break;
        }
        tableUpdatedAfter = page.nextCursorUpdatedAt ?? tableUpdatedAfter;
        afterId = page.nextCursorId;
      }
    }

    if (maxSeenUpdatedAt != null &&
        (initialCursor == null || maxSeenUpdatedAt.isAfter(initialCursor))) {
      await outboxDao.recordSyncProgress(
        userId: userId,
        lastPullCursor: maxSeenUpdatedAt,
      );
    }

    return PullSyncResult(
      pulledCount: pulledTotal,
      skippedPendingCount: skippedTotal,
      nextCursor: maxSeenUpdatedAt,
    );
  }
}
