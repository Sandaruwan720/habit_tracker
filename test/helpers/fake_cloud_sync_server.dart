import 'dart:async';

import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/sync/sync_models.dart';

/// Stateful in-memory cloud backend accurately modeling Phase 4 Postgres tables,
/// owner-only RLS policies, `sync_operations` idempotency, optimistic version
/// checks, tombstones, keyset pagination, and failure injection for tests.
class FakeCloudSyncServer {
  FakeCloudSyncServer({String? initialAuthenticatedUserId})
    : authenticatedUserId = initialAuthenticatedUserId;

  String? authenticatedUserId;
  bool isOnline = true;
  bool authExpired = false;
  bool timeoutAfterNextCommit = false;
  AppFailure? nextCheckReachableError;
  AppFailure? nextApplyError;

  final Map<String, Map<String, Map<String, dynamic>>> tables = {
    'user_preferences': {},
    'categories': {},
    'routines': {},
    'habits': {},
    'habit_logs': {},
    'goals': {},
    'goal_habits': {},
    'reminders': {},
    'achievements': {},
  };

  /// Per-user ledger: `userId -> operationId -> savedResponseMap`
  final Map<String, Map<String, Map<String, dynamic>>> syncOperations = {};

  int _clockCounter = 0;

  DateTime _nextServerNow() {
    _clockCounter++;
    return DateTime.utc(2026, 12, 19, 12, 0, _clockCounter);
  }

  RemoteSyncDataSource clientFor({String? initialAuthenticatedUserId}) {
    authenticatedUserId ??= initialAuthenticatedUserId;
    return _FakeRemoteClient(this);
  }

  List<Map<String, dynamic>> rowsFor(String userId, String entityType) {
    final tableName = SyncEntityOrdering.tableNameFor(entityType);
    final table = (tableName == null ? null : tables[tableName]) ?? const {};
    return table.values
        .where((r) => r['user_id'] == userId)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
  }
}

class _FakeRemoteClient implements RemoteSyncDataSource {
  _FakeRemoteClient(this._server);

  final FakeCloudSyncServer _server;

  String _requireAuth() {
    if (_server.authExpired || _server.authenticatedUserId == null) {
      throw const AuthenticationFailure(
        userMessage: 'Session expired.',
        debugCode: 'TEST_AUTH_EXPIRED',
      );
    }
    return _server.authenticatedUserId!;
  }

  @override
  Future<bool> checkReachable() async {
    if (_server.nextCheckReachableError != null) {
      throw _server.nextCheckReachableError!;
    }
    if (!_server.isOnline) {
      throw TimeoutException('Simulated offline network');
    }
    _requireAuth();
    return true;
  }

