import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/tables/habit_tables.dart';

part 'habit_dao.g.dart';

@DriftAccessor(tables: [Habits, HabitLogs, Reminders])
class HabitDao extends DatabaseAccessor<AppDatabase> with _$HabitDaoMixin {
  HabitDao(super.db);

  Stream<List<Habit>> watchHabits(
    String userId, {
    bool includeArchived = false,
  }) {
    final query = select(habits)
      ..where((t) {
        final base = t.userId.equals(userId) & t.deletedAt.isNull();
        return includeArchived ? base : base & t.isActive.equals(true);
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    return query.watch();
  }

  Future<Habit?> getHabit(String userId, String habitId) {
    return (select(habits)
          ..where((t) => t.userId.equals(userId) & t.id.equals(habitId)))
        .getSingleOrNull();
  }

  Future<void> upsertHabit(HabitsCompanion companion) async {
    await into(habits).insertOnConflictUpdate(companion);
  }

  SimpleSelectStatement<$HabitLogsTable, HabitLog> _logsForDateQuery(
    String userId,
    String localDate,
  ) {
    return select(habitLogs)
      ..where(
        (t) =>
            t.userId.equals(userId) &
            t.localDate.equals(localDate) &
            t.deletedAt.isNull(),
      )
      ..orderBy([(t) => OrderingTerm.asc(t.occurredAt)]);
  }

  Stream<List<HabitLog>> watchLogsForDate(String userId, String localDate) =>
      _logsForDateQuery(userId, localDate).watch();

  Future<List<HabitLog>> getLogsForDate(String userId, String localDate) =>
      _logsForDateQuery(userId, localDate).get();

  Stream<List<HabitLog>> watchLogsForHabit(String userId, String habitId) {
    return (select(habitLogs)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.habitId.equals(habitId) &
                t.deletedAt.isNull(),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .watch();
  }

  Stream<List<HabitLog>> watchLogsInRange(
    String userId,
    String startDate,
    String endDate,
  ) {
    return (select(habitLogs)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.localDate.isBiggerOrEqualValue(startDate) &
                t.localDate.isSmallerOrEqualValue(endDate) &
                t.deletedAt.isNull(),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.occurredAt)]))
        .watch();
  }

  Stream<List<HabitLog>> watchAllLogs(String userId) {
    return (select(habitLogs)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.occurredAt)]))
        .watch();
  }

  Future<HabitLog?> getHabitLog(String userId, String logId) {
    return (select(habitLogs)
          ..where((t) => t.userId.equals(userId) & t.id.equals(logId)))
        .getSingleOrNull();
  }

  Future<void> upsertHabitLog(HabitLogsCompanion companion) async {
    await into(habitLogs).insertOnConflictUpdate(companion);
  }
}
