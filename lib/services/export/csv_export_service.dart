import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';
import 'package:habitflow/services/export/csv_file_writer_stub.dart'
    if (dart.library.io) 'package:habitflow/services/export/csv_file_writer_io.dart';
import 'package:share_plus/share_plus.dart';

/// Result returned after generating and saving/sharing a CSV export.
@immutable
class CsvExportResult {
  const CsvExportResult({
    required this.filename,
    required this.csvContent,
    required this.rowCount,
    this.filePath,
    this.shared = false,
    this.shareNote,
  });

  final String filename;
  final String csvContent;
  final int rowCount;
  final String? filePath;
  final bool shared;
  final String? shareNote;
}

typedef CsvFileWriterFn = Future<String> Function({
  required String filename,
  required String content,
});

typedef CsvShareFn = Future<bool> Function({
  required String filePath,
  required String subject,
});

/// Generates RFC-4180 and formula-injection-safe CSV exports for HabitFlow
/// analytics summaries and historical check-in logs (§9.7).
class CsvExportService {
  CsvExportService({CsvFileWriterFn? fileWriter, CsvShareFn? fileSharer})
    : _fileWriter = fileWriter ?? writeCsvFileImpl,
      _fileSharer = fileSharer ?? _defaultShareFile;

  final CsvFileWriterFn _fileWriter;
  final CsvShareFn _fileSharer;

  static final RegExp _safeNegativeNumberPattern = RegExp(r'^-\d+(\.\d+)?$');

  /// Escapes leading spreadsheet formula triggers (`=`, `+`, `-` non-numbers,
  /// `@`, `\t`, `\r`) and applies RFC-4180 field quoting when necessary.
  static String formatCsvCell(Object? value) {
    if (value == null) {
      return '';
    }
    var text = value.toString();
    if (text.isEmpty) {
      return '';
    }

    final first = text[0];
    final isFormulaStarter =
        first == '=' ||
        first == '+' ||
        first == '@' ||
        first == '\t' ||
        first == '\r' ||
        (first == '-' && !_safeNegativeNumberPattern.hasMatch(text));
    if (isFormulaStarter) {
      text = "'$text";
    }

    final needsQuoting =
        text.contains(',') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r');
    if (!needsQuoting) {
      return text;
    }

    final escaped = text.replaceAll('"', '""');
    return '"$escaped"';
  }

  /// Encodes tabular [rows] using CRLF line breaks per RFC-4180.
  static String encodeRows(List<List<Object?>> rows) {
    return rows.map((row) => row.map(formatCsvCell).join(',')).join('\r\n');
  }

  /// Builds a downloadable summary CSV from [report], including an aggregate
  /// period summary row followed by per-habit performance metrics.
  static String buildAnalyticsSummaryCsv(
    AnalyticsReport report, {
    String? filterDescription,
  }) {
    final filterLabel = (filterDescription ?? '').trim().isEmpty
        ? 'All Active Habits'
        : filterDescription!.trim();

    final rows = <List<Object?>>[
      <Object?>[
        'record_type',
        'period',
        'range_start',
        'range_end',
        'filter',
        'habit_id',
        'habit_title',
        'habit_type',
        'scheduled_opportunities',
        'completed_count',
        'skipped_count',
        'success_rate_percent',
        'current_streak',
        'best_streak',
        'total_completions_lifetime',
        'average_value',
        'average_label',
        'previous_period_rate_percent',
        'trend_delta_percent',
      ],
      <Object?>[
        'period_summary',
        report.period.label,
        report.rangeStartDate,
        report.todayLocalDate,
        filterLabel,
        '',
        'Overall Aggregate',
        '',
        report.periodScheduledOpportunities,
        report.periodCompletedCount,
        report.periodSkippedCount,
        report.selectedPeriodRatePercent.toStringAsFixed(1),
        report.topCurrentStreak,
        report.bestStreakOverall,
        report.totalCompletionsInPeriod,
        '',
        'Active habits: ${report.activeHabitsCount}',
        report.previousPeriodRatePercent.toStringAsFixed(1),
        report.trendDeltaPercent.toStringAsFixed(1),
      ],
    ];

    for (final stat in report.habitStats) {
      rows.add(<Object?>[
        'habit_performance',
        report.period.label,
        report.rangeStartDate,
        report.todayLocalDate,
        filterLabel,
        stat.habit.id,
        stat.habit.name,
        stat.habit.habitType.value,
        stat.scheduledOpportunities,
        stat.completedCount,
        stat.skippedCount,
        stat.successRatePercent.toStringAsFixed(1),
        stat.currentStreak,
        stat.bestStreak,
        stat.totalCompletionsLifetime,
        stat.averageValue?.toStringAsFixed(2) ?? '',
        stat.averageLabel,
        '',
        '',
      ]);
    }

    return encodeRows(rows);
  }

