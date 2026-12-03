import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../../core/providers/habits_provider.dart';
import '../../../../theme/app_colors.dart';
import '../../../analytics/domain/habit_analytics.dart';
import '../../domain/entities/habit_entity.dart';
import 'edit_habit_screen.dart';

const _kDetailIcons = <String, IconData>{
  'check_circle': Icons.check_circle_outline_rounded,
  'fitness': Icons.fitness_center_rounded,
  'book': Icons.menu_book_rounded,
  'water': Icons.water_drop_outlined,
  'bed': Icons.bedtime_outlined,
  'run': Icons.directions_run_rounded,
  'meditate': Icons.self_improvement_rounded,
  'food': Icons.restaurant_outlined,
  'code': Icons.code_rounded,
  'music': Icons.music_note_rounded,
};

/// Habit Details screen (Master Plan Screen 7 / FR07):
/// Shows streak, 28-day consistency grid, completion history, and quick actions.
class HabitDetailScreen extends StatelessWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  @override
  Widget build(BuildContext context) {
    return Consumer<HabitsProvider>(
      builder: (context, provider, _) {
        final idx = provider.habits.indexWhere((h) => h.id == habitId);
        if (idx == -1) {
          return Scaffold(
            backgroundColor: const Color(0xFF0A0E1A),
            appBar: AppBar(backgroundColor: const Color(0xFF0A0E1A)),
            body: Center(
              child: Text(
                'Habit not found',
                style: GoogleFonts.plusJakartaSans(color: AppColors.textMuted),
              ),
            ),
          );
        }

        final habit = provider.habits[idx];
        final color = Color(habit.color);
        final icon =
            _kDetailIcons[habit.icon] ?? Icons.check_circle_outline_rounded;
        final isCompletedToday = provider.isCompletedToday(habit.id);
        final stats = HabitAnalytics.habitStats(
          habit: habit,
          logs: provider.allLogs,
        );
        final habitLogs = provider.allLogs
            .where((l) => !l.isDeleted && l.habitId == habit.id)
            .toList()
          ..sort((a, b) => b.completedAt.compareTo(a.completedAt));

        return Scaffold(
          backgroundColor: const Color(0xFF0A0E1A),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0A0E1A),
            elevation: 0,
            title: Text(
              'Habit Details',
              style: GoogleFonts.plusJakartaSans(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Edit habit',
                icon: const Icon(Icons.edit_outlined, color: Colors.white),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChangeNotifierProvider.value(
                        value: provider,
                        child: EditHabitScreen(habit: habit),
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Delete habit',
                icon: const Icon(Icons.delete_outline_rounded,
                    color: Color(0xFFEF4444)),
                onPressed: () => _confirmDelete(context, provider, habit),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // ── Header Card ─────────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(icon, color: color, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                habit.name,
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                children: [
                                  _chip(habit.frequency, color),
                                  _chip(
                                      'Target: ${habit.targetCount}/period',
                                      const Color(0xFF818CF8)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (habit.description != null &&
                        habit.description!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        habit.description!,
                        style: GoogleFonts.plusJakartaSans(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            provider.toggleTodayCompletion(habit.id),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isCompletedToday
                              ? color.withValues(alpha: 0.2)
                              : color,
                          foregroundColor:
                              isCompletedToday ? color : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                                color: color.withValues(alpha: 0.5)),
                          ),
                        ),
                        icon: Icon(isCompletedToday
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded),
                        label: Text(
                          isCompletedToday
                              ? 'Completed Today (Tap to Undo)'
                              : 'Mark Completed Today',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ── Metrics Grid ────────────────────────────────────────────────
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount:
                    MediaQuery.of(context).size.width > 700 ? 4 : 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.7,
                children: [
                  _metricBox('Current Streak', '${stats.currentStreak}d', '🔥'),
                  _metricBox('Best Streak', '${stats.bestStreak}d', '🏆'),
                  _metricBox('28d Consistency',
                      '${stats.consistency28Days.toInt()}%', '📈'),
                  _metricBox(
                      'Total Done', '${stats.totalCompletions}', '✅'),
                ],
              ),

              const SizedBox(height: 18),

              // ── Last 28 Days Grid ───────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Last 28 Days',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Last28Grid(
                      habit: habit,
                      completedDates: stats.completedDates,
                      accentColor: color,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ── Recent Logs ─────────────────────────────────────────────────
              Ink(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Completion History (${habitLogs.length})',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (habitLogs.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'No completions logged yet.',
                          style: GoogleFonts.plusJakartaSans(
                            color: AppColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      ...habitLogs.take(15).map((log) {
                        final local = log.completedAt.toLocal();
                        final dateStr =
                            '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} '
                            '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.check_circle_rounded,
                              color: color, size: 18),
                          title: Text(
                            dateStr,
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: log.note != null && log.note!.isNotEmpty
                              ? Text(
                                  log.note!,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                  ),
                                )
                              : null,
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _metricBox(String label, String value, String emoji) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF111827),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );

  Future<void> _confirmDelete(
    BuildContext context,
    HabitsProvider provider,
    HabitEntity habit,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Delete "${habit.name}"?',
            style: GoogleFonts.plusJakartaSans(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text(
          'This removes the habit and syncs the deletion to your account.',
          style: GoogleFonts.plusJakartaSans(color: const Color(0xFF94A3B8)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete',
                style: TextStyle(
                    color: Color(0xFFEF4444), fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await provider.deleteHabit(habit.id);
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

class _Last28Grid extends StatelessWidget {
  const _Last28Grid({
    required this.habit,
    required this.completedDates,
    required this.accentColor,
  });

  final HabitEntity habit;
  final Set<DateTime> completedDates;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final createdLocal = habit.createdAt.toLocal();
    final createdDay =
        DateTime(createdLocal.year, createdLocal.month, createdLocal.day);

    final days = List.generate(28, (i) {
      return today.subtract(Duration(days: 27 - i));
    });

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: days.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemBuilder: (_, idx) {
        final day = days[idx];
        final isEligible = !day.isBefore(createdDay);
        final isDone = completedDates.contains(day);
        final bg = !isEligible
            ? Colors.white.withValues(alpha: 0.04)
            : isDone
                ? accentColor
                : const Color(0xFF1E293B);

        return Tooltip(
          message:
              '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}: ${!isEligible ? "Not started" : (isDone ? "Completed" : "Missed")}',
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: day == today
                    ? Colors.white.withValues(alpha: 0.6)
                    : AppColors.glassBorder,
              ),
            ),
            child: Center(
              child: Text(
                '${day.day}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: !isEligible
                      ? AppColors.textMuted.withValues(alpha: 0.4)
                      : isDone
                          ? Colors.white
                          : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
