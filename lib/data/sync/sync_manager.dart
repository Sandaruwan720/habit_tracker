import 'dart:async';

import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/sync/conflict_resolver.dart';
import 'package:habitflow/data/sync/pull_sync.dart';
import 'package:habitflow/data/sync/push_sync.dart';
import 'package:habitflow/data/sync/sync_lock.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:habitflow/data/sync/sync_retry_policy.dart';

/// Coordinates serialized, lock-guarded two-way synchronization:
/// network/auth reachability check -> push outbox -> paginated pull -> conflict
/// & cursor updates (§10.4–10.7).
class SyncManager {
  SyncManager({
    required this.outboxDao,
    required this.store,
    required this.remote,
    SyncRetryPolicy? retryPolicy,
    ConflictResolver? conflictResolver,
  }) : _retryPolicy = retryPolicy ?? SyncRetryPolicy() {
    _conflictResolver = conflictResolver ?? ConflictResolver(outboxDao, store);
    _pushEngine = PushSyncEngine(
      outboxDao: outboxDao,
      store: store,
      remote: remote,
      conflictResolver: _conflictResolver,
      retryPolicy: _retryPolicy,
    );
    _pullEngine = PullSyncEngine(
      outboxDao: outboxDao,
      store: store,
      remote: remote,
    );
  }

  final OutboxDao outboxDao;
  final SyncLocalStore store;
  final RemoteSyncDataSource remote;
  final SyncRetryPolicy _retryPolicy;
  late final ConflictResolver _conflictResolver;
  late final PushSyncEngine _pushEngine;
  late final PullSyncEngine _pullEngine;

  Future<SyncCycleReport>? _inFlightSync;

  ConflictResolver get conflictResolver => _conflictResolver;

  Future<SyncCycleReport> synchronize({
    required String userId,
    bool fullReconciliation = false,
  }) {
    final active = _inFlightSync;
    if (active != null && !fullReconciliation) {
      return active;
    }

    late final Future<SyncCycleReport> tracked;
    tracked =
        _runSerialized(
          userId: userId,
          fullReconciliation: fullReconciliation,
          waitForPrior: active,
        ).whenComplete(() {
          if (identical(_inFlightSync, tracked)) {
            _inFlightSync = null;
          }
        });
    _inFlightSync = tracked;
    return tracked;
  }

