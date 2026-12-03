import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../core/providers/habits_provider.dart';
import '../features/analytics/domain/habit_analytics.dart';
import '../features/habits/domain/entities/habit_entity.dart';
import '../features/habits/presentation/screens/habit_detail_screen.dart';
import '../theme/app_colors.dart';

/// Progress, Calendar Heatmap, and Ranked Consistency screen (Master Plan Screens 8–10).
class ProgressAnalyticsScreen extends StatefulWidget {
  const ProgressAnalyticsScreen({super.key});

  @override
  State<ProgressAnalyticsScreen> createState() =>
      _ProgressAnalyticsScreenState();
}

class _ProgressAnalyticsScreenState extends State<ProgressAnalyticsScreen> {
  late int _year;
  late int _month;
  DateTime? _selectedDate;

  static const _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
      _selectedDate = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0E1A),
        elevation: 0,
        title: Text(
          'Progress & Calendar',
          style: GoogleFonts.plusJakartaSans(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Consumer<HabitsProvider>(
        builder: (context, provider, _) {
          final habits = provider.habits.toList();
          final allLogs = provider.allLogs;
          final summary = provider.analytics;
          final heatmap = HabitAnalytics.monthHeatmap(
            habits: habits,
            logs: allLogs,
            year: _year,
            month: _month,
          );

          final monthCompleted =
              heatmap.fold<int>(0, (sum, d) => sum + d.completedCount);
          final monthEligible =
              heatmap.fold<int>(0, (sum, d) => sum + d.eligibleCount);
          final monthRate =
              monthEligible == 0 ? 0.0 : (monthCompleted / monthEligible) * 100.0;

          final selectedDayStatus = _selectedDate == null
              ? null
              : heatmap.cast<HeatmapDayStatus?>().firstWhere(
                    (d) =>
                        d!.date.year == _selectedDate!.year &&
                        d.date.month == _selectedDate!.month &&
                        d.date.day == _selectedDate!.day,
                    orElse: () => null,
                  );

          // Rank habits by 28-day consistency
          final rankedHabits = habits
              .map((h) => (
                    habit: h,
                    stats: HabitAnalytics.habitStats(habit: h, logs: allLogs),
                  ))
              .toList()
            ..sort((a, b) => b.stats.consistency28Days
                .compareTo(a.stats.consistency28Days));

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // ── Weekly / 28-Day Summary Row ─────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: _summaryTile(
                      '7-Day Rate',
                      '${summary.weeklyRate.toInt()}%',
                      const Color(0xFF22C55E),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _summaryTile(
                      'Month Rate',
                      '${monthRate.toInt()}%',
                      const Color(0xFF6366F1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _summaryTile(
                      'Best Streak',
                      '${summary.bestStreak}d',
                      const Color(0xFFF59E0B),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // ── Monthly Calendar Heatmap Card ───────────────────────────────
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          onPressed: () => _shiftMonth(-1),
                          icon: const Icon(Icons.chevron_left_rounded,
                              color: Colors.white),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                '${_monthNames[_month - 1]} $_year',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                monthEligible == 0
                                    ? 'No scheduled occurrences'
                                    : '$monthCompleted / $monthEligible occurrences done',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => _shiftMonth(1),
                          icon: const Icon(Icons.chevron_right_rounded,
                              color: Colors.white),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: const ['M', 'T', 'W', 'T', 'F', 'S', 'S']
                          .map((d) => SizedBox(
                                width: 32,
                                child: Text(
                                  d,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                    _buildCalendarGrid(heatmap),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        _legendDot(const Color(0xFF22C55E), '100% Done'),
                        _legendDot(const Color(0xFF6366F1), 'Partial'),
                        _legendDot(const Color(0xFFEF4444).withValues(alpha: 0.45),
                            'Missed'),
                        _legendDot(const Color(0xFF1E293B), 'Inactive/Future'),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Selected Day Drill-Down ─────────────────────────────────────
              if (selectedDayStatus != null) ...[
                const SizedBox(height: 16),
                _DayDetailCard(
                  status: selectedDayStatus,
                  habits: habits,
                  onHabitTap: (h) => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChangeNotifierProvider.value(
                        value: provider,
                        child: HabitDetailScreen(habitId: h.id),
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // ── Habit Consistency Rankings ──────────────────────────────────
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Habit Consistency Rankings (28d)',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (rankedHabits.isEmpty)
                      Text(
                        'Add habits to see consistency rankings.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      )
                    else
                      ...rankedHabits.map((entry) {
                        final h = entry.habit;
                        final st = entry.stats;
                        final color = Color(h.color);
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ChangeNotifierProvider.value(
                                value: provider,
                                child: HabitDetailScreen(habitId: h.id),
                              ),
                            ),
                          ),
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: color.withValues(alpha: 0.16),
                            child: Text(
                              h.name.isNotEmpty ? h.name[0].toUpperCase() : 'H',
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          title: Text(
                            h.name,
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            'Streak: ${st.currentStreak}d • Best: ${st.bestStreak}d',
                            style: GoogleFonts.plusJakartaSans(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                          trailing: Text(
                            '${st.consistency28Days.toInt()}%',
                            style: GoogleFonts.plusJakartaSans(
                              color: color,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        );
                      }),
                  ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCalendarGrid(List<HeatmapDayStatus> days) {
    final firstWeekdayOffset = DateTime(_year, _month, 1).weekday - 1;
    final totalCells = firstWeekdayOffset + days.length;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemBuilder: (_, idx) {
        if (idx < firstWeekdayOffset) return const SizedBox.shrink();
        final dayStatus = days[idx - firstWeekdayOffset];
        final isSelected = _selectedDate != null &&
            _selectedDate!.year == dayStatus.date.year &&
            _selectedDate!.month == dayStatus.date.month &&
            _selectedDate!.day == dayStatus.date.day;

        Color cellColor;
        if (dayStatus.eligibleCount == 0) {
          cellColor = const Color(0xFF1E293B).withValues(alpha: 0.45);
        } else if (dayStatus.completedCount == dayStatus.eligibleCount) {
          cellColor = const Color(0xFF22C55E);
        } else if (dayStatus.completedCount > 0) {
          cellColor = const Color(0xFF6366F1);
        } else {
          cellColor = const Color(0xFFEF4444).withValues(alpha: 0.45);
        }

        return GestureDetector(
          onTap: () => setState(() => _selectedDate = dayStatus.date),
          child: Container(
            decoration: BoxDecoration(
              color: cellColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? Colors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: Center(
              child: Text(
                '${dayStatus.date.day}',
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _summaryTile(String label, String value, Color accent) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF111827),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: GoogleFonts.plusJakartaSans(
                    color: AppColors.textSecondary, fontSize: 11)),
            const SizedBox(height: 6),
            Text(value,
                style: GoogleFonts.plusJakartaSans(
                    color: accent, fontSize: 20, fontWeight: FontWeight.w800)),
          ],
        ),
      );

  Widget _legendDot(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 5),
          Text(label,
              style: GoogleFonts.plusJakartaSans(
                  color: AppColors.textMuted, fontSize: 10)),
        ],
      );
}

class _DayDetailCard extends StatelessWidget {
  const _DayDetailCard({
    required this.status,
    required this.habits,
    required this.onHabitTap,
  });

  final HeatmapDayStatus status;
  final List<HabitEntity> habits;
  final ValueChanged<HabitEntity> onHabitTap;

  @override
  Widget build(BuildContext context) {
    final habitById = {for (final h in habits) h.id: h};
    final d = status.date;
    final dateStr =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Details for $dateStr (${status.completedCount}/${status.eligibleCount})',
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (status.eligibleCount == 0)
            Text(
              'No active habits on this date.',
              style: GoogleFonts.plusJakartaSans(
                  color: AppColors.textMuted, fontSize: 12),
            )
          else ...[
            ...status.completedHabitIds.map((id) {
              final h = habitById[id];
              if (h == null) return const SizedBox.shrink();
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                onTap: () => onHabitTap(h),
                leading: const Icon(Icons.check_circle_rounded,
                    color: Color(0xFF22C55E), size: 18),
                title: Text(h.name,
                    style: GoogleFonts.plusJakartaSans(
                        color: Colors.white, fontSize: 13)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF64748B), size: 16),
              );
            }),
            ...status.missedHabitIds.map((id) {
              final h = habitById[id];
              if (h == null) return const SizedBox.shrink();
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                onTap: () => onHabitTap(h),
                leading: const Icon(Icons.cancel_outlined,
                    color: Color(0xFFEF4444), size: 18),
                title: Text(h.name,
                    style: GoogleFonts.plusJakartaSans(
                        color: AppColors.textSecondary, fontSize: 13)),
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF64748B), size: 16),
              );
            }),
          ],
        ],
        ),
      ),
    );
  }
}
