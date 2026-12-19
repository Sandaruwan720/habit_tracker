import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:intl/intl.dart';

enum DashboardGroupingMode { routine, category }

class DashboardGroupingController extends Notifier<DashboardGroupingMode> {
  @override
  DashboardGroupingMode build() => DashboardGroupingMode.routine;

  void setMode(DashboardGroupingMode mode) => state = mode;
}

final dashboardGroupingProvider =
    NotifierProvider<DashboardGroupingController, DashboardGroupingMode>(
      DashboardGroupingController.new,
    );

@immutable
class WeeklyDaySummary {
  const WeeklyDaySummary({
    required this.localDate,
    required this.shortDayLabel,
    required this.scheduledCount,
    required this.completedCount,
    required this.isToday,
    required this.isFuture,
  });

  final String localDate;
  final String shortDayLabel;
  final int scheduledCount;
  final int completedCount;
  final bool isToday;
  final bool isFuture;

  double get completionRate => scheduledCount > 0
      ? (completedCount / scheduledCount).clamp(0.0, 1.0)
      : 0;
}

@immutable
class HabitGroupSection {
  const HabitGroupSection({
    required this.id,
    required this.title,
    required this.items,
  });

  final String id;
  final String title;
  final List<HabitDayEvaluation> items;
}

@immutable
class TodayDashboardData {
  const TodayDashboardData({
    required this.todayLocalDate,
    required this.totalActiveHabits,
    required this.dueHabitsCount,
    required this.completedTodayCount,
    required this.remainingTodayCount,
    required this.completionPercent,
    required this.topCurrentStreak,
    required this.bestStreakOverall,
    required this.insightMessage,
    required this.weeklyPreview,
    required this.todayEvaluations,
    required this.groupedSections,
    required this.streaksByHabitId,
    required this.categoriesById,
    required this.routinesById,
  });

  final String todayLocalDate;
  final int totalActiveHabits;
  final int dueHabitsCount;
  final int completedTodayCount;
  final int remainingTodayCount;
  final double completionPercent;
  final int topCurrentStreak;
  final int bestStreakOverall;
  final String insightMessage;
  final List<WeeklyDaySummary> weeklyPreview;
  final List<HabitDayEvaluation> todayEvaluations;
  final List<HabitGroupSection> groupedSections;
  final Map<String, HabitStreakSummary> streaksByHabitId;
  final Map<String, HabitCategory> categoriesById;
  final Map<String, HabitRoutine> routinesById;

  bool get hasNoHabitsYet => totalActiveHabits == 0;
  bool get hasNoHabitsDueToday =>
      totalActiveHabits > 0 && todayEvaluations.isEmpty;
  bool get allCompletedToday =>
      todayEvaluations.isNotEmpty &&
      remainingTodayCount == 0 &&
      dueHabitsCount > 0;
}

