import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';
import 'package:habitflow/services/export/csv_export_service.dart';

HabitEntity _habit({
  String id = 'h-1',
  String name = 'Morning Run',
  String? categoryId = 'cat-1',
  HabitType type = HabitType.boolean,
  HabitSchedule schedule = const HabitSchedule.everyDay(),
  double? targetValue,
  double? dailyLimit,
  String? unit,
  String startDate = '2026-12-01',
  String? endDate,
  bool isActive = true,
}) {
  final now = DateTime.utc(2026, 12, 1);
  return HabitEntity(
    id: id,
    userId: 'u-1',
    categoryId: categoryId,
    name: name,
    icon: 'directions_run',
    color: 0xFF0F766E,
    habitType: type,
    schedule: schedule,
    targetValue: targetValue,
    dailyLimit: dailyLimit,
    unit: unit,
    startDate: startDate,
    endDate: endDate,
    isActive: isActive,
    createdAt: now,
    updatedAt: now,
  );
}

HabitLogEntity _log({
  required String id,
  String habitId = 'h-1',
  required String localDate,
  double? valueNumeric,
  int? durationSeconds,
  bool isCompleted = true,
  bool isSkipped = false,
  String? note,
}) {
  final now = DateTime.utc(2026, 12, 1, 9);
  return HabitLogEntity(
    id: id,
    userId: 'u-1',
    habitId: habitId,
    localDate: localDate,
    valueNumeric: valueNumeric,
    durationSeconds: durationSeconds,
    isCompleted: isCompleted,
    isSkipped: isSkipped,
    note: note,
    occurredAt: now,
    createdAt: now,
    updatedAt: now,
  );
}

