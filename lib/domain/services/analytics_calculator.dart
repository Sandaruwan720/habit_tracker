import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';

enum AnalyticsPeriodRange {
  week7(days: 7, label: '7D', fullLabel: 'Last 7 Days'),
  month30(days: 30, label: '30D', fullLabel: 'Last 30 Days'),
  quarter90(days: 90, label: '90D', fullLabel: 'Last 90 Days'),
  year365(days: 365, label: '1Y', fullLabel: 'Last 365 Days');

  const AnalyticsPeriodRange({
    required this.days,
    required this.label,
    required this.fullLabel,
  });

  final int days;
  final String label;
  final String fullLabel;
}

/// Visual/semantic day status across calendar cells (§9.6).
enum CalendarDayState {
  completed,
  partial,
  scheduledDue,
  skipped,
  missed,
  restDay,
  unscheduled,
}

@immutable
class CalendarDaySummary {
  const CalendarDaySummary({
    required this.localDate,
    required this.state,
    required this.isToday,
    required this.isFuture,
    required this.scheduledCount,
    required this.completedCount,
    required this.inProgressCount,
    required this.skippedCount,
    required this.missedCount,
    required this.restCount,
    required this.completionRatio,
    required this.entries,
  });

  final String localDate;
  final CalendarDayState state;
  final bool isToday;
  final bool isFuture;
  final int scheduledCount;
  final int completedCount;
  final int inProgressCount;
  final int skippedCount;
  final int missedCount;
  final int restCount;
  final double completionRatio;
  final List<HabitDayEvaluation> entries;
}

@immutable
class PeriodSeriesPoint {
  const PeriodSeriesPoint({
    required this.label,
    required this.startDate,
    required this.endDate,
    required this.scheduledCount,
    required this.completedCount,
    required this.ratePercent,
  });

  final String label;
  final String startDate;
  final String endDate;
  final int scheduledCount;
  final int completedCount;
  final double ratePercent;
}

@immutable
class CategoryBreakdownStat {
  const CategoryBreakdownStat({
    required this.categoryId,
    required this.categoryName,
    required this.colorArgb,
    required this.scheduledCount,
    required this.completedCount,
    required this.ratePercent,
  });

  final String? categoryId;
  final String categoryName;
  final int colorArgb;
  final int scheduledCount;
  final int completedCount;
  final double ratePercent;
}

@immutable
class HeatmapCell {
  const HeatmapCell({
    required this.localDate,
    required this.isFuture,
    required this.scheduledCount,
    required this.completedCount,
    required this.intensity,
  });

  final String localDate;
  final bool isFuture;
  final int scheduledCount;
  final int completedCount;

  /// Normalized completion ratio `0.0 .. 1.0` for heatmap coloring.
  final double intensity;
}

@immutable
class HabitPerformanceStat {
  const HabitPerformanceStat({
    required this.habit,
    required this.scheduledOpportunities,
    required this.completedCount,
    required this.skippedCount,
    required this.successRatePercent,
    required this.currentStreak,
    required this.bestStreak,
    required this.totalCompletionsLifetime,
    this.averageValue,
    required this.averageLabel,
  });

  final HabitEntity habit;
  final int scheduledOpportunities;
  final int completedCount;
  final int skippedCount;
  final double successRatePercent;
  final int currentStreak;
  final int bestStreak;
  final int totalCompletionsLifetime;
  final double? averageValue;
  final String averageLabel;
}

@immutable
class AnalyticsReport {
  const AnalyticsReport({
    required this.period,
    required this.rangeStartDate,
    required this.todayLocalDate,
    required this.activeHabitsCount,
    required this.dailyRatePercent,
    required this.weeklyRatePercent,
    required this.monthlyRatePercent,
    required this.yearlyRatePercent,
    required this.selectedPeriodRatePercent,
    required this.previousPeriodRatePercent,
    required this.trendDeltaPercent,
    required this.periodScheduledOpportunities,
    required this.periodCompletedCount,
    required this.periodSkippedCount,
    required this.topCurrentStreak,
    required this.bestStreakOverall,
    required this.totalCompletionsInPeriod,
    required this.seriesPoints,
    required this.categoryBreakdown,
    required this.heatmapCells,
    required this.habitStats,
    required this.mostConsistentHabits,
    required this.habitsNeedingAttention,
  });

