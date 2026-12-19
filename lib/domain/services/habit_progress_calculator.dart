import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';

/// Daily evaluation state of a habit on a specific local calendar date.
enum HabitDayStatus {
  completed,
  inProgress,
  due,
  skipped,
  restDay,
  notScheduled,
  limitExceeded,
}

@immutable
class HabitDayEvaluation {
  const HabitDayEvaluation({
    required this.habit,
    required this.localDate,
    required this.status,
    required this.isScheduled,
    required this.isDue,
    required this.isCompleted,
    required this.isSkipped,
    required this.isLimitExceeded,
    required this.totalValue,
    required this.totalDurationSeconds,
    required this.progressRatio,
    required this.progressLabel,
    required this.logs,
    this.periodCompletions = 0,
    this.periodTarget,
  });

  final HabitEntity habit;
  final String localDate;
  final HabitDayStatus status;
  final bool isScheduled;
  final bool isDue;
  final bool isCompleted;
  final bool isSkipped;
  final bool isLimitExceeded;
  final double totalValue;
  final int totalDurationSeconds;
  final double progressRatio;
  final String progressLabel;
  final List<HabitLogEntity> logs;
  final int periodCompletions;
  final int? periodTarget;
}

@immutable
class HabitStreakSummary {
  const HabitStreakSummary({
    required this.currentStreak,
    required this.bestStreak,
    required this.totalCompletions,
    required this.unitLabel,
  });

  static const HabitStreakSummary empty = HabitStreakSummary(
    currentStreak: 0,
    bestStreak: 0,
    totalCompletions: 0,
    unitLabel: 'days',
  );

  final int currentStreak;
  final int bestStreak;
  final int totalCompletions;
  final String unitLabel;
}

