import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:material_ui/material_ui.dart';

/// User submission payload returned by [showEditHabitLogDialog].
typedef EditLogDialogResult = ({
  double? value,
  bool isCompleted,
  bool isSkipped,
  String note,
});

/// Normalized log values derived from [EditLogDialogResult].
typedef ComputedEditLogValues = ({
  double? valueNumeric,
  int? durationSeconds,
  bool isCompleted,
  bool isSkipped,
  String note,
});

/// Computes normalized check-in fields for either creating or updating a log.
ComputedEditLogValues computeEditLogValues({
  required HabitEntity habit,
  HabitLogEntity? existingLog,
  required EditLogDialogResult result,
}) {
  final parsedVal = result.value;
  final isSkipped = result.isSkipped;
  final nextDurationSec = habit.habitType == HabitType.duration
      ? ((parsedVal ?? 0) * 60).round()
      : existingLog?.durationSeconds;
  final nextNumericVal = habit.habitType == HabitType.duration
      ? null
      : (parsedVal ?? existingLog?.valueNumeric);
  final nextCompleted = switch (habit.habitType) {
    HabitType.boolean => !isSkipped && result.isCompleted,
    HabitType.count || HabitType.measurement =>
      !isSkipped && (nextNumericVal ?? 0) >= (habit.targetValue ?? 1),
    HabitType.duration =>
      !isSkipped &&
          (nextDurationSec ?? 0) >= ((habit.targetValue ?? 1) * 60).round(),
    HabitType.limit =>
      !isSkipped && (nextNumericVal ?? 0) <= (habit.dailyLimit ?? 0),
  };

  return (
    valueNumeric: nextNumericVal,
    durationSeconds: nextDurationSec,
    isCompleted: nextCompleted,
    isSkipped: isSkipped,
    note: result.note,
  );
}

/// Opens a modal dialog to edit an existing [log] or log a historical check-in
/// for [habit] on [localDate] (`YYYY-MM-DD`).
Future<EditLogDialogResult?> showEditHabitLogDialog(
  BuildContext context, {
  required HabitEntity habit,
  required String localDate,
  HabitLogEntity? log,
}) {
  return showDialog<EditLogDialogResult>(
    context: context,
    builder: (_) =>
        _EditLogDialog(habit: habit, localDate: localDate, log: log),
  );
}

class _EditLogDialog extends StatefulWidget {
  const _EditLogDialog({
    required this.habit,
    required this.localDate,
    this.log,
  });

  final HabitEntity habit;
  final String localDate;
  final HabitLogEntity? log;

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
    final log = widget.log;
    _valueCtrl = TextEditingController(
      text: log == null
          ? ''
          : widget.habit.habitType == HabitType.duration
          ? (((log.durationSeconds ?? 0) / 60).round()).toString()
          : (log.valueNumeric?.toString() ?? ''),
    );
    _noteCtrl = TextEditingController(text: log?.note ?? '');
    _isCompleted =
        log?.isCompleted ?? (widget.habit.habitType == HabitType.boolean);
    _isSkipped = log?.isSkipped ?? false;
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
    final hintText = habit.habitType == HabitType.limit
        ? habit.dailyLimit?.toString()
        : habit.targetValue?.toString();

    return AlertDialog(
      title: Text('Edit Check-in (${widget.localDate})'),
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
                    hintText: hintText,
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
