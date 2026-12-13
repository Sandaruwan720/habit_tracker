import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/habits/data/datasources/habits_local_datasource.dart';
import '../../features/habits/data/datasources/habits_remote_datasource.dart';
import '../../features/habits/data/models/habit_model.dart';
import '../../features/profile/data/datasources/profile_local_datasource.dart';
import '../../features/profile/data/datasources/profile_remote_datasource.dart';
import '../../features/profile/data/models/user_profile_model.dart';
import '../../features/profile/data/services/avatar_image_service.dart';
import '../../features/settings/data/datasources/preferences_local_datasource.dart';
import '../../features/settings/data/datasources/preferences_remote_datasource.dart';
import '../../features/settings/data/models/user_preferences_model.dart';
import '../../features/tasks/data/datasources/tasks_local_datasource.dart';
import '../../features/tasks/data/datasources/tasks_remote_datasource.dart';
import '../../features/tasks/data/models/task_model.dart';
import '../config/app_config.dart';
import '../database/database_helper.dart';
import '../network/connectivity_service.dart';
import '../sync/conflict_resolution_service.dart';
import '../sync/retry_handler.dart';
import '../sync/sync_outbox_item.dart';
import '../sync/sync_outbox_repository.dart';

enum SyncHealth { synced, syncing, offline, error }

enum SyncStatusKind {
  saving,
  allSavedLocally,
  offline,
  pending,
  syncing,
  synced,
  failed,
  authRequired,
  localSaveFailed,
}

class SupabaseHealthResult {
  const SupabaseHealthResult({
    required this.isConnected,
    required this.isAuthenticated,
    required this.habitsReachable,
    required this.preferencesReachable,
    required this.statusMessage,
    required this.checkedAt,
    this.userId,
    this.latencyMs,
  });

  final bool isConnected;
  final bool isAuthenticated;
  final bool habitsReachable;
  final bool preferencesReachable;
  final String statusMessage;
  final DateTime checkedAt;
  final String? userId;
  final int? latencyMs;
}

class SyncUiState {
  const SyncUiState({
    required this.health,
    this.kind,
    this.lastSyncedAt,
    this.errorMessage,
    this.localErrorMessage,
    this.pendingCount = 0,
    this.failedCount = 0,
    this.conflictCount = 0,
    this.wifiOnlyPaused = false,
  });