/// Pure-Dart evaluation and schedule-aware streak engine (§9.2, §9.4, §9.7).
abstract final class HabitProgressCalculator {
  /// Evaluates [habit] for [localDate] using all relevant non-deleted logs
  /// (at least covering the week/month for frequency-target habits).
  static HabitDayEvaluation evaluateDay({
    required HabitEntity habit,
    required String localDate,
    required List<HabitLogEntity> habitLogs,
    int weekStartsOn = DateTime.monday,
  }) {
    final activeLogs = habitLogs
        .where((l) => l.habitId == habit.id && !l.isDeleted)
        .toList(growable: false);
    final dayLogs = activeLogs
        .where((l) => l.localDate == localDate)
        .toList(growable: false);

    final isWithinDates = ScheduleEngine.isWithinActiveDates(habit, localDate);
    final isRest = isWithinDates && ScheduleEngine.isRestDay(habit, localDate);
    final isScheduled = ScheduleEngine.isScheduledOn(
      habit,
      localDate,
      weekStartsOn: weekStartsOn,
    );

    final nonSkippedDayLogs = dayLogs
        .where((l) => !l.isSkipped)
        .toList(growable: false);
    final hasSkip =
        dayLogs.any((l) => l.isSkipped) && nonSkippedDayLogs.isEmpty;

    var totalValue = 0.0;
    var totalSeconds = 0;
    var hasBooleanComplete = false;
    for (final log in nonSkippedDayLogs) {
      totalValue += log.valueNumeric ?? 0;
      totalSeconds += log.durationSeconds ?? 0;
      if (log.isCompleted) {
        hasBooleanComplete = true;
      }
    }

    var isCompleted = false;
    var isLimitExceeded = false;
    var progressRatio = 0.0;
    String progressLabel;

    switch (habit.habitType) {
      case HabitType.boolean:
        isCompleted = hasBooleanComplete;
        progressRatio = isCompleted ? 1.0 : 0.0;
        progressLabel = isCompleted ? 'Done' : 'Not done';

      case HabitType.count:
      case HabitType.measurement:
        final target = habit.targetValue ?? 1;
        isCompleted =
            nonSkippedDayLogs.isNotEmpty &&
            (totalValue >= target || (target <= 0 && hasBooleanComplete));
        progressRatio = target > 0 ? (totalValue / target).clamp(0.0, 1.0) : 0;
        final unitSuffix = habit.unit?.isNotEmpty == true
            ? ' ${habit.unit}'
            : '';
        progressLabel =
            '${_formatNumber(totalValue)} / ${_formatNumber(target)}$unitSuffix';

      case HabitType.duration:
        final targetMinutes = habit.targetValue ?? 1;
        final targetSeconds = (targetMinutes * 60).round();
        final loggedMinutes = totalSeconds / 60.0;
        isCompleted = targetSeconds > 0
            ? totalSeconds >= targetSeconds
            : hasBooleanComplete;
        progressRatio = targetSeconds > 0
            ? (totalSeconds / targetSeconds).clamp(0.0, 1.0)
            : 0.0;
        progressLabel =
            '${_formatDurationCompact(totalSeconds)} / ${_formatNumber(targetMinutes)} min';
        totalValue = loggedMinutes;

      case HabitType.limit:
        final limit = habit.dailyLimit ?? 0;
        final unitSuffix = habit.unit?.isNotEmpty == true
            ? ' ${habit.unit}'
            : '';
        if (nonSkippedDayLogs.isEmpty) {
          isCompleted = false;
          progressRatio = 0.0;
          progressLabel = 'Limit ${_formatNumber(limit)}$unitSuffix';
        } else if (totalValue <= limit) {
          isCompleted = true;
          progressRatio = 1.0;
          progressLabel =
              'Within limit (${_formatNumber(totalValue)} / ${_formatNumber(limit)}$unitSuffix)';
        } else {
          isCompleted = false;
          isLimitExceeded = true;
          progressRatio = 1.0;
          progressLabel =
              'Exceeded (${_formatNumber(totalValue)} / ${_formatNumber(limit)}$unitSuffix)';
        }
    }

    int periodCompletions = 0;
    int? periodTarget;
    var periodMet = false;

    if (habit.schedule.type == ScheduleRuleType.timesPerWeek) {
      periodTarget = habit.schedule.targetPerPeriod ?? 1;
      final weekStart = LocalDateService.startOfWeek(localDate, weekStartsOn);
      final weekEnd = LocalDateService.endOfWeek(localDate, weekStartsOn);
      periodCompletions = _countCompletedDaysInRange(
        habit: habit,
        logs: activeLogs,
        startDate: weekStart,
        endDate: weekEnd,
        weekStartsOn: weekStartsOn,
      );
      periodMet = periodCompletions >= periodTarget;
    } else if (habit.schedule.type == ScheduleRuleType.timesPerMonth) {
      periodTarget = habit.schedule.targetPerPeriod ?? 1;
      final monthStart = LocalDateService.startOfMonth(localDate);
      final monthEnd = LocalDateService.endOfMonth(localDate);
      periodCompletions = _countCompletedDaysInRange(
        habit: habit,
        logs: activeLogs,
        startDate: monthStart,
        endDate: monthEnd,
        weekStartsOn: weekStartsOn,
      );
      periodMet = periodCompletions >= periodTarget;
    }

    final HabitDayStatus status;
    if (isLimitExceeded) {
      status = HabitDayStatus.limitExceeded;
    } else if (isCompleted) {
      status = HabitDayStatus.completed;
    } else if (hasSkip) {
      status = HabitDayStatus.skipped;
      progressLabel = 'Skipped';
    } else if (isRest) {
      status = HabitDayStatus.restDay;
      progressLabel = 'Rest day';
    } else if (!isScheduled) {
      status = HabitDayStatus.notScheduled;
      progressLabel = 'Not scheduled';
    } else if (nonSkippedDayLogs.isNotEmpty) {
      status = HabitDayStatus.inProgress;
    } else {
      status = HabitDayStatus.due;
    }

    final isDue =
        isScheduled &&
        !isCompleted &&
        !hasSkip &&
        !isLimitExceeded &&
        !periodMet;

    return HabitDayEvaluation(
      habit: habit,
      localDate: localDate,
      status: status,
      isScheduled: isScheduled,
      isDue: isDue,
      isCompleted: isCompleted,
      isSkipped: hasSkip,
      isLimitExceeded: isLimitExceeded,
      totalValue: totalValue,
      totalDurationSeconds: totalSeconds,
      progressRatio: progressRatio,
      progressLabel: progressLabel,
      logs: dayLogs,
      periodCompletions: periodCompletions,
      periodTarget: periodTarget,
    );
  }

