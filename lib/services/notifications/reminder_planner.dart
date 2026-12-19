import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/quiet_hours_config.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/domain/services/schedule_engine.dart';
import 'package:timezone/timezone.dart' as tz;

@immutable
class PlannedNotification {
  const PlannedNotification({
    required this.notificationId,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.payload,
    required this.channelKey,
    this.deferredFromQuietHours = false,
  });

  final int notificationId;
  final String title;
  final String body;
  final tz.TZDateTime scheduledAt;
  final String payload;
  final String channelKey;
  final bool deferredFromQuietHours;
}

/// Pure-Dart reminder schedule calculator enforcing timezone accuracy,
/// quiet hours deferral, completed-today suppression, and daily review planning (§9.10).
abstract final class ReminderPlanner {
  /// Plans upcoming local notifications across `[today .. today + horizonDays - 1]`.
  static List<PlannedNotification> buildUpcomingPlan({
    required List<ReminderEntity> reminders,
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required UserPreferencesEntity preferences,
    required String timezoneName,
    required int weekStartsOn,
    required DateTime nowUtc,
    int horizonDays = 7,
  }) {
    if (!preferences.notificationsEnabled) {
      return const [];
    }

    LocalDateService.ensureInitialized();
    final location = LocalDateService.resolveLocation(timezoneName);
    final nowLocal = tz.TZDateTime.from(nowUtc.toUtc(), location);
    final todayLocal = LocalDateService.localDateForUtc(nowUtc, timezoneName);
    final quietHours = QuietHoursConfig.fromJsonString(
      preferences.quietHoursJson,
    );

    final habitsById = <String, HabitEntity>{
      for (final h in habits)
        if (!h.isDeleted && h.isActive) h.id: h,
    };

    final planned = <PlannedNotification>[];
    final seenIds = <int>{};

    for (final reminder in reminders) {
      if (reminder.isDeleted || !reminder.enabled) {
        continue;
      }
      final habit = habitsById[reminder.habitId];
      if (habit == null) {
        continue;
      }

      final habitLogs = logs
          .where((l) => !l.isDeleted && l.habitId == habit.id)
          .toList(growable: false);
      final parsedTime = QuietHoursConfig.parseTime(reminder.reminderTime);

      for (var dayOffset = 0; dayOffset < horizonDays; dayOffset++) {
        final localDate = LocalDateService.addDays(todayLocal, dayOffset);
        final weekday = LocalDateService.weekdayOf(localDate);
        final matchesDays = reminder.daysOfWeek.isNotEmpty
            ? reminder.daysOfWeek.contains(weekday)
            : ScheduleEngine.isScheduledOn(habit, localDate);
        if (!matchesDays) {
          continue;
        }

        // Avoid notifying again for a day where the user has already completed
        // or explicitly skipped the habit (§9.10).
        final dayEval = HabitProgressCalculator.evaluateDay(
          habit: habit,
          localDate: localDate,
          habitLogs: habitLogs,
          weekStartsOn: weekStartsOn,
        );
        if (dayEval.isCompleted || dayEval.isSkipped) {
          continue;
        }

        final dateObj = LocalDateService.parseDateOnly(localDate);
        final rawCandidate = tz.TZDateTime(
          location,
          dateObj.year,
          dateObj.month,
          dateObj.day,
          parsedTime.hour,
          parsedTime.minute,
        );

        final adjusted = _applyQuietHours(
          rawCandidate,
          quietHours: quietHours,
          location: location,
        );
        if (!adjusted.time.isAfter(nowLocal)) {
          continue;
        }

        final id = stableNotificationId('habit:${reminder.id}:$localDate');
        if (!seenIds.add(id)) {
          continue;
        }
        planned.add(
          PlannedNotification(
            notificationId: id,
            title: 'Habit Reminder: ${habit.name}',
            body:
                habit.description ??
                ScheduleEngine.describeSchedule(habit.schedule),
            scheduledAt: adjusted.time,
            payload: 'habit:${habit.id}',
            channelKey: 'habitflow_reminders',
            deferredFromQuietHours: adjusted.deferred,
          ),
        );
      }
    }

    final reviewTime = preferences.dailyReviewTime?.trim();
    if (reviewTime != null && reviewTime.isNotEmpty) {
      final parsedReview = QuietHoursConfig.parseTime(
        reviewTime,
        fallbackHour: 20,
      );
      for (var dayOffset = 0; dayOffset < horizonDays; dayOffset++) {
        final localDate = LocalDateService.addDays(todayLocal, dayOffset);
        final dateObj = LocalDateService.parseDateOnly(localDate);
        final rawCandidate = tz.TZDateTime(
          location,
          dateObj.year,
          dateObj.month,
          dateObj.day,
          parsedReview.hour,
          parsedReview.minute,
        );
        final adjusted = _applyQuietHours(
          rawCandidate,
          quietHours: quietHours,
          location: location,
        );
        if (!adjusted.time.isAfter(nowLocal)) {
          continue;
        }

        // For today, avoid daily review nudge if every scheduled habit is done.
        if (dayOffset == 0 &&
            _allScheduledDoneOnDate(
              habits: habitsById.values.toList(growable: false),
              logs: logs,
              localDate: localDate,
              weekStartsOn: weekStartsOn,
            )) {
          continue;
        }

        final id = stableNotificationId('daily_review:$localDate');
        if (seenIds.add(id)) {
          planned.add(
            PlannedNotification(
              notificationId: id,
              title: 'Daily Habit Review',
              body: 'Take a quick moment to review today’s habits and celebrate your progress.',
              scheduledAt: adjusted.time,
              payload: 'daily_review',
              channelKey: 'habitflow_daily_review',
              deferredFromQuietHours: adjusted.deferred,
            ),
          );
        }
      }
    }

    planned.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return planned;
  }