  final AnalyticsPeriodRange period;
  final String rangeStartDate;
  final String todayLocalDate;
  final int activeHabitsCount;
  final double dailyRatePercent;
  final double weeklyRatePercent;
  final double monthlyRatePercent;
  final double yearlyRatePercent;
  final double selectedPeriodRatePercent;
  final double previousPeriodRatePercent;
  final double trendDeltaPercent;
  final int periodScheduledOpportunities;
  final int periodCompletedCount;
  final int periodSkippedCount;
  final int topCurrentStreak;
  final int bestStreakOverall;
  final int totalCompletionsInPeriod;
  final List<PeriodSeriesPoint> seriesPoints;
  final List<CategoryBreakdownStat> categoryBreakdown;
  final List<HeatmapCell> heatmapCells;
  final List<HabitPerformanceStat> habitStats;
  final List<HabitPerformanceStat> mostConsistentHabits;
  final List<HabitPerformanceStat> habitsNeedingAttention;

  static const String formulaExplanation =
      'Completion rate = Completed scheduled opportunities ÷ '
      '(Scheduled opportunities up to today − Skipped days). '
      'Archived habits are excluded from active aggregate rates, and future '
      'dates are never counted as missed.';
}

/// Pure-Dart Calendar and Analytics calculation engine (§9.6, §9.7).
abstract final class AnalyticsCalculator {
  /// Computes daily summaries across `[startDate .. endDate]`.
  /// Future dates (`> todayLocalDate`) are marked [CalendarDayState.scheduledDue]
  /// or [CalendarDayState.unscheduled] and never [CalendarDayState.missed].
  static Map<String, CalendarDaySummary> evaluateCalendarRange({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required String startDate,
    required String endDate,
    required String todayLocalDate,
    int weekStartsOn = DateTime.monday,
    String? categoryIdFilter,
    String? habitIdFilter,
  }) {
    final relevantHabits = _selectCalendarHabits(
      habits: habits,
      categoryIdFilter: categoryIdFilter,
      habitIdFilter: habitIdFilter,
    );
    final logsByHabit = _groupLogsByHabit(logs);
    final dates = LocalDateService.datesInRange(startDate, endDate);
    final result = <String, CalendarDaySummary>{};

    for (final date in dates) {
      final isFuture = date.compareTo(todayLocalDate) > 0;
      final isToday = date == todayLocalDate;
      final entries = <HabitDayEvaluation>[];

      var scheduledCount = 0;
      var completedCount = 0;
      var inProgressCount = 0;
      var skippedCount = 0;
      var missedCount = 0;
      var restCount = 0;

      for (final habit in relevantHabits) {
        final habitLogs = logsByHabit[habit.id] ?? const <HabitLogEntity>[];
        final eval = HabitProgressCalculator.evaluateDay(
          habit: habit,
          localDate: date,
          habitLogs: habitLogs,
          weekStartsOn: weekStartsOn,
        );

        final hasDayActivity = eval.logs.isNotEmpty;
        if (eval.isScheduled ||
            eval.status == HabitDayStatus.restDay ||
            hasDayActivity) {
          entries.add(eval);
        }

        if (eval.status == HabitDayStatus.restDay) {
          restCount++;
          continue;
        }
        if (!eval.isScheduled) {
          continue;
        }

        scheduledCount++;
        if (eval.isCompleted) {
          completedCount++;
        } else if (eval.isSkipped) {
          skippedCount++;
        } else if (eval.status == HabitDayStatus.inProgress ||
            eval.isLimitExceeded) {
          inProgressCount++;
        } else if (!isFuture && !isToday) {
          missedCount++;
        }
      }

      final effectiveScheduled = (scheduledCount - skippedCount).clamp(
        0,
        scheduledCount,
      );
      final ratio = effectiveScheduled > 0
          ? (completedCount / effectiveScheduled).clamp(0.0, 1.0)
          : (scheduledCount > 0 && skippedCount == scheduledCount ? 1.0 : 0.0);

      final CalendarDayState state;
      if (scheduledCount == 0) {
        state = restCount > 0
            ? CalendarDayState.restDay
            : CalendarDayState.unscheduled;
      } else if (skippedCount == scheduledCount) {
        state = CalendarDayState.skipped;
      } else if (effectiveScheduled > 0 &&
          completedCount >= effectiveScheduled) {
        state = CalendarDayState.completed;
      } else if (completedCount > 0 || inProgressCount > 0) {
        state = CalendarDayState.partial;
      } else if (isFuture || isToday) {
        state = CalendarDayState.scheduledDue;
      } else {
        state = CalendarDayState.missed;
      }

      result[date] = CalendarDaySummary(
        localDate: date,
        state: state,
        isToday: isToday,
        isFuture: isFuture,
        scheduledCount: scheduledCount,
        completedCount: completedCount,
        inProgressCount: inProgressCount,
        skippedCount: skippedCount,
        missedCount: missedCount,
        restCount: restCount,
        completionRatio: ratio,
        entries: entries,
      );
    }

    return result;
  }

