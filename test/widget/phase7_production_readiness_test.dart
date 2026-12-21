import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/app/app.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/features/settings/presentation/controllers/account_deletion_controller.dart';
import 'package:habitflow/features/settings/presentation/settings_screen.dart';
import 'package:habitflow/services/export/json_backup_service.dart';
import 'package:habitflow/services/notifications/notification_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helpers/fake_auth_and_profile.dart';
import '../helpers/pump_app_helpers.dart';

class _FakeDeletionClient implements RemoteAccountDeletionClient {
  int calls = 0;
  AppFailure? errorToThrow;

  @override
  Future<void> deleteRemoteAccount() async {
    calls++;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
  }
}

class _SilentNotificationGateway implements LocalNotificationGateway {
  @override
  Future<bool> initialize() async => true;

  @override
  Future<NotificationPermissionStatus> checkPermissionStatus() async =>
      const NotificationPermissionStatus(
        isGranted: true,
        canPrompt: false,
        statusLabel: 'Granted',
        platformDeliveryNote: 'Test gateway',
      );

  @override
  Future<NotificationPermissionStatus> requestPermission() =>
      checkPermissionStatus();

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelKey,
    String? payload,
  }) async {}

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledAt,
    required String channelKey,
    String? payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

Widget _buildPhase7App({
  required AppDatabase db,
  required Size size,
  required _FakeDeletionClient deletionClient,
  required JsonBackupService backupService,
  String? backupToRestoreJson,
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
      remoteAccountDeletionClientProvider.overrideWithValue(deletionClient),
      jsonBackupServiceProvider.overrideWithValue(backupService),
      backupJsonFileReaderProvider.overrideWithValue(
        () async => backupToRestoreJson,
      ),
      notificationGatewayProvider.overrideWithValue(
        _SilentNotificationGateway(),
      ),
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
    'Desktop Settings exports/restores JSON backup, views sanitized diagnostics, and completes confirmed account deletion',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // Prepare backup payload from a separate temp DB so Restore exercises real import.
      final seedDb = AppDatabase.forTesting(NativeDatabase.memory());
      final backupService = JsonBackupService(
        fileWriter: ({required filename, required content}) async =>
            'C:/exports/$filename',
        fileSharer: ({required filePath, required subject}) async => false,
      );
      await DriftHabitRepository(seedDb).createHabit(
        userId: 'other-device',
        name: 'Restored Evening Walk',
        icon: 'directions_run',
        color: 0xFF0F766E,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-10',
      );
      final backupExport = await backupService.buildAccountBackupJson(
        db: seedDb,
        userId: 'other-device',
      );
      await seedDb.close();

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final deletionClient = _FakeDeletionClient();

      await tester.pumpWidget(
        _buildPhase7App(
          db: db,
          size: const Size(1280, 900),
          deletionClient: deletionClient,
          backupService: backupService,
          backupToRestoreJson: backupExport.jsonContent,
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings.
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();

      // Restore JSON backup.
      final restoreBtn = find.text('Restore JSON Backup');
      await tester.ensureVisible(restoreBtn);
      await tester.tap(restoreBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining('Restored 1 record(s)'), findsOneWidget);

      // Export JSON backup.
      final exportJsonBtn = find.text('Export JSON Backup');
      await tester.ensureVisible(exportJsonBtn);
      await tester.tap(exportJsonBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining('Exported JSON backup'), findsOneWidget);

      // Check My Habits shows restored habit.
      await tester.tap(find.text('My Habits').first);
      await tester.pumpAndSettle();
      expect(find.text('Restored Evening Walk'), findsOneWidget);

      // Return to Settings -> Diagnostics dialog.
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();

      final viewLogsBtn = find.textContaining('View Logs');
      await tester.ensureVisible(viewLogsBtn);
      await tester.tap(viewLogsBtn);
      await tester.pumpAndSettle();
      expect(find.text('Sanitized Session Diagnostics'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Permanent Account Deletion requires typing DELETE.
      final deleteBtn = find.text('Delete My Account');
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('Confirm Permanent Account Deletion'), findsOneWidget);
      final confirmFilled = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Permanently Delete'),
      );
      expect(confirmFilled.onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextField, 'Type DELETE to confirm'),
        'DELETE',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Permanently Delete'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(deletionClient.calls, 1);
      final remaining =
          (await (db.select(
                db.habits,
              )..where((t) => t.userId.equals('user-1'))).get())
              .where((h) => h.deletedAt == null)
              .toList();
      expect(remaining, isEmpty);
      expect(
        find.text(
          'You are not signed in. Sign in to access your profile and cloud sync.',
        ),
        findsOneWidget,
      );
      final signInButton = find.widgetWithText(FilledButton, 'Sign In');
      await tester.ensureVisible(signInButton);
      await tester.tap(signInButton);
      await tester.pumpAndSettle();
      expect(find.text('Sign in to HabitFlow'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets(
    'Account deletion preserves local data and surfaces error when server deletion fails',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await DriftHabitRepository(db).createHabit(
        userId: 'user-1',
        name: 'Keep Me Safe',
        icon: 'check_circle',
        color: 0xFF0F766E,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-10',
      );

      final deletionClient = _FakeDeletionClient()
        ..errorToThrow = const SyncFailure(
          userMessage: 'Cloud account deletion requires internet access.',
          debugCode: 'OFFLINE',
        );

      await tester.pumpWidget(
        _buildPhase7App(
          db: db,
          size: const Size(1280, 900),
          deletionClient: deletionClient,
          backupService: JsonBackupService(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();

      final deleteBtn = find.text('Delete My Account');
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Type DELETE to confirm'),
        'DELETE',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Permanently Delete'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(
        find.text('Cloud account deletion requires internet access.'),
        findsOneWidget,
      );
      final remaining =
          (await (db.select(
                db.habits,
              )..where((t) => t.userId.equals('user-1'))).get())
              .where((h) => h.deletedAt == null)
              .toList();
      expect(remaining.single.name, 'Keep Me Safe');

      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets(
    'Mobile Settings renders Backup, Diagnostics, and Account Deletion cards cleanly without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await tester.pumpWidget(
        _buildPhase7App(
          db: db,
          size: const Size(390, 844),
          deletionClient: _FakeDeletionClient(),
          backupService: JsonBackupService(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();

      expect(find.text('Data Export & Backup'), findsOneWidget);
      expect(find.text('Diagnostics & Background Sync'), findsOneWidget);
      expect(find.text('Account Privacy & Deletion'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await cleanupWidgetTestDb(tester, db);
    },
  );
}