  /// Calculates schedule-aware current streak, best streak, and total
  /// completions strictly up to [asOfLocalDate] (never counting future dates as
  /// failures, §9.7).
  static HabitStreakSummary calculateStreak({
    required HabitEntity habit,
    required List<HabitLogEntity> habitLogs,
    required String asOfLocalDate,
    int weekStartsOn = DateTime.monday,
  }) {
    if (asOfLocalDate.compareTo(habit.startDate) < 0) {
      return HabitStreakSummary.empty;
    }

    final effectiveEnd =
        habit.endDate != null && habit.endDate!.compareTo(asOfLocalDate) < 0
        ? habit.endDate!
        : asOfLocalDate;

    final activeLogs = habitLogs
        .where(
          (l) =>
              l.habitId == habit.id &&
              !l.isDeleted &&
              l.localDate.compareTo(habit.startDate) >= 0 &&
              l.localDate.compareTo(effectiveEnd) <= 0,
        )
        .toList(growable: false);

    if (habit.schedule.type == ScheduleRuleType.timesPerWeek) {
      return _calculatePeriodStreak(
        habit: habit,
        logs: activeLogs,
        asOfLocalDate: effectiveEnd,
        weekStartsOn: weekStartsOn,
        isMonthly: false,
      );
    }

    if (habit.schedule.type == ScheduleRuleType.timesPerMonth) {
      return _calculatePeriodStreak(
        habit: habit,
        logs: activeLogs,
        asOfLocalDate: effectiveEnd,
        weekStartsOn: weekStartsOn,
        isMonthly: true,
      );
    }

    // Group logs by date for O(1) lookup across the date span.
    final logsByDate = <String, List<HabitLogEntity>>{};
    for (final log in activeLogs) {
      logsByDate.putIfAbsent(log.localDate, () => []).add(log);
    }

    var runningStreak = 0;
    var bestStreak = 0;
    var totalCompletions = 0;
    var cursor = habit.startDate;

    while (cursor.compareTo(effectiveEnd) <= 0) {
      final isScheduled = ScheduleEngine.isScheduledOn(
        habit,
        cursor,
        weekStartsOn: weekStartsOn,
      );
      if (isScheduled) {
        final dayEval = evaluateDay(
          habit: habit,
          localDate: cursor,
          habitLogs: logsByDate[cursor] ?? const [],
          weekStartsOn: weekStartsOn,
        );

        if (dayEval.isCompleted) {
          runningStreak++;
          totalCompletions++;
          if (runningStreak > bestStreak) {
            bestStreak = runningStreak;
          }
        } else if (dayEval.isSkipped) {
          // Skipped days preserve the current streak without incrementing.
        } else if (dayEval.isLimitExceeded ||
            cursor.compareTo(asOfLocalDate) < 0) {
          // Missed past scheduled days or breached limits reset streak.
          runningStreak = 0;
        }
      }
      cursor = LocalDateService.addDays(cursor, 1);
    }

    return HabitStreakSummary(
      currentStreak: runningStreak,
      bestStreak: bestStreak,
      totalCompletions: totalCompletions,
      unitLabel: 'days',
    );
  }

