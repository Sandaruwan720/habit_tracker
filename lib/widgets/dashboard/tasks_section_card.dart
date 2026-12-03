import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/tasks/domain/entities/task_entity.dart';
import '../../theme/app_colors.dart';

enum TaskFilterTab { today, upcoming, completed }

/// Dashboard Daily Task Manager card (FR03 / FR04) — separate denominator from habits.
class TasksSectionCard extends StatefulWidget {
  const TasksSectionCard({
    super.key,
    required this.todayTasks,
    required this.upcomingTasks,
    required this.completedTasks,
    required this.overdueCount,
    required this.onToggle,
    required this.onEdit,
    required this.onAddTask,
  });

  final List<TaskEntity> todayTasks;
  final List<TaskEntity> upcomingTasks;
  final List<TaskEntity> completedTasks;
  final int overdueCount;
  final ValueChanged<String> onToggle;
  final ValueChanged<TaskEntity> onEdit;
  final VoidCallback onAddTask;

  @override
  State<TasksSectionCard> createState() => _TasksSectionCardState();
}

class _TasksSectionCardState extends State<TasksSectionCard> {
  TaskFilterTab _tab = TaskFilterTab.today;

  List<TaskEntity> get _visibleTasks {
    switch (_tab) {
      case TaskFilterTab.today:
        return widget.todayTasks;
      case TaskFilterTab.upcoming:
        return widget.upcomingTasks;
      case TaskFilterTab.completed:
        return widget.completedTasks;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final tasks = _visibleTasks;
    final doneToday = widget.todayTasks.where((t) => t.isCompleted).length;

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
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    'Daily Tasks',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.completion.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$doneToday / ${widget.todayTasks.length} today',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: c.completion,
                      ),
                    ),
                  ),
                  if (widget.overdueCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: c.pending.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.schedule_rounded,
                              size: 12, color: c.pending),
                          const SizedBox(width: 4),
                          Text(
                            '${widget.overdueCount} overdue',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.pending,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              Semantics(
                button: true,
                label: 'Add daily task',
                child: TextButton.icon(
                  onPressed: widget.onAddTask,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    backgroundColor: c.completion.withValues(alpha: 0.14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: Icon(Icons.add_rounded, size: 16, color: c.completion),
                  label: Text(
                    'Add Task',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: c.completion,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ── Filter tabs (Today | Upcoming | Completed) ─────────────────────
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _filterPill(
                  c, TaskFilterTab.today, 'Today (${widget.todayTasks.length})'),
              _filterPill(c, TaskFilterTab.upcoming,
                  'Upcoming (${widget.upcomingTasks.length})'),
              _filterPill(c, TaskFilterTab.completed,
                  'Completed (${widget.completedTasks.length})'),
            ],
          ),

          const SizedBox(height: 14),

          // ── List or Empty state ───────────────────────────────────────────
          if (tasks.isEmpty)
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                color: c.subtleFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.border),
              ),
              child: Text(
                _emptyLabel,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: c.textMuted,
                  fontSize: 13,
                ),
              ),
            )
          else
            ...tasks.map((task) => _TaskRow(
                  task: task,
                  onToggle: () => widget.onToggle(task.id),
                  onEdit: () => widget.onEdit(task),
                )),
        ],
      ),
    );

    if (!reduceMotion) {
      card = card.animate().fadeIn(duration: 400.ms, delay: 220.ms);
    }
    return card;
  }

  String get _emptyLabel {
    switch (_tab) {
      case TaskFilterTab.today:
        return 'No tasks due today. Add one to stay organized!';
      case TaskFilterTab.upcoming:
        return 'No upcoming scheduled tasks.';
      case TaskFilterTab.completed:
        return 'No completed tasks yet.';
    }
  }

  Widget _filterPill(AppThemeColors c, TaskFilterTab tab, String label) {
    final selected = _tab == tab;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Filter tasks: $label',
      child: InkWell(
        onTap: () => setState(() => _tab = tab),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? c.accent.withValues(alpha: 0.18)
                : c.subtleFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? c.accent : c.border,
            ),
          ),
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? c.textPrimary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.onToggle,
    required this.onEdit,
  });

  final TaskEntity task;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  (String, Color, IconData) _priorityMeta(AppThemeColors c) {
    switch (task.priority) {
      case 3:
        return ('High', c.error, Icons.flag_rounded);
      case 1:
        return ('Low', const Color(0xFF0EA5E9), Icons.outlined_flag_rounded);
      default:
        return ('Medium', c.pending, Icons.flag_outlined);
    }
  }

  String _dueText(TaskEntity t) {
    if (t.dueOn == null) return 'No due date';
    final d = t.dueOn!;
    final dateStr =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return t.isOverdue() ? 'Overdue ($dateStr)' : 'Due $dateStr';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final (pLabel, pColor, pIcon) = _priorityMeta(c);
    final overdue = task.isOverdue();

    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: c.subtleFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: overdue
                ? c.pending.withValues(alpha: 0.45)
                : c.border,
          ),
        ),
        child: Row(
          children: [
            Semantics(
              button: true,
              checked: task.isCompleted,
              label:
                  '${task.isCompleted ? "Reopen" : "Complete"} task ${task.title}',
              child: InkWell(
                onTap: onToggle,
                borderRadius: BorderRadius.circular(24),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: task.isCompleted
                            ? c.completion
                            : Colors.transparent,
                        border: Border.all(
                          color: task.isCompleted ? c.completion : c.textMuted,
                          width: 1.8,
                        ),
                      ),
                      child: task.isCompleted
                          ? const Icon(Icons.check_rounded,
                              size: 14, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: task.isCompleted ? c.textSecondary : c.textPrimary,
                      decoration:
                          task.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        _dueText(task),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight:
                              overdue ? FontWeight.w600 : FontWeight.w400,
                          color: overdue ? c.pending : c.textMuted,
                        ),
                      ),
                      if (task.description != null &&
                          task.description!.isNotEmpty)
                        Text(
                          '• ${task.description!}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: c.textMuted,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: pColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(pIcon, size: 12, color: pColor),
                  const SizedBox(width: 4),
                  Text(
                    pLabel,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: pColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}
