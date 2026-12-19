/// Tracking input type for a habit (§9.2).
enum HabitType {
  boolean('boolean'),
  count('count'),
  duration('duration'),
  measurement('measurement'),
  limit('limit');

  const HabitType(this.value);
  final String value;

  static HabitType fromValue(String raw) {
    return HabitType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => HabitType.boolean,
    );
  }
}

/// Optional behavior polarity for insights and gamification (§9.2).
enum BehaviorDirection {
  positive('positive'),
  negative('negative');

  const BehaviorDirection(this.value);
  final String value;

  static BehaviorDirection fromValue(String raw) {
    return BehaviorDirection.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => BehaviorDirection.positive,
    );
  }
}

/// Supported schedule types (§9.3).
enum ScheduleRuleType {
  everyDay('every_day'),
  selectedWeekdays('selected_weekdays'),
  everyNDays('every_n_days'),
  timesPerWeek('times_per_week'),
  timesPerMonth('times_per_month'),
  everyNWeeks('every_n_weeks');

  const ScheduleRuleType(this.value);
  final String value;

  static ScheduleRuleType fromValue(String raw) {
    return ScheduleRuleType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => ScheduleRuleType.everyDay,
    );
  }
}

/// Routine grouping slot (§9.9).
enum RoutineTimeOfDay {
  morning('morning'),
  afternoon('afternoon'),
  evening('evening'),
  anytime('anytime'),
  custom('custom');

  const RoutineTimeOfDay(this.value);
  final String value;

  static RoutineTimeOfDay fromValue(String raw) {
    return RoutineTimeOfDay.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => RoutineTimeOfDay.anytime,
    );
  }
}

/// Long-term goal lifecycle status (§9.8).
enum GoalStatus {
  notStarted('not_started'),
  active('active'),
  completed('completed'),
  paused('paused'),
  archived('archived');

  const GoalStatus(this.value);
  final String value;

  static GoalStatus fromValue(String raw) {
    return GoalStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => GoalStatus.active,
    );
  }
}

/// Outbox mutation type (§10.4).
enum OutboxOperationType {
  insert('INSERT'),
  update('UPDATE'),
  delete('DELETE');

  const OutboxOperationType(this.value);
  final String value;

  static OutboxOperationType fromValue(String raw) {
    return OutboxOperationType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => OutboxOperationType.update,
    );
  }
}
