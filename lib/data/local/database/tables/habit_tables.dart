import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/tables/core_tables.dart';

/// User habits supporting boolean, count, duration, measurement, and limit
/// types with flexible JSON schedule definitions and date-only boundaries.
@TableIndex(name: 'idx_habits_user_updated', columns: {#userId, #updatedAt})
@TableIndex(name: 'idx_habits_user_deleted', columns: {#userId, #deletedAt})
@TableIndex(name: 'idx_habits_category', columns: {#categoryId})
@TableIndex(name: 'idx_habits_routine', columns: {#routineId})
class Habits extends Table {
  @override
  String get tableName => 'habits';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get routineId => text().nullable().references(
    Routines,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get icon => text()();
  IntColumn get color => integer()();
  TextColumn get habitType => text()();
  TextColumn get behaviorDirection =>
      text().withDefault(const Constant('positive'))();
  TextColumn get scheduleJson => text()();
  RealColumn get targetValue => real().nullable()();
  TextColumn get unit => text().nullable()();
  RealColumn get dailyLimit => real().nullable()();
  BoolColumn get allowMultipleLogs =>
      boolean().withDefault(const Constant(false))();
  TextColumn get startDate => text()();
  TextColumn get endDate => text().nullable()();
  TextColumn get reminderConfigJson => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Habit check-in and measurement event logs with user-timezone `localDate`
/// separate from UTC timestamps.
@TableIndex(name: 'idx_habit_logs_user_date', columns: {#userId, #localDate})
@TableIndex(
  name: 'idx_habit_logs_user_habit_date',
  columns: {#userId, #habitId, #localDate},
)
@TableIndex(name: 'idx_habit_logs_user_updated', columns: {#userId, #updatedAt})
@TableIndex(name: 'idx_habit_logs_user_deleted', columns: {#userId, #deletedAt})
class HabitLogs extends Table {
  @override
  String get tableName => 'habit_logs';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get habitId =>
      text().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get localDate => text()();
  RealColumn get valueNumeric => real().nullable()();
  IntColumn get durationSeconds => integer().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  BoolColumn get isSkipped => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get operationId => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Long-term user goals linked to one or more habits.
@TableIndex(name: 'idx_goals_user_updated', columns: {#userId, #updatedAt})
@TableIndex(name: 'idx_goals_user_deleted', columns: {#userId, #deletedAt})
class Goals extends Table {
  @override
  String get tableName => 'goals';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  RealColumn get targetValue => real()();
  TextColumn get unit => text()();
  TextColumn get startDate => text()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Join table linking goals to contributing habits.
@TableIndex(name: 'idx_goal_habits_goal', columns: {#goalId})
@TableIndex(name: 'idx_goal_habits_habit', columns: {#habitId})
@TableIndex(name: 'idx_goal_habits_user', columns: {#userId, #deletedAt})
class GoalHabits extends Table {
  @override
  String get tableName => 'goal_habits';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get goalId =>
      text().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get habitId =>
      text().references(Habits, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Per-habit reminder schedules synced across user devices.
@TableIndex(name: 'idx_reminders_user_habit', columns: {#userId, #habitId})
class Reminders extends Table {
  @override
  String get tableName => 'reminders';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get habitId =>
      text().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get reminderTime => text()();
  TextColumn get timezone => text().withDefault(const Constant('UTC'))();
  TextColumn get daysOfWeekJson => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Optional earned achievement records scoped per user and achievement key.
@TableIndex(name: 'idx_achievements_user', columns: {#userId})
class Achievements extends Table {
  @override
  String get tableName => 'achievements';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get achievementKey => text()();
  DateTimeColumn get earnedAt => dateTime()();
  TextColumn get metadataJson => text().nullable()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, achievementKey},
  ];
}
