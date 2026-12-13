import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/database/database_helper.dart';
import 'package:habit_tracker/core/database/sync_manager.dart';
import 'package:habit_tracker/core/network/connectivity_service.dart';
import 'package:habit_tracker/core/providers/habits_provider.dart';
import 'package:habit_tracker/core/providers/preferences_provider.dart';
import 'package:habit_tracker/core/providers/tasks_provider.dart';
import 'package:habit_tracker/core/sync/retry_handler.dart';
import 'package:habit_tracker/core/sync/sync_outbox_item.dart';
import 'package:habit_tracker/core/sync/sync_outbox_repository.dart';
import 'package:habit_tracker/features/habits/data/datasources/habits_local_datasource.dart';
import 'package:habit_tracker/features/habits/data/datasources/habits_remote_datasource.dart';
import 'package:habit_tracker/features/habits/data/models/habit_model.dart';
import 'package:habit_tracker/features/habits/data/repositories/habits_repository_impl.dart';
import 'package:habit_tracker/features/tasks/data/datasources/tasks_local_datasource.dart';
import 'package:habit_tracker/features/tasks/data/datasources/tasks_remote_datasource.dart';
import 'package:habit_tracker/features/tasks/data/models/task_model.dart';
import 'package:habit_tracker/features/tasks/data/repositories/tasks_repository_impl.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeConnectivityService extends ConnectivityService {
  _FakeConnectivityService({bool initialOnline = true})
      : _online = initialOnline;

  bool _online;
  bool _wifiAllowed = true;
  final _ctrl = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    _online = value;
    _ctrl.add(value);
  }

  void setWifiAllowed(bool value) {
    _wifiAllowed = value;
  }

  @override
  Stream<bool> get onConnectivityChanged => _ctrl.stream;

  @override
  void initialize() {}

  @override
  Future<bool> isConnected() async => _online;

  @override
  Future<bool> isSyncPermitted({bool wifiOnlySync = false}) async {
    if (!_online) return false;
    return wifiOnlySync ? _wifiAllowed : true;
  }

  @override
  void dispose() {
    _ctrl.close();
  }
}

class _FakeCloudStore {
  final Map<String, HabitModel> habits = {};
  final Map<String, HabitLogModel> logs = {};
  final Map<String, TaskModel> tasks = {};

  Object? nextHabitError;
  Object? nextLogError;
  Object? nextTaskError;
  int habitUpsertCount = 0;
  final List<String> uploadSequence = [];
  bool failAfterFirstHabit = false;
}

class _FakeHabitsRemoteDatasource extends HabitsRemoteDatasource {
  _FakeHabitsRemoteDatasource({
    required this.cloud,
    required this.activeUserProvider,
  });

  final _FakeCloudStore cloud;
  final String? Function() activeUserProvider;

  @override
  String get currentUserId {
    final uid = activeUserProvider();
    if (uid == null) throw StateError('Not authenticated');
    return uid;
  }

  @override
  Future<void> upsertHabit(HabitModel habit) async {
    if (habit.userId != currentUserId) {
      throw StateError('The signed-in account changed during sync.');
    }
    if (cloud.failAfterFirstHabit && cloud.habitUpsertCount >= 1) {
      cloud.failAfterFirstHabit = false;
      throw const PostgrestException(
        message: 'Simulated mid-upload failure',
        code: '503',
      );
    }
    if (cloud.nextHabitError != null) {
      final err = cloud.nextHabitError!;
      cloud.nextHabitError = null;
      throw err;
    }
    cloud.habitUpsertCount++;
    cloud.uploadSequence.add('habits:${habit.id}');
    cloud.habits[habit.id] = HabitModel.fromSupabase(habit.toSupabaseMap());
  }

  @override
  Future<List<HabitModel>> getHabitsSince(
    String? since, {
    String? userId,
    int pageSize = 100,
  }) async {
    final owner = userId ?? currentUserId;
    return cloud.habits.values.where((h) {
      if (h.userId != owner) return false;
      if (since == null) return true;
      return DateTime.parse(h.updatedAt)
              .compareTo(DateTime.parse(since)) >=
          0;
    }).toList();
  }

