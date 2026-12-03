import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/database/database_helper.dart';
import 'core/database/sync_manager.dart';
import 'core/network/connectivity_service.dart';
import 'core/providers/habits_provider.dart';
import 'core/providers/tasks_provider.dart';
import 'features/habits/data/datasources/habits_local_datasource.dart';
import 'features/habits/data/datasources/habits_remote_datasource.dart';
import 'theme/app_theme.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'pages/app_shell.dart';

// Lazy singleton references – accessible app-wide
late final ConnectivityService connectivityService;
late final SyncManager syncManager;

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

  // ── Connectivity + Sync ─────────────────────────────────────────────────────
  connectivityService = ConnectivityService()..initialize();

  syncManager = SyncManager(
    local: HabitsLocalDatasource(),
    remote: HabitsRemoteDatasource(),
    connectivity: connectivityService,
  )..initialize();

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
    syncListenable: syncManager.state,
    onRetrySync: () => syncManager.syncNow(forceRetryFailed: true),
  ));
}

class HabitTrackerApp extends StatelessWidget {
  const HabitTrackerApp({
    super.key,
    this.habitsProvider,
    this.tasksProvider,
    this.syncListenable,
    this.onRetrySync,
    this.home,
  });

  final HabitsProvider? habitsProvider;
  final TasksProvider? tasksProvider;
  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'HabitFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      home: home ??
          _AuthGate(
            syncListenable: syncListenable,
            onRetrySync: onRetrySync,
          ),
    );

    return MultiProvider(
      providers: [
        if (habitsProvider != null)
          ChangeNotifierProvider<HabitsProvider>.value(value: habitsProvider!)
        else
          ChangeNotifierProvider<HabitsProvider>(
            create: (_) => HabitsProvider(
              onSync: () => syncManager.syncNow(),
              remoteSyncStream: syncManager.onRemoteChangesApplied,
            ),
          ),
        if (tasksProvider != null)
          ChangeNotifierProvider<TasksProvider>.value(value: tasksProvider!)
        else
          ChangeNotifierProvider<TasksProvider>(
            create: (_) => TasksProvider(
              onSync: () => syncManager.syncNow(),
              remoteSyncStream: syncManager.onRemoteChangesApplied,
            ),
          ),
      ],
      child: app,
    );
  }
}

/// Listens to Supabase auth state and routes accordingly.
class _AuthGate extends StatefulWidget {
  const _AuthGate({
    this.syncListenable,
    this.onRetrySync,
  });

  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session != null) {
          return AppShell(
            syncListenable: widget.syncListenable,
            onRetrySync: widget.onRetrySync,
          );
        }
        return const LoginScreen();
      },
    );
  }
}
