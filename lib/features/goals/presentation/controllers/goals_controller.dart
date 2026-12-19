import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/goal_progress_calculator.dart';
import 'package:habitflow/services/notifications/notification_service.dart';

class GoalStatusFilterController extends Notifier<GoalStatus?> {
  @override
  GoalStatus? build() => null;

  void selectStatus(GoalStatus? status) => state = status;
}

final goalStatusFilterProvider =
    NotifierProvider<GoalStatusFilterController, GoalStatus?>(
      GoalStatusFilterController.new,
    );

/// Reactive evaluated progress summaries for all goals owned by the signed-in
/// user (§9.8).
final goalsOverviewProvider = Provider<AsyncValue<List<GoalProgressSummary>>>((
  ref,
) {
  final goalsAsync = ref.watch(localGoalsStreamProvider);
  final linksAsync = ref.watch(localGoalHabitLinksStreamProvider);
  final habitsAsync = ref.watch(localAllHabitsStreamProvider);
  final logsAsync = ref.watch(localAllLogsStreamProvider);
  final today = ref.watch(todayLocalDateProvider);

  if (goalsAsync.hasError) {
    return AsyncValue.error(goalsAsync.error!, goalsAsync.stackTrace!);
  }
  if (linksAsync.hasError) {
    return AsyncValue.error(linksAsync.error!, linksAsync.stackTrace!);
  }
  if (habitsAsync.hasError) {
    return AsyncValue.error(habitsAsync.error!, habitsAsync.stackTrace!);
  }
  if (logsAsync.hasError) {
    return AsyncValue.error(logsAsync.error!, logsAsync.stackTrace!);
  }
  if (!goalsAsync.hasValue ||
      !linksAsync.hasValue ||
      !habitsAsync.hasValue ||
      !logsAsync.hasValue) {
    return const AsyncValue.loading();
  }

  final goals = goalsAsync.requireValue;
  final links = linksAsync.requireValue;
  final habitsById = <String, HabitEntity>{
    for (final h in habitsAsync.requireValue)
      if (!h.isDeleted) h.id: h,
  };
  final logs = logsAsync.requireValue;

  final summaries = goals
      .map((goal) {
        final linkedIds = links[goal.id] ?? const <String>[];
        final linkedHabits = linkedIds
            .map((id) => habitsById[id])
            .whereType<HabitEntity>()
            .toList(growable: false);
        return GoalProgressCalculator.evaluate(
          goal: goal,
          linkedHabits: linkedHabits,
          allLogs: logs,
          todayLocalDate: today,
        );
      })
      .toList(growable: false);

  return AsyncValue.data(summaries);
});

/// Controller for local-first Goal CRUD, habit linking, and milestone notifications (§9.8).
class GoalsController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  String _requireUser() {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null) {
      throw const AuthenticationFailure(
        userMessage: 'Please sign in before managing goals.',
        debugCode: 'UNAUTHENTICATED_GOAL_MUTATION',
      );
    }
    return uid;
  }

  Future<GoalEntity?> createGoal({
    required String title,
    String? description,
    required double targetValue,
    required String unit,
    required String startDate,
    String? dueDate,
    GoalStatus status = GoalStatus.active,
    List<String> linkedHabitIds = const [],
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final repo = ref.read(goalLocalRepositoryProvider);
      final created = await repo.createGoal(
        userId: userId,
        title: title,
        description: description,
        targetValue: targetValue,
        unit: unit,
        startDate: startDate,
        dueDate: dueDate,
        status: status,
      );
      for (final habitId in linkedHabitIds.toSet()) {
        await repo.linkHabitToGoal(
          userId: userId,
          goalId: created.id,
          habitId: habitId,
        );
      }
      state = const AsyncData(null);
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<GoalEntity?> updateGoal({
    required GoalEntity goal,
    required List<String> linkedHabitIds,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final repo = ref.read(goalLocalRepositoryProvider);
      final updated = await repo.updateGoal(goal);

      final currentLinks =
          (ref.read(localGoalHabitLinksStreamProvider).asData?.value ??
              const {})[goal.id] ??
          const <String>[];
      final currentSet = currentLinks.toSet();
      final desiredSet = linkedHabitIds.toSet();

      for (final added in desiredSet.difference(currentSet)) {
        await repo.linkHabitToGoal(
          userId: userId,
          goalId: goal.id,
          habitId: added,
        );
      }
      for (final removed in currentSet.difference(desiredSet)) {
        await repo.unlinkHabitFromGoal(
          userId: userId,
          goalId: goal.id,
          habitId: removed,
        );
      }

      state = const AsyncData(null);
      return updated;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> setGoalStatus(GoalEntity goal, GoalStatus nextStatus) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      _requireUser();
      await ref
          .read(goalLocalRepositoryProvider)
          .updateGoal(goal.copyWith(status: nextStatus));
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> deleteGoal(String goalId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(goalLocalRepositoryProvider)
          .softDeleteGoal(userId: userId, goalId: goalId);
    });
    state = result;
    return !result.hasError;
  }

  /// Checks reached goal milestones and emits a once-per-milestone celebration
  /// notification when user notifications are enabled.
  Future<int?> checkAndNotifyGoalMilestone(GoalProgressSummary summary) async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null || summary.highestMilestone <= 0) {
      return null;
    }
    final key = 'goal_milestone:${summary.goal.id}:${summary.highestMilestone}';
    final recorded = await ref
        .read(achievementLocalRepositoryProvider)
        .awardAchievementIfMissing(
          userId: userId,
          achievementKey: key,
          metadata: {
            'kind': 'goal_milestone',
            'goal_id': summary.goal.id,
            'goal_title': summary.goal.title,
            'milestone_percent': summary.highestMilestone,
          },
        );
    if (recorded == null) {
      return null;
    }

    final prefs = ref.read(localPreferencesStreamProvider).asData?.value;
    if (prefs == null || prefs.notificationsEnabled) {
      try {
        await ref
            .read(notificationServiceProvider)
            .showMilestoneNotification(
              goalId: summary.goal.id,
              goalTitle: summary.goal.title,
              milestonePercent: summary.highestMilestone,
            );
      } catch (error, stackTrace) {
        state = AsyncError(error, stackTrace);
      }
    }
    return summary.highestMilestone;
  }
}

final goalsControllerProvider =
    NotifierProvider<GoalsController, AsyncValue<void>>(GoalsController.new);
