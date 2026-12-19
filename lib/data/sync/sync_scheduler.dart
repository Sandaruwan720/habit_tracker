import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/sync/conflict_resolver.dart';
import 'package:habitflow/data/sync/supabase_remote_sync_data_source.dart';
import 'package:habitflow/data/sync/sync_manager.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Overridden in `bootstrap.dart` when `Supabase.initialize` succeeded.
/// Stays null in widget tests unless explicitly overridden.
final supabaseClientProvider = Provider<sb.SupabaseClient?>((ref) => null);

/// Allows tests to disable OS connectivity/timer listeners cleanly.
final syncPlatformHooksEnabledProvider = Provider<bool>((ref) => true);

/// Active remote sync data source when a Supabase client is available.
final remoteSyncDataSourceProvider = Provider<RemoteSyncDataSource?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return null;
  }
  return SupabaseRemoteSyncDataSource(client);
});

final syncLocalStoreProvider = Provider<SyncLocalStore>((ref) {
  return SyncLocalStore(ref.watch(appDatabaseProvider));
});

final syncManagerProvider = Provider<SyncManager?>((ref) {
  final remote = ref.watch(remoteSyncDataSourceProvider);
  if (remote == null) {
    return null;
  }
  final db = ref.watch(appDatabaseProvider);
  return SyncManager(
    outboxDao: db.outboxDao,
    store: ref.watch(syncLocalStoreProvider),
    remote: remote,
  );
});

@immutable
class SyncControllerState {
  const SyncControllerState({this.isSyncing = false, this.lastReport});

  final bool isSyncing;
  final SyncCycleReport? lastReport;

  SyncControllerState copyWith({bool? isSyncing, SyncCycleReport? lastReport}) {
    return SyncControllerState(
      isSyncing: isSyncing ?? this.isSyncing,
      lastReport: lastReport ?? this.lastReport,
    );
  }
}

/// Coordinates startup, resume, connectivity-change, outbox-mutation, and
/// user-initiated synchronization triggers without promising unguaranteed OS
/// execution while force-stopped (§10.5, §10.8).
class SyncController extends Notifier<SyncControllerState>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _debounceTimer;
  Timer? _periodicTimer;
  bool _lifecycleBound = false;

  @override
  SyncControllerState build() {
    final userId = ref.watch(activeUserIdProvider);
    final manager = ref.watch(syncManagerProvider);
    final hooksEnabled = ref.watch(syncPlatformHooksEnabledProvider);

    ref.onDispose(_cleanupListeners);

    if (userId != null && manager != null && hooksEnabled) {
      _bindListeners();
      Future<void>.microtask(() => syncNow());
    } else {
      _cleanupListeners();
    }

    ref.listen<AsyncValue<OutboxSummary>>(outboxSummaryStreamProvider, (
      prev,
      next,
    ) {
      final prevPending = prev?.asData?.value.pendingCount ?? 0;
      final nextPending = next.asData?.value.pendingCount ?? 0;
      if (hooksEnabled &&
          nextPending > 0 &&
          nextPending >= prevPending &&
          manager != null) {
        _scheduleDebouncedSync();
      }
    });

    return const SyncControllerState();
  }

  void _bindListeners() {
    if (!_lifecycleBound) {
      WidgetsBinding.instance.addObserver(this);
      _lifecycleBound = true;
    }

    if (_connectivitySub == null) {
      try {
        _connectivitySub = Connectivity().onConnectivityChanged.listen((
          results,
        ) {
          final hasInterface = results.any((r) => r != ConnectivityResult.none);
          if (hasInterface) {
            _scheduleDebouncedSync(delay: const Duration(seconds: 1));
          }
        }, onError: (_) {});
      } catch (_) {
        // Unsupported/missing platform plugin implementation in headless tests.
      }
    }

    _periodicTimer ??= Timer.periodic(const Duration(minutes: 5), (_) {
      syncNow();
    });
  }

  void _cleanupListeners() {
    if (_lifecycleBound) {
      WidgetsBinding.instance.removeObserver(this);
      _lifecycleBound = false;
    }
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncNow();
    }
  }

  void _scheduleDebouncedSync({Duration delay = const Duration(seconds: 2)}) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      syncNow();
    });
  }

  Future<SyncCycleReport?> syncNow({bool fullReconciliation = false}) async {
    final userId = ref.read(activeUserIdProvider);
    final manager = ref.read(syncManagerProvider);
    if (userId == null || manager == null) {
      return null;
    }

    state = state.copyWith(isSyncing: true);
    try {
      final report = await manager.synchronize(
        userId: userId,
        fullReconciliation: fullReconciliation,
      );
      ref.invalidate(accountStorageCountsProvider);
      state = state.copyWith(isSyncing: false, lastReport: report);
      return report;
    } catch (_) {
      state = state.copyWith(isSyncing: false);
      rethrow;
    }
  }

  Future<SyncCycleReport?> resolveConflict({
    required String conflictId,
    required ConflictResolutionChoice choice,
  }) async {
    final userId = ref.read(activeUserIdProvider);
    final manager = ref.read(syncManagerProvider);
    if (userId == null) {
      return null;
    }

    if (manager == null) {
      final db = ref.read(appDatabaseProvider);
      final store = ref.read(syncLocalStoreProvider);
      await ConflictResolver(
        db.outboxDao,
        store,
      ).resolveConflict(userId: userId, conflictId: conflictId, choice: choice);
      ref.invalidate(accountStorageCountsProvider);
      return null;
    }

    state = state.copyWith(isSyncing: true);
    try {
      final report = await manager.resolveConflictAndSync(
        userId: userId,
        conflictId: conflictId,
        choice: choice,
      );
      ref.invalidate(accountStorageCountsProvider);
      state = state.copyWith(isSyncing: false, lastReport: report);
      return report;
    } finally {
      state = state.copyWith(isSyncing: false);
    }
  }

  Future<SyncCycleReport?> retryFailedOperations() async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) return null;
    final db = ref.read(appDatabaseProvider);
    await db.outboxDao.resetRetryableOperations(
      userId,
      includePermanentFailed: true,
    );
    return syncNow();
  }
}

final syncControllerProvider =
    NotifierProvider<SyncController, SyncControllerState>(SyncController.new);
