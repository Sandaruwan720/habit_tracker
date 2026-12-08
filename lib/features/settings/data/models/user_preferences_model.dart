import '../../domain/entities/user_preferences_entity.dart';

class UserPreferencesModel extends UserPreferencesEntity {
  const UserPreferencesModel({
    required super.userId,
    super.themeMode,
    super.accentColorKey,
    super.languageCode,
    super.weekStart,
    super.use24HourFormat,
    super.dateFormat,
    super.timeZone,
    super.defaultReminderTime,
    super.dailyResetHour,
    super.weeklyTargetMode,
    super.monthlyTargetMode,
    super.defaultDashboardView,
    super.habitSortOrder,
    super.showStreaks,
    super.showProgressPercent,
    super.notificationsEnabled,
    super.dailyHabitReminders,
    super.weeklyProgressReminders,
    super.monthlyProgressSummaries,
    super.incompleteHabitReminders,
    super.streakReminders,
    super.goalAchievementNotifications,
    super.quietHoursEnabled,
    super.quietHoursStart,
    super.quietHoursEnd,
    super.notificationSound,
    super.notificationVibration,
    super.autoSyncEnabled,
    super.wifiOnlySync,
    super.appLockEnabled,
    super.biometricsEnabled,
    required super.createdAt,
    required super.updatedAt,
    super.syncPending,
    super.version,
  });

  factory UserPreferencesModel.fromEntity(UserPreferencesEntity e) =>
      UserPreferencesModel(
        userId: e.userId,
        themeMode: e.themeMode,
        accentColorKey: e.accentColorKey,
        languageCode: e.languageCode,
        weekStart: e.weekStart,
        use24HourFormat: e.use24HourFormat,
        dateFormat: e.dateFormat,
        timeZone: e.timeZone,
        defaultReminderTime: e.defaultReminderTime,
        dailyResetHour: e.dailyResetHour,
        weeklyTargetMode: e.weeklyTargetMode,
        monthlyTargetMode: e.monthlyTargetMode,
        defaultDashboardView: e.defaultDashboardView,
        habitSortOrder: e.habitSortOrder,
        showStreaks: e.showStreaks,
        showProgressPercent: e.showProgressPercent,
        notificationsEnabled: e.notificationsEnabled,
        dailyHabitReminders: e.dailyHabitReminders,
        weeklyProgressReminders: e.weeklyProgressReminders,
        monthlyProgressSummaries: e.monthlyProgressSummaries,
        incompleteHabitReminders: e.incompleteHabitReminders,
        streakReminders: e.streakReminders,
        goalAchievementNotifications: e.goalAchievementNotifications,
        quietHoursEnabled: e.quietHoursEnabled,
        quietHoursStart: e.quietHoursStart,
        quietHoursEnd: e.quietHoursEnd,
        notificationSound: e.notificationSound,
        notificationVibration: e.notificationVibration,
        autoSyncEnabled: e.autoSyncEnabled,
        wifiOnlySync: e.wifiOnlySync,
        appLockEnabled: e.appLockEnabled,
        biometricsEnabled: e.biometricsEnabled,
        createdAt: e.createdAt,
        updatedAt: e.updatedAt,
        syncPending: e.syncPending,
        version: e.version,
      );

  static bool _boolVal(Object? v, {bool fallback = false}) {
    if (v == null) return fallback;
    if (v is bool) return v;
    if (v is num) return v.toInt() == 1;
    return fallback;
  }