  Future<SyncCycleReport> _runSerialized({
    required String userId,
    required bool fullReconciliation,
    Future<SyncCycleReport>? waitForPrior,
  }) async {
    if (waitForPrior != null) {
      try {
        await waitForPrior;
      } catch (_) {}
    }

    final now = DateTime.now().toUtc();
    final lock = DatabaseSyncLock(outboxDao);
    final acquired = await lock.acquire(userId, now: now);
    if (!acquired) {
      return SyncCycleReport(
        state: SyncRunState.syncing,
        errorMessage: 'Another sync worker already holds the account lock.',
        ranAt: now,
      );
    }

    try {
      if (fullReconciliation) {
        await outboxDao.recordSyncProgress(
          userId: userId,
          clearPullCursor: true,
          clearError: true,
        );
        await outboxDao.resetRetryableOperations(
          userId,
          includePermanentFailed: true,
        );
      }

      // Verify real internet + auth reachability before draining queue (§10.5).
      try {
        final reachable = await remote.checkReachable();
        if (!reachable) {
          return SyncCycleReport(
            state: SyncRunState.offlinePaused,
            errorMessage: 'Cloud sync server could not be reached.',
            ranAt: DateTime.now().toUtc(),
          );
        }
      } catch (error) {
        final classification = _retryPolicy.classify(error, currentAttempts: 0);
        await outboxDao.recordSyncProgress(
          userId: userId,
          lastError: classification.userMessage,
        );
        return SyncCycleReport(
          state: switch (classification.kind) {
            SyncFailureKind.authExpired => SyncRunState.authExpired,
            SyncFailureKind.schemaMissing => SyncRunState.schemaNotDeployed,
            _ => SyncRunState.offlinePaused,
          },
          errorMessage: classification.userMessage,
          ranAt: DateTime.now().toUtc(),
        );
      }

      final pushResult = await _pushEngine.pushPending(
        userId: userId,
        lock: lock,
      );
      await outboxDao.recordSyncProgress(
        userId: userId,
        lastPushAt: DateTime.now().toUtc(),
      );

      if (pushResult.abortedByConnectivityOrAuth) {
        await outboxDao.recordSyncProgress(
          userId: userId,
          lastError: pushResult.lastErrorMessage,
        );
        return SyncCycleReport(
          state: switch (pushResult.transientAbortKind) {
            SyncFailureKind.authExpired => SyncRunState.authExpired,
            SyncFailureKind.schemaMissing => SyncRunState.schemaNotDeployed,
            _ => SyncRunState.offlinePaused,
          },
          pushedCount: pushResult.pushedCount,
          duplicateCount: pushResult.duplicateCount,
          conflictCount: pushResult.conflictCount,
          failedCount: pushResult.failedPermanentCount,
          errorMessage: pushResult.lastErrorMessage,
          ranAt: DateTime.now().toUtc(),
        );
      }

      final pullResult = await _pullEngine.pullChanges(
        userId: userId,
        lock: lock,
      );

      final unresolvedConflicts = await outboxDao.getUnresolvedConflicts(
        userId,
      );
      final summary = await outboxDao.getSyncMetadata(userId);
      final totalConflicts = unresolvedConflicts.length;

      final finalState = totalConflicts > 0
          ? SyncRunState.conflictDetected
          : (pushResult.failedPermanentCount > 0
                ? SyncRunState.error
                : SyncRunState.idle);

      await outboxDao.recordSyncProgress(
        userId: userId,
        lastPullCursor: pullResult.nextCursor ?? summary?.lastPullCursor,
        lastSuccessfulSyncAt: finalState == SyncRunState.idle
            ? DateTime.now().toUtc()
            : null,
        lastError: pushResult.lastErrorMessage,
        clearError:
            finalState == SyncRunState.idle &&
            pushResult.lastErrorMessage == null,
      );

      return SyncCycleReport(
        state: finalState,
        pushedCount: pushResult.pushedCount,
        duplicateCount: pushResult.duplicateCount,
        pulledCount: pullResult.pulledCount,
        conflictCount: totalConflicts,
        skippedPendingCount: pullResult.skippedPendingCount,
        failedCount: pushResult.failedPermanentCount,
        errorMessage: totalConflicts > 0
            ? '$totalConflicts sync conflict(s) awaiting review.'
            : pushResult.lastErrorMessage,
        ranAt: DateTime.now().toUtc(),
      );
    } catch (error) {
      final classification = _retryPolicy.classify(error, currentAttempts: 0);
      await outboxDao.recordSyncProgress(
        userId: userId,
        lastError: classification.userMessage,
      );
      return SyncCycleReport(
        state: switch (classification.kind) {
          SyncFailureKind.authExpired => SyncRunState.authExpired,
          SyncFailureKind.schemaMissing => SyncRunState.schemaNotDeployed,
          SyncFailureKind.transientNetwork => SyncRunState.offlinePaused,
          SyncFailureKind.permanentValidationOrPermission => SyncRunState.error,
        },
        errorMessage: classification.userMessage,
        ranAt: DateTime.now().toUtc(),
      );
    } finally {
      await lock.release(userId);
    }
  }

  Future<SyncCycleReport> resolveConflictAndSync({
    required String userId,
    required String conflictId,
    required ConflictResolutionChoice choice,
  }) async {
    await _conflictResolver.resolveConflict(
      userId: userId,
      conflictId: conflictId,
      choice: choice,
    );
    return synchronize(userId: userId);
  }
}