  /// Plans a snoozed reminder [snoozeMinutes] in the future, deferring outside
  /// configured quiet hours when necessary.
  static PlannedNotification buildSnoozeNotification({
    required HabitEntity habit,
    required int snoozeMinutes,
    required String timezoneName,
    required String? quietHoursJson,
    required DateTime nowUtc,
  }) {
    LocalDateService.ensureInitialized();
    final location = LocalDateService.resolveLocation(timezoneName);
    final quietHours = QuietHoursConfig.fromJsonString(quietHoursJson);
    final raw = tz.TZDateTime.from(
      nowUtc.toUtc().add(Duration(minutes: snoozeMinutes.clamp(1, 720))),
      location,
    );
    final adjusted = _applyQuietHours(
      raw,
      quietHours: quietHours,
      location: location,
    );
    return PlannedNotification(
      notificationId: stableNotificationId('snooze:${habit.id}'),
      title: 'Snoozed Reminder: ${habit.name}',
      body: 'Ready when you are — tap to log today’s check-in.',
      scheduledAt: adjusted.time,
      payload: 'habit:${habit.id}',
      channelKey: 'habitflow_reminders',
      deferredFromQuietHours: adjusted.deferred,
    );
  }

  static ({tz.TZDateTime time, bool deferred}) _applyQuietHours(
    tz.TZDateTime candidate, {
    required QuietHoursConfig quietHours,
    required tz.Location location,
  }) {
    if (!quietHours.containsHourMinute(candidate.hour, candidate.minute)) {
      return (time: candidate, deferred: false);
    }
    final shifted = quietHours.deferOutOfQuietHours(
      DateTime(
        candidate.year,
        candidate.month,
        candidate.day,
        candidate.hour,
        candidate.minute,
      ),
    );
    return (
      time: tz.TZDateTime(
        location,
        shifted.year,
        shifted.month,
        shifted.day,
        shifted.hour,
        shifted.minute,
      ),
      deferred: true,
    );
  }

  static bool _allScheduledDoneOnDate({
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required String localDate,
    required int weekStartsOn,
  }) {
    var scheduled = 0;
    var doneOrSkipped = 0;
    for (final habit in habits) {
      final habitLogs = logs
          .where((l) => !l.isDeleted && l.habitId == habit.id)
          .toList(growable: false);
      final eval = HabitProgressCalculator.evaluateDay(
        habit: habit,
        localDate: localDate,
        habitLogs: habitLogs,
        weekStartsOn: weekStartsOn,
      );
      if (eval.isScheduled) {
        scheduled++;
        if (eval.isCompleted || eval.isSkipped) {
          doneOrSkipped++;
        }
      }
    }
    return scheduled > 0 && doneOrSkipped >= scheduled;
  }

  /// Deterministic positive 31-bit integer ID suitable for Android/iOS/Windows.
  static int stableNotificationId(String key) {
    var hash = 0x811C9DC5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash == 0 ? 1 : hash;
  }
}
