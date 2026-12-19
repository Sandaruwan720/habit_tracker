import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';

@immutable
class AnalyticsFilterState {
  const AnalyticsFilterState({
    this.period = AnalyticsPeriodRange.month30,
    this.categoryIdFilter,
    this.habitIdFilter,
  });

  final AnalyticsPeriodRange period;
  final String? categoryIdFilter;
  final String? habitIdFilter;

  AnalyticsFilterState copyWith({
    AnalyticsPeriodRange? period,
    String? categoryIdFilter,
    bool clearCategoryIdFilter = false,
    String? habitIdFilter,
    bool clearHabitIdFilter = false,
  }) {
    return AnalyticsFilterState(
      period: period ?? this.period,
      categoryIdFilter: clearCategoryIdFilter
          ? null
          : (categoryIdFilter ?? this.categoryIdFilter),
      habitIdFilter: clearHabitIdFilter
          ? null
          : (habitIdFilter ?? this.habitIdFilter),
    );
  }
}

class AnalyticsFilterController extends Notifier<AnalyticsFilterState> {
  @override
  AnalyticsFilterState build() => const AnalyticsFilterState();

  void setPeriod(AnalyticsPeriodRange period) {
    state = state.copyWith(period: period);
  }

  void setCategory(String? categoryId) {
    state = categoryId == null || categoryId.isEmpty
        ? state.copyWith(clearCategoryIdFilter: true, clearHabitIdFilter: true)
        : state.copyWith(
            categoryIdFilter: categoryId,
            clearHabitIdFilter: true,
          );
  }

  void setHabit(String? habitId) {
    state = habitId == null || habitId.isEmpty
        ? state.copyWith(clearHabitIdFilter: true)
        : state.copyWith(habitIdFilter: habitId);
  }

  void clearFilters() {
    state = state.copyWith(
      clearCategoryIdFilter: true,
      clearHabitIdFilter: true,
    );
  }
}

final analyticsFilterControllerProvider =
    NotifierProvider<AnalyticsFilterController, AnalyticsFilterState>(
      AnalyticsFilterController.new,
    );

@immutable
class AnalyticsViewData {
  const AnalyticsViewData({
    required this.filter,
    required this.report,
    required this.habits,
    required this.logs,
    required this.categories,
    required this.filterDescription,
  });

  final AnalyticsFilterState filter;
  final AnalyticsReport report;
  final List<HabitEntity> habits;
  final List<HabitLogEntity> logs;
  final List<HabitCategory> categories;
  final String filterDescription;
}

final analyticsReportProvider = Provider<AsyncValue<AnalyticsViewData>>((ref) {
  final habitsAsync = ref.watch(localAllHabitsStreamProvider);
  final logsAsync = ref.watch(localAllLogsStreamProvider);
  final categoriesAsync = ref.watch(localCategoriesStreamProvider);
  final today = ref.watch(todayLocalDateProvider);
  final weekStartsOn = ref.watch(userWeekStartsOnProvider);
  final filter = ref.watch(analyticsFilterControllerProvider);

  if (habitsAsync.hasError) {
    return AsyncValue.error(habitsAsync.error!, habitsAsync.stackTrace!);
  }
  if (logsAsync.hasError) {
    return AsyncValue.error(logsAsync.error!, logsAsync.stackTrace!);
  }
  if (categoriesAsync.hasError) {
    return AsyncValue.error(
      categoriesAsync.error!,
      categoriesAsync.stackTrace!,
    );
  }
  if (!habitsAsync.hasValue ||
      !logsAsync.hasValue ||
      !categoriesAsync.hasValue) {
    return const AsyncValue.loading();
  }

  final habits = habitsAsync.requireValue
      .where((h) => !h.isDeleted)
      .toList(growable: false);
  final logs = logsAsync.requireValue
      .where((l) => !l.isDeleted)
      .toList(growable: false);
  final categories = categoriesAsync.requireValue
      .where((c) => !c.isDeleted)
      .toList(growable: false);

  final validCategoryId =
      filter.categoryIdFilter != null &&
          categories.any((c) => c.id == filter.categoryIdFilter)
      ? filter.categoryIdFilter
      : null;
  final validHabitId =
      filter.habitIdFilter != null &&
          habits.any((h) => h.id == filter.habitIdFilter)
      ? filter.habitIdFilter
      : null;

  final report = AnalyticsCalculator.buildReport(
    habits: habits,
    logs: logs,
    categories: categories,
    period: filter.period,
    todayLocalDate: today,
    weekStartsOn: weekStartsOn,
    categoryIdFilter: validCategoryId,
    habitIdFilter: validHabitId,
  );

  final descParts = <String>[];
  if (validCategoryId != null) {
    final cat = categories.where((c) => c.id == validCategoryId).firstOrNull;
    if (cat != null) {
      descParts.add('Category: ${cat.name}');
    }
  }
  if (validHabitId != null) {
    final hab = habits.where((h) => h.id == validHabitId).firstOrNull;
    if (hab != null) {
      descParts.add('Habit: ${hab.name}');
    }
  }

  return AsyncValue.data(
    AnalyticsViewData(
      filter: filter,
      report: report,
      habits: habits,
      logs: logs,
      categories: categories,
      filterDescription: descParts.isEmpty
          ? 'All Active Habits'
          : descParts.join(' | '),
    ),
  );
});
