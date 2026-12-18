import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/app.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Initializes platform bindings, preloads persisted theme settings to avoid
/// startup flash, validates compile-time environment config, and boots the app.
Future<void> bootstrap({AppEnvironment? environmentOverride}) async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  final themeStore = SharedPreferencesThemeStore(preferences);
  final environment = environmentOverride ?? AppEnvironment.fromDartDefines();

  runApp(
    ProviderScope(
      overrides: [
        themePreferenceStoreProvider.overrideWithValue(themeStore),
        appEnvironmentProvider.overrideWithValue(environment),
      ],
      child: const HabitFlowApp(),
    ),
  );
}
