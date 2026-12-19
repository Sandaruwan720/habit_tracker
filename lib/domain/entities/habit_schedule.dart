import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// Structured, validated habit schedule configuration serialized to
/// `schedule_json` in both Drift SQLite and Supabase PostgreSQL (§9.3).
@immutable
class HabitSchedule {
  const HabitSchedule({
    required this.type,
    this.weekdays = const [],
    this.intervalDays,
    this.intervalWeeks,
    this.targetPerPeriod,
    this.restWeekdays = const [],
  });

  const HabitSchedule.everyDay({this.restWeekdays = const []})
    : type = ScheduleRuleType.everyDay,
      weekdays = const [],
      intervalDays = null,
      intervalWeeks = null,
      targetPerPeriod = null;

  factory HabitSchedule.fromJson(Map<String, dynamic> json) {
    return HabitSchedule(
      type: ScheduleRuleType.fromValue((json['type'] ?? '').toString()),
      weekdays: _parseIntList(json['weekdays']),
      intervalDays: (json['interval_days'] as num?)?.toInt(),
      intervalWeeks: (json['interval_weeks'] as num?)?.toInt(),
      targetPerPeriod: (json['target_per_period'] as num?)?.toInt(),
      restWeekdays: _parseIntList(json['rest_weekdays']),
    );
  }

  factory HabitSchedule.fromJsonString(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const HabitSchedule.everyDay();
      }
      return HabitSchedule.fromJson(decoded);
    } catch (_) {
      return const HabitSchedule.everyDay();
    }
  }

  final ScheduleRuleType type;
  final List<int> weekdays;
  final int? intervalDays;
  final int? intervalWeeks;
  final int? targetPerPeriod;
  final List<int> restWeekdays;

  /// Validates schedule invariants before persisting locally or queuing sync.
  void validate() {
    for (final day in weekdays) {
      if (day < DateTime.monday || day > DateTime.sunday) {
        throw const ValidationFailure(
          userMessage:
              'Selected weekdays must be between Monday (1) and Sunday (7).',
          debugCode: 'SCHEDULE_INVALID_WEEKDAY',
        );
      }
    }
    for (final rest in restWeekdays) {
      if (rest < DateTime.monday || rest > DateTime.sunday) {
        throw const ValidationFailure(
          userMessage:
              'Rest weekdays must be between Monday (1) and Sunday (7).',
          debugCode: 'SCHEDULE_INVALID_REST_DAY',
        );
      }
    }
    switch (type) {
      case ScheduleRuleType.selectedWeekdays:
        if (weekdays.isEmpty) {
          throw const ValidationFailure(
            userMessage: 'Select at least one weekday for this schedule.',
            debugCode: 'SCHEDULE_NO_WEEKDAYS',
          );
        }
      case ScheduleRuleType.everyNDays:
        if (intervalDays == null || intervalDays! < 1 || intervalDays! > 365) {
          throw const ValidationFailure(
            userMessage: 'Day interval must be between 1 and 365 days.',
            debugCode: 'SCHEDULE_INVALID_DAY_INTERVAL',
          );
        }
      case ScheduleRuleType.everyNWeeks:
        if (intervalWeeks == null ||
            intervalWeeks! < 1 ||
            intervalWeeks! > 52) {
          throw const ValidationFailure(
            userMessage: 'Week interval must be between 1 and 52 weeks.',
            debugCode: 'SCHEDULE_INVALID_WEEK_INTERVAL',
          );
        }
      case ScheduleRuleType.timesPerWeek:
        if (targetPerPeriod == null ||
            targetPerPeriod! < 1 ||
            targetPerPeriod! > 7) {
          throw const ValidationFailure(
            userMessage: 'Weekly frequency target must be between 1 and 7.',
            debugCode: 'SCHEDULE_INVALID_WEEKLY_TARGET',
          );
        }
      case ScheduleRuleType.timesPerMonth:
        if (targetPerPeriod == null ||
            targetPerPeriod! < 1 ||
            targetPerPeriod! > 31) {
          throw const ValidationFailure(
            userMessage: 'Monthly frequency target must be between 1 and 31.',
            debugCode: 'SCHEDULE_INVALID_MONTHLY_TARGET',
          );
        }
      case ScheduleRuleType.everyDay:
        break;
    }
  }

  Map<String, dynamic> toJson() => {
    'type': type.value,
    'weekdays': weekdays,
    'interval_days': intervalDays,
    'interval_weeks': intervalWeeks,
    'target_per_period': targetPerPeriod,
    'rest_weekdays': restWeekdays,
  };

  String toJsonString() => jsonEncode(toJson());

  static List<int> _parseIntList(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    return raw.whereType<num>().map((n) => n.toInt()).toList(growable: false);
  }
}
