import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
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
import 'package:habitflow/data/repositories/drift_organization_repository.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/services/export/csv_export_service.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_auth_and_profile.dart';
import '../helpers/pump_app_helpers.dart';

Future<void> _seedPhase5Data(AppDatabase db) async {
  final categoryRepo = DriftCategoryRepository(db);
  final habitRepo = DriftHabitRepository(db);

  final healthCat = await categoryRepo.createCategory(
    userId: 'user-1',
    name: 'Health',
    icon: 'favorite',
    color: 0xFF0F766E,
  );
  final focusCat = await categoryRepo.createCategory(
    userId: 'user-1',
    name: 'Focus',
    icon: 'menu_book',
    color: 0xFF4338CA,
  );

  final meditation = await habitRepo.createHabit(
    userId: 'user-1',
    categoryId: healthCat.id,
    name: 'Morning Meditation',
    icon: 'self_improvement',
    color: 0xFF0F766E,
    habitType: HabitType.boolean,
    schedule: const HabitSchedule.everyDay(),
    startDate: '2026-12-10',
  );
  final reading = await habitRepo.createHabit(
    userId: 'user-1',
    categoryId: focusCat.id,
    name: 'Read Book',
    icon: 'menu_book',
    color: 0xFF4338CA,
    habitType: HabitType.duration,
    schedule: const HabitSchedule.everyDay(),
    targetValue: 30,
    unit: 'min',
    startDate: '2026-12-10',
  );

  await habitRepo.createHabitLog(
    userId: 'user-1',
    habitId: meditation.id,
    localDate: '2026-12-18',
    isCompleted: true,
    note: 'Quiet session',
  );
  await habitRepo.createHabitLog(
    userId: 'user-1',
    habitId: meditation.id,
    localDate: '2026-12-19',
    isCompleted: true,
  );
  await habitRepo.createHabitLog(
    userId: 'user-1',
    habitId: reading.id,
    localDate: '2026-12-19',
    durationSeconds: 2100, // 35 min
    isCompleted: true,
  );
}

Widget _buildPhase5TestApp({
  required AppDatabase db,
  required Size size,
  required CsvExportService csvService,
}) {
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
      todayLocalDateProvider.overrideWithValue('2026-12-20'),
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
      csvExportServiceProvider.overrideWithValue(csvService),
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
    'Desktop Calendar edits historical check-in, protects future dates, renders Analytics charts, and exports CSV',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await _seedPhase5Data(db);

      final exportedFiles = <String, String>{};
      final csvService = CsvExportService(
        fileWriter: ({required filename, required content}) async {
          exportedFiles[filename] = content;
          return 'C:/exports/$filename';
        },
        fileSharer: ({required filePath, required subject}) async => false,
      );

      await tester.pumpWidget(
        _buildPhase5TestApp(
          db: db,
          size: const Size(1280, 900),
          csvService: csvService,
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to Calendar & History.
      await tester.tap(find.text('Calendar').first);
      await tester.pumpAndSettle();

      expect(find.text('Calendar & History'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Missed'), findsOneWidget);

      // Select historical day Dec 18 and edit its check-in note.
      await tester.tap(find.text('18').first);
      await tester.pumpAndSettle();

      expect(find.text('Note: Quiet session'), findsOneWidget);
      final editButtons = find.widgetWithText(OutlinedButton, 'Edit log');
      await tester.ensureVisible(editButtons.first);
      await tester.tap(editButtons.first);
      await tester.pumpAndSettle();

      expect(find.text('Edit Check-in (2026-12-18)'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Note (optional)'),
        'Deep focus breath',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Note: Deep focus breath'), findsOneWidget);

      // Verify future day Dec 22 shows upcoming notice and blocks check-in actions.
      await tester.tap(find.text('22').first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('future dates are never marked missed'),
        findsOneWidget,
      );

      // Switch to Week view and back without overflow.
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Navigate to Analytics & Reports.
      await tester.tap(find.text('Analytics').first);
      await tester.pumpAndSettle();

      expect(find.text('Analytics & Reports'), findsOneWidget);
      expect(find.byType(LineChart), findsOneWidget);
      expect(find.byType(BarChart), findsOneWidget);
      expect(find.text('52-Week Consistency Heatmap'), findsOneWidget);
      expect(find.text('Most Consistent Habits'), findsOneWidget);
      expect(find.text('Per-Habit Success Rate & Averages'), findsOneWidget);
      expect(
        find.text('How completion percentages are calculated'),
        findsOneWidget,
      );

      // Switch timeframe to 7D and verify CSV export works.
      await tester.tap(find.text('7D'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Export Summary CSV'));
      await tester.pumpAndSettle();

      expect(
        exportedFiles['habitflow_analytics_7d_2026-12-20.csv'],
        contains('Morning Meditation'),
      );
      expect(find.textContaining('Exported'), findsOneWidget);

      // Also verify Settings -> Data Export works cleanly.
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();

      final settingsExportBtn = find.widgetWithText(
        FilledButton,
        'Export Summary CSV',
      );
      await tester.ensureVisible(settingsExportBtn);
      await tester.tap(settingsExportBtn);
      await tester.pumpAndSettle();
      expect(
        exportedFiles['habitflow_analytics_30d_2026-12-20.csv'],
        contains('Read Book'),
      );

      expect(tester.takeException(), isNull);
      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets('Mobile layout renders Calendar and Analytics without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await _seedPhase5Data(db);

    final csvService = CsvExportService(
      fileWriter: ({required filename, required content}) async =>
          'C:/exports/$filename',
      fileSharer: ({required filePath, required subject}) async => false,
    );

    await tester.pumpWidget(
      _buildPhase5TestApp(
        db: db,
        size: const Size(390, 844),
        csvService: csvService,
      ),
    );
    await tester.pumpAndSettle();

    // Primary mobile NavigationBar -> Calendar.
    await tester.tap(find.text('Calendar').first);
    await tester.pumpAndSettle();
    expect(find.text('Calendar & History'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Primary mobile NavigationBar -> Analytics.
    await tester.tap(find.text('Analytics').first);
    await tester.pumpAndSettle();
    expect(find.text('Analytics & Reports'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);

    await cleanupWidgetTestDb(tester, db);
  });
}