  /// Builds a check-in log CSV filtered optionally by `[startDate .. endDate]`,
  /// [categoryIdFilter], or [habitIdFilter].
  static String buildHabitLogsCsv({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    String? startDate,
    String? endDate,
    String? categoryIdFilter,
    String? habitIdFilter,
  }) {
    final habitsById = <String, HabitEntity>{
      for (final habit in habits)
        if (!habit.isDeleted) habit.id: habit,
    };

    final filteredLogs =
        logs.where((log) {
          if (log.isDeleted) {
            return false;
          }
          final habit = habitsById[log.habitId];
          if (habit == null) {
            return false;
          }
          if (habitIdFilter != null &&
              habitIdFilter.isNotEmpty &&
              habit.id != habitIdFilter) {
            return false;
          }
          if (categoryIdFilter != null &&
              categoryIdFilter.isNotEmpty &&
              habit.categoryId != categoryIdFilter) {
            return false;
          }
          if (startDate != null && log.localDate.compareTo(startDate) < 0) {
            return false;
          }
          if (endDate != null && log.localDate.compareTo(endDate) > 0) {
            return false;
          }
          return true;
        }).toList()..sort((a, b) {
          final dateCmp = b.localDate.compareTo(a.localDate);
          if (dateCmp != 0) {
            return dateCmp;
          }
          return b.updatedAt.compareTo(a.updatedAt);
        });

    final rows = <List<Object?>>[
      <Object?>[
        'log_id',
        'local_date',
        'habit_id',
        'habit_title',
        'habit_type',
        'category_id',
        'status',
        'is_completed',
        'is_skipped',
        'value_numeric',
        'duration_seconds',
        'unit',
        'note',
        'occurred_at_utc',
        'updated_at_epoch_ms',
      ],
    ];

    for (final log in filteredLogs) {
      final habit = habitsById[log.habitId];
      final status = log.isSkipped
          ? 'skipped'
          : log.isCompleted
          ? 'completed'
          : 'recorded';
      rows.add(<Object?>[
        log.id,
        log.localDate,
        log.habitId,
        habit?.name ?? '',
        habit?.habitType.value ?? '',
        habit?.categoryId ?? '',
        status,
        log.isCompleted,
        log.isSkipped,
        log.valueNumeric?.toString() ?? '',
        log.durationSeconds?.toString() ?? '',
        habit?.unit ?? '',
        log.note ?? '',
        log.occurredAt.toUtc().toIso8601String(),
        log.updatedAt.toUtc().millisecondsSinceEpoch,
      ]);
    }

    return encodeRows(rows);
  }

  /// Writes the Analytics Summary CSV and opens the native share sheet when
  /// supported on the current platform.
  Future<CsvExportResult> exportAnalyticsReport({
    required AnalyticsReport report,
    String? filterDescription,
    bool openShareSheet = true,
  }) async {
    final csv = buildAnalyticsSummaryCsv(
      report,
      filterDescription: filterDescription,
    );
    final filename =
        'habitflow_analytics_${report.period.label.toLowerCase()}_${report.todayLocalDate}.csv';
    return _persistAndOptionallyShare(
      filename: filename,
      csvContent: csv,
      rowCount: report.habitStats.length + 1,
      subject: 'HabitFlow Analytics (${report.period.fullLabel})',
      openShareSheet: openShareSheet,
    );
  }

  /// Writes filtered check-in history logs as CSV and optionally shares it.
  Future<CsvExportResult> exportHabitLogs({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required String todayLocalDate,
    String? startDate,
    String? endDate,
    String? categoryIdFilter,
    String? habitIdFilter,
    bool openShareSheet = true,
  }) async {
    final csv = buildHabitLogsCsv(
      habits: habits,
      logs: logs,
      startDate: startDate,
      endDate: endDate,
      categoryIdFilter: categoryIdFilter,
      habitIdFilter: habitIdFilter,
    );
    final lineCount = csv.split('\r\n').length;
    final filename = 'habitflow_checkins_$todayLocalDate.csv';
    return _persistAndOptionallyShare(
      filename: filename,
      csvContent: csv,
      rowCount: lineCount > 0 ? lineCount - 1 : 0,
      subject: 'HabitFlow Check-in History ($todayLocalDate)',
      openShareSheet: openShareSheet,
    );
  }

  Future<CsvExportResult> _persistAndOptionallyShare({
    required String filename,
    required String csvContent,
    required int rowCount,
    required String subject,
    required bool openShareSheet,
  }) async {
    final path = await _fileWriter(filename: filename, content: csvContent);
    var shared = false;
    String? shareNote;

    if (openShareSheet) {
      try {
        shared = await _fileSharer(filePath: path, subject: subject);
        if (!shared) {
          shareNote = 'Saved to $path';
        }
      } catch (e) {
        shareNote = 'Saved to $path (share sheet unavailable: $e)';
      }
    }

    return CsvExportResult(
      filename: filename,
      csvContent: csvContent,
      rowCount: rowCount,
      filePath: path,
      shared: shared,
      shareNote: shareNote,
    );
  }

  static Future<bool> _defaultShareFile({
    required String filePath,
    required String subject,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath, mimeType: 'text/csv')],
        subject: subject,
      ),
    );
    return result.status == ShareResultStatus.success;
  }
}

final csvExportServiceProvider = Provider<CsvExportService>(
  (ref) => CsvExportService(),
);
