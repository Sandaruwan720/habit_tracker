import 'dart:async';

import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Production Supabase PostgREST / RPC implementation of [RemoteSyncDataSource].
class SupabaseRemoteSyncDataSource implements RemoteSyncDataSource {
  SupabaseRemoteSyncDataSource(
    this._client, {
    this.requestTimeout = const Duration(seconds: 20),
  });

  final SupabaseClient _client;
  final Duration requestTimeout;

  @override
  Future<bool> checkReachable() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      throw const AuthenticationFailure(
        userMessage: 'Your session has expired. Sign in to resume cloud sync.',
        debugCode: 'SYNC_NO_SESSION',
      );
    }
    if (session.isExpired) {
      try {
        await _client.auth.refreshSession().timeout(requestTimeout);
      } catch (error) {
        throw SupabaseClientService.mapError(error);
      }
    }

    try {
      await _client
          .from('profiles')
          .select('id')
          .eq('id', session.user.id)
          .limit(1)
          .timeout(requestTimeout);
      return true;
    } catch (error) {
      throw _mapSyncError(error);
    }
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
    try {
      final raw = await _client
          .rpc<dynamic>(
            'apply_sync_operation',
            params: {
              'p_operation_id': operationId,
              'p_entity_type': entityType,
              'p_entity_id': entityId,
              'p_operation_type': operationType,
              'p_payload': payload,
              'p_base_server_version': baseServerVersion,
              'p_force_overwrite': forceOverwrite,
            },
          )
          .timeout(requestTimeout);

      if (raw is! Map) {
        throw const SyncFailure(
          userMessage: 'Unexpected response format from cloud sync RPC.',
          debugCode: 'SYNC_RPC_INVALID_SHAPE',
        );
      }

      final map = Map<String, dynamic>.from(raw);
      final statusStr = (map['status'] as String?) ?? 'applied';
      final status = switch (statusStr) {
        'duplicate_noop' => SyncApplyStatus.duplicateNoop,
        'conflict' => SyncApplyStatus.conflict,
        _ => SyncApplyStatus.applied,
      };
      final rawVersion = map['server_version'];
      final serverVersion = rawVersion is num ? rawVersion.toInt() : null;
      final serverRowRaw = map['server_row'];
      final serverRow = serverRowRaw is Map
          ? Map<String, dynamic>.from(serverRowRaw)
          : null;

      return RemoteApplyResult(
        status: status,
        serverVersion: serverVersion,
        serverRow: serverRow,
      );
    } catch (error) {
      throw _mapSyncError(error);
    }
  }

  @override
  Future<RemotePullPage> pullPage({
    required String userId,
    required String entityType,
    DateTime? updatedAfter,
    String? afterId,
    int limit = 100,
  }) async {
    final tableName = SyncEntityOrdering.tableNameFor(entityType);
    if (tableName == null) {
      throw ValidationFailure(
        userMessage: 'Unsupported sync entity type: $entityType.',
        debugCode: 'SYNC_UNSUPPORTED_ENTITY',
      );
    }

    try {
      var query = _client.from(tableName).select().eq('user_id', userId);

      if (updatedAfter != null) {
        final iso = updatedAfter.toUtc().toIso8601String();
        if (afterId != null && afterId.isNotEmpty) {
          query = query.or(
            'updated_at.gt.$iso,and(updated_at.eq.$iso,id.gt.$afterId)',
          );
        } else {
          query = query.gt('updated_at', iso);
        }
      }

      final rawList = await query
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .limit(limit + 1)
          .timeout(requestTimeout);

      final allRows = rawList
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);

      final hasMore = allRows.length > limit;
      final pageRows = hasMore
          ? allRows.take(limit).toList(growable: false)
          : allRows;

      DateTime? nextUpdatedAt;
      String? nextId;
      if (pageRows.isNotEmpty) {
        final last = pageRows.last;
        final rawTs = last['updated_at']?.toString();
        nextUpdatedAt = rawTs == null
            ? null
            : DateTime.tryParse(rawTs)?.toUtc();
        nextId = last['id']?.toString();
      }

      return RemotePullPage(
        rows: pageRows,
        hasMore: hasMore,
        nextCursorUpdatedAt: nextUpdatedAt,
        nextCursorId: nextId,
      );
    } catch (error) {
      throw _mapSyncError(error);
    }
  }

  static AppFailure _mapSyncError(Object error) {
    if (error is PostgrestException &&
        (error.code == 'PGRST202' || error.code == 'PGRST205')) {
      return ConfigurationFailure(
        userMessage: 'Phase 4 cloud sync tables or RPC are not deployed on Supabase yet. Run migration 202612190001 in SQL Editor.',
        debugCode: 'SYNC_SCHEMA_MISSING_${error.code}',
        cause: error,
      );
    }
    return SupabaseClientService.mapError(error);
  }
}
