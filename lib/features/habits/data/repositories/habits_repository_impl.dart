import 'package:uuid/uuid.dart';
import '../../domain/entities/habit_entity.dart';
import '../../domain/repositories/habits_repository.dart';
import '../datasources/habits_local_datasource.dart';
import '../datasources/habits_remote_datasource.dart';
import '../models/habit_model.dart';

/// Offline-first implementation of [HabitsRepository].
///
/// Write path:  local SQLite (immediate) → mark sync_pending → return
/// Read path:   local SQLite always
/// Sync path:   push pending local rows → pull remote delta → merge
class HabitsRepositoryImpl implements HabitsRepository {
  HabitsRepositoryImpl({
    required this.local,
    required this.remote,
  });

  final HabitsLocalDatasource local;
  final HabitsRemoteDatasource remote;

  static const _uuid = Uuid();

  // ── Habits ─────────────────────────────────────────────────────────────────

  @override
  Future<List<HabitEntity>> getHabits(String userId) async {
    final models = await local.getHabits(userId);
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<HabitEntity> createHabit(HabitEntity habit) async {
    final now = DateTime.now().toUtc();
    final withId = habit.copyWith(
      id: habit.id.isEmpty ? _uuid.v4() : habit.id,
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    final model = HabitModel.fromEntity(withId, syncPending: true);
    await local.insertOrReplaceHabit(model);
    return withId;
  }

  @override
  Future<HabitEntity> updateHabit(HabitEntity habit) async {
    final updated = habit.copyWith(
      updatedAt: DateTime.now().toUtc(),
      version: habit.version + 1,
    );
    final model = HabitModel.fromEntity(updated, syncPending: true);
    await local.insertOrReplaceHabit(model);
    return updated;
  }

  @override
  Future<void> deleteHabit(String habitId) async {
    await local.softDeleteHabit(habitId);
  }

  // ── Logs ───────────────────────────────────────────────────────────────────

  @override
  Future<List<HabitLogEntity>> getLogs(
    String habitId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final models = await local.getLogs(habitId, from: from, to: to);
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<List<HabitLogEntity>> getUserLogs(
    String userId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final models = await local.getLogsForUser(userId, from: from, to: to);
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<HabitLogEntity> logCompletion(HabitLogEntity log) async {
    final now = DateTime.now().toUtc();
    final withId = HabitLogEntity(
      id: log.id.isEmpty ? _uuid.v4() : log.id,
      habitId: log.habitId,
      userId: log.userId,
      completedAt: log.completedAt.toUtc(),
      note: log.note,
      updatedAt: now,
      version: log.version,
    );
    await local.insertOrReplaceLog(
        HabitLogModel.fromEntity(withId, syncPending: true));
    return withId;
  }

  @override
  Future<void> deleteLog(String logId) async {
    await local.softDeleteLog(logId);
  }

  // ── Sync ───────────────────────────────────────────────────────────────────

  @override
  Future<void> syncAll() async {
    final userId = remote.currentUserId;
    await _pushPending(userId);
    await _pullDelta(userId);
  }

  Future<void> _pushPending(String userId) async {
    final habits = await local.getPendingHabits(userId: userId);
    for (final h in habits) {
      await remote.upsertHabit(h);
      await local.markHabitSynced(h);
    }

    final logs = await local.getPendingLogs(userId: userId);
    for (final l in logs) {
      await remote.upsertLog(l);
      await local.markLogSynced(l);
    }
  }

  Future<void> _pullDelta(String userId) async {
    // Pull without a cursor for simplicity — the SyncManager handles cursors.
    final remoteHabits = await remote.getHabitsSince(null, userId: userId);
    for (final h in remoteHabits) {
      await local.mergeRemoteHabit(h);
    }

    final remoteLogs = await remote.getLogsSince(null, userId: userId);
    for (final l in remoteLogs) {
      await local.mergeRemoteLog(l);
    }
  }
}
