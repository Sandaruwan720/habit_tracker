import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/habits/data/datasources/habits_local_datasource.dart';
import '../../features/habits/data/datasources/habits_remote_datasource.dart';
import '../../features/tasks/data/datasources/tasks_local_datasource.dart';
import '../../features/tasks/data/datasources/tasks_remote_datasource.dart';
import '../config/app_config.dart';
import '../network/connectivity_service.dart';

enum SyncHealth { synced, syncing, offline, error }

class SyncUiState {
  const SyncUiState({
    required this.health,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final SyncHealth health;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
}

/// Orchestrates owner-scoped background synchronization between SQLite and Supabase.
class SyncManager {
  SyncManager({
    required this.local,
    required this.remote,
    required this.connectivity,
    TasksLocalDatasource? tasksLocal,
    TasksRemoteDatasource? tasksRemote,
  })  : tasksLocal = tasksLocal ?? TasksLocalDatasource(),
        tasksRemote = tasksRemote ?? TasksRemoteDatasource();

  final HabitsLocalDatasource local;
  final HabitsRemoteDatasource remote;
  final TasksLocalDatasource tasksLocal;
  final TasksRemoteDatasource tasksRemote;
  final ConnectivityService connectivity;

  final ValueNotifier<SyncUiState> state = ValueNotifier<SyncUiState>(
    const SyncUiState(health: SyncHealth.synced),
  );

  Timer? _timer;
  StreamSubscription<bool>? _connSub;
  StreamSubscription<AuthState>? _authSub;
  bool _isSyncing = false;

  void initialize() {
    connectivity.isConnected().then((online) {
      if (!online) {
        state.value = const SyncUiState(health: SyncHealth.offline);
      }
    });

    _authSub =
        Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      if (data.event == AuthChangeEvent.signedIn) {
        if (await connectivity.isConnected()) {
          _runSync();
        }
      }
    });

    _connSub = connectivity.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        _runSync();
      } else {
        state.value = SyncUiState(
          health: SyncHealth.offline,
          lastSyncedAt: state.value.lastSyncedAt,
        );
      }
    });

    _timer = Timer.periodic(AppConfig.syncInterval, (_) async {
      if (await connectivity.isConnected()) {
        _runSync();
      }
    });
  }

  void dispose() {
    _timer?.cancel();
    _connSub?.cancel();
    _authSub?.cancel();
    state.dispose();
  }

  Future<void> _runSync() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    if (!await connectivity.isConnected()) {
      state.value = SyncUiState(
        health: SyncHealth.offline,
        lastSyncedAt: state.value.lastSyncedAt,
      );
      return;
    }
    if (_isSyncing) return;
    _isSyncing = true;
    state.value = SyncUiState(
      health: SyncHealth.syncing,
      lastSyncedAt: state.value.lastSyncedAt,
    );
    try {
      await _push(user.id);
      await _pull(user.id);
      await _updateCursor(user.id);
      state.value = SyncUiState(
        health: SyncHealth.synced,
        lastSyncedAt: DateTime.now(),
      );
    } catch (e) {
      // ignore: avoid_print
      print('[SyncManager] Sync error: $e');
      state.value = SyncUiState(
        health: SyncHealth.error,
        lastSyncedAt: state.value.lastSyncedAt,
        errorMessage: e.toString(),
      );
    } finally {
      _isSyncing = false;
    }
  }

  String _cursorKeyForUser(String userId) => '${AppConfig.syncCursorKey}_$userId';

  Future<void> _push(String userId) async {
    final habits = await local.getPendingHabits(userId: userId);
    for (final h in habits) {
      await remote.upsertHabit(h);
      await local.markHabitSynced(h.id);
    }

    final logs = await local.getPendingLogs(userId: userId);
    for (final l in logs) {
      await remote.upsertLog(l);
      await local.markLogSynced(l.id);
    }

    final pendingTasks = await tasksLocal.getPendingTasks(userId: userId);
    for (final t in pendingTasks) {
      await tasksRemote.upsertTask(t);
      await tasksLocal.markTaskSynced(t.id);
    }
  }

  Future<void> _pull(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final cursor = prefs.getString(_cursorKeyForUser(userId));

    final remoteHabits = await remote.getHabitsSince(cursor);
    for (final h in remoteHabits) {
      await local.insertOrReplaceHabit(h);
    }

    final remoteLogs = await remote.getLogsSince(cursor);
    for (final l in remoteLogs) {
      await local.insertOrReplaceLog(l);
    }

    // Tasks table might not be created yet on older Supabase setups — fail gracefully
    try {
      final remoteTasks = await tasksRemote.getTasksSince(cursor);
      for (final t in remoteTasks) {
        await tasksLocal.insertOrReplaceTask(t);
      }
    } catch (_) {}
  }

  Future<void> _updateCursor(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cursorKeyForUser(userId),
      DateTime.now().toUtc().toIso8601String(),
    );
  }

  Future<void> syncNow() => _runSync();
}
