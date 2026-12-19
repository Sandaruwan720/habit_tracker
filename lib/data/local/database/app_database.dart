import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/daos/account_dao.dart';
import 'package:habitflow/data/local/database/daos/goal_dao.dart';
import 'package:habitflow/data/local/database/daos/habit_dao.dart';
import 'package:habitflow/data/local/database/daos/organization_dao.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/database/local_db_platform_stub.dart'
    if (dart.library.io) 'package:habitflow/data/local/database/local_db_platform_io.dart';
import 'package:habitflow/data/local/database/tables/core_tables.dart';
import 'package:habitflow/data/local/database/tables/habit_tables.dart';
import 'package:habitflow/data/local/database/tables/sync_tables.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';

part 'app_database.g.dart';

/// Primary Drift SQLite database storing all 13 offline-first HabitFlow tables.
@DriftDatabase(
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
  daos: [OutboxDao, AccountDao, OrganizationDao, HabitDao, GoalDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase({QueryExecutor? executor, this.onBeforeUpgrade})
    : super(executor ?? _openNativeExecutor());

  AppDatabase.forTesting(super.executor, {this.onBeforeUpgrade});

  static const String databaseName = 'habitflow_v2';
  static const int currentSchemaVersion = 2;

  final Future<void> Function(int from, int to)? onBeforeUpgrade;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      await onBeforeUpgrade?.call(from, to);

      if (from < 2) {
        // v1 -> v2: Preserve existing habits, logs, and preferences while
        // introducing habit notes, skipped log flag, and opt-in gamification.
        await m.addColumn(habits, habits.notes);
        await m.addColumn(habitLogs, habitLogs.isSkipped);
        await m.addColumn(
          userPreferencesTable,
          userPreferencesTable.gamificationEnabled,
        );
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
      try {
        await customStatement('PRAGMA journal_mode = WAL;');
      } catch (_) {
        // In-memory test databases do not support WAL mode.
      }
    },
  );

  static QueryExecutor _openNativeExecutor() {
    return driftDatabase(
      name: databaseName,
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }

  /// Opens [AppDatabase] with automatic pre-upgrade file backup protection.
  static Future<AppDatabase> openProduction() async {
    return AppDatabase(
      onBeforeUpgrade: (from, to) async {
        await backupDatabaseBeforeUpgrade(
          databaseName: databaseName,
          fromVersion: from,
          toVersion: to,
        );
      },
    );
  }

  /// Wraps local persistence calls to surface typed [LocalDatabaseFailure]s
  /// instead of unhandled low-level SQLite or filesystem exceptions.
  Future<T> runSafe<T>(
    Future<T> Function() action, {
    String fallbackMessage = 'Local database operation failed.',
  }) async {
    try {
      return await action();
    } on AppFailure {
      rethrow;
    } on SqliteException catch (error) {
      throw LocalDatabaseFailure(
        userMessage: fallbackMessage,
        debugCode: 'SQLITE_${error.extendedResultCode}',
        cause: error,
      );
    } on DriftWrappedException catch (error) {
      throw LocalDatabaseFailure(
        userMessage: fallbackMessage,
        debugCode: 'DRIFT_WRAPPED',
        cause: error,
      );
    } catch (error) {
      if (isFileSystemPlatformError(error)) {
        throw LocalDatabaseFailure(
          userMessage: 'Device storage could not be accessed for local data.',
          debugCode: 'LOCAL_STORAGE_IO',
          cause: error,
        );
      }
      throw LocalDatabaseFailure(
        userMessage: fallbackMessage,
        debugCode: 'LOCAL_DB_ERROR',
        cause: error,
      );
    }
  }
}
