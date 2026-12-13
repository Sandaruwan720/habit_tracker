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

    final outcome = await db.transaction((txn) async {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final localRows = await txn.query(
        table,
        where: 'id = ?',
        whereArgs: [recordId],
        limit: 1,
      );

      if (localRows.isEmpty) {
        await txn.insert(table, {
          ...remoteRow,
          if (table == 'habits' || table == 'habit_logs' || table == 'tasks')
            'last_synced_at': nowIso,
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
      final localServerRev = (local['server_revision'] as num?)?.toInt() ?? 0;
      final remoteServerRev =
          (remoteRow['server_revision'] as num?)?.toInt() ?? 0;
      final localUpdated = DateTime.parse(local['updated_at'] as String).toUtc();
      final remoteUpdated =
          DateTime.parse(remoteRow['updated_at'] as String).toUtc();

      final pendingOutbox = await txn.query(
        'sync_outbox',
        where:
            'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?, ?, ?)',
        whereArgs: [
          userId,
          table,
          recordId,
          SyncQueueStatus.pending.value,
          SyncQueueStatus.syncing.value,
          SyncQueueStatus.failed.value,
          SyncQueueStatus.authRequired.value,
        ],
      );

      final hasUnsyncedLocal = localPending || pendingOutbox.isNotEmpty;
      final remoteAuthoritativelyNewer =
          (remoteServerRev > 0 &&
              localServerRev > 0 &&
              remoteServerRev > localServerRev) ||
          (remoteServerRev != localServerRev &&
              remoteServerRev > localServerRev &&
              remoteServerRev > 0) ||
          remoteUpdated.isAfter(localUpdated);

      // Clean non-conflicting remote pull
      if (!hasUnsyncedLocal) {
        // Never resurrect a local tombstone from a stale remote row.
        if (localDeleted && !remoteDeleted && !remoteAuthoritativelyNewer) {
          return ConflictResolutionOutcome.ignoredStaleRemote;
        }
        if (remoteAuthoritativelyNewer ||
            remoteVersion >= localVersion ||
            !remoteUpdated.isBefore(localUpdated)) {
          await txn.update(
            table,
            {
              ...remoteRow,
              if (table == 'habits' ||
                  table == 'habit_logs' ||
                  table == 'tasks')
                'last_synced_at': nowIso,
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
      } else if (remoteDeleted && remoteAuthoritativelyNewer) {
        // Newer remote tombstone deletes local record cleanly.
        await txn.update(
          table,
          {
            ...remoteRow,
            'is_deleted': 1,
            if (table == 'habits' || table == 'habit_logs' || table == 'tasks')
              'last_synced_at': nowIso,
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
      } else {
        // Attempt automatic 3-way field-level merge when we have a clean base_payload.
        final mergedRow = !remoteDeleted
            ? _attemptThreeWayMerge(
                table: table,
                local: local,
                remote: remoteRow,
                pendingOutbox: pendingOutbox,
                bumpedVersion: bumpedVersion,
                mergedRevision: maxInt(localServerRev, remoteServerRev),
                nowIso: nowIso,
              )
            : null;

        if (mergedRow != null) {
          await txn.update(
            table,
            mergedRow,
            where: 'id = ? AND user_id = ?',
            whereArgs: [recordId, userId],
          );
          await _replacePendingOutboxPayload(
            txn,
            userId: userId,
            table: table,
            recordId: recordId,
            newVersion: bumpedVersion,
            newPayload: mergedRow,
          );
          resolutionLabel = 'three_way_merged';
          outcome = ConflictResolutionOutcome.keptLocalAndRequeued;
        } else if (remoteAuthoritativelyNewer) {
          // Remote edit is newer -> update local and mark outbox conflict resolved.
          await txn.update(
            table,
            {
              ...remoteRow,
              if (table == 'habits' ||
                  table == 'habit_logs' ||
                  table == 'tasks')
                'last_synced_at': nowIso,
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
      }

      await txn.insert('sync_conflicts', {
        'id': _uuid.v4(),
        'user_id': userId,
        'entity': table,
        'record_id': recordId,
        'local_payload': jsonEncode(local),
        'remote_payload': jsonEncode(remoteRow),
        'resolution': resolutionLabel,
        'detected_at': nowIso,
      });

      return outcome;
    });
    await DatabaseHelper.flushPersistence();
    return outcome;
  }

  Map<String, Object?>? _attemptThreeWayMerge({
    required String table,
    required Map<String, Object?> local,
    required Map<String, Object?> remote,
    required List<Map<String, Object?>> pendingOutbox,
    required int bumpedVersion,
    required int mergedRevision,
    required String nowIso,
  }) {
    final fields = _mergeableFields(table);
    if (fields == null) return null;

    Map<String, dynamic>? base;
    for (final row in pendingOutbox) {
      final rawBase = row['base_payload'] as String?;
      if (rawBase != null && rawBase.isNotEmpty) {
        base = jsonDecode(rawBase) as Map<String, dynamic>;
        break;
      }
    }
    if (base == null) return null;

    final merged = Map<String, Object?>.from(local);
    var anyMerged = false;

    for (final field in fields) {
      final baseVal = base[field];
      final localVal = local[field];
      final remoteVal = remote[field];
      final localChanged = localVal != baseVal;
      final remoteChanged = remoteVal != baseVal;

      if (localChanged && remoteChanged && localVal != remoteVal) {
        // Same-field collision: fall back to deterministic authority resolver.
        return null;
      }
      if (!localChanged && remoteChanged) {
        merged[field] = remoteVal;
        anyMerged = true;
      } else if (localChanged) {
        anyMerged = true;
      }
    }

    if (!anyMerged) return null;

    merged['version'] = bumpedVersion;
    merged['updated_at'] = nowIso;
    merged['sync_pending'] = 1;
    if (table == 'habits' || table == 'habit_logs' || table == 'tasks') {
      merged['server_revision'] = mergedRevision;
    }
    return merged;
  }

  static List<String>? _mergeableFields(String table) {
    switch (table) {
      case 'habits':
        return const [
          'name',
          'description',
          'color',
          'icon',
          'frequency',
          'target_count',
        ];
      case 'tasks':
        return const [
          'title',
          'description',
          'priority',
          'due_on',
          'completed_at',
          'status',
        ];
      case 'habit_logs':
        return const ['completed_at', 'note'];
      default:
        return null;
    }
  }

  Future<void> _replacePendingOutboxPayload(
    Transaction txn, {
    required String userId,
    required String table,
    required String recordId,
    required int newVersion,
    required Map<String, Object?> newPayload,
  }) async {
    await txn.update(
      'sync_outbox',
      {
        'base_version': newVersion,
        'payload': jsonEncode(newPayload),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'user_id = ? AND entity = ? AND record_id = ? AND status IN (?, ?)',
      whereArgs: [
        userId,
        table,
        recordId,
        SyncQueueStatus.pending.value,
        SyncQueueStatus.authRequired.value,
      ],
    );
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
