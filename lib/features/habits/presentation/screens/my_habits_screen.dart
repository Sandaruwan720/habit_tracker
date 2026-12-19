import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';
import 'package:habitflow/features/habits/presentation/controllers/habits_controller.dart';
import 'package:material_ui/material_ui.dart';

/// My Habits management screen with search, status/category/routine filters,
/// inline category management, archive/restore, and soft delete with undo.
class MyHabitsScreen extends ConsumerWidget {
  const MyHabitsScreen({super.key});

  Future<void> _openCategoriesSheet(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => const _CategoriesManagerSheet(),
    );
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    HabitEntity habit,
  ) async {
    final ok = await ref
        .read(habitsControllerProvider.notifier)
        .softDeleteHabit(habit.id);
    if (!context.mounted || !ok) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${habit.name}" locally.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            ref.read(habitsControllerProvider.notifier).restoreHabit(habit.id);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filteredAsync = ref.watch(filteredHabitsProvider);
    final allHabits =
        ref.watch(localAllHabitsStreamProvider).asData?.value ?? const [];
    final allLogs =
        ref.watch(localAllLogsStreamProvider).asData?.value ?? const [];
    final categories =
        ref.watch(localCategoriesStreamProvider).asData?.value ?? const [];
    final routines =
        ref.watch(localRoutinesStreamProvider).asData?.value ?? const [];
    final filter = ref.watch(habitFilterControllerProvider);
    final today = ref.watch(todayLocalDateProvider);
    final weekStartsOn = ref.watch(userWeekStartsOnProvider);

    final categoriesById = {for (final c in categories) c.id: c};
    final routinesById = {for (final r in routines) r.id: r};

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide =
            resolveLayoutSizeClass(constraints.maxWidth) !=
            LayoutSizeClass.compact;
        return SingleChildScrollView(
          padding: EdgeInsets.all(isWide ? AppSpacing.xl : AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppBreakpoints.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: 'My Habits',
                    subtitle: 'Manage active and archived habits stored offline in Drift SQLite.',
                    trailing: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _openCategoriesSheet(context, ref),
                          icon: const Icon(
                            Icons.label_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('Categories'),
                        ),
                        FilledButton.icon(
                          onPressed: () => context.go(AppRoutes.newHabit),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('New Habit'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          decoration: InputDecoration(
                            hintText: 'Search habits by name or description...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: filter.searchQuery.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () => ref
                                        .read(
                                          habitFilterControllerProvider
                                              .notifier,
                                        )
                                        .setSearchQuery(''),
                                    icon: const Icon(Icons.close_rounded),
                                  )
                                : null,
                          ),
                          onChanged: (v) => ref
                              .read(habitFilterControllerProvider.notifier)
                              .setSearchQuery(v),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SegmentedButton<HabitStatusFilter>(
                              segments: const [
                                ButtonSegment(
                                  value: HabitStatusFilter.active,
                                  label: Text('Active'),
                                ),
                                ButtonSegment(
                                  value: HabitStatusFilter.archived,
                                  label: Text('Archived'),
                                ),
                                ButtonSegment(
                                  value: HabitStatusFilter.all,
                                  label: Text('All'),
                                ),
                              ],
                              selected: {filter.status},
                              onSelectionChanged: (sel) {
                                if (sel.isNotEmpty) {
                                  ref
                                      .read(
                                        habitFilterControllerProvider.notifier,
                                      )
                                      .setStatus(sel.first);
                                }
                              },
                            ),
                            SizedBox(
                              width: 220,
                              child: DropdownButtonFormField<String?>(
                                isExpanded: true,
                                initialValue:
                                    categories.any(
                                      (c) => c.id == filter.categoryId,
                                    )
                                    ? filter.categoryId
                                    : null,
                                decoration: const InputDecoration(
                                  labelText: 'Category',
                                  isDense: true,
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(
                                      'All Categories',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  for (final cat in categories)
                                    DropdownMenuItem<String?>(
                                      value: cat.id,
                                      child: Text(
                                        cat.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) => ref
                                    .read(
                                      habitFilterControllerProvider.notifier,
                                    )
                                    .setCategory(v),
                              ),
                            ),
                            SizedBox(
                              width: 220,
                              child: DropdownButtonFormField<String?>(
                                isExpanded: true,
                                initialValue:
                                    routines.any(
                                      (r) => r.id == filter.routineId,
                                    )
                                    ? filter.routineId
                                    : null,
                                decoration: const InputDecoration(
                                  labelText: 'Routine',
                                  isDense: true,
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(
                                      'All Routines',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  for (final routine in routines)
                                    DropdownMenuItem<String?>(
                                      value: routine.id,
                                      child: Text(
                                        routine.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) => ref
                                    .read(
                                      habitFilterControllerProvider.notifier,
                                    )
                                    .setRoutine(v),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  filteredAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(AppSpacing.xxl),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, _) => EmptyStateView(
                      icon: Icons.error_outline_rounded,
                      title: 'Could not load habits',
                      description: err.toString(),
                      badgeLabel: 'Database Error',
                      badgeTone: StatusTone.danger,
                    ),
                    data: (habits) {
                      if (allHabits.isEmpty) {
                        return EmptyStateView(
                          icon: Icons.check_circle_outline_rounded,
                          title: 'No habits yet',
                          description: 'Create your first positive routine or habit to track daily progress offline.',
                          badgeLabel: 'Ready Offline',
                          badgeIcon: Icons.offline_pin_outlined,
                          badgeTone: StatusTone.brand,
                          actionLabel: 'Create First Habit',
                          onAction: () => context.go(AppRoutes.newHabit),
                        );
                      }
                      if (habits.isEmpty) {
                        return EmptyStateView(
                          icon: Icons.filter_list_off_rounded,
                          title: 'No habits match your filters',
                          description: 'Try clearing search text or switching between Active and Archived habits.',
                          badgeLabel: 'Filtered',
                          badgeTone: StatusTone.neutral,
                          actionLabel: 'Reset Filters',
                          onAction: () => ref
                              .read(habitFilterControllerProvider.notifier)
                              .reset(),
                        );
                      }

                      return Column(
                        children: [
                          for (var i = 0; i < habits.length; i++) ...[
                            _HabitManagementCard(
                              habit: habits[i],
                              category: categoriesById[habits[i].categoryId],
                              routineName:
                                  routinesById[habits[i].routineId]?.name,
                              streak: HabitProgressCalculator.calculateStreak(
                                habit: habits[i],
                                habitLogs: allLogs,
                                asOfLocalDate: today,
                                weekStartsOn: weekStartsOn,
                              ),
                              onOpenDetail: () => context.go(
                                AppRoutes.habitDetail(habits[i].id),
                              ),
                              onEdit: () =>
                                  context.go(AppRoutes.editHabit(habits[i].id)),
                              onToggleArchive: () => ref
                                  .read(habitsControllerProvider.notifier)
                                  .setArchived(
                                    habitId: habits[i].id,
                                    archived: habits[i].isActive,
                                  ),
                              onDelete: () =>
                                  _deleteWithUndo(context, ref, habits[i]),
                            ),
                            if (i < habits.length - 1)
                              const SizedBox(height: AppSpacing.sm),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HabitManagementCard extends StatelessWidget {
  const _HabitManagementCard({
    required this.habit,
    required this.category,
    required this.routineName,
    required this.streak,
    required this.onOpenDetail,
    required this.onEdit,
    required this.onToggleArchive,
    required this.onDelete,
  });

  final HabitEntity habit;
  final HabitCategory? category;
  final String? routineName;
  final HabitStreakSummary streak;
  final VoidCallback onOpenDetail;
  final VoidCallback onEdit;
  final VoidCallback onToggleArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final accent = HabitVisualTokens.colorFor(habit.color);
    final textTheme = context.textTheme;
    final colors = context.flowColors;

    return AppCard(
      onTap: onOpenDetail,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Icon(
              HabitVisualTokens.iconFor(habit.icon),
              color: accent,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(habit.name, style: textTheme.titleMedium),
                    if (!habit.isActive)
                      const StatusBadge(
                        label: 'Archived',
                        icon: Icons.archive_outlined,
                        tone: StatusTone.neutral,
                      ),
                  ],
                ),
                if (habit.description?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text(
                    habit.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    StatusBadge(
                      label: ScheduleEngine.describeSchedule(habit.schedule),
                      icon: Icons.event_repeat_rounded,
                      tone: StatusTone.info,
                    ),
                    StatusBadge(
                      label:
                          'Streak ${streak.currentStreak} ${streak.unitLabel} (Best ${streak.bestStreak})',
                      icon: Icons.local_fire_department_outlined,
                      tone: streak.currentStreak > 0
                          ? StatusTone.success
                          : StatusTone.neutral,
                    ),
                    if (category != null)
                      StatusBadge(
                        label: category!.name,
                        icon: Icons.label_outline_rounded,
                        tone: StatusTone.neutral,
                      ),
                    if (routineName != null)
                      StatusBadge(
                        label: routineName!,
                        icon: Icons.wb_sunny_outlined,
                        tone: StatusTone.brand,
                      ),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Habit actions',
            onSelected: (action) {
              switch (action) {
                case 'history':
                  onOpenDetail();
                case 'edit':
                  onEdit();
                case 'archive':
                  onToggleArchive();
                case 'delete':
                  onDelete();
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'history',
                child: ListTile(
                  leading: Icon(Icons.history_rounded),
                  title: Text('History & Logs'),
                ),
              ),
              const PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Edit Habit'),
                ),
              ),
              PopupMenuItem(
                value: 'archive',
                child: ListTile(
                  leading: Icon(
                    habit.isActive
                        ? Icons.archive_outlined
                        : Icons.unarchive_outlined,
                  ),
                  title: Text(habit.isActive ? 'Archive' : 'Restore Active'),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: colors.danger),
                  title: Text('Delete', style: TextStyle(color: colors.danger)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoriesManagerSheet extends ConsumerStatefulWidget {
  const _CategoriesManagerSheet();

  @override
  ConsumerState<_CategoriesManagerSheet> createState() =>
      _CategoriesManagerSheetState();
}

class _CategoriesManagerSheetState
    extends ConsumerState<_CategoriesManagerSheet> {
  final _nameController = TextEditingController();
  int _selectedColor = HabitVisualTokens.colors.first.argb;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      return;
    }
    final created = await ref
        .read(habitsControllerProvider.notifier)
        .createCategory(name: name, icon: 'folder', color: _selectedColor);
    if (created != null && mounted) {
      _nameController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(localCategoriesStreamProvider).asData?.value ?? const [];

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Categories', style: context.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'New category name',
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(onPressed: _add, child: const Text('Add')),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              children: [
                for (final entry in HabitVisualTokens.colors)
                  InkWell(
                    onTap: () => setState(() => _selectedColor = entry.argb),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Color(entry.argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _selectedColor == entry.argb
                              ? context.flowColors.textPrimary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (categories.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text(
                  'No categories yet. Add one above to organize your habits.',
                  style: context.textTheme.bodyMedium,
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: categories.length,
                  itemBuilder: (ctx, i) {
                    final cat = categories[i];
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 12,
                        backgroundColor: Color(cat.color),
                      ),
                      title: Text(cat.name),
                      trailing: IconButton(
                        tooltip: 'Delete category',
                        onPressed: () => ref
                            .read(habitsControllerProvider.notifier)
                            .deleteCategory(cat.id),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
