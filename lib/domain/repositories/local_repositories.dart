import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/daos/account_dao.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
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

/// Contract for local habit and check-in log operations backed by Drift SQLite.
abstract interface class HabitLocalRepository {
  Stream<List<HabitEntity>> watchHabits(
    String userId, {
    bool includeArchived = false,
  });

  Future<HabitEntity?> getHabitById(String userId, String habitId);

  Future<HabitEntity> createHabit({
    required String userId,
    required String name,
    String? description,
    String? categoryId,
    String? routineId,
    required String icon,
    required int color,
    required HabitType habitType,
    BehaviorDirection behaviorDirection = BehaviorDirection.positive,
    required HabitSchedule schedule,
    double? targetValue,
    String? unit,
    double? dailyLimit,
    bool allowMultipleLogs = false,
    required String startDate,
    String? endDate,
    String? notes,
  });

  Future<HabitEntity> updateHabit(HabitEntity habit);

  Future<HabitEntity> setHabitArchived({
    required String userId,
    required String habitId,
    required bool archived,
  });

  Future<void> softDeleteHabit({
    required String userId,
    required String habitId,
  });

  Future<HabitEntity> restoreHabit({
    required String userId,
    required String habitId,
  });

  Stream<List<HabitLogEntity>> watchLogsForDate(
    String userId,
    String localDate,
  );

  Future<List<HabitLogEntity>> getLogsForDate(String userId, String localDate);

  Stream<List<HabitLogEntity>> watchLogsForHabit(String userId, String habitId);

  Stream<List<HabitLogEntity>> watchLogsInRange(
    String userId,
    String startDate,
    String endDate,
  );

  Stream<List<HabitLogEntity>> watchAllLogs(String userId);

  Future<void> reorderHabits({
    required String userId,
    required List<String> orderedHabitIds,
  });

  Future<HabitLogEntity> createHabitLog({
    required String userId,
    required String habitId,
    required String localDate,
    double? valueNumeric,
    int? durationSeconds,
    required bool isCompleted,
    bool isSkipped = false,
    String? note,
    DateTime? occurredAt,
  });

  Future<HabitLogEntity> updateHabitLog(HabitLogEntity log);

  Future<void> softDeleteHabitLog({
    required String userId,
    required String logId,
  });
}

/// Contract for local categories with atomic outbox queueing.
abstract interface class CategoryLocalRepository {
  Stream<List<HabitCategory>> watchCategories(String userId);

  Future<HabitCategory> createCategory({
    required String userId,
    required String name,
    required String icon,
    required int color,
    int sortOrder = 0,
  });

  Future<HabitCategory> updateCategory(HabitCategory category);

  Future<void> softDeleteCategory({
    required String userId,
    required String categoryId,
  });
}

/// Contract for local routines with atomic outbox queueing.
abstract interface class RoutineLocalRepository {
  Stream<List<HabitRoutine>> watchRoutines(String userId);

  Future<HabitRoutine> createRoutine({
    required String userId,
    required String name,
    String? description,
    RoutineTimeOfDay timeOfDay = RoutineTimeOfDay.anytime,
    int sortOrder = 0,
  });

  Future<HabitRoutine> updateRoutine(HabitRoutine routine);

  Future<void> softDeleteRoutine({
    required String userId,
    required String routineId,
  });

  Future<void> reorderRoutines({
    required String userId,
    required List<String> orderedRoutineIds,
  });
}

/// Contract for local goals and linked habits with atomic outbox queueing.
abstract interface class GoalLocalRepository {
  Stream<List<GoalEntity>> watchGoals(String userId);

  Stream<List<String>> watchLinkedHabitIds(String userId, String goalId);

  Stream<Map<String, List<String>>> watchAllGoalHabitLinks(String userId);

  Future<GoalEntity> createGoal({
    required String userId,
    required String title,
    String? description,
    required double targetValue,
    required String unit,
    required String startDate,
    String? dueDate,
    GoalStatus status = GoalStatus.active,
  });

  Future<GoalEntity> updateGoal(GoalEntity goal);

  Future<void> softDeleteGoal({required String userId, required String goalId});

  Future<void> linkHabitToGoal({
    required String userId,
    required String goalId,
    required String habitId,
  });

  Future<void> unlinkHabitFromGoal({
    required String userId,
    required String goalId,
    required String habitId,
  });
}

/// Contract for per-habit reminders stored in Drift SQLite with atomic outbox queueing.
abstract interface class ReminderLocalRepository {
  Stream<List<ReminderEntity>> watchReminders(String userId);

  Stream<List<ReminderEntity>> watchRemindersForHabit(
    String userId,
    String habitId,
  );

  Future<ReminderEntity> createReminder({
    required String userId,
    required String habitId,
    required String reminderTime,
    required String timezone,
    List<int> daysOfWeek = const [],
    bool enabled = true,
  });

  Future<ReminderEntity> updateReminder(ReminderEntity reminder);

  Future<void> softDeleteReminder({
    required String userId,
    required String reminderId,
  });
}

/// Contract for opt-in earned achievements and custom rewards backed by Drift SQLite.
abstract interface class AchievementLocalRepository {
  Stream<List<AchievementEntity>> watchAchievements(String userId);

  Future<AchievementEntity?> awardAchievementIfMissing({
    required String userId,
    required String achievementKey,
    Map<String, dynamic> metadata = const {},
  });

  Future<AchievementEntity> saveAchievementRecord({
    required String userId,
    required String achievementKey,
    DateTime? earnedAt,
    Map<String, dynamic> metadata = const {},
  });
}

/// Contract for local user preferences with atomic outbox queueing.
abstract interface class PreferencesLocalRepository {
  Stream<UserPreferencesEntity?> watchPreferences(String userId);

  Future<UserPreferencesEntity> getOrCreatePreferences(String userId);

  Future<UserPreferencesEntity> savePreferences(
    UserPreferencesEntity preferences,
  );
}

/// Contract for inspecting durable outbox state and account-scoped storage.
abstract interface class OutboxLocalRepository {
  Stream<OutboxSummary> watchOutboxSummary(String userId);

  Stream<SyncMetadataData?> watchSyncMetadata(String userId);

  Stream<List<ConflictRecord>> watchUnresolvedConflicts(String userId);

  Stream<List<OutboxOperation>> watchRecentOperations(
    String userId, {
    int limit = 30,
  });

  Future<int> getPendingCount(String userId);

  Future<AccountStorageCounts> getStorageCounts(String userId);

  Future<void> clearAccountLocalData(
    String userId, {
    bool allowWithPendingOutbox = false,
  });
}
