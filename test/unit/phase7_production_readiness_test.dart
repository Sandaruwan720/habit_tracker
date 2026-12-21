import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/diagnostics/app_diagnostics_service.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_achievement_repository.dart';
import 'package:habitflow/data/repositories/drift_goal_repository.dart';
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/data/repositories/drift_organization_repository.dart';
import 'package:habitflow/data/repositories/drift_preferences_and_outbox_repository.dart';
import 'package:habitflow/data/repositories/drift_reminder_repository.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/services/background/background_sync_service.dart';
import 'package:habitflow/services/export/json_backup_service.dart';

class _FakeBackgroundSyncGateway implements BackgroundSyncGateway {
  int initCalls = 0;
  int registerCalls = 0;
  int cancelCalls = 0;
  bool shouldThrow = false;

  @override
  Future<void> initializeDispatcher() async {
    if (shouldThrow) throw Exception('platform init error');
    initCalls++;
  }

  @override
  Future<void> registerPeriodicSync({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
  }) async {
    if (shouldThrow) throw Exception('platform register error');
    registerCalls++;
  }

  @override
  Future<void> cancelAll() async {
    cancelCalls++;
  }
}

void main() {
  group('AppDiagnosticsService secret & PII sanitization', () {
    test('redacts emails, JWTs, bearer headers, keys, and Supabase URLs', () {
      const raw =
          'Auth error for user@example.com with Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.abc.def '
          'and sb_publishable_12345_abc plus sb_secret_xyz999 at '
          'https://pqleskvyygmigjblwgxk.supabase.co/rest/v1/habits?apikey=secret123';

      final sanitized = AppDiagnosticsService.sanitize(raw);
      expect(sanitized, isNot(contains('user@example.com')));
      expect(sanitized, isNot(contains('eyJhbGci')));
      expect(sanitized, isNot(contains('sb_publishable_')));
      expect(sanitized, isNot(contains('sb_secret_')));
      expect(sanitized, isNot(contains('pqleskvyygmigjblwgxk')));
      expect(sanitized, isNot(contains('secret123')));
      expect(sanitized, contains('[EMAIL_REDACTED]'));
      expect(sanitized, contains('Bearer [REDACTED]'));
      expect(sanitized, contains('[KEY_REDACTED]'));
      expect(sanitized, contains('https://[PROJECT].supabase.co'));
    });

    test('bounds session ring buffer and formats clean report', () {
      final diagnostics = AppDiagnosticsService(maxEntries: 2);
      diagnostics.recordInfo('sync', 'Event 1 user@test.com');
      diagnostics.recordWarning('sync', 'Event 2');
      diagnostics.recordError('db', StateError('Event 3'));

      expect(diagnostics.entries.length, 2);
      expect(diagnostics.entries.first.message, 'Event 2');

      final report = diagnostics.buildSanitizedReport(
        platformName: 'Windows Desktop',
        safeHostLabel: 'https://pqleskvyygmigjblwgxk.supabase.co',
        databaseSchemaVersion: 2,
        backgroundSyncNote: 'Foreground only',
      );
      expect(report, contains('Database Schema Version: v2'));
      expect(report, contains('https://[PROJECT].supabase.co'));
      expect(report, isNot(contains('pqleskvyygmigjblwgxk')));
    });
  });

  group('JsonBackupService export & transactional recovery', () {
    late AppDatabase db;
    late JsonBackupService backupService;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      backupService = JsonBackupService(
        fileWriter: ({required filename, required content}) async =>
            'C:/exports/$filename',
        fileSharer: ({required filePath, required subject}) async => false,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'round-trips complete account data and rebinds ownership cleanly',
      () async {
        const sourceUser = 'user-source';
        const targetUser = 'user-target';

        final prefsRepo = DriftPreferencesRepository(db);
        final catRepo = DriftCategoryRepository(db);
        final routineRepo = DriftRoutineRepository(db);
        final habitRepo = DriftHabitRepository(db);
        final goalRepo = DriftGoalRepository(db);
        final remRepo = DriftReminderRepository(db);
        final achRepo = DriftAchievementRepository(db);

        final prefs = await prefsRepo.getOrCreatePreferences(sourceUser);
        await prefsRepo.savePreferences(
          prefs.copyWith(dailyReviewTime: '20:30', gamificationEnabled: true),
        );
        final cat = await catRepo.createCategory(
          userId: sourceUser,
          name: 'Health',
          icon: 'favorite',
          color: 0xFF0F766E,
        );
        final routine = await routineRepo.createRoutine(
          userId: sourceUser,
          name: 'Morning Flow',
          timeOfDay: RoutineTimeOfDay.morning,
        );
        final habit = await habitRepo.createHabit(
          userId: sourceUser,
          name: 'Drink Water',
          categoryId: cat.id,
          routineId: routine.id,
          icon: 'water_drop',
          color: 0xFF0369A1,
          habitType: HabitType.count,
          schedule: const HabitSchedule.everyDay(),
          targetValue: 8,
          unit: 'glasses',
          startDate: '2026-12-10',
        );
        await habitRepo.createHabitLog(
          userId: sourceUser,
          habitId: habit.id,
          localDate: '2026-12-19',
          valueNumeric: 8,
          isCompleted: true,
        );
        final goal = await goalRepo.createGoal(
          userId: sourceUser,
          title: 'Stay Hydrated',
          targetValue: 30,
          unit: 'days',
          startDate: '2026-12-10',
        );
        await goalRepo.linkHabitToGoal(
          userId: sourceUser,
          goalId: goal.id,
          habitId: habit.id,
        );
        await remRepo.createReminder(
          userId: sourceUser,
          habitId: habit.id,
          reminderTime: '08:00',
          timezone: 'Asia/Colombo',
        );
        await achRepo.awardAchievementIfMissing(
          userId: sourceUser,
          achievementKey: 'first_step',
        );

        final exported = await backupService.exportAccountBackup(
          db: db,
          userId: sourceUser,
          todayLocalDate: '2026-12-19',
        );
        expect(exported.totalRecords, 9);
        final parsed = jsonDecode(exported.jsonContent) as Map<String, dynamic>;
        expect(parsed['format'], JsonBackupService.formatVersion);

        // Clear source account completely, then restore into targetUser!
        await db.accountDao.clearAccountLocalData(
          sourceUser,
          allowWithPendingOutbox: true,
        );

        final summary = await backupService.restoreAccountBackup(
          db: db,
          userId: targetUser,
          rawJson: exported.jsonContent,
        );

        expect(summary.totalRestored, 9);
        expect(summary.habitsRestored, 1);
        expect(summary.logsRestored, 1);
        expect(summary.goalsRestored, 1);
        expect(summary.goalLinksRestored, 1);
        expect(summary.remindersRestored, 1);
        expect(summary.achievementsRestored, 1);

        final restoredHabits = await habitRepo.watchHabits(targetUser).first;
        expect(restoredHabits.single.name, 'Drink Water');
        expect(restoredHabits.single.userId, targetUser);

        final pendingTargetOutbox = await db.outboxDao.getPendingForUser(
          targetUser,
        );
        expect(pendingTargetOutbox.length, 9);
      },
    );

    test('rejects invalid JSON or wrong backup format cleanly', () async {
      await expectLater(
        () => backupService.restoreAccountBackup(
          db: db,
          userId: 'user-1',
          rawJson: '{not valid json',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      await expectLater(
        () => backupService.restoreAccountBackup(
          db: db,
          userId: 'user-1',
          rawJson: '{"format":"unknown_v99","data":{}}',
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('BackgroundSyncService platform guard', () {
    test(
      'registers Workmanager on mobile and skips cleanly on desktop',
      () async {
        final mobileGateway = _FakeBackgroundSyncGateway();
        final mobileService = BackgroundSyncService(
          gateway: mobileGateway,
          capabilities: const PlatformCapabilities(
            platformName: 'Android',
            isDesktop: false,
            isMobile: true,
            supportsWorkmanagerBackgroundSync: true,
            backgroundSyncNote: 'Android WorkManager best-effort',
          ),
        );
        final mobileResult = await mobileService.configureBestEffortSync();
        expect(mobileResult.supportedByPlatform, isTrue);
        expect(mobileResult.registered, isTrue);
        expect(mobileGateway.initCalls, 1);
        expect(mobileGateway.registerCalls, 1);

        final desktopGateway = _FakeBackgroundSyncGateway();
        final desktopService = BackgroundSyncService(
          gateway: desktopGateway,
          capabilities: const PlatformCapabilities(
            platformName: 'Windows Desktop',
            isDesktop: true,
            isMobile: false,
            supportsWorkmanagerBackgroundSync: false,
            backgroundSyncNote: 'Foreground & connectivity sync only',
          ),
        );
        final desktopResult = await desktopService.configureBestEffortSync();
        expect(desktopResult.supportedByPlatform, isFalse);
        expect(desktopResult.registered, isFalse);
        expect(desktopGateway.initCalls, 0);
        expect(desktopGateway.registerCalls, 0);
      },
    );
  });

  group('Client security hygiene audit', () {
    test('Flutter client source and .env.example contain no secret or service_role keys', () async {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));

      for (final file in dartFiles) {
        final content = await file.readAsString();
        expect(
          RegExp(r'sb_secret_[A-Za-z0-9_\-]{8,}').hasMatch(content),
          isFalse,
          reason: '${file.path} must never contain actual secret keys',
        );
        // Reject hardcoded JWT/service_role literal tokens (beyond validator error text).
        expect(
          RegExp(r'eyJ[A-Za-z0-9\-_]{20,}\.[A-Za-z0-9\-_]{10,}')
              .hasMatch(content),
          isFalse,
          reason: '${file.path} must never embed JWT tokens',
        );
      }

      final envExampleLines = (await File('.env.example').readAsLines())
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();
      expect(
        envExampleLines,
        containsAll([
          'APP_ENV=development',
          'SUPABASE_URL=',
          'SUPABASE_PUBLISHABLE_KEY=',
        ]),
      );
      for (final line in envExampleLines) {
        expect(line, isNot(contains('SERVICE_ROLE')));
        expect(line, isNot(contains('sb_secret_')));
      }
    });
  });
}
