import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/tables/habit_tables.dart';

part 'goal_dao.g.dart';

@DriftAccessor(tables: [Goals, GoalHabits])
class GoalDao extends DatabaseAccessor<AppDatabase> with _$GoalDaoMixin {
  GoalDao(super.db);

  Stream<List<Goal>> watchActiveGoals(String userId) {
    return (select(goals)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<Goal?> getGoal(String userId, String goalId) {
    return (select(goals)
          ..where((t) => t.userId.equals(userId) & t.id.equals(goalId)))
        .getSingleOrNull();
  }

  Future<void> upsertGoal(GoalsCompanion companion) async {
    await into(goals).insertOnConflictUpdate(companion);
  }

  Stream<List<GoalHabit>> watchGoalHabits(String userId, String goalId) {
    return (select(goalHabits)..where(
          (t) =>
              t.userId.equals(userId) &
              t.goalId.equals(goalId) &
              t.deletedAt.isNull(),
        ))
        .watch();
  }

  Future<GoalHabit?> getGoalHabitLink(String userId, String linkId) {
    return (select(goalHabits)
          ..where((t) => t.userId.equals(userId) & t.id.equals(linkId)))
        .getSingleOrNull();
  }

  Future<void> upsertGoalHabit(GoalHabitsCompanion companion) async {
    await into(goalHabits).insertOnConflictUpdate(companion);
  }
}
