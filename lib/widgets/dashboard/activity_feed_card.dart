import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/habits/domain/entities/habit_entity.dart';
import '../../theme/app_colors.dart';

const _kActivityIconMap = <String, String>{
  'check_circle': '✅',
  'fitness': '🏋️',
  'book': '📚',
  'water': '💧',
  'bed': '😴',
  'run': '🏃',
  'meditate': '🧘',
  'food': '🍎',
  'code': '💻',
  'music': '🎵',
};

/// Today's habit activity summary — shows real completion, skip, and pending statuses.
class ActivityFeedCard extends StatelessWidget {
  const ActivityFeedCard({
    super.key,
    required this.habits,
    required this.completedIds,
    this.skippedIds = const {},
    required this.completionPercent,
    this.onHabitTap,
  });

  final List<HabitEntity> habits;
  final Set<String> completedIds;
  final Set<String> skippedIds;
  final double completionPercent;
  final ValueChanged<HabitEntity>? onHabitTap;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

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
          Text(
            'Recent Activity',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
              letterSpacing: -0.2,
            ),
          ),

          const SizedBox(height: 14),

          if (habits.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No habits yet. Use Quick Add to start tracking.',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textMuted,
                  fontSize: 13,
                ),
              ),
            )
          else
            ...habits.take(5).map((habit) {
              final isCompleted = completedIds.contains(habit.id);
              final isSkipped =
                  !isCompleted && skippedIds.contains(habit.id);
              return _ActivityTile(
                habit: habit,
                isCompleted: isCompleted,
                isSkipped: isSkipped,
                onTap: onHabitTap != null ? () => onHabitTap!(habit) : null,
              );
            }),

          const SizedBox(height: 12),

          // ── Consistency bar ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.subtleFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        "Today's Habit Progress",
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${completionPercent.toInt()}%',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.completion,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (completionPercent / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: c.border,
                    valueColor: AlwaysStoppedAnimation(
                      completionPercent >= 100 ? c.completion : c.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!reduceMotion) {
      card = card.animate().fadeIn(duration: 450.ms, delay: 420.ms);
    }
    return card;
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.habit,
    required this.isCompleted,
    required this.isSkipped,
    this.onTap,
  });

  final HabitEntity habit;
  final bool isCompleted;
  final bool isSkipped;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final color = isCompleted
        ? c.completion
        : isSkipped
            ? c.skipped
            : c.pending;
    final statusIcon = isCompleted
        ? Icons.check_circle_rounded
        : isSkipped
            ? Icons.skip_next_rounded
            : Icons.schedule_rounded;
    final statusText = isCompleted
        ? 'Done'
        : isSkipped
            ? 'Skipped'
            : 'Pending';
    final emoji = _kActivityIconMap[habit.icon] ?? '✅';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: Center(
                child: Text(emoji, style: const TextStyle(fontSize: 17)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    habit.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                  Text(
                    habit.frequency,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcon, size: 12, color: color),
                  const SizedBox(width: 4),
                  Text(
                    statusText,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
