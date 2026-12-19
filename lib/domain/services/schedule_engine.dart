import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/local_date_service.dart';

/// Evaluates flexible habit schedules against calendar dates without treating
/// unscheduled days or rest days as missed opportunities (§9.3).
abstract final class ScheduleEngine {
  static const List<String> _shortWeekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static bool isWithinActiveDates(HabitEntity habit, String localDate) {
    if (localDate.compareTo(habit.startDate) < 0) {
      return false;
    }
    final end = habit.endDate;
    if (end != null && localDate.compareTo(end) > 0) {
      return false;
    }
    return true;
  }

  static bool isRestDay(HabitEntity habit, String localDate) {
    final weekday = LocalDateService.weekdayOf(localDate);
    return habit.schedule.restWeekdays.contains(weekday);
  }

  /// Returns `true` if [habit] has a scheduled opportunity on [localDate].
  /// Period-frequency habits (`timesPerWeek`, `timesPerMonth`) return `true`
  /// on every active non-rest day because any day in the period can contribute.
  static bool isScheduledOn(
    HabitEntity habit,
    String localDate, {
    int weekStartsOn = DateTime.monday,
  }) {
    if (!habit.isActive || habit.isDeleted) {
      return false;
    }
    if (!isWithinActiveDates(habit, localDate)) {
      return false;
    }
    if (isRestDay(habit, localDate)) {
      return false;
    }

    final schedule = habit.schedule;
    final weekday = LocalDateService.weekdayOf(localDate);

    switch (schedule.type) {
      case ScheduleRuleType.everyDay:
        return true;

      case ScheduleRuleType.selectedWeekdays:
        return schedule.weekdays.contains(weekday);

      case ScheduleRuleType.everyNDays:
        final interval = schedule.intervalDays ?? 1;
        if (interval <= 1) {
          return true;
        }
        final delta = LocalDateService.daysBetween(habit.startDate, localDate);
        return delta >= 0 && delta % interval == 0;

      case ScheduleRuleType.everyNWeeks:
        final intervalWeeks = schedule.intervalWeeks ?? 1;
        final activeWeekdays = schedule.weekdays.isNotEmpty
            ? schedule.weekdays
            : [LocalDateService.weekdayOf(habit.startDate)];
        if (!activeWeekdays.contains(weekday)) {
          return false;
        }
        final startWeek = LocalDateService.startOfWeek(
          habit.startDate,
          weekStartsOn,
        );
        final targetWeek = LocalDateService.startOfWeek(
          localDate,
          weekStartsOn,
        );
        final weekDiff =
            LocalDateService.daysBetween(startWeek, targetWeek) ~/ 7;
        return weekDiff >= 0 && weekDiff % intervalWeeks == 0;

      case ScheduleRuleType.timesPerWeek:
      case ScheduleRuleType.timesPerMonth:
        return true;
    }
  }

  /// Human-readable description for cards and habit details.
  static String describeSchedule(HabitSchedule schedule) {
    final base = switch (schedule.type) {
      ScheduleRuleType.everyDay => 'Every day',
      ScheduleRuleType.selectedWeekdays => _formatWeekdays(schedule.weekdays),
      ScheduleRuleType.everyNDays =>
        schedule.intervalDays == 1
            ? 'Every day'
            : 'Every ${schedule.intervalDays ?? 2} days',
      ScheduleRuleType.timesPerWeek =>
        '${schedule.targetPerPeriod ?? 3}× per week',
      ScheduleRuleType.timesPerMonth =>
        '${schedule.targetPerPeriod ?? 10}× per month',
      ScheduleRuleType.everyNWeeks =>
        schedule.weekdays.isEmpty
            ? 'Every ${schedule.intervalWeeks ?? 2} weeks'
            : 'Every ${schedule.intervalWeeks ?? 2}w (${_formatWeekdays(schedule.weekdays)})',
    };

    if (schedule.restWeekdays.isEmpty) {
      return base;
    }
    return '$base • Rest: ${_formatWeekdays(schedule.restWeekdays)}';
  }

  static String _formatWeekdays(List<int> days) {
    if (days.isEmpty) {
      return 'No days selected';
    }
    final sorted = days.toSet().toList()..sort();
    return sorted
        .where((d) => d >= 1 && d <= 7)
        .map((d) => _shortWeekdays[d - 1])
        .join(', ');
  }
}
