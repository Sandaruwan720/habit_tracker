import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeModeController', () {
    test('loads saved theme mode without flashing default', () async {
      final store = InMemoryThemeStore(ThemeMode.dark);
      final container = ProviderContainer(
        overrides: [themePreferenceStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      expect(container.read(themeModeControllerProvider), ThemeMode.dark);

      await container
          .read(themeModeControllerProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(container.read(themeModeControllerProvider), ThemeMode.light);
      expect(store.loadThemeMode(), ThemeMode.light);

      await container
          .read(themeModeControllerProvider.notifier)
          .cycleThemeMode();
      expect(container.read(themeModeControllerProvider), ThemeMode.dark);
    });

    test('SharedPreferencesThemeStore persists and restores modes', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesThemeStore(prefs);

      expect(store.loadThemeMode(), ThemeMode.system);

      await store.saveThemeMode(ThemeMode.dark);
      expect(store.loadThemeMode(), ThemeMode.dark);

      await store.saveThemeMode(ThemeMode.light);
      expect(store.loadThemeMode(), ThemeMode.light);
    });
  });
}
