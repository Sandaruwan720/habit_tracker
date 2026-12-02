import '../../habits/domain/entities/habit_entity.dart';

/// A single labeled point on a trend or bar chart (rate in 0–100).
class PeriodRatePoint {
  const PeriodRatePoint({
    required this.label,
    required this.rate,
    required this.completedCount,
    required this.eligibleCount,
  });

  final String label;
  final double rate;
  final int completedCount;
  final int eligibleCount;
}

/// Breakdown item for the habit category/type donut chart.
class HabitBreakdownItem {
  const HabitBreakdownItem({
    required this.label,
    required this.percent,
    required this.count,
    required this.colorValue,
  });

  final String label;
  final double percent;
  final int count;
  final int colorValue;
}

/// Aggregated analytics computed purely from domain entities and logs.
class HabitAnalyticsSummary {
  const HabitAnalyticsSummary({
    required this.weeklyPoints,
    required this.weeklyRate,
    required this.weeklyDelta,
    required this.monthlyPoints,
    required this.currentMonthRate,
    required this.monthlyDelta,
    required this.breakdown,
    required this.totalCompletions,
    required this.currentStreak,
    required this.bestStreak,
    required this.consistency28Days,
  });

  final List<PeriodRatePoint> weeklyPoints;
  final double weeklyRate;
  final double weeklyDelta;
  final List<PeriodRatePoint> monthlyPoints;
  final double currentMonthRate;
  final double monthlyDelta;
  final List<HabitBreakdownItem> breakdown;
  final int totalCompletions;
  final int currentStreak;
  final int bestStreak;
  final double consistency28Days;
}

/// Per-habit analytics shown on Habit Details screen (FR07 / Screen 7).
class HabitDetailStats {
  const HabitDetailStats({
    required this.currentStreak,
    required this.bestStreak,
    required this.consistency28Days,
    required this.totalCompletions,
    required this.completedDates,
  });

  final int currentStreak;
  final int bestStreak;
  final double consistency28Days;
  final int totalCompletions;
  final Set<DateTime> completedDates;
}

/// Single day cell inside a monthly calendar heatmap (FR06 / Screen 10).
class HeatmapDayStatus {
  const HeatmapDayStatus({
    required this.date,
    required this.completedCount,
    required this.eligibleCount,
    required this.completedHabitIds,
    required this.missedHabitIds,
  });

  final DateTime date;
  final int completedCount;
  final int eligibleCount;
  final List<String> completedHabitIds;
  final List<String> missedHabitIds;

  double get rate =>
      eligibleCount == 0 ? 0.0 : (completedCount / eligibleCount) * 100.0;
}

/// Derived milestone/badge state (FR08 / Screen 11).
class AchievementMilestone {
  const AchievementMilestone({
    required this.code,
    required this.title,
    required this.description,
    required this.icon,
    required this.currentValue,
    required this.targetValue,
  });

  final String code;
  final String title;
  final String description;
  final String icon;
  final int currentValue;
  final int targetValue;

  bool get isUnlocked => currentValue >= targetValue;
  double get progress =>
      targetValue <= 0 ? 0.0 : (currentValue / targetValue).clamp(0.0, 1.0);
}

/// Pure-Dart analytics and streak engine following Master Plan Section 12 rules:
/// - Duplicate completions on the same local civil day count as 1 occurrence.
/// - Habits enter the eligible denominator starting from their local createdAt day.
/// - An open incomplete occurrence today is neutral for streaks until day-end.
class HabitAnalytics {
  HabitAnalytics._();

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const _weekdayNames = [
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
  ];

  static const _iconCategoryLabels = <String, String>{
    'fitness': 'Fitness',
    'run': 'Running',
    'book': 'Reading',
    'water': 'Hydration',
    'meditate': 'Mindfulness',
    'bed': 'Sleep',
    'food': 'Nutrition',
    'code': 'Coding',
    'music': 'Music',
    'check_circle': 'General',
  };

