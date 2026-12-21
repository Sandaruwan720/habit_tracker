import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/app.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/config/app_environment_loader.dart';
import 'package:habitflow/core/diagnostics/app_diagnostics_service.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:habitflow/features/authentication/data/repositories/supabase_auth_repository.dart';
import 'package:habitflow/features/authentication/domain/repositories/auth_repository.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/data/datasources/local_profile_cache.dart';
import 'package:habitflow/features/profile/data/repositories/supabase_profile_repository.dart';
import 'package:habitflow/features/profile/domain/repositories/profile_repository.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/services/background/background_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Initializes platform bindings, preloads persisted theme settings, opens the
/// Drift SQLite local database, initializes Supabase when configured, and boots.
Future<void> bootstrap({
  AppEnvironment? environmentOverride,
  AppDatabase? databaseOverride,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  AppDiagnosticsService.instance.installGlobalHandlers();

  final preferences = await SharedPreferences.getInstance();
  final themeStore = SharedPreferencesThemeStore(preferences);
  final database = databaseOverride ?? await AppDatabase.openProduction();
  final profileCache = DriftProfileCache(database);
  final environment = environmentOverride ?? AppEnvironmentLoader.load();

  final supabaseState = await SupabaseClientService.initializeIfConfigured(
    environment,
  );

  final AuthRepository authRepository;
  final ProfileRepository profileRepository;
  final sb.SupabaseClient? supabaseClient;

  if (supabaseState.isReady) {
    final client = sb.Supabase.instance.client;
    supabaseClient = client;
    authRepository = SupabaseAuthRepository(client);
    profileRepository = SupabaseProfileRepository(client, profileCache);
  } else {
    supabaseClient = null;
    authRepository = UnconfiguredAuthRepository(supabaseState.errorMessage);
    profileRepository = UnconfiguredProfileRepository();
  }

  if (databaseOverride == null) {
    await BackgroundSyncService().configureBestEffortSync();
  }

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        themePreferenceStoreProvider.overrideWithValue(themeStore),
        localProfileCacheProvider.overrideWithValue(profileCache),
        appEnvironmentProvider.overrideWithValue(environment),
        supabaseBootstrapStateProvider.overrideWithValue(supabaseState),
        supabaseClientProvider.overrideWithValue(supabaseClient),
        authRepositoryProvider.overrideWithValue(authRepository),
        profileRepositoryProvider.overrideWithValue(profileRepository),
      ],
      child: const HabitFlowApp(),
    ),
  );
}