/// Computes the complete Today dashboard view strictly from Drift SQLite
/// streams using the user's configured timezone and week-start preference.
final todayDashboardProvider = Provider<AsyncValue<TodayDashboardData>>((ref) {
  final habitsAsync = ref.watch(localHabitsStreamProvider);
  final logsAsync = ref.watch(localAllLogsStreamProvider);
  final categoriesAsync = ref.watch(localCategoriesStreamProvider);
  final routinesAsync = ref.watch(localRoutinesStreamProvider);
  final grouping = ref.watch(dashboardGroupingProvider);
  final today = ref.watch(todayLocalDateProvider);
  final weekStartsOn = ref.watch(userWeekStartsOnProvider);

  if (habitsAsync.isLoading ||
      logsAsync.isLoading ||
      categoriesAsync.isLoading ||
      routinesAsync.isLoading) {
    return const AsyncLoading();
  }

  final error =
      habitsAsync.error ??
      logsAsync.error ??
      categoriesAsync.error ??
      routinesAsync.error;
  final stack =
      habitsAsync.stackTrace ??
      logsAsync.stackTrace ??
      categoriesAsync.stackTrace ??
      routinesAsync.stackTrace;
  if (error != null) {
    return AsyncError(error, stack ?? StackTrace.current);
  }

  final habits = habitsAsync.asData?.value ?? const <HabitEntity>[];
  final allLogs = logsAsync.asData?.value ?? const <HabitLogEntity>[];
  final categories = categoriesAsync.asData?.value ?? const <HabitCategory>[];
  final routines = routinesAsync.asData?.value ?? const <HabitRoutine>[];

  final categoriesById = {for (final c in categories) c.id: c};
  final routinesById = {for (final r in routines) r.id: r};

  final logsByHabit = <String, List<HabitLogEntity>>{};
  for (final log in allLogs) {
    logsByHabit.putIfAbsent(log.habitId, () => []).add(log);
  }

  final todayEvaluations = <HabitDayEvaluation>[];
  final streaksByHabitId = <String, HabitStreakSummary>{};
  var topCurrentStreak = 0;
  var bestStreakOverall = 0;

  for (final habit in habits) {
    final habitLogs = logsByHabit[habit.id] ?? const <HabitLogEntity>[];
    final streak = HabitProgressCalculator.calculateStreak(
      habit: habit,
      habitLogs: habitLogs,
      asOfLocalDate: today,
      weekStartsOn: weekStartsOn,
    );
    streaksByHabitId[habit.id] = streak;
    if (streak.currentStreak > topCurrentStreak) {
      topCurrentStreak = streak.currentStreak;
    }
    if (streak.bestStreak > bestStreakOverall) {
      bestStreakOverall = streak.bestStreak;
    }

    final eval = HabitProgressCalculator.evaluateDay(
      habit: habit,
      localDate: today,
      habitLogs: habitLogs,
      weekStartsOn: weekStartsOn,
    );
    if (eval.isScheduled || eval.status == HabitDayStatus.restDay) {
      todayEvaluations.add(eval);
    }
  }

  final scheduledToday = todayEvaluations
      .where((e) => e.isScheduled)
      .toList(growable: false);
  final completedTodayCount = scheduledToday.where((e) => e.isCompleted).length;
  final skippedTodayCount = scheduledToday.where((e) => e.isSkipped).length;
  final denominator = (scheduledToday.length - skippedTodayCount).clamp(
    0,
    scheduledToday.length,
  );
  final remainingTodayCount = scheduledToday.where((e) => e.isDue).length;
  final completionPercent = denominator > 0
      ? (completedTodayCount / denominator) * 100.0
      : 0.0;

  final weekStart = LocalDateService.startOfWeek(today, weekStartsOn);
  final weekDates = LocalDateService.datesInRange(
    weekStart,
    LocalDateService.addDays(weekStart, 6),
  );
  final weeklyPreview = <WeeklyDaySummary>[];
  for (final date in weekDates) {
    final parsed = LocalDateService.parseDateOnly(date);
    final label = DateFormat('E').format(parsed).substring(0, 1);
    final isFuture = date.compareTo(today) > 0;
    var scheduled = 0;
    var completed = 0;
    if (!isFuture) {
      for (final habit in habits) {
        final eval = HabitProgressCalculator.evaluateDay(
          habit: habit,
          localDate: date,
          habitLogs: logsByHabit[habit.id] ?? const [],
          weekStartsOn: weekStartsOn,
        );
        if (eval.isScheduled && !eval.isSkipped) {
          scheduled++;
          if (eval.isCompleted) {
            completed++;
          }
        }
      }
    }
    weeklyPreview.add(
      WeeklyDaySummary(
        localDate: date,
        shortDayLabel: label,
        scheduledCount: scheduled,
        completedCount: completed,
        isToday: date == today,
        isFuture: isFuture,
      ),
    );
  }

  final groupedSections = _groupEvaluations(
    evaluations: todayEvaluations,
    grouping: grouping,
    categoriesById: categoriesById,
    routinesById: routinesById,
  );

  final insight = _buildInsight(
    totalActive: habits.length,
    scheduledCount: denominator,
    completedCount: completedTodayCount,
    remainingCount: remainingTodayCount,
    topStreak: topCurrentStreak,
  );

  return AsyncData(
    TodayDashboardData(
      todayLocalDate: today,
      totalActiveHabits: habits.length,
      dueHabitsCount: denominator,
      completedTodayCount: completedTodayCount,
      remainingTodayCount: remainingTodayCount,
      completionPercent: completionPercent,
      topCurrentStreak: topCurrentStreak,
      bestStreakOverall: bestStreakOverall,
      insightMessage: insight,
      weeklyPreview: weeklyPreview,
      todayEvaluations: todayEvaluations,
      groupedSections: groupedSections,
      streaksByHabitId: streaksByHabitId,
      categoriesById: categoriesById,
      routinesById: routinesById,
    ),
  );
});

