import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/routines/presentation/controllers/routines_controller.dart';
import 'package:habitflow/features/routines/presentation/widgets/routine_form_dialog.dart';
import 'package:habitflow/features/routines/presentation/widgets/routine_templates_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Routines management screen supporting creating, editing, deleting, and
/// reordering Morning/Afternoon/Evening/custom routines and habits (§9.9).
class RoutinesScreen extends ConsumerWidget {
  const RoutinesScreen({super.key});

  Future<void> _openTemplatesDialog(BuildContext context, WidgetRef ref) async {
    final choice = await showRoutineTemplatesDialog(context);
    if (choice == null || choice.selectedHabitSpecIds.isEmpty) {
      return;
    }
    final outcome = await ref
        .read(routinesControllerProvider.notifier)
        .applyRoutineTemplate(
          template: choice.template,
          selectedHabitSpecIds: choice.selectedHabitSpecIds,
        );
    if (!context.mounted) {
      return;
    }
    if (outcome != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Added "${outcome.routine.name}" routine with ${outcome.habitsAddedCount} new habit(s).',
            ),
          ),
        );
    }
  }

  Future<void> _openRoutineDialog(
    BuildContext context,
    WidgetRef ref, {
    HabitRoutine? existing,
  }) async {
    final result = await showRoutineFormDialog(context, existing: existing);
    if (result == null || result.name.isEmpty) {
      return;
    }

    final controller = ref.read(routinesControllerProvider.notifier);
    if (existing == null) {
      final currentCount =
          ref.read(localRoutinesStreamProvider).asData?.value.length ?? 0;
      await controller.createRoutine(
        name: result.name,
        description: result.description,
        timeOfDay: result.timeOfDay,
        sortOrder: currentCount,
      );
    } else {
      await controller.updateRoutine(
        existing.copyWith(
          name: result.name,
          description: result.description.isEmpty ? null : result.description,
          timeOfDay: result.timeOfDay,
        ),
      );
    }
  }

  Future<void> _moveRoutine(
    WidgetRef ref,
    List<HabitRoutine> routines,
    int index,
    int delta,
  ) async {
    final target = index + delta;
    if (target < 0 || target >= routines.length) {
      return;
    }
    final reordered = [...routines];
    final item = reordered.removeAt(index);
    reordered.insert(target, item);
    await ref
        .read(routinesControllerProvider.notifier)
        .reorderRoutines(reordered.map((r) => r.id).toList());
  }

  Future<void> _moveHabitInGroup(
    WidgetRef ref,
    List<HabitEntity> groupHabits,
    List<HabitEntity> allHabits,
    int index,
    int delta,
  ) async {
    final target = index + delta;
    if (target < 0 || target >= groupHabits.length) {
      return;
    }
    final updatedGroup = [...groupHabits];
    final item = updatedGroup.removeAt(index);
    updatedGroup.insert(target, item);

    final groupIds = updatedGroup.map((h) => h.id).toList();
    final otherIds = allHabits
        .where((h) => !groupIds.contains(h.id))
        .map((h) => h.id)
        .toList();
    await ref.read(routinesControllerProvider.notifier).reorderHabits([
      ...groupIds,
      ...otherIds,
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routinesAsync = ref.watch(localRoutinesStreamProvider);
    final habits =
        ref.watch(localHabitsStreamProvider).asData?.value ?? const [];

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
                title: 'Routines',
                subtitle: 'Group and reorder habits into Morning, Afternoon, Evening, or custom flows.',
                trailing: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _openTemplatesDialog(context, ref),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: const Text('Starter Templates'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _openRoutineDialog(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New Routine'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              routinesAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xxl),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load routines',
                  description: err.toString(),
                  badgeTone: StatusTone.danger,
                ),
                data: (routines) {
                  if (routines.isEmpty) {
                    return EmptyStateView(
                      icon: Icons.wb_sunny_outlined,
                      title: 'No routines yet',
                      description: 'Create Morning, Afternoon, Evening, or custom routines to structure your Today dashboard.',
                      badgeLabel: 'SQLite Offline-Ready',
                      badgeTone: StatusTone.brand,
                      actionLabel: 'Create First Routine',
                      onAction: () => _openRoutineDialog(context, ref),
                    );
                  }

                  final unassigned = habits
                      .where((h) => h.routineId == null)
                      .toList(growable: false);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < routines.length; i++) ...[
                        _RoutineSectionCard(
                          routine: routines[i],
                          habits: habits
                              .where((h) => h.routineId == routines[i].id)
                              .toList(growable: false),
                          canMoveUp: i > 0,
                          canMoveDown: i < routines.length - 1,
                          onMoveUp: () => _moveRoutine(ref, routines, i, -1),
                          onMoveDown: () => _moveRoutine(ref, routines, i, 1),
                          onEdit: () => _openRoutineDialog(
                            context,
                            ref,
                            existing: routines[i],
                          ),
                          onDelete: () => ref
                              .read(routinesControllerProvider.notifier)
                              .deleteRoutine(routines[i].id),
                          onMoveHabitUp: (habitIdx, group) => _moveHabitInGroup(
                            ref,
                            group,
                            habits,
                            habitIdx,
                            -1,
                          ),
                          onMoveHabitDown: (habitIdx, group) =>
                              _moveHabitInGroup(
                                ref,
                                group,
                                habits,
                                habitIdx,
                                1,
                              ),
                          onOpenHabit: (habit) =>
                              context.go(AppRoutes.habitDetail(habit.id)),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (unassigned.isNotEmpty)
                        AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Unassigned Habits (${unassigned.length})',
                                style: context.textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Assign any habit below to a routine so it groups automatically on your Today dashboard.',
                                style: context.textTheme.bodySmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              for (final habit in unassigned)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    HabitVisualTokens.iconFor(habit.icon),
                                    color: HabitVisualTokens.colorFor(
                                      habit.color,
                                    ),
                                  ),
                                  title: Text(habit.name),
                                  trailing: SizedBox(
                                    width: 170,
                                    child: DropdownButton<String?>(
                                      isExpanded: true,
                                      value: null,
                                      hint: const Text(
                                        'Assign routine',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      items: [
                                        for (final r in routines)
                                          DropdownMenuItem(
                                            value: r.id,
                                            child: Text(
                                              r.name,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: (routineId) {
                                        if (routineId != null) {
                                          ref
                                              .read(
                                                routinesControllerProvider
                                                    .notifier,
                                              )
                                              .assignHabitToRoutine(
                                                habit: habit,
                                                routineId: routineId,
                                              );
                                        }
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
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

class _RoutineSectionCard extends StatelessWidget {
  const _RoutineSectionCard({
    required this.routine,
    required this.habits,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveHabitUp,
    required this.onMoveHabitDown,
    required this.onOpenHabit,
  });

  final HabitRoutine routine;
  final List<HabitEntity> habits;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final void Function(int index, List<HabitEntity> group) onMoveHabitUp;
  final void Function(int index, List<HabitEntity> group) onMoveHabitDown;
  final ValueChanged<HabitEntity> onOpenHabit;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                _slotIcon(routine.timeOfDay),
                color: context.flowColors.brandAccent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(routine.name, style: context.textTheme.titleMedium),
                    if (routine.description?.isNotEmpty == true)
                      Text(
                        routine.description!,
                        style: context.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              StatusBadge(
                label: _slotLabel(routine.timeOfDay),
                icon: Icons.schedule_rounded,
                tone: StatusTone.neutral,
              ),
              IconButton(
                tooltip: 'Move routine up',
                onPressed: canMoveUp ? onMoveUp : null,
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              IconButton(
                tooltip: 'Move routine down',
                onPressed: canMoveDown ? onMoveDown : null,
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'edit') onEdit();
                  if (v == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit routine')),
                  PopupMenuItem(value: 'delete', child: Text('Delete routine')),
                ],
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          if (habits.isEmpty)
            Text(
              'No habits assigned to this routine yet.',
              style: context.textTheme.bodySmall,
            )
          else
            for (var i = 0; i < habits.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => onOpenHabit(habits[i]),
                leading: Icon(
                  HabitVisualTokens.iconFor(habits[i].icon),
                  color: HabitVisualTokens.colorFor(habits[i].color),
                ),
                title: Text(habits[i].name),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Move habit up',
                      onPressed: i > 0 ? () => onMoveHabitUp(i, habits) : null,
                      icon: const Icon(Icons.keyboard_arrow_up_rounded),
                    ),
                    IconButton(
                      tooltip: 'Move habit down',
                      onPressed: i < habits.length - 1
                          ? () => onMoveHabitDown(i, habits)
                          : null,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  static IconData _slotIcon(RoutineTimeOfDay slot) => switch (slot) {
    RoutineTimeOfDay.morning => Icons.wb_sunny_outlined,
    RoutineTimeOfDay.afternoon => Icons.wb_twilight_rounded,
    RoutineTimeOfDay.evening => Icons.nights_stay_outlined,
    RoutineTimeOfDay.anytime => Icons.all_inclusive_rounded,
    RoutineTimeOfDay.custom => Icons.tune_rounded,
  };

  static String _slotLabel(RoutineTimeOfDay slot) => switch (slot) {
    RoutineTimeOfDay.morning => 'Morning',
    RoutineTimeOfDay.afternoon => 'Afternoon',
    RoutineTimeOfDay.evening => 'Evening',
    RoutineTimeOfDay.anytime => 'Anytime',
    RoutineTimeOfDay.custom => 'Custom',
  };
}
