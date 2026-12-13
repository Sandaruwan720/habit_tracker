import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/database/database_helper.dart';
import 'package:habit_tracker/core/database/sync_manager.dart';
import 'package:habit_tracker/core/providers/habits_provider.dart';
import 'package:habit_tracker/core/providers/preferences_provider.dart';
import 'package:habit_tracker/core/providers/tasks_provider.dart';
import 'package:habit_tracker/features/settings/presentation/screens/data_privacy_support_screens.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_entity.dart';
import 'package:habit_tracker/features/habits/domain/repositories/habits_repository.dart';
import 'package:habit_tracker/features/tasks/domain/entities/task_entity.dart';
import 'package:habit_tracker/features/tasks/domain/repositories/tasks_repository.dart';
import 'package:habit_tracker/pages/app_shell.dart';
import 'package:habit_tracker/pages/daily_progress_screen.dart';
import 'package:habit_tracker/pages/dashboard_page.dart';
import 'package:habit_tracker/pages/progress_analytics_screen.dart';
import 'package:habit_tracker/theme/app_theme.dart';
import 'package:habit_tracker/widgets/dashboard/dashboard_empty_state.dart';
import 'package:habit_tracker/widgets/dashboard/dashboard_loading_skeleton.dart';
import 'package:provider/provider.dart';

class _InMemoryHabitsRepo implements HabitsRepository {
  _InMemoryHabitsRepo({
    List<HabitEntity>? initialHabits,
    this.throwOnLoad = false,
  }) : _habits = List.of(initialHabits ?? const []);

  final List<HabitEntity> _habits;
  final List<HabitLogEntity> _logs = [];
  final bool throwOnLoad;
  int _seq = 1;

  @override
  Future<HabitEntity> createHabit(HabitEntity habit) async {
    final created = habit.copyWith(id: 'h-${_seq++}');
    _habits.add(created);
    return created;
  }

  @override
  Future<void> deleteHabit(String habitId) async {
    _habits.removeWhere((h) => h.id == habitId);
  }

  @override
  Future<void> deleteLog(String logId) async {
    _logs.removeWhere((l) => l.id == logId);
  }

  @override
  Future<List<HabitEntity>> getHabits(String userId) async {
    if (throwOnLoad) throw Exception('Database error');
    return List.of(_habits);
  }

  @override
  Future<List<HabitLogEntity>> getLogs(
    String habitId, {
    DateTime? from,
    DateTime? to,
  }) async =>
      _logs.where((l) => l.habitId == habitId).toList();

  @override
  Future<List<HabitLogEntity>> getUserLogs(
    String userId, {
    DateTime? from,
    DateTime? to,
  }) async =>
      List.of(_logs);

  @override
  Future<HabitLogEntity> logCompletion(HabitLogEntity log) async {
    final created = HabitLogEntity(
      id: 'log-${_seq++}',
      habitId: log.habitId,
      userId: log.userId,
      completedAt: log.completedAt,
      note: log.note,
      updatedAt: log.updatedAt,
    );
    _logs.add(created);
    return created;
  }

  @override
  Future<void> syncAll() async {}

  @override
  Future<HabitEntity> updateHabit(HabitEntity habit) async => habit;
}

class _InMemoryTasksRepo implements TasksRepository {
  _InMemoryTasksRepo({List<TaskEntity>? initialTasks})
      : _tasks = List.of(initialTasks ?? const []);

  final List<TaskEntity> _tasks;
  int _seq = 1;

  @override
  Future<TaskEntity> createTask(TaskEntity task) async {
    final created = task.copyWith(id: 't-${_seq++}');
    _tasks.add(created);
    return created;
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _tasks.removeWhere((t) => t.id == taskId);
  }

  @override
  Future<List<TaskEntity>> getTasks(String userId) async => List.of(_tasks);

  @override
  Future<TaskEntity> updateTask(TaskEntity task) async {
    final idx = _tasks.indexWhere((t) => t.id == task.id);
    if (idx != -1) _tasks[idx] = task;
    return task;
  }
}

