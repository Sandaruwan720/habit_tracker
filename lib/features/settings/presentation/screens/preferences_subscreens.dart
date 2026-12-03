import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../../../core/notifications/reminder_notification_service.dart';
import '../../../../core/providers/preferences_provider.dart';
import '../../../../theme/app_colors.dart';
import '../widgets/settings_components.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final provider = context.watch<PreferencesProvider>();
    final prefs = provider.preferences;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Appearance',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SettingsSectionHeader(title: 'Theme Mode'),
              SettingsSurfaceCard(
                children: [
                  _themeTile(
                    context,
                    icon: Icons.dark_mode_outlined,
                    title: 'Dark Mode',
                    subtitle: 'Low-glare dark surfaces',
                    selected: prefs.themeMode == 'dark',
                    onTap: () => provider.updatePreferences(
                      (p) => p.copyWith(themeMode: 'dark'),
                    ),
                  ),
                  _themeTile(
                    context,
                    icon: Icons.light_mode_outlined,
                    title: 'Light Mode',
                    subtitle: 'Crisp high-contrast light surfaces',
                    selected: prefs.themeMode == 'light',
                    onTap: () => provider.updatePreferences(
                      (p) => p.copyWith(themeMode: 'light'),
                    ),
                  ),
                  _themeTile(
                    context,
                    icon: Icons.brightness_auto_outlined,
                    title: 'System Default',
                    subtitle: 'Follow device appearance setting',
                    selected: prefs.themeMode == 'system',
                    onTap: () => provider.updatePreferences(
                      (p) => p.copyWith(themeMode: 'system'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Accent Color'),
              SettingsSurfaceCard(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: PreferencesProvider.accentOptions.map((opt) {
                      final active = prefs.accentColorKey == opt.key;
                      return InkWell(
                        onTap: () => provider.updatePreferences(
                          (p) => p.copyWith(accentColorKey: opt.key),
                        ),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? opt.color.withValues(alpha: 0.14)
                                : c.subtleFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: active ? opt.color : c.border,
                              width: active ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: opt.color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                opt.label,
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textPrimary,
                                  fontSize: 13,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _themeTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.appColors;
    return SettingsNavTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: selected
          ? Icon(Icons.check_circle_rounded, color: c.accent, size: 22)
          : Icon(Icons.radio_button_unchecked_rounded,
              color: c.textMuted, size: 22),
      onTap: onTap,
    );
  }
}

class DateTimePreferencesScreen extends StatelessWidget {
  const DateTimePreferencesScreen({super.key});

  static const Map<int, String> _weekDays = {
    1: 'Monday',
    6: 'Saturday',
    7: 'Sunday',
  };

  static const List<String> _dateFormats = [
    'MMM d, y',
    'dd/MM/yyyy',
    'MM/dd/yyyy',
    'yyyy-MM-dd',
  ];

  static const List<String> _timeZones = [
    'UTC',
    'Asia/Colombo',
    'America/New_York',
    'America/Los_Angeles',
    'Europe/London',
    'Europe/Berlin',
    'Asia/Tokyo',
    'Australia/Sydney',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final provider = context.watch<PreferencesProvider>();
    final prefs = provider.preferences;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Date & Time',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SettingsSectionHeader(title: 'Calendar & Formatting'),
              SettingsSurfaceCard(
                children: [
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'First Day of the Week',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<int>(
                      value: _weekDays.containsKey(prefs.weekStart)
                          ? prefs.weekStart
                          : 1,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: _weekDays.entries
                          .map((e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value,
                                    style: GoogleFonts.plusJakartaSans(
                                        color: c.textPrimary, fontSize: 13.5)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(weekStart: v),
                          );
                        }
                      },
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.schedule_rounded,
                    title: '24-Hour Time Format',
                    subtitle: prefs.use24HourFormat
                        ? 'Displaying times as 14:30'
                        : 'Displaying times as 2:30 PM',
                    value: prefs.use24HourFormat,
                    onChanged: (val) => provider.updatePreferences(
                      (p) => p.copyWith(use24HourFormat: val),
                    ),
                  ),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Date Display Format',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<String>(
                      value: _dateFormats.contains(prefs.dateFormat)
                          ? prefs.dateFormat
                          : _dateFormats.first,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: _dateFormats
                          .map((f) => DropdownMenuItem(
                                value: f,
                                child: Text(f,
                                    style: GoogleFonts.plusJakartaSans(
                                        color: c.textPrimary, fontSize: 13.5)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(dateFormat: v),
                          );
                        }
                      },
                    ),
                  ),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Time Zone',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<String>(
                      value: _timeZones.contains(prefs.timeZone)
                          ? prefs.timeZone
                          : 'UTC',
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: _timeZones
                          .map((tz) => DropdownMenuItem(
                                value: tz,
                                child: Text(tz,
                                    style: GoogleFonts.plusJakartaSans(
                                        color: c.textPrimary, fontSize: 13.5)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(timeZone: v),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Display formatting and week start preferences do not modify historical habit logs or completed streaks.',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HabitPreferencesScreen extends StatelessWidget {
  const HabitPreferencesScreen({super.key});

  Future<void> _pickDefaultTime(BuildContext context) async {
    final provider = context.read<PreferencesProvider>();
    final parts = provider.preferences.defaultReminderTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      await provider.updatePreferences(
        (p) => p.copyWith(defaultReminderTime: '$hh:$mm'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final provider = context.watch<PreferencesProvider>();
    final prefs = provider.preferences;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Habit Preferences',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SettingsSectionHeader(title: 'Scheduling & Reset'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.alarm_rounded,
                    title: 'Default Habit Reminder Time',
                    trailingText: prefs.defaultReminderTime,
                    onTap: () => _pickDefaultTime(context),
                  ),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Daily Reset Boundary',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: Text(
                      'Hour when the new habit day begins',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: DropdownButton<int>(
                      value: prefs.dailyResetHour,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: const [0, 3, 4, 5]
                          .map((h) => DropdownMenuItem(
                                value: h,
                                child: Text('${h.toString().padLeft(2, '0')}:00',
                                    style: GoogleFonts.plusJakartaSans(
                                        color: c.textPrimary)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(dailyResetHour: v),
                          );
                        }
                      },
                    ),
                  ),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Weekly Habit Window',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<String>(
                      value: prefs.weeklyTargetMode,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'calendar', child: Text('Calendar Week')),
                        DropdownMenuItem(value: 'rolling', child: Text('Rolling 7 Days')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(weeklyTargetMode: v),
                          );
                        }
                      },
                    ),
                  ),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Monthly Habit Window',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<String>(
                      value: prefs.monthlyTargetMode,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'calendar', child: Text('Calendar Month')),
                        DropdownMenuItem(value: 'rolling', child: Text('Rolling 30 Days')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(monthlyTargetMode: v),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Dashboard & Sorting'),
              SettingsSurfaceCard(
                children: [
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Default Landing View',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<String>(
                      value: prefs.defaultDashboardView,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'today', child: Text('Dashboard')),
                        DropdownMenuItem(value: 'habits', child: Text('Habits')),
                        DropdownMenuItem(value: 'progress', child: Text('Progress')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(defaultDashboardView: v),
                          );
                        }
                      },
                    ),
                  ),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(
                      'Habit Sort Order',
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    trailing: DropdownButton<String>(
                      value: prefs.habitSortOrder,
                      dropdownColor: c.surfaceElevated,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'created_asc', child: Text('Oldest First')),
                        DropdownMenuItem(value: 'name_asc', child: Text('Name (A–Z)')),
                        DropdownMenuItem(value: 'streak_desc', child: Text('Highest Streak')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          provider.updatePreferences(
                            (p) => p.copyWith(habitSortOrder: v),
                          );
                        }
                      },
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.local_fire_department_outlined,
                    title: 'Show Streak Counters',
                    value: prefs.showStreaks,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(showStreaks: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.donut_large_rounded,
                    title: 'Show Completion Percentages',
                    value: prefs.showProgressPercent,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(showProgressPercent: v),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NotificationsSettingsScreen extends StatelessWidget {
  const NotificationsSettingsScreen({super.key, this.reminderService});

  final ReminderNotificationService? reminderService;

  Future<void> _pickTime(
    BuildContext context, {
    required String current,
    required void Function(String hhMm) onSelected,
  }) async {
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      onSelected(
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final provider = context.watch<PreferencesProvider>();
    final prefs = provider.preferences;
    final service = reminderService ?? ReminderNotificationService();

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        title: Text(
          'Notifications & Reminders',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SettingsSurfaceCard(
                children: [
                  SettingsToggleTile(
                    icon: Icons.notifications_active_outlined,
                    title: 'Enable Reminders',
                    subtitle: prefs.notificationsEnabled
                        ? 'In-app & scheduled reminders active'
                        : 'All habit reminders paused',
                    value: prefs.notificationsEnabled,
                    onChanged: (v) async {
                      if (v) {
                        await service.requestPermission();
                      }
                      await provider.updatePreferences(
                        (p) => p.copyWith(notificationsEnabled: v),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Reminder Types'),
              SettingsSurfaceCard(
                children: [
                  SettingsToggleTile(
                    icon: Icons.today_outlined,
                    title: 'Daily Habit Reminders',
                    subtitle: 'Remind at ${prefs.defaultReminderTime}',
                    value: prefs.dailyHabitReminders,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(dailyHabitReminders: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.pending_actions_rounded,
                    title: 'Incomplete Habit Nudges',
                    value: prefs.incompleteHabitReminders,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(incompleteHabitReminders: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.local_fire_department_outlined,
                    title: 'Streak Protection Reminders',
                    value: prefs.streakReminders,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(streakReminders: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.calendar_view_week_outlined,
                    title: 'Weekly Progress Summaries',
                    value: prefs.weeklyProgressReminders,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(weeklyProgressReminders: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.calendar_month_outlined,
                    title: 'Monthly Progress Summaries',
                    value: prefs.monthlyProgressSummaries,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(monthlyProgressSummaries: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.emoji_events_outlined,
                    title: 'Goal Achievement Alerts',
                    value: prefs.goalAchievementNotifications,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(goalAchievementNotifications: v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const SettingsSectionHeader(title: 'Schedule & Quiet Hours'),
              SettingsSurfaceCard(
                children: [
                  SettingsNavTile(
                    icon: Icons.access_time_rounded,
                    title: 'Daily Reminder Time',
                    trailingText: prefs.defaultReminderTime,
                    onTap: () => _pickTime(
                      context,
                      current: prefs.defaultReminderTime,
                      onSelected: (hhMm) => provider.updatePreferences(
                        (p) => p.copyWith(defaultReminderTime: hhMm),
                      ),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.bedtime_outlined,
                    title: 'Quiet Hours',
                    subtitle: prefs.quietHoursEnabled
                        ? 'Silenced from ${prefs.quietHoursStart} to ${prefs.quietHoursEnd}'
                        : 'No quiet window set',
                    value: prefs.quietHoursEnabled,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(quietHoursEnabled: v),
                    ),
                  ),
                  if (prefs.quietHoursEnabled) ...[
                    SettingsNavTile(
                      icon: Icons.nights_stay_outlined,
                      title: 'Quiet Hours Start',
                      trailingText: prefs.quietHoursStart,
                      onTap: () => _pickTime(
                        context,
                        current: prefs.quietHoursStart,
                        onSelected: (hhMm) => provider.updatePreferences(
                          (p) => p.copyWith(quietHoursStart: hhMm),
                        ),
                      ),
                    ),
                    SettingsNavTile(
                      icon: Icons.wb_sunny_outlined,
                      title: 'Quiet Hours End',
                      trailingText: prefs.quietHoursEnd,
                      onTap: () => _pickTime(
                        context,
                        current: prefs.quietHoursEnd,
                        onSelected: (hhMm) => provider.updatePreferences(
                          (p) => p.copyWith(quietHoursEnd: hhMm),
                        ),
                      ),
                    ),
                  ],
                  SettingsToggleTile(
                    icon: Icons.volume_up_outlined,
                    title: 'Notification Sound',
                    value: prefs.notificationSound,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(notificationSound: v),
                    ),
                  ),
                  SettingsToggleTile(
                    icon: Icons.vibration_rounded,
                    title: 'Vibration',
                    value: prefs.notificationVibration,
                    onChanged: (v) => provider.updatePreferences(
                      (p) => p.copyWith(notificationVibration: v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () {
                  service.configure(
                    preferences: prefs,
                    onAlert: (alert) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${alert.title}: ${alert.body}'),
                          backgroundColor: c.accent,
                        ),
                      );
                    },
                  );
                  service.triggerTestReminder();
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  side: BorderSide(color: c.border),
                  foregroundColor: c.textPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.notifications_none_rounded),
                label: Text(
                  'Send Test Reminder',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
