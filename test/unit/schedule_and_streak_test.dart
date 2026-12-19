import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';

HabitEntity _makeHabit({
  String id = 'h-1',
  HabitType type = HabitType.boolean,
  HabitSchedule schedule = const HabitSchedule.everyDay(),
  double? targetValue,
  double? dailyLimit,
  String? unit,
  String startDate = '2026-12-01',
  String? endDate,
  bool isActive = true,
}) {
  final now = DateTime.utc(2026, 12, 1);
  return HabitEntity(
    id: id,
    userId: 'u-1',
    name: 'Test Habit',
    icon: 'check_circle',
    color: 0xFF0F766E,
    habitType: type,
    schedule: schedule,
    targetValue: targetValue,
    dailyLimit: dailyLimit,
    unit: unit,
    startDate: startDate,
    endDate: endDate,
    isActive: isActive,
    createdAt: now,
    updatedAt: now,
  );
}

HabitLogEntity _makeLog({
  String id = 'l-1',
  String habitId = 'h-1',
  required String localDate,
  double? valueNumeric,
  int? durationSeconds,
  bool isCompleted = true,
  bool isSkipped = false,
}) {
  final now = DateTime.utc(2026, 12, 1, 12);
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
  group('LocalDateService timezone & DST safety', () {
    test('maps UTC instants into user IANA timezone calendar dates', () {
      final utc = DateTime.utc(2026, 12, 18, 19, 0);
      expect(LocalDateService.localDateForUtc(utc, 'UTC'), '2026-12-18');
      expect(
        LocalDateService.localDateForUtc(utc, 'Asia/Colombo'),
        '2026-12-19',
      );
      expect(
        LocalDateService.localDateForUtc(utc, 'America/New_York'),
        '2026-12-18',
      );
      // Unknown timezone falls back safely to UTC.
      expect(
        LocalDateService.localDateForUtc(utc, 'Invalid/Zone'),
        '2026-12-18',
      );
    });

    test('handles US DST spring-forward and fall-back boundaries cleanly', () {
      // 2026-03-08 04:30 UTC is 23:30 EST on 2026-03-07 in New York.
      expect(
        LocalDateService.localDateForUtc(
          DateTime.utc(2026, 3, 8, 4, 30),
          'America/New_York',
        ),
        '2026-03-07',
      );
      // 2026-03-08 05:30 UTC is 01:30 EDT on 2026-03-08.
      expect(
        LocalDateService.localDateForUtc(
          DateTime.utc(2026, 3, 8, 5, 30),
          'America/New_York',
        ),
        '2026-03-08',
      );
      // Date-only arithmetic stays exact across DST transitions.
      expect(LocalDateService.addDays('2026-03-07', 1), '2026-03-08');
      expect(LocalDateService.daysBetween('2026-03-07', '2026-03-09'), 2);
      expect(LocalDateService.addDays('2026-10-31', 2), '2026-11-02');
    });
  });

  group('ScheduleEngine', () {
    test('evaluates weekdays, intervals, rest days, and date boundaries', () {
      final mwf = _makeHabit(
        schedule: const HabitSchedule(
          type: ScheduleRuleType.selectedWeekdays,
          weekdays: [DateTime.monday, DateTime.wednesday, DateTime.friday],
        ),
        startDate: '2026-12-07', // Monday
        endDate: '2026-12-13',
      );
      expect(ScheduleEngine.isScheduledOn(mwf, '2026-12-06'), isFalse);
      expect(ScheduleEngine.isScheduledOn(mwf, '2026-12-07'), isTrue); // Mon
      expect(ScheduleEngine.isScheduledOn(mwf, '2026-12-08'), isFalse); // Tue
      expect(ScheduleEngine.isScheduledOn(mwf, '2026-12-09'), isTrue); // Wed
      expect(ScheduleEngine.isScheduledOn(mwf, '2026-12-14'), isFalse); // > end

      final every3Days = _makeHabit(
        schedule: const HabitSchedule(
          type: ScheduleRuleType.everyNDays,
          intervalDays: 3,
        ),
        startDate: '2026-12-01',
      );
      expect(ScheduleEngine.isScheduledOn(every3Days, '2026-12-01'), isTrue);
      expect(ScheduleEngine.isScheduledOn(every3Days, '2026-12-02'), isFalse);
      expect(ScheduleEngine.isScheduledOn(every3Days, '2026-12-04'), isTrue);

      final withRest = _makeHabit(
        schedule: const HabitSchedule.everyDay(restWeekdays: [DateTime.sunday]),
        startDate: '2026-12-01',
      );
      // 2026-12-06 is Sunday.
      expect(ScheduleEngine.isRestDay(withRest, '2026-12-06'), isTrue);
      expect(ScheduleEngine.isScheduledOn(withRest, '2026-12-06'), isFalse);
    });

    test('evaluates everyNWeeks schedule respecting weekStartsOn', () {
      final biweeklyTue = _makeHabit(
        schedule: const HabitSchedule(
          type: ScheduleRuleType.everyNWeeks,
          intervalWeeks: 2,
          weekdays: [DateTime.tuesday],
        ),
        startDate: '2026-12-01', // Tuesday
      );
      expect(ScheduleEngine.isScheduledOn(biweeklyTue, '2026-12-01'), isTrue);
      expect(ScheduleEngine.isScheduledOn(biweeklyTue, '2026-12-08'), isFalse);
      expect(ScheduleEngine.isScheduledOn(biweeklyTue, '2026-12-15'), isTrue);
    });
  });

  group('HabitProgressCalculator & Streaks', () {
    test('evaluates count, duration, and limit habits accurately', () {
      final water = _makeHabit(
        type: HabitType.count,
        targetValue: 8,
        unit: 'glasses',
      );
      final partial = HabitProgressCalculator.evaluateDay(
        habit: water,
        localDate: '2026-12-01',
        habitLogs: [
          _makeLog(
            id: '1',
            localDate: '2026-12-01',
            valueNumeric: 3,
            isCompleted: false,
          ),
          _makeLog(
            id: '2',
            localDate: '2026-12-01',
            valueNumeric: 5,
            isCompleted: true,
          ),
        ],
      );
      expect(partial.isCompleted, isTrue);
      expect(partial.totalValue, 8);
      expect(partial.progressRatio, 1.0);

      final focus = _makeHabit(
        type: HabitType.duration,
        targetValue: 30,
        unit: 'min',
      );
      final focusEval = HabitProgressCalculator.evaluateDay(
        habit: focus,
        localDate: '2026-12-01',
        habitLogs: [
          _makeLog(
            localDate: '2026-12-01',
            durationSeconds: 900,
            isCompleted: false,
          ),
        ],
      );
      expect(focusEval.isCompleted, isFalse);
      expect(focusEval.status, HabitDayStatus.inProgress);
      expect(focusEval.progressRatio, 0.5);

      final coffeeLimit = _makeHabit(
        type: HabitType.limit,
        dailyLimit: 2,
        unit: 'cups',
      );
      final within = HabitProgressCalculator.evaluateDay(
        habit: coffeeLimit,
        localDate: '2026-12-01',
        habitLogs: [_makeLog(localDate: '2026-12-01', valueNumeric: 2)],
      );
      expect(within.isCompleted, isTrue);
      expect(within.isLimitExceeded, isFalse);

      final exceeded = HabitProgressCalculator.evaluateDay(
        habit: coffeeLimit,
        localDate: '2026-12-02',
        habitLogs: [
          _makeLog(
            localDate: '2026-12-02',
            valueNumeric: 3,
            isCompleted: false,
          ),
        ],
      );
      expect(exceeded.isCompleted, isFalse);
      expect(exceeded.isLimitExceeded, isTrue);
      expect(exceeded.status, HabitDayStatus.limitExceeded);
    });

    test('computes schedule-aware streaks ignoring unscheduled & skipped days', () {
      // Mon/Wed/Fri schedule starting Monday 2026-12-07.
      final mwf = _makeHabit(
        schedule: const HabitSchedule(
          type: ScheduleRuleType.selectedWeekdays,
          weekdays: [DateTime.monday, DateTime.wednesday, DateTime.friday],
        ),
        startDate: '2026-12-07',
      );

      final logs = [
        _makeLog(id: '1', localDate: '2026-12-07'), // Mon done
        _makeLog(
          id: '2',
          localDate: '2026-12-09',
          isCompleted: false,
          isSkipped: true,
        ), // Wed skipped (preserves streak!)
        _makeLog(id: '3', localDate: '2026-12-11'), // Fri done
        _makeLog(id: '4', localDate: '2026-12-14'), // Next Mon done
      ];

      // As of Monday 2026-12-14: 3 completed scheduled days (Wed skip preserved).
      final streak = HabitProgressCalculator.calculateStreak(
        habit: mwf,
        habitLogs: logs,
        asOfLocalDate: '2026-12-14',
      );
      expect(streak.currentStreak, 3);
      expect(streak.bestStreak, 3);
      expect(streak.totalCompletions, 3);

      // On Wednesday 2026-12-16 before checking in today, streak holds at 3.
      final pendingToday = HabitProgressCalculator.calculateStreak(
        habit: mwf,
        habitLogs: logs,
        asOfLocalDate: '2026-12-16',
      );
      expect(pendingToday.currentStreak, 3);

      // On Friday 2026-12-18 after missing Wednesday, currentStreak resets to 0
      // while bestStreak stays 3.
      final afterMiss = HabitProgressCalculator.calculateStreak(
        habit: mwf,
        habitLogs: logs,
        asOfLocalDate: '2026-12-18',
      );
      expect(afterMiss.currentStreak, 0);
      expect(afterMiss.bestStreak, 3);
    });

    test('computes weekly frequency streak across consecutive weeks', () {
      final gym = _makeHabit(
        schedule: const HabitSchedule(
          type: ScheduleRuleType.timesPerWeek,
          targetPerPeriod: 2,
        ),
        startDate: '2026-12-07', // Monday
      );

      final logs = [
        // Week 1 (Dec 7 - Dec 13): 2 completions -> met!
        _makeLog(id: '1', localDate: '2026-12-07'),
        _makeLog(id: '2', localDate: '2026-12-10'),
        // Week 2 (Dec 14 - Dec 20): 2 completions -> met!
        _makeLog(id: '3', localDate: '2026-12-14'),
        _makeLog(id: '4', localDate: '2026-12-16'),
      ];

      final streak = HabitProgressCalculator.calculateStreak(
        habit: gym,
        habitLogs: logs,
        asOfLocalDate: '2026-12-18',
      );
      expect(streak.currentStreak, 2);
      expect(streak.bestStreak, 2);
      expect(streak.unitLabel, 'weeks');
      expect(streak.totalCompletions, 4);
    });
  });
}
