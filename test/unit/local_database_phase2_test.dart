import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/database_backup_service.dart';
import 'package:habitflow/data/repositories/drift_goal_repository.dart';
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/data/repositories/drift_organization_repository.dart';
import 'package:habitflow/data/repositories/drift_preferences_and_outbox_repository.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/features/profile/data/datasources/local_profile_cache.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

void main() {
  group('Drift offline CRUD & atomic durable outbox', () {
    late AppDatabase db;
    late DriftHabitRepository habitRepo;
    late DriftCategoryRepository categoryRepo;
    late DriftRoutineRepository routineRepo;
    late DriftGoalRepository goalRepo;
    late DriftPreferencesRepository prefsRepo;
    late DriftOutboxRepository outboxRepo;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      habitRepo = DriftHabitRepository(db);
      categoryRepo = DriftCategoryRepository(db);
      routineRepo = DriftRoutineRepository(db);
      goalRepo = DriftGoalRepository(db);
      prefsRepo = DriftPreferencesRepository(db);
      outboxRepo = DriftOutboxRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('creates category, routine, habit, log, goal, preferences with matching outbox entries', () async {
      const userId = 'user-alpha';

      final category = await categoryRepo.createCategory(
        userId: userId,
        name: 'Health',
        icon: 'favorite',
        color: 0xFF0F766E,
      );
      final routine = await routineRepo.createRoutine(
        userId: userId,
        name: 'Morning',
        timeOfDay: RoutineTimeOfDay.morning,
      );
      final habit = await habitRepo.createHabit(
        userId: userId,
        name: 'Drink Water',
        categoryId: category.id,
        routineId: routine.id,
        icon: 'water_drop',
        color: 0xFF0284C7,
        habitType: HabitType.count,
        schedule: const HabitSchedule.everyDay(),
        targetValue: 8,
        unit: 'glasses',
        startDate: '2026-12-19',
      );
      final log = await habitRepo.createHabitLog(
        userId: userId,
        habitId: habit.id,
        localDate: '2026-12-19',
        valueNumeric: 4,
        isCompleted: false,
        note: 'Halfway there',
      );
      final goal = await goalRepo.createGoal(
        userId: userId,
        title: 'Stay Hydrated 30 Days',
        targetValue: 30,
        unit: 'days',
        startDate: '2026-12-19',
      );
      await goalRepo.linkHabitToGoal(
        userId: userId,
        goalId: goal.id,
        habitId: habit.id,
      );
      await prefsRepo.getOrCreatePreferences(userId);

      final ops = await db.outboxDao.getAllForUser(userId);
      expect(ops.length, 7);
      expect(ops.every((o) => o.status == 'pending'), isTrue);
      expect(
        ops.map((o) => '${o.entityType}:${o.operationType}').toSet(),
        containsAll([
          'category:INSERT',
          'routine:INSERT',
          'habit:INSERT',
          'habit_log:INSERT',
          'goal:INSERT',
          'goal_habit:INSERT',
          'user_preferences:INSERT',
        ]),
      );

      final logPayload = jsonDecode(
        ops.firstWhere((o) => o.entityId == log.id).payloadJson,
      ) as Map<String, dynamic>;
      expect(logPayload['operation_id'], log.operationId);
      expect(logPayload['local_date'], '2026-12-19');
      expect(await outboxRepo.getPendingCount(userId), 7);
    });

    test('update, archive, soft-delete tombstone, and restore increment versions cleanly', () async {
      const userId = 'user-alpha';
      final created = await habitRepo.createHabit(
        userId: userId,
        name: 'Read Book',
        icon: 'menu_book',
        color: 0xFF0F766E,
        habitType: HabitType.duration,
        schedule: const HabitSchedule(
          type: ScheduleRuleType.selectedWeekdays,
          weekdays: [1, 3, 5],
        ),
        targetValue: 30,
        unit: 'minutes',
        startDate: '2026-12-19',
      );

      final updated = await habitRepo.updateHabit(
        created.copyWith(name: 'Read Non-Fiction'),
      );
      expect(updated.version, 2);

      final archived = await habitRepo.setHabitArchived(
        userId: userId,
        habitId: created.id,
        archived: true,
      );
      expect(archived.isActive, isFalse);
      expect(archived.version, 3);

      // Excluded from active stream when archived.
      final activeList = await habitRepo.watchHabits(userId).first;
      expect(activeList, isEmpty);

      // Soft delete creates tombstone and DELETE outbox entry.
      await habitRepo.softDeleteHabit(userId: userId, habitId: created.id);
      expect(await habitRepo.getHabitById(userId, created.id), isNull);

      // Restore clears deletedAt cleanly as a valid UPDATE.
      final restored = await habitRepo.restoreHabit(
        userId: userId,
        habitId: created.id,
      );
      expect(restored.deletedAt, isNull);
      expect(restored.version, 5);
      expect(await habitRepo.watchHabits(userId).first, hasLength(1));

      await expectLater(
        () => db.runSafe<void>(() async {
          await db.customStatement('SELECT * FROM nonexistent_table;');
        }),
        throwsA(isA<LocalDatabaseFailure>()),
      );

      final ops = await db.outboxDao.getAllForUser(userId);
      expect(ops.length, 5);
      expect(ops.any((o) => o.operationType == 'DELETE'), isTrue);
    });

    test('rejects invalid inputs and foreign-key ownership mismatches without partial writes', () async {
      const userA = 'user-a';
      const userB = 'user-b';

      final habitA = await habitRepo.createHabit(
        userId: userA,
        name: 'Morning Run',
        icon: 'directions_run',
        color: 0xFF15803D,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-19',
      );

      // User B cannot attach a log to User A's habit.
      await expectLater(
        () => habitRepo.createHabitLog(
          userId: userB,
          habitId: habitA.id,
          localDate: '2026-12-19',
          isCompleted: true,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await outboxRepo.getPendingCount(userB), 0);

      // Invalid schedule rejected before transaction.
      await expectLater(
        () => habitRepo.createHabit(
          userId: userA,
          name: 'Invalid',
          icon: 'star',
          color: 0xFF000000,
          habitType: HabitType.boolean,
          schedule: const HabitSchedule(
            type: ScheduleRuleType.selectedWeekdays,
            weekdays: [],
          ),
          startDate: '2026-12-19',
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await outboxRepo.getPendingCount(userA), 1);
    });

    test('enforces strict multi-account isolation and protects pending outbox on cache clear', () async {
      const userA = 'user-a';
      const userB = 'user-b';

      final profileCache = DriftProfileCache(db);
      await profileCache.write(
        UserProfile(
          id: userA,
          displayName: 'Alpha',
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await profileCache.write(
        UserProfile(
          id: userB,
          displayName: 'Beta',
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      );

      await habitRepo.createHabit(
        userId: userA,
        name: 'Alpha Habit',
        icon: 'check',
        color: 0xFF0F766E,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-19',
      );
      await habitRepo.createHabit(
        userId: userB,
        name: 'Beta Habit',
        icon: 'check',
        color: 0xFF0369A1,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-19',
      );

      final aHabits = await habitRepo.watchHabits(userA).first;
      final bHabits = await habitRepo.watchHabits(userB).first;
      expect(aHabits.map((h) => h.name), ['Alpha Habit']);
      expect(bHabits.map((h) => h.name), ['Beta Habit']);
      expect((await profileCache.read(userA))?.displayName, 'Alpha');
      expect((await profileCache.read(userB))?.displayName, 'Beta');

      // Clearing User A is blocked while User A has unresolved outbox work.
      await expectLater(
        () => outboxRepo.clearAccountLocalData(userA),
        throwsA(isA<ValidationFailure>()),
      );

      // Once User A's outbox item completes, clearing User A leaves User B untouched.
      final aOps = await db.outboxDao.getAllForUser(userA);
      await db.outboxDao.markCompleted(aOps.first.operationId);
      await outboxRepo.clearAccountLocalData(userA);

      expect(await habitRepo.watchHabits(userA).first, isEmpty);
      expect(await profileCache.read(userA), isNull);
      expect((await habitRepo.watchHabits(userB).first).length, 1);
      expect((await profileCache.read(userB))?.displayName, 'Beta');
    });
  });

  group('File persistence, schema upgrades v1 -> v2, and backups', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('habitflow_drift_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('persists local entities and outbox queue across restarts', () async {
      final dbFile = File(p.join(tempDir.path, 'restart_test.sqlite'));

      final db1 = AppDatabase.forTesting(NativeDatabase(dbFile));
      final repo1 = DriftHabitRepository(db1);
      await repo1.createHabit(
        userId: 'user-restart',
        name: 'Evening Journal',
        icon: 'edit_note',
        color: 0xFF0F766E,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-19',
      );
      await db1.close();

      // Reopen fresh instance against the same SQLite file.
      final db2 = AppDatabase.forTesting(NativeDatabase(dbFile));
      addTearDown(db2.close);
      final repo2 = DriftHabitRepository(db2);
      final outbox2 = DriftOutboxRepository(db2);

      final habits = await repo2.watchHabits('user-restart').first;
      expect(habits.map((h) => h.name), ['Evening Journal']);
      expect(await outbox2.getPendingCount('user-restart'), 1);
    });

    test('upgrades v1 SQLite database to v2 with backup and preserves existing data', () async {
      final dbFile = File(p.join(tempDir.path, 'upgrade_v1_to_v2.sqlite'));

      // Seed a realistic v1 database before v2 columns existed.
      final rawDb = raw_sqlite.sqlite3.open(dbFile.path);
      rawDb.execute('''
          CREATE TABLE local_profiles (
            id TEXT NOT NULL PRIMARY KEY,
            display_name TEXT NOT NULL,
            avatar_path TEXT NULL,
            timezone TEXT NOT NULL DEFAULT 'UTC',
            locale TEXT NOT NULL DEFAULT 'en',
            week_starts_on INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE user_preferences (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL UNIQUE,
            theme TEXT NOT NULL DEFAULT 'system',
            date_format TEXT NOT NULL DEFAULT 'MMM d, y',
            time_format TEXT NOT NULL DEFAULT '12h',
            notifications_enabled INTEGER NOT NULL DEFAULT 1,
            quiet_hours_json TEXT NULL,
            daily_review_time TEXT NULL,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE categories (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            name TEXT NOT NULL,
            icon TEXT NOT NULL,
            color INTEGER NOT NULL,
            sort_order INTEGER NOT NULL DEFAULT 0,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE routines (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            name TEXT NOT NULL,
            description TEXT NULL,
            time_of_day TEXT NOT NULL DEFAULT 'anytime',
            sort_order INTEGER NOT NULL DEFAULT 0,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE habits (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            category_id TEXT NULL,
            routine_id TEXT NULL,
            name TEXT NOT NULL,
            description TEXT NULL,
            icon TEXT NOT NULL,
            color INTEGER NOT NULL,
            habit_type TEXT NOT NULL,
            behavior_direction TEXT NOT NULL DEFAULT 'positive',
            schedule_json TEXT NOT NULL,
            target_value REAL NULL,
            unit TEXT NULL,
            daily_limit REAL NULL,
            allow_multiple_logs INTEGER NOT NULL DEFAULT 0,
            start_date TEXT NOT NULL,
            end_date TEXT NULL,
            reminder_config_json TEXT NULL,
            is_active INTEGER NOT NULL DEFAULT 1,
            sort_order INTEGER NOT NULL DEFAULT 0,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE habit_logs (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            habit_id TEXT NOT NULL,
            local_date TEXT NOT NULL,
            value_numeric REAL NULL,
            duration_seconds INTEGER NULL,
            is_completed INTEGER NOT NULL DEFAULT 0,
            note TEXT NULL,
            occurred_at INTEGER NOT NULL,
            operation_id TEXT NULL,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE goals (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            title TEXT NOT NULL,
            description TEXT NULL,
            target_value REAL NOT NULL,
            unit TEXT NOT NULL,
            start_date TEXT NOT NULL,
            due_date TEXT NULL,
            status TEXT NOT NULL DEFAULT 'active',
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE goal_habits (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            goal_id TEXT NOT NULL,
            habit_id TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE reminders (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            habit_id TEXT NOT NULL,
            reminder_time TEXT NOT NULL,
            timezone TEXT NOT NULL DEFAULT 'UTC',
            days_of_week_json TEXT NOT NULL,
            enabled INTEGER NOT NULL DEFAULT 1,
            version INTEGER NOT NULL DEFAULT 1,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE achievements (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            achievement_key TEXT NOT NULL,
            earned_at INTEGER NOT NULL,
            metadata_json TEXT NULL,
            synced_at INTEGER NULL
          );
          CREATE TABLE outbox_operations (
            operation_id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            operation_type TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            base_server_version INTEGER NULL,
            base_updated_at INTEGER NULL,
            created_at INTEGER NOT NULL,
            attempt_count INTEGER NOT NULL DEFAULT 0,
            next_retry_at INTEGER NULL,
            status TEXT NOT NULL DEFAULT 'pending',
            last_error TEXT NULL,
            processed_at INTEGER NULL
          );
          CREATE TABLE sync_metadata (
            user_id TEXT NOT NULL PRIMARY KEY,
            last_pull_cursor INTEGER NULL,
            last_push_at INTEGER NULL,
            last_successful_sync_at INTEGER NULL,
            sync_lock_owner TEXT NULL,
            sync_lock_expires_at INTEGER NULL,
            last_error TEXT NULL,
            updated_at INTEGER NOT NULL
          );
          CREATE TABLE conflict_records (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            local_payload_json TEXT NOT NULL,
            remote_payload_json TEXT NOT NULL,
            local_version INTEGER NULL,
            remote_version INTEGER NULL,
            resolution_status TEXT NOT NULL DEFAULT 'unresolved',
            resolution_detail TEXT NULL,
            created_at INTEGER NOT NULL,
            resolved_at INTEGER NULL
          );
          INSERT INTO habits (id, user_id, name, icon, color, habit_type, schedule_json, start_date, created_at, updated_at)
          VALUES ('h-v1', 'u-v1', 'Legacy Habit', 'star', 123456, 'boolean', '{"type":"every_day"}', '2026-12-01', 1764547200, 1764547200);
          INSERT INTO habit_logs (id, user_id, habit_id, local_date, is_completed, occurred_at, created_at, updated_at)
          VALUES ('l-v1', 'u-v1', 'h-v1', '2026-12-01', 1, 1764547200, 1764547200, 1764547200);
          PRAGMA user_version = 1;
        ''');
      rawDb.close();

      File? createdBackup;
      final migratedDb = AppDatabase.forTesting(
        NativeDatabase(dbFile),
        onBeforeUpgrade: (from, to) async {
          createdBackup = await DatabaseBackupService.createPreUpgradeBackup(
            databaseFile: dbFile,
            fromVersion: from,
            toVersion: to,
          );
        },
      );
      addTearDown(migratedDb.close);

      final repo = DriftHabitRepository(migratedDb);
      final habits = await repo.watchHabits('u-v1').first;
      expect(habits.length, 1);
      expect(habits.first.name, 'Legacy Habit');
      expect(habits.first.notes, isNull);

      final logs = await repo.watchLogsForDate('u-v1', '2026-12-01').first;
      expect(logs.length, 1);
      expect(logs.first.isCompleted, isTrue);
      expect(logs.first.isSkipped, isFalse);

      expect(createdBackup, isNotNull);
      expect(await createdBackup!.exists(), isTrue);
    });
  });
}
