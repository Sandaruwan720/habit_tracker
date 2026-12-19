// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'account_dao.dart';

// ignore_for_file: type=lint
mixin _$AccountDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocalProfilesTable get localProfiles => attachedDatabase.localProfiles;
  $UserPreferencesTableTable get userPreferencesTable =>
      attachedDatabase.userPreferencesTable;
  $CategoriesTable get categories => attachedDatabase.categories;
  $RoutinesTable get routines => attachedDatabase.routines;
  $HabitsTable get habits => attachedDatabase.habits;
  $HabitLogsTable get habitLogs => attachedDatabase.habitLogs;
  $GoalsTable get goals => attachedDatabase.goals;
  $GoalHabitsTable get goalHabits => attachedDatabase.goalHabits;
  $RemindersTable get reminders => attachedDatabase.reminders;
  $AchievementsTable get achievements => attachedDatabase.achievements;
  $OutboxOperationsTable get outboxOperations =>
      attachedDatabase.outboxOperations;
  $SyncMetadataTable get syncMetadata => attachedDatabase.syncMetadata;
  $ConflictRecordsTable get conflictRecords => attachedDatabase.conflictRecords;
  AccountDaoManager get managers => AccountDaoManager(this);
}

class AccountDaoManager {
  final _$AccountDaoMixin _db;
  AccountDaoManager(this._db);
  $$LocalProfilesTableTableManager get localProfiles =>
      $$LocalProfilesTableTableManager(_db.attachedDatabase, _db.localProfiles);
  $$UserPreferencesTableTableTableManager get userPreferencesTable =>
      $$UserPreferencesTableTableTableManager(
        _db.attachedDatabase,
        _db.userPreferencesTable,
      );
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db.attachedDatabase, _db.categories);
  $$RoutinesTableTableManager get routines =>
      $$RoutinesTableTableManager(_db.attachedDatabase, _db.routines);
  $$HabitsTableTableManager get habits =>
      $$HabitsTableTableManager(_db.attachedDatabase, _db.habits);
  $$HabitLogsTableTableManager get habitLogs =>
      $$HabitLogsTableTableManager(_db.attachedDatabase, _db.habitLogs);
  $$GoalsTableTableManager get goals =>
      $$GoalsTableTableManager(_db.attachedDatabase, _db.goals);
  $$GoalHabitsTableTableManager get goalHabits =>
      $$GoalHabitsTableTableManager(_db.attachedDatabase, _db.goalHabits);
  $$RemindersTableTableManager get reminders =>
      $$RemindersTableTableManager(_db.attachedDatabase, _db.reminders);
  $$AchievementsTableTableManager get achievements =>
      $$AchievementsTableTableManager(_db.attachedDatabase, _db.achievements);
  $$OutboxOperationsTableTableManager get outboxOperations =>
      $$OutboxOperationsTableTableManager(
        _db.attachedDatabase,
        _db.outboxOperations,
      );
  $$SyncMetadataTableTableManager get syncMetadata =>
      $$SyncMetadataTableTableManager(_db.attachedDatabase, _db.syncMetadata);
  $$ConflictRecordsTableTableManager get conflictRecords =>
      $$ConflictRecordsTableTableManager(
        _db.attachedDatabase,
        _db.conflictRecords,
      );
}
