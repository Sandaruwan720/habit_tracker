import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/habits/data/datasources/habits_local_datasource.dart';
import '../../features/habits/data/datasources/habits_remote_datasource.dart';
import '../../features/habits/data/models/habit_model.dart';
import '../../features/tasks/data/datasources/tasks_local_datasource.dart';
import '../../features/tasks/data/datasources/tasks_remote_datasource.dart';
import '../../features/tasks/data/models/task_model.dart';
import '../config/app_config.dart';
import '../network/connectivity_service.dart';
import '../sync/conflict_resolution_service.dart';
import '../sync/retry_handler.dart';
import '../sync/sync_outbox_item.dart';
import '../sync/sync_outbox_repository.dart';

enum SyncHealth { synced, syncing, offline, error }

enum SyncStatusKind {
  allSavedLocally,
  offline,
  pending,
  syncing,
  synced,
  failed,
}

class SyncUiState {
  const SyncUiState({
    required this.health,
    this.kind,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingCount = 0,
    this.failedCount = 0,
    this.conflictCount = 0,
  });

  final SyncHealth health;
  final SyncStatusKind? kind;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final int pendingCount;
  final int failedCount;
  final int conflictCount;

  SyncStatusKind get resolvedKind {
    if (kind != null) return kind!;
    switch (health) {
      case SyncHealth.synced:
        return pendingCount > 0 ? SyncStatusKind.pending : SyncStatusKind.synced;
      case SyncHealth.syncing:
        return SyncStatusKind.syncing;
      case SyncHealth.offline:
        return SyncStatusKind.offline;
      case SyncHealth.error:
        return SyncStatusKind.failed;
    }
  }
}

/// Orchestrates owner-scoped, transactional-outbox synchronization between SQLite and Supabase.
class SyncManager with WidgetsBindingObserver {
  SyncManager({
    required this.local,
    required this.remote,
    required this.connectivity,
    TasksLocalDatasource? tasksLocal,
    TasksRemoteDatasource? tasksRemote,
    SyncOutboxRepository? outbox,
    RetryHandler? retryHandler,
    String? Function()? userIdProvider,
    Future<bool> Function()? ensureValidSession,
    Stream<String?>? authUserIdStream,
    bool observeLifecycle = true,
  })  : tasksLocal = tasksLocal ?? TasksLocalDatasource(),
        tasksRemote = tasksRemote ?? TasksRemoteDatasource(),
        outbox = outbox ?? SyncOutboxRepository(),
        retryHandler = retryHandler ?? RetryHandler(),
        _userIdProvider = userIdProvider,
        _ensureValidSession = ensureValidSession,
        _authUserIdStream = authUserIdStream,
        _observeLifecycle = observeLifecycle;

  final HabitsLocalDatasource local;
  final HabitsRemoteDatasource remote;
  final TasksLocalDatasource tasksLocal;
  final TasksRemoteDatasource tasksRemote;
  final ConnectivityService connectivity;
  final SyncOutboxRepository outbox;
  final RetryHandler retryHandler;

  final String? Function()? _userIdProvider;
  final Future<bool> Function()? _ensureValidSession;
  final Stream<String?>? _authUserIdStream;
  final bool _observeLifecycle;

  final ValueNotifier<SyncUiState> state = ValueNotifier<SyncUiState>(
    const SyncUiState(
      health: SyncHealth.synced,
      kind: SyncStatusKind.allSavedLocally,
    ),
  );

  final StreamController<String> _remoteChangesController =
      StreamController<String>.broadcast();

  /// Fires with `userId` whenever cloud-to-local pull updates local SQLite.
  Stream<String> get onRemoteChangesApplied => _remoteChangesController.stream;

  Timer? _timer;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String?>? _customAuthSub;
  bool _isSyncing = false;
  bool _syncRequested = false;
  bool _syncRequestedForceRetry = false;
  Completer<void>? _activeSyncCompleter;
  bool _disposed = false;
  bool _lifecycleAttached = false;

