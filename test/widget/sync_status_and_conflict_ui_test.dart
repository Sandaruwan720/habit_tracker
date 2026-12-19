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
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_auth_and_profile.dart';
import '../helpers/fake_cloud_sync_server.dart';
import '../helpers/pump_app_helpers.dart';

Widget _buildSyncTestApp(AppDatabase db, FakeCloudSyncServer server) {
  final fakeAuth = FakeAuthRepository(
    initialState: const AuthState.authenticated(
      AuthUser(
        id: 'user-a',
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
      syncPlatformHooksEnabledProvider.overrideWithValue(false),
      remoteSyncDataSourceProvider.overrideWithValue(
        server.clientFor(initialAuthenticatedUserId: 'user-a'),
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
    'Displays sync state, runs manual Sync Now, surfaces conflict card, and resolves via Use Cloud',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final repo = DriftHabitRepository(db);

      final habit = await repo.createHabit(
        userId: 'user-a',
        name: 'Evening Walk',
        icon: 'directions_walk',
        color: 0xFF10B981,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-01',
      );

      await tester.pumpWidget(_buildSyncTestApp(db, server));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      // Overview shows pending status before sync (platform auto-startup disabled in test hook).
      expect(find.text('Saved locally (1 pending)'), findsWidgets);

      // Navigate to Settings -> Two-Way Cloud Sync & Conflicts.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Two-Way Cloud Sync & Conflicts'), findsOneWidget);

      final syncNowBtn = find.widgetWithText(FilledButton, 'Sync Now');
      await tester.ensureVisible(syncNowBtn);
      await tester.tap(syncNowBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Synced'), findsWidgets);
      expect(server.rowsFor('user-a', 'habit').length, 1);

      // Simulate Device B advancing server habit to v2 while Device A updates locally from v1.
      final cloudRow = server.tables['habits']![habit.id]!;
      server.tables['habits']![habit.id] = Map<String, dynamic>.from(cloudRow)
        ..['name'] = 'Cloud Walk v2'
        ..['version'] = 2
        ..['updated_at'] = DateTime.utc(
          2026,
          12,
          19,
          14,
          0,
          0,
        ).toIso8601String();

      await repo.updateHabit(habit.copyWith(name: 'Local Walk v2'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      // Manual sync triggers conflict detection & surfaces interactive conflict card.
      await tester.ensureVisible(syncNowBtn);
      await tester.tap(syncNowBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Sync Conflict (habit)'), findsOneWidget);
      expect(find.textContaining('Local Walk v2'), findsOneWidget);
      expect(find.textContaining('Cloud Walk v2'), findsOneWidget);

      // Choose "Use Cloud" -> resolves conflict, replaces local name, clears conflict card.
      final useCloudBtn = find.widgetWithText(OutlinedButton, 'Use Cloud');
      await tester.ensureVisible(useCloudBtn);
      await tester.tap(useCloudBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Sync Conflict (habit)'), findsNothing);
      final updatedLocal = await repo.getHabitById('user-a', habit.id);
      expect(updatedLocal?.name, 'Cloud Walk v2');
      expect(updatedLocal?.version, 2);

      await cleanupWidgetTestDb(tester, db);
    },
  );
}
