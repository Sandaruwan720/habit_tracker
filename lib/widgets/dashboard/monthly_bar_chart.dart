import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/analytics/domain/habit_analytics.dart';
import '../../theme/app_colors.dart';

/// Bar chart showing real monthly habit completion rate across the current year (FR06 / FR07).
class MonthlyBarChart extends StatefulWidget {
  const MonthlyBarChart({
    super.key,
    required this.points,
    required this.currentMonthRate,
    required this.delta,
    this.onEmptyAction,
    this.onViewCalendar,
  });

  final List<PeriodRatePoint> points;
  final double currentMonthRate;
  final double delta;
  final VoidCallback? onEmptyAction;
  final VoidCallback? onViewCalendar;

  @override
  State<MonthlyBarChart> createState() => _MonthlyBarChartState();
}

class _MonthlyBarChartState extends State<MonthlyBarChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;
  int _touchedIndex = -1;
  bool _showTableSummary = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final points = widget.points;
    final hasData = points.any((p) => p.eligibleCount > 0);
    final isPositive = widget.delta >= 0;
    final deltaColor = isPositive ? c.completion : c.pending;

    Widget card = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.cardShadow,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Monthly Overview',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        hasData ? '${widget.currentMonthRate.toInt()}%' : '—',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: c.completion,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (hasData)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: deltaColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isPositive
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                size: 10,
                                color: deltaColor,
                              ),
                              Text(
                                ' ${widget.delta.abs().toStringAsFixed(1)} pts',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: deltaColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasData)
                    Semantics(
                      button: true,
                      label: _showTableSummary
                          ? 'Show monthly bar chart'
                          : 'Show monthly table summary',
                      child: IconButton(
                        tooltip: _showTableSummary
                            ? 'Show chart'
                            : 'Show table summary',
                        constraints:
                            const BoxConstraints(minWidth: 48, minHeight: 48),
                        onPressed: () => setState(
                            () => _showTableSummary = !_showTableSummary),
                        icon: Icon(
                          _showTableSummary
                              ? Icons.bar_chart_rounded
                              : Icons.table_rows_outlined,
                          size: 18,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  if (widget.onViewCalendar != null)
                    TextButton(
                      onPressed: widget.onViewCalendar,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(
                        'Calendar',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.accent,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ── Bar chart, table summary, or empty state ──────────────────────
          SizedBox(
            height: 172,
            child: !hasData
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Complete habits in ${DateTime.now().year} to populate monthly trends.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: c.textMuted,
                          ),
                        ),
                        if (widget.onEmptyAction != null) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: widget.onEmptyAction,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: c.completion,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: Text(
                              'Add Habit',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : _showTableSummary
                    ? _MonthlyTextSummary(points: points)
                    : AnimatedBuilder(
                        animation: _anim,
                        builder: (_, _) {
                          final factor = reduceMotion ? 1.0 : _anim.value;
                          return BarChart(
                            BarChartData(
                              maxY: 100,
                              minY: 0,
                              barTouchData: BarTouchData(
                                touchCallback: (evt, resp) {
                                  setState(() {
                                    _touchedIndex = resp?.spot == null
                                        ? -1
                                        : resp!.spot!.touchedBarGroupIndex;
                                  });
                                },
                                touchTooltipData: BarTouchTooltipData(
                                  getTooltipColor: (_) => c.surfaceElevated,
                                  tooltipRoundedRadius: 8,
                                  getTooltipItem: (group, _, rod, _) {
                                    final idx = group.x;
                                    final pt =
                                        (idx >= 0 && idx < points.length)
                                            ? points[idx]
                                            : null;
                                    final label = pt != null ? pt.label : '';
                                    return BarTooltipItem(
                                      '$label: ${rod.toY.toInt()}%',
                                      GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: c.completion,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                horizontalInterval: 25,
                                getDrawingHorizontalLine: (_) => FlLine(
                                  color: c.border,
                                  strokeWidth: 1,
                                  dashArray: [4, 4],
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 24,
                                    getTitlesWidget: (v, _) {
                                      final idx = v.toInt();
                                      if (idx < 0 || idx >= points.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Text(
                                        points[idx].label,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 9,
                                          color: c.textMuted,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                leftTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                              ),
                              barGroups: List.generate(points.length, (i) {
                                final isTouched = i == _touchedIndex;
                                return BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: points[i].rate * factor,
                                      width: 12,
                                      borderRadius: BorderRadius.circular(5),
                                      gradient: LinearGradient(
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                        colors: isTouched
                                            ? [
                                                c.completion,
                                                c.completion,
                                              ]
                                            : [
                                                c.completion
                                                    .withValues(alpha: 0.55),
                                                c.completion,
                                              ],
                                      ),
                                      backDrawRodData:
                                          BackgroundBarChartRodData(
                                        show: true,
                                        toY: 100,
                                        color: c.subtleFill,
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );

    if (!reduceMotion) {
      card = card.animate().fadeIn(duration: 450.ms, delay: 300.ms);
    }
    return card;
  }
}

class _MonthlyTextSummary extends StatelessWidget {
  const _MonthlyTextSummary({required this.points});
  final List<PeriodRatePoint> points;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final activeMonths =
        points.where((p) => p.eligibleCount > 0).toList();
    if (activeMonths.isEmpty) {
      return Center(
        child: Text(
          'No eligible months yet.',
          style: GoogleFonts.plusJakartaSans(fontSize: 12, color: c.textMuted),
        ),
      );
    }
    return ListView.separated(
      itemCount: activeMonths.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
      itemBuilder: (_, idx) {
        final p = activeMonths[idx];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  p.label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${p.completedCount} / ${p.eligibleCount} occurrences',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: c.textSecondary,
                  ),
                ),
              ),
              Text(
                '${p.rate.toInt()}%',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.completion,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
