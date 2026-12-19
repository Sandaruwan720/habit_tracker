import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';

/// Display mode for [CalendarScreen].
enum CalendarViewMode { month, week }

@immutable
class CalendarFilterState {
  const CalendarFilterState({
    this.viewMode = CalendarViewMode.month,
    this.selectedDate,
    this.anchorMonthStart,
    this.categoryIdFilter,
    this.habitIdFilter,
  });

  final CalendarViewMode viewMode;
  final String? selectedDate;
  final String? anchorMonthStart;
  final String? categoryIdFilter;
  final String? habitIdFilter;

  CalendarFilterState copyWith({
    CalendarViewMode? viewMode,
    String? selectedDate,
    String? anchorMonthStart,
    String? categoryIdFilter,
    bool clearCategoryIdFilter = false,
    String? habitIdFilter,
    bool clearHabitIdFilter = false,
  }) {
    return CalendarFilterState(
      viewMode: viewMode ?? this.viewMode,
      selectedDate: selectedDate ?? this.selectedDate,
      anchorMonthStart: anchorMonthStart ?? this.anchorMonthStart,
      categoryIdFilter: clearCategoryIdFilter
          ? null
          : (categoryIdFilter ?? this.categoryIdFilter),
      habitIdFilter: clearHabitIdFilter
          ? null
          : (habitIdFilter ?? this.habitIdFilter),
    );
  }
}

class CalendarFilterController extends Notifier<CalendarFilterState> {
  @override
  CalendarFilterState build() => const CalendarFilterState();

  void setViewMode(CalendarViewMode mode) {
    state = state.copyWith(viewMode: mode);
  }

  void selectDate(String localDate) {
    state = state.copyWith(
      selectedDate: localDate,
      anchorMonthStart: LocalDateService.startOfMonth(localDate),
    );
  }

  void jumpToToday() {
    final today = ref.read(todayLocalDateProvider);
    state = state.copyWith(
      selectedDate: today,
      anchorMonthStart: LocalDateService.startOfMonth(today),
    );
  }

  void previousPeriod() => _shiftPeriod(-1);

  void nextPeriod() => _shiftPeriod(1);

