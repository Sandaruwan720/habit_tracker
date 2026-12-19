import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/tables/core_tables.dart';
import 'package:habitflow/data/local/database/tables/habit_tables.dart';
import 'package:habitflow/data/local/database/tables/sync_tables.dart';

part 'account_dao.g.dart';

class AccountStorageCounts {
  const AccountStorageCounts({
    required this.activeHabits,
    required this.activeLogs,
    required this.activeCategories,
    required this.activeRoutines,
    required this.activeGoals,
    required this.pendingOutbox,
    required this.unresolvedConflicts,
  });

  static const AccountStorageCounts empty = AccountStorageCounts(
    activeHabits: 0,
    activeLogs: 0,
    activeCategories: 0,
    activeRoutines: 0,
    activeGoals: 0,
    pendingOutbox: 0,
    unresolvedConflicts: 0,
  );

  final int activeHabits;
  final int activeLogs;
  final int activeCategories;
  final int activeRoutines;
  final int activeGoals;
  final int pendingOutbox;
  final int unresolvedConflicts;
}

@DriftAccessor(
  tables: [
    LocalProfiles,
    UserPreferencesTable,
    Categories,
    Routines,
    Habits,
    HabitLogs,
    Goals,
    GoalHabits,
    Reminders,
    Achievements,
    OutboxOperations,
    SyncMetadata,
    ConflictRecords,
  ],
)
class AccountDao extends DatabaseAccessor<AppDatabase> with _$AccountDaoMixin {
  AccountDao(super.db);

  Stream<LocalProfile?> watchLocalProfile(String userId) {
    return (select(
      localProfiles,
    )..where((t) => t.id.equals(userId))).watchSingleOrNull();
  }

  Future<LocalProfile?> getLocalProfile(String userId) {
    return (select(
      localProfiles,
    )..where((t) => t.id.equals(userId))).getSingleOrNull();
  }

  Future<void> upsertLocalProfile(LocalProfilesCompanion profile) async {
    await into(localProfiles).insertOnConflictUpdate(profile);
  }

  Stream<UserPreferencesTableData?> watchPreferences(String userId) {
    return (select(
      userPreferencesTable,
    )..where((t) => t.userId.equals(userId))).watchSingleOrNull();
  }

  Future<UserPreferencesTableData?> getPreferences(String userId) {
    return (select(
      userPreferencesTable,
    )..where((t) => t.userId.equals(userId))).getSingleOrNull();
  }

  Future<void> upsertPreferences(UserPreferencesTableCompanion prefs) async {
    await into(userPreferencesTable).insertOnConflictUpdate(prefs);
  }

  Future<AccountStorageCounts> getAccountStorageCounts(String userId) async {
    final habitsCount = await _count(
      'SELECT COUNT(*) AS c FROM habits WHERE user_id = ? AND deleted_at IS NULL',
      userId,
    );
    final logsCount = await _count(
      'SELECT COUNT(*) AS c FROM habit_logs WHERE user_id = ? AND deleted_at IS NULL',
      userId,
    );
    final catCount = await _count(
      'SELECT COUNT(*) AS c FROM categories WHERE user_id = ? AND deleted_at IS NULL',
      userId,
    );
    final routineCount = await _count(
      'SELECT COUNT(*) AS c FROM routines WHERE user_id = ? AND deleted_at IS NULL',
      userId,
    );
    final goalsCount = await _count(
      'SELECT COUNT(*) AS c FROM goals WHERE user_id = ? AND deleted_at IS NULL',
      userId,
    );
    final outboxCount = await _count(
      "SELECT COUNT(*) AS c FROM outbox_operations WHERE user_id = ? AND status != 'completed'",
      userId,
    );
    final conflictCount = await _count(
      "SELECT COUNT(*) AS c FROM conflict_records WHERE user_id = ? AND resolution_status = 'unresolved'",
      userId,
    );

    return AccountStorageCounts(
      activeHabits: habitsCount,
      activeLogs: logsCount,
      activeCategories: catCount,
      activeRoutines: routineCount,
      activeGoals: goalsCount,
      pendingOutbox: outboxCount,
      unresolvedConflicts: conflictCount,
    );
  }

  Future<int> _count(String sql, String userId) async {
    final row = await customSelect(
      sql,
      variables: [Variable.withString(userId)],
    ).getSingle();
    return row.read<int>('c');
  }

  /// Removes all local rows belonging strictly to [userId]. Refuses to wipe
  /// unsynced pending outbox mutations unless [allowWithPendingOutbox] is true.
  Future<void> clearAccountLocalData(
    String userId, {
    bool allowWithPendingOutbox = false,
  }) async {
    await db.transaction(() async {
      final pending = await db.outboxDao.countUnresolved(userId);
      if (pending > 0 && !allowWithPendingOutbox) {
        throw ValidationFailure(
          userMessage:
              'Cannot clear local cache while $pending unsynced change(s) are waiting in the outbox.',
          debugCode: 'CLEAR_BLOCKED_PENDING_OUTBOX',
        );
      }

      await (delete(habitLogs)..where((t) => t.userId.equals(userId))).go();
      await (delete(goalHabits)..where((t) => t.userId.equals(userId))).go();
      await (delete(reminders)..where((t) => t.userId.equals(userId))).go();
      await (delete(habits)..where((t) => t.userId.equals(userId))).go();
      await (delete(goals)..where((t) => t.userId.equals(userId))).go();
      await (delete(categories)..where((t) => t.userId.equals(userId))).go();
      await (delete(routines)..where((t) => t.userId.equals(userId))).go();
      await (delete(achievements)..where((t) => t.userId.equals(userId))).go();
      await (delete(
        userPreferencesTable,
      )..where((t) => t.userId.equals(userId))).go();
      await (delete(
        outboxOperations,
      )..where((t) => t.userId.equals(userId))).go();
      await (delete(syncMetadata)..where((t) => t.userId.equals(userId))).go();
      await (delete(
        conflictRecords,
      )..where((t) => t.userId.equals(userId))).go();
      await (delete(localProfiles)..where((t) => t.id.equals(userId))).go();
    });
  }
}
