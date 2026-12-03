import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/habits/domain/entities/habit_entity.dart';
import '../../theme/app_colors.dart';

const _kDashIconMap = <String, String>{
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

/// A compact, responsive card layout for a single habit on mobile and tablet.
class HabitMobileCard extends StatelessWidget {
  const HabitMobileCard({
    super.key,
    required this.habit,
    required this.isCompleted,
    this.isSkipped = false,
    required this.index,
    required this.onToggle,
    this.onSkip,
    this.onEdit,
  });

  final HabitEntity habit;
  final bool isCompleted;
  final bool isSkipped;
  final int index;
  final VoidCallback onToggle;
  final VoidCallback? onSkip;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final color = Color(habit.color);
    final emoji = _kDashIconMap[habit.icon] ?? '✅';

    final statusColor = isCompleted
        ? c.completion
        : isSkipped
            ? c.skipped
            : c.pending;
    final statusIcon = isCompleted
        ? Icons.check_circle_rounded
        : isSkipped
            ? Icons.skip_next_rounded
            : Icons.schedule_rounded;
    final statusLabel = isCompleted
        ? 'Completed'
        : isSkipped
            ? 'Skipped'
            : 'Pending';

    Widget card = InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isCompleted
                ? c.completion.withValues(alpha: 0.4)
                : isSkipped
                    ? c.skipped.withValues(alpha: 0.3)
                    : c.border,
          ),
          boxShadow: [
            BoxShadow(
              color: c.cardShadow,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(emoji, style: const TextStyle(fontSize: 20)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    habit.name,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isCompleted || isSkipped
                          ? c.textSecondary
                          : c.textPrimary,
                      decoration:
                          isCompleted ? TextDecoration.lineThrough : null,
                      decorationColor: c.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          habit.frequency,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                      if (habit.targetCount > 1)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.subtleFill,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Target: ${habit.targetCount}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 12, color: statusColor),
                            const SizedBox(width: 4),
                            Text(
                              statusLabel,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (onSkip != null && !isCompleted)
              Semantics(
                button: true,
                label: isSkipped
                    ? 'Unskip ${habit.name} for today'
                    : 'Skip ${habit.name} for today',
                child: IconButton(
                  tooltip: isSkipped ? 'Unskip' : 'Skip today',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: onSkip,
                  icon: Icon(
                    isSkipped
                        ? Icons.undo_rounded
                        : Icons.skip_next_rounded,
                    size: 18,
                    color: c.skipped,
                  ),
                ),
              ),
            Semantics(
              button: true,
              checked: isCompleted,
              label:
                  '${isCompleted ? "Undo completion for" : "Complete"} ${habit.name}',
              child: InkWell(
                onTap: onToggle,
                borderRadius: BorderRadius.circular(24),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isCompleted ? c.completion : Colors.transparent,
                        border: Border.all(
                          color: isCompleted
                              ? Colors.transparent
                              : c.textMuted.withValues(alpha: 0.45),
                          width: 1.6,
                        ),
                      ),
                      child: isCompleted
                          ? const Icon(Icons.check_rounded,
                              size: 18, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!reduceMotion) {
      card = card
          .animate()
          .fadeIn(duration: 300.ms, delay: (index * 50).ms)
          .slideX(
            begin: 0.04,
            end: 0,
            duration: 300.ms,
            delay: (index * 50).ms,
            curve: Curves.easeOutCubic,
          );
    }
    return card;
  }
}
