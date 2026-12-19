import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';
import 'package:habitflow/features/calendar/presentation/controllers/calendar_controller.dart';
import 'package:habitflow/features/habits/presentation/controllers/habits_controller.dart';
import 'package:habitflow/features/habits/presentation/widgets/edit_log_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Offline-first Calendar & History view (§9.6) with Month grid, Week strip,
/// accessible status indicators (never color alone), and historical check-in editing.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  Future<void> _quickCheckIn(
    BuildContext context,
    WidgetRef ref,
    HabitDayEvaluation entry,
  ) async {
    final habit = entry.habit;
    if (habit.habitType == HabitType.boolean) {
      final saved = await ref
          .read(habitsControllerProvider.notifier)
          .recordCheckIn(
            habit: habit,
            localDate: entry.localDate,
            isCompleted: true,
          );
      if (saved == null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save check-in offline.')),
        );
      }
      return;
    }

    await _editOrCreateLog(context, ref, entry);
  }

  Future<void> _skipCheckIn(
    BuildContext context,
    WidgetRef ref,
    HabitDayEvaluation entry,
  ) async {
    final saved = await ref
        .read(habitsControllerProvider.notifier)
        .recordCheckIn(
          habit: entry.habit,
          localDate: entry.localDate,
          isCompleted: false,
          isSkipped: true,
        );
    if (saved == null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not mark day as skipped.')),
      );
    }
  }

  Future<void> _editOrCreateLog(
    BuildContext context,
    WidgetRef ref,
    HabitDayEvaluation entry,
  ) async {
    final existingLog = entry.logs.isNotEmpty ? entry.logs.first : null;
    final result = await showEditHabitLogDialog(
      context,
      habit: entry.habit,
      localDate: entry.localDate,
      log: existingLog,
    );
    if (result == null) {
      return;
    }

    final computed = computeEditLogValues(
      habit: entry.habit,
      existingLog: existingLog,
      result: result,
    );
    final notifier = ref.read(habitsControllerProvider.notifier);

    if (existingLog != null) {
      await notifier.updateLog(
        existingLog.copyWith(
          valueNumeric: computed.valueNumeric,
          durationSeconds: computed.durationSeconds,
          isCompleted: computed.isCompleted,
          isSkipped: computed.isSkipped,
          note: computed.note,
        ),
      );
    } else {
      await notifier.recordCheckIn(
        habit: entry.habit,
        localDate: entry.localDate,
        valueNumeric: computed.valueNumeric,
        durationSeconds: computed.durationSeconds,
        isCompleted: computed.isCompleted,
        isSkipped: computed.isSkipped,
        note: computed.note,
      );
    }
  }

  Future<void> _undoLog(
    BuildContext context,
    WidgetRef ref,
    HabitDayEvaluation entry,
  ) async {
    if (entry.logs.isEmpty) {
      return;
    }
    await ref
        .read(habitsControllerProvider.notifier)
        .undoLog(entry.logs.first.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(calendarDataProvider);
    final filterCtrl = ref.read(calendarFilterControllerProvider.notifier);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.maxContentWidth,
          ),
          child: dataAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xxxl),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => AppCard(
              child: EmptyStateView(
                icon: Icons.error_outline_rounded,
                title: 'Unable to load calendar',
                description: err.toString(),
              ),
            ),
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(
                  title: 'Calendar & History',
                  subtitle: 'Review completed, skipped, and missed scheduled days, then tap any day to inspect or update check-ins.',
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<CalendarViewMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: CalendarViewMode.month,
                            icon: Icon(Icons.calendar_view_month_rounded),
                            label: Text('Month'),
                          ),
                          ButtonSegment(
                            value: CalendarViewMode.week,
                            icon: Icon(Icons.view_week_rounded),
                            label: Text('Week'),
                          ),
                        ],
                        selected: {data.filter.viewMode},
                        onSelectionChanged: (selection) {
                          filterCtrl.setViewMode(selection.first);
                        },
                      ),
                      OutlinedButton.icon(
                        onPressed: filterCtrl.jumpToToday,
                        icon: const Icon(Icons.today_rounded, size: 18),
                        label: const Text('Today'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _CalendarToolbar(data: data, filterCtrl: filterCtrl),
                const SizedBox(height: AppSpacing.sm),
                const _CalendarLegend(),
                const SizedBox(height: AppSpacing.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final gridCard = AppCard(
                      child: data.filter.viewMode == CalendarViewMode.month
                          ? _MonthGrid(
                              data: data,
                              onSelectDate: filterCtrl.selectDate,
                            )
                          : _WeekStrip(
                              data: data,
                              onSelectDate: filterCtrl.selectDate,
                            ),
                    );
                    final detailCard = AppCard(
                      child: _DayDetailPanel(
                        summary: data.selectedDaySummary,
                        categories: data.categories,
                        onQuickCheckIn: (entry) =>
                            _quickCheckIn(context, ref, entry),
                        onSkip: (entry) => _skipCheckIn(context, ref, entry),
                        onEdit: (entry) =>
                            _editOrCreateLog(context, ref, entry),
                        onUndo: (entry) => _undoLog(context, ref, entry),
                      ),
                    );

                    if (constraints.maxWidth >= 960) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 7, child: gridCard),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(flex: 5, child: detailCard),
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        gridCard,
                        const SizedBox(height: AppSpacing.md),
                        detailCard,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarToolbar extends StatelessWidget {
  const _CalendarToolbar({required this.data, required this.filterCtrl});

  final CalendarData data;
  final CalendarFilterController filterCtrl;

  String _periodHeading() {
    if (data.filter.viewMode == CalendarViewMode.month) {
      final anchor = LocalDateService.parseDateOnly(data.anchorMonthStart);
      return DateFormat('MMMM y').format(anchor);
    }
    final start = LocalDateService.parseDateOnly(data.gridStartDate);
    final end = LocalDateService.parseDateOnly(data.gridEndDate);
    final startLabel = DateFormat('MMM d').format(start);
    final endLabel = DateFormat('MMM d, y').format(end);
    return '$startLabel – $endLabel';
  }

  @override
  Widget build(BuildContext context) {
    final categoryId = data.filter.categoryIdFilter;
    final filteredHabits = categoryId == null
        ? data.habits
        : data.habits.where((h) => h.categoryId == categoryId).toList();
    final selectedHabitId =
        filteredHabits.any((h) => h.id == data.filter.habitIdFilter)
        ? data.filter.habitIdFilter
        : null;
    final hasFilter =
        data.filter.categoryIdFilter != null ||
        data.filter.habitIdFilter != null;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Previous period',
                    onPressed: filterCtrl.previousPeriod,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Flexible(
                    child: Text(
                      _periodHeading(),
                      style: context.textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next period',
                    onPressed: filterCtrl.nextPeriod,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusBadge(
                    label: '${data.periodCompletedCount} done',
                    icon: Icons.check_circle_rounded,
                    tone: StatusTone.success,
                  ),
                  if (data.periodSkippedCount > 0)
                    StatusBadge(
                      label: '${data.periodSkippedCount} skipped',
                      icon: Icons.skip_next_rounded,
                      tone: StatusTone.brand,
                    ),
                  StatusBadge(
                    label: '${data.periodMissedCount} missed',
                    icon: Icons.highlight_off_rounded,
                    tone: data.periodMissedCount > 0
                        ? StatusTone.danger
                        : StatusTone.neutral,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, constraints) {
              final fieldWidth = constraints.maxWidth >= 680
                  ? 250.0
                  : constraints.maxWidth;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: fieldWidth,
                    child: DropdownButtonFormField<String?>(
                      initialValue:
                          data.categories.any(
                            (c) => c.id == data.filter.categoryIdFilter,
                          )
                          ? data.filter.categoryIdFilter
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category filter',
                        prefixIcon: Icon(Icons.category_outlined),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'All categories',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...data.categories.map(
                          (cat) => DropdownMenuItem<String?>(
                            value: cat.id,
                            child: Text(
                              cat.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: filterCtrl.setCategory,
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: DropdownButtonFormField<String?>(
                      initialValue: selectedHabitId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Habit filter',
                        prefixIcon: Icon(Icons.checklist_rounded),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'All habits',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...filteredHabits.map(
                          (habit) => DropdownMenuItem<String?>(
                            value: habit.id,
                            child: Text(
                              !habit.isActive
                                  ? '${habit.name} (Archived)'
                                  : habit.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: filterCtrl.setHabit,
                    ),
                  ),
                  if (hasFilter)
                    TextButton.icon(
                      onPressed: filterCtrl.clearFilters,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                      label: const Text('Clear filters'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        StatusBadge(
          label: 'Completed',
          icon: Icons.check_circle_rounded,
          tone: StatusTone.success,
        ),
        StatusBadge(
          label: 'Partial',
          icon: Icons.timelapse_rounded,
          tone: StatusTone.warning,
        ),
        StatusBadge(
          label: 'Scheduled / Due',
          icon: Icons.schedule_rounded,
          tone: StatusTone.info,
        ),
        StatusBadge(
          label: 'Skipped',
          icon: Icons.skip_next_rounded,
          tone: StatusTone.brand,
        ),
        StatusBadge(
          label: 'Missed',
          icon: Icons.highlight_off_rounded,
          tone: StatusTone.danger,
        ),
        StatusBadge(
          label: 'Rest day',
          icon: Icons.bedtime_outlined,
          tone: StatusTone.neutral,
        ),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.data, required this.onSelectDate});

  final CalendarData data;
  final ValueChanged<String> onSelectDate;

  static const _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  Widget build(BuildContext context) {
    final anchorMonthKey = LocalDateService.monthKey(data.anchorMonthStart);
    final orderedHeaders = List<String>.generate(
      7,
      (i) => _weekdayLabels[(data.weekStartsOn - 1 + i) % 7],
    );

    final weeks = <List<String>>[];
    for (var i = 0; i < data.visibleDates.length; i += 7) {
      weeks.add(data.visibleDates.sublist(i, i + 7));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompactGrid = constraints.maxWidth < 380;
        final cellMargin = isCompactGrid ? 1.0 : 2.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: orderedHeaders
                  .map(
                    (label) => Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              label,
                              style: context.textTheme.labelMedium?.copyWith(
                                color: context.flowColors.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
            for (final week in weeks) ...[
              Row(
                children: week
                    .map((date) {
                      final summary = data.summaries[date]!;
                      final isCurrentMonth =
                          LocalDateService.monthKey(date) == anchorMonthKey;
                      final isSelected = date == data.selectedDate;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.all(cellMargin),
                          child: _CalendarDayCell(
                            summary: summary,
                            isSelected: isSelected,
                            isCurrentMonth: isCurrentMonth,
                            isCompact: isCompactGrid,
                            onTap: () => onSelectDate(date),
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.summary,
    required this.isSelected,
    required this.isCurrentMonth,
    required this.isCompact,
    required this.onTap,
  });

  final CalendarDaySummary summary;
  final bool isSelected;
  final bool isCurrentMonth;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final dayNumber = int.parse(summary.localDate.substring(8, 10)).toString();
    final visual = _visualForDayState(colors, summary.state);

    final bgColor = isSelected
        ? colors.brandAccentSoft
        : summary.state == CalendarDayState.unscheduled
        ? colors.surface
        : visual.softBg.withValues(alpha: isCurrentMonth ? 0.85 : 0.4);
    final borderColor = isSelected
        ? colors.brandAccent
        : summary.isToday
        ? colors.info
        : colors.borderSubtle;

    final dayTextStyle = context.textTheme.labelMedium?.copyWith(
      fontWeight: summary.isToday || isSelected
          ? FontWeight.w700
          : FontWeight.w600,
      color: isSelected ? colors.brandAccent : colors.textPrimary,
    );

    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${summary.localDate}, ${visual.label}, ${summary.completedCount} of ${summary.scheduledCount} completed',
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
          side: BorderSide(
            color: borderColor,
            width: isSelected || summary.isToday ? 1.8 : 1.0,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.sm),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: isCompact ? 54 : 62),
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 2 : AppSpacing.xxs,
              vertical: isCompact ? 3 : AppSpacing.xxs + 2,
            ),
            child: Opacity(
              opacity: isCurrentMonth ? 1.0 : 0.5,
              child: LayoutBuilder(
                builder: (context, cellConstraints) {
                  final stackVertically = cellConstraints.maxWidth < 46;
                  if (stackVertically) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(dayNumber, style: dayTextStyle),
                        ),
                        const SizedBox(height: 2),
                        Icon(visual.icon, size: 13, color: visual.fg),
                        if (summary.scheduledCount > 0) ...[
                          const SizedBox(height: 1),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${summary.completedCount}/${summary.scheduledCount}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: visual.fg,
                                fontWeight: FontWeight.w600,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  }

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              dayNumber,
                              overflow: TextOverflow.clip,
                              style: dayTextStyle,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(visual.icon, size: 15, color: visual.fg),
                        ],
                      ),
                      if (summary.scheduledCount > 0)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${summary.completedCount}/${summary.scheduledCount}',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: visual.fg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 14),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.data, required this.onSelectDate});

  final CalendarData data;
  final ValueChanged<String> onSelectDate;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final useColumns = constraints.maxWidth >= 660;
        if (useColumns) {
          return Row(
            children: data.visibleDates
                .map((date) {
                  final summary = data.summaries[date]!;
                  final isSelected = date == data.selectedDate;
                  final visual = _visualForDayState(colors, summary.state);
                  final dt = LocalDateService.parseDateOnly(date);
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Material(
                        color: isSelected
                            ? colors.brandAccentSoft
                            : visual.softBg.withValues(alpha: 0.7),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          side: BorderSide(
                            color: isSelected
                                ? colors.brandAccent
                                : summary.isToday
                                ? colors.info
                                : colors.borderSubtle,
                            width: isSelected || summary.isToday ? 1.8 : 1.0,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          onTap: () => onSelectDate(date),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            child: Column(
                              children: [
                                Text(
                                  DateFormat('E').format(dt),
                                  style: context.textTheme.labelMedium
                                      ?.copyWith(color: colors.textMuted),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormat('d').format(dt),
                                  style: context.textTheme.titleMedium,
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Icon(visual.icon, color: visual.fg, size: 22),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  summary.scheduledCount > 0
                                      ? '${summary.completedCount}/${summary.scheduledCount}'
                                      : visual.shortLabel,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: visual.fg,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          );
        }

        return Column(
          children: data.visibleDates
              .map((date) {
                final summary = data.summaries[date]!;
                final isSelected = date == data.selectedDate;
                final visual = _visualForDayState(colors, summary.state);
                final dt = LocalDateService.parseDateOnly(date);
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Material(
                    color: isSelected ? colors.brandAccentSoft : colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      side: BorderSide(
                        color: isSelected
                            ? colors.brandAccent
                            : colors.borderSubtle,
                        width: isSelected ? 1.8 : 1.0,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      onTap: () => onSelectDate(date),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                DateFormat('EEE, MMM d').format(dt),
                                style: context.textTheme.titleSmall,
                              ),
                            ),
                            StatusBadge(
                              label: summary.scheduledCount > 0
                                  ? '${summary.completedCount}/${summary.scheduledCount} • ${visual.shortLabel}'
                                  : visual.shortLabel,
                              icon: visual.icon,
                              tone: visual.tone,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              })
              .toList(growable: false),
        );
      },
    );
  }
}

class _DayDetailPanel extends StatelessWidget {
  const _DayDetailPanel({
    required this.summary,
    required this.categories,
    required this.onQuickCheckIn,
    required this.onSkip,
    required this.onEdit,
    required this.onUndo,
  });

  final CalendarDaySummary summary;
  final List<HabitCategory> categories;
  final ValueChanged<HabitDayEvaluation> onQuickCheckIn;
  final ValueChanged<HabitDayEvaluation> onSkip;
  final ValueChanged<HabitDayEvaluation> onEdit;
  final ValueChanged<HabitDayEvaluation> onUndo;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final dt = LocalDateService.parseDateOnly(summary.localDate);
    final visual = _visualForDayState(colors, summary.state);
    final categoriesById = {for (final c in categories) c.id: c.name};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('EEEE, MMM d, y').format(dt),
                    style: context.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    summary.scheduledCount == 0
                        ? 'No scheduled habits for this date'
                        : '${summary.completedCount} of ${summary.scheduledCount} scheduled completed',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            StatusBadge(
              label: summary.isToday
                  ? 'Today'
                  : summary.isFuture
                  ? 'Upcoming'
                  : visual.shortLabel,
              icon: summary.isFuture
                  ? Icons.event_available_rounded
                  : visual.icon,
              tone: visual.tone,
            ),
          ],
        ),
        if (summary.isFuture) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.infoSoft,
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
            child: Text(
              'Upcoming schedule preview — future dates are never marked missed and cannot be checked in ahead of time.',
              style: context.textTheme.bodySmall?.copyWith(color: colors.info),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        if (summary.entries.isEmpty)
          const EmptyStateView(
            icon: Icons.event_note_outlined,
            title: 'Nothing scheduled',
            description:
                'No matching habits were active or logged on this date.',
          )
        else
          ...summary.entries.map((entry) {
            final habit = entry.habit;
            final accent = HabitVisualTokens.colorFor(habit.color);
            final catName = habit.categoryId == null
                ? null
                : categoriesById[habit.categoryId!];
            final entryVisual = _visualForHabitEntry(
              colors,
              entry,
              isToday: summary.isToday,
              isFuture: summary.isFuture,
            );
            final existingLog = entry.logs.isNotEmpty ? entry.logs.first : null;
            final note = existingLog?.note?.trim();

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: colors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: Icon(
                            HabitVisualTokens.iconFor(habit.icon),
                            size: 18,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                !habit.isActive
                                    ? '${habit.name} (Archived)'
                                    : habit.name,
                                style: context.textTheme.titleSmall,
                              ),
                              Text(
                                [
                                  ?catName,
                                  ScheduleEngine.describeSchedule(
                                    habit.schedule,
                                  ),
                                ].join(' • '),
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        StatusBadge(
                          label: entryVisual.label,
                          icon: entryVisual.icon,
                          tone: entryVisual.tone,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Progress: ${entry.progressLabel}',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    if (note != null && note.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Note: $note',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                    if (!summary.isFuture) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          if (entry.logs.isEmpty &&
                              entry.status != HabitDayStatus.restDay) ...[
                            FilledButton.tonalIcon(
                              onPressed: () => onQuickCheckIn(entry),
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: Text(
                                habit.habitType == HabitType.boolean
                                    ? 'Complete'
                                    : 'Log value',
                              ),
                            ),
                            OutlinedButton(
                              onPressed: () => onEdit(entry),
                              child: const Text('Details'),
                            ),
                            TextButton(
                              onPressed: () => onSkip(entry),
                              child: const Text('Skip'),
                            ),
                          ],
                          if (entry.logs.isNotEmpty) ...[
                            OutlinedButton.icon(
                              onPressed: () => onEdit(entry),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Edit log'),
                            ),
                            TextButton.icon(
                              onPressed: () => onUndo(entry),
                              icon: const Icon(Icons.undo_rounded, size: 16),
                              label: const Text('Undo'),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

typedef _DayVisual = ({
  IconData icon,
  Color fg,
  Color softBg,
  StatusTone tone,
  String label,
  String shortLabel,
});

_DayVisual _visualForDayState(HabitFlowColors colors, CalendarDayState state) {
  return switch (state) {
    CalendarDayState.completed => (
      icon: Icons.check_circle_rounded,
      fg: colors.success,
      softBg: colors.successSoft,
      tone: StatusTone.success,
      label: 'All scheduled habits completed',
      shortLabel: 'Completed',
    ),
    CalendarDayState.partial => (
      icon: Icons.timelapse_rounded,
      fg: colors.warning,
      softBg: colors.warningSoft,
      tone: StatusTone.warning,
      label: 'Partially completed',
      shortLabel: 'Partial',
    ),
    CalendarDayState.scheduledDue => (
      icon: Icons.schedule_rounded,
      fg: colors.info,
      softBg: colors.infoSoft,
      tone: StatusTone.info,
      label: 'Scheduled / Upcoming',
      shortLabel: 'Scheduled',
    ),
    CalendarDayState.skipped => (
      icon: Icons.skip_next_rounded,
      fg: colors.brandAccent,
      softBg: colors.brandAccentSoft,
      tone: StatusTone.brand,
      label: 'Skipped',
      shortLabel: 'Skipped',
    ),
    CalendarDayState.missed => (
      icon: Icons.highlight_off_rounded,
      fg: colors.danger,
      softBg: colors.dangerSoft,
      tone: StatusTone.danger,
      label: 'Missed',
      shortLabel: 'Missed',
    ),
    CalendarDayState.restDay => (
      icon: Icons.bedtime_outlined,
      fg: colors.textMuted,
      softBg: colors.surfaceMuted,
      tone: StatusTone.neutral,
      label: 'Rest day',
      shortLabel: 'Rest day',
    ),
    CalendarDayState.unscheduled => (
      icon: Icons.remove_rounded,
      fg: colors.textMuted,
      softBg: colors.surface,
      tone: StatusTone.neutral,
      label: 'No scheduled habits',
      shortLabel: 'Unscheduled',
    ),
  };
}

({IconData icon, StatusTone tone, String label}) _visualForHabitEntry(
  HabitFlowColors colors,
  HabitDayEvaluation entry, {
  required bool isToday,
  required bool isFuture,
}) {
  return switch (entry.status) {
    HabitDayStatus.completed => (
      icon: Icons.check_circle_rounded,
      tone: StatusTone.success,
      label: 'Completed',
    ),
    HabitDayStatus.inProgress => (
      icon: Icons.timelapse_rounded,
      tone: StatusTone.warning,
      label: 'In progress',
    ),
    HabitDayStatus.skipped => (
      icon: Icons.skip_next_rounded,
      tone: StatusTone.brand,
      label: 'Skipped',
    ),
    HabitDayStatus.restDay => (
      icon: Icons.bedtime_outlined,
      tone: StatusTone.neutral,
      label: 'Rest day',
    ),
    HabitDayStatus.limitExceeded => (
      icon: Icons.warning_amber_rounded,
      tone: StatusTone.danger,
      label: 'Limit exceeded',
    ),
    HabitDayStatus.notScheduled => (
      icon: Icons.remove_rounded,
      tone: StatusTone.neutral,
      label: 'Unscheduled',
    ),
    HabitDayStatus.due =>
      (isToday || isFuture)
          ? (
              icon: Icons.schedule_rounded,
              tone: StatusTone.info,
              label: isFuture ? 'Upcoming' : 'Due today',
            )
          : (
              icon: Icons.highlight_off_rounded,
              tone: StatusTone.danger,
              label: 'Missed',
            ),
  };
}
