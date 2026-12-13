import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/database/database_helper.dart';
import 'core/database/sync_manager.dart';
import 'core/network/connectivity_service.dart';
import 'core/notifications/reminder_notification_service.dart';
import 'core/providers/habits_provider.dart';
import 'core/providers/preferences_provider.dart';
import 'core/providers/profile_provider.dart';
import 'core/providers/tasks_provider.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/habits/data/datasources/habits_local_datasource.dart';
import 'features/habits/data/datasources/habits_remote_datasource.dart';
import 'features/settings/presentation/screens/data_privacy_support_screens.dart';
import 'pages/app_shell.dart';
import 'theme/app_theme.dart';

// Lazy singleton references – accessible app-wide
late final ConnectivityService connectivityService;
late final SyncManager syncManager;
late final ReminderNotificationService reminderService;
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Supabase ────────────────────────────────────────────────────────────────
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    // ignore: deprecated_member_use
    anonKey: AppConfig.supabaseAnonKey,
  );

  // ── Warm up the local database ──────────────────────────────────────────────
  await DatabaseHelper.database;

  // ── Connectivity + Sync + Reminders ─────────────────────────────────────────
  connectivityService = ConnectivityService()..initialize();
  reminderService = ReminderNotificationService();

  syncManager = SyncManager(
    local: HabitsLocalDatasource(),
    remote: HabitsRemoteDatasource(),
    connectivity: connectivityService,
  )..initialize();

  final initialPrefsProvider = PreferencesProvider(
    onSync: () => syncManager.scheduleSync(
      debounce: const Duration(milliseconds: 250),
    ),
    onLocalSaveStart: syncManager.recordLocalSaveStart,
    onLocalSaveSuccess: () => syncManager.recordLocalSaveSuccess(),
    onLocalSaveError: syncManager.recordLocalSaveFailure,
    remoteSyncStream: syncManager.onRemoteChangesApplied,
    onPreferencesApplied: (prefs) {
      syncManager.autoSyncEnabled = prefs.autoSyncEnabled;
      syncManager.wifiOnlySync = prefs.wifiOnlySync;
      reminderService.configure(
        preferences: prefs,
        onAlert: (alert) {
          rootScaffoldMessengerKey.currentState?.showSnackBar(
            SnackBar(content: Text('${alert.title}: ${alert.body}')),
          );
        },
      );
    },
  );
  await initialPrefsProvider.loadDeviceAppearanceFallback();

  // ── System UI ───────────────────────────────────────────────────────────────
  SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0B0F17),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(HabitTrackerApp(
    preferencesProvider: initialPrefsProvider,
    syncListenable: syncManager.state,
    onRetrySync: () => syncManager.syncNow(forceRetryFailed: true),
    onSyncAndWait: () => syncManager.syncNow(forceRetryFailed: true, manual: true),
    reminderService: reminderService,
  ));
}

class HabitTrackerApp extends StatelessWidget {
  const HabitTrackerApp({
    super.key,
    this.habitsProvider,
    this.tasksProvider,
    this.profileProvider,
    this.preferencesProvider,
    this.syncListenable,
    this.onRetrySync,
    this.onSyncAndWait,
    this.reminderService,
    this.home,
  });

  final HabitsProvider? habitsProvider;
  final TasksProvider? tasksProvider;
  final ProfileProvider? profileProvider;
  final PreferencesProvider? preferencesProvider;
  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;
  final Future<void> Function()? onSyncAndWait;
  final ReminderNotificationService? reminderService;
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        if (habitsProvider != null)
          ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider!)
        else
          ChangeNotifierProvider<HabitsProvider>(
            create: (_) => HabitsProvider(
              onSync: () => syncManager.scheduleSync(
                debounce: const Duration(milliseconds: 250),
              ),
              onLocalSaveStart: syncManager.recordLocalSaveStart,
              onLocalSaveSuccess: () => syncManager.recordLocalSaveSuccess(),
              onLocalSaveError: syncManager.recordLocalSaveFailure,
              remoteSyncStream: syncManager.onRemoteChangesApplied,
            ),
          ),
        if (tasksProvider != null)
          ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider!)
        else
          ChangeNotifierProvider<TasksProvider>(
            create: (_) => TasksProvider(
              onSync: () => syncManager.scheduleSync(
                debounce: const Duration(milliseconds: 250),
              ),
              onLocalSaveStart: syncManager.recordLocalSaveStart,
              onLocalSaveSuccess: () => syncManager.recordLocalSaveSuccess(),
              onLocalSaveError: syncManager.recordLocalSaveFailure,
              remoteSyncStream: syncManager.onRemoteChangesApplied,
            ),
          ),
        if (profileProvider != null)
          ChangeNotifierProvider<ProfileProvider>.value(value: profileProvider!)
        else
          ChangeNotifierProvider<ProfileProvider>(
            create: (_) => ProfileProvider(
              onSync: () => syncManager.scheduleSync(
                debounce: const Duration(milliseconds: 250),
              ),
              onLocalSaveStart: syncManager.recordLocalSaveStart,
              onLocalSaveSuccess: () => syncManager.recordLocalSaveSuccess(),
              onLocalSaveError: syncManager.recordLocalSaveFailure,
              remoteSyncStream: syncManager.onRemoteChangesApplied,
            ),
          ),
        if (preferencesProvider != null)
          ChangeNotifierProvider<PreferencesProvider>.value(
            value: preferencesProvider!,
          )
        else
          ChangeNotifierProvider<PreferencesProvider>(
            create: (_) => PreferencesProvider(),
          ),
      ],
      child: Consumer<PreferencesProvider>(
        builder: (context, prefsProv, _) {
          final accent = prefsProv.accentOption;
          return MaterialApp(
            title: 'HabitFlow',
            scaffoldMessengerKey: rootScaffoldMessengerKey,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.buildLight(accent: accent.lightColor),
            darkTheme: AppTheme.buildDark(accent: accent.color),
            themeMode: prefsProv.themeMode,
            home: home ??
                _AuthGate(
                  syncListenable: syncListenable,
                  onRetrySync: onRetrySync,
                  onSyncAndWait: onSyncAndWait,
                  reminderService: reminderService,
                ),
          );
        },
      ),
    );
  }
}

/// Listens to Supabase auth state and routes accordingly.
class _AuthGate extends StatefulWidget {
  const _AuthGate({
    this.syncListenable,
    this.onRetrySync,
    this.onSyncAndWait,
    this.reminderService,
  });

  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;
  final Future<void> Function()? onSyncAndWait;
  final ReminderNotificationService? reminderService;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  @override
  Widget build(BuildContext context) {
    final appLockEnabled =
        context.watch<PreferencesProvider>().preferences.appLockEnabled;

    return StreamBuilder(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session != null) {
          return AppLockGate(
            userId: session.user.id,
            lockEnabled: appLockEnabled,
            child: AppShell(
              syncListenable: widget.syncListenable,
              onRetrySync: widget.onRetrySync,
              onSyncAndWait: widget.onSyncAndWait,
              reminderService: widget.reminderService,
            ),
          );
        }
        return const LoginScreen();
      },
    );
  }
}
