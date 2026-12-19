import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/achievement_entity.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';

@immutable
class GamificationBadgeDefinition {
  const GamificationBadgeDefinition({
    required this.key,
    required this.title,
    required this.description,
    required this.iconKey,
    required this.pointsBonus,
  });

  final String key;
  final String title;
  final String description;
  final String iconKey;
  final int pointsBonus;
}

@immutable
class EvaluatedBadgeStatus {
  const EvaluatedBadgeStatus({
    required this.definition,
    required this.isEarned,
    this.earnedAt,
  });

  final GamificationBadgeDefinition definition;
  final bool isEarned;
  final DateTime? earnedAt;
}

@immutable
class CustomRewardItem {
  const CustomRewardItem({
    required this.achievementKey,
    required this.title,
    required this.pointsCost,
    required this.createdAt,
    this.claimedAt,
    this.archived = false,
  });

  final String achievementKey;
  final String title;
  final int pointsCost;
  final DateTime createdAt;
  final DateTime? claimedAt;
  final bool archived;

  bool get isClaimed => claimedAt != null;
}

@immutable
class GamificationSnapshot {
  const GamificationSnapshot({
    required this.enabled,
    required this.totalPoints,
    required this.spentPoints,
    required this.availablePoints,
    required this.level,
    required this.levelTitle,
    required this.pointsIntoCurrentLevel,
    required this.pointsPerLevel,
    required this.badges,
    required this.customRewards,
    required this.newlyQualifiedBadgeKeys,
  });

  final bool enabled;
  final int totalPoints;
  final int spentPoints;
  final int availablePoints;
  final int level;
  final String levelTitle;
  final int pointsIntoCurrentLevel;
  final int pointsPerLevel;
  final List<EvaluatedBadgeStatus> badges;
  final List<CustomRewardItem> customRewards;
  final List<String> newlyQualifiedBadgeKeys;

  int get earnedBadgeCount => badges.where((b) => b.isEarned).length;
}

/// Optional positive-only gamification engine (§9.11).
/// Never removes points or shames missed habits; users can toggle it off
/// completely at any time.
abstract final class GamificationEngine {
  static const int pointsPerCompletion = 10;
  static const int pointsPerCompletedGoal = 25;
  static const int pointsPerLevel = 100;

  static const List<GamificationBadgeDefinition> badgeCatalog = [
    GamificationBadgeDefinition(
      key: 'first_step',
      title: 'First Step',
      description: 'Record your first completed habit check-in.',
      iconKey: 'check_circle',
      pointsBonus: 15,
    ),
    GamificationBadgeDefinition(
      key: 'streak_3',
      title: '3-Day Momentum',
      description: 'Build a 3-period schedule-aware streak on any habit.',
      iconKey: 'directions_run',
      pointsBonus: 20,
    ),
    GamificationBadgeDefinition(
      key: 'streak_7',
      title: 'Weekly Rhythm',
      description: 'Maintain a 7-period schedule-aware streak on any habit.',
      iconKey: 'fitness_center',
      pointsBonus: 35,
    ),
    GamificationBadgeDefinition(
      key: 'streak_30',
      title: 'Steady Craft',
      description: 'Reach a 30-period best streak on any habit.',
      iconKey: 'self_improvement',
      pointsBonus: 75,
    ),
    GamificationBadgeDefinition(
      key: 'completions_10',
      title: 'Ten Check-ins',
      description: 'Complete 10 habit check-ins across your routines.',
      iconKey: 'water_drop',
      pointsBonus: 20,
    ),
    GamificationBadgeDefinition(
      key: 'completions_50',
      title: 'Fifty Check-ins',
      description: 'Complete 50 habit check-ins over time.',
      iconKey: 'menu_book',
      pointsBonus: 50,
    ),
    GamificationBadgeDefinition(
      key: 'goal_planner',
      title: 'Intentional Goal',
      description: 'Create a goal linked to one or more habits.',
      iconKey: 'edit_note',
      pointsBonus: 15,
    ),
    GamificationBadgeDefinition(
      key: 'goal_achiever',
      title: 'Milestone Reached',
      description: 'Complete your first long-term goal.',
      iconKey: 'favorite',
      pointsBonus: 50,
    ),
  ];

