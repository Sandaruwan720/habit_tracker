import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/quiet_hours_config.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/features/reminders/presentation/controllers/reminders_controller.dart';
import 'package:habitflow/services/notifications/notification_service.dart';
import 'package:material_ui/material_ui.dart';

/// Per-habit reminder scheduler & snooze controls displayed inside Habit Detail (§9.10).
class HabitRemindersCard extends ConsumerWidget {
  const HabitRemindersCard({super.key, required this.habit});

  final HabitEntity habit;

  Future<void> _openReminderDialog(
    BuildContext context,
    WidgetRef ref, {
    ReminderEntity? existing,
  }) async {
    final result = await showDialog<({String time, List<int> days})>(
      context: context,
      builder: (_) => _ReminderFormDialog(existing: existing),
    );
    if (result == null || !context.mounted) {
      return;
    }

    // Request OS notification permission contextually only when configuring a reminder.
    final syncNotifCtrl = ref.read(notificationSyncControllerProvider.notifier);
    final currentPerm = ref.read(notificationSyncControllerProvider).permission;
    if (!currentPerm.isGranted && currentPerm.canPrompt) {
      await syncNotifCtrl.requestPermission();
    }

    final ctrl = ref.read(remindersControllerProvider.notifier);
    if (existing == null) {
      await ctrl.createReminder(
        habitId: habit.id,
        reminderTime: result.time,
        daysOfWeek: result.days,
      );
    } else {
      await ctrl.updateReminder(
        existing.copyWith(reminderTime: result.time, daysOfWeek: result.days),
      );
    }
  }

  Future<void> _snooze(BuildContext context, WidgetRef ref, int minutes) async {
    final planned = await ref
        .read(remindersControllerProvider.notifier)
        .snoozeReminder(habit: habit, snoozeMinutes: minutes);
    if (!context.mounted) {
      return;
    }
    if (planned == null) {
      final err = ref.read(remindersControllerProvider).error;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not snooze reminder: $err')),
        );
      return;
    }
    final hh = planned.scheduledAt.hour.toString().padLeft(2, '0');
    final mm = planned.scheduledAt.minute.toString().padLeft(2, '0');
    final suffix = planned.deferredFromQuietHours
        ? ' (deferred after quiet hours)'
        : '';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Reminder snoozed until $hh:$mm$suffix.')),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remindersAsync = ref.watch(habitRemindersStreamProvider(habit.id));
    final notifStatus = ref.watch(notificationSyncControllerProvider);
    final colors = context.flowColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Reminders & Snooze',
          subtitle: 'Per-habit reminder times automatically skip once today is checked in and respect quiet hours.',
          trailing: FilledButton.tonalIcon(
            onPressed: () => _openReminderDialog(context, ref),
            icon: const Icon(Icons.add_alarm_outlined, size: 18),
            label: const Text('Add Reminder'),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              remindersAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => Text('Unable to load reminders: $err'),
                data: (reminders) {
                  if (reminders.isEmpty) {
                    return Text(
                      'No reminder times configured yet for "${habit.name}". Add one to receive scheduled nudges on this device.',
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: colors.textSecondary,
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < reminders.length; i++) ...[
                        _ReminderRow(
                          reminder: reminders[i],
                          onToggle: (val) => ref
                              .read(remindersControllerProvider.notifier)
                              .updateReminder(
                                reminders[i].copyWith(enabled: val),
                              ),
                          onEdit: () => _openReminderDialog(
                            context,
                            ref,
                            existing: reminders[i],
                          ),
                          onDelete: () => ref
                              .read(remindersControllerProvider.notifier)
                              .deleteReminder(reminders[i].id),
                        ),
                        if (i < reminders.length - 1)
                          Divider(
                            height: AppSpacing.md,
                            color: colors.borderSubtle,
                          ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Divider(height: 1, color: colors.borderSubtle),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Quick snooze:',
                    style: context.textTheme.labelMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  for (final mins in [15, 30, 60])
                    ActionChip(
                      avatar: const Icon(Icons.snooze_rounded, size: 16),
                      label: Text(mins == 60 ? '1h' : '${mins}m'),
                      onPressed: () => _snooze(context, ref, mins),
                    ),
                ],
              ),
              if (notifStatus.deferredForQuietHoursCount > 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${notifStatus.deferredForQuietHoursCount} upcoming notification(s) were automatically moved outside quiet hours.',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.info,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.reminder,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final ReminderEntity reminder;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  static const _dayNames = {
    1: 'Mon',
    2: 'Tue',
    3: 'Wed',
    4: 'Thu',
    5: 'Fri',
    6: 'Sat',
    7: 'Sun',
  };

  @override
  Widget build(BuildContext context) {
    final daysSummary = reminder.daysOfWeek.isEmpty
        ? 'Follows habit schedule'
        : reminder.daysOfWeek.map((d) => _dayNames[d] ?? '').join(', ');

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    reminder.reminderTime,
                    style: context.textTheme.titleMedium,
                  ),
                  StatusBadge(
                    label: reminder.timezone,
                    icon: Icons.public_outlined,
                    tone: StatusTone.neutral,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                daysSummary,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.flowColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Switch(value: reminder.enabled, onChanged: onToggle),
        IconButton(
          tooltip: 'Edit reminder',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: 'Delete reminder',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ],
    );
  }
}

class _ReminderFormDialog extends StatefulWidget {
  const _ReminderFormDialog({this.existing});

  final ReminderEntity? existing;

  @override
  State<_ReminderFormDialog> createState() => _ReminderFormDialogState();
}

class _ReminderFormDialogState extends State<_ReminderFormDialog> {
  late TimeOfDay _time;
  late Set<int> _days;

  static const List<({int day, String label})> _weekdays = [
    (day: 1, label: 'Mon'),
    (day: 2, label: 'Tue'),
    (day: 3, label: 'Wed'),
    (day: 4, label: 'Thu'),
    (day: 5, label: 'Fri'),
    (day: 6, label: 'Sat'),
    (day: 7, label: 'Sun'),
  ];

  @override
  void initState() {
    super.initState();
    final parsed = QuietHoursConfig.parseTime(
      widget.existing?.reminderTime ?? '09:00',
    );
    _time = TimeOfDay(hour: parsed.hour, minute: parsed.minute);
    _days = (widget.existing?.daysOfWeek ?? const []).toSet();
  }

  String _formattedTime() {
    final hh = _time.hour.toString().padLeft(2, '0');
    final mm = _time.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) {
      setState(() => _time = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Reminder' : 'Edit Reminder'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.access_time_rounded),
                title: const Text('Reminder time'),
                subtitle: Text(_formattedTime()),
                trailing: OutlinedButton(
                  onPressed: _pickTime,
                  child: const Text('Pick time'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Days of week (leave empty to follow habit schedule)',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: _weekdays
                    .map(
                      (item) => FilterChip(
                        label: Text(item.label),
                        selected: _days.contains(item.day),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _days.add(item.day);
                            } else {
                              _days.remove(item.day);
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
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context)
                  .pop((time: _formattedTime(), days: _days.toList()..sort())),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