  void _shiftPeriod(int delta) {
    final today = ref.read(todayLocalDateProvider);
    final currentSelected = state.selectedDate ?? today;
    if (state.viewMode == CalendarViewMode.week) {
      final targetDate = LocalDateService.addDays(currentSelected, delta * 7);
      state = state.copyWith(
        selectedDate: targetDate,
        anchorMonthStart: LocalDateService.startOfMonth(targetDate),
      );
      return;
    }

    final currentMonthStart =
        state.anchorMonthStart ??
        LocalDateService.startOfMonth(currentSelected);
    final nextMonthStart = LocalDateService.addMonthsToMonthStart(
      currentMonthStart,
      delta,
    );
    final todayMonthStart = LocalDateService.startOfMonth(today);
    state = state.copyWith(
      anchorMonthStart: nextMonthStart,
      selectedDate: nextMonthStart == todayMonthStart ? today : nextMonthStart,
    );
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

final calendarFilterControllerProvider =
    NotifierProvider<CalendarFilterController, CalendarFilterState>(
      CalendarFilterController.new,
    );

@immutable
class CalendarData {
  const CalendarData({
    required this.filter,
    required this.todayLocalDate,
    required this.selectedDate,
    required this.anchorMonthStart,
    required this.weekStartsOn,
    required this.gridStartDate,
    required this.gridEndDate,
    required this.visibleDates,
    required this.summaries,
    required this.selectedDaySummary,
    required this.habits,
    required this.categories,
    required this.periodScheduledCount,
    required this.periodCompletedCount,
    required this.periodSkippedCount,
    required this.periodMissedCount,
  });

  final CalendarFilterState filter;
  final String todayLocalDate;
  final String selectedDate;
  final String anchorMonthStart;
  final int weekStartsOn;
  final String gridStartDate;
  final String gridEndDate;
  final List<String> visibleDates;
  final Map<String, CalendarDaySummary> summaries;
  final CalendarDaySummary selectedDaySummary;
  final List<HabitEntity> habits;
  final List<HabitCategory> categories;
  final int periodScheduledCount;
  final int periodCompletedCount;
  final int periodSkippedCount;
  final int periodMissedCount;
}

final calendarDataProvider = Provider<AsyncValue<CalendarData>>((ref) {
  final habitsAsync = ref.watch(localAllHabitsStreamProvider);
  final logsAsync = ref.watch(localAllLogsStreamProvider);
  final categoriesAsync = ref.watch(localCategoriesStreamProvider);
  final today = ref.watch(todayLocalDateProvider);
  final weekStartsOn = ref.watch(userWeekStartsOnProvider);
  final filter = ref.watch(calendarFilterControllerProvider);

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

  final selectedDate = filter.selectedDate ?? today;
  final anchorMonthStart =
      filter.anchorMonthStart ?? LocalDateService.startOfMonth(selectedDate);

  final String gridStartDate;
  final String gridEndDate;
  final String statsStartDate;
  final String statsEndDate;

  if (filter.viewMode == CalendarViewMode.month) {
    final monthEnd = LocalDateService.endOfMonth(anchorMonthStart);
    gridStartDate = LocalDateService.startOfWeek(
      anchorMonthStart,
      weekStartsOn,
    );
    gridEndDate = LocalDateService.endOfWeek(monthEnd, weekStartsOn);
    statsStartDate = anchorMonthStart;
    statsEndDate = monthEnd;
  } else {
    gridStartDate = LocalDateService.startOfWeek(selectedDate, weekStartsOn);
    gridEndDate = LocalDateService.endOfWeek(selectedDate, weekStartsOn);
    statsStartDate = gridStartDate;
    statsEndDate = gridEndDate;
  }

  final summaries = AnalyticsCalculator.evaluateCalendarRange(
    habits: habits,
    logs: logs,
    startDate: gridStartDate,
    endDate: gridEndDate,
    todayLocalDate: today,
    weekStartsOn: weekStartsOn,
    categoryIdFilter: filter.categoryIdFilter,
    habitIdFilter: filter.habitIdFilter,
  );

  final visibleDates = LocalDateService.datesInRange(
    gridStartDate,
    gridEndDate,
  );

  var periodScheduled = 0;
  var periodCompleted = 0;
  var periodSkipped = 0;
  var periodMissed = 0;
  for (final date in LocalDateService.datesInRange(
    statsStartDate,
    statsEndDate,
  )) {
    final s = summaries[date];
    if (s == null) {
      continue;
    }
    periodScheduled += s.scheduledCount;
    periodCompleted += s.completedCount;
    periodSkipped += s.skippedCount;
    periodMissed += s.missedCount;
  }

  final fallbackSummary = CalendarDaySummary(
    localDate: selectedDate,
    state: CalendarDayState.unscheduled,
    isToday: selectedDate == today,
    isFuture: selectedDate.compareTo(today) > 0,
    scheduledCount: 0,
    completedCount: 0,
    inProgressCount: 0,
    skippedCount: 0,
    missedCount: 0,
    restCount: 0,
    completionRatio: 0,
    entries: const [],
  );

  final selectedSummary =
      summaries[selectedDate] ??
      AnalyticsCalculator.evaluateCalendarRange(
        habits: habits,
        logs: logs,
        startDate: selectedDate,
        endDate: selectedDate,
        todayLocalDate: today,
        weekStartsOn: weekStartsOn,
        categoryIdFilter: filter.categoryIdFilter,
        habitIdFilter: filter.habitIdFilter,
      )[selectedDate] ??
      fallbackSummary;

  return AsyncValue.data(
    CalendarData(
      filter: filter,
      todayLocalDate: today,
      selectedDate: selectedDate,
      anchorMonthStart: anchorMonthStart,
      weekStartsOn: weekStartsOn,
      gridStartDate: gridStartDate,
      gridEndDate: gridEndDate,
      visibleDates: visibleDates,
      summaries: summaries,
      selectedDaySummary: selectedSummary,
      habits: habits,
      categories: categories,
      periodScheduledCount: periodScheduled,
      periodCompletedCount: periodCompleted,
      periodSkippedCount: periodSkipped,
      periodMissedCount: periodMissed,
    ),
  );
});
