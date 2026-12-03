import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/analytics/domain/habit_analytics.dart';
import '../../theme/app_colors.dart';

/// Line chart showing real habit completion rate over the trailing 7 days (FR05 / FR07).
class CompletionLineChart extends StatefulWidget {
  const CompletionLineChart({
    super.key,
    required this.points,
    required this.overallRate,
    required this.delta,
    this.onEmptyAction,
    this.onViewReport,
  });

  final List<PeriodRatePoint> points;
  final double overallRate;
  final double delta;
  final VoidCallback? onEmptyAction;
  final VoidCallback? onViewReport;

  @override
  State<CompletionLineChart> createState() => _CompletionLineChartState();
}

class _CompletionLineChartState extends State<CompletionLineChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;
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
    final hasEligible = points.any((p) => p.eligibleCount > 0);
    final spots = List.generate(
      points.length,
      (i) => FlSpot(i.toDouble(), points[i].rate),
    );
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
                    'Weekly Completion',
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
                        hasEligible ? '${widget.overallRate.toInt()}%' : '—',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: c.completion,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if (hasEligible)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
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
                                size: 11,
                                color: deltaColor,
                              ),
                              Text(
                                ' ${widget.delta.abs().toStringAsFixed(1)} pts',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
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
                  if (hasEligible)
                    Semantics(
                      button: true,
                      label: _showTableSummary
                          ? 'Switch to weekly line chart'
                          : 'View accessible weekly table summary',
                      child: IconButton(
                        tooltip: _showTableSummary
                            ? 'Show chart'
                            : 'Show table summary',
                        constraints: const BoxConstraints(
                            minWidth: 48, minHeight: 48),
                        onPressed: () => setState(
                            () => _showTableSummary = !_showTableSummary),
                        icon: Icon(
                          _showTableSummary
                              ? Icons.show_chart_rounded
                              : Icons.table_rows_outlined,
                          size: 18,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  if (widget.onViewReport != null)
                    TextButton(
                      onPressed: widget.onViewReport,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(
                        '7d Report',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.accent,
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: c.subtleFill,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.border),
                      ),
                      child: Text(
                        'Last 7 Days',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ── Chart, Table Summary, or Empty state ──────────────────────────
          SizedBox(
            height: 188,
            child: !hasEligible
                ? _EmptyChartState(
                    message:
                        'No scheduled habit occurrences in the last 7 days.',
                    actionLabel:
                        widget.onEmptyAction != null ? 'Create Habit' : null,
                    onAction: widget.onEmptyAction,
                  )
                : _showTableSummary
                    ? _WeeklyTextSummary(points: points)
                    : AnimatedBuilder(
                        animation: _anim,
                        builder: (_, _) {
                          final factor = reduceMotion ? 1.0 : _anim.value;
                          return LineChart(
                            LineChartData(
                              minY: 0,
                              maxY: 100,
                              clipData: const FlClipData.all(),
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
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 38,
                                    interval: 25,
                                    getTitlesWidget: (v, _) => Text(
                                      '${v.toInt()}%',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 10,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    interval: 1,
                                    reservedSize: 24,
                                    getTitlesWidget: (v, _) {
                                      final idx = v.toInt();
                                      if (idx < 0 || idx >= points.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Text(
                                        points[idx].label,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 10,
                                          color: c.textMuted,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                              ),
                              lineBarsData: [
                                LineChartBarData(
                                  spots: spots
                                      .map((s) => FlSpot(s.x, s.y * factor))
                                      .toList(),
                                  isCurved: true,
                                  curveSmoothness: 0.35,
                                  color: c.completion,
                                  barWidth: 2.5,
                                  isStrokeCapRound: true,
                                  dotData: FlDotData(
                                    show: true,
                                    getDotPainter:
                                        (spot, percent, bar, index) {
                                      if (index != spots.length - 1) {
                                        return FlDotCirclePainter(
                                          radius: 2.5,
                                          color: c.completion,
                                          strokeWidth: 0,
                                          strokeColor: Colors.transparent,
                                        );
                                      }
                                      return FlDotCirclePainter(
                                        radius: 5,
                                        color: c.completion,
                                        strokeWidth: 2,
                                        strokeColor: Colors.white,
                                      );
                                    },
                                  ),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        c.completion.withValues(alpha: 0.25),
                                        c.completion.withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                              lineTouchData: LineTouchData(
                                touchTooltipData: LineTouchTooltipData(
                                  getTooltipColor: (_) => c.surfaceElevated,
                                  tooltipRoundedRadius: 8,
                                  getTooltipItems: (touchedSpots) =>
                                      touchedSpots.map((s) {
                                    final idx = s.x.toInt();
                                    final pt =
                                        (idx >= 0 && idx < points.length)
                                            ? points[idx]
                                            : null;
                                    final detail = pt != null
                                        ? '${pt.completedCount}/${pt.eligibleCount}'
                                        : '';
                                    return LineTooltipItem(
                                      '${s.y.toStringAsFixed(0)}% ($detail)',
                                      GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: c.completion,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );

    if (!reduceMotion) {
      card = card.animate().fadeIn(duration: 450.ms, delay: 180.ms);
    }
    return card;
  }
}

class _WeeklyTextSummary extends StatelessWidget {
  const _WeeklyTextSummary({required this.points});
  final List<PeriodRatePoint> points;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return ListView.separated(
      itemCount: points.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
      itemBuilder: (_, idx) {
        final p = points[idx];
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
                  p.eligibleCount == 0
                      ? 'Unavailable'
                      : '${p.completedCount} of ${p.eligibleCount} habits',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: c.textSecondary,
                  ),
                ),
              ),
              Text(
                p.eligibleCount == 0 ? '—' : '${p.rate.toInt()}%',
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

class _EmptyChartState extends StatelessWidget {
  const _EmptyChartState({
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: c.textMuted,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: c.completion,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(
                actionLabel!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
