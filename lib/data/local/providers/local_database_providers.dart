import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/daos/account_dao.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/repositories/drift_achievement_repository.dart';
import 'package:habitflow/data/repositories/drift_goal_repository.dart';
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/data/repositories/drift_organization_repository.dart';
import 'package:habitflow/data/repositories/drift_preferences_and_outbox_repository.dart';
import 'package:habitflow/data/repositories/drift_reminder_repository.dart';
import 'package:habitflow/domain/entities/achievement_entity.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';

/// Singleton Drift database overridden during bootstrap (or in-memory in tests).
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider must be overridden');
});

/// Active authenticated user ID used to isolate every local stream and query.
final activeUserIdProvider = Provider<String?>((ref) {
  final auth = ref.watch(currentAuthStateProvider);
  if (!auth.isAuthenticated) {
    return null;
  }
  return auth.user?.id;
});

/// Effective IANA timezone from the signed-in user's profile (defaults to UTC).
final userTimezoneProvider = Provider<String>((ref) {
  final profile = ref.watch(profileControllerProvider).asData?.value.profile;
  return profile?.timezone ?? 'UTC';
});

/// Effective week start day (`1` Monday .. `7` Sunday).
final userWeekStartsOnProvider = Provider<int>((ref) {
  final profile = ref.watch(profileControllerProvider).asData?.value.profile;
  return profile?.weekStartsOn ?? DateTime.monday;
});

/// Today's local calendar date (`YYYY-MM-DD`) in the user's configured timezone.
/// Overridable in tests for deterministic date/timezone assertions.
final todayLocalDateProvider = Provider<String>((ref) {
  final tz = ref.watch(userTimezoneProvider);
  return LocalDateService.todayLocalDate(tz);
});

final habitLocalRepositoryProvider = Provider<HabitLocalRepository>((ref) {
  return DriftHabitRepository(ref.watch(appDatabaseProvider));
});

final categoryLocalRepositoryProvider = Provider<CategoryLocalRepository>((
  ref,
) {
  return DriftCategoryRepository(ref.watch(appDatabaseProvider));
});

final routineLocalRepositoryProvider = Provider<RoutineLocalRepository>((ref) {
  return DriftRoutineRepository(ref.watch(appDatabaseProvider));
});

final goalLocalRepositoryProvider = Provider<GoalLocalRepository>((ref) {
  return DriftGoalRepository(ref.watch(appDatabaseProvider));
});

final reminderLocalRepositoryProvider = Provider<ReminderLocalRepository>((
  ref,
) {
  return DriftReminderRepository(ref.watch(appDatabaseProvider));
});

final achievementLocalRepositoryProvider = Provider<AchievementLocalRepository>(
  (ref) {
    return DriftAchievementRepository(ref.watch(appDatabaseProvider));
  },
);

final preferencesLocalRepositoryProvider = Provider<PreferencesLocalRepository>(
  (ref) {
    return DriftPreferencesRepository(ref.watch(appDatabaseProvider));
  },
);

final outboxLocalRepositoryProvider = Provider<OutboxLocalRepository>((ref) {
  return DriftOutboxRepository(ref.watch(appDatabaseProvider));
});

/// Reactive active habits stream strictly isolated to the signed-in account.
final localHabitsStreamProvider = StreamProvider<List<HabitEntity>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(habitLocalRepositoryProvider).watchHabits(userId);
});

/// Reactive active + archived habits stream for My Habits management.
final localAllHabitsStreamProvider = StreamProvider<List<HabitEntity>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref
      .watch(habitLocalRepositoryProvider)
      .watchHabits(userId, includeArchived: true);
});

/// Reactive non-deleted habit logs stream scoped to the signed-in account.
final localAllLogsStreamProvider = StreamProvider<List<HabitLogEntity>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(habitLocalRepositoryProvider).watchAllLogs(userId);
});

