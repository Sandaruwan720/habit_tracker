import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/features/analytics/domain/habit_analytics.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_entity.dart';

HabitEntity _habit(
  String id, {
  required DateTime createdAt,
  String icon = 'fitness',
  int color = 0xFF22C55E,
}) {
  return HabitEntity(
    id: id,
    userId: 'user-1',
    name: 'Habit $id',
    color: color,
    icon: icon,
    createdAt: createdAt,
    updatedAt: createdAt,
  );
}

HabitLogEntity _log(String id, String habitId, DateTime completedAt) {
  return HabitLogEntity(
    id: id,
    habitId: habitId,
    userId: 'user-1',
    completedAt: completedAt,
    updatedAt: completedAt,
  );
}

void main() {
  group('HabitAnalytics.summarize', () {
    test('returns zeros when no habits exist', () {
      final summary = HabitAnalytics.summarize(
        habits: const [],
        logs: const [],
        now: DateTime(2026, 12, 1, 10, 0),
      );

      expect(summary.weeklyRate, 0.0);
      expect(summary.currentMonthRate, 0.0);
      expect(summary.totalCompletions, 0);
      expect(summary.currentStreak, 0);
      expect(summary.bestStreak, 0);
      expect(summary.breakdown, isEmpty);
    });

    test('deduplicates same-day logs and respects habit creation date', () {
      final now = DateTime(2026, 12, 5, 14, 0);
      final h1 = _habit('h1', createdAt: DateTime(2026, 12, 3, 9, 0));

      // Two logs on Dec 5, one on Dec 4, none on Dec 3 -> 2 of 3 eligible days
      final logs = [
        _log('l1', 'h1', DateTime(2026, 12, 4, 8, 0)),
        _log('l2', 'h1', DateTime(2026, 12, 5, 9, 0)),
        _log('l3', 'h1', DateTime(2026, 12, 5, 11, 0)),
      ];

      final summary = HabitAnalytics.summarize(
        habits: [h1],
        logs: logs,
        now: now,
      );

      expect(summary.totalCompletions, 2);
      expect(summary.currentStreak, 2);
      expect(summary.bestStreak, 2);
      // Eligible days in December: Dec 3, 4, 5 (3 days), 2 completed => 66.67%
      expect(summary.currentMonthRate, closeTo(66.67, 0.1));
    });

    test('treats today incomplete as neutral for current streak', () {
      final now = DateTime(2026, 12, 5, 9, 0);
      final h1 = _habit('h1', createdAt: DateTime(2026, 12, 1, 8, 0));

      // Completed Dec 2, 3, 4 — not yet done on Dec 5
      final logs = [
        _log('l1', 'h1', DateTime(2026, 12, 2, 10, 0)),
        _log('l2', 'h1', DateTime(2026, 12, 3, 10, 0)),
        _log('l3', 'h1', DateTime(2026, 12, 4, 10, 0)),
      ];

      final summary = HabitAnalytics.summarize(
        habits: [h1],
        logs: logs,
        now: now,
      );

      expect(summary.currentStreak, 3);
      expect(summary.bestStreak, 3);
    });

    test('computes category breakdown percentages accurately', () {
      final now = DateTime(2026, 12, 5, 9, 0);
      final habits = [
        _habit('h1', createdAt: now, icon: 'fitness'),
        _habit('h2', createdAt: now, icon: 'fitness'),
        _habit('h3', createdAt: now, icon: 'book'),
        _habit('h4', createdAt: now, icon: 'water'),
      ];

      final summary = HabitAnalytics.summarize(
        habits: habits,
        logs: const [],
        now: now,
      );

      expect(summary.breakdown.length, 3);
      expect(summary.breakdown.first.label, 'Fitness');
      expect(summary.breakdown.first.percent, 50.0);
    });

    test('computes per-habit stats and monthly heatmap cells accurately', () {
      final now = DateTime(2026, 12, 5, 10, 0);
      final h1 = _habit('h1', createdAt: DateTime(2026, 12, 2, 8, 0));
      final logs = [
        _log('l1', 'h1', DateTime(2026, 12, 3, 9, 0)),
        _log('l2', 'h1', DateTime(2026, 12, 4, 9, 0)),
        _log('l3', 'h1', DateTime(2026, 12, 5, 9, 0)),
      ];

      final detail = HabitAnalytics.habitStats(habit: h1, logs: logs, now: now);
      expect(detail.currentStreak, 3);
      expect(detail.bestStreak, 3);
      expect(detail.totalCompletions, 3);

      final heatmap = HabitAnalytics.monthHeatmap(
        habits: [h1],
        logs: logs,
        year: 2026,
        month: 12,
        now: now,
      );
      expect(heatmap.length, 31);
      // Dec 1 is before creation -> eligibleCount 0
      expect(heatmap[0].eligibleCount, 0);
      // Dec 2 is missed -> eligibleCount 1, completedCount 0
      expect(heatmap[1].eligibleCount, 1);
      expect(heatmap[1].completedCount, 0);
      // Dec 3..5 completed -> 100%
      expect(heatmap[2].rate, 100.0);
      expect(heatmap[4].rate, 100.0);
    });
  });
}
