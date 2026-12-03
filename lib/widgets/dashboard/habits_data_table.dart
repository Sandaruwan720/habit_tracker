import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/habits/domain/entities/habit_entity.dart';
import '../../theme/app_colors.dart';

const _kDashIconMapTable = <String, String>{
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

/// Professional data table for today's habits — connected to real HabitEntity.
class HabitsDataTable extends StatefulWidget {
  const HabitsDataTable({
    super.key,
    required this.habits,
    required this.completedIds,
    this.skippedIds = const {},
    required this.onToggle,
    this.onSkip,
    this.onEdit,
    this.onTapHabit,
    this.onAddHabit,
    this.emptyMessage = 'No habits yet. Add your first habit!',
  });

  final List<HabitEntity> habits;
  final Set<String> completedIds;
  final Set<String> skippedIds;
  final void Function(String id) onToggle;
  final void Function(String id)? onSkip;
  final void Function(HabitEntity habit)? onEdit;
  final void Function(HabitEntity habit)? onTapHabit;
  final VoidCallback? onAddHabit;
  final String emptyMessage;

  @override
  State<HabitsDataTable> createState() => _HabitsDataTableState();
}

class _HabitsDataTableState extends State<HabitsDataTable> {
  int? _hoveredRow;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    Widget table = Container(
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Today's Habits",
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '${widget.completedIds.length} / ${widget.habits.length} done',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.completion,
                      ),
                    ),
                    if (widget.onAddHabit != null) ...[
                      const SizedBox(width: 10),
                      TextButton.icon(
                        onPressed: widget.onAddHabit,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 44),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          backgroundColor: c.accent.withValues(alpha: 0.14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: Icon(Icons.add_rounded, size: 16, color: c.accent),
                        label: Text(
                          'Add Habit',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ── Column headers ────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: const [
                _HeaderCell(label: 'HABIT', flex: 3),
                _HeaderCell(label: 'SCHEDULE', flex: 2),
                _HeaderCell(label: 'STATUS', flex: 2),
                _HeaderCell(label: 'ACTION', flex: 2),
              ],
            ),
          ),

          Container(height: 1, color: c.border),

          // ── Data rows ─────────────────────────────────────────────────────
          if (widget.habits.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    Text(
                      widget.emptyMessage,
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    if (widget.onAddHabit != null) ...[
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: widget.onAddHabit,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: c.completion,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: Text(
                          'Create Habit',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            ...widget.habits.asMap().entries.map((entry) {
              final idx = entry.key;
              final habit = entry.value;
              final completed = widget.completedIds.contains(habit.id);
              final skipped =
                  !completed && widget.skippedIds.contains(habit.id);
              return _HabitTableRow(
                habit: habit,
                index: idx,
                isCompleted: completed,
                isSkipped: skipped,
                isHovered: _hoveredRow == idx,
                reduceMotion: reduceMotion,
                onHover: (v) => setState(() => _hoveredRow = v ? idx : null),
                onToggle: () => widget.onToggle(habit.id),
                onSkip:
                    widget.onSkip != null ? () => widget.onSkip!(habit.id) : null,
                onEdit: widget.onEdit != null
                    ? () => widget.onEdit!(habit)
                    : null,
                onTap: widget.onTapHabit != null
                    ? () => widget.onTapHabit!(habit)
                    : null,
              );
            }),

          const SizedBox(height: 8),
        ],
      ),
    );

    if (!reduceMotion) {
      table = table.animate().fadeIn(duration: 450.ms, delay: 320.ms);
    }
    return table;
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({required this.label, required this.flex});
  final String label;
  final int flex;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Expanded(
      flex: flex,
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: c.textMuted,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _HabitTableRow extends StatelessWidget {
  const _HabitTableRow({
    required this.habit,
    required this.index,
    required this.isCompleted,
    required this.isSkipped,
    required this.isHovered,
    required this.reduceMotion,
    required this.onHover,
    required this.onToggle,
    this.onSkip,
    this.onEdit,
    this.onTap,
  });

  final HabitEntity habit;
  final int index;
  final bool isCompleted;
  final bool isSkipped;
  final bool isHovered;
  final bool reduceMotion;
  final void Function(bool) onHover;
  final VoidCallback onToggle;
  final VoidCallback? onSkip;
  final VoidCallback? onEdit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final color = Color(habit.color);
    final emoji = _kDashIconMapTable[habit.icon] ?? '✅';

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

    Widget row = MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 150),
          color: isHovered ? c.subtleFill : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                // Habit name + emoji
                Expanded(
                  flex: 3,
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child:
                              Text(emoji, style: const TextStyle(fontSize: 16)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              habit.name,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isCompleted || isSkipped
                                    ? c.textSecondary
                                    : c.textPrimary,
                                decoration: isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                                decorationColor: c.textSecondary,
                              ),
                            ),
                            if (habit.targetCount > 1)
                              Text(
                                'Target: ${habit.targetCount}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: c.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Frequency
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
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
                  ),
                ),

                // Status badge (icon + text)
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 12, color: statusColor),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              statusLabel,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Toggle + skip + edit actions (48dp targets)
                Expanded(
                  flex: 2,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        button: true,
                        checked: isCompleted,
                        label:
                            '${isCompleted ? "Undo" : "Complete"} ${habit.name}',
                        child: InkWell(
                          onTap: onToggle,
                          borderRadius: BorderRadius.circular(24),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Center(
                              child: AnimatedContainer(
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isCompleted
                                      ? c.completion
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: isCompleted
                                        ? Colors.transparent
                                        : c.textMuted.withValues(alpha: 0.45),
                                    width: 1.6,
                                  ),
                                ),
                                child: isCompleted
                                    ? const Icon(Icons.check_rounded,
                                        size: 15, color: Colors.white)
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (onSkip != null && !isCompleted)
                        IconButton(
                          tooltip: isSkipped ? 'Unskip' : 'Skip today',
                          constraints: const BoxConstraints(
                              minWidth: 44, minHeight: 44),
                          onPressed: onSkip,
                          icon: Icon(
                            isSkipped
                                ? Icons.undo_rounded
                                : Icons.skip_next_rounded,
                            size: 17,
                            color: c.skipped,
                          ),
                        ),
                      if (onEdit != null)
                        IconButton(
                          onPressed: onEdit,
                          tooltip: 'Edit habit',
                          constraints: const BoxConstraints(
                              minWidth: 44, minHeight: 44),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: c.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!reduceMotion) {
      row = row.animate().fadeIn(duration: 300.ms, delay: (index * 45).ms);
    }
    return row;
  }
}
