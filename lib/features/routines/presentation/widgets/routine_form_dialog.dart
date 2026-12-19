import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:material_ui/material_ui.dart';

/// Result returned when the user confirms creating or editing a routine.
class RoutineFormResult {
  const RoutineFormResult({
    required this.name,
    required this.description,
    required this.timeOfDay,
  });

  final String name;
  final String description;
  final RoutineTimeOfDay timeOfDay;
}

/// Shows a lifecycle-safe dialog to create or edit a [HabitRoutine].
Future<RoutineFormResult?> showRoutineFormDialog(
  BuildContext context, {
  HabitRoutine? existing,
}) {
  return showDialog<RoutineFormResult>(
    context: context,
    builder: (dialogContext) => _RoutineFormDialog(existing: existing),
  );
}

class _RoutineFormDialog extends StatefulWidget {
  const _RoutineFormDialog({this.existing});

  final HabitRoutine? existing;

  @override
  State<_RoutineFormDialog> createState() => _RoutineFormDialogState();
}

class _RoutineFormDialogState extends State<_RoutineFormDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late RoutineTimeOfDay _timeOfDay;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _descCtrl = TextEditingController(text: widget.existing?.description ?? '');
    _timeOfDay = widget.existing?.timeOfDay ?? RoutineTimeOfDay.morning;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(isEditing ? 'Edit Routine' : 'New Routine'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Routine name',
                  hintText: 'e.g. Morning Reset',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<RoutineTimeOfDay>(
                isExpanded: true,
                initialValue: _timeOfDay,
                decoration: const InputDecoration(labelText: 'Time of day'),
                items: const [
                  DropdownMenuItem(
                    value: RoutineTimeOfDay.morning,
                    child: Text('Morning', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: RoutineTimeOfDay.afternoon,
                    child: Text('Afternoon', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: RoutineTimeOfDay.evening,
                    child: Text('Evening', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: RoutineTimeOfDay.anytime,
                    child: Text('Anytime', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: RoutineTimeOfDay.custom,
                    child: Text('Custom', overflow: TextOverflow.ellipsis),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _timeOfDay = v);
                  }
                },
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
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) {
              return;
            }
            Navigator.of(context).pop(
              RoutineFormResult(
                name: name,
                description: _descCtrl.text.trim(),
                timeOfDay: _timeOfDay,
              ),
            );
          },
          child: Text(isEditing ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}
