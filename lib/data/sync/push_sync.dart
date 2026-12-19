import 'dart:convert';

import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/sync/conflict_resolver.dart';
import 'package:habitflow/data/sync/sync_lock.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:habitflow/data/sync/sync_retry_policy.dart';

class PushSyncResult {
  const PushSyncResult({
    this.pushedCount = 0,
    this.duplicateCount = 0,
    this.conflictCount = 0,
    this.failedPermanentCount = 0,
    this.transientAbortKind,
    this.lastErrorMessage,
  });

  final int pushedCount;
  final int duplicateCount;
  final int conflictCount;
  final int failedPermanentCount;
  final SyncFailureKind? transientAbortKind;
  final String? lastErrorMessage;

  bool get abortedByConnectivityOrAuth =>
      transientAbortKind == SyncFailureKind.transientNetwork ||
      transientAbortKind == SyncFailureKind.authExpired ||
      transientAbortKind == SyncFailureKind.schemaMissing;
}

/// Drains due durable outbox items in dependency order using idempotent
/// server-side RPC mutations and exponential backoff retry scheduling (§10.4, §10.5).
class PushSyncEngine {
  PushSyncEngine({
    required this.outboxDao,
    required this.store,
    required this.remote,
    required this.conflictResolver,
    required this.retryPolicy,
  });

  final OutboxDao outboxDao;
  final SyncLocalStore store;
  final RemoteSyncDataSource remote;
  final ConflictResolver conflictResolver;
  final SyncRetryPolicy retryPolicy;

  Future<PushSyncResult> pushPending({
    required String userId,
    required DatabaseSyncLock lock,
    int batchSize = 50,
    int maxBatches = 20,
  }) async {
    await outboxDao.recoverStaleProcessing(userId);

    var pushedCount = 0;
    var duplicateCount = 0;
    var conflictCount = 0;
    var permanentFailedCount = 0;
    String? lastErrorMessage;
    SyncFailureKind? abortKind;

    for (var batch = 0; batch < maxBatches; batch++) {
      final due = await outboxDao.getPendingForUser(userId, limit: batchSize);
      if (due.isEmpty) {
        break;
      }

      await lock.renew(userId);
      var processedAnyInBatch = false;

      for (final op in due) {
        await outboxDao.markProcessing(op.operationId);

        Map<String, dynamic> payload;
        try {
          final decoded = jsonDecode(op.payloadJson);
          if (decoded is! Map) {
            throw const FormatException(
              'Outbox payload JSON is not an object.',
            );
          }
          payload = Map<String, dynamic>.from(decoded);
        } catch (error) {
          permanentFailedCount++;
          lastErrorMessage =
              'Invalid local outbox payload for ${op.entityType}.';
          await outboxDao.markFailed(
            operationId: op.operationId,
            errorMessage: lastErrorMessage,
            isPermanent: true,
          );
          continue;
        }

        try {
          final result = await remote.applyOperation(
            operationId: op.operationId,
            entityType: op.entityType,
            entityId: op.entityId,
            operationType: op.operationType,
            payload: payload,
            baseServerVersion: op.baseServerVersion,
          );

          switch (result.status) {
            case SyncApplyStatus.applied:
              await store.acknowledgePushOperation(
                userId: userId,
                operationId: op.operationId,
                entityType: op.entityType,
                entityId: op.entityId,
                serverRow: result.serverRow,
                serverVersion: result.serverVersion,
              );
              pushedCount++;
              processedAnyInBatch = true;

            case SyncApplyStatus.duplicateNoop:
              await store.acknowledgePushOperation(
                userId: userId,
                operationId: op.operationId,
                entityType: op.entityType,
                entityId: op.entityId,
                serverRow: result.serverRow,
                serverVersion: result.serverVersion,
              );
              duplicateCount++;
              processedAnyInBatch = true;

            case SyncApplyStatus.conflict:
              final outcome = await conflictResolver.handlePushConflict(
                operation: op,
                localPayload: payload,
                serverRow: result.serverRow,
                serverVersion: result.serverVersion,
              );
              if (outcome.autoResolved) {
                pushedCount++;
              } else {
                conflictCount++;
              }
              processedAnyInBatch = true;
          }
        } catch (error) {
          final classification = retryPolicy.classify(
            error,
            currentAttempts: op.attemptCount,
          );
          lastErrorMessage = classification.userMessage;

          await outboxDao.markFailed(
            operationId: op.operationId,
            errorMessage: classification.userMessage,
            nextRetryAt: classification.nextRetryAt,
            isPermanent: classification.isPermanent,
          );

          if (classification.isPermanent) {
            permanentFailedCount++;
            processedAnyInBatch = true;
            continue;
          }

          abortKind = classification.kind;
          return PushSyncResult(
            pushedCount: pushedCount,
            duplicateCount: duplicateCount,
            conflictCount: conflictCount,
            failedPermanentCount: permanentFailedCount,
            transientAbortKind: abortKind,
            lastErrorMessage: lastErrorMessage,
          );
        }
      }

      if (!processedAnyInBatch) {
        break;
      }
    }

    return PushSyncResult(
      pushedCount: pushedCount,
      duplicateCount: duplicateCount,
      conflictCount: conflictCount,
      failedPermanentCount: permanentFailedCount,
      transientAbortKind: abortKind,
      lastErrorMessage: lastErrorMessage,
    );
  }
}
