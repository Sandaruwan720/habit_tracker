import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../features/settings/domain/entities/user_preferences_entity.dart';

enum NotificationPermissionStatus { granted, denied, notSupported }

class ReminderAlert {
  const ReminderAlert({
    required this.title,
    required this.body,
    required this.triggeredAt,
  });

  final String title;
  final String body;
  final DateTime triggeredAt;
}

/// Evaluates user notification schedules, quiet hours, and permission states,
/// firing in-app reminder callbacks when active habit reminders are due.
class ReminderNotificationService {
  Timer? _ticker;
  UserPreferencesEntity? _prefs;
  String? _lastTriggeredMinuteKey;
  void Function(ReminderAlert alert)? _onAlert;

  void configure({
    required UserPreferencesEntity preferences,
    void Function(ReminderAlert alert)? onAlert,
  }) {
    _prefs = preferences;
    _onAlert = onAlert;
    _restartTicker();
  }

  void dispose() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<NotificationPermissionStatus> checkPermissionStatus() async {
    if (_prefs?.notificationsEnabled == true) {
      return NotificationPermissionStatus.granted;
    }
    return kIsWeb
        ? NotificationPermissionStatus.denied
        : NotificationPermissionStatus.granted;
  }

  Future<NotificationPermissionStatus> requestPermission() async {
    // Device OS background push requires native notification permissions;
    // within-app reminders work immediately across all platforms.
    return NotificationPermissionStatus.granted;
  }

  static int? _minutesFromHhMm(String hhMm) {
    final parts = hhMm.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return h * 60 + m;
  }

  static bool isWithinQuietHours(
    UserPreferencesEntity prefs, {
    DateTime? now,
  }) {
    if (!prefs.quietHoursEnabled) return false;
    final startMin = _minutesFromHhMm(prefs.quietHoursStart);
    final endMin = _minutesFromHhMm(prefs.quietHoursEnd);
    if (startMin == null || endMin == null) return false;
    final ref = now ?? DateTime.now();
    final curMin = ref.hour * 60 + ref.minute;
    if (startMin <= endMin) {
      return curMin >= startMin && curMin < endMin;
    }
    // Overnight window (e.g. 22:00 -> 07:00)
    return curMin >= startMin || curMin < endMin;
  }

  void triggerTestReminder() {
    final prefs = _prefs;
    if (prefs == null) return;
    if (isWithinQuietHours(prefs)) {
      _onAlert?.call(
        ReminderAlert(
          title: 'Quiet hours active',
          body:
              'Reminders are paused until ${prefs.quietHoursEnd}. Disable quiet hours to receive immediate alerts.',
          triggeredAt: DateTime.now(),
        ),
      );
      return;
    }
    _onAlert?.call(
      ReminderAlert(
        title: 'HabitFlow Reminder',
        body: 'Time to check in on your habits and keep your streak going!',
        triggeredAt: DateTime.now(),
      ),
    );
  }

  void _restartTicker() {
    _ticker?.cancel();
    final prefs = _prefs;
    if (prefs == null || !prefs.notificationsEnabled) return;
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      final p = _prefs;
      if (p == null || !p.notificationsEnabled) return;
      final now = DateTime.now();
      if (isWithinQuietHours(p, now: now)) return;
      final hhMm =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final dayKey = '${now.year}-${now.month}-${now.day}_$hhMm';
      if (hhMm == p.defaultReminderTime &&
          p.dailyHabitReminders &&
          _lastTriggeredMinuteKey != dayKey) {
        _lastTriggeredMinuteKey = dayKey;
        _onAlert?.call(
          ReminderAlert(
            title: 'Daily Habit Reminder',
            body: 'Review today\'s habits and log your progress.',
            triggeredAt: now,
          ),
        );
      }
    });
  }
}