/// Reactive logs stream for a specific habit.
final habitLogsByIdStreamProvider =
    StreamProvider.family<List<HabitLogEntity>, String>((ref, habitId) {
      final userId = ref.watch(activeUserIdProvider);
      if (userId == null) {
        return Stream.value(const []);
      }
      return ref
          .watch(habitLocalRepositoryProvider)
          .watchLogsForHabit(userId, habitId);
    });

/// Reactive categories stream strictly isolated to the signed-in account.
final localCategoriesStreamProvider = StreamProvider<List<HabitCategory>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(categoryLocalRepositoryProvider).watchCategories(userId);
});

/// Reactive routines stream strictly isolated to the signed-in account.
final localRoutinesStreamProvider = StreamProvider<List<HabitRoutine>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(routineLocalRepositoryProvider).watchRoutines(userId);
});

/// Reactive goals stream strictly isolated to the signed-in account.
final localGoalsStreamProvider = StreamProvider<List<GoalEntity>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(goalLocalRepositoryProvider).watchGoals(userId);
});

/// Reactive map of `goalId -> [linkedHabitIds]` scoped to the active account.
final localGoalHabitLinksStreamProvider =
    StreamProvider<Map<String, List<String>>>((ref) {
      final userId = ref.watch(activeUserIdProvider);
      if (userId == null) {
        return Stream.value(const {});
      }
      return ref
          .watch(goalLocalRepositoryProvider)
          .watchAllGoalHabitLinks(userId);
    });

/// Reactive reminders stream strictly isolated to the signed-in account.
final localRemindersStreamProvider = StreamProvider<List<ReminderEntity>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(reminderLocalRepositoryProvider).watchReminders(userId);
});

/// Reactive reminders stream filtered to a specific habit.
final habitRemindersStreamProvider =
    StreamProvider.family<List<ReminderEntity>, String>((ref, habitId) {
      final userId = ref.watch(activeUserIdProvider);
      if (userId == null) {
        return Stream.value(const []);
      }
      return ref
          .watch(reminderLocalRepositoryProvider)
          .watchRemindersForHabit(userId, habitId);
    });

/// Reactive achievements & custom rewards stream scoped to the active account.
final localAchievementsStreamProvider = StreamProvider<List<AchievementEntity>>(
  (ref) {
    final userId = ref.watch(activeUserIdProvider);
    if (userId == null) {
      return Stream.value(const []);
    }
    return ref
        .watch(achievementLocalRepositoryProvider)
        .watchAchievements(userId);
  },
);

/// Reactive preferences stream strictly isolated to the signed-in account.
final localPreferencesStreamProvider = StreamProvider<UserPreferencesEntity?>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(null);
  }
  return ref.watch(preferencesLocalRepositoryProvider).watchPreferences(userId);
});

/// Reactive durable outbox counts for the signed-in user.
final outboxSummaryStreamProvider = StreamProvider<OutboxSummary>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(OutboxSummary.empty);
  }
  return ref.watch(outboxLocalRepositoryProvider).watchOutboxSummary(userId);
});

/// Reactive sync cursor, lock, and diagnostic timestamps for the active user.
final syncMetadataStreamProvider = StreamProvider<SyncMetadataData?>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(null);
  }
  return ref.watch(outboxLocalRepositoryProvider).watchSyncMetadata(userId);
});

/// Reactive list of unresolved two-device conflicts for the signed-in user.
final unresolvedConflictsStreamProvider = StreamProvider<List<ConflictRecord>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref
      .watch(outboxLocalRepositoryProvider)
      .watchUnresolvedConflicts(userId);
});

/// Reactive recent outbox items for the Settings Sync & Outbox Inspector.
final recentOutboxOperationsProvider = StreamProvider<List<OutboxOperation>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return Stream.value(const []);
  }
  return ref.watch(outboxLocalRepositoryProvider).watchRecentOperations(userId);
});

/// Storage row counts for the currently signed-in account.
final accountStorageCountsProvider = FutureProvider<AccountStorageCounts>((
  ref,
) async {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) {
    return AccountStorageCounts.empty;
  }
  ref.watch(outboxSummaryStreamProvider);
  return ref.watch(outboxLocalRepositoryProvider).getStorageCounts(userId);
});