  final SyncHealth health;
  final SyncStatusKind? kind;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final String? localErrorMessage;
  final int pendingCount;
  final int failedCount;
  final int conflictCount;
  final bool wifiOnlyPaused;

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
    ProfileLocalDatasource? profileLocal,
    ProfileRemoteDatasource? profileRemote,
    PreferencesLocalDatasource? preferencesLocal,
    PreferencesRemoteDatasource? preferencesRemote,
    AvatarImageService? avatarService,
    SyncOutboxRepository? outbox,
    RetryHandler? retryHandler,
    this._userIdProvider,
    this._ensureValidSession,
    this._authUserIdStream,
    this._observeLifecycle = true,
    this.enableRealtime = true,
  }) : tasksLocal = tasksLocal ?? TasksLocalDatasource(),
        tasksRemote = tasksRemote ?? TasksRemoteDatasource(),
        profileLocal = profileLocal ?? ProfileLocalDatasource(),
        profileRemote = profileRemote ?? ProfileRemoteDatasource(),
        preferencesLocal = preferencesLocal ?? PreferencesLocalDatasource(),
        preferencesRemote = preferencesRemote ?? PreferencesRemoteDatasource(),
        avatarService = avatarService ?? AvatarImageService(),
        outbox = outbox ?? SyncOutboxRepository(),
        retryHandler = retryHandler ?? RetryHandler();

  final HabitsLocalDatasource local;
  final HabitsRemoteDatasource remote;
  final TasksLocalDatasource tasksLocal;
  final TasksRemoteDatasource tasksRemote;
  final ProfileLocalDatasource profileLocal;
  final ProfileRemoteDatasource profileRemote;
  final PreferencesLocalDatasource preferencesLocal;
  final PreferencesRemoteDatasource preferencesRemote;
  final AvatarImageService avatarService;
  final ConnectivityService connectivity;
  final SyncOutboxRepository outbox;
  final RetryHandler retryHandler;
  final bool enableRealtime;
  bool autoSyncEnabled = true;
  bool wifiOnlySync = false;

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
  Timer? _debounceTimer;
  Completer<void>? _debounceCompleter;
  RealtimeChannel? _realtimeChannel;
  String? _realtimeUserId;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String?>? _customAuthSub;
  bool _isSyncing = false;
  bool _syncRequested = false;
  bool _syncRequestedForceRetry = false;
  bool _syncRequestedManual = false;
  Completer<void>? _activeSyncCompleter;
  final Set<String> _startupFailedRecoveredUsers = {};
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
          _attachRealtime(uid);
          _runSync();
        } else {
          _detachRealtime();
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
          final uid = _currentUserId();
          if (uid != null) _attachRealtime(uid);
          _runSync();
        } else if (data.event == AuthChangeEvent.signedOut) {
          _detachRealtime();
          state.value = const SyncUiState(
            health: SyncHealth.synced,
            kind: SyncStatusKind.allSavedLocally,
          );
        }
      });
      final initialUid = _currentUserId();
      if (initialUid != null) {
        _attachRealtime(initialUid);
      }
    }

    _connSub = connectivity.onConnectivityChanged.listen((isOnline) async {
      if (isOnline) {
        _runSync(manual: false);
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

    _timer = Timer.periodic(
      AppConfig.syncInterval,
      (_) {
        if (autoSyncEnabled) _runSync();
      },
    );
  }

  void _attachRealtime(String userId) {
    if (!enableRealtime || !_observeLifecycle || _disposed) return;
    if (_realtimeUserId == userId && _realtimeChannel != null) return;
    _detachRealtime();
    try {
      final client = Supabase.instance.client;
      _realtimeUserId = userId;
      final channel = client.channel('sync_user_$userId');
      for (final table in const ['habits', 'habit_logs', 'tasks']) {
        channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) => scheduleSync(),
        );
      }
      channel.subscribe();
      _realtimeChannel = channel;
    } catch (e) {
      debugPrint('[SyncManager] Realtime setup skipped: $e');
    }
  }

  void _detachRealtime() {
    final ch = _realtimeChannel;
    _realtimeChannel = null;
    _realtimeUserId = null;
    if (ch != null) {
      try {
        Supabase.instance.client.removeChannel(ch);
      } catch (_) {}
    }
  }

  /// Debounces rapid local or Realtime triggers into a single sync pass.
  Future<void> scheduleSync({
    Duration debounce = const Duration(milliseconds: 500),
  }) {
    if (_disposed || !autoSyncEnabled) return Future<void>.value();
    final completer = _debounceCompleter ??= Completer<void>();
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () async {
      _debounceTimer = null;
      _debounceCompleter = null;
      try {
        await _runSync(manual: false);
      } finally {
        if (!completer.isCompleted) completer.complete();
      }
    });
    return completer.future;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && autoSyncEnabled) {
      scheduleSync(debounce: const Duration(milliseconds: 200));
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_lifecycleAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _lifecycleAttached = false;
    }
    _timer?.cancel();
    _debounceTimer?.cancel();
    final pendingDebounce = _debounceCompleter;
    _debounceCompleter = null;
    if (pendingDebounce != null && !pendingDebounce.isCompleted) {
      pendingDebounce.complete();
    }
    _detachRealtime();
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

  /// Marks an in-progress local database transaction before commit/flush completes.
  void recordLocalSaveStart() {
    if (_disposed || _isSyncing) return;
    final current = state.value;
    state.value = SyncUiState(
      health: current.health,
      kind: SyncStatusKind.saving,
      lastSyncedAt: current.lastSyncedAt,
      errorMessage: current.errorMessage,
      pendingCount: current.pendingCount,
      failedCount: current.failedCount,
      conflictCount: current.conflictCount,
      wifiOnlyPaused: current.wifiOnlyPaused,
    );
  }

  /// Marks a successful local SQLite write immediately so the UI shows
  /// local save status rather than stale cloud-synced status until confirmed.
  Future<void> recordLocalSaveSuccess() async {
    if (_disposed) return;
    DatabaseHelper.recordLocalSaveTimestamp();
    final counts = await _safeCountsForCurrentUser();
    if (_disposed || _isSyncing) return;
    final online = await connectivity.isConnected();
    if (_disposed || _isSyncing) return;
    final current = state.value;
    state.value = SyncUiState(
      health: !online
          ? SyncHealth.offline
          : (counts.failed > 0 ? SyncHealth.error : SyncHealth.synced),
      kind: !online
          ? SyncStatusKind.offline
          : (counts.failed > 0
              ? SyncStatusKind.failed
              : SyncStatusKind.pending),
      lastSyncedAt: current.lastSyncedAt,
      errorMessage: current.errorMessage,
      pendingCount: counts.totalUnsynced,
      failedCount: counts.failed,
      conflictCount: counts.conflict,
    );
  }

  /// Records a genuine local SQLite persistence failure so the UI never shows
  /// a false "Saved locally" or "All changes synced" indicator.
  void recordLocalSaveFailure(Object error) {
    if (_disposed) return;
    debugPrint('[SyncManager] Local persistence failed: $error');
    final current = state.value;
    state.value = SyncUiState(
      health: current.health,
      kind: SyncStatusKind.localSaveFailed,
      lastSyncedAt: current.lastSyncedAt,
      errorMessage: current.errorMessage,
      localErrorMessage: 'Unable to save changes on this device.',
      pendingCount: current.pendingCount,
      failedCount: current.failedCount,
      conflictCount: current.conflictCount,
    );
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

  Future<void> _runSync({
    bool forceRetryFailed = false,
    bool manual = false,
  }) async {
    if (_disposed) return;
    if (!manual && !autoSyncEnabled) return;
    final userId = _currentUserId();
    if (userId == null) return;

    if (_isSyncing) {
      _syncRequested = true;
      if (forceRetryFailed) _syncRequestedForceRetry = true;
      if (manual) _syncRequestedManual = true;
      await _activeSyncCompleter?.future;
      return;
    }

    bool isCurrentAccount() => !_disposed && _currentUserId() == userId;

    _isSyncing = true;
    final completer = Completer<void>();
    _activeSyncCompleter = completer;
    var nextForceRetry = forceRetryFailed;
    var nextManual = manual;
    try {
      do {
        _syncRequested = false;
        _syncRequestedForceRetry = false;
        _syncRequestedManual = false;
        await _executeSyncPass(
          userId: userId,
          forceRetryFailed: nextForceRetry,
          manual: nextManual,
          isCurrentAccount: isCurrentAccount,
        );
        nextForceRetry = _syncRequestedForceRetry;
        nextManual = _syncRequestedManual;
      } while (_syncRequested && isCurrentAccount());
    } finally {
      _isSyncing = false;
      _syncRequested = false;
      _syncRequestedForceRetry = false;
      _syncRequestedManual = false;
      if (!completer.isCompleted) completer.complete();
      _activeSyncCompleter = null;
    }
  }

  Future<void> _executeSyncPass({
    required String userId,
    required bool forceRetryFailed,
    required bool manual,
    required bool Function() isCurrentAccount,
  }) async {
    final hadLocalSaveFailure =
        !forceRetryFailed &&
        state.value.resolvedKind == SyncStatusKind.localSaveFailed;
    final preservedLocalError =
        hadLocalSaveFailure ? state.value.localErrorMessage : null;

    try {
      final online = await connectivity.isConnected();
      if (!isCurrentAccount()) return;
      final initialCounts = await outbox.getCounts(userId);
      if (!isCurrentAccount()) return;

      if (!online) {
        state.value = SyncUiState(
          health: SyncHealth.offline,
          kind: hadLocalSaveFailure
              ? SyncStatusKind.localSaveFailed
              : SyncStatusKind.offline,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: state.value.errorMessage,
          localErrorMessage: preservedLocalError,
          pendingCount: initialCounts.totalUnsynced,
          failedCount: initialCounts.failed,
          conflictCount: initialCounts.conflict,
        );
        return;
      }

      if (!manual && wifiOnlySync) {
        final wifiAllowed =
            await connectivity.isSyncPermitted(wifiOnlySync: true);
        if (!isCurrentAccount()) return;
        if (!wifiAllowed) {
          state.value = SyncUiState(
            health: SyncHealth.offline,
            kind: hadLocalSaveFailure
                ? SyncStatusKind.localSaveFailed
                : SyncStatusKind.offline,
            lastSyncedAt: state.value.lastSyncedAt,
            errorMessage:
                'Waiting for Wi-Fi connection (Wi-Fi-only sync enabled).',
            localErrorMessage: preservedLocalError,
            pendingCount: initialCounts.totalUnsynced,
            failedCount: initialCounts.failed,
            conflictCount: initialCounts.conflict,
            wifiOnlyPaused: true,
          );
          return;
        }
      }

      if (!await _verifySession(userId)) {
        if (!isCurrentAccount()) return;
        state.value = SyncUiState(
          health: SyncHealth.error,
          kind: hadLocalSaveFailure
              ? SyncStatusKind.localSaveFailed
              : SyncStatusKind.authRequired,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: 'Session expired. Sign in again to resume sync.',
          localErrorMessage: preservedLocalError,
          pendingCount: initialCounts.totalUnsynced,
          failedCount: initialCounts.failed,
          conflictCount: initialCounts.conflict,
        );
        return;
      }
      if (!isCurrentAccount()) return;

      await outbox.recoverInterruptedSyncing(userId);
      await outbox.releaseAuthRequired(userId);
      if (_startupFailedRecoveredUsers.add(userId)) {
        await outbox.recoverRetryableFailedOnStartup(userId);
      }
      if (forceRetryFailed) {
        await outbox.retryFailedAndDeferred(userId);
      }

      if (!hadLocalSaveFailure) {
        state.value = SyncUiState(
          health: SyncHealth.syncing,
          kind: SyncStatusKind.syncing,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: state.value.errorMessage,
          pendingCount: initialCounts.totalUnsynced,
          failedCount: initialCounts.failed,
          conflictCount: initialCounts.conflict,
        );
      }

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
          kind: SyncStatusKind.authRequired,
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

      if (hadLocalSaveFailure) {
        state.value = SyncUiState(
          health: (finalCounts.failed > 0 || pushResult.lastError != null)
              ? SyncHealth.error
              : SyncHealth.synced,
          kind: SyncStatusKind.localSaveFailed,
          lastSyncedAt: state.value.lastSyncedAt,
          errorMessage: pushResult.lastError ?? state.value.errorMessage,
          localErrorMessage: preservedLocalError,
          pendingCount: finalCounts.totalUnsynced,
          failedCount: finalCounts.failed,
          conflictCount: finalCounts.conflict,
        );
      } else if (finalCounts.failed > 0 || pushResult.lastError != null) {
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
              status: SyncQueueStatus.authRequired,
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
      case 'user_profiles':
        var profile = UserProfileModel.fromDbMap(item.payload);
        if (profile.avatarUploadStatus == 'pending_upload') {
          var bytes = profile.localAvatarBytesBase64 != null &&
                  profile.localAvatarBytesBase64!.isNotEmpty
              ? base64Decode(profile.localAvatarBytesBase64!)
              : null;
          if ((bytes == null || bytes.isEmpty) &&
              !kIsWeb &&
              profile.localAvatarPath != null &&
              profile.localAvatarPath!.isNotEmpty) {
            final f = File(profile.localAvatarPath!);
            if (await f.exists()) {
              bytes = await f.readAsBytes();
            }
          }
          if (bytes != null && bytes.isNotEmpty) {
            final newRemotePath = await profileRemote.uploadAvatar(
              userId: profile.userId,
              bytes: bytes,
            );
            final oldRemotePath = profile.previousRemoteAvatarPath;
            final nowUtc = DateTime.now().toUtc();
            profile = UserProfileModel.fromEntity(
              profile.copyWith(
                avatarPath: newRemotePath,
                avatarUploadStatus: 'uploaded',
                avatarUpdatedAt: nowUtc,
                clearPreviousRemoteAvatarPath: true,
              ),
            );
            await profileRemote.upsertProfile(profile);
            await profileLocal.markProfileSynced(
              profile.userId,
              remoteAvatarPath: newRemotePath,
              avatarUploadStatus: 'uploaded',
              avatarUpdatedAt: nowUtc,
              version: profile.version,
              expectedUpdatedAtIso: profile.updatedAt.toUtc().toIso8601String(),
            );
            if (!_remoteChangesController.isClosed) {
              _remoteChangesController.add(profile.userId);
            }
            if (oldRemotePath != null &&
                oldRemotePath.isNotEmpty &&
                oldRemotePath != newRemotePath) {
              try {
                await profileRemote.deleteAvatarObject(oldRemotePath);
              } catch (_) {}
            }
          } else {
            await profileRemote.upsertProfile(profile);
          }
        } else if (profile.avatarUploadStatus == 'pending_remove') {
          final targetToRemove =
              profile.previousRemoteAvatarPath ?? profile.avatarPath;
          final cleared = UserProfileModel.fromEntity(
            profile.copyWith(
              clearAvatarPath: true,
              avatarUploadStatus: 'none',
            ),
          );
          await profileRemote.upsertProfile(cleared);
          await profileLocal.markProfileSynced(
            profile.userId,
            remoteAvatarPath: null,
            avatarUploadStatus: 'none',
            avatarUpdatedAt: profile.avatarUpdatedAt,
            version: profile.version,
            expectedUpdatedAtIso: profile.updatedAt.toUtc().toIso8601String(),
          );
          if (targetToRemove != null && targetToRemove.isNotEmpty) {
            try {
              await profileRemote.deleteAvatarObject(targetToRemove);
            } catch (_) {}
          }
        } else {
          await profileRemote.upsertProfile(profile);
        }
        break;
      case 'user_preferences':
        final prefsModel = UserPreferencesModel.fromDbMap(item.payload);
        await preferencesRemote.upsertPreferences(prefsModel);
        break;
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

    try {
      final remoteProfile = await profileRemote.fetchProfile(userId);
      if (remoteProfile != null && isCurrentAccount()) {
        final outcome = await profileLocal.mergeRemoteProfile(remoteProfile);
        if (outcome == ConflictResolutionOutcome.inserted ||
            outcome == ConflictResolutionOutcome.updatedFromRemote) {
          changed = true;
        }
        final localProfile = await profileLocal.getProfile(userId);
        if (localProfile != null &&
            localProfile.avatarPath != null &&
            localProfile.avatarPath!.isNotEmpty &&
            (localProfile.localAvatarBytesBase64 == null ||
                localProfile.localAvatarBytesBase64!.isEmpty)) {
          final bytes =
              await profileRemote.downloadAvatarBytes(localProfile.avatarPath!);
          if (bytes != null && bytes.isNotEmpty && isCurrentAccount()) {
            final persisted = await avatarService.persistAvatarBytes(
              userId: userId,
              pngBytes: bytes,
              previousLocalPath: localProfile.localAvatarPath,
            );
            await profileLocal.upsertProfile(
              UserProfileModel.fromEntity(
                localProfile.copyWith(
                  localAvatarPath: persisted.localPath,
                  localAvatarBytesBase64: persisted.base64Bytes,
                  avatarUploadStatus: 'uploaded',
                  syncPending: false,
                ),
              ),
              enqueueOutbox: false,
            );
            changed = true;
          }
        }
      }
    } catch (e) {
      final cls = retryHandler.classify(e);
      if (cls.kind != SyncFailureKind.missingTable) {
        debugPrint('[SyncManager] Profile pull skipped (${cls.sanitizedDetail})');
      }
    }

    try {
      final remotePrefs = await preferencesRemote.fetchPreferences(userId);
      if (remotePrefs != null && isCurrentAccount()) {
        final outcome =
            await preferencesLocal.mergeRemotePreferences(remotePrefs);
        if (outcome == ConflictResolutionOutcome.inserted ||
            outcome == ConflictResolutionOutcome.updatedFromRemote) {
          changed = true;
        }
      }
    } catch (e) {
      final cls = retryHandler.classify(e);
      if (cls.kind != SyncFailureKind.missingTable) {
        debugPrint('[SyncManager] Preferences pull skipped (${cls.sanitizedDetail})');
      }
    }

    return changed;
  }

  /// Performs a non-destructive live probe against Supabase PostgreSQL/REST
  /// to confirm connectivity, authentication, `habits`, and `user_preferences`.
  Future<SupabaseHealthResult> checkSupabaseConnection() async {
    final checkedAt = DateTime.now().toUtc();
    final userId = _currentUserId();
    if (userId == null) {
      return SupabaseHealthResult(
        isConnected: false,
        isAuthenticated: false,
        habitsReachable: false,
        preferencesReachable: false,
        statusMessage: 'Not signed in — Supabase requires an authenticated session.',
        checkedAt: checkedAt,
      );
    }

    final sw = Stopwatch()..start();
    bool habitsOk = false;
    bool prefsOk = false;
    String? errMsg;

    try {
      await remote.getHabitsSince(
        DateTime.now().toUtc().toIso8601String(),
        userId: userId,
        pageSize: 1,
      );
      habitsOk = true;
    } catch (e) {
      errMsg = retryHandler.classify(e).userMessage;
    }

    try {
      await preferencesRemote.fetchPreferences(userId);
      prefsOk = true;
    } catch (e) {
      errMsg ??= retryHandler.classify(e).userMessage;
    }

    sw.stop();
    final connected = habitsOk && prefsOk;
    return SupabaseHealthResult(
      isConnected: connected,
      isAuthenticated: true,
      userId: userId,
      habitsReachable: habitsOk,
      preferencesReachable: prefsOk,
      latencyMs: sw.elapsedMilliseconds,
      statusMessage: connected
          ? 'Connected to Supabase (${sw.elapsedMilliseconds} ms)'
          : (errMsg ?? 'Supabase check failed'),
      checkedAt: checkedAt,
    );
  }

  /// Generates a sanitized, token-free diagnostic summary for troubleshooting.
  Future<String> buildSanitizedDiagnosticsReport() async {
    final uid = _currentUserId();
    final dbCheck = await DatabaseHelper.verifyDatabase();
    final stats =
        uid != null ? await DatabaseHelper.getLocalStorageStats(uid) : null;
    final supa = await checkSupabaseConnection();
    final s = state.value;

    final buf = StringBuffer()
      ..writeln('HabitFlow Diagnostics (${DateTime.now().toUtc().toIso8601String()})')
      ..writeln('Project URL: ${AppConfig.supabaseUrl}')
      ..writeln('Local DB Initialized: ${dbCheck.isInitialized}')
      ..writeln('Local DB Backend: ${dbCheck.backend}')
      ..writeln('Local DB Persistent: ${dbCheck.isPersistent}')
      ..writeln('Local DB Integrity: ${dbCheck.integrityResult}')
      ..writeln('Authenticated User: ${uid ?? 'none'}')
      ..writeln('Supabase Reachable: ${supa.isConnected} (${supa.statusMessage})')
      ..writeln('Habits Table OK: ${supa.habitsReachable}')
      ..writeln('User Preferences Table OK: ${supa.preferencesReachable}')
      ..writeln('Sync Status: ${s.resolvedKind.name}')
      ..writeln('Pending Ops: ${s.pendingCount}')
      ..writeln('Failed Ops: ${s.failedCount}')
      ..writeln('Last Local Save: ${DatabaseHelper.lastLocalSaveAt?.toUtc().toIso8601String() ?? 'none'}')
      ..writeln('Last Cloud Sync: ${s.lastSyncedAt?.toUtc().toIso8601String() ?? 'never'}');

    if (stats != null) {
      buf
        ..writeln(
          'Records: habits=${stats.habitsCount}, logs=${stats.logsCount}, tasks=${stats.tasksCount}, profiles=${stats.profilesCount}, prefs=${stats.preferencesCount}',
        )
        ..writeln(
          'Next Retry: ${stats.nextScheduledRetryAt?.toUtc().toIso8601String() ?? 'none'}',
        );
    }
    final err = s.localErrorMessage ?? s.errorMessage ?? stats?.lastOutboxError;
    if (err != null && err.isNotEmpty) {
      buf.writeln('Last Error: $err');
    }
    return buf.toString();
  }

  Future<void> syncNow({bool forceRetryFailed = false, bool manual = true}) =>
      _runSync(forceRetryFailed: forceRetryFailed, manual: manual);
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
