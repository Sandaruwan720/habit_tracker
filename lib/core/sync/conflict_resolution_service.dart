import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../database/database_helper.dart';
import 'sync_outbox_item.dart';

enum ConflictResolutionOutcome {
  inserted,
  updatedFromRemote,
  keptLocalAndRequeued,
  keptLocalTombstone,
  acceptedRemoteTombstone,
  ignoredStaleRemote,
}

/// Deterministic conflict resolver for local-vs-remote concurrent updates.
class ConflictResolutionService {
  ConflictResolutionService({Future<Database> Function()? dbProvider})
      : _dbProvider = dbProvider ?? (() => DatabaseHelper.database);

  final Future<Database> Function() _dbProvider;
  static const _uuid = Uuid();

  Future<ConflictResolutionOutcome> mergeRemoteRecord({
    required String table,
    required Map<String, Object?> remoteRow,
  }) async {
    final db = await _dbProvider();
    final recordId = remoteRow['id'] as String;
    final userId = remoteRow['user_id'] as String;

    return db.transaction((txn) async {
      final localRows = await txn.query(
        table,
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );

      if (localRows.isEmpty) {
        await txn.insert(table, {
          ...remoteRow,
          'sync_pending': 0,
        });
        return ConflictResolutionOutcome.inserted;
      }

      final local = localRows.single;
      if (local['user_id'] != userId) {
        return ConflictResolutionOutcome.ignoredStaleRemote;
      }

      final localPending = ((local['sync_pending'] as num?)?.toInt() ?? 0) == 1;
      final localDeleted = ((local['is_deleted'] as num?)?.toInt() ?? 0) == 1;
      final remoteDeleted =
          ((remoteRow['is_deleted'] as num?)?.toInt() ?? 0) == 1;
      final localVersion = (local['version'] as num?)?.toInt() ?? 1;
      final remoteVersion = (remoteRow['version'] as num?)?.toInt() ?? 1;
      final localUpdated = DateTime.parse(local['updated_at'] as String).toUtc();
      final remoteUpdated =
          DateTime.parse(remoteRow['updated_at'] as String).toUtc();

      final pendingOutbox = await txn.query(
        'sync_outbox',
        where:
            'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?, ?)',
        whereArgs: [
          userId,
          table,
          recordId,
          SyncQueueStatus.pending.value,
          SyncQueueStatus.syncing.value,
          SyncQueueStatus.failed.value,
        ],
      );

      final hasUnsyncedLocal = localPending || pendingOutbox.isNotEmpty;

      // Clean non-conflicting remote pull
      if (!hasUnsyncedLocal) {
        // Never resurrect a local tombstone from a stale remote row.
        if (localDeleted && !remoteDeleted && !remoteUpdated.isAfter(localUpdated)) {
          return ConflictResolutionOutcome.ignoredStaleRemote;
        }
        if (remoteVersion >= localVersion ||
            !remoteUpdated.isBefore(localUpdated)) {
          await txn.update(
            table,
            {
              ...remoteRow,
              'sync_pending': 0,
            },
            where: 'id = ? AND user_id = ?',
            whereArgs: [recordId, userId],
          );
          return ConflictResolutionOutcome.updatedFromRemote;
        }
        return ConflictResolutionOutcome.ignoredStaleRemote;
      }

      // Independent concurrent edit detected — record conflict for auditability.
      late final ConflictResolutionOutcome outcome;
      late final String resolutionLabel;
      final bumpedVersion = maxInt(localVersion, remoteVersion) + 1;

      if (localDeleted) {
        // Tombstone dominance: local delete is preserved and re-queued at bumped version.
        await txn.update(
          table,
          {
            'version': bumpedVersion,
            'sync_pending': 1,
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: [recordId, userId],
        );
        await _bumpPendingOutboxPayload(
          txn,
          userId: userId,
          table: table,
          recordId: recordId,
          newVersion: bumpedVersion,
        );
        resolutionLabel = 'kept_local_tombstone';
        outcome = ConflictResolutionOutcome.keptLocalTombstone;
      } else if (remoteDeleted && remoteUpdated.isAfter(localUpdated)) {
        // Newer remote tombstone deletes local record cleanly.
        await txn.update(
          table,
          {
            ...remoteRow,
            'is_deleted': 1,
            'sync_pending': 0,
            'version': bumpedVersion,
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: [recordId, userId],
        );
        await _markPendingOutboxConflictResolved(
          txn,
          userId: userId,
          table: table,
          recordId: recordId,
        );
        resolutionLabel = 'accepted_remote_tombstone';
        outcome = ConflictResolutionOutcome.acceptedRemoteTombstone;
      } else if (remoteUpdated.isAfter(localUpdated)) {
        // Remote edit is strictly newer -> update local and mark outbox conflict resolved.
        await txn.update(
          table,
          {
            ...remoteRow,
            'sync_pending': 0,
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: [recordId, userId],
        );
        await _markPendingOutboxConflictResolved(
          txn,
          userId: userId,
          table: table,
          recordId: recordId,
        );
        resolutionLabel = 'accepted_newer_remote';
        outcome = ConflictResolutionOutcome.updatedFromRemote;
      } else {
        // Local edit is newer or equal -> preserve local edit and bump version for push.
        await txn.update(
          table,
          {
            'version': bumpedVersion,
            'sync_pending': 1,
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: [recordId, userId],
        );
        await _bumpPendingOutboxPayload(
          txn,
          userId: userId,
          table: table,
          recordId: recordId,
          newVersion: bumpedVersion,
        );
        resolutionLabel = 'kept_newer_local';
        outcome = ConflictResolutionOutcome.keptLocalAndRequeued;
      }

      await txn.insert('sync_conflicts', {
        'id': _uuid.v4(),
        'user_id': userId,
        'entity': table,
        'record_id': recordId,
        'local_payload': jsonEncode(local),
        'remote_payload': jsonEncode(remoteRow),
        'resolution': resolutionLabel,
        'detected_at': DateTime.now().toUtc().toIso8601String(),
      });

      return outcome;
    });
  }

  Future<void> _bumpPendingOutboxPayload(
    Transaction txn, {
    required String userId,
    required String table,
    required String recordId,
    required int newVersion,
  }) async {
    final rows = await txn.query(
      'sync_outbox',
      where: 'user_id = ? AND entity = ? AND record_id = ? AND status = ?',
      whereArgs: [userId, table, recordId, SyncQueueStatus.pending.value],
    );
    for (final row in rows) {
      final decoded =
          jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      decoded['version'] = newVersion;
      await txn.update(
        'sync_outbox',
        {
          'base_version': newVersion,
          'payload': jsonEncode(decoded),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'operation_id = ?',
        whereArgs: [row['operation_id']],
      );
    }
  }

  Future<void> _markPendingOutboxConflictResolved(
    Transaction txn, {
    required String userId,
    required String table,
    required String recordId,
  }) async {
    await txn.update(
      'sync_outbox',
      {
        'status': SyncQueueStatus.conflict.value,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'last_error': 'Resolved using newer remote version',
      },
      where: 'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?)',
      whereArgs: [
        userId,
        table,
        recordId,
        SyncQueueStatus.pending.value,
        SyncQueueStatus.failed.value,
      ],
    );
  }

  static int maxInt(int a, int b) => a > b ? a : b;
}
