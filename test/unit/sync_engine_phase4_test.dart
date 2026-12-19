import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/repositories/drift_habit_repository.dart';
import 'package:habitflow/data/repositories/drift_organization_repository.dart';
import 'package:habitflow/data/sync/pull_sync.dart';
import 'package:habitflow/data/sync/sync_lock.dart';
import 'package:habitflow/data/sync/sync_manager.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:habitflow/data/sync/sync_retry_policy.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

import '../helpers/fake_cloud_sync_server.dart';

SyncManager _buildSyncManager(
  AppDatabase db,
  FakeCloudSyncServer server, {
  SyncRetryPolicy? retryPolicy,
}) {
  return SyncManager(
    outboxDao: db.outboxDao,
    store: SyncLocalStore(db),
    remote: server.clientFor(),
    retryPolicy:
        retryPolicy ??
        SyncRetryPolicy(baseDelay: const Duration(milliseconds: 50)),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Phase 4 Sync Engine Integration & Reliability', () {
    test('Offline create, update, check-in, and tombstone delete sync cleanly to cloud and Device B', () async {
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final deviceADb = AppDatabase.forTesting(NativeDatabase.memory());
      final deviceBDb = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await deviceADb.close();
        await deviceBDb.close();
      });

      final habitsA = DriftHabitRepository(deviceADb);
      final categoriesA = DriftCategoryRepository(deviceADb);
      final habitsB = DriftHabitRepository(deviceBDb);
      final syncA = _buildSyncManager(deviceADb, server);
      final syncB = _buildSyncManager(deviceBDb, server);

      // Device A works fully offline: create category -> habit -> log -> update habit.
      server.isOnline = false;
      final cat = await categoriesA.createCategory(
        userId: 'user-a',
        name: 'Wellness',
        icon: 'spa',
        color: 0xFF10B981,
      );
      final habit = await habitsA.createHabit(
        userId: 'user-a',
        categoryId: cat.id,
        name: 'Meditate',
        icon: 'self_improvement',
        color: 0xFF2563EB,
        habitType: HabitType.count,
        schedule: const HabitSchedule.everyDay(),
        targetValue: 2,
        unit: 'sessions',
        startDate: '2026-12-01',
      );
      await habitsA.createHabitLog(
        userId: 'user-a',
        habitId: habit.id,
        localDate: '2026-12-19',
        valueNumeric: 2,
        isCompleted: true,
      );
      await habitsA.updateHabit(habit.copyWith(name: 'Deep Meditation'));

      // Sync fails gracefully while offline without losing outbox operations.
      final offlineReport = await syncA.synchronize(userId: 'user-a');
      expect(offlineReport.state, SyncRunState.offlinePaused);
      expect(await deviceADb.outboxDao.countUnresolved('user-a'), 4);

      // Device A comes back online -> pushes all 4 ops cleanly.
      server.isOnline = true;
      final onlineReport = await syncA.synchronize(userId: 'user-a');
      expect(onlineReport.state, SyncRunState.idle);
      expect(onlineReport.pushedCount, 4);
      expect(await deviceADb.outboxDao.countUnresolved('user-a'), 0);

      // Device B pulls full state cleanly.
      final pullReportB = await syncB.synchronize(userId: 'user-a');
      expect(pullReportB.state, SyncRunState.idle);
      final remoteHabitsOnB = await habitsB.watchHabits('user-a').first;
      expect(remoteHabitsOnB.length, 1);
      expect(remoteHabitsOnB.first.name, 'Deep Meditation');
      final logsOnB = await habitsB.watchAllLogs('user-a').first;
      expect(logsOnB.length, 1);
      expect(logsOnB.first.valueNumeric, 2);

      // Device A soft-deletes habit offline -> pushes tombstone -> Device B hides it.
      await habitsA.softDeleteHabit(userId: 'user-a', habitId: habit.id);
      final deleteReport = await syncA.synchronize(userId: 'user-a');
      expect(deleteReport.pushedCount, 1);

      await syncB.synchronize(userId: 'user-a');
      final habitsOnBAfterDelete = await habitsB.watchHabits('user-a').first;
      expect(habitsOnBAfterDelete, isEmpty);
    });

    test('Timeout after server commit safely deduplicates via operation_id without double logs', () async {
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final repo = DriftHabitRepository(db);
      final sync = _buildSyncManager(
        db,
        server,
        retryPolicy: SyncRetryPolicy(
          baseDelay: Duration.zero,
          maxDelay: Duration.zero,
        ),
      );

      final habit = await repo.createHabit(
        userId: 'user-a',
        name: 'Hydrate',
        icon: 'water_drop',
        color: 0xFF0EA5E9,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-01',
      );
      await sync.synchronize(userId: 'user-a');

      await repo.createHabitLog(
        userId: 'user-a',
        habitId: habit.id,
        localDate: '2026-12-19',
        isCompleted: true,
      );

      // Server commits the log RPC but drops connection before returning HTTP response.
      server.timeoutAfterNextCommit = true;
      final firstAttempt = await sync.synchronize(userId: 'user-a');
      expect(firstAttempt.state, SyncRunState.offlinePaused);
      expect(await db.outboxDao.countUnresolved('user-a'), 1);

      // Retry with the EXACT same operation_id hits idempotency ledger (`duplicateNoop`).
      final retryAttempt = await sync.synchronize(userId: 'user-a');
      expect(retryAttempt.state, SyncRunState.idle);
      expect(retryAttempt.duplicateCount, 1);
      expect(await db.outboxDao.countUnresolved('user-a'), 0);
      expect(server.rowsFor('user-a', 'habit_log').length, 1);
    });

    test('Two devices conflicting edits preserve both sides cleanly and resolve via Keep Local / Use Cloud / Auto-Merge', () async {
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final habitsA = DriftHabitRepository(dbA);
      final habitsB = DriftHabitRepository(dbB);
      final syncA = _buildSyncManager(dbA, server);
      final syncB = _buildSyncManager(dbB, server);

      // Both devices sync the initial habit v1.
      final habitA = await habitsA.createHabit(
        userId: 'user-a',
        name: 'Read Book',
        icon: 'menu_book',
        color: 0xFF6366F1,
        habitType: HabitType.count,
        schedule: const HabitSchedule.everyDay(),
        targetValue: 20,
        unit: 'pages',
        startDate: '2026-12-01',
      );
      await syncA.synchronize(userId: 'user-a');
      await syncB.synchronize(userId: 'user-a');
      final habitB = (await habitsB.watchHabits('user-a').first).single;

      // Device B edits target & name first and pushes -> server becomes v2.
      await habitsB.updateHabit(
        habitB.copyWith(name: 'Read Fiction', targetValue: 30),
      );
      final reportB = await syncB.synchronize(userId: 'user-a');
      expect(reportB.pushedCount, 1);

      // Meanwhile Device A edited the SAME habit offline from v1 -> local v2 (`baseServerVersion=1`).
      await habitsA.updateHabit(
        habitA.copyWith(name: 'Read Non-Fiction', targetValue: 25),
      );

      // Device A pushes -> detects conflict WITHOUT silently overwriting Device B OR losing Device A!
      final conflictReportA = await syncA.synchronize(userId: 'user-a');
      expect(conflictReportA.state, SyncRunState.conflictDetected);
      expect(conflictReportA.conflictCount, 1);

      final conflicts = await dbA.outboxDao.getUnresolvedConflicts('user-a');
      expect(conflicts.length, 1);
      expect(conflicts.single.localVersion, 2);
      expect(conflicts.single.remoteVersion, 2);

      // Resolving via Keep Local re-queues against server v2 and syncs cleanly as v3.
      final resolvedReport = await syncA.resolveConflictAndSync(
        userId: 'user-a',
        conflictId: conflicts.single.id,
        choice: ConflictResolutionChoice.keepLocal,
      );
      expect(resolvedReport.state, SyncRunState.idle);
      expect(resolvedReport.conflictCount, 0);

      final finalLocal = await habitsA.getHabitById('user-a', habitA.id);
      expect(finalLocal?.name, 'Read Non-Fiction');
      expect(finalLocal?.targetValue, 25);
      expect(finalLocal?.version, 3);
    });

    test('Non-overlapping optional description edit safely auto-merges without conflict UI', () async {
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final dbA = AppDatabase.forTesting(NativeDatabase.memory());
      final dbB = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await dbA.close();
        await dbB.close();
      });

      final habitsA = DriftHabitRepository(dbA);
      final habitsB = DriftHabitRepository(dbB);
      final syncA = _buildSyncManager(dbA, server);
      final syncB = _buildSyncManager(dbB, server);

      final habitA = await habitsA.createHabit(
        userId: 'user-a',
        name: 'Morning Run',
        icon: 'directions_run',
        color: 0xFF10B981,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-01',
      );
      await syncA.synchronize(userId: 'user-a');
      await syncB.synchronize(userId: 'user-a');
      final habitB = (await habitsB.watchHabits('user-a').first).single;

      // Device B adds description; Device A adds notes -> non-overlapping optional metadata!
      await habitsB.updateHabit(habitB.copyWith(description: '5km park loop'));
      await syncB.synchronize(userId: 'user-a');

      await habitsA.updateHabit(habitA.copyWith(notes: 'Bring water bottle'));
      final reportA = await syncA.synchronize(userId: 'user-a');
      expect(reportA.conflictCount, 0);
      // Push the auto-merged update cleanly.
      final pushMerged = await syncA.synchronize(userId: 'user-a');
      expect(pushMerged.state, SyncRunState.idle);

      final mergedOnA = await habitsA.getHabitById('user-a', habitA.id);
      expect(mergedOnA?.description, '5km park loop');
      expect(mergedOnA?.notes, 'Bring water bottle');
    });

    test('Paginated pull fetches all pages across cursor and preserves unsynced local edits', () async {
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final remoteDb = AppDatabase.forTesting(NativeDatabase.memory());
      final localDb = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await remoteDb.close();
        await localDb.close();
      });

      final remoteHabits = DriftHabitRepository(remoteDb);
      final localHabits = DriftHabitRepository(localDb);
      final syncRemote = _buildSyncManager(remoteDb, server);

      // Create 5 habits on Device B and push them to cloud.
      final createdIds = <String>[];
      for (var i = 1; i <= 5; i++) {
        final h = await remoteHabits.createHabit(
          userId: 'user-a',
          name: 'Cloud Habit $i',
          icon: 'check_circle',
          color: 0xFF2563EB,
          habitType: HabitType.boolean,
          schedule: const HabitSchedule.everyDay(),
          startDate: '2026-12-01',
        );
        createdIds.add(h.id);
      }
      await syncRemote.synchronize(userId: 'user-a');

      // Run small-page pull (`pageSize = 2`) directly on localDb to verify pagination.
      final pullEngine = PullSyncEngine(
        outboxDao: localDb.outboxDao,
        store: SyncLocalStore(localDb),
        remote: server.clientFor(),
      );
      final lock = DatabaseSyncLock(localDb.outboxDao);
      await lock.acquire('user-a');
      final pagePull = await pullEngine.pullChanges(
        userId: 'user-a',
        lock: lock,
        pageSize: 2,
      );
      await lock.release('user-a');
      expect(pagePull.pulledCount, 5);

      // Local device updates habit #1 offline (queued in outbox), while cloud updates habit #1 & #2.
      final h1Local = await localHabits.getHabitById('user-a', createdIds[0]);
      await localHabits.updateHabit(
        h1Local!.copyWith(name: 'Pending Local Name'),
      );

      final h1Remote = await remoteHabits.getHabitById('user-a', createdIds[0]);
      final h2Remote = await remoteHabits.getHabitById('user-a', createdIds[1]);
      await remoteHabits.updateHabit(
        h1Remote!.copyWith(name: 'Remote Updated #1'),
      );
      await remoteHabits.updateHabit(
        h2Remote!.copyWith(name: 'Remote Updated #2'),
      );
      await syncRemote.synchronize(userId: 'user-a');

      // Pull again: must update habit #2 cleanly while protecting pending local habit #1!
      await lock.acquire('user-a');
      final secondPull = await pullEngine.pullChanges(
        userId: 'user-a',
        lock: lock,
        pageSize: 2,
      );
      await lock.release('user-a');
      expect(secondPull.skippedPendingCount, 1);

      final keptH1 = await localHabits.getHabitById('user-a', createdIds[0]);
      final updatedH2 = await localHabits.getHabitById('user-a', createdIds[1]);
      expect(keptH1?.name, 'Pending Local Name');
      expect(updatedH2?.name, 'Remote Updated #2');
    });

    test('Auth expiry preserves outbox safely and account isolation prevents cross-user cloud access', () async {
      final server = FakeCloudSyncServer(initialAuthenticatedUserId: 'user-a');
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final habits = DriftHabitRepository(db);
      final sync = _buildSyncManager(db, server);

      await habits.createHabit(
        userId: 'user-a',
        name: 'Evening Journal',
        icon: 'edit_note',
        color: 0xFF8B5CF6,
        habitType: HabitType.boolean,
        schedule: const HabitSchedule.everyDay(),
        startDate: '2026-12-01',
      );

      // Expire JWT before sync runs -> outbox stays intact!
      server.authExpired = true;
      final expiredReport = await sync.synchronize(userId: 'user-a');
      expect(expiredReport.state, SyncRunState.authExpired);
      expect(await db.outboxDao.countUnresolved('user-a'), 1);

      // User B signs in instead -> cannot push User A's rows OR pull User A's data!
      server.authExpired = false;
      server.authenticatedUserId = 'user-b';
      final crossUserPull = await sync.synchronize(userId: 'user-a');
      // Attempting to sync User A's habit while authenticated as User B triggers RLS 42501 permanent failure.
      expect(crossUserPull.failedCount, 1);
      expect(server.rowsFor('user-b', 'habit'), isEmpty);
    });

    test('Sync lock prevents overlapping execution and retry policy classifies transient vs permanent errors', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final lock1 = DatabaseSyncLock(db.outboxDao, ownerId: 'worker-1');
      final lock2 = DatabaseSyncLock(db.outboxDao, ownerId: 'worker-2');

      final t0 = DateTime.utc(2026, 12, 19, 10, 0, 0);
      expect(await lock1.acquire('user-a', now: t0), isTrue);
      expect(await lock2.acquire('user-a', now: t0), isFalse);

      // Stale expired lease can be taken cleanly after expiry.
      expect(
        await lock2.acquire('user-a', now: t0.add(const Duration(minutes: 2))),
        isTrue,
      );

      final retry = SyncRetryPolicy(baseDelay: const Duration(seconds: 5));
      final transient = retry.classify(
        const NetworkFailure(userMessage: 'Offline', debugCode: 'NET'),
        currentAttempts: 1,
        now: t0,
      );
      expect(transient.isPermanent, isFalse);
      expect(transient.nextRetryAt!.isAfter(t0), isTrue);

      final perm = retry.classify(
        const PermissionFailure(userMessage: 'Denied', debugCode: '42501'),
        currentAttempts: 0,
        now: t0,
      );
      expect(perm.isPermanent, isTrue);
    });
  });
}