List<HabitGroupSection> _groupEvaluations({
  required List<HabitDayEvaluation> evaluations,
  required DashboardGroupingMode grouping,
  required Map<String, HabitCategory> categoriesById,
  required Map<String, HabitRoutine> routinesById,
}) {
  if (evaluations.isEmpty) {
    return const [];
  }

  final buckets = <String, List<HabitDayEvaluation>>{};
  for (final eval in evaluations) {
    final key = grouping == DashboardGroupingMode.routine
        ? (eval.habit.routineId ?? '__none__')
        : (eval.habit.categoryId ?? '__none__');
    buckets.putIfAbsent(key, () => []).add(eval);
  }

  final sections = <HabitGroupSection>[];
  if (grouping == DashboardGroupingMode.routine) {
    final ordered = routinesById.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    for (final routine in ordered) {
      final items = buckets.remove(routine.id);
      if (items != null && items.isNotEmpty) {
        sections.add(
          HabitGroupSection(id: routine.id, title: routine.name, items: items),
        );
      }
    }
    final unassigned = buckets.remove('__none__');
    if (unassigned != null && unassigned.isNotEmpty) {
      sections.add(
        HabitGroupSection(
          id: '__none__',
          title: 'Anytime / General',
          items: unassigned,
        ),
      );
    }
  } else {
    final ordered = categoriesById.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    for (final category in ordered) {
      final items = buckets.remove(category.id);
      if (items != null && items.isNotEmpty) {
        sections.add(
          HabitGroupSection(
            id: category.id,
            title: category.name,
            items: items,
          ),
        );
      }
    }
    final uncategorized = buckets.remove('__none__');
    if (uncategorized != null && uncategorized.isNotEmpty) {
      sections.add(
        HabitGroupSection(
          id: '__none__',
          title: 'Uncategorized',
          items: uncategorized,
        ),
      );
    }
  }

  for (final remaining in buckets.entries) {
    sections.add(
      HabitGroupSection(
        id: remaining.key,
        title: 'Other',
        items: remaining.value,
      ),
    );
  }

  return sections;
}

String _buildInsight({
  required int totalActive,
  required int scheduledCount,
  required int completedCount,
  required int remainingCount,
  required int topStreak,
}) {
  if (totalActive == 0) {
    return 'Create your first habit to start building daily momentum offline or online.';
  }
  if (scheduledCount == 0) {
    return 'No habits are scheduled for today. Rest days and flexible targets protect sustainability.';
  }
  if (remainingCount == 0 && completedCount > 0) {
    return topStreak > 1
        ? 'Every scheduled habit is done today — longest active streak is at $topStreak.'
        : 'All $completedCount scheduled habits are complete for today.';
  }
  if (completedCount == 0) {
    return 'Start with one small check-in — $remainingCount scheduled habit${remainingCount == 1 ? '' : 's'} due today.';
  }
  return '$completedCount of $scheduledCount completed today ($remainingCount remaining).';
}
