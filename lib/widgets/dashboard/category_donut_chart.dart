import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/analytics/domain/habit_analytics.dart';
import '../../theme/app_colors.dart';

/// Donut chart showing active habits grouped by category/icon (FR07).
class CategoryDonutChart extends StatefulWidget {
  const CategoryDonutChart({
    super.key,
    required this.items,
    required this.totalCompletions,
    this.onEmptyAction,
  });

  final List<HabitBreakdownItem> items;
  final int totalCompletions;
  final VoidCallback? onEmptyAction;

  @override
  State<CategoryDonutChart> createState() => _CategoryDonutChartState();
}

class _CategoryDonutChartState extends State<CategoryDonutChart> {
  int _touchedIndex = -1;
  bool _showSummary = false;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final categories = widget.items.take(5).toList();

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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'By Category',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      '${categories.length} ${categories.length == 1 ? 'group' : 'groups'}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (categories.isNotEmpty)
                Semantics(
                  button: true,
                  label: _showSummary
                      ? 'Show category donut chart'
                      : 'Show category table summary',
                  child: IconButton(
                    tooltip: _showSummary ? 'Show chart' : 'Show table summary',
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () =>
                        setState(() => _showSummary = !_showSummary),
                    icon: Icon(
                      _showSummary
                          ? Icons.pie_chart_outline_rounded
                          : Icons.table_rows_outlined,
                      size: 18,
                      color: c.textSecondary,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          if (categories.isEmpty)
            SizedBox(
              height: 196,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'No habit categories yet.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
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
                          'Create Habit',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else if (_showSummary)
            Column(
              children: categories
                  .map((cat) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: Color(cat.colorValue),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${cat.label} (${cat.count} ${cat.count == 1 ? 'habit' : 'habits'})',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${cat.percent.toInt()}%',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.completion,
                              ),
                            ),
                          ],
                        ),
                      ))
                  .toList(),
            )
          else ...[
            // ── Donut chart ─────────────────────────────────────────────────
            SizedBox(
              height: 152,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      pieTouchData: PieTouchData(
                        touchCallback: (evt, resp) {
                          setState(() {
                            _touchedIndex =
                                resp?.touchedSection?.touchedSectionIndex ?? -1;
                          });
                        },
                      ),
                      centerSpaceRadius: 48,
                      sectionsSpace: 3,
                      sections: List.generate(categories.length, (i) {
                        final cat = categories[i];
                        final color = Color(cat.colorValue);
                        final isTouched = i == _touchedIndex;
                        return PieChartSectionData(
                          value: cat.percent,
                          color: color,
                          radius: isTouched ? 48 : 40,
                          title: '',
                          badgeWidget: isTouched
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: color,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${cat.percent.toInt()}%',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                              : null,
                          badgePositionPercentageOffset: 1.15,
                        );
                      }),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${widget.totalCompletions}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: c.completion,
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        'Logs',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ── Legend ──────────────────────────────────────────────────────
            ...List.generate(categories.length, (i) {
              final cat = categories[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Color(cat.colorValue),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cat.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      '${cat.percent.toInt()}%',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );

    if (!reduceMotion) {
      card = card.animate().fadeIn(duration: 450.ms, delay: 250.ms);
    }
    return card;
  }
}