  static HabitStreakSummary _calculatePeriodStreak({
    required HabitEntity habit,
    required List<HabitLogEntity> logs,
    required String asOfLocalDate,
    required int weekStartsOn,
    required bool isMonthly,
  }) {
    final target = habit.schedule.targetPerPeriod ?? 1;
    final completedDatesByPeriod = <String, Set<String>>{};

    final datesWithLogs = logs.map((l) => l.localDate).toSet();
    for (final date in datesWithLogs) {
      final dayEval = evaluateDay(
        habit: habit,
        localDate: date,
        habitLogs: logs.where((l) => l.localDate == date).toList(),
        weekStartsOn: weekStartsOn,
      );
      if (!dayEval.isCompleted) {
        continue;
      }
      final key = isMonthly
          ? LocalDateService.monthKey(date)
          : LocalDateService.startOfWeek(date, weekStartsOn);
      completedDatesByPeriod.putIfAbsent(key, () => <String>{}).add(date);
    }

    var totalCompletions = 0;
    for (final set in completedDatesByPeriod.values) {
      totalCompletions += set.length;
    }

    var running = 0;
    var best = 0;

    if (isMonthly) {
      var periodStart = LocalDateService.startOfMonth(habit.startDate);
      final currentPeriodStart = LocalDateService.startOfMonth(asOfLocalDate);
      while (periodStart.compareTo(currentPeriodStart) <= 0) {
        final key = LocalDateService.monthKey(periodStart);
        final count = completedDatesByPeriod[key]?.length ?? 0;
        if (count >= target) {
          running++;
          if (running > best) {
            best = running;
          }
        } else if (periodStart.compareTo(currentPeriodStart) < 0) {
          running = 0;
        }
        periodStart = LocalDateService.addMonthsToMonthStart(periodStart, 1);
      }
    } else {
      var periodStart = LocalDateService.startOfWeek(
        habit.startDate,
        weekStartsOn,
      );
      final currentPeriodStart = LocalDateService.startOfWeek(
        asOfLocalDate,
        weekStartsOn,
      );
      while (periodStart.compareTo(currentPeriodStart) <= 0) {
        final count = completedDatesByPeriod[periodStart]?.length ?? 0;
        if (count >= target) {
          running++;
          if (running > best) {
            best = running;
          }
        } else if (periodStart.compareTo(currentPeriodStart) < 0) {
          running = 0;
        }
        periodStart = LocalDateService.addDays(periodStart, 7);
      }
    }

    return HabitStreakSummary(
      currentStreak: running,
      bestStreak: best,
      totalCompletions: totalCompletions,
      unitLabel: isMonthly ? 'months' : 'weeks',
    );
  }

  static int _countCompletedDaysInRange({
    required HabitEntity habit,
    required List<HabitLogEntity> logs,
    required String startDate,
    required String endDate,
    required int weekStartsOn,
  }) {
    final uniqueDates = logs
        .where(
          (l) =>
              l.localDate.compareTo(startDate) >= 0 &&
              l.localDate.compareTo(endDate) <= 0,
        )
        .map((l) => l.localDate)
        .toSet();

    var completedDays = 0;
    for (final date in uniqueDates) {
      final dayLogs = logs
          .where((l) => l.localDate == date)
          .toList(growable: false);
      final nonSkipped = dayLogs.where((l) => !l.isSkipped).toList();
      if (nonSkipped.isEmpty) {
        continue;
      }
      var sumVal = 0.0;
      var sumSec = 0;
      var boolDone = false;
      for (final log in nonSkipped) {
        sumVal += log.valueNumeric ?? 0;
        sumSec += log.durationSeconds ?? 0;
        if (log.isCompleted) {
          boolDone = true;
        }
      }
      final done = switch (habit.habitType) {
        HabitType.boolean => boolDone,
        HabitType.count ||
        HabitType.measurement => sumVal >= (habit.targetValue ?? 1),
        HabitType.duration => sumSec >= ((habit.targetValue ?? 1) * 60).round(),
        HabitType.limit => sumVal <= (habit.dailyLimit ?? 0),
      };
      if (done) {
        completedDays++;
      }
    }
    return completedDays;
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }

  static String _formatDurationCompact(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    if (secs == 0) {
      return '$mins';
    }
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }
}
