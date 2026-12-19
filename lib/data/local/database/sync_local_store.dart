import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// Transactional local Drift helper used by the Phase 4 sync engine to apply
/// server acknowledgements, paginated pulls, tombstones, and conflict resolutions
/// without ever clobbering pending local edits (§10.5, §10.6, §10.7).
class SyncLocalStore {
  SyncLocalStore(this._db);

  final AppDatabase _db;

  /// Marks [operationId] complete and syncs server metadata on the local row
  /// unless newer unresolved outbox mutations still exist for the same entity.
  Future<void> acknowledgePushOperation({
    required String userId,
    required String operationId,
    required String entityType,
    required String entityId,
    Map<String, dynamic>? serverRow,
    int? serverVersion,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await _db.outboxDao.markCompleted(operationId);

      // Preserve newer local edits if another outbox op is still queued.
      final unresolvedKeys = await _db.outboxDao.getUnresolvedEntityKeys(
        userId,
      );
      if (unresolvedKeys.contains('$entityType:$entityId')) {
        return;
      }

      if (serverRow != null) {
        await _upsertEntityFromRemoteJson(
          userId: userId,
          entityType: entityType,
          row: serverRow,
          syncedAt: now,
        );
      } else {
        await _updateSyncedAtAndVersion(
          userId: userId,
          entityType: entityType,
          entityId: entityId,
          serverVersion: serverVersion,
          syncedAt: now,
        );
      }
    });
  }

  /// Applies one page of pulled cloud rows transactionally (§10.5).
  /// Any entity currently having pending local outbox edits or an unresolved
  /// conflict is preserved untouched so offline work is never silently overwritten.
  Future<({int appliedCount, int skippedPendingCount})> applyPulledPage({
    required String userId,
    required String entityType,
    required List<Map<String, dynamic>> rows,
    DateTime? pageSyncedAt,
  }) async {
    if (rows.isEmpty) {
      return (appliedCount: 0, skippedPendingCount: 0);
    }

    final now = (pageSyncedAt ?? DateTime.now()).toUtc();
    return _db.transaction(() async {
      final pendingKeys = await _db.outboxDao.getUnresolvedEntityKeys(userId);
      final unresolvedConflicts = await _db.outboxDao.getUnresolvedConflicts(
        userId,
      );
      final conflictKeys = {
        for (final c in unresolvedConflicts) '${c.entityType}:${c.entityId}',
      };

      var applied = 0;
      var skipped = 0;
      for (final row in rows) {
        final rowUserId = row['user_id'] as String?;
        final rowId = row['id'] as String?;
        if (rowUserId != userId || rowId == null || rowId.isEmpty) {
          continue;
        }
        final key = '$entityType:$rowId';
        if (pendingKeys.contains(key) || conflictKeys.contains(key)) {
          skipped++;
          continue;
        }
        await _upsertEntityFromRemoteJson(
          userId: userId,
          entityType: entityType,
          row: row,
          syncedAt: now,
        );
        applied++;
      }
      return (appliedCount: applied, skippedPendingCount: skipped);
    });
  }

  /// Reads the current local row payload JSON for UI inspection or fallback
  /// comparison when resolving conflicts.
  Future<Map<String, dynamic>?> readLocalPayload({
    required String userId,
    required String entityType,
    required String entityId,
  }) async {
    switch (entityType) {
      case 'user_preferences':
        final row = await _db.accountDao.getPreferences(userId);
        return row == null
            ? null
            : DriftMappers.toPreferences(row).toPayloadJson();
      case 'category':
        final row = await _db.organizationDao.getCategory(userId, entityId);
        return row == null
            ? null
            : DriftMappers.toCategory(row).toPayloadJson();
      case 'routine':
        final row = await _db.organizationDao.getRoutine(userId, entityId);
        return row == null ? null : DriftMappers.toRoutine(row).toPayloadJson();
      case 'habit':
        final row = await _db.habitDao.getHabit(userId, entityId);
        return row == null ? null : DriftMappers.toHabit(row).toPayloadJson();
      case 'habit_log':
        final row = await _db.habitDao.getHabitLog(userId, entityId);
        return row == null
            ? null
            : DriftMappers.toHabitLog(row).toPayloadJson();
      case 'goal':
        final row = await _db.goalDao.getGoal(userId, entityId);
        return row == null ? null : DriftMappers.toGoal(row).toPayloadJson();
      case 'goal_habit':
        final row = await _db.goalDao.getGoalHabitLink(userId, entityId);
        if (row == null) return null;
        return {
          'id': row.id,
          'user_id': row.userId,
          'goal_id': row.goalId,
          'habit_id': row.habitId,
          'created_at': row.createdAt.toUtc().toIso8601String(),
          'updated_at': row.updatedAt.toUtc().toIso8601String(),
          'deleted_at': row.deletedAt?.toUtc().toIso8601String(),
        };
      default:
        return null;
    }
  }

  /// Accepts a server row for [conflict] inside a single transaction, replacing
  /// conflicting local state, marking outbox items complete, and closing the conflict.
  Future<void> applyCloudResolution({
    required String userId,
    required ConflictRecord conflict,
    required Map<String, dynamic> remotePayload,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await _upsertEntityFromRemoteJson(
        userId: userId,
        entityType: conflict.entityType,
        row: remotePayload,
        syncedAt: now,
      );
      await _db.outboxDao.resolveEntityOperationsCompleted(
        userId: userId,
        entityType: conflict.entityType,
        entityId: conflict.entityId,
      );
      await _db.outboxDao.markConflictResolved(
        userId: userId,
        conflictId: conflict.id,
        resolutionStatus: 'resolved_use_cloud',
        detail:
            'Accepted cloud version v${remotePayload['version'] ?? conflict.remoteVersion ?? ''}.',
      );
    });
  }

  /// Replaces the local row with merged fields, marks prior outbox items
  /// resolved, and enqueues a new update with [baseServerVersion] and
  /// `force` or incremented version so the next push applies cleanly.
  Future<void> queueConflictUpdate({
    required String userId,
    required ConflictRecord conflict,
    required Map<String, dynamic> mergedPayload,
    required int? baseServerVersion,
    required String operationId,
    required String resolutionStatus,
    required String resolutionDetail,
  }) async {
    final now = DateTime.now().toUtc();
    final nextVersion = (baseServerVersion ?? 1) + 1;
    final updatedPayload = Map<String, dynamic>.from(mergedPayload)
      ..['version'] = nextVersion
      ..['updated_at'] = now.toIso8601String();

    await _db.transaction(() async {
      await _upsertEntityFromRemoteJson(
        userId: userId,
        entityType: conflict.entityType,
        row: updatedPayload,
        syncedAt: null,
      );
      await _db.outboxDao.resolveEntityOperationsCompleted(
        userId: userId,
        entityType: conflict.entityType,
        entityId: conflict.entityId,
      );
      final isDelete = updatedPayload['deleted_at'] != null;
      await _db.outboxDao.enqueueOperation(
        operationId: operationId,
        userId: userId,
        entityType: conflict.entityType,
        entityId: conflict.entityId,
        operationType: isDelete
            ? OutboxOperationType.delete.value
            : OutboxOperationType.update.value,
        payloadJson: jsonEncode(updatedPayload),
        baseServerVersion: baseServerVersion,
        baseUpdatedAt: _parseDateTimeNullable(mergedPayload['updated_at']),
        createdAt: now,
      );
      await _db.outboxDao.markConflictResolved(
        userId: userId,
        conflictId: conflict.id,
        resolutionStatus: resolutionStatus,
        detail: resolutionDetail,
      );
    });
  }

  Future<void> _updateSyncedAtAndVersion({
    required String userId,
    required String entityType,
    required String entityId,
    required int? serverVersion,
    required DateTime syncedAt,
  }) async {
    switch (entityType) {
      case 'user_preferences':
        await (_db.update(
          _db.userPreferencesTable,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          UserPreferencesTableCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'category':
        await (_db.update(
          _db.categories,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          CategoriesCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'routine':
        await (_db.update(
          _db.routines,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          RoutinesCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'habit':
        await (_db.update(
          _db.habits,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          HabitsCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'habit_log':
        await (_db.update(
          _db.habitLogs,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          HabitLogsCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'goal':
        await (_db.update(
          _db.goals,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          GoalsCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'goal_habit':
        await (_db.update(_db.goalHabits)
              ..where((t) => t.userId.equals(userId) & t.id.equals(entityId)))
            .write(GoalHabitsCompanion(syncedAt: Value(syncedAt)));
      case 'reminder':
        await (_db.update(
          _db.reminders,
        )..where((t) => t.userId.equals(userId) & t.id.equals(entityId))).write(
          RemindersCompanion(
            version: serverVersion == null
                ? const Value.absent()
                : Value(serverVersion),
            syncedAt: Value(syncedAt),
          ),
        );
      case 'achievement':
        await (_db.update(_db.achievements)
              ..where((t) => t.userId.equals(userId) & t.id.equals(entityId)))
            .write(AchievementsCompanion(syncedAt: Value(syncedAt)));
    }
  }

  Future<void> _upsertEntityFromRemoteJson({
    required String userId,
    required String entityType,
    required Map<String, dynamic> row,
    required DateTime? syncedAt,
  }) async {
    final now = DateTime.now().toUtc();
    final createdAt = _parseDateTimeNullable(row['created_at']) ?? now;
    final updatedAt = _parseDateTimeNullable(row['updated_at']) ?? now;
    final deletedAt = _parseDateTimeNullable(row['deleted_at']);
    final version = _asInt(row['version']) ?? 1;

    switch (entityType) {
      case 'user_preferences':
        final quietRaw = row['quiet_hours'] ?? row['quiet_hours_json'];
        final quietStr = quietRaw == null
            ? null
            : (quietRaw is String ? quietRaw : jsonEncode(quietRaw));
        await _db.accountDao.upsertPreferences(
          UserPreferencesTableCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            theme: Value((row['theme'] as String?) ?? 'system'),
            dateFormat: Value((row['date_format'] as String?) ?? 'MMM d, y'),
            timeFormat: Value((row['time_format'] as String?) ?? '12h'),
            notificationsEnabled: Value(
              _asBool(row['notifications_enabled'], fallback: true),
            ),
            quietHoursJson: Value(quietStr),
            dailyReviewTime: Value(row['daily_review_time'] as String?),
            gamificationEnabled: Value(
              _asBool(row['gamification_enabled'], fallback: false),
            ),
            version: Value(version),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'category':
        await _db.organizationDao.upsertCategory(
          CategoriesCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            name: Value((row['name'] as String?) ?? 'Category'),
            icon: Value((row['icon'] as String?) ?? 'folder'),
            color: Value(_asInt(row['color']) ?? 0xFF2563EB),
            sortOrder: Value(_asInt(row['sort_order']) ?? 0),
            version: Value(version),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            deletedAt: Value(deletedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'routine':
        await _db.organizationDao.upsertRoutine(
          RoutinesCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            name: Value((row['name'] as String?) ?? 'Routine'),
            description: Value(row['description'] as String?),
            timeOfDay: Value((row['time_of_day'] as String?) ?? 'anytime'),
            sortOrder: Value(_asInt(row['sort_order']) ?? 0),
            version: Value(version),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            deletedAt: Value(deletedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'habit':
        final rawSchedule = row['schedule_json'];
        final String scheduleJsonStr;
        if (rawSchedule is String) {
          scheduleJsonStr = rawSchedule;
        } else if (rawSchedule is Map) {
          scheduleJsonStr = jsonEncode(
            HabitSchedule.fromJson(Map<String, dynamic>.from(rawSchedule))
                .toJson(),
          );
        } else {
          scheduleJsonStr = const HabitSchedule.everyDay().toJsonString();
        }
        final rawReminder =
            row['reminder_config'] ?? row['reminder_config_json'];
        final reminderStr = rawReminder == null
            ? null
            : (rawReminder is String ? rawReminder : jsonEncode(rawReminder));

        // Defend against foreign or temporarily absent category/routine FKs.
        final categoryId = row['category_id'] as String?;
        final validCategoryId =
            categoryId != null &&
                await _db.organizationDao.getCategory(userId, categoryId) !=
                    null
            ? categoryId
            : null;
        final routineId = row['routine_id'] as String?;
        final validRoutineId =
            routineId != null &&
                await _db.organizationDao.getRoutine(userId, routineId) != null
            ? routineId
            : null;

        await _db.habitDao.upsertHabit(
          HabitsCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            categoryId: Value(validCategoryId),
            routineId: Value(validRoutineId),
            name: Value((row['name'] as String?) ?? 'Habit'),
            description: Value(row['description'] as String?),
            icon: Value((row['icon'] as String?) ?? 'check_circle'),
            color: Value(_asInt(row['color']) ?? 0xFF2563EB),
            habitType: Value((row['habit_type'] as String?) ?? 'boolean'),
            behaviorDirection: Value(
              (row['behavior_direction'] as String?) ?? 'positive',
            ),
            scheduleJson: Value(scheduleJsonStr),
            targetValue: Value(_asDoubleNullable(row['target_value'])),
            unit: Value(row['unit'] as String?),
            dailyLimit: Value(_asDoubleNullable(row['daily_limit'])),
            allowMultipleLogs: Value(
              _asBool(row['allow_multiple_logs'], fallback: false),
            ),
            startDate: Value(_asDateOnly(row['start_date']) ?? '2026-01-01'),
            endDate: Value(_asDateOnly(row['end_date'])),
            reminderConfigJson: Value(reminderStr),
            notes: Value(row['notes'] as String?),
            isActive: Value(_asBool(row['is_active'], fallback: true)),
            sortOrder: Value(_asInt(row['sort_order']) ?? 0),
            version: Value(version),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            deletedAt: Value(deletedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'habit_log':
        final habitId = row['habit_id'] as String;
        final parentHabit = await _db.habitDao.getHabit(userId, habitId);
        if (parentHabit == null) {
          return;
        }
        await _db.habitDao.upsertHabitLog(
          HabitLogsCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            habitId: Value(habitId),
            localDate: Value(_asDateOnly(row['local_date']) ?? '2026-01-01'),
            valueNumeric: Value(_asDoubleNullable(row['value_numeric'])),
            durationSeconds: Value(_asInt(row['duration_seconds'])),
            isCompleted: Value(_asBool(row['is_completed'], fallback: false)),
            isSkipped: Value(_asBool(row['is_skipped'], fallback: false)),
            note: Value(row['note'] as String?),
            occurredAt: Value(
              _parseDateTimeNullable(row['occurred_at']) ?? updatedAt,
            ),
            operationId: Value(row['operation_id'] as String?),
            version: Value(version),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            deletedAt: Value(deletedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'goal':
        await _db.goalDao.upsertGoal(
          GoalsCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            title: Value((row['title'] as String?) ?? 'Goal'),
            description: Value(row['description'] as String?),
            targetValue: Value(_asDoubleNullable(row['target_value']) ?? 1),
            unit: Value((row['unit'] as String?) ?? 'units'),
            startDate: Value(_asDateOnly(row['start_date']) ?? '2026-01-01'),
            dueDate: Value(_asDateOnly(row['due_date'])),
            status: Value((row['status'] as String?) ?? 'active'),
            version: Value(version),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            deletedAt: Value(deletedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'goal_habit':
        final goalId = row['goal_id'] as String;
        final habitId = row['habit_id'] as String;
        if (await _db.goalDao.getGoal(userId, goalId) == null ||
            await _db.habitDao.getHabit(userId, habitId) == null) {
          return;
        }
        await _db.goalDao.upsertGoalHabit(
          GoalHabitsCompanion(
            id: Value(row['id'] as String),
            userId: Value(userId),
            goalId: Value(goalId),
            habitId: Value(habitId),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            deletedAt: Value(deletedAt),
            syncedAt: Value(syncedAt),
          ),
        );

      case 'reminder':
        final habitId = row['habit_id'] as String;
        if (await _db.habitDao.getHabit(userId, habitId) == null) {
          return;
        }
        final daysRaw = row['days_of_week'];
        final daysJson = daysRaw == null
            ? '[]'
            : (daysRaw is String ? daysRaw : jsonEncode(daysRaw));
        await _db
            .into(_db.reminders)
            .insertOnConflictUpdate(
              RemindersCompanion(
                id: Value(row['id'] as String),
                userId: Value(userId),
                habitId: Value(habitId),
                reminderTime: Value(
                  (row['reminder_time'] as String?) ?? '09:00',
                ),
                timezone: Value((row['timezone'] as String?) ?? 'UTC'),
                daysOfWeekJson: Value(daysJson),
                enabled: Value(_asBool(row['enabled'], fallback: true)),
                version: Value(version),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                deletedAt: Value(deletedAt),
                syncedAt: Value(syncedAt),
              ),
            );

      case 'achievement':
        final metaRaw = row['metadata'];
        final metaJson = metaRaw == null
            ? '{}'
            : (metaRaw is String ? metaRaw : jsonEncode(metaRaw));
        await _db
            .into(_db.achievements)
            .insertOnConflictUpdate(
              AchievementsCompanion(
                id: Value(row['id'] as String),
                userId: Value(userId),
                achievementKey: Value(row['achievement_key'] as String),
                earnedAt: Value(
                  _parseDateTimeNullable(row['earned_at']) ?? updatedAt,
                ),
                metadataJson: Value(metaJson),
                syncedAt: Value(syncedAt),
              ),
            );
    }
  }

  static DateTime? _parseDateTimeNullable(Object? raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toUtc();
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim())?.toUtc();
    }
    return null;
  }

  static String? _asDateOnly(Object? raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (text.length >= 10) {
      return text.substring(0, 10);
    }
    return text.isEmpty ? null : text;
  }

  static int? _asInt(Object? raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString());
  }

  static double? _asDoubleNullable(Object? raw) {
    if (raw == null) return null;
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw.toString());
  }

  static bool _asBool(Object? raw, {required bool fallback}) {
    if (raw == null) return fallback;
    if (raw is bool) return raw;
    final s = raw.toString().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
    return fallback;
  }
}