  @override
  Future<void> upsertLog(HabitLogModel log) async {
    if (log.userId != currentUserId) {
      throw StateError('The signed-in account changed during sync.');
    }
    if (cloud.nextLogError != null) {
      final err = cloud.nextLogError!;
      cloud.nextLogError = null;
      throw err;
    }
    cloud.uploadSequence.add('habit_logs:${log.id}');
    cloud.logs[log.id] = HabitLogModel.fromSupabase(log.toSupabaseMap());
  }

  @override
  Future<List<HabitLogModel>> getLogsSince(
    String? since, {
    String? userId,
    int pageSize = 100,
  }) async {
    final owner = userId ?? currentUserId;
    return cloud.logs.values.where((l) {
      if (l.userId != owner) return false;
      if (since == null) return true;
      return DateTime.parse(l.updatedAt)
              .compareTo(DateTime.parse(since)) >=
          0;
    }).toList();
  }
}

class _FakeTasksRemoteDatasource extends TasksRemoteDatasource {
  _FakeTasksRemoteDatasource({
    required this.cloud,
    required this.activeUserProvider,
  });

  final _FakeCloudStore cloud;
  final String? Function() activeUserProvider;

  @override
  Future<void> upsertTask(TaskModel task) async {
    final uid = activeUserProvider();
    if (uid == null || task.userId != uid) {
      throw StateError('Not authenticated');
    }
    if (cloud.nextTaskError != null) {
      final err = cloud.nextTaskError!;
      cloud.nextTaskError = null;
      throw err;
    }
    cloud.uploadSequence.add('tasks:${task.id}');
    cloud.tasks[task.id] = TaskModel.fromSupabase(task.toSupabaseMap());
  }

  @override
  Future<List<TaskModel>> getTasksSince(
    String? since, {
    String? userId,
    int pageSize = 100,
  }) async {
    final owner = userId ?? activeUserProvider()!;
    return cloud.tasks.values.where((t) {
      if (t.userId != owner) return false;
      if (since == null) return true;
      return DateTime.parse(t.updatedAt)
              .compareTo(DateTime.parse(since)) >=
          0;
    }).toList();
  }
}

