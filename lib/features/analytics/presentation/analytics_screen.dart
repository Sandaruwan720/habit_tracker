import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';
import 'package:habitflow/features/analytics/presentation/controllers/analytics_controller.dart';
import 'package:habitflow/services/export/csv_export_service.dart';
import 'package:material_ui/material_ui.dart';

/// Offline-first Analytics & Reports dashboard (§9.7) powered by local Drift
/// streams, [AnalyticsCalculator], `fl_chart`, 52-week heatmap, and CSV export.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  Future<void> _exportReportCsv(
    BuildContext context,
    WidgetRef ref,
    AnalyticsViewData data,
  ) async {
    try {
      final result = await ref
          .read(csvExportServiceProvider)
          .exportAnalyticsReport(
            report: data.report,
            filterDescription: data.filterDescription,
          );
      if (!context.mounted) {
        return;
      }
      final detail = result.filePath != null
          ? 'Exported ${result.rowCount} rows to ${result.filePath}'
          : 'Exported ${result.filename} (${result.rowCount} rows)';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(detail)));
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('CSV export failed: $e')));
    }
  }

  Future<void> _exportLogsCsv(
    BuildContext context,
    WidgetRef ref,
    AnalyticsViewData data,
  ) async {
    try {
      final result = await ref
          .read(csvExportServiceProvider)
          .exportHabitLogs(
            habits: data.habits,
            logs: data.logs,
            todayLocalDate: data.report.todayLocalDate,
            startDate: data.report.rangeStartDate,
            endDate: data.report.todayLocalDate,
            categoryIdFilter: data.filter.categoryIdFilter,
            habitIdFilter: data.filter.habitIdFilter,
          );
      if (!context.mounted) {
        return;
      }
      final detail = result.filePath != null
          ? 'Exported ${result.rowCount} check-in logs to ${result.filePath}'
          : 'Exported ${result.filename} (${result.rowCount} check-in logs)';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(detail)));
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Check-in CSV export failed: $e')));
    }
  }

  Future<void> _copySummaryCsv(
    BuildContext context,
    AnalyticsViewData data,
  ) async {
    final csv = CsvExportService.buildAnalyticsSummaryCsv(
      data.report,
      filterDescription: data.filterDescription,
    );
    await Clipboard.setData(ClipboardData(text: csv));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Analytics summary CSV copied to clipboard.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(analyticsReportProvider);
    final filterCtrl = ref.read(analyticsFilterControllerProvider.notifier);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.maxContentWidth,
          ),
          child: dataAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xxxl),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => AppCard(
              child: EmptyStateView(
                icon: Icons.error_outline_rounded,
                title: 'Unable to load analytics',
                description: err.toString(),
              ),
            ),
            data: (data) {
              final report = data.report;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: 'Analytics & Reports',
                    subtitle: 'Schedule-aware completion percentages, streaks, trends, 52-week consistency heatmap, and CSV exports.',
                    trailing: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => _exportReportCsv(context, ref, data),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Export Summary CSV'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _exportLogsCsv(context, ref, data),
                          icon: const Icon(Icons.table_view_outlined, size: 18),
                          label: const Text('Export Logs CSV'),
                        ),
                        IconButton(
                          tooltip: 'Copy summary CSV to clipboard',
                          onPressed: () => _copySummaryCsv(context, data),
                          icon: const Icon(Icons.copy_all_outlined),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _AnalyticsFilterBar(data: data, filterCtrl: filterCtrl),
                  const SizedBox(height: AppSpacing.md),
                  _KpiOverviewGrid(report: report),
                  const SizedBox(height: AppSpacing.md),
                  _TimeframeRatesCard(report: report),
                  const SizedBox(height: AppSpacing.md),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final trendCard = _CompletionTrendChartCard(
                        report: report,
                      );
                      final categoryCard = _CategoryBreakdownChartCard(
                        report: report,
                      );
                      if (constraints.maxWidth >= 960) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: trendCard),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(flex: 2, child: categoryCard),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          trendCard,
                          const SizedBox(height: AppSpacing.md),
                          categoryCard,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _YearlyHeatmapCard(report: report),
                  const SizedBox(height: AppSpacing.md),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final consistentCard = _HabitRankingCard(
                        title: 'Most Consistent Habits',
                        subtitle: 'Highest scheduled adherence in this window',
                        icon: Icons.workspace_premium_outlined,
                        tone: StatusTone.success,
                        stats: report.mostConsistentHabits,
                        emptyTitle: 'No consistency leaders yet',
                        emptyDescription: 'Complete scheduled habits over multiple days to surface your top streaks.',
                      );
                      final attentionCard = _HabitRankingCard(
                        title: 'Habits Needing Attention',
                        subtitle:
                            'Lowest adherence among scheduled habits (< 70%)',
                        icon: Icons.trending_down_rounded,
                        tone: StatusTone.warning,
                        stats: report.habitsNeedingAttention,
                        emptyTitle: 'All scheduled habits on track',
                        emptyDescription: 'Every scheduled habit in the selected scope is at or above 70% adherence.',
                      );
                      if (constraints.maxWidth >= 920) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: consistentCard),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(child: attentionCard),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          consistentCard,
                          const SizedBox(height: AppSpacing.md),
                          attentionCard,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _HabitPerformanceBreakdownCard(report: report),
                  const SizedBox(height: AppSpacing.md),
                  _MethodologyCard(
                    archivedExcludedNotice:
                        data.habits.any((h) => !h.isActive) &&
                        data.filter.habitIdFilter == null,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AnalyticsFilterBar extends StatelessWidget {
  const _AnalyticsFilterBar({required this.data, required this.filterCtrl});

  final AnalyticsViewData data;
  final AnalyticsFilterController filterCtrl;

  @override
  Widget build(BuildContext context) {
    final categoryId = data.filter.categoryIdFilter;
    final filteredHabits = categoryId == null
        ? data.habits
        : data.habits.where((h) => h.categoryId == categoryId).toList();
    final selectedHabitId =
        filteredHabits.any((h) => h.id == data.filter.habitIdFilter)
        ? data.filter.habitIdFilter
        : null;
    final hasFilter =
        data.filter.categoryIdFilter != null ||
        data.filter.habitIdFilter != null;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SegmentedButton<AnalyticsPeriodRange>(
                showSelectedIcon: false,
                segments: AnalyticsPeriodRange.values
                    .map((p) => ButtonSegment(value: p, label: Text(p.label)))
                    .toList(growable: false),
                selected: {data.filter.period},
                onSelectionChanged: (sel) => filterCtrl.setPeriod(sel.first),
              ),
              Text(
                '${data.report.rangeStartDate} to ${data.report.todayLocalDate}',
                style: context.textTheme.labelMedium?.copyWith(
                  color: context.flowColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final fieldWidth = constraints.maxWidth >= 680
                  ? 250.0
                  : constraints.maxWidth;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: fieldWidth,
                    child: DropdownButtonFormField<String?>(
                      initialValue:
                          data.categories.any(
                            (c) => c.id == data.filter.categoryIdFilter,
                          )
                          ? data.filter.categoryIdFilter
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category filter',
                        prefixIcon: Icon(Icons.category_outlined),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'All categories',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...data.categories.map(
                          (cat) => DropdownMenuItem<String?>(
                            value: cat.id,
                            child: Text(
                              cat.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: filterCtrl.setCategory,
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: DropdownButtonFormField<String?>(
                      initialValue: selectedHabitId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Habit filter',
                        prefixIcon: Icon(Icons.checklist_rounded),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'All active habits',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...filteredHabits.map(
                          (habit) => DropdownMenuItem<String?>(
                            value: habit.id,
                            child: Text(
                              !habit.isActive
                                  ? '${habit.name} (Archived)'
                                  : habit.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: filterCtrl.setHabit,
                    ),
                  ),
                  if (hasFilter)
                    TextButton.icon(
                      onPressed: filterCtrl.clearFilters,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                      label: const Text('Clear filters'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KpiOverviewGrid extends StatelessWidget {
  const _KpiOverviewGrid({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final delta = report.trendDeltaPercent;
    final deltaPrefix = delta > 0 ? '+' : '';
    final deltaTone = delta > 0.5
        ? StatusTone.success
        : delta < -0.5
        ? StatusTone.warning
        : StatusTone.neutral;
    final deltaIcon = delta > 0.5
        ? Icons.trending_up_rounded
        : delta < -0.5
        ? Icons.trending_down_rounded
        : Icons.trending_flat_rounded;

    final effectiveScheduled =
        (report.periodScheduledOpportunities - report.periodSkippedCount).clamp(
          0,
          report.periodScheduledOpportunities,
        );

    final cards = [
      _KpiMetricCard(
        title: '${report.period.label} Completion Rate',
        value: '${report.selectedPeriodRatePercent.toStringAsFixed(1)}%',
        subtitle:
            '${report.periodCompletedCount} of $effectiveScheduled effective scheduled',
        badge: StatusBadge(
          label:
              '$deltaPrefix${delta.toStringAsFixed(1)}% vs prior ${report.period.days}d',
          icon: deltaIcon,
          tone: deltaTone,
        ),
      ),
      _KpiMetricCard(
        title: 'Best Active Streak',
        value: '${report.topCurrentStreak}',
        subtitle: 'Longest record: ${report.bestStreakOverall} periods',
        badge: const StatusBadge(
          label: 'Schedule-aware',
          icon: Icons.local_fire_department_rounded,
          tone: StatusTone.brand,
        ),
      ),
      _KpiMetricCard(
        title: 'Period Completions',
        value: '${report.totalCompletionsInPeriod}',
        subtitle: report.periodSkippedCount > 0
            ? '${report.periodSkippedCount} skipped day(s) excluded'
            : '${report.activeHabitsCount} habit(s) tracked',
        badge: const StatusBadge(
          label: 'Local SQLite',
          icon: Icons.check_circle_outline_rounded,
          tone: StatusTone.info,
        ),
      ),
      _KpiMetricCard(
        title: 'Today’s Completion',
        value: '${report.dailyRatePercent.toStringAsFixed(0)}%',
        subtitle:
            'Month-to-date: ${report.monthlyRatePercent.toStringAsFixed(1)}%',
        badge: StatusBadge(
          label: 'Year: ${report.yearlyRatePercent.toStringAsFixed(0)}%',
          icon: Icons.calendar_today_outlined,
          tone: StatusTone.neutral,
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 980
            ? 4
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        if (columns == 1) {
          return Column(
            children: cards
                .map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: c,
                  ),
                )
                .toList(growable: false),
          );
        }

        const spacing = AppSpacing.sm;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map((c) => SizedBox(width: itemWidth, child: c))
              .toList(growable: false),
        );
      },
    );
  }
}

class _KpiMetricCard extends StatelessWidget {
  const _KpiMetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.badge,
  });

  final String title;
  final String value;
  final String subtitle;
  final StatusBadge badge;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(value, style: context.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            subtitle,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          badge,
        ],
      ),
    );
  }
}

class _TimeframeRatesCard extends StatelessWidget {
  const _TimeframeRatesCard({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final items = [
      ('Daily (Today)', report.dailyRatePercent),
      ('Weekly (Current Week)', report.weeklyRatePercent),
      ('Monthly (Month-to-Date)', report.monthlyRatePercent),
      ('Yearly (365 Days)', report.yearlyRatePercent),
    ];

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rolling Timeframe Summary',
            style: context.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 720
                  ? 4
                  : constraints.maxWidth >= 420
                  ? 2
                  : 1;
              const spacing = AppSpacing.sm;
              final width =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: items
                    .map((item) {
                      final rate = item.$2.clamp(0.0, 100.0);
                      return SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    item.$1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.textTheme.labelMedium
                                        ?.copyWith(color: colors.textSecondary),
                                  ),
                                ),
                                Text(
                                  '${rate.toStringAsFixed(1)}%',
                                  style: context.textTheme.labelLarge,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xxs + 2),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                              child: LinearProgressIndicator(
                                value: rate / 100.0,
                                minHeight: 8,
                                backgroundColor: colors.surfaceMuted,
                                color: colors.brandAccent,
                              ),
                            ),
                          ],
                        ),
                      );
                    })
                    .toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CompletionTrendChartCard extends StatelessWidget {
  const _CompletionTrendChartCard({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final points = report.seriesPoints;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Completion Rate Trend (${report.period.fullLabel})',
                      style: context.textTheme.titleMedium,
                    ),
                    Text(
                      'Percentage of scheduled opportunities completed per bucket',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label:
                    '${report.selectedPeriodRatePercent.toStringAsFixed(1)}%',
                icon: Icons.show_chart_rounded,
                tone: StatusTone.brand,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (points.isEmpty)
            const EmptyStateView(
              icon: Icons.show_chart_rounded,
              title: 'No trend data available',
              description: 'Create or select an active habit to chart completion progress.',
            )
          else ...[
            SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: 100,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: colors.borderSubtle, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      left: BorderSide(color: colors.borderSubtle),
                      bottom: BorderSide(color: colors.borderSubtle),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 40,
                        interval: 25,
                        getTitlesWidget: (value, _) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            '${value.toInt()}%',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: points.length > 8
                            ? (points.length / 6).ceilToDouble()
                            : 1,
                        getTitlesWidget: (value, _) {
                          final idx = value.round();
                          if (idx < 0 || idx >= points.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              points[idx].label,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => colors.surface,
                      getTooltipItems: (touchedSpots) => touchedSpots
                          .map((spot) {
                            final pt = points[spot.x.round()];
                            return LineTooltipItem(
                              '${pt.label}\n${pt.ratePercent.toStringAsFixed(1)}% (${pt.completedCount}/${pt.scheduledCount})',
                              context.textTheme.labelMedium?.copyWith(
                                    color: colors.textPrimary,
                                  ) ??
                                  TextStyle(color: colors.textPrimary),
                            );
                          })
                          .toList(growable: false),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].ratePercent),
                      ],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: colors.brandAccent,
                      barWidth: 3,
                      dotData: FlDotData(show: points.length <= 14),
                      belowBarData: BarAreaData(
                        show: true,
                        color: colors.brandAccent.withValues(alpha: 0.14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Period summary: ${report.periodCompletedCount} completed out of '
              '${(report.periodScheduledOpportunities - report.periodSkippedCount).clamp(0, report.periodScheduledOpportunities)} effective scheduled opportunities.',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryBreakdownChartCard extends StatelessWidget {
  const _CategoryBreakdownChartCard({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final cats = report.categoryBreakdown;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Category Breakdown', style: context.textTheme.titleMedium),
          Text(
            'Completion rate across scheduled categories',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (cats.isEmpty)
            const EmptyStateView(
              icon: Icons.bar_chart_rounded,
              title: 'No category breakdown yet',
              description: 'Scheduled habits in this period will populate category performance bars.',
            )
          else ...[
            SizedBox(
              height: 190,
              child: BarChart(
                BarChartData(
                  minY: 0,
                  maxY: 100,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: colors.borderSubtle, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      left: BorderSide(color: colors.borderSubtle),
                      bottom: BorderSide(color: colors.borderSubtle),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 38,
                        interval: 25,
                        getTitlesWidget: (value, _) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            '${value.toInt()}%',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (value, _) {
                          final idx = value.round();
                          if (idx < 0 || idx >= cats.length) {
                            return const SizedBox.shrink();
                          }
                          final name = cats[idx].categoryName;
                          final shortName = name.length > 8
                              ? '${name.substring(0, 7)}…'
                              : name;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              shortName,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => colors.surface,
                      getTooltipItem: (group, _, rod, _) {
                        final stat = cats[group.x];
                        return BarTooltipItem(
                          '${stat.categoryName}\n${stat.ratePercent.toStringAsFixed(1)}% (${stat.completedCount}/${stat.scheduledCount})',
                          context.textTheme.labelMedium?.copyWith(
                                color: colors.textPrimary,
                              ) ??
                              TextStyle(color: colors.textPrimary),
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < cats.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: cats[i].ratePercent,
                            width: 18,
                            color: HabitVisualTokens.colorFor(
                              cats[i].colorArgb,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ...cats.map(
              (c) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: HabitVisualTokens.colorFor(c.colorArgb),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        c.categoryName,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      '${c.ratePercent.toStringAsFixed(1)}% (${c.completedCount}/${c.scheduledCount})',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _YearlyHeatmapCard extends StatelessWidget {
  const _YearlyHeatmapCard({required this.report});

  final AnalyticsReport report;

  Color _cellColor(HabitFlowColors colors, HeatmapCell cell) {
    if (cell.isFuture || cell.scheduledCount == 0) {
      return colors.surfaceMuted;
    }
    if (cell.intensity <= 0) {
      return colors.borderSubtle;
    }
    if (cell.intensity < 0.4) {
      return colors.brandAccent.withValues(alpha: 0.30);
    }
    if (cell.intensity < 0.75) {
      return colors.brandAccent.withValues(alpha: 0.62);
    }
    return colors.brandAccent;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final cells = report.heatmapCells;
    final weeks = <List<HeatmapCell>>[];
    for (var i = 0; i < cells.length; i += 7) {
      final end = (i + 7 > cells.length) ? cells.length : i + 7;
      weeks.add(cells.sublist(i, end));
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '52-Week Consistency Heatmap',
                    style: context.textTheme.titleMedium,
                  ),
                  Text(
                    'Daily completion intensity aligned to your week start setting',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Less',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 4),
                  for (final swatch in [
                    colors.surfaceMuted,
                    colors.borderSubtle,
                    colors.brandAccent.withValues(alpha: 0.30),
                    colors.brandAccent.withValues(alpha: 0.62),
                    colors.brandAccent,
                  ])
                    Container(
                      width: 11,
                      height: 11,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: swatch,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  const SizedBox(width: 4),
                  Text(
                    'More',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: weeks
                  .map(
                    (week) => Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Column(
                        children: week
                            .map((cell) {
                              final label = cell.isFuture
                                  ? '${cell.localDate}: Future'
                                  : '${cell.localDate}: ${cell.completedCount}/${cell.scheduledCount} completed';
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Tooltip(
                                  message: label,
                                  child: Semantics(
                                    label: label,
                                    child: Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: _cellColor(colors, cell),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            })
                            .toList(growable: false),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ],
      ),
    );
  }
}

class _HabitRankingCard extends StatelessWidget {
  const _HabitRankingCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tone,
    required this.stats,
    required this.emptyTitle,
    required this.emptyDescription,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final StatusTone tone;
  final List<HabitPerformanceStat> stats;
  final String emptyTitle;
  final String emptyDescription;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.textTheme.titleMedium),
                    Text(
                      subtitle,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              StatusBadge(label: '${stats.length}', icon: icon, tone: tone),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (stats.isEmpty)
            EmptyStateView(
              icon: icon,
              title: emptyTitle,
              description: emptyDescription,
            )
          else
            ...stats.map((stat) {
              final accent = HabitVisualTokens.colorFor(stat.habit.color);
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: colors.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        HabitVisualTokens.iconFor(stat.habit.icon),
                        size: 20,
                        color: accent,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stat.habit.name,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.titleSmall,
                            ),
                            Text(
                              '${stat.completedCount}/${stat.scheduledOpportunities} done • Streak ${stat.currentStreak} (Best ${stat.bestStreak})',
                              style: context.textTheme.bodySmall?.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      StatusBadge(
                        label: '${stat.successRatePercent.toStringAsFixed(1)}%',
                        icon: icon,
                        tone: tone,
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _HabitPerformanceBreakdownCard extends StatelessWidget {
  const _HabitPerformanceBreakdownCard({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Per-Habit Success Rate & Averages',
            style: context.textTheme.titleMedium,
          ),
          Text(
            'Includes average logged counts, durations, measurements, limits, and lifetime completions',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (report.habitStats.isEmpty)
            const EmptyStateView(
              icon: Icons.insights_outlined,
              title: 'No habit stats to display',
              description: 'Create active habits or adjust your category/habit filters to see detailed metrics.',
            )
          else
            ...report.habitStats.map((stat) {
              final accent = HabitVisualTokens.colorFor(stat.habit.color);
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(color: colors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            HabitVisualTokens.iconFor(stat.habit.icon),
                            color: accent,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              !stat.habit.isActive
                                  ? '${stat.habit.name} (Archived)'
                                  : stat.habit.name,
                              style: context.textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            '${stat.successRatePercent.toStringAsFixed(1)}%',
                            style: context.textTheme.titleSmall?.copyWith(
                              color: colors.brandAccent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadii.pill),
                        child: LinearProgressIndicator(
                          value: (stat.successRatePercent / 100).clamp(
                            0.0,
                            1.0,
                          ),
                          minHeight: 6,
                          backgroundColor: colors.surfaceMuted,
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xxs,
                        children: [
                          Text(
                            'Completed: ${stat.completedCount}/${stat.scheduledOpportunities}',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          Text(
                            'Skipped: ${stat.skippedCount}',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          Text(
                            'Streak: ${stat.currentStreak} (Best ${stat.bestStreak})',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          Text(
                            stat.averageLabel,
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          Text(
                            'Lifetime: ${stat.totalCompletionsLifetime}',
                            style: context.textTheme.bodySmall?.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _MethodologyCard extends StatelessWidget {
  const _MethodologyCard({required this.archivedExcludedNotice});

  final bool archivedExcludedNotice;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return AppCard(
      backgroundColor: colors.surfaceMuted,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.calculate_outlined, color: colors.brandAccent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'How completion percentages are calculated',
                  style: context.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  AnalyticsReport.formulaExplanation,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                if (archivedExcludedNotice) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Note: Archived habits exist in your library and are currently excluded from active aggregate metrics. Select an archived habit in the Habit filter above to inspect its individual history.',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
