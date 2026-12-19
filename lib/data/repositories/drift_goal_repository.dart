import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/goal_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:uuid/uuid.dart';

class DriftGoalRepository implements GoalLocalRepository {
  DriftGoalRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  @override
  Stream<List<GoalEntity>> watchGoals(String userId) {
    return _db.goalDao
        .watchActiveGoals(userId)
        .map((rows) => rows.map(DriftMappers.toGoal).toList(growable: false));
  }

  @override
  Stream<List<String>> watchLinkedHabitIds(String userId, String goalId) {
    return _db.goalDao
        .watchGoalHabits(userId, goalId)
        .map((rows) => rows.map((r) => r.habitId).toList(growable: false));
  }

  @override
  Stream<Map<String, List<String>>> watchAllGoalHabitLinks(String userId) {
    return (_db.select(_db.goalHabits)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull()))
        .watch()
        .map((rows) {
          final grouped = <String, List<String>>{};
          for (final row in rows) {
            grouped.putIfAbsent(row.goalId, () => []).add(row.habitId);
          }
          return grouped;
        });
  }

  @override
  Future<GoalEntity> createGoal({
    required String userId,
    required String title,
    String? description,
    required double targetValue,
    required String unit,
    required String startDate,
    String? dueDate,
    GoalStatus status = GoalStatus.active,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const ValidationFailure(
        userMessage: 'Goal title cannot be empty.',
        debugCode: 'GOAL_EMPTY_TITLE',
      );
    }
    if (targetValue <= 0) {
      throw const ValidationFailure(
        userMessage: 'Goal target must be greater than zero.',
        debugCode: 'GOAL_INVALID_TARGET',
      );
    }

    final now = DateTime.now().toUtc();
    final goal = GoalEntity(
      id: _uuid.v4(),
      userId: userId,
      title: trimmedTitle,
      description: description?.trim().isEmpty == true
          ? null
          : description?.trim(),
      targetValue: targetValue,
      unit: unit.trim().isEmpty ? 'units' : unit.trim(),
      startDate: startDate,
      dueDate: dueDate,
      status: status,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await _db.runSafe(() async {
      await _db.transaction(() async {
        await _db.goalDao.upsertGoal(_toCompanion(goal));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'goal',
          entityId: goal.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(goal.toPayloadJson()),
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to save goal locally.');

    return goal;
  }

  @override
  Future<GoalEntity> updateGoal(GoalEntity goal) async {
    if (goal.title.trim().isEmpty) {
      throw const ValidationFailure(
        userMessage: 'Goal title cannot be empty.',
        debugCode: 'GOAL_EMPTY_TITLE',
      );
    }
    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.goalDao.getGoal(goal.userId, goal.id);
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Goal was not found for this account.',
            debugCode: 'GOAL_NOT_FOUND',
          );
        }
        final updated = goal.copyWith(
          title: goal.title.trim(),
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.goalDao.upsertGoal(_toCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: updated.userId,
          entityType: 'goal',
          entityId: updated.id,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update goal locally.');
  }

  @override
  Future<void> softDeleteGoal({
    required String userId,
    required String goalId,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final existing = await _db.goalDao.getGoal(userId, goalId);
        if (existing == null || existing.deletedAt != null) {
          return;
        }
        final tombstone = DriftMappers.toGoal(existing).copyWith(
          deletedAt: now,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.goalDao.upsertGoal(_toCompanion(tombstone));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'goal',
          entityId: goalId,
          operationType: OutboxOperationType.delete.value,
          payloadJson: jsonEncode(tombstone.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to delete goal locally.');
  }

  @override
  Future<void> linkHabitToGoal({
    required String userId,
    required String goalId,
    required String habitId,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final goal = await _db.goalDao.getGoal(userId, goalId);
        final habit = await _db.habitDao.getHabit(userId, habitId);
        if (goal == null ||
            goal.deletedAt != null ||
            habit == null ||
            habit.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Goal and habit must both belong to your account.',
            debugCode: 'GOAL_HABIT_LINK_INVALID',
          );
        }

        final existing =
            await (_db.select(_db.goalHabits)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.goalId.equals(goalId) &
                      t.habitId.equals(habitId) &
                      t.deletedAt.isNull(),
                ))
                .getSingleOrNull();
        if (existing != null) {
          return;
        }

        final linkId = _uuid.v4();
        await _db.goalDao.upsertGoalHabit(
          GoalHabitsCompanion(
            id: Value(linkId),
            userId: Value(userId),
            goalId: Value(goalId),
            habitId: Value(habitId),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'goal_habit',
          entityId: linkId,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode({
            'id': linkId,
            'user_id': userId,
            'goal_id': goalId,
            'habit_id': habitId,
            'created_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          }),
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to link habit to goal locally.');
  }

  @override
  Future<void> unlinkHabitFromGoal({
    required String userId,
    required String goalId,
    required String habitId,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final links =
            await (_db.select(_db.goalHabits)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.goalId.equals(goalId) &
                      t.habitId.equals(habitId) &
                      t.deletedAt.isNull(),
                ))
                .get();
        for (final link in links) {
          await _db.goalDao.upsertGoalHabit(
            GoalHabitsCompanion(
              id: Value(link.id),
              userId: Value(link.userId),
              goalId: Value(link.goalId),
              habitId: Value(link.habitId),
              createdAt: Value(link.createdAt),
              updatedAt: Value(now),
              deletedAt: Value(now),
            ),
          );
          await _db.outboxDao.enqueueOperation(
            operationId: _uuid.v4(),
            userId: userId,
            entityType: 'goal_habit',
            entityId: link.id,
            operationType: OutboxOperationType.delete.value,
            payloadJson: jsonEncode({
              'id': link.id,
              'user_id': userId,
              'goal_id': goalId,
              'habit_id': habitId,
              'deleted_at': now.toIso8601String(),
              'updated_at': now.toIso8601String(),
            }),
            createdAt: now,
          );
        }
      });
    }, fallbackMessage: 'Unable to unlink habit from goal locally.');
  }

  static GoalsCompanion _toCompanion(GoalEntity g) {
    return GoalsCompanion(
      id: Value(g.id),
      userId: Value(g.userId),
      title: Value(g.title),
      description: Value(g.description),
      targetValue: Value(g.targetValue),
      unit: Value(g.unit),
      startDate: Value(g.startDate),
      dueDate: Value(g.dueDate),
      status: Value(g.status.value),
      version: Value(g.version),
      createdAt: Value(g.createdAt.toUtc()),
      updatedAt: Value(g.updatedAt.toUtc()),
      deletedAt: Value(g.deletedAt?.toUtc()),
      syncedAt: Value(g.syncedAt?.toUtc()),
    );
  }
}
