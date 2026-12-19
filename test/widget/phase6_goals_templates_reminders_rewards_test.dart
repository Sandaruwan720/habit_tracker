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
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/services/notifications/notification_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../helpers/fake_auth_and_profile.dart';
import '../helpers/pump_app_helpers.dart';

class _FakeNotificationGateway implements LocalNotificationGateway {
  final List<({int id, String title, String body, String channelKey})> shown =
      [];
  final List<({int id, String title, tz.TZDateTime scheduledAt})> scheduled =
      [];
  int cancelAllCalls = 0;
  bool permissionGranted = true;
  int requestCalls = 0;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<NotificationPermissionStatus> checkPermissionStatus() async {
    return NotificationPermissionStatus(
      isGranted: permissionGranted,
      canPrompt: !permissionGranted,
      statusLabel: permissionGranted ? 'Granted' : 'Permission denied',
      platformDeliveryNote: 'Test notification gateway.',
    );
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    requestCalls++;
    permissionGranted = true;
    return checkPermissionStatus();
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelKey,
    String? payload,
  }) async {
    shown.add((id: id, title: title, body: body, channelKey: channelKey));
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledAt,
    required String channelKey,
    String? payload,
  }) async {
    scheduled.add((id: id, title: title, scheduledAt: scheduledAt));
  }

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
  }
}

Future<String> _seedExistingHabit(AppDatabase db) async {
  final habitRepo = DriftHabitRepository(db);
  final existing = await habitRepo.createHabit(
    userId: 'user-1',
    name: 'Existing Journal',
    icon: 'edit_note',
    color: 0xFF0F766E,
    habitType: HabitType.boolean,
    schedule: const HabitSchedule.everyDay(),
    startDate: '2026-12-10',
  );
  await habitRepo.createHabitLog(
    userId: 'user-1',
    habitId: existing.id,
    localDate: '2026-12-18',
    isCompleted: true,
  );
  await habitRepo.createHabitLog(
    userId: 'user-1',
    habitId: existing.id,
    localDate: '2026-12-19',
    isCompleted: true,
  );
  return existing.id;
}