  /// Computes a full analytics summary as of [now] (defaults to `DateTime.now()`).
  static HabitAnalyticsSummary summarize({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final activeHabits = habits.where((h) => !h.isDeleted).toList();

    // Group completed civil dates per habit: habitId -> Set<DateTime(y,m,d)>
    final completedDatesByHabit = <String, Set<DateTime>>{};
    final validHabitIds = activeHabits.map((h) => h.id).toSet();
    final deduplicatedLogKeys = <String>{};

    for (final log in logs) {
      if (log.isDeleted || !validHabitIds.contains(log.habitId)) continue;
      final local = log.completedAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      completedDatesByHabit.putIfAbsent(log.habitId, () => <DateTime>{}).add(day);
      deduplicatedLogKeys.add('${log.habitId}|${day.year}-${day.month}-${day.day}');
    }

    // Helper: count (completed, eligible) on a single civil day
    ({int completed, int eligible}) countsForDay(DateTime day) {
      int eligible = 0;
      int completed = 0;
      for (final h in activeHabits) {
        final createdLocal = h.createdAt.toLocal();
        final createdDay = DateTime(
          createdLocal.year,
          createdLocal.month,
          createdLocal.day,
        );
        if (day.isBefore(createdDay)) continue;
        eligible++;
        if (completedDatesByHabit[h.id]?.contains(day) ?? false) {
          completed++;
        }
      }
      return (completed: completed, eligible: eligible);
    }

    // 1. Trailing 7 days (including today) for the Completion Overview line chart
    final weeklyPoints = <PeriodRatePoint>[];
    int weekCompleted = 0;
    int weekEligible = 0;
    for (int offset = 6; offset >= 0; offset--) {
      final day = today.subtract(Duration(days: offset));
      final counts = countsForDay(day);
      weekCompleted += counts.completed;
      weekEligible += counts.eligible;
      final rate = counts.eligible == 0
          ? 0.0
          : (counts.completed / counts.eligible) * 100.0;
      weeklyPoints.add(PeriodRatePoint(
        label: _weekdayNames[day.weekday - 1],
        rate: rate,
        completedCount: counts.completed,
        eligibleCount: counts.eligible,
      ));
    }
    final weeklyRate =
        weekEligible == 0 ? 0.0 : (weekCompleted / weekEligible) * 100.0;

    // Prior 7 days comparison
    int prevWeekCompleted = 0;
    int prevWeekEligible = 0;
    for (int offset = 13; offset >= 7; offset--) {
      final day = today.subtract(Duration(days: offset));
      final counts = countsForDay(day);
      prevWeekCompleted += counts.completed;
      prevWeekEligible += counts.eligible;
    }
    final prevWeekRate = prevWeekEligible == 0
        ? 0.0
        : (prevWeekCompleted / prevWeekEligible) * 100.0;
    final weeklyDelta = prevWeekEligible == 0 ? 0.0 : weeklyRate - prevWeekRate;

    // 2. Monthly overview for all 12 months of ref.year
    final monthlyPoints = <PeriodRatePoint>[];
    for (int m = 1; m <= 12; m++) {
      final monthStart = DateTime(ref.year, m, 1);
      final nextMonthStart =
          m == 12 ? DateTime(ref.year + 1, 1, 1) : DateTime(ref.year, m + 1, 1);
      final daysInMonth = nextMonthStart.difference(monthStart).inDays;

      int mCompleted = 0;
      int mEligible = 0;
      for (int d = 0; d < daysInMonth; d++) {
        final day = DateTime(ref.year, m, 1 + d);
        if (day.isAfter(today)) break;
        final counts = countsForDay(day);
        mCompleted += counts.completed;
        mEligible += counts.eligible;
      }
      final rate = mEligible == 0 ? 0.0 : (mCompleted / mEligible) * 100.0;
      monthlyPoints.add(PeriodRatePoint(
        label: _monthNames[m - 1],
        rate: rate,
        completedCount: mCompleted,
        eligibleCount: mEligible,
      ));
    }

    final currentMonthIdx = ref.month - 1;
    final currentMonthRate = monthlyPoints[currentMonthIdx].rate;
    final prevMonthPoint =
        currentMonthIdx > 0 ? monthlyPoints[currentMonthIdx - 1] : null;
    final monthlyDelta = (prevMonthPoint != null && prevMonthPoint.eligibleCount > 0)
        ? currentMonthRate - prevMonthPoint.rate
        : 0.0;

    // 3. 28-day rolling consistency (closed/eligible days up to today)
    int c28Completed = 0;
    int c28Eligible = 0;
    for (int offset = 27; offset >= 0; offset--) {
      final day = today.subtract(Duration(days: offset));
      final counts = countsForDay(day);
      c28Completed += counts.completed;
      c28Eligible += counts.eligible;
    }
    final consistency28Days =
        c28Eligible == 0 ? 0.0 : (c28Completed / c28Eligible) * 100.0;

    // 4. Streaks (perfect-day streak: days where eligible > 0 and completed == eligible)
    DateTime? earliestCreated;
    for (final h in activeHabits) {
      final c = h.createdAt.toLocal();
      final d = DateTime(c.year, c.month, c.day);
      if (earliestCreated == null || d.isBefore(earliestCreated)) {
        earliestCreated = d;
      }
    }

    int currentStreak = 0;
    int bestStreak = 0;
    if (earliestCreated != null) {
      // Current streak: check today; if incomplete today, treat today as neutral
      // and check consecutive completed days ending yesterday.
      final todayCounts = countsForDay(today);
      DateTime cursor =
          (todayCounts.eligible > 0 && todayCounts.completed == todayCounts.eligible)
              ? today
              : today.subtract(const Duration(days: 1));

      while (!cursor.isBefore(earliestCreated)) {
        final counts = countsForDay(cursor);
        if (counts.eligible == 0) break;
        if (counts.completed == counts.eligible) {
          currentStreak++;
          cursor = cursor.subtract(const Duration(days: 1));
        } else {
          break;
        }
      }

      // Best streak from earliestCreated to today
      int running = 0;
      DateTime scan = earliestCreated;
      while (!scan.isAfter(today)) {
        final counts = countsForDay(scan);
        if (counts.eligible > 0 && counts.completed == counts.eligible) {
          running++;
          if (running > bestStreak) bestStreak = running;
        } else if (counts.eligible > 0) {
          running = 0;
        }
        scan = scan.add(const Duration(days: 1));
      }
    }

    // 5. Breakdown by habit icon/type
    final groupedCounts = <String, ({int count, int colorValue})>{};
    for (final h in activeHabits) {
      final label = _iconCategoryLabels[h.icon] ?? 'General';
      final existing = groupedCounts[label];
      groupedCounts[label] = (
        count: (existing?.count ?? 0) + 1,
        colorValue: existing?.colorValue ?? h.color,
      );
    }

    final totalHabitsCount = activeHabits.length;
    final breakdown = groupedCounts.entries
        .map((e) => HabitBreakdownItem(
              label: e.key,
              percent: totalHabitsCount == 0
                  ? 0.0
                  : (e.value.count / totalHabitsCount) * 100.0,
              count: e.value.count,
              colorValue: e.value.colorValue,
            ))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    return HabitAnalyticsSummary(
      weeklyPoints: weeklyPoints,
      weeklyRate: weeklyRate,
      weeklyDelta: weeklyDelta,
      monthlyPoints: monthlyPoints,
      currentMonthRate: currentMonthRate,
      monthlyDelta: monthlyDelta,
      breakdown: breakdown,
      totalCompletions: deduplicatedLogKeys.length,
      currentStreak: currentStreak,
      bestStreak: bestStreak,
      consistency28Days: consistency28Days,
    );
  }

  /// Computes per-habit streaks, 28-day consistency, and deduplicated completed dates.
  static HabitDetailStats habitStats({
    required HabitEntity habit,
    required List<HabitLogEntity> logs,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final createdLocal = habit.createdAt.toLocal();
    final createdDay =
        DateTime(createdLocal.year, createdLocal.month, createdLocal.day);

    final completedDates = <DateTime>{};
    for (final l in logs) {
      if (l.isDeleted || l.habitId != habit.id) continue;
      final local = l.completedAt.toLocal();
      completedDates.add(DateTime(local.year, local.month, local.day));
    }

    // Current streak (today neutral if incomplete)
    int currentStreak = 0;
    DateTime cursor = completedDates.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    while (!cursor.isBefore(createdDay) && completedDates.contains(cursor)) {
      currentStreak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // Best streak
    int bestStreak = 0;
    int running = 0;
    DateTime scan = createdDay;
    while (!scan.isAfter(today)) {
      if (completedDates.contains(scan)) {
        running++;
        if (running > bestStreak) bestStreak = running;
      } else {
        running = 0;
      }
      scan = scan.add(const Duration(days: 1));
    }

    // 28-day consistency
    int eligible = 0;
    int completed = 0;
    for (int i = 27; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      if (day.isBefore(createdDay)) continue;
      eligible++;
      if (completedDates.contains(day)) completed++;
    }
    final consistency = eligible == 0 ? 0.0 : (completed / eligible) * 100.0;

    return HabitDetailStats(
      currentStreak: currentStreak,
      bestStreak: bestStreak,
      consistency28Days: consistency,
      totalCompletions: completedDates.length,
      completedDates: completedDates,
    );
  }

  /// Computes daily breakdown for a specific [year] and [month] (1..12) for the heatmap.
  static List<HeatmapDayStatus> monthHeatmap({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required int year,
    required int month,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final activeHabits = habits.where((h) => !h.isDeleted).toList();
    final validIds = activeHabits.map((h) => h.id).toSet();

    final completedByHabit = <String, Set<DateTime>>{};
    for (final l in logs) {
      if (l.isDeleted || !validIds.contains(l.habitId)) continue;
      final local = l.completedAt.toLocal();
      completedByHabit
          .putIfAbsent(l.habitId, () => <DateTime>{})
          .add(DateTime(local.year, local.month, local.day));
    }

    final monthStart = DateTime(year, month, 1);
    final nextMonth =
        month == 12 ? DateTime(year + 1, 1, 1) : DateTime(year, month + 1, 1);
    final daysInMonth = nextMonth.difference(monthStart).inDays;

    final result = <HeatmapDayStatus>[];
    for (int d = 1; d <= daysInMonth; d++) {
      final day = DateTime(year, month, d);
      if (day.isAfter(today)) {
        result.add(HeatmapDayStatus(
          date: day,
          completedCount: 0,
          eligibleCount: 0,
          completedHabitIds: const [],
          missedHabitIds: const [],
        ));
        continue;
      }

      final completedIds = <String>[];
      final missedIds = <String>[];
      for (final h in activeHabits) {
        final createdLocal = h.createdAt.toLocal();
        final createdDay = DateTime(
            createdLocal.year, createdLocal.month, createdLocal.day);
        if (day.isBefore(createdDay)) continue;
        if (completedByHabit[h.id]?.contains(day) ?? false) {
          completedIds.add(h.id);
        } else {
          missedIds.add(h.id);
        }
      }

      result.add(HeatmapDayStatus(
        date: day,
        completedCount: completedIds.length,
        eligibleCount: completedIds.length + missedIds.length,
        completedHabitIds: completedIds,
        missedHabitIds: missedIds,
      ));
    }
    return result;
  }

  /// Evaluates real milestones from persisted analytics and task completions (FR08).
  static List<AchievementMilestone> evaluateMilestones({
    required HabitAnalyticsSummary summary,
    required int totalTasksCompleted,
    required double todayHabitPercent,
    required int totalActiveHabits,
  }) {
    return [
      AchievementMilestone(
        code: 'first_completion',
        title: 'First Step',
        description: 'Complete your first habit occurrence.',
        icon: '🌱',
        currentValue: summary.totalCompletions,
        targetValue: 1,
      ),
      AchievementMilestone(
        code: 'perfect_today',
        title: 'Perfect Day',
        description: 'Complete 100% of active habits in a single day.',
        icon: '✨',
        currentValue:
            (totalActiveHabits > 0 && todayHabitPercent >= 100) ? 1 : 0,
        targetValue: 1,
      ),
      AchievementMilestone(
        code: 'streak_3',
        title: 'Momentum Builder',
        description: 'Reach a 3-day perfect habit streak.',
        icon: '🔥',
        currentValue: summary.bestStreak,
        targetValue: 3,
      ),
      AchievementMilestone(
        code: 'streak_7',
        title: 'Week Warrior',
        description: 'Reach a 7-day perfect habit streak.',
        icon: '🏆',
        currentValue: summary.bestStreak,
        targetValue: 7,
      ),
      AchievementMilestone(
        code: 'logs_25',
        title: 'Consistency Club',
        description: 'Log 25 total habit completions.',
        icon: '💎',
        currentValue: summary.totalCompletions,
        targetValue: 25,
      ),
      AchievementMilestone(
        code: 'tasks_5',
        title: 'Action Taker',
        description: 'Complete 5 daily tasks.',
        icon: '✅',
        currentValue: totalTasksCompleted,
        targetValue: 5,
      ),
    ];
  }
}
