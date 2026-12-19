import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';
import 'package:habitflow/features/habits/presentation/controllers/habits_controller.dart';
import 'package:habitflow/features/routines/presentation/controllers/routines_controller.dart';
import 'package:habitflow/features/routines/presentation/widgets/routine_form_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Habit creation and editing wizard supporting all 5 tracking types and
/// flexible schedule rules (§9.2, §9.3).
class HabitEditorScreen extends ConsumerStatefulWidget {
  const HabitEditorScreen({super.key, this.habitId});

  final String? habitId;

  bool get isEditing => habitId != null;

  @override
  ConsumerState<HabitEditorScreen> createState() => _HabitEditorScreenState();
}

class _HabitEditorScreenState extends ConsumerState<HabitEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();
  final _targetController = TextEditingController(text: '1');
  final _unitController = TextEditingController();
  final _limitController = TextEditingController(text: '0');

  bool _hydrated = false;
  HabitEntity? _existingHabit;

  String _iconKey = 'check_circle';
  int _colorArgb = HabitVisualTokens.colors.first.argb;
  String? _categoryId;
  String? _routineId;
  HabitType _habitType = HabitType.boolean;
  BehaviorDirection _direction = BehaviorDirection.positive;
  bool _allowMultipleLogs = false;

  ScheduleRuleType _scheduleType = ScheduleRuleType.everyDay;
  Set<int> _selectedWeekdays = {1, 2, 3, 4, 5};
  Set<int> _restWeekdays = {};
  int _intervalDays = 2;
  int _intervalWeeks = 2;
  int _targetPerPeriod = 3;
  late String _startDate;
  String? _endDate;

  @override
  void initState() {
    super.initState();
    _startDate = ref.read(todayLocalDateProvider);
    if (widget.habitId != null) {
      _loadExisting();
    } else {
      _hydrated = true;
    }
  }

  Future<void> _loadExisting() async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null || widget.habitId == null) {
      setState(() => _hydrated = true);
      return;
    }
    final habit = await ref
        .read(habitLocalRepositoryProvider)
        .getHabitById(userId, widget.habitId!);
    if (!mounted) {
      return;
    }
    if (habit != null) {
      _existingHabit = habit;
      _nameController.text = habit.name;
      _descriptionController.text = habit.description ?? '';
      _notesController.text = habit.notes ?? '';
      _iconKey = habit.icon;
      _colorArgb = habit.color;
      _categoryId = habit.categoryId;
      _routineId = habit.routineId;
      _habitType = habit.habitType;
      _direction = habit.behaviorDirection;
      _allowMultipleLogs = habit.allowMultipleLogs;
      _targetController.text = (habit.targetValue ?? 1).toString();
      _unitController.text = habit.unit ?? '';
      _limitController.text = (habit.dailyLimit ?? 0).toString();
      _scheduleType = habit.schedule.type;
      if (habit.schedule.weekdays.isNotEmpty) {
        _selectedWeekdays = habit.schedule.weekdays.toSet();
      }
      _restWeekdays = habit.schedule.restWeekdays.toSet();
      _intervalDays = habit.schedule.intervalDays ?? 2;
      _intervalWeeks = habit.schedule.intervalWeeks ?? 2;
      _targetPerPeriod = habit.schedule.targetPerPeriod ?? 3;
      _startDate = habit.startDate;
      _endDate = habit.endDate;
    }
    setState(() => _hydrated = true);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    _targetController.dispose();
    _unitController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  HabitSchedule _buildSchedule() {
    final sortedDays = _selectedWeekdays.toList()..sort();
    final sortedRest = _restWeekdays.toList()..sort();
    return HabitSchedule(
      type: _scheduleType,
      weekdays:
          (_scheduleType == ScheduleRuleType.selectedWeekdays ||
              _scheduleType == ScheduleRuleType.everyNWeeks)
          ? sortedDays
          : const [],
      intervalDays: _scheduleType == ScheduleRuleType.everyNDays
          ? _intervalDays
          : null,
      intervalWeeks: _scheduleType == ScheduleRuleType.everyNWeeks
          ? _intervalWeeks
          : null,
      targetPerPeriod:
          (_scheduleType == ScheduleRuleType.timesPerWeek ||
              _scheduleType == ScheduleRuleType.timesPerMonth)
          ? _targetPerPeriod
          : null,
      restWeekdays: sortedRest,
    );
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initialStr = isStart ? _startDate : (_endDate ?? _startDate);
    final initial = LocalDateService.parseDateOnly(initialStr);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked == null) {
      return;
    }
    final formatted = LocalDateService.formatDateOnly(
      DateTime.utc(picked.year, picked.month, picked.day),
    );
    setState(() {
      if (isStart) {
        _startDate = formatted;
      } else {
        _endDate = formatted;
      }
    });
  }

  Future<void> _quickCreateCategory() async {
    final result = await showDialog<({String name, int color})>(
      context: context,
      builder: (_) => _QuickCategoryDialog(initialColor: _colorArgb),
    );
    if (result == null || result.name.isEmpty) {
      return;
    }
    final created = await ref
        .read(habitsControllerProvider.notifier)
        .createCategory(name: result.name, icon: 'folder', color: result.color);
    if (created != null && mounted) {
      setState(() => _categoryId = created.id);
    }
  }

  Future<void> _quickCreateRoutine() async {
    final result = await showRoutineFormDialog(context);
    if (result == null || result.name.isEmpty) {
      return;
    }
    final created = await ref
        .read(routinesControllerProvider.notifier)
        .createRoutine(
          name: result.name,
          description: result.description,
          timeOfDay: result.timeOfDay,
        );
    if (created != null && mounted) {
      setState(() => _routineId = created.id);
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final schedule = _buildSchedule();
    final targetVal =
        (_habitType == HabitType.count ||
            _habitType == HabitType.duration ||
            _habitType == HabitType.measurement)
        ? double.tryParse(_targetController.text.trim())
        : null;
    final limitVal = _habitType == HabitType.limit
        ? double.tryParse(_limitController.text.trim())
        : null;
    final unitText = _habitType == HabitType.duration
        ? (_unitController.text.trim().isEmpty
              ? 'min'
              : _unitController.text.trim())
        : _unitController.text.trim();

    final controller = ref.read(habitsControllerProvider.notifier);
    HabitEntity? saved;

    if (widget.isEditing && _existingHabit != null) {
      saved = await controller.updateHabit(
        _existingHabit!.copyWith(
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          notes: _notesController.text.trim(),
          icon: _iconKey,
          color: _colorArgb,
          categoryId: _categoryId,
          clearCategoryId: _categoryId == null,
          routineId: _routineId,
          clearRoutineId: _routineId == null,
          habitType: _habitType,
          behaviorDirection: _direction,
          schedule: schedule,
          targetValue: targetVal,
          unit: unitText.isEmpty ? null : unitText,
          dailyLimit: limitVal,
          allowMultipleLogs: _allowMultipleLogs,
          startDate: _startDate,
          endDate: _endDate,
          clearEndDate: _endDate == null,
        ),
      );
    } else {
      saved = await controller.createHabit(
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim(),
        notes: _notesController.text.trim(),
        icon: _iconKey,
        color: _colorArgb,
        categoryId: _categoryId,
        routineId: _routineId,
        habitType: _habitType,
        behaviorDirection: _direction,
        schedule: schedule,
        targetValue: targetVal,
        unit: unitText.isEmpty ? null : unitText,
        dailyLimit: limitVal,
        allowMultipleLogs: _allowMultipleLogs,
        startDate: _startDate,
        endDate: _endDate,
      );
    }

    if (!mounted) {
      return;
    }

    if (saved != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${saved.name} saved on this device — queued in outbox.',
            ),
          ),
        );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.habits);
      }
    } else {
      final err = ref.read(habitsControllerProvider.notifier).errorMessage;
      if (err != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hydrated) {
      return const Center(child: CircularProgressIndicator());
    }

    final categories =
        ref.watch(localCategoriesStreamProvider).asData?.value ?? const [];
    final routines =
        ref.watch(localRoutinesStreamProvider).asData?.value ?? const [];
    final isSaving = ref.watch(habitsControllerProvider).isLoading;
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    final schedulePreview = ScheduleEngine.describeSchedule(_buildSchedule());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Form(
            key: _formKey,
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
                    StatusBadge(
                      label: widget.isEditing ? 'Edit Habit' : 'New Habit',
                      icon: HabitVisualTokens.iconFor(_iconKey),
                      tone: StatusTone.brand,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                SectionHeader(
                  title: widget.isEditing ? 'Edit Habit' : 'Create a New Habit',
                  subtitle: 'Saved immediately to local SQLite and queued safely for cloud sync.',
                ),
                const SizedBox(height: AppSpacing.lg),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('1. Habit Details', style: textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _nameController,
                        enabled: !isSaving,
                        decoration: const InputDecoration(
                          labelText: 'Habit name',
                          hintText: 'e.g. Drink 8 glasses of water',
                        ),
                        validator: (v) {
                          final trimmed = v?.trim() ?? '';
                          if (trimmed.isEmpty) {
                            return 'Habit name cannot be empty.';
                          }
                          if (trimmed.length > 100) {
                            return 'Habit name must be 100 characters or fewer.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _descriptionController,
                        enabled: !isSaving,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Description (optional)',
                          hintText: 'Why this habit matters to you',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        controller: _notesController,
                        enabled: !isSaving,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Cue / personal notes (optional)',
                          hintText: 'Keep bottle on desk after breakfast',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Icon & Accent Color', style: textTheme.titleSmall),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final entry in HabitVisualTokens.icons.entries)
                            ChoiceChip(
                              avatar: Icon(entry.value.icon, size: 18),
                              label: Text(entry.value.label),
                              selected: _iconKey == entry.key,
                              onSelected: isSaving
                                  ? null
                                  : (_) => setState(() => _iconKey = entry.key),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final entry in HabitVisualTokens.colors)
                            InkWell(
                              borderRadius: BorderRadius.circular(
                                AppRadii.pill,
                              ),
                              onTap: isSaving
                                  ? null
                                  : () =>
                                        setState(() => _colorArgb = entry.argb),
                              child: Semantics(
                                label: 'Color ${entry.label}',
                                selected: _colorArgb == entry.argb,
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: Color(entry.argb),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _colorArgb == entry.argb
                                          ? colors.textPrimary
                                          : colors.borderSubtle,
                                      width: _colorArgb == entry.argb ? 3 : 1,
                                    ),
                                  ),
                                  child: _colorArgb == entry.argb
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '2. Category & Routine',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.md,
                        runSpacing: AppSpacing.md,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: DropdownButtonFormField<String?>(
                              isExpanded: true,
                              initialValue:
                                  categories.any((c) => c.id == _categoryId)
                                  ? _categoryId
                                  : null,
                              decoration: InputDecoration(
                                labelText: 'Category',
                                suffixIcon: IconButton(
                                  tooltip: 'Create new category',
                                  onPressed: _quickCreateCategory,
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(
                                    'None',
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
                              onChanged: isSaving
                                  ? null
                                  : (v) => setState(() => _categoryId = v),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: DropdownButtonFormField<String?>(
                              isExpanded: true,
                              initialValue:
                                  routines.any((r) => r.id == _routineId)
                                  ? _routineId
                                  : null,
                              decoration: InputDecoration(
                                labelText: 'Routine group',
                                suffixIcon: IconButton(
                                  tooltip: 'Create new routine',
                                  onPressed: _quickCreateRoutine,
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(
                                    'Anytime / General',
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
                              onChanged: isSaving
                                  ? null
                                  : (v) => setState(() => _routineId = v),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '3. Tracking Type & Target',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final type in HabitType.values)
                            ChoiceChip(
                              label: Text(_habitTypeLabel(type)),
                              selected: _habitType == type,
                              onSelected: isSaving
                                  ? null
                                  : (_) => setState(() {
                                      _habitType = type;
                                      if (type == HabitType.limit) {
                                        _direction = BehaviorDirection.negative;
                                      }
                                    }),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SegmentedButton<BehaviorDirection>(
                        segments: const [
                          ButtonSegment(
                            value: BehaviorDirection.positive,
                            icon: Icon(Icons.trending_up_rounded),
                            label: Text('Build Positive'),
                          ),
                          ButtonSegment(
                            value: BehaviorDirection.negative,
                            icon: Icon(Icons.trending_down_rounded),
                            label: Text('Reduce / Quit'),
                          ),
                        ],
                        selected: {_direction},
                        onSelectionChanged: (sel) {
                          if (sel.isNotEmpty) {
                            setState(() => _direction = sel.first);
                          }
                        },
                      ),
                      if (_habitType == HabitType.count ||
                          _habitType == HabitType.duration ||
                          _habitType == HabitType.measurement) ...[
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _targetController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: _habitType == HabitType.duration
                                      ? 'Target duration (minutes)'
                                      : 'Daily target',
                                ),
                                validator: (v) {
                                  final parsed = double.tryParse(
                                    v?.trim() ?? '',
                                  );
                                  if (parsed == null || parsed <= 0) {
                                    return 'Enter a number > 0.';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: TextFormField(
                                controller: _unitController,
                                decoration: InputDecoration(
                                  labelText: 'Unit',
                                  hintText: _habitType == HabitType.duration
                                      ? 'min'
                                      : (_habitType == HabitType.count
                                            ? 'glasses, pages'
                                            : 'km, kg, ml'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_habitType == HabitType.limit) ...[
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _limitController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Daily maximum limit',
                                ),
                                validator: (v) {
                                  final parsed = double.tryParse(
                                    v?.trim() ?? '',
                                  );
                                  if (parsed == null || parsed < 0) {
                                    return 'Enter 0 or greater.';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: TextFormField(
                                controller: _unitController,
                                decoration: const InputDecoration(
                                  labelText: 'Unit (optional)',
                                  hintText: 'cups, snacks',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_habitType != HabitType.boolean) ...[
                        const SizedBox(height: AppSpacing.sm),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _allowMultipleLogs,
                          onChanged: (v) =>
                              setState(() => _allowMultipleLogs = v),
                          title: const Text('Allow multiple logs per day'),
                          subtitle: const Text(
                            'Sum entries throughout the day (e.g. glasses of water or focus sessions).',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '4. Flexible Schedule',
                              style: textTheme.titleMedium,
                            ),
                          ),
                          StatusBadge(
                            label: schedulePreview,
                            icon: Icons.event_repeat_rounded,
                            tone: StatusTone.info,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          for (final rule in ScheduleRuleType.values)
                            ChoiceChip(
                              label: Text(_scheduleTypeLabel(rule)),
                              selected: _scheduleType == rule,
                              onSelected: isSaving
                                  ? null
                                  : (_) => setState(() => _scheduleType = rule),
                            ),
                        ],
                      ),
                      if (_scheduleType == ScheduleRuleType.selectedWeekdays ||
                          _scheduleType == ScheduleRuleType.everyNWeeks) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text('Scheduled Weekdays', style: textTheme.titleSmall),
                        const SizedBox(height: AppSpacing.xs),
                        _WeekdaySelector(
                          selected: _selectedWeekdays,
                          onToggle: (day) {
                            setState(() {
                              if (_selectedWeekdays.contains(day) &&
                                  _selectedWeekdays.length > 1) {
                                _selectedWeekdays = {..._selectedWeekdays}
                                  ..remove(day);
                              } else {
                                _selectedWeekdays = {..._selectedWeekdays, day};
                              }
                            });
                          },
                        ),
                      ],
                      if (_scheduleType == ScheduleRuleType.everyNDays) ...[
                        const SizedBox(height: AppSpacing.md),
                        _StepperField(
                          label: 'Repeat every N days',
                          value: _intervalDays,
                          min: 1,
                          max: 365,
                          onChanged: (v) => setState(() => _intervalDays = v),
                        ),
                      ],
                      if (_scheduleType == ScheduleRuleType.everyNWeeks) ...[
                        const SizedBox(height: AppSpacing.md),
                        _StepperField(
                          label: 'Repeat every N weeks',
                          value: _intervalWeeks,
                          min: 1,
                          max: 52,
                          onChanged: (v) => setState(() => _intervalWeeks = v),
                        ),
                      ],
                      if (_scheduleType == ScheduleRuleType.timesPerWeek) ...[
                        const SizedBox(height: AppSpacing.md),
                        _StepperField(
                          label: 'Target days per week',
                          value: _targetPerPeriod.clamp(1, 7),
                          min: 1,
                          max: 7,
                          onChanged: (v) =>
                              setState(() => _targetPerPeriod = v),
                        ),
                      ],
                      if (_scheduleType == ScheduleRuleType.timesPerMonth) ...[
                        const SizedBox(height: AppSpacing.md),
                        _StepperField(
                          label: 'Target days per month',
                          value: _targetPerPeriod.clamp(1, 31),
                          min: 1,
                          max: 31,
                          onChanged: (v) =>
                              setState(() => _targetPerPeriod = v),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Scheduled Rest Days (optional — never counted as missed)',
                        style: textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _WeekdaySelector(
                        selected: _restWeekdays,
                        onToggle: (day) {
                          setState(() {
                            if (_restWeekdays.contains(day)) {
                              _restWeekdays = {..._restWeekdays}..remove(day);
                            } else {
                              _restWeekdays = {..._restWeekdays, day};
                            }
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.md,
                        runSpacing: AppSpacing.sm,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _pickDate(isStart: true),
                            icon: const Icon(Icons.event_outlined, size: 18),
                            label: Text('Start date: $_startDate'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _pickDate(isStart: false),
                            icon: const Icon(
                              Icons.event_available_outlined,
                              size: 18,
                            ),
                            label: Text(
                              _endDate == null
                                  ? 'Add optional end date'
                                  : 'End date: $_endDate',
                            ),
                          ),
                          if (_endDate != null)
                            TextButton(
                              onPressed: () => setState(() => _endDate = null),
                              child: const Text('Clear end date'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: isSaving
                          ? null
                          : () {
                              if (context.canPop()) {
                                context.pop();
                              } else {
                                context.go(AppRoutes.habits);
                              }
                            },
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.icon(
                      onPressed: isSaving ? null : _save,
                      icon: isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(
                        widget.isEditing ? 'Save Changes' : 'Create Habit',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 64),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _habitTypeLabel(HabitType type) => switch (type) {
    HabitType.boolean => 'Yes / No',
    HabitType.count => 'Count',
    HabitType.duration => 'Duration',
    HabitType.measurement => 'Measurement',
    HabitType.limit => 'Limit / Quit',
  };

  static String _scheduleTypeLabel(ScheduleRuleType rule) => switch (rule) {
    ScheduleRuleType.everyDay => 'Every day',
    ScheduleRuleType.selectedWeekdays => 'Weekdays',
    ScheduleRuleType.everyNDays => 'Every N days',
    ScheduleRuleType.timesPerWeek => 'Times / week',
    ScheduleRuleType.timesPerMonth => 'Times / month',
    ScheduleRuleType.everyNWeeks => 'Every N weeks',
  };
}

class _WeekdaySelector extends StatelessWidget {
  const _WeekdaySelector({required this.selected, required this.onToggle});

  final Set<int> selected;
  final ValueChanged<int> onToggle;

  static const _labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (var day = 1; day <= 7; day++)
          FilterChip(
            label: Text(_labels[day - 1]),
            selected: selected.contains(day),
            onSelected: (_) => onToggle(day),
          ),
      ],
    );
  }
}

class _StepperField extends StatelessWidget {
  const _StepperField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: context.textTheme.bodyLarge)),
        IconButton(
          tooltip: 'Decrease',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: Text('$value', style: context.textTheme.titleMedium),
        ),
        IconButton(
          tooltip: 'Increase',
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

class _QuickCategoryDialog extends StatefulWidget {
  const _QuickCategoryDialog({required this.initialColor});

  final int initialColor;

  @override
  State<_QuickCategoryDialog> createState() => _QuickCategoryDialogState();
}

class _QuickCategoryDialogState extends State<_QuickCategoryDialog> {
  final _nameCtrl = TextEditingController();
  late int _selectedColor;

  @override
  void initState() {
    super.initState();
    _selectedColor = widget.initialColor;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Category'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Category name',
                  hintText: 'e.g. Health, Study, Fitness',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final entry in HabitVisualTokens.colors)
                    InkWell(
                      onTap: () => setState(() => _selectedColor = entry.argb),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: Color(entry.argb),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _selectedColor == entry.argb
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                ],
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
          onPressed: () =>
              Navigator.of(context)
                  .pop((name: _nameCtrl.text.trim(), color: _selectedColor)),
          child: const Text('Create'),
        ),
      ],
    );
  }
}
