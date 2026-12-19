import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/quiet_hours_config.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/features/reminders/presentation/controllers/reminders_controller.dart';
import 'package:habitflow/services/notifications/notification_service.dart';
import 'package:material_ui/material_ui.dart';

/// Settings panel for local notifications, daily review reminder, quiet hours,
/// OS permission diagnostics, and opt-in gamification (§9.10, §9.11, §9.12).
class NotificationsSettingsCard extends ConsumerWidget {
  const NotificationsSettingsCard({super.key, required this.userId});

  final String? userId;

  String _formatTimeOfDay(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _pickDailyReviewTime(
    BuildContext context,
    WidgetRef ref,
    String? currentTime,
  ) async {
    final parsed = QuietHoursConfig.parseTime(
      currentTime ?? '20:00',
      fallbackHour: 20,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: parsed.hour, minute: parsed.minute),
    );
    if (picked == null) {
      return;
    }
    await ref
        .read(remindersControllerProvider.notifier)
        .updatePreferences(dailyReviewTime: _formatTimeOfDay(picked));
  }

  Future<void> _pickQuietBoundary(
    BuildContext context,
    WidgetRef ref,
    QuietHoursConfig current, {
    required bool isStart,
  }) async {
    final parsed = QuietHoursConfig.parseTime(
      isStart ? current.startTime : current.endTime,
      fallbackHour: isStart ? 22 : 7,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: parsed.hour, minute: parsed.minute),
    );
    if (picked == null) {
      return;
    }
    final next = isStart
        ? current.copyWith(startTime: _formatTimeOfDay(picked))
        : current.copyWith(endTime: _formatTimeOfDay(picked));
    await ref
        .read(remindersControllerProvider.notifier)
        .updatePreferences(quietHours: next);
  }

  Future<void> _requestPermission(BuildContext context, WidgetRef ref) async {
    final result = await ref
        .read(notificationSyncControllerProvider.notifier)
        .requestPermission();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Notification permission: ${result.statusLabel}')),
    );
  }

  Future<void> _sendTestNotification(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      await ref.read(notificationServiceProvider).sendTestNotification();
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Test notification dispatched.')),
        );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Notification preview error: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    final prefsAsync = ref.watch(localPreferencesStreamProvider);
    final reminders =
        ref.watch(localRemindersStreamProvider).asData?.value ?? const [];
    final syncStatus = ref.watch(notificationSyncControllerProvider);
    final timezone = ref.watch(userTimezoneProvider);

    final prefs =
        prefsAsync.asData?.value ??
        UserPreferencesEntity(
          id: 'default',
          userId: userId ?? 'guest',
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
        );
    final quietHours = QuietHoursConfig.fromJsonString(prefs.quietHoursJson);
    final ctrl = ref.read(remindersControllerProvider.notifier);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: prefs.notificationsEnabled,
            onChanged: userId == null
                ? null
                : (enabled) async {
                    if (enabled &&
                        !syncStatus.permission.isGranted &&
                        syncStatus.permission.canPrompt) {
                      await ref
                          .read(notificationSyncControllerProvider.notifier)
                          .requestPermission();
                    }
                    await ctrl.updatePreferences(notificationsEnabled: enabled);
                  },
            title: const Text('Local Habit Reminders'),
            subtitle: Text(
              'Timezone: $timezone • ${reminders.where((r) => r.enabled).length} active per-habit reminder(s)',
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.surfaceMuted,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: colors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: 'Permission: ${syncStatus.permission.statusLabel}',
                      icon: syncStatus.permission.isGranted
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_paused_outlined,
                      tone: syncStatus.permission.isGranted
                          ? StatusTone.success
                          : StatusTone.warning,
                    ),
                    StatusBadge(
                      label: '${syncStatus.scheduledCount} queued locally',
                      icon: Icons.schedule_rounded,
                      tone: StatusTone.info,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  syncStatus.permission.platformDeliveryNote,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _requestPermission(context, ref),
                      icon: const Icon(Icons.security_rounded, size: 16),
                      label: const Text('Request Permission'),
                    ),
                    TextButton.icon(
                      onPressed: () => _sendTestNotification(context, ref),
                      icon: const Icon(
                        Icons.notifications_none_rounded,
                        size: 16,
                      ),
                      label: const Text('Send Test Notification'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: AppSpacing.lg, color: colors.borderSubtle),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.nightlight_outlined),
            title: const Text('Daily Review Reminder'),
            subtitle: Text(
              prefs.dailyReviewTime == null
                  ? 'Off — get a calm end-of-day reminder when scheduled habits are pending.'
                  : 'Scheduled daily at ${prefs.dailyReviewTime} ($timezone)',
            ),
            trailing: Wrap(
              spacing: AppSpacing.xs,
              children: [
                if (prefs.dailyReviewTime != null)
                  TextButton(
                    onPressed: userId == null
                        ? null
                        : () => ctrl.updatePreferences(
                            clearDailyReviewTime: true,
                          ),
                    child: const Text('Clear'),
                  ),
                OutlinedButton(
                  onPressed: userId == null
                      ? null
                      : () => _pickDailyReviewTime(
                          context,
                          ref,
                          prefs.dailyReviewTime,
                        ),
                  child: Text(
                    prefs.dailyReviewTime == null ? 'Enable' : 'Change',
                  ),
                ),
              ],
            ),
          ),
          Divider(height: AppSpacing.lg, color: colors.borderSubtle),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: quietHours.enabled,
            onChanged: userId == null
                ? null
                : (v) => ctrl.updatePreferences(
                    quietHours: quietHours.copyWith(enabled: v),
                  ),
            title: const Text('Quiet Hours'),
            subtitle: Text(
              quietHours.enabled
                  ? 'Reminders between ${quietHours.startTime} and ${quietHours.endTime} defer automatically.'
                  : 'Off — reminders trigger at their exact configured times.',
            ),
          ),
          if (quietHours.enabled)
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                OutlinedButton.icon(
                  onPressed: userId == null
                      ? null
                      : () => _pickQuietBoundary(
                          context,
                          ref,
                          quietHours,
                          isStart: true,
                        ),
                  icon: const Icon(Icons.bedtime_outlined, size: 16),
                  label: Text('Start: ${quietHours.startTime}'),
                ),
                OutlinedButton.icon(
                  onPressed: userId == null
                      ? null
                      : () => _pickQuietBoundary(
                          context,
                          ref,
                          quietHours,
                          isStart: false,
                        ),
                  icon: const Icon(Icons.wb_sunny_outlined, size: 16),
                  label: Text('End: ${quietHours.endTime}'),
                ),
              ],
            ),
          Divider(height: AppSpacing.lg, color: colors.borderSubtle),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: prefs.gamificationEnabled,
            onChanged: userId == null
                ? null
                : (v) => ctrl.updatePreferences(gamificationEnabled: v),
            title: const Text('Optional Milestones & Rewards'),
            subtitle: const Text(
              'Earn calm points and badges for completed habits without missed-day penalties.',
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go(AppRoutes.achievements),
              icon: const Icon(Icons.emoji_events_outlined, size: 16),
              label: const Text('Open Achievements & Rewards'),
            ),
          ),
        ],
      ),
    );
  }
}
