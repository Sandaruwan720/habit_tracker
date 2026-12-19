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
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';
import 'package:habitflow/features/habits/presentation/controllers/habits_controller.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Displays habit configuration, schedule-aware streak metrics, and editable
/// local check-in history (§9.4, §9.6).
class HabitDetailScreen extends ConsumerWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  Future<void> _editLogDialog(
    BuildContext context,
    WidgetRef ref,
    HabitEntity habit,
    HabitLogEntity log,
  ) async {
    final result =
        await showDialog<
          ({double? value, bool isCompleted, bool isSkipped, String note})
        >(
          context: context,
          builder: (_) => _EditLogDialog(habit: habit, log: log),
        );
    if (result == null) {
      return;
    }

    final parsedVal = result.value;
    final isSkipped = result.isSkipped;
    final nextDurationSec = habit.habitType == HabitType.duration
        ? ((parsedVal ?? 0) * 60).round()
        : log.durationSeconds;
    final nextNumericVal = habit.habitType == HabitType.duration
        ? null
        : (parsedVal ?? log.valueNumeric);
    final nextCompleted = switch (habit.habitType) {
      HabitType.boolean => result.isCompleted,
      HabitType.count || HabitType.measurement =>
        !isSkipped && (nextNumericVal ?? 0) >= (habit.targetValue ?? 1),
      HabitType.duration =>
        !isSkipped &&
            (nextDurationSec ?? 0) >= ((habit.targetValue ?? 1) * 60).round(),
      HabitType.limit =>
        !isSkipped && (nextNumericVal ?? 0) <= (habit.dailyLimit ?? 0),
    };

    await ref
        .read(habitsControllerProvider.notifier)
        .updateLog(
          log.copyWith(
            valueNumeric: nextNumericVal,
            durationSeconds: nextDurationSec,
            isCompleted: nextCompleted,
            isSkipped: isSkipped,
            note: result.note,
          ),
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allHabits =
        ref.watch(localAllHabitsStreamProvider).asData?.value ?? const [];
    final logsAsync = ref.watch(habitLogsByIdStreamProvider(habitId));
    final today = ref.watch(todayLocalDateProvider);
    final weekStartsOn = ref.watch(userWeekStartsOnProvider);

    final habit = allHabits.where((h) => h.id == habitId).firstOrNull;
    if (habit == null) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: EmptyStateView(
          icon: Icons.search_off_rounded,
          title: 'Habit not found',
          description: 'This habit may have been deleted.',
          actionLabel: 'Back to My Habits',
          onAction: () => context.go(AppRoutes.habits),
        ),
      );
    }

    final accent = HabitVisualTokens.colorFor(habit.color);
    final logs = logsAsync.asData?.value ?? const <HabitLogEntity>[];
    final streak = HabitProgressCalculator.calculateStreak(
      habit: habit,
      habitLogs: logs,
      asOfLocalDate: today,
      weekStartsOn: weekStartsOn,
    );
    final todayEval = HabitProgressCalculator.evaluateDay(
      habit: habit,
      localDate: today,
      habitLogs: logs,
      weekStartsOn: weekStartsOn,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go(AppRoutes.habits);
                      }
                    },
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back'),
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () => context.go(AppRoutes.editHabit(habit.id)),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Habit'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadii.lg),
                      ),
                      child: Icon(
                        HabitVisualTokens.iconFor(habit.icon),
                        color: accent,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            habit.name,
                            style: context.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            ScheduleEngine.describeSchedule(habit.schedule),
                            style: context.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: todayEval.progressLabel,
                      icon: todayEval.isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.schedule_rounded,
                      tone: todayEval.isCompleted
                          ? StatusTone.success
                          : StatusTone.info,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  _MetricPillCard(
                    title: 'Current Streak',
                    value: '${streak.currentStreak} ${streak.unitLabel}',
                    icon: Icons.local_fire_department_outlined,
                  ),
                  _MetricPillCard(
                    title: 'Best Streak',
                    value: '${streak.bestStreak} ${streak.unitLabel}',
                    icon: Icons.emoji_events_outlined,
                  ),
                  _MetricPillCard(
                    title: 'Total Completions',
                    value: '${streak.totalCompletions}',
                    icon: Icons.check_circle_outline_rounded,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Local Check-in History',
                subtitle: 'Edit or undo individual check-ins; every change saves to SQLite + outbox.',
              ),
              const SizedBox(height: AppSpacing.md),
              if (logs.isEmpty)
                const AppCard(
                  child: Text('No check-ins recorded yet for this habit.'),
                )
              else
                Column(
                  children: [
                    for (final log in logs) ...[
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          children: [
                            Icon(
                              log.isSkipped
                                  ? Icons.skip_next_rounded
                                  : (log.isCompleted
                                        ? Icons.check_circle_rounded
                                        : Icons.timelapse_rounded),
                              color: log.isSkipped
                                  ? context.flowColors.warning
                                  : (log.isCompleted
                                        ? context.flowColors.success
                                        : context.flowColors.info),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${log.localDate} • ${_describeLog(habit, log)}',
                                    style: context.textTheme.titleSmall,
                                  ),
                                  Text(
                                    'Logged ${DateFormat('MMM d, HH:mm').format(log.occurredAt.toLocal())}'
                                    '${log.note?.isNotEmpty == true ? ' — ${log.note}' : ''}',
                                    style: context.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit check-in',
                              onPressed: () =>
                                  _editLogDialog(context, ref, habit, log),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                            ),
                            IconButton(
                              tooltip: 'Delete check-in',
                              onPressed: () => ref
                                  .read(habitsControllerProvider.notifier)
                                  .undoLog(log.id),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _describeLog(HabitEntity habit, HabitLogEntity log) {
    if (log.isSkipped) {
      return 'Skipped';
    }
    return switch (habit.habitType) {
      HabitType.boolean => log.isCompleted ? 'Completed' : 'Not completed',
      HabitType.count || HabitType.measurement =>
        '${log.valueNumeric ?? 0} ${habit.unit ?? ''}'.trim(),
      HabitType.duration =>
        '${((log.durationSeconds ?? 0) / 60).toStringAsFixed(1)} min',
      HabitType.limit => '${log.valueNumeric ?? 0} ${habit.unit ?? ''}'.trim(),
    };
  }
}

class _MetricPillCard extends StatelessWidget {
  const _MetricPillCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(icon, color: context.flowColors.brandAccent),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.textTheme.bodySmall),
                  Text(value, style: context.textTheme.titleLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditLogDialog extends StatefulWidget {
  const _EditLogDialog({required this.habit, required this.log});

  final HabitEntity habit;
  final HabitLogEntity log;

  @override
  State<_EditLogDialog> createState() => _EditLogDialogState();
}

class _EditLogDialogState extends State<_EditLogDialog> {
  late final TextEditingController _valueCtrl;
  late final TextEditingController _noteCtrl;
  late bool _isCompleted;
  late bool _isSkipped;

  @override
  void initState() {
    super.initState();
    _valueCtrl = TextEditingController(
      text: widget.habit.habitType == HabitType.duration
          ? (((widget.log.durationSeconds ?? 0) / 60).round()).toString()
          : (widget.log.valueNumeric?.toString() ?? ''),
    );
    _noteCtrl = TextEditingController(text: widget.log.note ?? '');
    _isCompleted = widget.log.isCompleted;
    _isSkipped = widget.log.isSkipped;
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    return AlertDialog(
      title: Text('Edit Check-in (${widget.log.localDate})'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (habit.habitType == HabitType.boolean)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _isCompleted,
                  onChanged: (v) => setState(() {
                    _isCompleted = v;
                    if (v) _isSkipped = false;
                  }),
                  title: const Text('Completed'),
                ),
              if (habit.habitType != HabitType.boolean)
                TextField(
                  controller: _valueCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: habit.habitType == HabitType.duration
                        ? 'Duration (minutes)'
                        : 'Value (${habit.unit ?? 'units'})',
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isSkipped,
                onChanged: (v) => setState(() {
                  _isSkipped = v;
                  if (v) _isCompleted = false;
                }),
                title: const Text('Marked as skipped'),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            value: double.tryParse(_valueCtrl.text.trim()),
            isCompleted: _isCompleted,
            isSkipped: _isSkipped,
            note: _noteCtrl.text.trim(),
          )),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