Widget _buildPhase6TestApp({
  required AppDatabase db,
  required Size size,
  required _FakeNotificationGateway notificationGateway,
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
      notificationGatewayProvider.overrideWithValue(notificationGateway),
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
    'Desktop flow covers Starter Templates (non-overwrite), Goals & Milestones, Reminders, Settings Quiet Hours, and Opt-in Achievements',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await _seedExistingHabit(db);
      final fakeNotifs = _FakeNotificationGateway();

      await tester.pumpWidget(
        _buildPhase6TestApp(
          db: db,
          size: const Size(1280, 900),
          notificationGateway: fakeNotifs,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Routines -> Starter Templates -> preview Hydration, toggle off 1 item,
      // apply, and confirm Existing Journal stays untouched.
      await tester.tap(find.text('Routines').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Starter Templates'));
      await tester.pumpAndSettle();

      expect(find.text('Starter Routine Templates'), findsOneWidget);
      expect(find.text('Study'), findsOneWidget);
      expect(find.text('Hydration'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Hydration'));
      await tester.pumpAndSettle();
      expect(find.text('Morning Water Glass'), findsOneWidget);
      expect(find.text('Daily Water Intake'), findsOneWidget);

      // Uncheck Daily Water Intake so only Morning Water Glass is created.
      await tester.tap(find.text('Daily Water Intake'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Apply Hydration'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Hydration'), findsWidgets);
      expect(find.text('Morning Water Glass'), findsOneWidget);

      // Verify Existing Journal still present in My Habits.
      await tester.tap(find.text('My Habits').first);
      await tester.pumpAndSettle();
      expect(find.text('Existing Journal'), findsOneWidget);

      // 2. Open Existing Journal -> Add Reminder + Quick Snooze 15m.
      await tester.tap(find.text('Existing Journal'));
      await tester.pumpAndSettle();

      final addReminderBtn = find.text('Add Reminder');
      await tester.ensureVisible(addReminderBtn);
      await tester.tap(addReminderBtn);
      await tester.pumpAndSettle();

      expect(find.text('Reminder time'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('Follows habit schedule'), findsOneWidget);

      final snoozeChip = find.widgetWithText(ActionChip, '15m');
      await tester.ensureVisible(snoozeChip);
      await tester.tap(snoozeChip);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.textContaining('Reminder snoozed until'), findsOneWidget);
      expect(fakeNotifs.scheduled, isNotEmpty);

      // 3. Goals -> Create Goal linked to Existing Journal -> verify milestone calculation.
      await tester.tap(find.text('Goals').first);
      await tester.pumpAndSettle();
      expect(find.text('Goals & Milestones'), findsOneWidget);

      await tester.tap(find.text('Create First Goal'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Goal title'),
        'Journal 4 Days',
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Target'), '4');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Unit'),
        'days',
      );
      final habitChip = find.widgetWithText(FilterChip, 'Existing Journal');
      await tester.ensureVisible(habitChip);
      await tester.tap(habitChip);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Create Goal'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Journal 4 Days'), findsOneWidget);
      // 2 logs already exist on Dec 18 & 19? Goal startDate defaults to today (Dec 19),
      // so Dec 19 counts as 1/4 (25.0% milestone reached!).
      expect(find.text('1 / 4 days'), findsOneWidget);
      expect(find.text('25.0%'), findsOneWidget);

      final notifyBtn = find.text('Notify 25%');
      await tester.ensureVisible(notifyBtn);
      await tester.tap(notifyBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(
        fakeNotifs.shown.any((n) => n.channelKey == 'habitflow_milestones'),
        isTrue,
      );

      // 4. Achievements -> starts disabled by default -> enable -> create & claim reward.
      await tester.tap(find.text('Achievements').first);
      await tester.pumpAndSettle();

      expect(find.text('Optional Achievements'), findsOneWidget);
      expect(find.text('Optional Rewards Are Turned Off'), findsOneWidget);

      await tester.tap(find.text('Enable Optional Rewards'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.textContaining('Level 1'), findsOneWidget);
      expect(find.text('First Step'), findsOneWidget);

      await tester.tap(find.text('Add Reward'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reward title'),
        'Afternoon Tea',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Point cost'),
        '10',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add Reward').last);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Afternoon Tea'), findsOneWidget);
      final claimBtn = find.text('Claim Reward');
      await tester.ensureVisible(claimBtn);
      await tester.tap(claimBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('Claimed'), findsOneWidget);

      // 5. Settings -> Reminders, Quiet Hours & Rewards -> Send Test Notification.
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();

      expect(find.text('Reminders, Quiet Hours & Rewards'), findsOneWidget);
      final testNotifBtn = find.text('Send Test Notification');
      await tester.ensureVisible(testNotifBtn);
      await tester.tap(testNotifBtn);
      await tester.pumpAndSettle();
      expect(
        fakeNotifs.shown.any((n) => n.title == 'HabitFlow Reminders Active'),
        isTrue,
      );

      expect(tester.takeException(), isNull);
      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets(
    'Mobile layout renders Goals, Routines, Achievements, and Settings without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await _seedExistingHabit(db);
      final fakeNotifs = _FakeNotificationGateway();

      await tester.pumpWidget(
        _buildPhase6TestApp(
          db: db,
          size: const Size(390, 844),
          notificationGateway: fakeNotifs,
        ),
      );
      await tester.pumpAndSettle();

      for (final section in [
        ('Goals', 'Goals & Milestones'),
        ('Routines', 'Routines'),
        ('Achievements', 'Optional Achievements'),
        ('Settings', 'Settings'),
      ]) {
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(section.$1).last);
        await tester.pumpAndSettle();
        expect(find.text(section.$2), findsWidgets);
        expect(tester.takeException(), isNull);
      }

      await cleanupWidgetTestDb(tester, db);
    },
  );
}
