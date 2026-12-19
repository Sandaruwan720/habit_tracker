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

Widget _buildHabitApp(AppDatabase db) {
  final fakeAuth = FakeAuthRepository(
    initialState: const AuthState.authenticated(
      AuthUser(
        id: 'user-1',
        email: 'alex@habitflow.test',
        isEmailVerified: true,
        displayNameHint: 'Alex Morgan',
      ),
    ),
  );
  final fakeProfile = FakeProfileRepository();

  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      todayLocalDateProvider.overrideWithValue('2026-12-19'),
      themePreferenceStoreProvider.overrideWithValue(
        InMemoryThemeStore(ThemeMode.light),
      ),
      appEnvironmentProvider.overrideWithValue(
        const AppEnvironment(
          flavor: AppFlavor.development,
          supabaseUrl: 'https://habitflow-demo.supabase.co',
          supabasePublishableKey: 'sb_publishable_public_only',
        ),
      ),
      supabaseBootstrapStateProvider.overrideWithValue(
        const SupabaseBootstrapState(phase: SupabaseInitPhase.initialized),
      ),
      authRepositoryProvider.overrideWithValue(fakeAuth),
      profileRepositoryProvider.overrideWithValue(fakeProfile),
    ],
    child: const HabitFlowApp(),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'Creates count & boolean habits offline, checks in, undoes, and manages routines/history',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await tester.pumpWidget(_buildHabitApp(db));
      await tester.pumpAndSettle();

      // Starts with empty Today state.
      expect(find.text('No habits yet'), findsOneWidget);

      // Create a Count habit via wizard.
      await tester.tap(find.text('Create Your First Habit'));
      await tester.pumpAndSettle();
      expect(find.text('Create a New Habit'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Habit name'),
        'Drink Water',
      );
      final countChip = find.widgetWithText(ChoiceChip, 'Count');
      await tester.ensureVisible(countChip);
      await tester.tap(countChip);
      await tester.pumpAndSettle();

      final targetField = find.widgetWithText(TextFormField, 'Daily target');
      await tester.ensureVisible(targetField);
      await tester.enterText(targetField, '8');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Unit'),
        'glasses',
      );

      final createButton = find.widgetWithText(FilledButton, 'Create Habit');
      await tester.ensureVisible(createButton);
      await tester.tap(createButton);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      // Back on Overview or Habits, navigate to Overview and check Today dashboard.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();

      expect(find.text('Drink Water'), findsOneWidget);
      expect(find.text('0 / 8 glasses'), findsOneWidget);

      // Increment count with +1.
      await tester.tap(find.text('+1'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('1 / 8 glasses'), findsOneWidget);

      // Verify outbox recorded create + log mutations locally.
      final outboxCount = await db.outboxDao.countUnresolved('user-1');
      expect(outboxCount, 2);

      // Let the +1 undo snackbar dismiss so it does not cover bottom controls.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Create a Boolean habit and test Mark Done + Undo.
      await tester.tap(find.text('New Habit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Habit name'),
        'Morning Stretch',
      );
      final createBoolBtn = find.widgetWithText(FilledButton, 'Create Habit');
      await tester.ensureVisible(createBoolBtn);
      await tester.tap(createBoolBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(find.text('Morning Stretch'), findsOneWidget);

      final markDone = find.text('Mark Done');
      await tester.ensureVisible(markDone);
      await tester.tap(markDone);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Completed (Undo)'), findsOneWidget);

      // Undo check-in via Undo button on card.
      final completedUndo = find.text('Completed (Undo)');
      await tester.ensureVisible(completedUndo);
      await tester.tap(completedUndo);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Mark Done'), findsOneWidget);

      // Navigate to Routines and create a Morning routine.
      await tester.tap(find.text('Routines'));
      await tester.pumpAndSettle();
      expect(find.text('No routines yet'), findsOneWidget);
      await tester.tap(find.text('Create First Routine'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Routine name'),
        'Morning Focus',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Morning Focus'), findsOneWidget);

      // Navigate to My Habits, search, and open Detail/History.
      await tester.tap(find.text('My Habits'));
      await tester.pumpAndSettle();
      expect(find.text('Drink Water'), findsOneWidget);
      expect(find.text('Morning Stretch'), findsOneWidget);

      await tester.tap(find.text('Drink Water'));
      await tester.pumpAndSettle();
      expect(find.text('Local Check-in History'), findsOneWidget);

      await cleanupWidgetTestDb(tester, db);
    },
  );
}