  factory UserPreferencesModel.fromDbMap(Map<String, Object?> map) {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    return UserPreferencesModel(
      userId: map['user_id'] as String,
      themeMode: (map['theme_mode'] as String?) ?? 'dark',
      accentColorKey: (map['accent_color_key'] as String?) ?? 'indigo',
      languageCode: (map['language_code'] as String?) ?? 'en',
      weekStart: (map['week_start'] as num?)?.toInt() ?? 1,
      use24HourFormat: _boolVal(map['use_24_hour_format']),
      dateFormat: (map['date_format'] as String?) ?? 'MMM d, y',
      timeZone: (map['time_zone'] as String?) ?? 'UTC',
      defaultReminderTime: (map['default_reminder_time'] as String?) ?? '09:00',
      dailyResetHour: (map['daily_reset_hour'] as num?)?.toInt() ?? 0,
      weeklyTargetMode: (map['weekly_target_mode'] as String?) ?? 'calendar',
      monthlyTargetMode: (map['monthly_target_mode'] as String?) ?? 'calendar',
      defaultDashboardView: (map['default_dashboard_view'] as String?) ?? 'today',
      habitSortOrder: (map['habit_sort_order'] as String?) ?? 'created_asc',
      showStreaks: _boolVal(map['show_streaks'], fallback: true),
      showProgressPercent:
          _boolVal(map['show_progress_percent'], fallback: true),
      notificationsEnabled: _boolVal(map['notifications_enabled']),
      dailyHabitReminders:
          _boolVal(map['daily_habit_reminders'], fallback: true),
      weeklyProgressReminders:
          _boolVal(map['weekly_progress_reminders'], fallback: true),
      monthlyProgressSummaries: _boolVal(map['monthly_progress_summaries']),
      incompleteHabitReminders:
          _boolVal(map['incomplete_habit_reminders'], fallback: true),
      streakReminders: _boolVal(map['streak_reminders'], fallback: true),
      goalAchievementNotifications:
          _boolVal(map['goal_achievement_notifications'], fallback: true),
      quietHoursEnabled: _boolVal(map['quiet_hours_enabled']),
      quietHoursStart: (map['quiet_hours_start'] as String?) ?? '22:00',
      quietHoursEnd: (map['quiet_hours_end'] as String?) ?? '07:00',
      notificationSound: _boolVal(map['notification_sound'], fallback: true),
      notificationVibration:
          _boolVal(map['notification_vibration'], fallback: true),
      autoSyncEnabled: _boolVal(map['auto_sync_enabled'], fallback: true),
      wifiOnlySync: _boolVal(map['wifi_only_sync']),
      appLockEnabled: _boolVal(map['app_lock_enabled']),
      biometricsEnabled: _boolVal(map['biometrics_enabled']),
      createdAt: DateTime.parse((map['created_at'] as String?) ?? nowIso),
      updatedAt: DateTime.parse((map['updated_at'] as String?) ?? nowIso),
      syncPending: _boolVal(map['sync_pending']),
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }

  factory UserPreferencesModel.fromSupabase(Map<String, dynamic> map) {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    return UserPreferencesModel(
      userId: map['user_id'] as String,
      themeMode: (map['theme_mode'] as String?) ?? 'dark',
      accentColorKey: (map['accent_color_key'] as String?) ?? 'indigo',
      languageCode: (map['language_code'] as String?) ?? 'en',
      weekStart: (map['week_start'] as num?)?.toInt() ?? 1,
      use24HourFormat: _boolVal(map['use_24_hour_format']),
      dateFormat: (map['date_format'] as String?) ?? 'MMM d, y',
      timeZone: (map['time_zone'] as String?) ?? 'UTC',
      defaultReminderTime: (map['default_reminder_time'] as String?) ?? '09:00',
      dailyResetHour: (map['daily_reset_hour'] as num?)?.toInt() ?? 0,
      weeklyTargetMode: (map['weekly_target_mode'] as String?) ?? 'calendar',
      monthlyTargetMode: (map['monthly_target_mode'] as String?) ?? 'calendar',
      defaultDashboardView: (map['default_dashboard_view'] as String?) ?? 'today',
      habitSortOrder: (map['habit_sort_order'] as String?) ?? 'created_asc',
      showStreaks: _boolVal(map['show_streaks'], fallback: true),
      showProgressPercent:
          _boolVal(map['show_progress_percent'], fallback: true),
      notificationsEnabled: _boolVal(map['notifications_enabled']),
      dailyHabitReminders:
          _boolVal(map['daily_habit_reminders'], fallback: true),
      weeklyProgressReminders:
          _boolVal(map['weekly_progress_reminders'], fallback: true),
      monthlyProgressSummaries: _boolVal(map['monthly_progress_summaries']),
      incompleteHabitReminders:
          _boolVal(map['incomplete_habit_reminders'], fallback: true),
      streakReminders: _boolVal(map['streak_reminders'], fallback: true),
      goalAchievementNotifications:
          _boolVal(map['goal_achievement_notifications'], fallback: true),
      quietHoursEnabled: _boolVal(map['quiet_hours_enabled']),
      quietHoursStart: (map['quiet_hours_start'] as String?) ?? '22:00',
      quietHoursEnd: (map['quiet_hours_end'] as String?) ?? '07:00',
      notificationSound: _boolVal(map['notification_sound'], fallback: true),
      notificationVibration:
          _boolVal(map['notification_vibration'], fallback: true),
      autoSyncEnabled: _boolVal(map['auto_sync_enabled'], fallback: true),
      wifiOnlySync: _boolVal(map['wifi_only_sync']),
      appLockEnabled: _boolVal(map['app_lock_enabled']),
      biometricsEnabled: _boolVal(map['biometrics_enabled']),
      createdAt: DateTime.parse((map['updated_at'] as String?) ?? nowIso),
      updatedAt: DateTime.parse((map['updated_at'] as String?) ?? nowIso),
      syncPending: false,
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, Object?> toDbMap() => {
        'id': userId,
        'user_id': userId,
        'theme_mode': themeMode,
        'accent_color_key': accentColorKey,
        'language_code': languageCode,
        'week_start': weekStart,
        'use_24_hour_format': use24HourFormat ? 1 : 0,
        'date_format': dateFormat,
        'time_zone': timeZone,
        'default_reminder_time': defaultReminderTime,
        'daily_reset_hour': dailyResetHour,
        'weekly_target_mode': weeklyTargetMode,
        'monthly_target_mode': monthlyTargetMode,
        'default_dashboard_view': defaultDashboardView,
        'habit_sort_order': habitSortOrder,
        'show_streaks': showStreaks ? 1 : 0,
        'show_progress_percent': showProgressPercent ? 1 : 0,
        'notifications_enabled': notificationsEnabled ? 1 : 0,
        'daily_habit_reminders': dailyHabitReminders ? 1 : 0,
        'weekly_progress_reminders': weeklyProgressReminders ? 1 : 0,
        'monthly_progress_summaries': monthlyProgressSummaries ? 1 : 0,
        'incomplete_habit_reminders': incompleteHabitReminders ? 1 : 0,
        'streak_reminders': streakReminders ? 1 : 0,
        'goal_achievement_notifications': goalAchievementNotifications ? 1 : 0,
        'quiet_hours_enabled': quietHoursEnabled ? 1 : 0,
        'quiet_hours_start': quietHoursStart,
        'quiet_hours_end': quietHoursEnd,
        'notification_sound': notificationSound ? 1 : 0,
        'notification_vibration': notificationVibration ? 1 : 0,
        'auto_sync_enabled': autoSyncEnabled ? 1 : 0,
        'wifi_only_sync': wifiOnlySync ? 1 : 0,
        'app_lock_enabled': appLockEnabled ? 1 : 0,
        'biometrics_enabled': biometricsEnabled ? 1 : 0,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_deleted': 0,
        'sync_pending': syncPending ? 1 : 0,
        'version': version,
      };

  Map<String, dynamic> toSupabaseMap({bool includeExtended = true}) {
    final map = <String, dynamic>{
      'user_id': userId,
      'theme_mode': themeMode,
      'week_start': weekStart,
      'time_zone': timeZone,
      'reminders_enabled': notificationsEnabled,
      'celebrations': goalAchievementNotifications,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
    if (includeExtended) {
      map.addAll({
        'accent_color_key': accentColorKey,
        'language_code': languageCode,
        'use_24_hour_format': use24HourFormat,
        'date_format': dateFormat,
        'default_reminder_time': defaultReminderTime,
        'daily_reset_hour': dailyResetHour,
        'weekly_target_mode': weeklyTargetMode,
        'monthly_target_mode': monthlyTargetMode,
        'default_dashboard_view': defaultDashboardView,
        'habit_sort_order': habitSortOrder,
        'show_streaks': showStreaks,
        'show_progress_percent': showProgressPercent,
        'notifications_enabled': notificationsEnabled,
        'daily_habit_reminders': dailyHabitReminders,
        'weekly_progress_reminders': weeklyProgressReminders,
        'monthly_progress_summaries': monthlyProgressSummaries,
        'incomplete_habit_reminders': incompleteHabitReminders,
        'streak_reminders': streakReminders,
        'goal_achievement_notifications': goalAchievementNotifications,
        'quiet_hours_enabled': quietHoursEnabled,
        'quiet_hours_start': quietHoursStart,
        'quiet_hours_end': quietHoursEnd,
        'notification_sound': notificationSound,
        'notification_vibration': notificationVibration,
        'auto_sync_enabled': autoSyncEnabled,
        'wifi_only_sync': wifiOnlySync,
        'app_lock_enabled': appLockEnabled,
        'biometrics_enabled': biometricsEnabled,
        'version': version,
      });
    }
    return map;
  }
}