  static GamificationSnapshot evaluate({
    required bool enabled,
    required List<HabitEntity> habits,
    required List<HabitLogEntity> logs,
    required List<GoalEntity> goals,
    required Map<String, List<String>> goalHabitLinks,
    required List<AchievementEntity> storedAchievements,
    required String todayLocalDate,
    int weekStartsOn = DateTime.monday,
  }) {
    final storedByKey = <String, AchievementEntity>{
      for (final a in storedAchievements) a.achievementKey: a,
    };

    // Completed habit-days deduplicated by (habitId, localDate) so positive
    // progress is additive and never penalized for missed or skipped days.
    final completedKeys = <String>{};
    for (final log in logs) {
      if (!log.isDeleted && log.isCompleted && !log.isSkipped) {
        completedKeys.add('${log.habitId}:${log.localDate}');
      }
    }
    final completedCount = completedKeys.length;

    var bestStreak = 0;
    for (final habit in habits) {
      if (habit.isDeleted) continue;
      final habitLogs = logs
          .where((l) => !l.isDeleted && l.habitId == habit.id)
          .toList(growable: false);
      final streak = HabitProgressCalculator.calculateStreak(
        habit: habit,
        habitLogs: habitLogs,
        asOfLocalDate: todayLocalDate,
        weekStartsOn: weekStartsOn,
      );
      if (streak.bestStreak > bestStreak) {
        bestStreak = streak.bestStreak;
      }
    }

    final activeOrCompletedGoals = goals.where((g) => g.deletedAt == null);
    final completedGoalsCount = activeOrCompletedGoals
        .where((g) => g.status == GoalStatus.completed)
        .length;
    final hasLinkedGoal = activeOrCompletedGoals.any(
      (g) => (goalHabitLinks[g.id] ?? const []).isNotEmpty,
    );

    final qualifiedKeys = <String>{
      if (completedCount >= 1) 'first_step',
      if (bestStreak >= 3) 'streak_3',
      if (bestStreak >= 7) 'streak_7',
      if (bestStreak >= 30) 'streak_30',
      if (completedCount >= 10) 'completions_10',
      if (completedCount >= 50) 'completions_50',
      if (hasLinkedGoal) 'goal_planner',
      if (completedGoalsCount >= 1) 'goal_achiever',
    };

    final badges = <EvaluatedBadgeStatus>[];
    final newlyQualified = <String>[];
    var badgeBonusPoints = 0;

    for (final def in badgeCatalog) {
      final stored = storedByKey[def.key];
      final earned = stored != null || qualifiedKeys.contains(def.key);
      if (earned) {
        badgeBonusPoints += def.pointsBonus;
      }
      if (stored == null && qualifiedKeys.contains(def.key)) {
        newlyQualified.add(def.key);
      }
      badges.add(
        EvaluatedBadgeStatus(
          definition: def,
          isEarned: earned,
          earnedAt: stored?.earnedAt,
        ),
      );
    }

    final customRewards = <CustomRewardItem>[];
    var spentPoints = 0;
    for (final record in storedAchievements) {
      if (!record.isCustomReward || record.isArchived) {
        continue;
      }
      final title = (record.metadata['title'] ?? 'Custom Reward').toString();
      final costRaw = record.metadata['points_cost'];
      final cost = costRaw is num ? costRaw.toInt().clamp(1, 100000) : 50;
      final claimedStr = record.metadata['claimed_at']?.toString();
      final claimedAt = claimedStr == null
          ? null
          : DateTime.tryParse(claimedStr)?.toUtc();
      if (claimedAt != null) {
        spentPoints += cost;
      }
      customRewards.add(
        CustomRewardItem(
          achievementKey: record.achievementKey,
          title: title,
          pointsCost: cost,
          createdAt: record.earnedAt,
          claimedAt: claimedAt,
          archived: false,
        ),
      );
    }

    final totalPoints =
        (completedCount * pointsPerCompletion) +
        (completedGoalsCount * pointsPerCompletedGoal) +
        badgeBonusPoints;
    final availablePoints = (totalPoints - spentPoints).clamp(0, totalPoints);
    final level = 1 + (totalPoints ~/ pointsPerLevel);
    final intoLevel = totalPoints % pointsPerLevel;

    return GamificationSnapshot(
      enabled: enabled,
      totalPoints: totalPoints,
      spentPoints: spentPoints,
      availablePoints: availablePoints,
      level: level,
      levelTitle: _titleForLevel(level),
      pointsIntoCurrentLevel: intoLevel,
      pointsPerLevel: pointsPerLevel,
      badges: badges,
      customRewards: customRewards,
      newlyQualifiedBadgeKeys: newlyQualified,
    );
  }

  static String _titleForLevel(int level) {
    if (level >= 10) return 'Steady Master';
    if (level >= 6) return 'Dedicated Builder';
    if (level >= 3) return 'Consistent Rhythm';
    return 'Calm Starter';
  }
}