HabitCategory _category({
  String id = 'cat-1',
  String name = 'Health',
  int color = 0xFF0F766E,
}) {
  final now = DateTime.utc(2026, 12, 1);
  return HabitCategory(
    id: id,
    userId: 'u-1',
    name: name,
    icon: 'favorite',
    color: color,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('AnalyticsCalculator schedule-aware accuracy', () {
    test('uses scheduled-only denominators and excludes skipped days', () {
      // Selected weekdays: Mon (1), Wed (3), Fri (5).
      // Week of 2026-12-14 (Mon) .. 2026-12-20 (Sun): 3 scheduled opportunities.
      // 2026-12-14 Mon: completed
      // 2026-12-16 Wed: skipped -> reduces denominator from 3 to 2
      // 2026-12-18 Fri: completed
      final mwfHabit = _habit(
        id: 'h-mwf',
        name: 'Strength Training',
        schedule: const HabitSchedule(
          type: ScheduleRuleType.selectedWeekdays,
          weekdays: [DateTime.monday, DateTime.wednesday, DateTime.friday],
        ),
        startDate: '2026-12-14',
      );
      final logs = [
        _log(id: 'l1', habitId: 'h-mwf', localDate: '2026-12-14'),
        _log(
          id: 'l2',
          habitId: 'h-mwf',
          localDate: '2026-12-16',
          isCompleted: false,
          isSkipped: true,
        ),
        _log(id: 'l3', habitId: 'h-mwf', localDate: '2026-12-18'),
      ];

      final report = AnalyticsCalculator.buildReport(
        habits: [mwfHabit],
        logs: logs,
        categories: [_category()],
        period: AnalyticsPeriodRange.week7,
        todayLocalDate: '2026-12-20',
      );

      expect(report.periodScheduledOpportunities, 3);
      expect(report.periodCompletedCount, 2);
      expect(report.periodSkippedCount, 1);
      expect(report.selectedPeriodRatePercent, closeTo(100.0, 0.01));
    });

    test('caps timesPerWeek target opportunities cleanly per week', () {
      final weeklyHabit = _habit(
        id: 'h-3wk',
        name: 'Cardio',
        schedule: const HabitSchedule(
          type: ScheduleRuleType.timesPerWeek,
          targetPerPeriod: 3,
        ),
        startDate: '2026-12-14',
      );
      // 3 completions in a 7-day week => 3/3 = 100%, not 3/7.
      final logs = [
        _log(id: 'l1', habitId: 'h-3wk', localDate: '2026-12-14'),
        _log(id: 'l2', habitId: 'h-3wk', localDate: '2026-12-16'),
        _log(id: 'l3', habitId: 'h-3wk', localDate: '2026-12-19'),
      ];

      final report = AnalyticsCalculator.buildReport(
        habits: [weeklyHabit],
        logs: logs,
        categories: [_category()],
        period: AnalyticsPeriodRange.week7,
        todayLocalDate: '2026-12-20',
      );

      expect(report.periodScheduledOpportunities, 3);
      expect(report.periodCompletedCount, 3);
      expect(report.selectedPeriodRatePercent, closeTo(100.0, 0.01));
    });

    test('excludes archived habits from aggregate rates unless specifically selected', () {
      final active = _habit(
        id: 'h-active',
        name: 'Read',
        startDate: '2026-12-14',
      );
      final archived = _habit(
        id: 'h-arch',
        name: 'Old Habit',
        startDate: '2026-12-14',
        isActive: false,
      );
      final logs = [
        for (var day = 14; day <= 20; day++)
          _log(id: 'l-$day', habitId: 'h-active', localDate: '2026-12-$day'),
      ];

      final aggregate = AnalyticsCalculator.buildReport(
        habits: [active, archived],
        logs: logs,
        categories: [_category()],
        period: AnalyticsPeriodRange.week7,
        todayLocalDate: '2026-12-20',
      );

      expect(aggregate.activeHabitsCount, 1);
      expect(aggregate.selectedPeriodRatePercent, closeTo(100.0, 0.01));

      final archivedDirect = AnalyticsCalculator.buildReport(
        habits: [active, archived],
        logs: logs,
        categories: [_category()],
        period: AnalyticsPeriodRange.week7,
        todayLocalDate: '2026-12-20',
        habitIdFilter: 'h-arch',
      );

      expect(archivedDirect.habitStats.single.habit.id, 'h-arch');
      expect(archivedDirect.selectedPeriodRatePercent, closeTo(0.0, 0.01));
    });

    test('calendar never marks today or future dates as missed', () {
      final daily = _habit(id: 'h-daily', startDate: '2026-12-18');
      final calendar = AnalyticsCalculator.evaluateCalendarRange(
        habits: [daily],
        logs: const [],
        startDate: '2026-12-18',
        endDate: '2026-12-22',
        todayLocalDate: '2026-12-20',
      );

      expect(calendar['2026-12-18']!.state, CalendarDayState.missed);
      expect(calendar['2026-12-18']!.missedCount, 1);
      expect(calendar['2026-12-19']!.state, CalendarDayState.missed);
      expect(calendar['2026-12-20']!.state, CalendarDayState.scheduledDue);
      expect(calendar['2026-12-20']!.missedCount, 0);
      expect(calendar['2026-12-21']!.state, CalendarDayState.scheduledDue);
      expect(calendar['2026-12-21']!.missedCount, 0);
      expect(calendar['2026-12-22']!.isFuture, isTrue);
      expect(calendar['2026-12-22']!.missedCount, 0);
    });

    test('computes period-over-period delta, category breakdown, averages, and 52-week heatmap', () {
      final catHealth = _category(id: 'cat-1', name: 'Health');
      final catFocus = _category(id: 'cat-2', name: 'Focus', color: 0xFF4338CA);
      final h1 = _habit(
        id: 'h-1',
        name: 'Hydrate',
        categoryId: 'cat-1',
        type: HabitType.count,
        targetValue: 8,
        unit: 'glasses',
        startDate: '2026-12-07',
      );
      final h2 = _habit(
        id: 'h-2',
        name: 'Deep Work',
        categoryId: 'cat-2',
        type: HabitType.duration,
        targetValue: 30,
        startDate: '2026-12-07',
      );

      // Previous week (Dec 7..Dec 13): h1 complete 2 days, h2 complete 0 days -> 2/14
      // Current week (Dec 14..Dec 20): h1 complete 7 days, h2 complete 7 days -> 14/14 = 100%
      final logs = <HabitLogEntity>[
        _log(
          id: 'p1',
          habitId: 'h-1',
          localDate: '2026-12-07',
          valueNumeric: 8,
        ),
        _log(
          id: 'p2',
          habitId: 'h-1',
          localDate: '2026-12-08',
          valueNumeric: 8,
        ),
        for (var d = 14; d <= 20; d++) ...[
          _log(
            id: 'c1-$d',
            habitId: 'h-1',
            localDate: '2026-12-$d',
            valueNumeric: 10,
          ),
          _log(
            id: 'c2-$d',
            habitId: 'h-2',
            localDate: '2026-12-$d',
            durationSeconds: 2400, // 40 min
          ),
        ],
      ];

      final report = AnalyticsCalculator.buildReport(
        habits: [h1, h2],
        logs: logs,
        categories: [catHealth, catFocus],
        period: AnalyticsPeriodRange.week7,
        todayLocalDate: '2026-12-20',
      );

      expect(report.selectedPeriodRatePercent, closeTo(100.0, 0.01));
      expect(report.trendDeltaPercent, greaterThan(80.0));
      expect(report.categoryBreakdown.length, 2);
      expect(report.seriesPoints.length, 7);
      expect(report.heatmapCells.length, greaterThanOrEqualTo(364));

      final h2Stat = report.habitStats.firstWhere((s) => s.habit.id == 'h-2');
      expect(h2Stat.averageValue, closeTo(40.0, 0.01));
      expect(h2Stat.averageLabel, contains('40 min'));
      final h1Stat = report.habitStats.firstWhere((s) => s.habit.id == 'h-1');
      expect(h1Stat.averageValue, closeTo(10.0, 0.01));
    });
  });

  group('CsvExportService escaping & serialization', () {
    test('neutralizes spreadsheet formula triggers while preserving negative decimals', () {
      expect(CsvExportService.formatCsvCell('=1+1'), "'=1+1");
      expect(CsvExportService.formatCsvCell('+SUM(A1:A2)'), "'+SUM(A1:A2)");
      expect(CsvExportService.formatCsvCell('-cmd|calc'), "'-cmd|calc");
      expect(
        CsvExportService.formatCsvCell('@HYPERLINK("x")'),
        '"\'@HYPERLINK(""x"")"',
      );
      expect(CsvExportService.formatCsvCell('\t=cmd'), "'\t=cmd");
      expect(CsvExportService.formatCsvCell('-12.5'), '-12.5');
      expect(
        CsvExportService.formatCsvCell('Read, "Focus"\nDone'),
        '"Read, ""Focus""\nDone"',
      );
    });

    test('builds filtered RFC-4180 summary & check-in CSVs and exports via injected writer', () async {
      final h1 = _habit(id: 'h-1', name: '=Dangerous, "Habit"');
      final logs = [
        _log(
          id: 'l-1',
          habitId: 'h-1',
          localDate: '2026-12-19',
          note: 'Felt great, +2 energy',
        ),
      ];
      final report = AnalyticsCalculator.buildReport(
        habits: [h1],
        logs: logs,
        categories: [_category()],
        period: AnalyticsPeriodRange.week7,
        todayLocalDate: '2026-12-20',
      );

      final summaryCsv = CsvExportService.buildAnalyticsSummaryCsv(
        report,
        filterDescription: 'Health',
      );
      expect(summaryCsv, contains('\r\n'));
      expect(summaryCsv, contains('period_summary'));
      expect(summaryCsv, contains('habit_performance'));
      expect(summaryCsv, contains('"\'=Dangerous, ""Habit"""'));

      final logsCsv = CsvExportService.buildHabitLogsCsv(
        habits: [h1],
        logs: logs,
      );
      expect(logsCsv, contains('l-1,2026-12-19,h-1'));
      expect(logsCsv, contains('"Felt great, +2 energy"'));

      String? writtenFilename;
      String? writtenBody;
      final service = CsvExportService(
        fileWriter: ({required filename, required content}) async {
          writtenFilename = filename;
          writtenBody = content;
          return 'C:/exports/$filename';
        },
        fileSharer: ({required filePath, required subject}) async => false,
      );

      final result = await service.exportAnalyticsReport(
        report: report,
        filterDescription: 'Health',
      );
      expect(writtenFilename, 'habitflow_analytics_7d_2026-12-20.csv');
      expect(writtenBody, summaryCsv);
      expect(
        result.filePath,
        'C:/exports/habitflow_analytics_7d_2026-12-20.csv',
      );
      expect(result.shared, isFalse);
      expect(result.shareNote, contains('Saved to'));
    });
  });
}
