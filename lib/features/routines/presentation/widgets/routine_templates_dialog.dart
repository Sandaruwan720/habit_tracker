import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/domain/services/routine_templates.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';
import 'package:material_ui/material_ui.dart';

typedef RoutineTemplateSelectionResult = ({
  RoutineTemplate template,
  Set<String> selectedHabitSpecIds,
});

/// Lets the user browse starter templates (Study, Fitness, Reading, Hydration,
/// Mindfulness, Sleep), preview and toggle individual habits, and apply them
/// without overwriting any existing user habits (§9.9).
Future<RoutineTemplateSelectionResult?> showRoutineTemplatesDialog(
  BuildContext context,
) {
  return showDialog<RoutineTemplateSelectionResult>(
    context: context,
    builder: (_) => const _RoutineTemplatesDialog(),
  );
}

class _RoutineTemplatesDialog extends StatefulWidget {
  const _RoutineTemplatesDialog();

  @override
  State<_RoutineTemplatesDialog> createState() =>
      _RoutineTemplatesDialogState();
}

class _RoutineTemplatesDialogState extends State<_RoutineTemplatesDialog> {
  RoutineTemplate _selected = RoutineTemplates.all.first;
  late Set<String> _selectedHabitIds = _selected.habits
      .map((h) => h.id)
      .toSet();

  void _selectTemplate(RoutineTemplate template) {
    setState(() {
      _selected = template;
      _selectedHabitIds = template.habits.map((h) => h.id).toSet();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final accent = HabitVisualTokens.colorFor(_selected.accentColor);

    return AlertDialog(
      title: const Text('Starter Routine Templates'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colors.infoSoft,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Text(
                  'Applying a template adds a new routine and creates only the selected starter habits. Your existing routines and habits are never overwritten.',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.info,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: RoutineTemplates.all
                    .map((template) {
                      final isSelected = template.id == _selected.id;
                      return ChoiceChip(
                        avatar: Icon(
                          HabitVisualTokens.iconFor(template.iconKey),
                          size: 16,
                          color: HabitVisualTokens.colorFor(
                            template.accentColor,
                          ),
                        ),
                        label: Text(template.name),
                        selected: isSelected,
                        onSelected: (_) => _selectTemplate(template),
                      );
                    })
                    .toList(growable: false),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Icon(
                    HabitVisualTokens.iconFor(_selected.iconKey),
                    color: accent,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '${_selected.name} Template',
                      style: context.textTheme.titleMedium,
                    ),
                  ),
                  StatusBadge(
                    label: _selected.timeOfDay.value.toUpperCase(),
                    icon: Icons.schedule_rounded,
                    tone: StatusTone.brand,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                _selected.subtitle,
                style: context.textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Preview habits to include (${_selectedHabitIds.length}/${_selected.habits.length}):',
                style: context.textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              ..._selected.habits.map((spec) {
                final checked = _selectedHabitIds.contains(spec.id);
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: checked,
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _selectedHabitIds.add(spec.id);
                      } else {
                        _selectedHabitIds.remove(spec.id);
                      }
                    });
                  },
                  title: Text(spec.name),
                  subtitle: Text(
                    '${spec.description} • ${ScheduleEngine.describeSchedule(spec.schedule)}'
                    '${spec.targetValue != null ? ' • Target: ${spec.targetValue!.round()} ${spec.unit ?? ''}' : ''}'
                    '${spec.dailyLimit != null ? ' • Limit: ${spec.dailyLimit!.round()} ${spec.unit ?? ''}' : ''}',
                  ),
                  secondary: Icon(
                    HabitVisualTokens.iconFor(spec.icon),
                    color: HabitVisualTokens.colorFor(spec.color),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _selectedHabitIds.isEmpty
              ? null
              : () => Navigator.of(context).pop((
                  template: _selected,
                  selectedHabitSpecIds: Set<String>.from(_selectedHabitIds),
                )),
          icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
          label: Text('Apply ${_selected.name}'),
        ),
      ],
    );
  }
}
