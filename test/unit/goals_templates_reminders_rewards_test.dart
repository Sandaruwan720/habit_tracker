import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_achievement_repository.dart';
import 'package:habitflow/data/repositories/drift_goal_repository.dart';
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/data/repositories/drift_reminder_repository.dart';
import 'package:habitflow/domain/entities/achievement_entity.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/entities/quiet_hours_config.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/gamification_engine.dart';
import 'package:habitflow/domain/services/goal_progress_calculator.dart';
import 'package:habitflow/domain/services/routine_templates.dart';
import 'package:habitflow/services/notifications/reminder_planner.dart';

HabitEntity _makeHabit({
  required String id,
  String name = 'Focus Habit',
  HabitType type = HabitType.boolean,
  HabitSchedule schedule = const HabitSchedule.everyDay(),
  double? targetValue,
  String startDate = '2026-12-01',
}) {
  final now = DateTime.utc(2026, 12, 1);
  return HabitEntity(
    id: id,
    userId: 'u-1',
    name: name,
    icon: 'check_circle',
    color: 0xFF0F766E,
    habitType: type,
    schedule: schedule,
    targetValue: targetValue,
    startDate: startDate,
    createdAt: now,
    updatedAt: now,
  );
}

HabitLogEntity _makeLog({
  required String id,
  required String habitId,
  required String localDate,
  double? valueNumeric,
  int? durationSeconds,
  bool isCompleted = true,
  bool isSkipped = false,
}) {
  final now = DateTime.utc(2026, 12, 1, 10);
  return HabitLogEntity(
    id: id,
    userId: 'u-1',
    habitId: habitId,
    localDate: localDate,
    valueNumeric: valueNumeric,
    durationSeconds: durationSeconds,
    isCompleted: isCompleted,
    isSkipped: isSkipped,
    occurredAt: now,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('GoalProgressCalculator', () {
    test(
      'computes linked boolean and duration goal progress and milestones',
      () {
        final now = DateTime.utc(2026, 12, 1);
        final goal = GoalEntity(
          id: 'g-1',
          userId: 'u-1',
          title: 'Read 120 Minutes',
          targetValue: 120,
          unit: 'min',
          startDate: '2026-12-10',
          dueDate: '2026-12-20',
          createdAt: now,
          updatedAt: now,
        );
        final reading = _makeHabit(
          id: 'h-read',
          name: 'Read',
          type: HabitType.duration,
          targetValue: 30,
        );
        final logs = [
          // Before startDate -> excluded.
          _makeLog(
            id: 'l0',
            habitId: 'h-read',
            localDate: '2026-12-09',
            durationSeconds: 3600,
          ),
          // Inside range: 60 min + 30 min = 90 / 120 = 75%.
          _makeLog(
            id: 'l1',
            habitId: 'h-read',
            localDate: '2026-12-11',
            durationSeconds: 3600,
          ),
          _makeLog(
            id: 'l2',
            habitId: 'h-read',
            localDate: '2026-12-12',
            durationSeconds: 1800,
          ),
          // Skipped -> excluded.
          _makeLog(
            id: 'l3',
            habitId: 'h-read',
            localDate: '2026-12-13',
            durationSeconds: 1800,
            isCompleted: false,
            isSkipped: true,
          ),
        ];

        final summary = GoalProgressCalculator.evaluate(
          goal: goal,
          linkedHabits: [reading],
          allLogs: logs,
          todayLocalDate: '2026-12-15',
        );

        expect(summary.currentValue, closeTo(90.0, 0.01));
        expect(summary.progressPercent, closeTo(75.0, 0.01));
        expect(summary.milestonesReached, [25, 50, 75]);
        expect(summary.highestMilestone, 75);
        expect(summary.isOverdue, isFalse);
      },
    );

    test('detects overdue incomplete active goal past dueDate', () {
      final now = DateTime.utc(2026, 12, 1);
      final goal = GoalEntity(
        id: 'g-2',
        userId: 'u-1',
        title: '10 Sessions',
        targetValue: 10,
        unit: 'sessions',
        startDate: '2026-12-01',
        dueDate: '2026-12-10',
        createdAt: now,
        updatedAt: now,
      );
      final summary = GoalProgressCalculator.evaluate(
        goal: goal,
        linkedHabits: [_makeHabit(id: 'h-1')],
        allLogs: [_makeLog(id: 'l-1', habitId: 'h-1', localDate: '2026-12-05')],
        todayLocalDate: '2026-12-19',
      );

      expect(summary.currentValue, 1.0);
      expect(summary.isOverdue, isTrue);
    });
  });

  group('RoutineTemplates', () {
    test('provides all six required starter templates cleanly', () {
      final names = RoutineTemplates.all.map((t) => t.name).toSet();
      expect(names, {
        'Study',
        'Fitness',
        'Reading',
        'Hydration',
        'Mindfulness',
        'Sleep',
      });
      for (final template in RoutineTemplates.all) {
        expect(template.habits, isNotEmpty);
        for (final habit in template.habits) {
          habit.schedule.validate();
        }
      }
    });
  });

  group('ReminderPlanner & QuietHoursConfig', () {
    test(
      'quiet hours handles overnight intervals and defers reminders cleanly',
      () {
        const quiet = QuietHoursConfig(
          enabled: true,
          startTime: '22:00',
          endTime: '07:00',
        );
        expect(quiet.containsHourMinute(23, 15), isTrue);
        expect(quiet.containsHourMinute(6, 45), isTrue);
        expect(quiet.containsHourMinute(8, 0), isFalse);

        final deferredEvening = quiet.deferOutOfQuietHours(
          DateTime(2026, 12, 19, 23, 30),
        );
        expect(deferredEvening, DateTime(2026, 12, 20, 7, 0));

        final deferredMorning = quiet.deferOutOfQuietHours(
          DateTime(2026, 12, 20, 5, 45),
        );
        expect(deferredMorning, DateTime(2026, 12, 20, 7, 0));
      },
    );

    test('skips reminders when today is completed and applies quiet hours', () {
      final nowUtc = DateTime.utc(2026, 12, 19, 8, 0); // 13:30 Asia/Colombo
      final habit = _makeHabit(id: 'h-meditate', name: 'Meditate');
      final reminder = ReminderEntity(
        id: 'rem-1',
        userId: 'u-1',
        habitId: 'h-meditate',
        reminderTime: '23:00', // Inside overnight quiet hours
        timezone: 'Asia/Colombo',
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );
      final prefs = UserPreferencesEntity(
        id: 'pref-1',
        userId: 'u-1',
        notificationsEnabled: true,
        quietHoursJson: const QuietHoursConfig(
          enabled: true,
          startTime: '22:00',
          endTime: '07:00',
        ).toJsonString(),
        dailyReviewTime: '21:00',
        createdAt: nowUtc,
        updatedAt: nowUtc,
      );
      final completedToday = _makeLog(
        id: 'log-today',
        habitId: 'h-meditate',
        localDate: '2026-12-19',
      );

      final plan = ReminderPlanner.buildUpcomingPlan(
        reminders: [reminder],
        habits: [habit],
        logs: [completedToday],
        preferences: prefs,
        timezoneName: 'Asia/Colombo',
        weekStartsOn: DateTime.monday,
        nowUtc: nowUtc,
        horizonDays: 2,
      );

      // Day 0 (2026-12-19): habit is completed today so BOTH habit reminder AND
      // daily review (all scheduled done!) are suppressed for Dec 19.
      expect(
        plan.where(
          (p) => p.payload == 'habit:h-meditate' && p.scheduledAt.day == 19,
        ),
        isEmpty,
      );
      expect(
        plan.where(
          (p) => p.payload == 'daily_review' && p.scheduledAt.day == 19,
        ),
        isEmpty,
      );

      // Day 1 (2026-12-20): habit reminder at 23:00 is deferred to Dec 21 07:00.
      final habitReminderDec20 = plan.firstWhere(
        (p) => p.payload == 'habit:h-meditate',
      );
      expect(habitReminderDec20.deferredFromQuietHours, isTrue);
      expect(habitReminderDec20.scheduledAt.day, 21);
      expect(habitReminderDec20.scheduledAt.hour, 7);
    });
  });

  group('GamificationEngine positive-only guarantees', () {
    test(
      'awards points & badges without ever deducting points on missed days',
      () {
        final habit = _makeHabit(id: 'h-1', startDate: '2026-12-01');
        final now = DateTime.utc(2026, 12, 10);
        final goal = GoalEntity(
          id: 'g-1',
          userId: 'u-1',
          title: 'Build Routine',
          targetValue: 5,
          unit: 'days',
          startDate: '2026-12-01',
          status: GoalStatus.completed,
          createdAt: now,
          updatedAt: now,
        );

        final logs = [
          _makeLog(id: 'l1', habitId: 'h-1', localDate: '2026-12-01'),
          _makeLog(id: 'l2', habitId: 'h-1', localDate: '2026-12-02'),
          _makeLog(id: 'l3', habitId: 'h-1', localDate: '2026-12-03'),
          // Missed days Dec 4..10 -> must never decrease totalPoints!
        ];

        final baseline = GamificationEngine.evaluate(
          enabled: true,
          habits: [habit],
          logs: logs,
          goals: [goal],
          goalHabitLinks: {
            'g-1': ['h-1'],
          },
          storedAchievements: const [],
          todayLocalDate: '2026-12-03',
        );
        final weekLaterAfterMissedDays = GamificationEngine.evaluate(
          enabled: true,
          habits: [habit],
          logs: logs,
          goals: [goal],
          goalHabitLinks: {
            'g-1': ['h-1'],
          },
          storedAchievements: const [],
          todayLocalDate: '2026-12-10',
        );

        expect(weekLaterAfterMissedDays.totalPoints, baseline.totalPoints);
        expect(
          baseline.newlyQualifiedBadgeKeys,
          containsAll([
            'first_step',
            'streak_3',
            'goal_planner',
            'goal_achiever',
          ]),
        );

        // Custom reward deduction leaves totalPoints intact and updates availablePoints.
        final withClaimedReward = GamificationEngine.evaluate(
          enabled: true,
          habits: [habit],
          logs: logs,
          goals: [goal],
          goalHabitLinks: {
            'g-1': ['h-1'],
          },
          storedAchievements: [
            AchievementEntity(
              id: 'a-reward',
              userId: 'u-1',
              achievementKey: 'custom_reward:coffee',
              earnedAt: now,
              metadata: {
                'kind': 'custom_reward',
                'title': 'Espresso Walk',
                'points_cost': 40,
                'claimed_at': now.toIso8601String(),
              },
            ),
          ],
          todayLocalDate: '2026-12-10',
        );
        expect(
          withClaimedReward.availablePoints,
          withClaimedReward.totalPoints - 40,
        );
      },
    );
  });

  group('Phase 6 Drift persistence, outbox & account isolation', () {
    late AppDatabase db;
    late DriftHabitRepository habitRepo;
    late DriftGoalRepository goalRepo;
    late DriftReminderRepository reminderRepo;
    late DriftAchievementRepository achievementRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      habitRepo = DriftHabitRepository(db);
      goalRepo = DriftGoalRepository(db);
      reminderRepo = DriftReminderRepository(db);
      achievementRepo = DriftAchievementRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'reminder & achievement CRUD enqueue outbox and isolate accounts',
      () async {
        final habitA = await habitRepo.createHabit(
          userId: 'user-a',
          name: 'Stretch',
          icon: 'directions_run',
          color: 0xFF0F766E,
          habitType: HabitType.boolean,
          schedule: const HabitSchedule.everyDay(),
          startDate: '2026-12-19',
        );

        // Cross-account reminder creation fails safely.
        await expectLater(
          () => reminderRepo.createReminder(
            userId: 'user-b',
            habitId: habitA.id,
            reminderTime: '08:00',
            timezone: 'UTC',
          ),
          throwsA(isA<ValidationFailure>()),
        );

        final rem = await reminderRepo.createReminder(
          userId: 'user-a',
          habitId: habitA.id,
          reminderTime: '08:30',
          timezone: 'Asia/Colombo',
          daysOfWeek: const [1, 3, 5],
        );
        final updatedRem = await reminderRepo.updateReminder(
          rem.copyWith(enabled: false),
        );
        expect(updatedRem.enabled, isFalse);
        await reminderRepo.softDeleteReminder(
          userId: 'user-a',
          reminderId: rem.id,
        );

        final activeA = await reminderRepo.watchReminders('user-a').first;
        expect(activeA, isEmpty);

        // Achievement award is idempotent for same key + account.
        final firstAward = await achievementRepo.awardAchievementIfMissing(
          userId: 'user-a',
          achievementKey: 'first_step',
        );
        final duplicateAward = await achievementRepo.awardAchievementIfMissing(
          userId: 'user-a',
          achievementKey: 'first_step',
        );
        expect(firstAward, isNotNull);
        expect(duplicateAward, isNull);

        final goalA = await goalRepo.createGoal(
          userId: 'user-a',
          title: 'Goal A',
          targetValue: 5,
          unit: 'days',
          startDate: '2026-12-19',
        );
        await goalRepo.linkHabitToGoal(
          userId: 'user-a',
          goalId: goalA.id,
          habitId: habitA.id,
        );
        // Duplicate link is idempotent.
        await goalRepo.linkHabitToGoal(
          userId: 'user-a',
          goalId: goalA.id,
          habitId: habitA.id,
        );
        final linksA = await goalRepo.watchAllGoalHabitLinks('user-a').first;
        expect(linksA[goalA.id], [habitA.id]);
        final linksB = await goalRepo.watchAllGoalHabitLinks('user-b').first;
        expect(linksB, isEmpty);

        final pendingOps = await db.outboxDao.getPendingForUser('user-a');
        expect(
          pendingOps.map((o) => o.entityType),
          containsAll([
            'habit',
            'reminder',
            'achievement',
            'goal',
            'goal_habit',
          ]),
        );
      },
    );
  });
}
