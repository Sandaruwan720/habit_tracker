import 'package:material_ui/material_ui.dart' show ThemeMode;

/// Persisted per-user appearance, date/time, habit, notification & security preferences.
class UserPreferencesEntity {
  const UserPreferencesEntity({
    required this.userId,
    this.themeMode = 'dark',
    this.accentColorKey = 'indigo',
    this.languageCode = 'en',
    this.weekStart = 1,
    this.use24HourFormat = false,
    this.dateFormat = 'MMM d, y',
    this.timeZone = 'UTC',
    this.defaultReminderTime = '09:00',
    this.dailyResetHour = 0,
    this.weeklyTargetMode = 'calendar',
    this.monthlyTargetMode = 'calendar',
    this.defaultDashboardView = 'today',
    this.habitSortOrder = 'created_asc',
    this.showStreaks = true,
    this.showProgressPercent = true,
    this.notificationsEnabled = false,
    this.dailyHabitReminders = true,
    this.weeklyProgressReminders = true,
    this.monthlyProgressSummaries = false,
    this.incompleteHabitReminders = true,
    this.streakReminders = true,
    this.goalAchievementNotifications = true,
    this.quietHoursEnabled = false,
    this.quietHoursStart = '22:00',
    this.quietHoursEnd = '07:00',
    this.notificationSound = true,
    this.notificationVibration = true,
    this.autoSyncEnabled = true,
    this.wifiOnlySync = false,
    this.appLockEnabled = false,
    this.biometricsEnabled = false,
    required this.createdAt,
    required this.updatedAt,
    this.syncPending = false,
    this.version = 1,
  });

  final String userId;
  final String themeMode; // 'light' | 'dark' | 'system'
  final String accentColorKey; // 'indigo' | 'emerald' | 'cyan' | 'amber' | 'rose'
  final String languageCode;
  final int weekStart; // 1 (Mon) .. 7 (Sun)
  final bool use24HourFormat;
  final String dateFormat; // 'MMM d, y' | 'dd/MM/yyyy' | 'MM/dd/yyyy' | 'yyyy-MM-dd'
  final String timeZone;
  final String defaultReminderTime; // 'HH:mm'
  final int dailyResetHour; // 0..23
  final String weeklyTargetMode; // 'calendar' | 'rolling'
  final String monthlyTargetMode; // 'calendar' | 'rolling'
  final String defaultDashboardView; // 'today' | 'habits' | 'progress'
  final String habitSortOrder; // 'created_asc' | 'name_asc' | 'priority_desc' | 'streak_desc'
  final bool showStreaks;
  final bool showProgressPercent;
  final bool notificationsEnabled;
  final bool dailyHabitReminders;
  final bool weeklyProgressReminders;
  final bool monthlyProgressSummaries;
  final bool incompleteHabitReminders;
  final bool streakReminders;
  final bool goalAchievementNotifications;
  final bool quietHoursEnabled;
  final String quietHoursStart; // 'HH:mm'
  final String quietHoursEnd; // 'HH:mm'
  final bool notificationSound;
  final bool notificationVibration;
  final bool autoSyncEnabled;
  final bool wifiOnlySync;
  final bool appLockEnabled;
  final bool biometricsEnabled;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool syncPending;
  final int version;

  ThemeMode get flutterThemeMode {
    switch (themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  factory UserPreferencesEntity.defaults(String userId) {
    final now = DateTime.now().toUtc();
    return UserPreferencesEntity(
      userId: userId,
      createdAt: now,
      updatedAt: now,
    );
  }

  UserPreferencesEntity copyWith({
    String? themeMode,
    String? accentColorKey,
    String? languageCode,
    int? weekStart,
    bool? use24HourFormat,
    String? dateFormat,
    String? timeZone,
    String? defaultReminderTime,
    int? dailyResetHour,
    String? weeklyTargetMode,
    String? monthlyTargetMode,
    String? defaultDashboardView,
    String? habitSortOrder,
    bool? showStreaks,
    bool? showProgressPercent,
    bool? notificationsEnabled,
    bool? dailyHabitReminders,
    bool? weeklyProgressReminders,
    bool? monthlyProgressSummaries,
    bool? incompleteHabitReminders,
    bool? streakReminders,
    bool? goalAchievementNotifications,
    bool? quietHoursEnabled,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? notificationSound,
    bool? notificationVibration,
    bool? autoSyncEnabled,
    bool? wifiOnlySync,
    bool? appLockEnabled,
    bool? biometricsEnabled,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? syncPending,
    int? version,
  }) {
    return UserPreferencesEntity(
      userId: userId,
      themeMode: themeMode ?? this.themeMode,
      accentColorKey: accentColorKey ?? this.accentColorKey,
      languageCode: languageCode ?? this.languageCode,
      weekStart: weekStart ?? this.weekStart,
      use24HourFormat: use24HourFormat ?? this.use24HourFormat,
      dateFormat: dateFormat ?? this.dateFormat,
      timeZone: timeZone ?? this.timeZone,
      defaultReminderTime: defaultReminderTime ?? this.defaultReminderTime,
      dailyResetHour: dailyResetHour ?? this.dailyResetHour,
      weeklyTargetMode: weeklyTargetMode ?? this.weeklyTargetMode,
      monthlyTargetMode: monthlyTargetMode ?? this.monthlyTargetMode,
      defaultDashboardView: defaultDashboardView ?? this.defaultDashboardView,
      habitSortOrder: habitSortOrder ?? this.habitSortOrder,
      showStreaks: showStreaks ?? this.showStreaks,
      showProgressPercent: showProgressPercent ?? this.showProgressPercent,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      dailyHabitReminders: dailyHabitReminders ?? this.dailyHabitReminders,
      weeklyProgressReminders:
          weeklyProgressReminders ?? this.weeklyProgressReminders,
      monthlyProgressSummaries:
          monthlyProgressSummaries ?? this.monthlyProgressSummaries,
      incompleteHabitReminders:
          incompleteHabitReminders ?? this.incompleteHabitReminders,
      streakReminders: streakReminders ?? this.streakReminders,
      goalAchievementNotifications:
          goalAchievementNotifications ?? this.goalAchievementNotifications,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      notificationSound: notificationSound ?? this.notificationSound,
      notificationVibration:
          notificationVibration ?? this.notificationVibration,
      autoSyncEnabled: autoSyncEnabled ?? this.autoSyncEnabled,
      wifiOnlySync: wifiOnlySync ?? this.wifiOnlySync,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncPending: syncPending ?? this.syncPending,
      version: version ?? this.version,
    );
  }
}
