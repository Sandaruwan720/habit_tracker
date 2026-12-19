import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/features/habits/presentation/controllers/habits_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Interactive Today check-in card tailored to the habit's tracking type
/// (boolean, count, duration with live timer, measurement, or limit/quit).
class HabitCheckinCard extends ConsumerWidget {
  const HabitCheckinCard({
    super.key,
    required this.evaluation,
    required this.streak,
    required this.localDate,
    this.category,
    required this.onOpenDetail,
  });

  final HabitDayEvaluation evaluation;
  final HabitStreakSummary streak;
  final String localDate;
  final HabitCategory? category;
  final VoidCallback onOpenDetail;

  void _showUndoSnackBar(
    BuildContext context,
    WidgetRef ref,
    String message,
    String logId,
  ) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              ref.read(habitsControllerProvider.notifier).undoLog(logId);
            },
          ),
        ),
      );
  }

  Future<void> _toggleBoolean(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(habitsControllerProvider.notifier);
    if (evaluation.isCompleted && evaluation.logs.isNotEmpty) {
      final latest = evaluation.logs.last;
      final ok = await controller.undoLog(latest.id);
      if (context.mounted && ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unchecked "${evaluation.habit.name}".')),
        );
      }
      return;
    }

    final created = await controller.recordCheckIn(
      habit: evaluation.habit,
      localDate: localDate,
      isCompleted: true,
    );
    if (context.mounted && created != null) {
      _showUndoSnackBar(
        context,
        ref,
        'Completed "${evaluation.habit.name}" (saved locally).',
        created.id,
      );
    }
  }

  Future<void> _quickIncrementNumeric(
    BuildContext context,
    WidgetRef ref,
    double delta,
  ) async {
    final habit = evaluation.habit;
    final controller = ref.read(habitsControllerProvider.notifier);

    final nextTotal = habit.allowMultipleLogs
        ? delta
        : evaluation.totalValue + delta;
    final cumulative = evaluation.totalValue + delta;
    final completed = habit.habitType == HabitType.limit
        ? cumulative <= (habit.dailyLimit ?? 0)
        : cumulative >= (habit.targetValue ?? 1);

    final created = await controller.recordCheckIn(
      habit: habit,
      localDate: localDate,
      valueNumeric: nextTotal,
      isCompleted: completed,
    );
    if (context.mounted && created != null) {
      _showUndoSnackBar(
        context,
        ref,
        'Logged "${habit.name}" (saved locally).',
        created.id,
      );
    }
  }

  Future<void> _openNumericEntryDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final habit = evaluation.habit;
    final initialValue = habit.habitType == HabitType.duration
        ? (evaluation.totalDurationSeconds ~/ 60).toString()
        : (habit.allowMultipleLogs
              ? '1'
              : evaluation.totalValue.toStringAsFixed(
                  evaluation.totalValue == evaluation.totalValue.roundToDouble()
                      ? 0
                      : 1,
                ));

    final result = await showDialog<({double value, String note})>(
      context: context,
      builder: (_) =>
          _NumericEntryDialog(habit: habit, initialValue: initialValue),
    );
    if (result == null || result.value < 0) {
      return;
    }

    final parsed = result.value;
    final note = result.note;

    final controller = ref.read(habitsControllerProvider.notifier);
    if (habit.habitType == HabitType.duration) {
      final seconds = (parsed * 60).round();
      final totalAfter = habit.allowMultipleLogs
          ? evaluation.totalDurationSeconds + seconds
          : seconds;
      final targetSeconds = ((habit.targetValue ?? 1) * 60).round();
      final created = await controller.recordCheckIn(
        habit: habit,
        localDate: localDate,
        durationSeconds: seconds,
        isCompleted: totalAfter >= targetSeconds,
        note: note.isEmpty ? null : note,
      );
      if (context.mounted && created != null) {
        _showUndoSnackBar(
          context,
          ref,
          'Saved ${_formatClock(seconds)} for "${habit.name}".',
          created.id,
        );
      }
      return;
    }

    final totalAfter = habit.allowMultipleLogs
        ? evaluation.totalValue + parsed
        : parsed;
    final completed = habit.habitType == HabitType.limit
        ? totalAfter <= (habit.dailyLimit ?? 0)
        : totalAfter >= (habit.targetValue ?? 1);
    final created = await controller.recordCheckIn(
      habit: habit,
      localDate: localDate,
      valueNumeric: parsed,
      isCompleted: completed,
      note: note.isEmpty ? null : note,
    );
    if (context.mounted && created != null) {
      _showUndoSnackBar(
        context,
        ref,
        'Saved check-in for "${habit.name}".',
        created.id,
      );
    }
  }

  Future<void> _saveTimerSession(
    BuildContext context,
    WidgetRef ref,
    int elapsedSeconds,
  ) async {
    final seconds = elapsedSeconds > 0 ? elapsedSeconds : 60;
    ref.read(durationTimerControllerProvider.notifier).reset();
    final targetSeconds = ((evaluation.habit.targetValue ?? 1) * 60).round();
    final totalAfter = evaluation.habit.allowMultipleLogs
        ? evaluation.totalDurationSeconds + seconds
        : (evaluation.totalDurationSeconds + seconds);
    final created = await ref
        .read(habitsControllerProvider.notifier)
        .recordCheckIn(
          habit: evaluation.habit,
          localDate: localDate,
          durationSeconds: evaluation.habit.allowMultipleLogs
              ? seconds
              : totalAfter,
          isCompleted: totalAfter >= targetSeconds,
        );
    if (context.mounted && created != null) {
      _showUndoSnackBar(
        context,
        ref,
        'Logged ${_formatClock(seconds)} for "${evaluation.habit.name}".',
        created.id,
      );
    }
  }

  Future<void> _skipToday(BuildContext context, WidgetRef ref) async {
    final created = await ref
        .read(habitsControllerProvider.notifier)
        .recordCheckIn(
          habit: evaluation.habit,
          localDate: localDate,
          isCompleted: false,
          isSkipped: true,
        );
    if (context.mounted && created != null) {
      _showUndoSnackBar(
        context,
        ref,
        'Skipped "${evaluation.habit.name}" for today.',
        created.id,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habit = evaluation.habit;
    final accent = HabitVisualTokens.colorFor(habit.color);
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    final timerState = ref.watch(durationTimerControllerProvider);
    final isTimerActive = timerState.isActiveFor(habit.id);

    return AppCard(
      onTap: onOpenDetail,
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: evaluation.isLimitExceeded
          ? colors.danger.withValues(alpha: 0.45)
          : (evaluation.isCompleted
                ? colors.success.withValues(alpha: 0.4)
                : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Icon(
                  HabitVisualTokens.iconFor(habit.icon),
                  color: accent,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(habit.name, style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      evaluation.progressLabel,
                      style: textTheme.bodyMedium?.copyWith(
                        color: evaluation.isLimitExceeded
                            ? colors.danger
                            : (evaluation.isCompleted
                                  ? colors.success
                                  : colors.textSecondary),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _statusBadge(evaluation),
                        if (streak.currentStreak > 0)
                          StatusBadge(
                            label:
                                '${streak.currentStreak} ${streak.unitLabel}',
                            icon: Icons.local_fire_department_outlined,
                            tone: StatusTone.brand,
                          ),
                        if (evaluation.periodTarget != null)
                          StatusBadge(
                            label:
                                '${evaluation.periodCompletions}/${evaluation.periodTarget} this period',
                            icon: Icons.repeat_rounded,
                            tone: StatusTone.info,
                          ),
                        if (category != null)
                          StatusBadge(
                            label: category!.name,
                            icon: Icons.label_outline_rounded,
                            tone: StatusTone.neutral,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Check-in options',
                onSelected: (action) {
                  switch (action) {
                    case 'note':
                      _openNumericEntryDialog(context, ref);
                    case 'skip':
                      _skipToday(context, ref);
                    case 'history':
                      onOpenDetail();
                  }
                },
                itemBuilder: (_) => [
                  if (habit.habitType != HabitType.boolean)
                    const PopupMenuItem(
                      value: 'note',
                      child: Text('Enter value / note'),
                    ),
                  if (!evaluation.isSkipped)
                    const PopupMenuItem(
                      value: 'skip',
                      child: Text('Skip today'),
                    ),
                  const PopupMenuItem(
                    value: 'history',
                    child: Text('View history & edit logs'),
                  ),
                ],
              ),
            ],
          ),
          if (habit.habitType == HabitType.count ||
              habit.habitType == HabitType.measurement ||
              habit.habitType == HabitType.duration) ...[
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: LinearProgressIndicator(
                value: evaluation.progressRatio,
                minHeight: 7,
                backgroundColor: colors.surfaceMuted,
                valueColor: AlwaysStoppedAnimation<Color>(
                  evaluation.isCompleted ? colors.success : accent,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.end,
            children: _buildControls(
              context,
              ref,
              isTimerActive: isTimerActive,
              timerState: timerState,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildControls(
    BuildContext context,
    WidgetRef ref, {
    required bool isTimerActive,
    required ActiveDurationTimerState timerState,
  }) {
    final habit = evaluation.habit;
    switch (habit.habitType) {
      case HabitType.boolean:
        return [
          if (evaluation.isCompleted)
            OutlinedButton.icon(
              onPressed: () => _toggleBoolean(context, ref),
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('Completed (Undo)'),
            )
          else
            FilledButton.icon(
              onPressed: () => _toggleBoolean(context, ref),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Mark Done'),
            ),
        ];

      case HabitType.count:
      case HabitType.measurement:
        return [
          OutlinedButton.icon(
            onPressed: () => _openNumericEntryDialog(context, ref),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Log Amount'),
          ),
          FilledButton.icon(
            onPressed: () => _quickIncrementNumeric(context, ref, 1),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('+1'),
          ),
        ];

      case HabitType.duration:
        return [
          if (isTimerActive && timerState.isRunning) ...[
            OutlinedButton.icon(
              onPressed: () =>
                  ref.read(durationTimerControllerProvider.notifier).pause(),
              icon: const Icon(Icons.pause_rounded, size: 18),
              label: Text('Pause ${_formatClock(timerState.elapsedSeconds)}'),
            ),
            FilledButton.icon(
              onPressed: () =>
                  _saveTimerSession(context, ref, timerState.elapsedSeconds),
              icon: const Icon(Icons.stop_circle_outlined, size: 18),
              label: const Text('Finish & Save'),
            ),
          ] else if (isTimerActive && timerState.elapsedSeconds > 0) ...[
            OutlinedButton.icon(
              onPressed: () => ref
                  .read(durationTimerControllerProvider.notifier)
                  .start(habit.id),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text('Resume ${_formatClock(timerState.elapsedSeconds)}'),
            ),
            FilledButton.icon(
              onPressed: () =>
                  _saveTimerSession(context, ref, timerState.elapsedSeconds),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Save Timer'),
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: () => _openNumericEntryDialog(context, ref),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Log Minutes'),
            ),
            FilledButton.icon(
              onPressed: () => ref
                  .read(durationTimerControllerProvider.notifier)
                  .start(habit.id),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Start Timer'),
            ),
          ],
        ];

      case HabitType.limit:
        return [
          OutlinedButton.icon(
            onPressed: () => _quickIncrementNumeric(context, ref, 1),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('+1 Instance'),
          ),
          FilledButton.icon(
            onPressed: () => _quickIncrementNumeric(context, ref, 0),
            icon: const Icon(Icons.shield_outlined, size: 18),
            label: const Text('Stayed Within Limit'),
          ),
        ];
    }
  }

  StatusBadge _statusBadge(HabitDayEvaluation eval) {
    return switch (eval.status) {
      HabitDayStatus.completed => const StatusBadge(
        label: 'Completed',
        icon: Icons.check_circle_outline_rounded,
        tone: StatusTone.success,
      ),
      HabitDayStatus.inProgress => const StatusBadge(
        label: 'In Progress',
        icon: Icons.timelapse_rounded,
        tone: StatusTone.info,
      ),
      HabitDayStatus.due => const StatusBadge(
        label: 'Due Today',
        icon: Icons.radio_button_unchecked_rounded,
        tone: StatusTone.neutral,
      ),
      HabitDayStatus.skipped => const StatusBadge(
        label: 'Skipped',
        icon: Icons.skip_next_rounded,
        tone: StatusTone.warning,
      ),
      HabitDayStatus.restDay => const StatusBadge(
        label: 'Rest Day',
        icon: Icons.weekend_outlined,
        tone: StatusTone.neutral,
      ),
      HabitDayStatus.limitExceeded => const StatusBadge(
        label: 'Limit Exceeded',
        icon: Icons.warning_amber_rounded,
        tone: StatusTone.danger,
      ),
      HabitDayStatus.notScheduled => const StatusBadge(
        label: 'Not Scheduled',
        icon: Icons.event_busy_outlined,
        tone: StatusTone.neutral,
      ),
    };
  }

  static String _formatClock(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
}

class _NumericEntryDialog extends StatefulWidget {
  const _NumericEntryDialog({required this.habit, required this.initialValue});

  final HabitEntity habit;
  final String initialValue;

  @override
  State<_NumericEntryDialog> createState() => _NumericEntryDialogState();
}

class _NumericEntryDialogState extends State<_NumericEntryDialog> {
  late final TextEditingController _valueCtrl;
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _valueCtrl = TextEditingController(text: widget.initialValue);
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
      title: Text('Log ${habit.name}'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _valueCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: habit.habitType == HabitType.duration
                      ? 'Minutes'
                      : (habit.unit?.isNotEmpty == true
                            ? 'Amount (${habit.unit})'
                            : 'Amount'),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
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
          onPressed: () {
            final parsed = double.tryParse(_valueCtrl.text.trim());
            if (parsed == null || parsed < 0) {
              return;
            }
            Navigator.of(context)
                .pop((value: parsed, note: _noteCtrl.text.trim()));
          },
          child: const Text('Save Check-in'),
        ),
      ],
    );
  }
}
