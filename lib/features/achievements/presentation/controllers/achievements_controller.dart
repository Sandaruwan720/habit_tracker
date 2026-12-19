import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/services/gamification_engine.dart';
import 'package:uuid/uuid.dart';

/// Reactive opt-in gamification snapshot provider (§9.11).
final gamificationSnapshotProvider = Provider<AsyncValue<GamificationSnapshot>>(
  (ref) {
    final prefsAsync = ref.watch(localPreferencesStreamProvider);
    final habitsAsync = ref.watch(localAllHabitsStreamProvider);
    final logsAsync = ref.watch(localAllLogsStreamProvider);
    final goalsAsync = ref.watch(localGoalsStreamProvider);
    final linksAsync = ref.watch(localGoalHabitLinksStreamProvider);
    final achievementsAsync = ref.watch(localAchievementsStreamProvider);
    final today = ref.watch(todayLocalDateProvider);
    final weekStartsOn = ref.watch(userWeekStartsOnProvider);

    if (habitsAsync.hasError) {
      return AsyncValue.error(habitsAsync.error!, habitsAsync.stackTrace!);
    }
    if (logsAsync.hasError) {
      return AsyncValue.error(logsAsync.error!, logsAsync.stackTrace!);
    }
    if (goalsAsync.hasError) {
      return AsyncValue.error(goalsAsync.error!, goalsAsync.stackTrace!);
    }
    if (achievementsAsync.hasError) {
      return AsyncValue.error(
        achievementsAsync.error!,
        achievementsAsync.stackTrace!,
      );
    }
    if (!habitsAsync.hasValue ||
        !logsAsync.hasValue ||
        !goalsAsync.hasValue ||
        !linksAsync.hasValue ||
        !achievementsAsync.hasValue) {
      return const AsyncValue.loading();
    }

    final enabled = prefsAsync.asData?.value?.gamificationEnabled ?? false;
    final snapshot = GamificationEngine.evaluate(
      enabled: enabled,
      habits: habitsAsync.requireValue,
      logs: logsAsync.requireValue,
      goals: goalsAsync.requireValue,
      goalHabitLinks: linksAsync.requireValue,
      storedAchievements: achievementsAsync.requireValue,
      todayLocalDate: today,
      weekStartsOn: weekStartsOn,
    );

    if (enabled && snapshot.newlyQualifiedBadgeKeys.isNotEmpty) {
      Future.microtask(
        () => ref
            .read(achievementsControllerProvider.notifier)
            .persistQualifiedBadges(snapshot.newlyQualifiedBadgeKeys),
      );
    }

    return AsyncValue.data(snapshot);
  },
);

/// Controller for optional gamification toggle, badge persistence, and custom
/// rewards backed locally by Drift + outbox (§9.11).
class AchievementsController extends Notifier<AsyncValue<void>> {
  static const Uuid _uuid = Uuid();
  final Set<String> _persistingKeys = <String>{};

  @override
  AsyncValue<void> build() => const AsyncData(null);

  String _requireUser() {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null) {
      throw const AuthenticationFailure(
        userMessage: 'Please sign in before updating rewards.',
        debugCode: 'UNAUTHENTICATED_ACHIEVEMENTS_MUTATION',
      );
    }
    return uid;
  }

  Future<void> setGamificationEnabled(bool enabled) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      final repo = ref.read(preferencesLocalRepositoryProvider);
      final prefs = await repo.getOrCreatePreferences(userId);
      await repo.savePreferences(prefs.copyWith(gamificationEnabled: enabled));
    });
    state = result;
  }

  Future<void> persistQualifiedBadges(List<String> keys) async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) {
      return;
    }
    final repo = ref.read(achievementLocalRepositoryProvider);
    for (final key in keys) {
      final token = '$userId:$key';
      if (!_persistingKeys.add(token)) {
        continue;
      }
      try {
        await repo.awardAchievementIfMissing(
          userId: userId,
          achievementKey: key,
          metadata: const {'kind': 'badge'},
        );
      } finally {
        _persistingKeys.remove(token);
      }
    }
  }

  Future<bool> createCustomReward({
    required String title,
    required int pointsCost,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty || pointsCost <= 0) {
      return false;
    }
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      final key = 'custom_reward:${_uuid.v4()}';
      await ref
          .read(achievementLocalRepositoryProvider)
          .saveAchievementRecord(
            userId: userId,
            achievementKey: key,
            metadata: {
              'kind': 'custom_reward',
              'title': trimmed,
              'points_cost': pointsCost,
              'archived': false,
            },
          );
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> claimCustomReward(CustomRewardItem reward) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(achievementLocalRepositoryProvider)
          .saveAchievementRecord(
            userId: userId,
            achievementKey: reward.achievementKey,
            earnedAt: reward.createdAt,
            metadata: {
              'kind': 'custom_reward',
              'title': reward.title,
              'points_cost': reward.pointsCost,
              'claimed_at': DateTime.now().toUtc().toIso8601String(),
              'archived': false,
            },
          );
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> archiveCustomReward(CustomRewardItem reward) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(achievementLocalRepositoryProvider)
          .saveAchievementRecord(
            userId: userId,
            achievementKey: reward.achievementKey,
            earnedAt: reward.createdAt,
            metadata: {
              'kind': 'custom_reward',
              'title': reward.title,
              'points_cost': reward.pointsCost,
              if (reward.claimedAt != null)
                'claimed_at': reward.claimedAt!.toUtc().toIso8601String(),
              'archived': true,
            },
          );
    });
    state = result;
    return !result.hasError;
  }
}

final achievementsControllerProvider =
    NotifierProvider<AchievementsController, AsyncValue<void>>(
      AchievementsController.new,
    );