  /// Computes complete Phase 5 Analytics & Reports strictly from local data.
  static AnalyticsReport buildReport({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required List<HabitCategory> categories,
    required AnalyticsPeriodRange period,
    required String todayLocalDate,
    int weekStartsOn = DateTime.monday,
    String? categoryIdFilter,
    String? habitIdFilter,
  }) {
    // Active habits exclude archived/deleted so archived habits never distort
    // active rates (§9.7), unless user explicitly selected a specific habit.
    final filteredHabits = _selectAnalyticsHabits(
      habits: habits,
      categoryIdFilter: categoryIdFilter,
      habitIdFilter: habitIdFilter,
    );
    final logsByHabit = _groupLogsByHabit(logs);
    final categoriesById = {for (final c in categories) c.id: c};

    final rangeStart = LocalDateService.addDays(
      todayLocalDate,
      -(period.days - 1),
    );
    final prevEnd = LocalDateService.addDays(rangeStart, -1);
    final prevStart = LocalDateService.addDays(prevEnd, -(period.days - 1));

    final weekStart = LocalDateService.startOfWeek(
      todayLocalDate,
      weekStartsOn,
    );
    final monthStart = LocalDateService.startOfMonth(todayLocalDate);
    final yearStart = LocalDateService.addDays(todayLocalDate, -364);

    final dailyWindow = _computeWindowTotals(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      startDate: todayLocalDate,
      endDate: todayLocalDate,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );
    final weeklyWindow = _computeWindowTotals(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      startDate: weekStart,
      endDate: todayLocalDate,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );
    final monthlyWindow = _computeWindowTotals(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      startDate: monthStart,
      endDate: todayLocalDate,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );
    final yearlyWindow = _computeWindowTotals(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      startDate: yearStart,
      endDate: todayLocalDate,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );
    final selectedWindow = _computeWindowTotals(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      startDate: rangeStart,
      endDate: todayLocalDate,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );
    final previousWindow = _computeWindowTotals(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      startDate: prevStart,
      endDate: prevEnd,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );

    final habitStats = <HabitPerformanceStat>[];
    var topCurrentStreak = 0;
    var bestStreakOverall = 0;

    for (final habit in filteredHabits) {
      final habitLogs = logsByHabit[habit.id] ?? const <HabitLogEntity>[];
      final streak = HabitProgressCalculator.calculateStreak(
        habit: habit,
        habitLogs: habitLogs,
        asOfLocalDate: todayLocalDate,
        weekStartsOn: weekStartsOn,
      );
      if (streak.currentStreak > topCurrentStreak) {
        topCurrentStreak = streak.currentStreak;
      }
      if (streak.bestStreak > bestStreakOverall) {
        bestStreakOverall = streak.bestStreak;
      }

      final windowStat = _computeHabitWindowTotals(
        habit: habit,
        habitLogs: habitLogs,
        startDate: rangeStart,
        endDate: todayLocalDate,
        todayLocalDate: todayLocalDate,
        weekStartsOn: weekStartsOn,
      );

      final avg = _computeHabitAverage(
        habit: habit,
        habitLogs: habitLogs,
        startDate: rangeStart,
        endDate: todayLocalDate,
      );

      habitStats.add(
        HabitPerformanceStat(
          habit: habit,
          scheduledOpportunities: windowStat.scheduled,
          completedCount: windowStat.completed,
          skippedCount: windowStat.skipped,
          successRatePercent: windowStat.ratePercent,
          currentStreak: streak.currentStreak,
          bestStreak: streak.bestStreak,
          totalCompletionsLifetime: streak.totalCompletions,
          averageValue: avg.value,
          averageLabel: avg.label,
        ),
      );
    }

    final rankedConsistent =
        habitStats.where((s) => s.scheduledOpportunities > 0).toList()..sort((
          a,
          b,
        ) {
          final cmpRate = b.successRatePercent.compareTo(a.successRatePercent);
          if (cmpRate != 0) return cmpRate;
          return b.completedCount.compareTo(a.completedCount);
        });

    final mostConsistent = rankedConsistent.take(5).toList(growable: false);

    final needsAttention =
        habitStats
            .where(
              (s) =>
                  s.scheduledOpportunities > 0 && s.successRatePercent < 75.0,
            )
            .toList()
          ..sort((a, b) {
            final cmpRate = a.successRatePercent.compareTo(
              b.successRatePercent,
            );
            if (cmpRate != 0) return cmpRate;
            return b.scheduledOpportunities.compareTo(a.scheduledOpportunities);
          });

    final seriesPoints = _buildSeriesPoints(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      period: period,
      rangeStart: rangeStart,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );

    final categoryBreakdown = _buildCategoryBreakdown(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      categoriesById: categoriesById,
      startDate: rangeStart,
      endDate: todayLocalDate,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );

    final heatmapCells = _buildYearlyHeatmap(
      habits: filteredHabits,
      logsByHabit: logsByHabit,
      todayLocalDate: todayLocalDate,
      weekStartsOn: weekStartsOn,
    );

    return AnalyticsReport(
      period: period,
      rangeStartDate: rangeStart,
      todayLocalDate: todayLocalDate,
      activeHabitsCount: filteredHabits.length,
      dailyRatePercent: dailyWindow.ratePercent,
      weeklyRatePercent: weeklyWindow.ratePercent,
      monthlyRatePercent: monthlyWindow.ratePercent,
      yearlyRatePercent: yearlyWindow.ratePercent,
      selectedPeriodRatePercent: selectedWindow.ratePercent,
      previousPeriodRatePercent: previousWindow.ratePercent,
      trendDeltaPercent:
          selectedWindow.ratePercent - previousWindow.ratePercent,
      periodScheduledOpportunities: selectedWindow.scheduled,
      periodCompletedCount: selectedWindow.completed,
      periodSkippedCount: selectedWindow.skipped,
      topCurrentStreak: topCurrentStreak,
      bestStreakOverall: bestStreakOverall,
      totalCompletionsInPeriod: selectedWindow.completed,
      seriesPoints: seriesPoints,
      categoryBreakdown: categoryBreakdown,
      heatmapCells: heatmapCells,
      habitStats: habitStats,
      mostConsistentHabits: mostConsistent,
      habitsNeedingAttention: needsAttention.take(5).toList(growable: false),
    );
  }

