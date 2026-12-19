import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/app/app.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_auth_and_profile.dart';
import '../helpers/pump_app_helpers.dart';

Widget _buildTestApp({
  required Size size,
  required AppDatabase db,
  ThemeMode initialTheme = ThemeMode.light,
  AppEnvironment environment = const AppEnvironment(
    flavor: AppFlavor.development,
    supabaseUrl: '',
    supabasePublishableKey: '',
  ),
  bool authenticated = true,
}) {
  final store = InMemoryThemeStore(initialTheme);
  final fakeAuth = FakeAuthRepository(
    initialState: authenticated
        ? const AuthState.authenticated(
            AuthUser(
              id: 'user-1',
              email: 'alex@habitflow.test',
              isEmailVerified: true,
              displayNameHint: 'Alex Morgan',
            ),
          )
        : const AuthState.unauthenticated(),
  );
  final fakeProfile = FakeProfileRepository();

  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      themePreferenceStoreProvider.overrideWithValue(store),
      appEnvironmentProvider.overrideWithValue(environment),
      supabaseBootstrapStateProvider.overrideWithValue(
        environment.validate().isConfigured
            ? const SupabaseBootstrapState(phase: SupabaseInitPhase.initialized)
            : const SupabaseBootstrapState(
                phase: SupabaseInitPhase.unconfigured,
              ),
      ),
      authRepositoryProvider.overrideWithValue(fakeAuth),
      profileRepositoryProvider.overrideWithValue(fakeProfile),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: size),
      child: const HabitFlowApp(),
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'Desktop layout renders collapsible sidebar, navigates, and switches theme',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());

      await tester.pumpWidget(
        _buildTestApp(size: const Size(1280, 800), db: db),
      );
      await tester.pumpAndSettle();

      // Overview greets the signed-in user and shows pending config when empty.
      expect(find.text('Welcome, Alex Morgan'), findsOneWidget);
      expect(
        find.text('Supabase Client Configuration Pending (Phase 1)'),
        findsOneWidget,
      );

      // Sidebar destinations exist.
      expect(find.text('My Habits'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Collapse and expand sidebar cleanly.
      await tester.tap(find.byTooltip('Collapse sidebar'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Expand sidebar'), findsOneWidget);

      await tester.tap(find.byTooltip('Expand sidebar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Theme Mode'), findsOneWidget);
      expect(find.text('Local SQLite Database & Outbox'), findsOneWidget);

      // Switch to Dark mode and verify Theme brightness updates & queues outbox.
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(scaffoldContext).brightness, Brightness.dark);

      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets('Tablet layout renders NavigationRail without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(768, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = AppDatabase.forTesting(NativeDatabase.memory());

    await tester.pumpWidget(_buildTestApp(size: const Size(768, 900), db: db));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Welcome, Alex Morgan'), findsOneWidget);

    await tester.tap(find.text('Analytics').first);
    await tester.pumpAndSettle();
    expect(find.text('Analytics & Reports'), findsOneWidget);

    await cleanupWidgetTestDb(tester, db);
  });

  testWidgets(
    'Mobile layout uses bottom NavigationBar and More sheet for secondary routes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());

      await tester.pumpWidget(
        _buildTestApp(size: const Size(390, 844), db: db),
      );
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

      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets('Configured public Supabase environment hides pending warning', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = AppDatabase.forTesting(NativeDatabase.memory());

    await tester.pumpWidget(
      _buildTestApp(
        size: const Size(1280, 800),
        db: db,
        environment: const AppEnvironment(
          flavor: AppFlavor.production,
          supabaseUrl: 'https://habitflow-demo.supabase.co',
          supabasePublishableKey: 'sb_publishable_public_only',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Supabase Client Configuration Pending (Phase 1)'),
      findsNothing,
    );

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Public Supabase environment configured (https://habitflow-demo.supabase.co).',
      ),
      findsOneWidget,
    );
    // Ensure key value is never rendered in UI.
    expect(find.textContaining('sb_publishable_public_only'), findsNothing);

    await cleanupWidgetTestDb(tester, db);
  });
}