Widget _wrapDashboard({
  required HabitsProvider habitsProvider,
  required TasksProvider tasksProvider,
  ValueNotifier<SyncUiState>? syncNotifier,
  ThemeData? theme,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider),
      ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.dark,
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: DashboardPage(
          userName: 'Sandaruwan',
          syncListenable: syncNotifier,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('Dashboard loading skeleton fits a narrow viewport',
      (tester) async {
    tester.view.physicalSize = const Size(390, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: const Scaffold(body: DashboardLoadingSkeleton()),
    ));

    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard renders first-use empty state when no habits or tasks',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final habitsProvider = HabitsProvider(
      repository: _InMemoryHabitsRepo(),
      userIdProvider: () => 'u1',
    );
    final tasksProvider = TasksProvider(
      repository: _InMemoryTasksRepo(),
      userIdProvider: () => 'u1',
    );

    await tester.pumpWidget(_wrapDashboard(
      habitsProvider: habitsProvider,
      tasksProvider: tasksProvider,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardEmptyState), findsOneWidget);
    expect(find.text('Start Your Daily Routine'), findsOneWidget);
    expect(find.text('Create First Habit'), findsOneWidget);
    expect(find.text('Add Daily Task'), findsOneWidget);
  });

  testWidgets(
      'Dashboard renders populated habits, tasks, offline banner, and chart summary',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1366, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final habitsRepo = _InMemoryHabitsRepo(initialHabits: [
      HabitEntity(
        id: 'h1',
        userId: 'u1',
        name: 'Drink Water',
        frequency: 'daily',
        targetCount: 3,
        icon: 'water',
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now,
      ),
    ]);
    final tasksRepo = _InMemoryTasksRepo(initialTasks: [
      TaskEntity(
        id: 't1',
        userId: 'u1',
        title: 'Submit sprint report',
        priority: 3,
        dueOn: now,
        createdAt: now,
        updatedAt: now,
      ),
    ]);

    final habitsProvider = HabitsProvider(
      repository: habitsRepo,
      userIdProvider: () => 'u1',
    );
    final tasksProvider = TasksProvider(
      repository: tasksRepo,
      userIdProvider: () => 'u1',
    );

    await habitsProvider.loadHabits();
    await tasksProvider.loadTasks();

    final syncNotifier = ValueNotifier(
      const SyncUiState(health: SyncHealth.offline),
    );
    addTearDown(syncNotifier.dispose);

    await tester.pumpWidget(_wrapDashboard(
      habitsProvider: habitsProvider,
      tasksProvider: tasksProvider,
      syncNotifier: syncNotifier,
      theme: AppTheme.light,
    ));
    await tester.pumpAndSettle();

    // Clean green local-save pill is visible instead of an intrusive offline banner
    expect(find.text('Saved locally'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    expect(find.textContaining('Offline with cached data'), findsNothing);
    expect(find.text('Retry'), findsNothing);

    // Separate denominators KPI cards
    expect(find.text("Today's Habits"), findsWidgets);
    expect(find.text('Tasks Today'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);

    // Habit & Task rows
    expect(find.text('Drink Water'), findsWidgets);
    expect(find.text('Target: 3'), findsOneWidget);
    expect(find.text('Submit sprint report'), findsOneWidget);

    // Skip habit action shows Skipped status & Undo snackbar
    final skipBtn = find.byTooltip('Skip today');
    await tester.ensureVisible(skipBtn);
    await tester.pumpAndSettle();
    await tester.tap(skipBtn);
    await tester.pumpAndSettle();
    expect(find.text('Skipped'), findsWidgets);
    expect(find.text('Undo'), findsOneWidget);

    // Toggle accessible weekly table summary
    final tableSummaryBtn = find.byTooltip('Show table summary').first;
    await tester.ensureVisible(tableSummaryBtn);
    await tester.pumpAndSettle();
    await tester.tap(tableSummaryBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('of 1 habits'), findsWidgets);
  });

  testWidgets('Dashboard supports narrow mobile width and 200% text scaling',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final habitsProvider = HabitsProvider(
      repository: _InMemoryHabitsRepo(initialHabits: [
        HabitEntity(
          id: 'h1',
          userId: 'u1',
          name: 'Morning Run',
          frequency: 'daily',
          targetCount: 1,
          icon: 'run',
          createdAt: now,
          updatedAt: now,
        ),
      ]),
      userIdProvider: () => 'u1',
    );
    final tasksProvider = TasksProvider(
      repository: _InMemoryTasksRepo(initialTasks: [
        TaskEntity(
          id: 't1',
          userId: 'u1',
          title: 'Review goals',
          priority: 2,
          dueOn: now,
          createdAt: now,
          updatedAt: now,
        ),
      ]),
      userIdProvider: () => 'u1',
    );

    await habitsProvider.loadHabits();
    await tasksProvider.loadTasks();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider),
          ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
              textScaler: TextScaler.linear(2.0),
            ),
            child: const DashboardPage(userName: 'Sandaruwan'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Morning Run'), findsWidgets);
    expect(find.text('Review goals'), findsOneWidget);
  });

  testWidgets('Dashboard renders error state with retry and loading skeleton',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final habitsProvider = HabitsProvider(
      repository: _InMemoryHabitsRepo(throwOnLoad: true),
      userIdProvider: () => 'u1',
    );
    final tasksProvider = TasksProvider(
      repository: _InMemoryTasksRepo(),
      userIdProvider: () => 'u1',
    );

    await habitsProvider.loadHabits();

    await tester.pumpWidget(_wrapDashboard(
      habitsProvider: habitsProvider,
      tasksProvider: tasksProvider,
    ));
    await tester.pumpAndSettle();

    expect(find.text('Unable to load dashboard'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(DashboardLoadingSkeleton), findsNothing);
  });

  testWidgets(
      'DailyProgressScreen, ProgressAnalyticsScreen, and SettingsScreen render without overflow or ListTile assertions',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final habitsProvider = HabitsProvider(
      repository: _InMemoryHabitsRepo(initialHabits: [
        HabitEntity(
          id: 'h1',
          userId: 'u1',
          name: 'Drink Water',
          createdAt: now,
          updatedAt: now,
        ),
      ]),
      userIdProvider: () => 'u1',
    );
    final tasksProvider = TasksProvider(
      repository: _InMemoryTasksRepo(),
      userIdProvider: () => 'u1',
    );
    await habitsProvider.loadHabits();
    await tasksProvider.loadTasks();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider),
          ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const DailyProgressScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider),
          ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const ProgressAnalyticsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Progress & Calendar'), findsOneWidget);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider),
          ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets(
      'Dashboard sync badge reflects Saved locally, Syncing…, All changes synced, and local save failure without exposing RLS errors',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now();
    final habitsProvider = HabitsProvider(
      repository: _InMemoryHabitsRepo(initialHabits: [
        HabitEntity(
          id: 'h1',
          userId: 'u1',
          name: 'Read Book',
          createdAt: now,
          updatedAt: now,
        ),
      ]),
      userIdProvider: () => 'u1',
    );
    final tasksProvider = TasksProvider(
      repository: _InMemoryTasksRepo(),
      userIdProvider: () => 'u1',
    );
    await habitsProvider.loadHabits();
    await tasksProvider.loadTasks();

    final syncNotifier = ValueNotifier(
      const SyncUiState(
        health: SyncHealth.error,
        kind: SyncStatusKind.failed,
        pendingCount: 1,
        failedCount: 1,
        errorMessage:
            'Supabase RLS denied sync on "habits". Your changes are saved on this device.',
      ),
    );
    addTearDown(syncNotifier.dispose);

    await tester.pumpWidget(_wrapDashboard(
      habitsProvider: habitsProvider,
      tasksProvider: tasksProvider,
      syncNotifier: syncNotifier,
    ));
    await tester.pumpAndSettle();

    // RLS/cloud failure still shows clean "Saved locally" on main dashboard
    expect(find.text('Saved locally'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsWidgets);
    expect(find.textContaining('Supabase RLS'), findsNothing);
    expect(find.textContaining('Sync issue'), findsNothing);
    expect(find.textContaining('Sync failed'), findsNothing);
    expect(find.text('Retry'), findsNothing);

    // Syncing state
    syncNotifier.value = const SyncUiState(
      health: SyncHealth.syncing,
      kind: SyncStatusKind.syncing,
      pendingCount: 1,
    );
    await tester.pump();
    expect(find.text('Syncing…'), findsOneWidget);

    // Confirmed synced state (must have 0 pending and 0 failed)
    syncNotifier.value = SyncUiState(
      health: SyncHealth.synced,
      kind: SyncStatusKind.synced,
      lastSyncedAt: DateTime.now(),
      pendingCount: 0,
      failedCount: 0,
    );
    await tester.pump();
    expect(find.text('All changes synced'), findsOneWidget);

    // Local DB failure never claims "Saved locally" or "All changes synced"
    syncNotifier.value = const SyncUiState(
      health: SyncHealth.synced,
      kind: SyncStatusKind.localSaveFailed,
      localErrorMessage: 'Unable to save changes on this device.',
    );
    await tester.pump();
    expect(find.text('Unable to save locally'), findsOneWidget);
    expect(find.text('Saved locally'), findsNothing);
    expect(find.text('All changes synced'), findsNothing);
  });

  testWidgets(
      'SettingsScreen retains sync diagnostics and manual retry outside the dashboard',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    var retryTapped = 0;
    final syncNotifier = ValueNotifier(
      const SyncUiState(
        health: SyncHealth.error,
        kind: SyncStatusKind.failed,
        pendingCount: 2,
        failedCount: 1,
        errorMessage:
            'Supabase RLS denied sync on "habits". Your changes are saved on this device.',
      ),
    );
    addTearDown(syncNotifier.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: SettingsScreen(
          syncListenable: syncNotifier,
          onRetrySync: () => retryTapped++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Saved locally'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Synchronization details'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Retry sync'));
    await tester.pumpAndSettle();
    expect(find.text('Retry sync'), findsOneWidget);
    expect(find.text('Synchronization details'), findsOneWidget);

    await tester.ensureVisible(find.text('Synchronization details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Synchronization details'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Supabase RLS denied sync on "habits"'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Retry sync'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry sync'));
    await tester.pump();
    expect(retryTapped, 1);
  });

  testWidgets('DataManagementScreen renders real Data Health diagnostics controls',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    var dbVerified = 0;
    var supaChecked = 0;
    final syncNotifier = ValueNotifier(
      const SyncUiState(
        health: SyncHealth.synced,
        kind: SyncStatusKind.pending,
        pendingCount: 2,
      ),
    );
    addTearDown(syncNotifier.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<PreferencesProvider>(
        create: (_) => PreferencesProvider(),
        child: MaterialApp(
          theme: AppTheme.dark,
          home: DataManagementScreen(
            syncListenable: syncNotifier,
            onVerifyLocalDb: () async {
              dbVerified++;
              return DatabaseVerificationResult(
                isHealthy: true,
                isInitialized: true,
                isPersistent: true,
                backend: 'SQLite FFI (Automated Test)',
                databasePath: 'habit_flow.db',
                integrityResult: 'ok',
                checkedAt: DateTime.now().toUtc(),
              );
            },
            onCheckSupabase: () async {
              supaChecked++;
              return SupabaseHealthResult(
                isConnected: true,
                isAuthenticated: true,
                habitsReachable: true,
                preferencesReachable: true,
                statusMessage: 'Connected (12 ms)',
                checkedAt: DateTime.now().toUtc(),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Verify Local Database'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Verify Local Database'));
    await tester.pumpAndSettle();
    expect(dbVerified, greaterThanOrEqualTo(1));

    await tester.ensureVisible(find.text('Check Supabase Connection'));
    await tester.tap(find.text('Check Supabase Connection'));
    await tester.pumpAndSettle();
    expect(supaChecked, 1);
    expect(find.textContaining('Connected (12 ms)'), findsOneWidget);
  });
}
