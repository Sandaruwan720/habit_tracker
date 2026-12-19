import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/goal_progress_calculator.dart';
import 'package:habitflow/features/goals/presentation/controllers/goals_controller.dart';

enum HabitStatusFilter { active, archived, all }

@immutable
class HabitFilterState {
  const HabitFilterState({
    this.status = HabitStatusFilter.active,
    this.categoryId,
    this.routineId,
    this.searchQuery = '',
  });

  final HabitStatusFilter status;
  final String? categoryId;
  final String? routineId;
  final String searchQuery;

  HabitFilterState copyWith({
    HabitStatusFilter? status,
    String? categoryId,
    bool clearCategoryId = false,
    String? routineId,
    bool clearRoutineId = false,
    String? searchQuery,
  }) {
    return HabitFilterState(
      status: status ?? this.status,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      routineId: clearRoutineId ? null : (routineId ?? this.routineId),
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class HabitFilterController extends Notifier<HabitFilterState> {
  @override
  HabitFilterState build() => const HabitFilterState();

  void setStatus(HabitStatusFilter status) =>
      state = state.copyWith(status: status);

  void setCategory(String? categoryId) => state = categoryId == null
      ? state.copyWith(clearCategoryId: true)
      : state.copyWith(categoryId: categoryId);

  void setRoutine(String? routineId) => state = routineId == null
      ? state.copyWith(clearRoutineId: true)
      : state.copyWith(routineId: routineId);

  void setSearchQuery(String query) =>
      state = state.copyWith(searchQuery: query);

  void reset() => state = const HabitFilterState();
}

final habitFilterControllerProvider =
    NotifierProvider<HabitFilterController, HabitFilterState>(
      HabitFilterController.new,
    );

/// Filtered habits derived reactively from local Drift SQLite streams.
final filteredHabitsProvider = Provider<AsyncValue<List<HabitEntity>>>((ref) {
  final habitsAsync = ref.watch(localAllHabitsStreamProvider);
  final filter = ref.watch(habitFilterControllerProvider);

  return habitsAsync.whenData((habits) {
    final query = filter.searchQuery.trim().toLowerCase();
    return habits
        .where((h) {
          switch (filter.status) {
            case HabitStatusFilter.active:
              if (!h.isActive) return false;
            case HabitStatusFilter.archived:
              if (h.isActive) return false;
            case HabitStatusFilter.all:
              break;
          }
          if (filter.categoryId != null && h.categoryId != filter.categoryId) {
            return false;
          }
          if (filter.routineId != null && h.routineId != filter.routineId) {
            return false;
          }
          if (query.isNotEmpty) {
            final matchName = h.name.toLowerCase().contains(query);
            final matchDesc = (h.description ?? '').toLowerCase().contains(
              query,
            );
            if (!matchName && !matchDesc) return false;
          }
          return true;
        })
        .toList(growable: false);
  });
});

/// Controller executing SQLite-first habit, category, and check-in mutations
/// with atomic durable outbox queueing.
class HabitsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  String _requireUser() {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null) {
      throw const AuthenticationFailure(
        userMessage: 'Please sign in before modifying habits.',
        debugCode: 'UNAUTHENTICATED_MUTATION',
      );
    }
    return uid;
  }

  Future<HabitEntity?> createHabit({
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
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final created = await ref
          .read(habitLocalRepositoryProvider)
          .createHabit(
            userId: userId,
            name: name,
            description: description,
            categoryId: categoryId,
            routineId: routineId,
            icon: icon,
            color: color,
            habitType: habitType,
            behaviorDirection: behaviorDirection,
            schedule: schedule,
            targetValue: targetValue,
            unit: unit,
            dailyLimit: dailyLimit,
            allowMultipleLogs: allowMultipleLogs,
            startDate: startDate,
            endDate: endDate,
            notes: notes,
          );
      state = const AsyncData(null);
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<HabitEntity?> updateHabit(HabitEntity habit) async {
    state = const AsyncLoading();
    try {
      _requireUser();
      final updated = await ref
          .read(habitLocalRepositoryProvider)
          .updateHabit(habit);
      state = const AsyncData(null);
      return updated;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> setArchived({
    required String habitId,
    required bool archived,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(habitLocalRepositoryProvider)
          .setHabitArchived(
            userId: userId,
            habitId: habitId,
            archived: archived,
          );
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> softDeleteHabit(String habitId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(habitLocalRepositoryProvider)
          .softDeleteHabit(userId: userId, habitId: habitId);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> restoreHabit(String habitId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(habitLocalRepositoryProvider)
          .restoreHabit(userId: userId, habitId: habitId);
    });
    state = result;
    return !result.hasError;
  }

  /// Records a habit check-in in Drift SQLite first and returns the created
  /// log ID so the UI can immediately offer an Undo action.
  Future<HabitLogEntity?> recordCheckIn({
    required HabitEntity habit,
    required String localDate,
    double? valueNumeric,
    int? durationSeconds,
    required bool isCompleted,
    bool isSkipped = false,
    String? note,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final repo = ref.read(habitLocalRepositoryProvider);

      // If multiple logs per day are disabled and an active non-skipped log
      // exists for boolean/single-entry habits, update it instead of duplicating.
      if (!habit.allowMultipleLogs && !isSkipped) {
        final existing = await repo.getLogsForDate(userId, localDate);
        final matching = existing
            .where((l) => l.habitId == habit.id && !l.isDeleted && !l.isSkipped)
            .toList();
        if (matching.isNotEmpty) {
          final current = matching.first;
          final updated = await repo.updateHabitLog(
            current.copyWith(
              valueNumeric: valueNumeric ?? current.valueNumeric,
              durationSeconds: durationSeconds ?? current.durationSeconds,
              isCompleted: isCompleted,
              isSkipped: false,
              note: note ?? current.note,
              occurredAt: DateTime.now().toUtc(),
            ),
          );
          state = const AsyncData(null);
          if (updated.isCompleted && !updated.isSkipped) {
            await _evaluateGoalMilestonesForHabit(habit.id, updated);
          }
          return updated;
        }
      }

      final created = await repo.createHabitLog(
        userId: userId,
        habitId: habit.id,
        localDate: localDate,
        valueNumeric: valueNumeric,
        durationSeconds: durationSeconds,
        isCompleted: isCompleted,
        isSkipped: isSkipped,
        note: note,
      );
      state = const AsyncData(null);
      if (created.isCompleted && !created.isSkipped) {
        await _evaluateGoalMilestonesForHabit(habit.id, created);
      }
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<void> _evaluateGoalMilestonesForHabit(
    String habitId,
    HabitLogEntity savedLog,
  ) async {
    final goals = ref.read(localGoalsStreamProvider).asData?.value;
    final links = ref.read(localGoalHabitLinksStreamProvider).asData?.value;
    if (goals == null || links == null || goals.isEmpty) {
      return;
    }

    final habits =
        ref.read(localAllHabitsStreamProvider).asData?.value ?? const [];
    final habitsById = {
      for (final h in habits)
        if (!h.isDeleted) h.id: h,
    };
    final today = ref.read(todayLocalDateProvider);
    final existingLogs =
        ref.read(localAllLogsStreamProvider).asData?.value ?? const [];
    final mergedLogs = [
      for (final log in existingLogs)
        if (log.id != savedLog.id) log,
      savedLog,
    ];

    final goalsCtrl = ref.read(goalsControllerProvider.notifier);
    for (final goal in goals) {
      final linkedIds = links[goal.id] ?? const <String>[];
      if (!linkedIds.contains(habitId)) {
        continue;
      }
      final linkedHabits = linkedIds
          .map((id) => habitsById[id])
          .whereType<HabitEntity>()
          .toList(growable: false);
      final summary = GoalProgressCalculator.evaluate(
        goal: goal,
        linkedHabits: linkedHabits,
        allLogs: mergedLogs,
        todayLocalDate: today,
      );
      if (summary.highestMilestone > 0) {
        await goalsCtrl.checkAndNotifyGoalMilestone(summary);
      }
    }
  }

  Future<bool> updateLog(HabitLogEntity log) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      _requireUser();
      await ref.read(habitLocalRepositoryProvider).updateHabitLog(log);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> undoLog(String logId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(habitLocalRepositoryProvider)
          .softDeleteHabitLog(userId: userId, logId: logId);
    });
    state = result;
    return !result.hasError;
  }

  Future<HabitCategory?> createCategory({
    required String name,
    required String icon,
    required int color,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final created = await ref
          .read(categoryLocalRepositoryProvider)
          .createCategory(userId: userId, name: name, icon: icon, color: color);
      state = const AsyncData(null);
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> deleteCategory(String categoryId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(categoryLocalRepositoryProvider)
          .softDeleteCategory(userId: userId, categoryId: categoryId);
    });
    state = result;
    return !result.hasError;
  }

  String? get errorMessage {
    final err = state.error;
    if (err == null) return null;
    if (err is AppFailure) return err.userMessage;
    return 'Unable to complete operation.';
  }
}

final habitsControllerProvider =
    NotifierProvider<HabitsController, AsyncValue<void>>(HabitsController.new);

@immutable
class ActiveDurationTimerState {
  const ActiveDurationTimerState({
    this.habitId,
    this.elapsedSeconds = 0,
    this.isRunning = false,
  });

  final String? habitId;
  final int elapsedSeconds;
  final bool isRunning;

  bool isActiveFor(String id) => habitId == id;
}

/// Interactive duration timer supporting live start/pause/reset/save (§9.4).
class DurationTimerController extends Notifier<ActiveDurationTimerState> {
  Timer? _ticker;

  @override
  ActiveDurationTimerState build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _ticker = null;
    });
    return const ActiveDurationTimerState();
  }

  void start(String habitId) {
    if (state.habitId != habitId) {
      state = ActiveDurationTimerState(
        habitId: habitId,
        elapsedSeconds: 0,
        isRunning: true,
      );
    } else {
      state = ActiveDurationTimerState(
        habitId: habitId,
        elapsedSeconds: state.elapsedSeconds,
        isRunning: true,
      );
    }
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      state = ActiveDurationTimerState(
        habitId: state.habitId,
        elapsedSeconds: state.elapsedSeconds + 1,
        isRunning: true,
      );
    });
  }

  void pause() {
    _ticker?.cancel();
    _ticker = null;
    state = ActiveDurationTimerState(
      habitId: state.habitId,
      elapsedSeconds: state.elapsedSeconds,
      isRunning: false,
    );
  }

  void reset() {
    _ticker?.cancel();
    _ticker = null;
    state = const ActiveDurationTimerState();
  }
}

final durationTimerControllerProvider =
    NotifierProvider<DurationTimerController, ActiveDurationTimerState>(
      DurationTimerController.new,
    );
