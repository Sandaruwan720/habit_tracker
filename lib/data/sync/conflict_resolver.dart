import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:uuid/uuid.dart';

class PushConflictOutcome {
  const PushConflictOutcome({
    required this.autoResolved,
    this.conflictRecordId,
  });

  final bool autoResolved;
  final String? conflictRecordId;
}

/// Deterministic conflict detection and resolution engine (§10.6).
/// Never silently discards user data: merges only when fields match or differ
/// on safely additive optional attributes, and otherwise records explicit
/// [ConflictRecords] rows for user/deterministic resolution.
class ConflictResolver {
  ConflictResolver(this._outboxDao, this._store, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final OutboxDao _outboxDao;
  final SyncLocalStore _store;
  final Uuid _uuid;

  static const Set<String> _metadataKeys = {
    'version',
    'created_at',
    'updated_at',
    'synced_at',
    'operation_id',
  };

  static const Set<String> _safeOptionalFillKeys = {
    'description',
    'notes',
    'note',
    'unit',
    'reminder_config',
  };

  Future<PushConflictOutcome> handlePushConflict({
    required OutboxOperation operation,
    required Map<String, dynamic> localPayload,
    required Map<String, dynamic>? serverRow,
    required int? serverVersion,
  }) async {
    if (serverRow == null) {
      final conflictId = await _persistConflict(
        operation: operation,
        localPayload: localPayload,
        serverRow: const {},
        serverVersion: serverVersion,
      );
      return PushConflictOutcome(
        autoResolved: false,
        conflictRecordId: conflictId,
      );
    }

    // 1. If semantic fields already converged (e.g., identical deletion or edit
    // applied via another path), reconcile quietly without bothering the user.
    if (areSemanticallyEqual(localPayload, serverRow)) {
      await _store.acknowledgePushOperation(
        userId: operation.userId,
        operationId: operation.operationId,
        entityType: operation.entityType,
        entityId: operation.entityId,
        serverRow: serverRow,
        serverVersion: serverVersion,
      );
      return const PushConflictOutcome(autoResolved: true);
    }

    // 2. Deterministic safe non-destructive merge: only when neither side
    // deleted the record and the sole difference is an optional text/unit field
    // present on one side and absent on the other.
    final safeMerge = trySafeNonOverlappingMerge(localPayload, serverRow);
    if (safeMerge != null) {
      final tempConflictId = _uuid.v4();
      final conflictRow = ConflictRecord(
        id: tempConflictId,
        userId: operation.userId,
        entityType: operation.entityType,
        entityId: operation.entityId,
        localPayloadJson: jsonEncode(localPayload),
        remotePayloadJson: jsonEncode(serverRow),
        localVersion: _asInt(localPayload['version']),
        remoteVersion: serverVersion,
        resolutionStatus: 'unresolved',
        resolutionDetail: null,
        createdAt: DateTime.now().toUtc(),
        resolvedAt: null,
      );
      await _store.queueConflictUpdate(
        userId: operation.userId,
        conflict: conflictRow,
        mergedPayload: safeMerge,
        baseServerVersion: serverVersion,
        operationId: _uuid.v4(),
        resolutionStatus: 'auto_merged',
        resolutionDetail: 'Safely merged non-overlapping optional fields.',
      );
      return const PushConflictOutcome(autoResolved: true);
    }

    // 3. True overlapping conflict -> preserve both snapshots & ask user.
    final conflictId = await _persistConflict(
      operation: operation,
      localPayload: localPayload,
      serverRow: serverRow,
      serverVersion: serverVersion,
    );
    return PushConflictOutcome(
      autoResolved: false,
      conflictRecordId: conflictId,
    );
  }

  Future<void> resolveConflict({
    required String userId,
    required String conflictId,
    required ConflictResolutionChoice choice,
  }) async {
    final conflict = await _outboxDao.getConflictById(userId, conflictId);
    if (conflict == null) {
      throw const ValidationFailure(
        userMessage: 'Conflict record was not found for this account.',
        debugCode: 'CONFLICT_NOT_FOUND',
      );
    }

    final localMap = _decodeJsonMap(conflict.localPayloadJson);
    final remoteMap = _decodeJsonMap(conflict.remotePayloadJson);

    switch (choice) {
      case ConflictResolutionChoice.useCloud:
        await _store.applyCloudResolution(
          userId: userId,
          conflict: conflict,
          remotePayload: remoteMap,
        );

      case ConflictResolutionChoice.keepLocal:
        await _store.queueConflictUpdate(
          userId: userId,
          conflict: conflict,
          mergedPayload: localMap,
          baseServerVersion:
              _asInt(remoteMap['version']) ?? conflict.remoteVersion,
          operationId: _uuid.v4(),
          resolutionStatus: 'resolved_keep_local',
          resolutionDetail: 'User selected local device edits.',
        );

      case ConflictResolutionChoice.autoMerge:
        final merged = buildDeterministicMerge(localMap, remoteMap);
        await _store.queueConflictUpdate(
          userId: userId,
          conflict: conflict,
          mergedPayload: merged,
          baseServerVersion:
              _asInt(remoteMap['version']) ?? conflict.remoteVersion,
          operationId: _uuid.v4(),
          resolutionStatus: 'resolved_auto_merge',
          resolutionDetail: 'Merged local and cloud fields deterministically.',
        );
    }
  }

  Future<String> _persistConflict({
    required OutboxOperation operation,
    required Map<String, dynamic> localPayload,
    required Map<String, dynamic> serverRow,
    required int? serverVersion,
  }) async {
    final existingList = await _outboxDao.getUnresolvedConflicts(
      operation.userId,
    );
    final existing = existingList
        .where(
          (c) =>
              c.entityType == operation.entityType &&
              c.entityId == operation.entityId,
        )
        .firstOrNull;

    final conflictId = existing?.id ?? _uuid.v4();
    await _outboxDao.upsertConflictRecord(
      ConflictRecordsCompanion(
        id: Value(conflictId),
        userId: Value(operation.userId),
        entityType: Value(operation.entityType),
        entityId: Value(operation.entityId),
        localPayloadJson: Value(jsonEncode(localPayload)),
        remotePayloadJson: Value(jsonEncode(serverRow)),
        localVersion: Value(_asInt(localPayload['version'])),
        remoteVersion: Value(serverVersion ?? _asInt(serverRow['version'])),
        resolutionStatus: const Value('unresolved'),
        resolutionDetail: const Value(
          'Conflicting edits detected across devices (server version advanced).',
        ),
        createdAt: Value(existing?.createdAt ?? DateTime.now().toUtc()),
      ),
    );
    await _outboxDao.markConflict(
      operationId: operation.operationId,
      errorMessage:
          'Sync conflict detected (${operation.entityType}): resolve in Settings.',
    );
    return conflictId;
  }

  static bool areSemanticallyEqual(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final normLocal = _normalizeForCompare(local);
    final normRemote = _normalizeForCompare(remote);
    if (normLocal.length != normRemote.length) {
      return false;
    }
    for (final entry in normLocal.entries) {
      if (!_deepEquals(entry.value, normRemote[entry.key])) {
        return false;
      }
    }
    return true;
  }

  /// Merges [local] and [remote] automatically ONLY when neither side deleted
  /// the record and every differing key is an optional annotation/unit field
  /// where one side holds a non-empty value and the other is empty/null.
  static Map<String, dynamic>? trySafeNonOverlappingMerge(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final localDeleted = local['deleted_at'] != null;
    final remoteDeleted = remote['deleted_at'] != null;
    if (localDeleted || remoteDeleted) {
      return null;
    }

    final normLocal = _normalizeForCompare(local);
    final normRemote = _normalizeForCompare(remote);
    final allKeys = {...normLocal.keys, ...normRemote.keys};
    final merged = Map<String, dynamic>.from(remote);
    var hasSafeDiff = false;

    for (final key in allKeys) {
      final lv = normLocal[key];
      final rv = normRemote[key];
      if (_deepEquals(lv, rv)) {
        continue;
      }
      if (!_safeOptionalFillKeys.contains(key)) {
        return null;
      }
      final lEmpty = lv == null || lv.toString().trim().isEmpty;
      final rEmpty = rv == null || rv.toString().trim().isEmpty;
      if (lEmpty && !rEmpty) {
        merged[key] = remote[key];
        hasSafeDiff = true;
      } else if (!lEmpty && rEmpty) {
        merged[key] = local[key];
        hasSafeDiff = true;
      } else {
        // Both modified the same optional field differently -> genuine conflict.
        return null;
      }
    }

    return hasSafeDiff ? merged : null;
  }

  /// User-requested deterministic merge preferring active non-null fields and
  /// newer timestamps when fields differ.
  static Map<String, dynamic> buildDeterministicMerge(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final localUpdated = DateTime.tryParse(
      local['updated_at']?.toString() ?? '',
    );
    final remoteUpdated = DateTime.tryParse(
      remote['updated_at']?.toString() ?? '',
    );
    final preferLocal =
        localUpdated != null &&
        (remoteUpdated == null || !localUpdated.isBefore(remoteUpdated));

    final base = Map<String, dynamic>.from(preferLocal ? local : remote);
    final fallback = preferLocal ? remote : local;

    for (final key in _safeOptionalFillKeys) {
      final currentVal = base[key];
      final fallbackVal = fallback[key];
      if ((currentVal == null || currentVal.toString().trim().isEmpty) &&
          fallbackVal != null &&
          fallbackVal.toString().trim().isNotEmpty) {
        base[key] = fallbackVal;
      }
    }
    return base;
  }

  static Map<String, dynamic> _normalizeForCompare(Map<String, dynamic> map) {
    final out = <String, dynamic>{};
    for (final entry in map.entries) {
      if (_metadataKeys.contains(entry.key)) {
        continue;
      }
      var val = entry.value;
      if (entry.key == 'schedule_json' && val is String) {
        try {
          val = jsonDecode(val);
        } catch (_) {}
      }
      if ((entry.key == 'start_date' ||
              entry.key == 'end_date' ||
              entry.key == 'due_date' ||
              entry.key == 'local_date') &&
          val is String &&
          val.length >= 10) {
        val = val.substring(0, 10);
      }
      if ((entry.key == 'deleted_at' || entry.key == 'occurred_at') &&
          val is String) {
        final parsed = DateTime.tryParse(val);
        if (parsed != null) {
          val = parsed.toUtc().millisecondsSinceEpoch;
        }
      }
      if (val is num) {
        val = val.toDouble();
      }
      out[entry.key] = val;
    }
    return out;
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (a == b) return true;
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) {
          return false;
        }
      }
      return true;
    }
    return false;
  }

  static Map<String, dynamic> _decodeJsonMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  static int? _asInt(Object? raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString());
  }
}
