import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:material_ui/material_ui.dart';

typedef GoalEditorResult = ({
  String title,
  String? description,
  double targetValue,
  String unit,
  String startDate,
  String? dueDate,
  GoalStatus status,
  List<String> linkedHabitIds,
});

/// Opens a lifecycle-safe dialog to create or edit a [GoalEntity] and select
/// contributing habits (§9.8).
Future<GoalEditorResult?> showGoalEditorDialog(
  BuildContext context, {
  GoalEntity? existing,
  List<String> initialLinkedHabitIds = const [],
  required List<HabitEntity> availableHabits,
  required String todayLocalDate,
}) {
  return showDialog<GoalEditorResult>(
    context: context,
    builder: (_) => _GoalEditorDialog(
      existing: existing,
      initialLinkedHabitIds: initialLinkedHabitIds,
      availableHabits: availableHabits,
      todayLocalDate: todayLocalDate,
    ),
  );
}

class _GoalEditorDialog extends StatefulWidget {
  const _GoalEditorDialog({
    this.existing,
    required this.initialLinkedHabitIds,
    required this.availableHabits,
    required this.todayLocalDate,
  });

  final GoalEntity? existing;
  final List<String> initialLinkedHabitIds;
  final List<HabitEntity> availableHabits;
  final String todayLocalDate;

  @override
  State<_GoalEditorDialog> createState() => _GoalEditorDialogState();
}

class _GoalEditorDialogState extends State<_GoalEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _targetCtrl;
  late final TextEditingController _unitCtrl;
  late String _startDate;
  String? _dueDate;
  late GoalStatus _status;
  late Set<String> _selectedHabitIds;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _targetCtrl = TextEditingController(
      text: e == null
          ? '30'
          : (e.targetValue - e.targetValue.roundToDouble()).abs() < 0.05
          ? e.targetValue.round().toString()
          : e.targetValue.toStringAsFixed(1),
    );
    _unitCtrl = TextEditingController(text: e?.unit ?? 'days');
    _startDate = e?.startDate ?? widget.todayLocalDate;
    _dueDate = e?.dueDate;
    _status = e?.status ?? GoalStatus.active;
    _selectedHabitIds = widget.initialLinkedHabitIds.toSet();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _targetCtrl.dispose();
    _unitCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isDue}) async {
    final baseStr = isDue ? (_dueDate ?? _startDate) : _startDate;
    final initial = LocalDateService.parseDateOnly(baseStr);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null || !mounted) {
      return;
    }
    final formatted = LocalDateService.formatDateOnly(picked);
    setState(() {
      if (isDue) {
        _dueDate = formatted;
      } else {
        _startDate = formatted;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeHabits = widget.availableHabits
        .where((h) => !h.isDeleted)
        .toList(growable: false);

    return AlertDialog(
      title: Text(widget.existing == null ? 'Create Goal' : 'Edit Goal'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Goal title',
                    hintText: 'e.g., Build a 30-day meditation habit',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Goal title is required.'
                      : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _targetCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Target'),
                        validator: (v) {
                          final parsed = double.tryParse((v ?? '').trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Enter > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextFormField(
                        controller: _unitCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          hintText: 'days, min, glasses',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Unit required'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<GoalStatus>(
                  initialValue: _status,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Goal status'),
                  items: GoalStatus.values
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(
                            _goalStatusLabel(s),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _status = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(isDue: false),
                      icon: const Icon(Icons.event_outlined, size: 16),
                      label: Text('Start: $_startDate'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(isDue: true),
                      icon: const Icon(
                        Icons.event_available_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _dueDate == null ? 'Set due date' : 'Due: $_dueDate',
                      ),
                    ),
                    if (_dueDate != null)
                      TextButton(
                        onPressed: () => setState(() => _dueDate = null),
                        child: const Text('Clear due date'),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Contributing Habits (${_selectedHabitIds.length} selected)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                if (activeHabits.isEmpty)
                  Text(
                    'Create habits first or link them later after saving this goal.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: activeHabits
                        .map(
                          (habit) => FilterChip(
                            label: Text(
                              habit.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: _selectedHabitIds.contains(habit.id),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedHabitIds.add(habit.id);
                                } else {
                                  _selectedHabitIds.remove(habit.id);
                                }
                              });
                            },
                          ),
                        )
                        .toList(growable: false),
                  ),
              ],
            ),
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
            if (!(_formKey.currentState?.validate() ?? false)) {
              return;
            }
            Navigator.of(context).pop((
              title: _titleCtrl.text.trim(),
              description: _descCtrl.text.trim().isEmpty
                  ? null
                  : _descCtrl.text.trim(),
              targetValue: double.parse(_targetCtrl.text.trim()),
              unit: _unitCtrl.text.trim(),
              startDate: _startDate,
              dueDate: _dueDate,
              status: _status,
              linkedHabitIds: _selectedHabitIds.toList(growable: false),
            ));
          },
          child: Text(widget.existing == null ? 'Create Goal' : 'Save Changes'),
        ),
      ],
    );
  }
}

String _goalStatusLabel(GoalStatus status) {
  return switch (status) {
    GoalStatus.notStarted => 'Not Started',
    GoalStatus.active => 'Active',
    GoalStatus.completed => 'Completed',
    GoalStatus.paused => 'Paused',
    GoalStatus.archived => 'Archived',
  };
}
