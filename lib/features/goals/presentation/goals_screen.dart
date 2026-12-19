import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/goal_progress_calculator.dart';
import 'package:habitflow/features/goals/presentation/controllers/goals_controller.dart';
import 'package:habitflow/features/goals/presentation/widgets/goal_editor_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Offline-first Goals & Milestones dashboard (§9.8).
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    GoalEntity? existing,
    List<String> linkedHabitIds = const [],
  }) async {
    final habits =
        ref.read(localAllHabitsStreamProvider).asData?.value ??
        const <HabitEntity>[];
    final today = ref.read(todayLocalDateProvider);
    final result = await showGoalEditorDialog(
      context,
      existing: existing,
      initialLinkedHabitIds: linkedHabitIds,
      availableHabits: habits,
      todayLocalDate: today,
    );
    if (result == null) {
      return;
    }

    final ctrl = ref.read(goalsControllerProvider.notifier);
    if (existing == null) {
      await ctrl.createGoal(
        title: result.title,
        description: result.description,
        targetValue: result.targetValue,
        unit: result.unit,
        startDate: result.startDate,
        dueDate: result.dueDate,
        status: result.status,
        linkedHabitIds: result.linkedHabitIds,
      );
    } else {
      await ctrl.updateGoal(
        goal: existing.copyWith(
          title: result.title,
          description: result.description,
          targetValue: result.targetValue,
          unit: result.unit,
          startDate: result.startDate,
          dueDate: result.dueDate,
          clearDueDate: result.dueDate == null,
          status: result.status,
        ),
        linkedHabitIds: result.linkedHabitIds,
      );
    }
  }

  Future<void> _notifyMilestone(
    BuildContext context,
    WidgetRef ref,
    GoalProgressSummary summary,
  ) async {
    final notified = await ref
        .read(goalsControllerProvider.notifier)
        .checkAndNotifyGoalMilestone(summary);
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            notified != null
                ? 'Milestone notification sent for ${summary.goal.title} ($notified%)!'
                : 'Milestone ${summary.highestMilestone}% already recorded for ${summary.goal.title}.',
          ),
        ),
      );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    GoalEntity goal,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete goal?'),
        content: Text(
          'Delete "${goal.title}"? Linked habits and their check-ins remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(goalsControllerProvider.notifier).deleteGoal(goal.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summariesAsync = ref.watch(goalsOverviewProvider);
    final selectedStatus = ref.watch(goalStatusFilterProvider);
    final linksMap =
        ref.watch(localGoalHabitLinksStreamProvider).asData?.value ?? const {};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.maxContentWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Goals & Milestones',
                subtitle: 'Set target outcomes, link contributing habits, and track milestone thresholds locally offline.',
                trailing: FilledButton.icon(
                  onPressed: () => _openEditor(context, ref),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('New Goal'),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: selectedStatus == null,
                      onSelected: (_) => ref
                          .read(goalStatusFilterProvider.notifier)
                          .selectStatus(null),
                    ),
                    ...GoalStatus.values.map(
                      (status) => ChoiceChip(
                        label: Text(_statusLabel(status)),
                        selected: selectedStatus == status,
                        onSelected: (_) => ref
                            .read(goalStatusFilterProvider.notifier)
                            .selectStatus(status),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              summariesAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.xxxl),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (err, _) => AppCard(
                  child: EmptyStateView(
                    icon: Icons.error_outline_rounded,
                    title: 'Unable to load goals',
                    description: err.toString(),
                    badgeTone: StatusTone.danger,
                  ),
                ),
                data: (summaries) {
                  final filtered = selectedStatus == null
                      ? summaries
                      : summaries
                            .where((s) => s.goal.status == selectedStatus)
                            .toList(growable: false);

                  if (summaries.isEmpty) {
                    return AppCard(
                      child: EmptyStateView(
                        icon: Icons.flag_outlined,
                        title: 'No goals yet',
                        description: 'Link your daily habits to meaningful targets like 30 workout sessions or 500 pages read.',
                        badgeLabel: 'SQLite Offline-First',
                        badgeTone: StatusTone.brand,
                        actionLabel: 'Create First Goal',
                        onAction: () => _openEditor(context, ref),
                      ),
                    );
                  }

                  if (filtered.isEmpty) {
                    return AppCard(
                      child: EmptyStateView(
                        icon: Icons.filter_alt_off_outlined,
                        title: 'No matching goals',
                        description: 'No goals match the selected lifecycle status filter.',
                        actionLabel: 'Show All Goals',
                        onAction: () => ref
                            .read(goalStatusFilterProvider.notifier)
                            .selectStatus(null),
                      ),
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: filtered
                        .map(
                          (summary) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.md,
                            ),
                            child: _GoalCard(
                              summary: summary,
                              onEdit: () => _openEditor(
                                context,
                                ref,
                                existing: summary.goal,
                                linkedHabitIds:
                                    linksMap[summary.goal.id] ?? const [],
                              ),
                              onChangeStatus: (next) => ref
                                  .read(goalsControllerProvider.notifier)
                                  .setGoalStatus(summary.goal, next),
                              onCelebrateMilestone: () =>
                                  _notifyMilestone(context, ref, summary),
                              onDelete: () =>
                                  _confirmDelete(context, ref, summary.goal),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.summary,
    required this.onEdit,
    required this.onChangeStatus,
    required this.onCelebrateMilestone,
    required this.onDelete,
  });

  final GoalProgressSummary summary;
  final VoidCallback onEdit;
  final ValueChanged<GoalStatus> onChangeStatus;
  final VoidCallback onCelebrateMilestone;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final goal = summary.goal;
    final statusTone = _statusTone(goal.status);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(goal.title, style: context.textTheme.titleMedium),
                    if (goal.description != null &&
                        goal.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        goal.description!,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              StatusBadge(
                label: _statusLabel(goal.status),
                icon: _statusIcon(goal.status),
                tone: statusTone,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              StatusBadge(
                label: goal.dueDate == null
                    ? 'Started ${goal.startDate}'
                    : '${goal.startDate} → ${goal.dueDate}',
                icon: Icons.calendar_today_outlined,
                tone: summary.isOverdue
                    ? StatusTone.warning
                    : StatusTone.neutral,
              ),
              if (summary.isOverdue)
                const StatusBadge(
                  label: 'Past due date',
                  icon: Icons.schedule_rounded,
                  tone: StatusTone.warning,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${summary.formattedCurrent} / ${summary.formattedTarget} ${goal.unit}',
                  style: context.textTheme.titleSmall,
                ),
              ),
              Text(
                '${summary.progressPercent.toStringAsFixed(1)}%',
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
              value: summary.progressRatio,
              minHeight: 10,
              backgroundColor: colors.surfaceMuted,
              color: summary.isTargetReached
                  ? colors.success
                  : colors.brandAccent,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: GoalProgressCalculator.milestoneThresholds
                .map((m) {
                  final reached = summary.milestonesReached.contains(m);
                  return StatusBadge(
                    label: '$m% milestone',
                    icon: reached
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    tone: reached ? StatusTone.success : StatusTone.neutral,
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (summary.linkedHabits.isEmpty)
            Text(
              'No linked habits yet — edit this goal to connect contributing habits.',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.textMuted,
              ),
            )
          else
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: summary.linkedHabits
                  .map(
                    (habit) => Chip(
                      avatar: Icon(
                        HabitVisualTokens.iconFor(habit.icon),
                        size: 16,
                        color: HabitVisualTokens.colorFor(habit.color),
                      ),
                      label: Text(habit.name),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(growable: false),
            ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit & Link Habits'),
              ),
              if (goal.status != GoalStatus.completed &&
                  summary.isTargetReached)
                FilledButton.tonalIcon(
                  onPressed: () => onChangeStatus(GoalStatus.completed),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                  ),
                  label: const Text('Mark Completed'),
                ),
              if (goal.status == GoalStatus.active)
                TextButton(
                  onPressed: () => onChangeStatus(GoalStatus.paused),
                  child: const Text('Pause'),
                )
              else if (goal.status == GoalStatus.paused ||
                  goal.status == GoalStatus.notStarted)
                TextButton(
                  onPressed: () => onChangeStatus(GoalStatus.active),
                  child: const Text('Activate'),
                ),
              if (goal.status != GoalStatus.archived)
                TextButton(
                  onPressed: () => onChangeStatus(GoalStatus.archived),
                  child: const Text('Archive'),
                ),
              if (summary.highestMilestone > 0)
                TextButton.icon(
                  onPressed: onCelebrateMilestone,
                  icon: const Icon(
                    Icons.notifications_active_outlined,
                    size: 16,
                  ),
                  label: Text('Notify ${summary.highestMilestone}%'),
                ),
              TextButton.icon(
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: colors.danger,
                ),
                label: Text('Delete', style: TextStyle(color: colors.danger)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _statusLabel(GoalStatus status) {
  return switch (status) {
    GoalStatus.notStarted => 'Not Started',
    GoalStatus.active => 'Active',
    GoalStatus.completed => 'Completed',
    GoalStatus.paused => 'Paused',
    GoalStatus.archived => 'Archived',
  };
}

StatusTone _statusTone(GoalStatus status) {
  return switch (status) {
    GoalStatus.notStarted => StatusTone.neutral,
    GoalStatus.active => StatusTone.brand,
    GoalStatus.completed => StatusTone.success,
    GoalStatus.paused => StatusTone.warning,
    GoalStatus.archived => StatusTone.neutral,
  };
}

IconData _statusIcon(GoalStatus status) {
  return switch (status) {
    GoalStatus.notStarted => Icons.hourglass_empty_rounded,
    GoalStatus.active => Icons.flag_rounded,
    GoalStatus.completed => Icons.emoji_events_outlined,
    GoalStatus.paused => Icons.pause_circle_outline_rounded,
    GoalStatus.archived => Icons.archive_outlined,
  };
}