void main() {
  sqfliteFfiInit();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await DatabaseHelper.close();
  });

  ({
    _FakeCloudStore cloud,
    _FakeConnectivityService connectivity,
    SyncOutboxRepository outbox,
    HabitsLocalDatasource habitsLocal,
    TasksLocalDatasource tasksLocal,
    SyncManager syncManager,
    HabitsProvider habitsProvider,
    TasksProvider tasksProvider,
    void Function(String? uid) setUser,
    void Function(bool valid) setSessionValid,
  }) buildHarness({
    String? initialUser = 'user-a',
    bool initialOnline = true,
    _FakeCloudStore? sharedCloud,
  }) {
    String? currentUser = initialUser;
    bool sessionValid = true;
    final cloud = sharedCloud ?? _FakeCloudStore();
    final connectivity =
        _FakeConnectivityService(initialOnline: initialOnline);
    final outbox = SyncOutboxRepository();
    final habitsLocal = HabitsLocalDatasource(outbox: outbox);
    final tasksLocal = TasksLocalDatasource(outbox: outbox);
    final habitsRemote = _FakeHabitsRemoteDatasource(
      cloud: cloud,
      activeUserProvider: () => currentUser,
    );
    final tasksRemote = _FakeTasksRemoteDatasource(
      cloud: cloud,
      activeUserProvider: () => currentUser,
    );
    final authStream = StreamController<String?>.broadcast();

    final syncManager = SyncManager(
      local: habitsLocal,
      remote: habitsRemote,
      tasksLocal: tasksLocal,
      tasksRemote: tasksRemote,
      connectivity: connectivity,
      outbox: outbox,
      retryHandler: RetryHandler(
        baseDelay: const Duration(milliseconds: 20),
        maxTransientRetries: 3,
      ),
      userIdProvider: () => currentUser,
      ensureValidSession: () async => sessionValid && currentUser != null,
      authUserIdStream: authStream.stream,
      observeLifecycle: false,
    )..initialize();

    addTearDown(() {
      syncManager.dispose();
      connectivity.dispose();
      authStream.close();
    });

    final habitsProvider = HabitsProvider(
      repository: HabitsRepositoryImpl(
        local: habitsLocal,
        remote: habitsRemote,
      ),
      onSync: () => syncManager.syncNow(manual: false),
      userIdProvider: () => currentUser!,
      remoteSyncStream: syncManager.onRemoteChangesApplied,
    );

    final tasksProvider = TasksProvider(
      repository: TasksRepositoryImpl(local: tasksLocal),
      onSync: () => syncManager.syncNow(manual: false),
      userIdProvider: () => currentUser!,
      remoteSyncStream: syncManager.onRemoteChangesApplied,
    );

    return (
      cloud: cloud,
      connectivity: connectivity,
      outbox: outbox,
      habitsLocal: habitsLocal,
      tasksLocal: tasksLocal,
      syncManager: syncManager,
      habitsProvider: habitsProvider,
      tasksProvider: tasksProvider,
      setUser: (uid) {
        currentUser = uid;
        authStream.add(uid);
      },
      setSessionValid: (v) => sessionValid = v,
    );
  }

  group('Offline-First Transactional Outbox & SyncManager', () {
    test('1. Creates habit online, updates UI immediately, and syncs to cloud',
        () async {
      await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
      final h = buildHarness(initialOnline: true);

      await h.habitsProvider.addHabit(name: 'Morning Run', frequency: 'daily');
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(h.habitsProvider.habits.length, 1);
      expect(h.cloud.habits.length, 1);
      expect(h.cloud.habits.values.first.name, 'Morning Run');
      final counts = await h.outbox.getCounts('user-a');
      expect(counts.totalUnsynced, 0);
      expect(h.syncManager.state.value.resolvedKind, SyncStatusKind.synced);

      h.syncManager.dispose();
      h.connectivity.dispose();
    });

    test(
        '2–4. Offline create/update/complete/delete persists locally and syncs in dependency order on reconnect',
        () async {
      await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
      final h = buildHarness(initialOnline: false);

      await h.habitsProvider.addHabit(name: 'Drink Water', frequency: 'daily');
      final habit = h.habitsProvider.habits.first;
      await h.habitsProvider.updateHabit(habit.copyWith(name: 'Drink 2L Water'));
      await h.habitsProvider.toggleTodayCompletion(habit.id);
      await h.tasksProvider.addTask(title: 'Buy bottle', priority: 3);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // UI has local data immediately while offline
      expect(h.habitsProvider.habits.single.name, 'Drink 2L Water');
      expect(h.habitsProvider.isCompletedToday(habit.id), isTrue);
      expect(h.tasksProvider.tasks.length, 1);
      expect(h.cloud.habits, isEmpty);
      expect(h.syncManager.state.value.health, SyncHealth.offline);

      // Seed & sync a habit first, then delete it offline -> remote tombstone preserved
      h.connectivity.setOnline(true);
      await h.habitsProvider.addHabit(name: 'Temp Habit');
      final tempId = h.habitsProvider.habits.last.id;
      await h.syncManager.syncNow();
      expect(h.cloud.habits.containsKey(tempId), isTrue);

      h.connectivity.setOnline(false);
      await h.habitsProvider.deleteHabit(tempId);
      expect(h.habitsProvider.habits.length, 1);

      // Restore connectivity -> syncs automatically
      h.connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(h.cloud.habits.length, 2); // Drink 2L Water + tombstoned Temp Habit
      expect(h.cloud.habits[habit.id]!.name, 'Drink 2L Water');
      expect(h.cloud.habits[tempId]!.isDeleted, 1);
      expect(h.cloud.logs.length, 1);
      expect(h.cloud.tasks.length, 1);
      // Parent habit uploaded before child log
      final habitIdx = h.cloud.uploadSequence.indexOf('habits:${habit.id}');
      final logId = h.cloud.logs.keys.first;
      final logIdx = h.cloud.uploadSequence.indexOf('habit_logs:$logId');
      expect(habitIdx, lessThan(logIdx));
      expect((await h.outbox.getCounts('user-a')).totalUnsynced, 0);

      h.syncManager.dispose();
      h.connectivity.dispose();
    });

    test('5. Outbox and local records survive app close and reopen before sync',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('habit_sync_test_');
      final dbPath = path.join(tempDir.path, 'restart_test.db');
      addTearDown(() async {
        await DatabaseHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await DatabaseHelper.openForTesting(
        factory: databaseFactoryFfi,
        dbPath: dbPath,
      );
      final h1 = buildHarness(initialOnline: false);
      await h1.habitsProvider.addHabit(name: 'Read 20 Pages');
      h1.syncManager.dispose();
      h1.connectivity.dispose();
      await DatabaseHelper.close();

      // Reopen on "next launch" while online
      await DatabaseHelper.reopenWithFactory(databaseFactoryFfi, dbPath);
      final h2 = buildHarness(initialOnline: true);
      await h2.habitsProvider.loadHabits();
      await h2.syncManager.syncNow();

      expect(h2.habitsProvider.habits.single.name, 'Read 20 Pages');
      expect(h2.cloud.habits.values.single.name, 'Read 20 Pages');
      expect((await h2.outbox.getCounts('user-a')).totalUnsynced, 0);

      h2.syncManager.dispose();
      h2.connectivity.dispose();
    });

    test('6–9. Handles mid-upload interruption, transient retry/backoff, permanent RLS failure, and avoids duplicates',
        () async {
      await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
      final h = buildHarness(initialOnline: false);

      await h.habitsProvider.addHabit(name: 'Habit One');
      await h.habitsProvider.addHabit(name: 'Habit Two');

      // Simulate an item left stuck in `syncing` after crash
      final pending = await h.outbox.getDuePendingItems('user-a');
      await h.outbox.markSyncing(pending.first.operationId);

      // Fail mid-batch on second habit with transient 503
      h.cloud.failAfterFirstHabit = true;
      h.connectivity.setOnline(true);
      await h.syncManager.syncNow();

      // First habit synced, second scheduled for retry
      expect(h.cloud.habits.length, 1);
      final afterFirstCounts = await h.outbox.getCounts('user-a');
      expect(afterFirstCounts.pending, 1);

      // Wait for tiny backoff (20ms) and sync again -> completes without duplicates
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await h.syncManager.syncNow();
      expect(h.cloud.habits.length, 2);
      expect((await h.outbox.getCounts('user-a')).totalUnsynced, 0);

      // Repeated sync does not create duplicate cloud rows or re-upload unchanged rows
      final uploadsBefore = h.cloud.habitUpsertCount;
      await h.syncManager.syncNow();
      expect(h.cloud.habitUpsertCount, uploadsBefore);

      // Permanent RLS 42501 failure moves item to `failed` and can be manually retried
      h.cloud.nextHabitError = const PostgrestException(
        message: 'new row violates row-level security policy for table "habits"',
        code: '42501',
      );
      await h.habitsProvider.addHabit(name: 'Habit Three');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect((await h.outbox.getCounts('user-a')).failed, 1);
      expect(h.syncManager.state.value.resolvedKind, SyncStatusKind.failed);

      // Manual force retry succeeds once RLS is fixed
      await h.syncManager.syncNow(forceRetryFailed: true);
      expect((await h.outbox.getCounts('user-a')).failed, 0);
      expect(h.cloud.habits.length, 3);

      h.syncManager.dispose();
      h.connectivity.dispose();
    });

    test('10–11. Restores cloud data on new device and resolves multi-device conflicts deterministically',
        () async {
      // Seed cloud data from Device 1
      final sharedCloud = _FakeCloudStore();
      final t0 = DateTime.utc(2026, 12, 1, 8, 0);
      sharedCloud.habits['h-cloud'] = HabitModel(
        id: 'h-cloud',
        userId: 'user-a',
        name: 'Cloud Meditation',
        color: 0xFF22C55E,
        icon: 'meditate',
        frequency: 'daily',
        targetCount: 1,
        createdAt: t0.toIso8601String(),
        updatedAt: t0.toIso8601String(),
        isDeleted: 0,
        syncPending: 0,
        version: 1,
      );

      // Device 2 starts with empty SQLite and restores cloud data
      await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
      final h = buildHarness(initialOnline: true, sharedCloud: sharedCloud);
      await h.syncManager.syncNow();
      await h.habitsProvider.loadHabits();
      expect(h.habitsProvider.habits.single.name, 'Cloud Meditation');

      // Conflict case A: Device 2 edits offline, while Device 1 edits cloud with NEWER timestamp
      h.connectivity.setOnline(false);
      final localHabit = h.habitsProvider.habits.single;
      await h.habitsProvider.updateHabit(localHabit.copyWith(name: 'Device 2 Edit'));
      final newerRemoteTs = DateTime.now().toUtc().add(const Duration(minutes: 5));
      sharedCloud.habits['h-cloud'] = HabitModel(
        id: 'h-cloud',
        userId: 'user-a',
        name: 'Device 1 Newer Edit',
        color: 0xFF22C55E,
        icon: 'meditate',
        frequency: 'daily',
        targetCount: 1,
        createdAt: t0.toIso8601String(),
        updatedAt: newerRemoteTs.toIso8601String(),
        isDeleted: 0,
        syncPending: 0,
        version: 2,
      );

      h.connectivity.setOnline(true);
      await h.syncManager.syncNow();
      await h.habitsProvider.refreshFromLocal();
      expect(h.habitsProvider.habits.single.name, 'Device 1 Newer Edit');

      // Verify conflict was recorded in sync_conflicts
      final db = await DatabaseHelper.database;
      final conflicts = await db.query('sync_conflicts');
      expect(conflicts.length, 1);

      // Conflict case B: Local tombstone delete dominates older/concurrent remote edit
      h.connectivity.setOnline(false);
      await h.habitsProvider.deleteHabit('h-cloud');
      sharedCloud.habits['h-cloud'] = HabitModel(
        id: 'h-cloud',
        userId: 'user-a',
        name: 'Device 1 Resurrection Attempt',
        color: 0xFF22C55E,
        icon: 'meditate',
        frequency: 'daily',
        targetCount: 1,
        createdAt: t0.toIso8601String(),
        updatedAt: DateTime.now().toUtc().add(const Duration(minutes: 10)).toIso8601String(),
        isDeleted: 0,
        syncPending: 0,
        version: 3,
      );
      h.connectivity.setOnline(true);
      await h.syncManager.syncNow();
      await h.habitsProvider.refreshFromLocal();
      expect(h.habitsProvider.habits, isEmpty);
      expect(sharedCloud.habits['h-cloud']!.isDeleted, 1);

      h.syncManager.dispose();
      h.connectivity.dispose();
    });

    test('12–13. Pauses sync on expired session and isolates queued operations across account switches',
        () async {
      await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
      final h = buildHarness(initialUser: 'user-a', initialOnline: true);

      // Expired session prevents upload and keeps item queued safely
      h.setSessionValid(false);
      await h.habitsProvider.addHabit(name: 'User A Private Habit');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(h.cloud.habits, isEmpty);
      expect((await h.outbox.getCounts('user-a')).pending, 1);
      expect(h.syncManager.state.value.resolvedKind, SyncStatusKind.authRequired);

      // Switch to User B with valid session -> User A's queue MUST NOT upload under User B
      h.setUser('user-b');
      h.setSessionValid(true);
      await h.habitsProvider.loadHabits();
      await h.habitsProvider.addHabit(name: 'User B Habit');
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(h.cloud.habits.length, 1);
      expect(h.cloud.habits.values.single.userId, 'user-b');
      expect((await h.outbox.getCounts('user-a')).pending, 1);
      expect((await h.outbox.getCounts('user-b')).totalUnsynced, 0);

      // Switch back to User A with valid session -> User A's queued habit syncs under User A
      h.setUser('user-a');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(h.cloud.habits.length, 2);
      expect(
        h.cloud.habits.values.where((x) => x.userId == 'user-a').single.name,
        'User A Private Habit',
      );

      h.syncManager.dispose();
      h.connectivity.dispose();
    });

    test('14. Non-destructive v2 to v3 migration backfills sync_pending rows into sync_outbox',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('habit_mig_test_');
      final dbPath = path.join(tempDir.path, 'v2_legacy.db');
      addTearDown(() async {
        await DatabaseHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      // Create a v2 database with an unsynced habit
      await DatabaseHelper.openForTesting(
        factory: databaseFactoryFfi,
        dbPath: dbPath,
        version: 2,
        onCreateOverride: (db, version) async {
          await db.execute('''
            CREATE TABLE habits (
              id TEXT PRIMARY KEY,
              user_id TEXT NOT NULL,
              name TEXT NOT NULL,
              description TEXT,
              color INTEGER DEFAULT 4284717203,
              icon TEXT DEFAULT 'check_circle',
              frequency TEXT DEFAULT 'daily',
              target_count INTEGER DEFAULT 1,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              is_deleted INTEGER DEFAULT 0,
              sync_pending INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE habit_logs (
              id TEXT PRIMARY KEY,
              habit_id TEXT NOT NULL,
              user_id TEXT NOT NULL,
              completed_at TEXT NOT NULL,
              note TEXT,
              updated_at TEXT NOT NULL,
              is_deleted INTEGER DEFAULT 0,
              sync_pending INTEGER DEFAULT 1
            )
          ''');
          await db.execute('''
            CREATE TABLE tasks (
              id TEXT PRIMARY KEY,
              user_id TEXT NOT NULL,
              title TEXT NOT NULL,
              description TEXT,
              priority INTEGER DEFAULT 2,
              due_on TEXT,
              completed_at TEXT,
              status TEXT DEFAULT 'pending',
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL,
              is_deleted INTEGER DEFAULT 0,
              sync_pending INTEGER DEFAULT 1
            )
          ''');
          await db.insert('habits', {
            'id': 'legacy-h1',
            'user_id': 'user-a',
            'name': 'Legacy Habit',
            'created_at': '2026-12-01T08:00:00.000Z',
            'updated_at': '2026-12-01T08:00:00.000Z',
            'is_deleted': 0,
            'sync_pending': 1,
          });
        },
      );
      await DatabaseHelper.close();

      // Reopen with v3 schema -> upgrades cleanly and backfills sync_outbox
      await DatabaseHelper.reopenWithFactory(databaseFactoryFfi, dbPath);
      final outbox = SyncOutboxRepository();
      final items = await outbox.getDuePendingItems('user-a');
      expect(items.length, 1);
      expect(items.single.recordId, 'legacy-h1');
      expect(items.single.entity, 'habits');
      expect(items.single.operationType, SyncOperationType.upsert);

      final stats = await DatabaseHelper.getLocalStorageStats('user-a');
      expect(stats.habitsCount, 1);
    });

    test(
        '15–20. Coalesces outbox mutations, merges non-conflicting fields, gates Wi-Fi-only, debounces, preserves streaks & handles clock skew',
        () async {
      await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
      final h = buildHarness(initialUser: 'user-a', initialOnline: false);

      // 1) Rapid CREATE -> UPDATE -> DELETE before upload cancels outbox task cleanly
      await h.habitsProvider.addHabit(name: 'Temp Habit');
      final temp = h.habitsProvider.habits.single;
      await h.habitsProvider.updateHabit(temp.copyWith(name: 'Temp Habit Edited'));
      var pending = await h.outbox.getDuePendingItems('user-a');
      expect(pending.length, 1);
      expect(pending.single.operationType, SyncOperationType.create);

      await h.habitsProvider.deleteHabit(temp.id);
      pending = await h.outbox.getDuePendingItems('user-a');
      expect(pending, isEmpty);

      // 2) 3-way non-conflicting field merge across devices
      h.connectivity.setOnline(true);
      await h.habitsProvider.addHabit(name: 'Hydrate', targetCount: 1);
      await h.habitsProvider.toggleTodayCompletion(h.habitsProvider.habits.single.id);
      await h.syncManager.syncNow();
      final synced = h.habitsProvider.habits.single;
      expect(h.cloud.habits[synced.id]?.targetCount, 1);

      // Go offline: Device 1 changes ONLY `name`
      h.connectivity.setOnline(false);
      await h.habitsProvider.updateHabit(synced.copyWith(name: 'Drink Water'));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Device 2 simultaneously changes ONLY `targetCount` on cloud (server-stamped NOW())
      h.cloud.habits[synced.id] = HabitModel(
        id: synced.id,
        userId: 'user-a',
        name: 'Hydrate',
        color: synced.color,
        icon: synced.icon,
        frequency: synced.frequency,
        targetCount: 8,
        createdAt: synced.createdAt.toIso8601String(),
        updatedAt:
            DateTime.now().toUtc().add(const Duration(seconds: 5)).toIso8601String(),
        isDeleted: 0,
        syncPending: 0,
        version: synced.version + 1,
        serverRevision: 10,
      );

      // 3) Wi-Fi-only gating: cellular pauses auto-sync while preserving pending edits
      h.connectivity.setOnline(true);
      h.connectivity.setWifiAllowed(false);
      h.syncManager.wifiOnlySync = true;
      await h.syncManager.syncNow(manual: false);
      expect(h.syncManager.state.value.wifiOnlyPaused, isTrue);
      expect((await h.outbox.getCounts('user-a')).pending, 1);

      // Switch back to Wi-Fi + test debounced scheduleSync collapsing
      h.connectivity.setWifiAllowed(true);
      final f1 =
          h.syncManager.scheduleSync(debounce: const Duration(milliseconds: 30));
      final f2 =
          h.syncManager.scheduleSync(debounce: const Duration(milliseconds: 30));
      await Future.wait([f1, f2]);
      await h.habitsProvider.refreshFromLocal();

      // Verify both independent edits survived 3-way merge despite client clock skew
      final mergedHabit = h.habitsProvider.habits.single;
      expect(mergedHabit.name, 'Drink Water');
      expect(mergedHabit.targetCount, 8);
      expect(h.cloud.habits[synced.id]!.name, 'Drink Water');
      expect(h.cloud.habits[synced.id]!.targetCount, 8);

      // Verify completion log & streak remain intact without duplicates
      final summary = h.habitsProvider.analytics;
      expect(summary.totalCompletions, 1);
      expect(summary.currentStreak, 1);
      expect(h.cloud.logs.length, 1);

      h.syncManager.dispose();
      h.connectivity.dispose();
    });

    test(
        '21. Recovers persisted RLS (42501) and missing-table (PGRST205) failures on restart without losing local data',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('habit_recover_');
      final dbPath = path.join(tempDir.path, 'recover_failed.db');
      addTearDown(() async {
        await DatabaseHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await DatabaseHelper.openForTesting(
        factory: databaseFactoryFfi,
        dbPath: dbPath,
      );
      final h1 = buildHarness(initialOnline: true);
      h1.cloud.nextHabitError = const PostgrestException(
        message: 'new row violates row-level security policy for table "habits"',
        code: '42501',
      );
      await h1.habitsProvider.addHabit(name: 'Persisted Habit');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect((await h1.outbox.getCounts('user-a')).failed, 1);
      expect(h1.cloud.habits, isEmpty);
      h1.syncManager.dispose();
      h1.connectivity.dispose();

      // Reopen app after server fix runs -> automatically recovers failed item once
      await DatabaseHelper.reopenWithFactory(databaseFactoryFfi, dbPath);
      final h2 = buildHarness(initialOnline: true, sharedCloud: h1.cloud);
      await h2.syncManager.syncNow(manual: false);
      expect((await h2.outbox.getCounts('user-a')).failed, 0);
      expect((await h2.outbox.getCounts('user-a')).totalUnsynced, 0);
      expect(h2.cloud.habits.values.single.name, 'Persisted Habit');
    });

    test(
        '22. Phase A Local Persistence: saves habits/tasks/preferences across restart with sync disabled, verifies DB integrity & reports local errors accurately',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('habit_local_p_');
      final dbPath = path.join(tempDir.path, 'local_persist.db');
      addTearDown(() async {
        await DatabaseHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await DatabaseHelper.openForTesting(
        factory: databaseFactoryFfi,
        dbPath: dbPath,
      );
      final h1 = buildHarness(initialOnline: true);
      h1.syncManager.autoSyncEnabled = false;

      final prefs1 = PreferencesProvider(
        userIdProvider: () => 'user-a',
        onLocalSaveStart: h1.syncManager.recordLocalSaveStart,
        onLocalSaveSuccess: h1.syncManager.recordLocalSaveSuccess,
        onLocalSaveError: h1.syncManager.recordLocalSaveFailure,
      );
      await prefs1.loadPreferences();
      await prefs1.updatePreferences((p) => p.copyWith(wifiOnlySync: true));

      await h1.habitsProvider.addHabit(name: 'Offline Journal');
      await h1.habitsProvider.toggleTodayCompletion(h1.habitsProvider.habits.single.id);
      await h1.tasksProvider.addTask(title: 'Backup Check');
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // Zero cloud uploads when autoSyncEnabled == false
      expect(h1.cloud.habits, isEmpty);
      expect(h1.cloud.tasks, isEmpty);

      final verification = await DatabaseHelper.verifyDatabase();
      expect(verification.isHealthy, isTrue);
      expect(verification.isInitialized, isTrue);

      final stats = await DatabaseHelper.getLocalStorageStats('user-a');
      expect(stats.habitsCount, 1);
      expect(stats.logsCount, 1);
      expect(stats.tasksCount, 1);
      expect(stats.preferencesCount, 1);
      expect(stats.pendingOutboxCount, 4);

      h1.syncManager.recordLocalSaveFailure(StateError('Disk full'));
      expect(
        h1.syncManager.state.value.resolvedKind,
        SyncStatusKind.localSaveFailed,
      );
      h1.syncManager.dispose();
      h1.connectivity.dispose();

      // Reopen DB (simulates browser refresh / restart) -> data & prefs preserved
      await DatabaseHelper.reopenWithFactory(databaseFactoryFfi, dbPath);
      final h2 = buildHarness(initialOnline: true, sharedCloud: h1.cloud);
      h2.syncManager.autoSyncEnabled = false;
      await h2.habitsProvider.loadHabits();
      await h2.tasksProvider.loadTasks();
      final prefs2 = PreferencesProvider(userIdProvider: () => 'user-a');
      await prefs2.loadPreferences();

      expect(h2.habitsProvider.habits.single.name, 'Offline Journal');
      expect(h2.habitsProvider.isCompletedToday(h2.habitsProvider.habits.single.id), isTrue);
      expect(h2.tasksProvider.tasks.single.title, 'Backup Check');
      expect(prefs2.preferences.wifiOnlySync, isTrue);
    });
  });
}
