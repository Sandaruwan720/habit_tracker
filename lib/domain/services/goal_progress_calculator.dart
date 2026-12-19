import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// Evaluated milestone and progress snapshot for a [GoalEntity] (§9.8).
@immutable
class GoalProgressSummary {
  const GoalProgressSummary({
    required this.goal,
    required this.linkedHabits,
    required this.currentValue,
    required this.targetValue,
    required this.progressRatio,
    required this.progressPercent,
    required this.milestonesReached,
    required this.highestMilestone,
    required this.isTargetReached,
    required this.isOverdue,
    required this.contributingLogCount,
  });

  final GoalEntity goal;
  final List<HabitEntity> linkedHabits;
  final double currentValue;
  final double targetValue;
  final double progressRatio;
  final double progressPercent;
  final List<int> milestonesReached;
  final int highestMilestone;
  final bool isTargetReached;
  final bool isOverdue;
  final int contributingLogCount;

  String get formattedCurrent => _formatMetric(currentValue);
  String get formattedTarget => _formatMetric(targetValue);

  static String _formatMetric(double v) {
    if ((v - v.roundToDouble()).abs() < 0.05) {
      return v.round().toString();
    }
    return v.toStringAsFixed(1);
  }
}

/// Pure-Dart calculator deriving goal progress and milestones from linked
/// habits' local SQLite check-in logs (§9.8).
abstract final class GoalProgressCalculator {
  static const List<int> milestoneThresholds = [25, 50, 75, 100];

  static final Set<String> _sessionUnitWords = {
    'day',
    'days',
    'session',
    'sessions',
    'time',
    'times',
    'checkin',
    'checkins',
    'check-in',
    'check-ins',
    'completion',
    'completions',
    'workout',
    'workouts',
  };

  /// Computes progress across [goal.startDate .. effectiveEndDate] from
  /// logs belonging to [linkedHabits].
  static GoalProgressSummary evaluate({
    required GoalEntity goal,
    required List<HabitEntity> linkedHabits,
    required List<HabitLogEntity> allLogs,
    required String todayLocalDate,
  }) {
    final activeHabitsById = <String, HabitEntity>{
      for (final h in linkedHabits)
        if (!h.isDeleted) h.id: h,
    };

    final dueDate = goal.dueDate;
    final endBound = dueDate != null && dueDate.compareTo(todayLocalDate) < 0
        ? dueDate
        : todayLocalDate;
    final unitLower = goal.unit.trim().toLowerCase();
    final preferSessionCount = _sessionUnitWords.contains(unitLower);

    var current = 0.0;
    var contributingLogs = 0;

    // For daily session-counted goals on single-completion habits, deduplicate
    // by (habitId, localDate) so repeated updates never inflate milestones.
    final seenDayCompletion = <String>{};

    for (final log in allLogs) {
      if (log.isDeleted || log.isSkipped) {
        continue;
      }
      final habit = activeHabitsById[log.habitId];
      if (habit == null) {
        continue;
      }
      if (log.localDate.compareTo(goal.startDate) < 0 ||
          log.localDate.compareTo(endBound) > 0) {
        continue;
      }

      double delta = 0.0;
      if (preferSessionCount ||
          habit.habitType == HabitType.boolean ||
          habit.habitType == HabitType.limit) {
        if (log.isCompleted) {
          final key = '${habit.id}:${log.localDate}';
          if (seenDayCompletion.add(key)) {
            delta = 1.0;
          }
        }
      } else if (habit.habitType == HabitType.duration) {
        final sec = log.durationSeconds ?? 0;
        if (sec > 0) {
          delta = sec / 60.0;
        } else if (log.isCompleted && (habit.targetValue ?? 0) > 0) {
          delta = habit.targetValue!;
        }
      } else {
        // Count / measurement habits contribute their numeric measurement.
        delta = log.valueNumeric ?? (log.isCompleted ? 1.0 : 0.0);
      }

      if (delta > 0) {
        current += delta;
        contributingLogs++;
      }
    }

    final target = goal.targetValue <= 0 ? 1.0 : goal.targetValue;
    final ratio = (current / target).clamp(0.0, 1.0);
    final percent = ratio * 100.0;
    final milestones = milestoneThresholds
        .where((m) => percent + 0.0001 >= m)
        .toList(growable: false);
    final highest = milestones.isEmpty ? 0 : milestones.last;
    final overdue =
        dueDate != null &&
        dueDate.compareTo(todayLocalDate) < 0 &&
        goal.status == GoalStatus.active &&
        percent < 100.0;

    return GoalProgressSummary(
      goal: goal,
      linkedHabits: activeHabitsById.values.toList(growable: false),
      currentValue: current,
      targetValue: target,
      progressRatio: ratio,
      progressPercent: percent,
      milestonesReached: milestones,
      highestMilestone: highest,
      isTargetReached: percent >= 100.0 || goal.status == GoalStatus.completed,
      isOverdue: overdue,
      contributingLogCount: contributingLogs,
    );
  }
}
