import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/domain/entities/achievement_entity.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';

/// Maps Drift table rows to pure immutable domain entities.
abstract final class DriftMappers {
  static UserProfile toUserProfile(LocalProfile row) {
    return UserProfile(
      id: row.id,
      displayName: row.displayName,
      avatarPath: row.avatarPath,
      timezone: row.timezone,
      locale: row.locale,
      weekStartsOn: row.weekStartsOn,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
    );
  }

  static UserPreferencesEntity toPreferences(UserPreferencesTableData row) {
    return UserPreferencesEntity(
      id: row.id,
      userId: row.userId,
      theme: row.theme,
      dateFormat: row.dateFormat,
      timeFormat: row.timeFormat,
      notificationsEnabled: row.notificationsEnabled,
      quietHoursJson: row.quietHoursJson,
      dailyReviewTime: row.dailyReviewTime,
      gamificationEnabled: row.gamificationEnabled,
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static HabitCategory toCategory(Category row) {
    return HabitCategory(
      id: row.id,
      userId: row.userId,
      name: row.name,
      icon: row.icon,
      color: row.color,
      sortOrder: row.sortOrder,
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static HabitRoutine toRoutine(Routine row) {
    return HabitRoutine(
      id: row.id,
      userId: row.userId,
      name: row.name,
      description: row.description,
      timeOfDay: RoutineTimeOfDay.fromValue(row.timeOfDay),
      sortOrder: row.sortOrder,
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static HabitEntity toHabit(Habit row) {
    return HabitEntity(
      id: row.id,
      userId: row.userId,
      categoryId: row.categoryId,
      routineId: row.routineId,
      name: row.name,
      description: row.description,
      icon: row.icon,
      color: row.color,
      habitType: HabitType.fromValue(row.habitType),
      behaviorDirection: BehaviorDirection.fromValue(row.behaviorDirection),
      schedule: HabitSchedule.fromJsonString(row.scheduleJson),
      targetValue: row.targetValue,
      unit: row.unit,
      dailyLimit: row.dailyLimit,
      allowMultipleLogs: row.allowMultipleLogs,
      startDate: row.startDate,
      endDate: row.endDate,
      reminderConfigJson: row.reminderConfigJson,
      notes: row.notes,
      isActive: row.isActive,
      sortOrder: row.sortOrder,
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static HabitLogEntity toHabitLog(HabitLog row) {
    return HabitLogEntity(
      id: row.id,
      userId: row.userId,
      habitId: row.habitId,
      localDate: row.localDate,
      valueNumeric: row.valueNumeric,
      durationSeconds: row.durationSeconds,
      isCompleted: row.isCompleted,
      isSkipped: row.isSkipped,
      note: row.note,
      occurredAt: row.occurredAt.toUtc(),
      operationId: row.operationId,
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static GoalEntity toGoal(Goal row) {
    return GoalEntity(
      id: row.id,
      userId: row.userId,
      title: row.title,
      description: row.description,
      targetValue: row.targetValue,
      unit: row.unit,
      startDate: row.startDate,
      dueDate: row.dueDate,
      status: GoalStatus.fromValue(row.status),
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static ReminderEntity toReminder(Reminder row) {
    return ReminderEntity(
      id: row.id,
      userId: row.userId,
      habitId: row.habitId,
      reminderTime: row.reminderTime,
      timezone: row.timezone,
      daysOfWeek: ReminderEntity.parseDaysOfWeekJson(row.daysOfWeekJson),
      enabled: row.enabled,
      version: row.version,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deletedAt: row.deletedAt?.toUtc(),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }

  static AchievementEntity toAchievement(Achievement row) {
    return AchievementEntity(
      id: row.id,
      userId: row.userId,
      achievementKey: row.achievementKey,
      earnedAt: row.earnedAt.toUtc(),
      metadata: AchievementEntity.parseMetadataJson(row.metadataJson),
      syncedAt: row.syncedAt?.toUtc(),
    );
  }
}
