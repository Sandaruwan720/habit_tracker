import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/app/app.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildTestApp({
  required Size size,
  ThemeMode initialTheme = ThemeMode.light,
  AppEnvironment environment = const AppEnvironment(
    flavor: AppFlavor.development,
    supabaseUrl: '',
    supabasePublishableKey: '',
  ),
}) {
  final store = InMemoryThemeStore(initialTheme);
  return ProviderScope(
    overrides: [
      themePreferenceStoreProvider.overrideWithValue(store),
      appEnvironmentProvider.overrideWithValue(environment),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size),
      child: const HabitFlowApp(),
    ),
  );
}

void main() {
  testWidgets(
    'Desktop layout renders collapsible sidebar, navigates, and switches theme',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildTestApp(size: const Size(1280, 800)));
      await tester.pumpAndSettle();

      // Overview renders with pending Supabase setup banner.
      expect(find.text('Welcome to HabitFlow'), findsOneWidget);
      expect(
        find.text('Supabase Client Configuration Pending (Phase 1)'),
        findsOneWidget,
      );

      // Sidebar destinations exist.
      expect(find.text('My Habits'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Collapse sidebar cleanly.
      await tester.tap(find.byTooltip('Collapse sidebar'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand sidebar'), findsOneWidget);

      // Expand sidebar and navigate to Settings.
      await tester.tap(find.byTooltip('Expand sidebar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Theme Mode'), findsOneWidget);

      // Switch to Dark mode and verify Theme brightness updates.
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(scaffoldContext).brightness, Brightness.dark);
    },
  );

  testWidgets('Tablet layout renders NavigationRail without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(768, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_buildTestApp(size: const Size(768, 900)));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Welcome to HabitFlow'), findsOneWidget);

    await tester.tap(find.text('Analytics').first);
    await tester.pumpAndSettle();
    expect(find.text('Analytics & Reports'), findsOneWidget);
  });

  testWidgets(
    'Mobile layout uses bottom NavigationBar and More sheet for secondary routes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_buildTestApp(size: const Size(390, 844)));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      // Navigate via primary bottom bar tab.
      await tester.tap(find.text('My Habits'));
      await tester.pumpAndSettle();
      expect(find.text('My Habits'), findsWidgets);

      // Open More sheet and navigate to Goals.
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('More Sections'), findsOneWidget);
      await tester.tap(find.text('Goals'));
      await tester.pumpAndSettle();
      expect(find.text('Goals & Milestones'), findsOneWidget);
    },
  );

  testWidgets('Configured public Supabase environment hides pending warning', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _buildTestApp(
        size: const Size(1280, 800),
        environment: const AppEnvironment(
          flavor: AppFlavor.production,
          supabaseUrl: 'https://habitflow-demo.supabase.co',
          supabasePublishableKey: 'sb_publishable_public_only',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Public Supabase environment configured (https://habitflow-demo.supabase.co).',
      ),
      findsOneWidget,
    );
    // Ensure key value is never rendered in UI.
    expect(find.textContaining('sb_publishable_public_only'), findsNothing);
  });
}
