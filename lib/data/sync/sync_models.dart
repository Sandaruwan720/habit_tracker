import 'package:flutter/foundation.dart';

/// Server response classification returned by `apply_sync_operation`.
enum SyncApplyStatus { applied, duplicateNoop, conflict }

@immutable
class RemoteApplyResult {
  const RemoteApplyResult({
    required this.status,
    this.serverVersion,
    this.serverRow,
  });

  final SyncApplyStatus status;
  final int? serverVersion;
  final Map<String, dynamic>? serverRow;
}

@immutable
class RemotePullPage {
  const RemotePullPage({
    required this.rows,
    required this.hasMore,
    this.nextCursorUpdatedAt,
    this.nextCursorId,
  });

  final List<Map<String, dynamic>> rows;
  final bool hasMore;
  final DateTime? nextCursorUpdatedAt;
  final String? nextCursorId;
}

enum ConflictResolutionChoice { keepLocal, useCloud, autoMerge }

enum SyncRunState {
  idle,
  syncing,
  offlinePaused,
  authExpired,
  conflictDetected,
  schemaNotDeployed,
  error,
}

@immutable
class SyncCycleReport {
  const SyncCycleReport({
    required this.state,
    this.pushedCount = 0,
    this.duplicateCount = 0,
    this.pulledCount = 0,
    this.conflictCount = 0,
    this.skippedPendingCount = 0,
    this.failedCount = 0,
    this.errorMessage,
    required this.ranAt,
  });

  final SyncRunState state;
  final int pushedCount;
  final int duplicateCount;
  final int pulledCount;
  final int conflictCount;
  final int skippedPendingCount;
  final int failedCount;
  final String? errorMessage;
  final DateTime ranAt;
}

/// Abstract remote backend boundary implemented by [SupabaseRemoteSyncDataSource]
/// in production and controllable fakes in sync/conflict/two-device tests.
abstract interface class RemoteSyncDataSource {
  /// Verifies real network + authenticated server reachability (§10.5, §10.8).
  Future<bool> checkReachable();

  /// Executes an idempotent optimistic-concurrency mutation on Supabase.
  Future<RemoteApplyResult> applyOperation({
    required String operationId,
    required String entityType,
    required String entityId,
    required String operationType,
    required Map<String, dynamic> payload,
    int? baseServerVersion,
    bool forceOverwrite = false,
  });

  /// Pulls one sorted keyset page of records updated after the cursor.
  Future<RemotePullPage> pullPage({
    required String userId,
    required String entityType,
    DateTime? updatedAfter,
    String? afterId,
    int limit = 100,
  });
}

/// Canonical dependency ordering of syncable tables from roots to children.
abstract final class SyncEntityOrdering {
  static const List<String> orderedEntityTypes = [
    'user_preferences',
    'category',
    'routine',
    'habit',
    'goal',
    'habit_log',
    'goal_habit',
    'reminder',
    'achievement',
  ];

  static String? tableNameFor(String entityType) => switch (entityType) {
    'user_preferences' => 'user_preferences',
    'category' => 'categories',
    'routine' => 'routines',
    'habit' => 'habits',
    'habit_log' => 'habit_logs',
    'goal' => 'goals',
    'goal_habit' => 'goal_habits',
    'reminder' => 'reminders',
    'achievement' => 'achievements',
    _ => null,
  };
}