  void initialize() {
    if (_observeLifecycle) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _lifecycleAttached = true;
      } catch (_) {}
    }

    connectivity.isConnected().then((online) async {
      if (_disposed) return;
      final counts = await _safeCountsForCurrentUser();
      if (!_disposed && !online) {
        state.value = SyncUiState(
          health: SyncHealth.offline,
          kind: SyncStatusKind.offline,
          pendingCount: counts.totalUnsynced,
          failedCount: counts.failed,
          conflictCount: counts.conflict,
        );
      }
    });

    if (_authUserIdStream != null) {
      _customAuthSub = _authUserIdStream.listen((uid) {
        if (uid != null) {
          _runSync();
        } else {
          state.value = const SyncUiState(
            health: SyncHealth.synced,
            kind: SyncStatusKind.allSavedLocally,
          );
        }
      });
    } else {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.initialSession ||
            data.event == AuthChangeEvent.signedIn ||
            data.event == AuthChangeEvent.tokenRefreshed) {
          _runSync();
        } else if (data.event == AuthChangeEvent.signedOut) {
          state.value = const SyncUiState(
            health: SyncHealth.synced,
            kind: SyncStatusKind.allSavedLocally,
          );
        }
      });
    }

    _connSub = connectivity.onConnectivityChanged.listen((isOnline) async {
      if (isOnline) {
        _runSync();
      } else {
        final counts = await _safeCountsForCurrentUser();
        if (_disposed) return;
        state.value = SyncUiState(
          health: SyncHealth.offline,
          kind: SyncStatusKind.offline,
          lastSyncedAt: state.value.lastSyncedAt,
          pendingCount: counts.totalUnsynced,
          failedCount: counts.failed,
          conflictCount: counts.conflict,
        );
      }
    });

    _timer = Timer.periodic(AppConfig.syncInterval, (_) => _runSync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _runSync();
    }
  }

  void dispose() {
    _disposed = true;
    if (_lifecycleAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _lifecycleAttached = false;
    }
    _timer?.cancel();
    _connSub?.cancel();
    _authSub?.cancel();
    _customAuthSub?.cancel();
    _remoteChangesController.close();
    state.dispose();
  }

  String? _currentUserId() {
    if (_userIdProvider != null) return _userIdProvider();
    try {
      final auth = Supabase.instance.client.auth;
      final userId = auth.currentUser?.id;
      final session = auth.currentSession;
      if (userId == null || session?.user.id != userId) return null;
      return userId;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _verifySession(String expectedUserId) async {
    if (_ensureValidSession != null) {
      final ok = await _ensureValidSession();
      return ok && _currentUserId() == expectedUserId;
    }
    final auth = Supabase.instance.client.auth;
    var session = auth.currentSession;
    if (session == null || session.user.id != expectedUserId) return false;
    if (session.isExpired) {
      try {
        session = (await auth.refreshSession()).session;
      } catch (_) {
        return false;
      }
      if (session == null ||
          session.isExpired ||
          session.user.id != expectedUserId) {
        return false;
      }
    }
    return true;
  }

  Future<SyncQueueCounts> _safeCountsForCurrentUser() async {
    final uid = _currentUserId();
    if (uid == null) return const SyncQueueCounts();
    try {
      return await outbox.getCounts(uid);
    } catch (_) {
      return const SyncQueueCounts();
    }
  }

  /// Refreshes local pending/offline status immediately after local writes.
  Future<void> refreshQueueState() async {
    if (_disposed || _isSyncing) return;
    final counts = await _safeCountsForCurrentUser();
    if (_disposed) return;
    final online = await connectivity.isConnected();
    if (_disposed) return;
    if (!online) {
      state.value = SyncUiState(
        health: SyncHealth.offline,
        kind: SyncStatusKind.offline,
        lastSyncedAt: state.value.lastSyncedAt,
        pendingCount: counts.totalUnsynced,
        failedCount: counts.failed,
        conflictCount: counts.conflict,
      );
      return;
    }
    if (counts.failed > 0) {
      state.value = SyncUiState(
        health: SyncHealth.error,
        kind: SyncStatusKind.failed,
        lastSyncedAt: state.value.lastSyncedAt,
        errorMessage: state.value.errorMessage,
        pendingCount: counts.totalUnsynced,
        failedCount: counts.failed,
        conflictCount: counts.conflict,
      );
    } else if (counts.pending > 0) {
      state.value = SyncUiState(
        health: SyncHealth.synced,
        kind: SyncStatusKind.pending,
        lastSyncedAt: state.value.lastSyncedAt,
        pendingCount: counts.totalUnsynced,
        failedCount: counts.failed,
        conflictCount: counts.conflict,
      );
    }
  }

  Future<void> _runSync({bool forceRetryFailed = false}) async {
    if (_disposed) return;
    final userId = _currentUserId();
    if (userId == null) return;

    if (_isSyncing) {
      _syncRequested = true;
      if (forceRetryFailed) _syncRequestedForceRetry = true;
      await _activeSyncCompleter?.future;
      return;
    }

    bool isCurrentAccount() => !_disposed && _currentUserId() == userId;

    _isSyncing = true;
    final completer = Completer<void>();
    _activeSyncCompleter = completer;
    try {
      final online = await connectivity.isConnected();
      if (!isCurrentAccount()) return;
      final initialCounts = await outbox.getCounts(userId);
      if (!isCurrentAccount()) return;

      if (!online) {
        state.value = SyncUiState(
          health: SyncHealth.offline,
          kind: SyncStatusKind.offline,
          lastSyncedAt: state.value.lastSyncedAt,
          pendingCount: initialCounts.totalUnsynced,
          failedCount: initialCounts.failed,
          conflictCount: initialCounts.conflict,
        );
        return;
      }

      if (!await _verifySession(userId)) {
        if (!isCurrentAccount()) return;
        state.value = SyncUiState(
          health: SyncHealth.error,
          kind: SyncStatusKind.failed,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: 'Session expired. Sign in again to resume sync.',
          pendingCount: initialCounts.totalUnsynced,
          failedCount: initialCounts.failed,
          conflictCount: initialCounts.conflict,
        );
        return;
      }
      if (!isCurrentAccount()) return;

      await outbox.recoverInterruptedSyncing(userId);
      if (forceRetryFailed) {
        await outbox.retryFailedAndDeferred(userId);
      }

      state.value = SyncUiState(
        health: SyncHealth.syncing,
        kind: SyncStatusKind.syncing,
        lastSyncedAt: state.value.lastSyncedAt,
        pendingCount: initialCounts.totalUnsynced,
        failedCount: initialCounts.failed,
        conflictCount: initialCounts.conflict,
      );

      // 1. Pull remote deltas first so multi-device conflicts are detected and
      //    resolved deterministically before pushing local outbox mutations.
      final pullStartedAt = DateTime.now().toUtc();
      final remoteChanged = await _pull(userId, isCurrentAccount);
      if (!isCurrentAccount()) return;

      // 2. Push remaining/winning pending outbox items in dependency order.
      final pushResult = await _pushOutbox(userId, isCurrentAccount);
      if (!isCurrentAccount()) return;

      if (pushResult.haltedOffline) {
        final counts = await outbox.getCounts(userId);
        if (!isCurrentAccount()) return;
        state.value = SyncUiState(
          health: SyncHealth.offline,
          kind: SyncStatusKind.offline,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: pushResult.lastError,
          pendingCount: counts.totalUnsynced,
          failedCount: counts.failed,
          conflictCount: counts.conflict,
        );
        return;
      }

      if (pushResult.haltedAuthExpired) {
        final counts = await outbox.getCounts(userId);
        if (!isCurrentAccount()) return;
        state.value = SyncUiState(
          health: SyncHealth.error,
          kind: SyncStatusKind.failed,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: pushResult.lastError,
          pendingCount: counts.totalUnsynced,
          failedCount: counts.failed,
          conflictCount: counts.conflict,
        );
        return;
      }

      await outbox.saveCursor(userId, pullStartedAt);
      await outbox.cleanupConfirmedSynced(userId);
      if (!isCurrentAccount()) return;

      if (remoteChanged && !_remoteChangesController.isClosed) {
        _remoteChangesController.add(userId);
      }

      final finalCounts = await outbox.getCounts(userId);
      if (!isCurrentAccount()) return;

      if (finalCounts.failed > 0 || pushResult.lastError != null) {
        state.value = SyncUiState(
          health: SyncHealth.error,
          kind: SyncStatusKind.failed,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage:
              pushResult.lastError ?? 'Some changes failed to synchronize.',
          pendingCount: finalCounts.totalUnsynced,
          failedCount: finalCounts.failed,
          conflictCount: finalCounts.conflict,
        );
      } else if (finalCounts.pending > 0) {
        state.value = SyncUiState(
          health: SyncHealth.synced,
          kind: SyncStatusKind.pending,
          lastSyncedAt: DateTime.now(),
          pendingCount: finalCounts.totalUnsynced,
          failedCount: finalCounts.failed,
          conflictCount: finalCounts.conflict,
        );
      } else {
        state.value = SyncUiState(
          health: SyncHealth.synced,
          kind: SyncStatusKind.synced,
          lastSyncedAt: DateTime.now(),
          pendingCount: 0,
          failedCount: 0,
          conflictCount: finalCounts.conflict,
        );
      }
    } catch (e) {
      if (!isCurrentAccount()) return;
      final cls = retryHandler.classify(e);
      debugPrint('[SyncManager] Sync halted (${cls.sanitizedDetail})');
      final counts = await _safeCountsForCurrentUser();
      if (!isCurrentAccount()) return;
      state.value = SyncUiState(
        health: cls.isConnectivityFailure ? SyncHealth.offline : SyncHealth.error,
        kind: cls.isConnectivityFailure
            ? SyncStatusKind.offline
            : SyncStatusKind.failed,
        lastSyncedAt: state.value.lastSyncedAt,
        errorMessage: cls.userMessage,
        pendingCount: counts.totalUnsynced,
        failedCount: counts.failed,
        conflictCount: counts.conflict,
      );
    } finally {
      _isSyncing = false;
      if (!completer.isCompleted) completer.complete();
      _activeSyncCompleter = null;
      if (_syncRequested) {
        final nextForceRetry = _syncRequestedForceRetry;
        _syncRequested = false;
        _syncRequestedForceRetry = false;
        unawaited(_runSync(forceRetryFailed: nextForceRetry));
      }
    }
  }

  Future<_PushResult> _pushOutbox(
    String userId,
    bool Function() isCurrentAccount,
  ) async {
    String? lastError;
    while (isCurrentAccount()) {
      final batch = await outbox.getDuePendingItems(userId, limit: 25);
      if (batch.isEmpty) break;

      bool madeProgress = false;
      for (final item in batch) {
        if (!isCurrentAccount()) return const _PushResult();

        // Enforce parent-child ordering: wait if parent habit is pending/failed.
        if (item.entity == 'habit_logs') {
          final habitId = item.payload['habit_id'] as String?;
          if (habitId != null &&
              await outbox.hasFailedParentHabit(userId, habitId)) {
            continue;
          }
        }

        await outbox.markSyncing(item.operationId);
        try {
          await _pushSingleItem(item);
          await outbox.markSynced(item);
          madeProgress = true;
        } catch (e) {
          final cls = retryHandler.classify(e);
          debugPrint(
            '[SyncManager] Item failed ${item.entity}:${item.recordId} (${cls.sanitizedDetail})',
          );

          if (cls.isConnectivityFailure) {
            // Reset back to immediately-due pending so connectivity restore retries right away.
            await outbox.scheduleRetry(
              item.operationId,
              retryCount: item.retryCount,
              nextRetryAt: DateTime.now().toUtc(),
              error: cls.userMessage,
            );
            return _PushResult(haltedOffline: true, lastError: cls.userMessage);
          }

          if (cls.kind == SyncFailureKind.authExpired) {
            final refreshed = await _verifySession(userId);
            if (refreshed) {
              try {
                await _pushSingleItem(item);
                await outbox.markSynced(item);
                madeProgress = true;
                continue;
              } catch (retryErr) {
                final retryCls = retryHandler.classify(retryErr);
                lastError = retryCls.userMessage;
                await outbox.scheduleRetry(
                  item.operationId,
                  retryCount: item.retryCount + 1,
                  nextRetryAt: retryHandler.nextRetryTime(item.retryCount),
                  error: retryCls.userMessage,
                );
                continue;
              }
            }
            await outbox.scheduleRetry(
              item.operationId,
              retryCount: item.retryCount,
              nextRetryAt: DateTime.now().toUtc(),
              error: cls.userMessage,
            );
            return _PushResult(
              haltedAuthExpired: true,
              lastError: cls.userMessage,
            );
          }

          lastError = cls.userMessage;
          if (retryHandler.canRetry(cls, item.retryCount)) {
            await outbox.scheduleRetry(
              item.operationId,
              retryCount: item.retryCount + 1,
              nextRetryAt: retryHandler.nextRetryTime(item.retryCount),
              error: cls.userMessage,
            );
          } else {
            await outbox.markFailed(
              item.operationId,
              retryCount: item.retryCount + 1,
              error: cls.userMessage,
            );
          }
        }
      }

      if (!madeProgress) break;
    }

    return _PushResult(lastError: lastError);
  }

  Future<void> _pushSingleItem(SyncOutboxItem item) async {
    switch (item.entity) {
      case 'habits':
        final model = HabitModel.fromMap(item.payload);
        await remote.upsertHabit(model);
        break;
      case 'habit_logs':
        final model = HabitLogModel.fromMap(item.payload);
        await remote.upsertLog(model);
        break;
      case 'tasks':
        final model = TaskModel.fromMap(item.payload);
        await tasksRemote.upsertTask(model);
        break;
      default:
        throw StateError('Unknown sync entity: ${item.entity}');
    }
  }

  Future<bool> _pull(String userId, bool Function() isCurrentAccount) async {
    var cursor = await outbox.getCursor(userId);
    if (cursor == null) {
      // One-time migration from legacy SharedPreferences cursor if present.
      try {
        final prefs = await SharedPreferences.getInstance();
        cursor = prefs.getString('${AppConfig.syncCursorKey}_$userId');
      } catch (_) {}
    }

    bool changed = false;

    final remoteHabits = await remote.getHabitsSince(cursor, userId: userId);
    for (final h in remoteHabits) {
      if (!isCurrentAccount()) return changed;
      final outcome = await local.mergeRemoteHabit(h);
      if (outcome == ConflictResolutionOutcome.inserted ||
          outcome == ConflictResolutionOutcome.updatedFromRemote ||
          outcome == ConflictResolutionOutcome.acceptedRemoteTombstone) {
        changed = true;
      }
    }

    final remoteLogs = await remote.getLogsSince(cursor, userId: userId);
    for (final l in remoteLogs) {
      if (!isCurrentAccount()) return changed;
      final outcome = await local.mergeRemoteLog(l);
      if (outcome == ConflictResolutionOutcome.inserted ||
          outcome == ConflictResolutionOutcome.updatedFromRemote ||
          outcome == ConflictResolutionOutcome.acceptedRemoteTombstone) {
        changed = true;
      }
    }

    try {
      final remoteTasks =
          await tasksRemote.getTasksSince(cursor, userId: userId);
      for (final t in remoteTasks) {
        if (!isCurrentAccount()) return changed;
        final outcome = await tasksLocal.mergeRemoteTask(t);
        if (outcome == ConflictResolutionOutcome.inserted ||
            outcome == ConflictResolutionOutcome.updatedFromRemote ||
            outcome == ConflictResolutionOutcome.acceptedRemoteTombstone) {
          changed = true;
        }
      }
    } catch (e) {
      final cls = retryHandler.classify(e);
      if (cls.kind != SyncFailureKind.missingTable) rethrow;
    }

    return changed;
  }

  Future<void> syncNow({bool forceRetryFailed = false}) =>
      _runSync(forceRetryFailed: forceRetryFailed);
}

class _PushResult {
  const _PushResult({
    this.haltedOffline = false,
    this.haltedAuthExpired = false,
    this.lastError,
  });

  final bool haltedOffline;
  final bool haltedAuthExpired;
  final String? lastError;
}
