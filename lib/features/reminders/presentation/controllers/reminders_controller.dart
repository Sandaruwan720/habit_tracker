import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/quiet_hours_config.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/services/notifications/notification_service.dart';
import 'package:habitflow/services/notifications/reminder_planner.dart';

/// Controller for per-habit reminders, snooze scheduling, and notification /
/// quiet hours / gamification user preferences (§9.10, §9.11).
class RemindersController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  String _requireUser() {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null) {
      throw const AuthenticationFailure(
        userMessage: 'Please sign in before managing reminders.',
        debugCode: 'UNAUTHENTICATED_REMINDER_MUTATION',
      );
    }
    return uid;
  }

  Future<ReminderEntity?> createReminder({
    required String habitId,
    required String reminderTime,
    List<int> daysOfWeek = const [],
    bool enabled = true,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final timezone = ref.read(userTimezoneProvider);
      final created = await ref
          .read(reminderLocalRepositoryProvider)
          .createReminder(
            userId: userId,
            habitId: habitId,
            reminderTime: reminderTime,
            timezone: timezone,
            daysOfWeek: daysOfWeek,
            enabled: enabled,
          );
      state = const AsyncData(null);
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<ReminderEntity?> updateReminder(ReminderEntity reminder) async {
    state = const AsyncLoading();
    try {
      _requireUser();
      final updated = await ref
          .read(reminderLocalRepositoryProvider)
          .updateReminder(reminder);
      state = const AsyncData(null);
      return updated;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> deleteReminder(String reminderId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(reminderLocalRepositoryProvider)
          .softDeleteReminder(userId: userId, reminderId: reminderId);
    });
    state = result;
    return !result.hasError;
  }

  Future<PlannedNotification?> snoozeReminder({
    required HabitEntity habit,
    required int snoozeMinutes,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final prefs = await ref
          .read(preferencesLocalRepositoryProvider)
          .getOrCreatePreferences(userId);
      final timezone = ref.read(userTimezoneProvider);
      final planned = await ref
          .read(notificationServiceProvider)
          .scheduleSnooze(
            habit: habit,
            snoozeMinutes: snoozeMinutes,
            timezoneName: timezone,
            quietHoursJson: prefs.quietHoursJson,
          );
      state = const AsyncData(null);
      return planned;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<UserPreferencesEntity?> updatePreferences({
    bool? notificationsEnabled,
    QuietHoursConfig? quietHours,
    String? dailyReviewTime,
    bool clearDailyReviewTime = false,
    bool? gamificationEnabled,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final repo = ref.read(preferencesLocalRepositoryProvider);
      final current = await repo.getOrCreatePreferences(userId);
      final next = current.copyWith(
        notificationsEnabled: notificationsEnabled,
        quietHoursJson: quietHours?.toJsonString(),
        dailyReviewTime: dailyReviewTime,
        clearDailyReviewTime: clearDailyReviewTime,
        gamificationEnabled: gamificationEnabled,
      );
      final saved = await repo.savePreferences(next);
      state = const AsyncData(null);
      return saved;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }
}

final remindersControllerProvider =
    NotifierProvider<RemindersController, AsyncValue<void>>(
      RemindersController.new,
    );