  static List<HabitEntity> _selectCalendarHabits({
    required List<HabitEntity> habits,
    String? categoryIdFilter,
    String? habitIdFilter,
  }) {
    return habits
        .where((h) {
          if (h.isDeleted) return false;
          if (habitIdFilter != null) return h.id == habitIdFilter;
          if (!h.isActive) return false;
          if (categoryIdFilter != null && h.categoryId != categoryIdFilter) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  static List<HabitEntity> _selectAnalyticsHabits({
    required List<HabitEntity> habits,
    String? categoryIdFilter,
    String? habitIdFilter,
  }) {
    return habits
        .where((h) {
          if (h.isDeleted) return false;
          if (habitIdFilter != null) {
            return h.id == habitIdFilter;
          }
          if (!h.isActive) return false;
          if (categoryIdFilter != null && h.categoryId != categoryIdFilter) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  static Map<String, List<HabitLogEntity>> _groupLogsByHabit(
    List<HabitLogEntity> logs,
  ) {
    final map = <String, List<HabitLogEntity>>{};
    for (final log in logs) {
      if (!log.isDeleted) {
        map.putIfAbsent(log.habitId, () => []).add(log);
      }
    }
    return map;
  }

  static _WindowTotals _computeWindowTotals({
    required List<HabitEntity> habits,
    required Map<String, List<HabitLogEntity>> logsByHabit,
    required String startDate,
    required String endDate,
    required String todayLocalDate,
    required int weekStartsOn,
  }) {
    var scheduled = 0;
    var completed = 0;
    var skipped = 0;

    for (final habit in habits) {
      final res = _computeHabitWindowTotals(
        habit: habit,
        habitLogs: logsByHabit[habit.id] ?? const [],
        startDate: startDate,
        endDate: endDate,
        todayLocalDate: todayLocalDate,
        weekStartsOn: weekStartsOn,
      );
      scheduled += res.scheduled;
      completed += res.completed;
      skipped += res.skipped;
    }

    return _WindowTotals(
      scheduled: scheduled,
      completed: completed,
      skipped: skipped,
    );
  }

  static _WindowTotals _computeHabitWindowTotals({
    required HabitEntity habit,
    required List<HabitLogEntity> habitLogs,
    required String startDate,
    required String endDate,
    required String todayLocalDate,
    required int weekStartsOn,
  }) {
    final clampedEnd = endDate.compareTo(todayLocalDate) > 0
        ? todayLocalDate
        : endDate;
    final clampedStart = startDate.compareTo(habit.startDate) < 0
        ? habit.startDate
        : startDate;
    if (clampedEnd.compareTo(clampedStart) < 0) {
      return const _WindowTotals(scheduled: 0, completed: 0, skipped: 0);
    }

    final habitEnd = habit.endDate;
    final activeEnd = habitEnd != null && habitEnd.compareTo(clampedEnd) < 0
        ? habitEnd
        : clampedEnd;
    if (activeEnd.compareTo(clampedStart) < 0) {
      return const _WindowTotals(scheduled: 0, completed: 0, skipped: 0);
    }

    // Frequency-target habits use period targets instead of raw day counts so
    // hitting e.g. 3x/week registers 100%, not 3/7 (43%).
    if (habit.schedule.type == ScheduleRuleType.timesPerWeek) {
      final target = habit.schedule.targetPerPeriod ?? 1;
      var cursor = LocalDateService.startOfWeek(clampedStart, weekStartsOn);
      var scheduled = 0;
      var completed = 0;
      var skipped = 0;

      while (cursor.compareTo(activeEnd) <= 0) {
        final weekEnd = LocalDateService.endOfWeek(cursor, weekStartsOn);
        final sliceStart = cursor.compareTo(clampedStart) < 0
            ? clampedStart
            : cursor;
        final sliceEnd = weekEnd.compareTo(activeEnd) > 0 ? activeEnd : weekEnd;

        final daysInSlice = LocalDateService.datesInRange(sliceStart, sliceEnd);
        var activeDaysInSlice = 0;
        var completedInSlice = 0;
        var skippedInSlice = 0;

        for (final day in daysInSlice) {
          if (!ScheduleEngine.isWithinActiveDates(habit, day) ||
              ScheduleEngine.isRestDay(habit, day)) {
            continue;
          }
          activeDaysInSlice++;
          final eval = HabitProgressCalculator.evaluateDay(
            habit: habit,
            localDate: day,
            habitLogs: habitLogs,
            weekStartsOn: weekStartsOn,
          );
          if (eval.isCompleted) {
            completedInSlice++;
          } else if (eval.isSkipped) {
            skippedInSlice++;
          }
        }

        final cappedTarget = target < activeDaysInSlice
            ? target
            : activeDaysInSlice;
        scheduled += cappedTarget;
        completed += completedInSlice < cappedTarget
            ? completedInSlice
            : cappedTarget;
        skipped += skippedInSlice;
        cursor = LocalDateService.addDays(cursor, 7);
      }

      return _WindowTotals(
        scheduled: scheduled,
        completed: completed,
        skipped: skipped.clamp(0, scheduled),
      );
    }

    if (habit.schedule.type == ScheduleRuleType.timesPerMonth) {
      final target = habit.schedule.targetPerPeriod ?? 1;
      var monthCursor = LocalDateService.startOfMonth(clampedStart);
      var scheduled = 0;
      var completed = 0;
      var skipped = 0;

      while (monthCursor.compareTo(activeEnd) <= 0) {
        final monthEnd = LocalDateService.endOfMonth(monthCursor);
        final sliceStart = monthCursor.compareTo(clampedStart) < 0
            ? clampedStart
            : monthCursor;
        final sliceEnd = monthEnd.compareTo(activeEnd) > 0
            ? activeEnd
            : monthEnd;

        final daysInSlice = LocalDateService.datesInRange(sliceStart, sliceEnd);
        var activeDaysInSlice = 0;
        var completedInSlice = 0;
        var skippedInSlice = 0;

        for (final day in daysInSlice) {
          if (!ScheduleEngine.isWithinActiveDates(habit, day) ||
              ScheduleEngine.isRestDay(habit, day)) {
            continue;
          }
          activeDaysInSlice++;
          final eval = HabitProgressCalculator.evaluateDay(
            habit: habit,
            localDate: day,
            habitLogs: habitLogs,
            weekStartsOn: weekStartsOn,
          );
          if (eval.isCompleted) {
            completedInSlice++;
          } else if (eval.isSkipped) {
            skippedInSlice++;
          }
        }

        final cappedTarget = target < activeDaysInSlice
            ? target
            : activeDaysInSlice;
        scheduled += cappedTarget;
        completed += completedInSlice < cappedTarget
            ? completedInSlice
            : cappedTarget;
        skipped += skippedInSlice;
        monthCursor = LocalDateService.addMonthsToMonthStart(monthCursor, 1);
      }

      return _WindowTotals(
        scheduled: scheduled,
        completed: completed,
        skipped: skipped.clamp(0, scheduled),
      );
    }

    var scheduled = 0;
    var completed = 0;
    var skipped = 0;
    final dates = LocalDateService.datesInRange(clampedStart, activeEnd);
    for (final day in dates) {
      final eval = HabitProgressCalculator.evaluateDay(
        habit: habit,
        localDate: day,
        habitLogs: habitLogs,
        weekStartsOn: weekStartsOn,
      );
      if (!eval.isScheduled) {
        continue;
      }
      scheduled++;
      if (eval.isCompleted) {
        completed++;
      } else if (eval.isSkipped) {
        skipped++;
      }
    }

    return _WindowTotals(
      scheduled: scheduled,
      completed: completed,
      skipped: skipped,
    );
  }

  static ({double? value, String label}) _computeHabitAverage({
    required HabitEntity habit,
    required List<HabitLogEntity> habitLogs,
    required String startDate,
    required String endDate,
  }) {
    final activeLogs = habitLogs
        .where(
          (l) =>
              !l.isDeleted &&
              !l.isSkipped &&
              l.localDate.compareTo(startDate) >= 0 &&
              l.localDate.compareTo(endDate) <= 0,
        )
        .toList(growable: false);

    if (activeLogs.isEmpty) {
      return (value: null, label: 'No entries yet');
    }

    final byDate = <String, List<HabitLogEntity>>{};
    for (final l in activeLogs) {
      byDate.putIfAbsent(l.localDate, () => []).add(l);
    }

    switch (habit.habitType) {
      case HabitType.boolean:
        final completedDays = byDate.values
            .where((dayLogs) => dayLogs.any((l) => l.isCompleted))
            .length;
        return (
          value: completedDays / byDate.length,
          label: '$completedDays completed day(s)',
        );

      case HabitType.duration:
        var totalSec = 0;
        for (final log in activeLogs) {
          totalSec += log.durationSeconds ?? 0;
        }
        final avgMinutes = (totalSec / 60.0) / byDate.length;
        return (
          value: avgMinutes,
          label: '${_formatNum(avgMinutes)} min / logged day',
        );

      case HabitType.count:
      case HabitType.measurement:
      case HabitType.limit:
        var totalVal = 0.0;
        for (final log in activeLogs) {
          totalVal += log.valueNumeric ?? 0;
        }
        final avg = totalVal / byDate.length;
        final unitSuffix = habit.unit?.isNotEmpty == true
            ? ' ${habit.unit}'
            : '';
        return (
          value: avg,
          label: '${_formatNum(avg)}$unitSuffix / logged day',
        );
    }
  }

  static List<PeriodSeriesPoint> _buildSeriesPoints({
    required List<HabitEntity> habits,
    required Map<String, List<HabitLogEntity>> logsByHabit,
    required AnalyticsPeriodRange period,
    required String rangeStart,
    required String todayLocalDate,
    required int weekStartsOn,
  }) {
    final points = <PeriodSeriesPoint>[];

    if (period == AnalyticsPeriodRange.week7 ||
        period == AnalyticsPeriodRange.month30) {
      final dates = LocalDateService.datesInRange(rangeStart, todayLocalDate);
      for (final d in dates) {
        final w = _computeWindowTotals(
          habits: habits,
          logsByHabit: logsByHabit,
          startDate: d,
          endDate: d,
          todayLocalDate: todayLocalDate,
          weekStartsOn: weekStartsOn,
        );
        final parsed = LocalDateService.parseDateOnly(d);
        final label = period == AnalyticsPeriodRange.week7
            ? _shortWeekday(parsed.weekday)
            : '${parsed.month}/${parsed.day}';
        points.add(
          PeriodSeriesPoint(
            label: label,
            startDate: d,
            endDate: d,
            scheduledCount: w.effectiveScheduled,
            completedCount: w.completed,
            ratePercent: w.ratePercent,
          ),
        );
      }
      return points;
    }

    if (period == AnalyticsPeriodRange.quarter90) {
      var cursor = rangeStart;
      while (cursor.compareTo(todayLocalDate) <= 0) {
        final rawEnd = LocalDateService.addDays(cursor, 6);
        final bucketEnd = rawEnd.compareTo(todayLocalDate) > 0
            ? todayLocalDate
            : rawEnd;
        final w = _computeWindowTotals(
          habits: habits,
          logsByHabit: logsByHabit,
          startDate: cursor,
          endDate: bucketEnd,
          todayLocalDate: todayLocalDate,
          weekStartsOn: weekStartsOn,
        );
        final parsed = LocalDateService.parseDateOnly(cursor);
        points.add(
          PeriodSeriesPoint(
            label: '${parsed.month}/${parsed.day}',
            startDate: cursor,
            endDate: bucketEnd,
            scheduledCount: w.effectiveScheduled,
            completedCount: w.completed,
            ratePercent: w.ratePercent,
          ),
        );
        cursor = LocalDateService.addDays(bucketEnd, 1);
      }
      return points;
    }

    // Yearly 365D view -> grouped into calendar months.
    var monthCursor = LocalDateService.startOfMonth(rangeStart);
    while (monthCursor.compareTo(todayLocalDate) <= 0) {
      final monthEnd = LocalDateService.endOfMonth(monthCursor);
      final sliceStart = monthCursor.compareTo(rangeStart) < 0
          ? rangeStart
          : monthCursor;
      final sliceEnd = monthEnd.compareTo(todayLocalDate) > 0
          ? todayLocalDate
          : monthEnd;
      final w = _computeWindowTotals(
        habits: habits,
        logsByHabit: logsByHabit,
        startDate: sliceStart,
        endDate: sliceEnd,
        todayLocalDate: todayLocalDate,
        weekStartsOn: weekStartsOn,
      );
      final parsed = LocalDateService.parseDateOnly(monthCursor);
      points.add(
        PeriodSeriesPoint(
          label: _shortMonth(parsed.month),
          startDate: sliceStart,
          endDate: sliceEnd,
          scheduledCount: w.effectiveScheduled,
          completedCount: w.completed,
          ratePercent: w.ratePercent,
        ),
      );
      monthCursor = LocalDateService.addMonthsToMonthStart(monthCursor, 1);
    }
    return points;
  }

  static List<CategoryBreakdownStat> _buildCategoryBreakdown({
    required List<HabitEntity> habits,
    required Map<String, List<HabitLogEntity>> logsByHabit,
    required Map<String, HabitCategory> categoriesById,
    required String startDate,
    required String endDate,
    required String todayLocalDate,
    required int weekStartsOn,
  }) {
    final grouped = <String?, List<HabitEntity>>{};
    for (final h in habits) {
      final key = categoriesById.containsKey(h.categoryId)
          ? h.categoryId
          : null;
      grouped.putIfAbsent(key, () => []).add(h);
    }

    final stats = <CategoryBreakdownStat>[];
    for (final entry in grouped.entries) {
      final cat = entry.key == null ? null : categoriesById[entry.key];
      final w = _computeWindowTotals(
        habits: entry.value,
        logsByHabit: logsByHabit,
        startDate: startDate,
        endDate: endDate,
        todayLocalDate: todayLocalDate,
        weekStartsOn: weekStartsOn,
      );
      stats.add(
        CategoryBreakdownStat(
          categoryId: entry.key,
          categoryName: cat?.name ?? 'General / Uncategorized',
          colorArgb: cat?.color ?? 0xFF64748B,
          scheduledCount: w.effectiveScheduled,
          completedCount: w.completed,
          ratePercent: w.ratePercent,
        ),
      );
    }
    stats.sort((a, b) => b.ratePercent.compareTo(a.ratePercent));
    return stats;
  }

  static List<HeatmapCell> _buildYearlyHeatmap({
    required List<HabitEntity> habits,
    required Map<String, List<HabitLogEntity>> logsByHabit,
    required String todayLocalDate,
    required int weekStartsOn,
  }) {
    final currentWeekStart = LocalDateService.startOfWeek(
      todayLocalDate,
      weekStartsOn,
    );
    final gridStart = LocalDateService.addDays(currentWeekStart, -(51 * 7));
    final gridEnd = LocalDateService.endOfWeek(todayLocalDate, weekStartsOn);
    final dates = LocalDateService.datesInRange(gridStart, gridEnd);

    final cells = <HeatmapCell>[];
    for (final date in dates) {
      final isFuture = date.compareTo(todayLocalDate) > 0;
      if (isFuture || habits.isEmpty) {
        cells.add(
          HeatmapCell(
            localDate: date,
            isFuture: isFuture,
            scheduledCount: 0,
            completedCount: 0,
            intensity: 0,
          ),
        );
        continue;
      }

      var scheduled = 0;
      var completed = 0;
      var skipped = 0;
      for (final habit in habits) {
        final eval = HabitProgressCalculator.evaluateDay(
          habit: habit,
          localDate: date,
          habitLogs: logsByHabit[habit.id] ?? const [],
          weekStartsOn: weekStartsOn,
        );
        if (!eval.isScheduled) continue;
        scheduled++;
        if (eval.isCompleted) {
          completed++;
        } else if (eval.isSkipped) {
          skipped++;
        }
      }
      final effective = (scheduled - skipped).clamp(0, scheduled);
      final intensity = effective > 0
          ? (completed / effective).clamp(0.0, 1.0)
          : 0.0;
      cells.add(
        HeatmapCell(
          localDate: date,
          isFuture: false,
          scheduledCount: effective,
          completedCount: completed,
          intensity: intensity,
        ),
      );
    }
    return cells;
  }

  static String _shortWeekday(int weekday) =>
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

  static String _shortMonth(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][month - 1];

  static String _formatNum(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(1);
  }
}

class _WindowTotals {
  const _WindowTotals({
    required this.scheduled,
    required this.completed,
    required this.skipped,
  });

  final int scheduled;
  final int completed;
  final int skipped;

  int get effectiveScheduled => (scheduled - skipped).clamp(0, scheduled);

  double get ratePercent =>
      effectiveScheduled > 0 ? (completed / effectiveScheduled) * 100.0 : 0.0;
}
