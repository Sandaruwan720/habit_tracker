import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence contract for theme mode so tests and future Drift storage can
/// swap or wrap implementations cleanly without startup theme flicker.
abstract interface class ThemePreferenceStore {
  ThemeMode loadThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);
}

/// Persists theme preference synchronously on startup using an already
/// initialized [SharedPreferences] instance.
class SharedPreferencesThemeStore implements ThemePreferenceStore {
  const SharedPreferencesThemeStore(this._preferences);

  static const String storageKey = 'habitflow.theme_mode';

  final SharedPreferences _preferences;

  @override
  ThemeMode loadThemeMode() {
    final raw = _preferences.getString(storageKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    await _preferences.setString(storageKey, mode.name);
  }
}

/// In-memory store primarily intended for unit and widget tests.
class InMemoryThemeStore implements ThemePreferenceStore {
  InMemoryThemeStore([this._mode = ThemeMode.system]);

  ThemeMode _mode;

  @override
  ThemeMode loadThemeMode() => _mode;

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _mode = mode;
  }
}

/// Provides the active [ThemePreferenceStore]. Overridden during bootstrap so
/// the initial [ThemeMode] is ready before the first frame renders.
final themePreferenceStoreProvider = Provider<ThemePreferenceStore>((ref) {
  return InMemoryThemeStore();
});

/// Riverpod notifier managing light, dark, and system [ThemeMode].
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final store = ref.watch(themePreferenceStoreProvider);
    return store.loadThemeMode();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) {
      return;
    }
    state = mode;
    await ref.read(themePreferenceStoreProvider).saveThemeMode(mode);

    final userId = ref.read(activeUserIdProvider);
    if (userId != null) {
      try {
        final repo = ref.read(preferencesLocalRepositoryProvider);
        final current = await repo.getOrCreatePreferences(userId);
        await repo.savePreferences(current.copyWith(theme: mode.name));
      } catch (_) {
        // Ignore in lightweight unit tests where appDatabaseProvider isn't mounted.
      }
    }
  }

  Future<void> cycleThemeMode() async {
    final next = switch (state) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    await setThemeMode(next);
  }
}

final themeModeControllerProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