  @override
  Future<RemoteApplyResult> applyOperation({
    required String operationId,
    required String entityType,
    required String entityId,
    required String operationType,
    required Map<String, dynamic> payload,
    int? baseServerVersion,
    bool forceOverwrite = false,
  }) async {
    if (!_server.isOnline) {
      throw TimeoutException('Simulated network outage during push');
    }
    final uid = _requireAuth();
    if (_server.nextApplyError != null) {
      throw _server.nextApplyError!;
    }

    // Strict ownership enforcement (mirrors RLS + RPC ownership check).
    if (payload['user_id'] != uid) {
      throw const PermissionFailure(
        userMessage: 'Ownership verification failed.',
        debugCode: 'RLS_DENIED_42501',
      );
    }

    final userOps = _server.syncOperations.putIfAbsent(uid, () => {});
    final prior = userOps[operationId];
    if (prior != null) {
      final ver = (prior['version'] as num?)?.toInt();
      return RemoteApplyResult(
        status: SyncApplyStatus.duplicateNoop,
        serverVersion: ver,
        serverRow: Map<String, dynamic>.from(prior),
      );
    }

    final tableName = SyncEntityOrdering.tableNameFor(entityType);
    final table = tableName == null ? null : _server.tables[tableName];
    if (table == null) {
      throw const ValidationFailure(
        userMessage: 'Unsupported entity type.',
        debugCode: '22023',
      );
    }

    // Cross-user FK validation.
    if (entityType == 'habit_log') {
      final habitId = payload['habit_id'] as String?;
      final parentHabit = _server.tables['habits']?[habitId];
      if (parentHabit == null || parentHabit['user_id'] != uid) {
        throw const PermissionFailure(
          userMessage: 'Habit log parent belongs to another user.',
          debugCode: 'RLS_DENIED_42501',
        );
      }
    }
    if (entityType == 'habit') {
      final catId = payload['category_id'] as String?;
      if (catId != null) {
        final cat = _server.tables['categories']?[catId];
        if (cat == null || cat['user_id'] != uid) {
          throw const PermissionFailure(
            userMessage: 'Category belongs to another user.',
            debugCode: 'RLS_DENIED_42501',
          );
        }
      }
    }

    final existing = table[entityId];
    if (existing != null && existing['user_id'] != uid) {
      throw const PermissionFailure(
        userMessage: 'Entity ID belongs to another user.',
        debugCode: 'RLS_DENIED_42501',
      );
    }

    final opUpper = operationType.toUpperCase();
    if (existing != null &&
        !forceOverwrite &&
        (opUpper == 'UPDATE' || opUpper == 'DELETE')) {
      final existingVer = (existing['version'] as num?)?.toInt() ?? 1;
      if (baseServerVersion != null && existingVer != baseServerVersion) {
        return RemoteApplyResult(
          status: SyncApplyStatus.conflict,
          serverVersion: existingVer,
          serverRow: Map<String, dynamic>.from(existing),
        );
      }
    }

    final existingVer = (existing?['version'] as num?)?.toInt();
    final nextVer = existingVer != null
        ? existingVer + 1
        : ((payload['version'] as num?)?.toInt() ?? 1);
    final serverNow = _server._nextServerNow();

    final saved = Map<String, dynamic>.from(payload)
      ..['user_id'] = uid
      ..['version'] = nextVer
      ..['updated_at'] = serverNow.toIso8601String();
    if (opUpper == 'DELETE' && saved['deleted_at'] == null) {
      saved['deleted_at'] = serverNow.toIso8601String();
    }

    table[entityId] = saved;
    userOps[operationId] = Map<String, dynamic>.from(saved);

    if (_server.timeoutAfterNextCommit) {
      _server.timeoutAfterNextCommit = false;
      throw TimeoutException('Network dropped AFTER server commit');
    }

    return RemoteApplyResult(
      status: SyncApplyStatus.applied,
      serverVersion: nextVer,
      serverRow: Map<String, dynamic>.from(saved),
    );
  }

  @override
  Future<RemotePullPage> pullPage({
    required String userId,
    required String entityType,
    DateTime? updatedAfter,
    String? afterId,
    int limit = 100,
  }) async {
    if (!_server.isOnline) {
      throw TimeoutException('Simulated offline network during pull');
    }
    final uid = _requireAuth();
    // RLS strict tenant check: cannot pull another user's records.
    if (userId != uid) {
      return const RemotePullPage(rows: [], hasMore: false);
    }

    final tableName = SyncEntityOrdering.tableNameFor(entityType);
    final table =
        (tableName == null ? null : _server.tables[tableName]) ?? const {};
    final matching = table.values
        .where((row) {
          if (row['user_id'] != uid) return false;
          if (updatedAfter == null) return true;
          final rowTs = DateTime.parse(row['updated_at'] as String).toUtc();
          final rowId = row['id'] as String;
          if (afterId != null && afterId.isNotEmpty) {
            return rowTs.isAfter(updatedAfter.toUtc()) ||
                (rowTs.isAtSameMomentAs(updatedAfter.toUtc()) &&
                    rowId.compareTo(afterId) > 0);
          }
          return rowTs.isAfter(updatedAfter.toUtc());
        })
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    matching.sort((a, b) {
      final tsA = DateTime.parse(a['updated_at'] as String).toUtc();
      final tsB = DateTime.parse(b['updated_at'] as String).toUtc();
      final cmp = tsA.compareTo(tsB);
      if (cmp != 0) return cmp;
      return (a['id'] as String).compareTo(b['id'] as String);
    });

    final hasMore = matching.length > limit;
    final page = hasMore ? matching.take(limit).toList() : matching;

    DateTime? nextUpdatedAt;
    String? nextId;
    if (page.isNotEmpty) {
      nextUpdatedAt = DateTime.parse(page.last['updated_at'] as String).toUtc();
      nextId = page.last['id'] as String;
    }

    return RemotePullPage(
      rows: page,
      hasMore: hasMore,
      nextCursorUpdatedAt: nextUpdatedAt,
      nextCursorId: nextId,
    );
  }
}
