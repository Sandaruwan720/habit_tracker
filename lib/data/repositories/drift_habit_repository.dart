import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_log_entity.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:uuid/uuid.dart';

/// SQLite-first implementation of [HabitLocalRepository]. Every mutation saves
/// the entity AND creates a matching [OutboxOperation] inside one transaction.
class DriftHabitRepository implements HabitLocalRepository {
  DriftHabitRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  static final RegExp _dateOnlyPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  final AppDatabase _db;
  final Uuid _uuid;

  @override
  Stream<List<HabitEntity>> watchHabits(
    String userId, {
    bool includeArchived = false,
  }) {
    _requireUserId(userId);
    return _db.habitDao
        .watchHabits(userId, includeArchived: includeArchived)
        .map((rows) => rows.map(DriftMappers.toHabit).toList(growable: false));
  }

  @override
  Future<HabitEntity?> getHabitById(String userId, String habitId) async {
    _requireUserId(userId);
    return _db.runSafe(() async {
      final row = await _db.habitDao.getHabit(userId, habitId);
      if (row == null || row.deletedAt != null) {
        return null;
      }
      return DriftMappers.toHabit(row);
    }, fallbackMessage: 'Failed to load habit from local database.');
  }

  @override
  Future<HabitEntity> createHabit({
    required String userId,
    required String name,
    String? description,
    String? categoryId,
    String? routineId,
    required String icon,
    required int color,
    required HabitType habitType,
    BehaviorDirection behaviorDirection = BehaviorDirection.positive,
    required HabitSchedule schedule,
    double? targetValue,
    String? unit,
    double? dailyLimit,
    bool allowMultipleLogs = false,
    required String startDate,
    String? endDate,
    String? notes,
  }) async {
    _requireUserId(userId);
    final trimmedName = _validateHabitFields(
      name: name,
      habitType: habitType,
      schedule: schedule,
      targetValue: targetValue,
      dailyLimit: dailyLimit,
      startDate: startDate,
      endDate: endDate,
    );

    final now = DateTime.now().toUtc();
    final habit = HabitEntity(
      id: _uuid.v4(),
      userId: userId,
      categoryId: categoryId,
      routineId: routineId,
      name: trimmedName,
      description: _trimOrNull(description),
      icon: icon.trim().isEmpty ? 'check_circle' : icon.trim(),
      color: color,
      habitType: habitType,
      behaviorDirection: behaviorDirection,
      schedule: schedule,
      targetValue: targetValue,
      unit: _trimOrNull(unit),
      dailyLimit: dailyLimit,
      allowMultipleLogs: allowMultipleLogs,
      startDate: startDate,
      endDate: endDate,
      notes: _trimOrNull(notes),
      isActive: true,
      sortOrder: 0,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await _db.runSafe(() async {
      await _db.transaction(() async {
        await _verifyOptionalReferences(
          userId: userId,
          categoryId: categoryId,
          routineId: routineId,
        );
        await _db.habitDao.upsertHabit(_toHabitCompanion(habit));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'habit',
          entityId: habit.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(habit.toPayloadJson()),
          baseServerVersion: null,
          baseUpdatedAt: null,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to save new habit locally.');

    return habit;
  }

  @override
  Future<HabitEntity> updateHabit(HabitEntity habit) async {
    _requireUserId(habit.userId);
    final trimmedName = _validateHabitFields(
      name: habit.name,
      habitType: habit.habitType,
      schedule: habit.schedule,
      targetValue: habit.targetValue,
      dailyLimit: habit.dailyLimit,
      startDate: habit.startDate,
      endDate: habit.endDate,
    );

    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.habitDao.getHabit(habit.userId, habit.id);
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Habit was not found for this account.',
            debugCode: 'HABIT_NOT_FOUND',
          );
        }
        await _verifyOptionalReferences(
          userId: habit.userId,
          categoryId: habit.categoryId,
          routineId: habit.routineId,
        );

        final updated = habit.copyWith(
          name: trimmedName,
          description: _trimOrNull(habit.description),
          unit: _trimOrNull(habit.unit),
          notes: _trimOrNull(habit.notes),
          version: existing.version + 1,
          updatedAt: now,
        );

        await _db.habitDao.upsertHabit(_toHabitCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: updated.userId,
          entityType: 'habit',
          entityId: updated.id,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update habit locally.');
  }

  @override
  Future<HabitEntity> setHabitArchived({
    required String userId,
    required String habitId,
    required bool archived,
  }) async {
    _requireUserId(userId);
    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.habitDao.getHabit(userId, habitId);
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Habit was not found for this account.',
            debugCode: 'HABIT_NOT_FOUND',
          );
        }
        final updated = DriftMappers.toHabit(existing).copyWith(
          isActive: !archived,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.habitDao.upsertHabit(_toHabitCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'habit',
          entityId: habitId,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update habit archive status.');
  }

  @override
  Future<void> softDeleteHabit({
    required String userId,
    required String habitId,
  }) async {
    _requireUserId(userId);
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final existing = await _db.habitDao.getHabit(userId, habitId);
        if (existing == null) {
          throw const ValidationFailure(
            userMessage: 'Habit was not found for this account.',
            debugCode: 'HABIT_NOT_FOUND',
          );
        }
        if (existing.deletedAt != null) {
          return;
        }
        final tombstone = DriftMappers.toHabit(existing).copyWith(
          deletedAt: now,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.habitDao.upsertHabit(_toHabitCompanion(tombstone));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'habit',
          entityId: habitId,
          operationType: OutboxOperationType.delete.value,
          payloadJson: jsonEncode(tombstone.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to delete habit locally.');
  }

  @override
  Future<HabitEntity> restoreHabit({
    required String userId,
    required String habitId,
  }) async {
    _requireUserId(userId);
    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.habitDao.getHabit(userId, habitId);
        if (existing == null) {
          throw const ValidationFailure(
            userMessage: 'Habit was not found for this account.',
            debugCode: 'HABIT_NOT_FOUND',
          );
        }
        final restored = DriftMappers.toHabit(existing).copyWith(
          clearDeletedAt: true,
          isActive: true,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.habitDao.upsertHabit(_toHabitCompanion(restored));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'habit',
          entityId: habitId,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(restored.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return restored;
      });
    }, fallbackMessage: 'Unable to restore habit locally.');
  }

  @override
  Stream<List<HabitLogEntity>> watchLogsForDate(
    String userId,
    String localDate,
  ) {
    _requireUserId(userId);
    _requireDateString(localDate, 'localDate');
    return _db.habitDao
        .watchLogsForDate(userId, localDate)
        .map(
          (rows) => rows.map(DriftMappers.toHabitLog).toList(growable: false),
        );
  }

  @override
  Future<List<HabitLogEntity>> getLogsForDate(
    String userId,
    String localDate,
  ) async {
    _requireUserId(userId);
    _requireDateString(localDate, 'localDate');
    final rows = await _db.habitDao.getLogsForDate(userId, localDate);
    return rows.map(DriftMappers.toHabitLog).toList(growable: false);
  }

  @override
  Stream<List<HabitLogEntity>> watchLogsForHabit(
    String userId,
    String habitId,
  ) {
    _requireUserId(userId);
    return _db.habitDao
        .watchLogsForHabit(userId, habitId)
        .map(
          (rows) => rows.map(DriftMappers.toHabitLog).toList(growable: false),
        );
  }

  @override
  Stream<List<HabitLogEntity>> watchLogsInRange(
    String userId,
    String startDate,
    String endDate,
  ) {
    _requireUserId(userId);
    _requireDateString(startDate, 'startDate');
    _requireDateString(endDate, 'endDate');
    return _db.habitDao
        .watchLogsInRange(userId, startDate, endDate)
        .map(
          (rows) => rows.map(DriftMappers.toHabitLog).toList(growable: false),
        );
  }

  @override
  Stream<List<HabitLogEntity>> watchAllLogs(String userId) {
    _requireUserId(userId);
    return _db.habitDao
        .watchAllLogs(userId)
        .map(
          (rows) => rows.map(DriftMappers.toHabitLog).toList(growable: false),
        );
  }

  @override
  Future<void> reorderHabits({
    required String userId,
    required List<String> orderedHabitIds,
  }) async {
    _requireUserId(userId);
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        for (var i = 0; i < orderedHabitIds.length; i++) {
          final existing = await _db.habitDao.getHabit(
            userId,
            orderedHabitIds[i],
          );
          if (existing == null ||
              existing.deletedAt != null ||
              existing.sortOrder == i) {
            continue;
          }
          final updated = DriftMappers.toHabit(existing).copyWith(
            sortOrder: i,
            version: existing.version + 1,
            updatedAt: now,
          );
          await _db.habitDao.upsertHabit(_toHabitCompanion(updated));
          await _db.outboxDao.enqueueOperation(
            operationId: _uuid.v4(),
            userId: userId,
            entityType: 'habit',
            entityId: updated.id,
            operationType: OutboxOperationType.update.value,
            payloadJson: jsonEncode(updated.toPayloadJson()),
            baseServerVersion: existing.version,
            baseUpdatedAt: existing.updatedAt,
            createdAt: now,
          );
        }
      });
    }, fallbackMessage: 'Unable to reorder habits locally.');
  }

  @override
  Future<HabitLogEntity> createHabitLog({
    required String userId,
    required String habitId,
    required String localDate,
    double? valueNumeric,
    int? durationSeconds,
    required bool isCompleted,
    bool isSkipped = false,
    String? note,
    DateTime? occurredAt,
  }) async {
    _requireUserId(userId);
    _requireDateString(localDate, 'localDate');
    if (valueNumeric != null && valueNumeric < 0) {
      throw const ValidationFailure(
        userMessage: 'Check-in value cannot be negative.',
        debugCode: 'LOG_NEGATIVE_VALUE',
      );
    }
    if (durationSeconds != null && durationSeconds < 0) {
      throw const ValidationFailure(
        userMessage: 'Duration cannot be negative.',
        debugCode: 'LOG_NEGATIVE_DURATION',
      );
    }

    final now = DateTime.now().toUtc();
    final opId = _uuid.v4();
    final log = HabitLogEntity(
      id: _uuid.v4(),
      userId: userId,
      habitId: habitId,
      localDate: localDate,
      valueNumeric: valueNumeric,
      durationSeconds: durationSeconds,
      isCompleted: isCompleted,
      isSkipped: isSkipped,
      note: _trimOrNull(note),
      occurredAt: (occurredAt ?? now).toUtc(),
      operationId: opId,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await _db.runSafe(() async {
      await _db.transaction(() async {
        final parent = await _db.habitDao.getHabit(userId, habitId);
        if (parent == null || parent.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Cannot log progress for a missing or deleted habit.',
            debugCode: 'LOG_PARENT_HABIT_MISSING',
          );
        }

        await _db.habitDao.upsertHabitLog(_toLogCompanion(log));
        await _db.outboxDao.enqueueOperation(
          operationId: opId,
          userId: userId,
          entityType: 'habit_log',
          entityId: log.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(log.toPayloadJson()),
          baseServerVersion: null,
          baseUpdatedAt: null,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to save habit check-in locally.');

    return log;
  }

  @override
  Future<HabitLogEntity> updateHabitLog(HabitLogEntity log) async {
    _requireUserId(log.userId);
    _requireDateString(log.localDate, 'localDate');
    if (log.valueNumeric != null && log.valueNumeric! < 0) {
      throw const ValidationFailure(
        userMessage: 'Check-in value cannot be negative.',
        debugCode: 'LOG_NEGATIVE_VALUE',
      );
    }

    final now = DateTime.now().toUtc();
    final opId = _uuid.v4();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.habitDao.getHabitLog(log.userId, log.id);
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Check-in log was not found for this account.',
            debugCode: 'LOG_NOT_FOUND',
          );
        }
        final updated = log.copyWith(
          note: _trimOrNull(log.note),
          operationId: opId,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.habitDao.upsertHabitLog(_toLogCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: opId,
          userId: updated.userId,
          entityType: 'habit_log',
          entityId: updated.id,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update check-in locally.');
  }

  @override
  Future<void> softDeleteHabitLog({
    required String userId,
    required String logId,
  }) async {
    _requireUserId(userId);
    final now = DateTime.now().toUtc();
    final opId = _uuid.v4();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final existing = await _db.habitDao.getHabitLog(userId, logId);
        if (existing == null) {
          throw const ValidationFailure(
            userMessage: 'Check-in log was not found for this account.',
            debugCode: 'LOG_NOT_FOUND',
          );
        }
        if (existing.deletedAt != null) {
          return;
        }
        final tombstone = DriftMappers.toHabitLog(existing).copyWith(
          deletedAt: now,
          operationId: opId,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.habitDao.upsertHabitLog(_toLogCompanion(tombstone));
        await _db.outboxDao.enqueueOperation(
          operationId: opId,
          userId: userId,
          entityType: 'habit_log',
          entityId: logId,
          operationType: OutboxOperationType.delete.value,
          payloadJson: jsonEncode(tombstone.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to undo check-in locally.');
  }

  Future<void> _verifyOptionalReferences({
    required String userId,
    String? categoryId,
    String? routineId,
  }) async {
    if (categoryId != null) {
      final cat = await _db.organizationDao.getCategory(userId, categoryId);
      if (cat == null || cat.deletedAt != null) {
        throw const ValidationFailure(
          userMessage: 'Selected category does not belong to this account.',
          debugCode: 'CATEGORY_OWNERSHIP_INVALID',
        );
      }
    }
    if (routineId != null) {
      final routine = await _db.organizationDao.getRoutine(userId, routineId);
      if (routine == null || routine.deletedAt != null) {
        throw const ValidationFailure(
          userMessage: 'Selected routine does not belong to this account.',
          debugCode: 'ROUTINE_OWNERSHIP_INVALID',
        );
      }
    }
  }

  static String _validateHabitFields({
    required String name,
    required HabitType habitType,
    required HabitSchedule schedule,
    double? targetValue,
    double? dailyLimit,
    required String startDate,
    String? endDate,
  }) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure(
        userMessage: 'Habit name cannot be empty.',
        debugCode: 'HABIT_EMPTY_NAME',
      );
    }
    if (trimmedName.length > 100) {
      throw const ValidationFailure(
        userMessage: 'Habit name must be 100 characters or fewer.',
        debugCode: 'HABIT_NAME_TOO_LONG',
      );
    }
    schedule.validate();
    _requireDateString(startDate, 'startDate');
    if (endDate != null) {
      _requireDateString(endDate, 'endDate');
      if (endDate.compareTo(startDate) < 0) {
        throw const ValidationFailure(
          userMessage: 'End date cannot be earlier than start date.',
          debugCode: 'HABIT_END_BEFORE_START',
        );
      }
    }
    if ((habitType == HabitType.count ||
            habitType == HabitType.duration ||
            habitType == HabitType.measurement) &&
        (targetValue == null || targetValue <= 0)) {
      throw const ValidationFailure(
        userMessage: 'Target value must be greater than zero.',
        debugCode: 'HABIT_INVALID_TARGET',
      );
    }
    if (habitType == HabitType.limit &&
        (dailyLimit == null || dailyLimit < 0)) {
      throw const ValidationFailure(
        userMessage: 'Daily limit must be zero or greater.',
        debugCode: 'HABIT_INVALID_LIMIT',
      );
    }
    return trimmedName;
  }

  static void _requireUserId(String userId) {
    if (userId.trim().isEmpty) {
      throw const AuthenticationFailure(
        userMessage: 'An active user ID is required for local persistence.',
        debugCode: 'MISSING_USER_ID',
      );
    }
  }

  static void _requireDateString(String date, String fieldName) {
    if (!_dateOnlyPattern.hasMatch(date)) {
      throw ValidationFailure(
        userMessage: '$fieldName must use YYYY-MM-DD format.',
        debugCode: 'INVALID_DATE_FORMAT',
      );
    }
  }

  static String? _trimOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static HabitsCompanion _toHabitCompanion(HabitEntity h) {
    return HabitsCompanion(
      id: Value(h.id),
      userId: Value(h.userId),
      categoryId: Value(h.categoryId),
      routineId: Value(h.routineId),
      name: Value(h.name),
      description: Value(h.description),
      icon: Value(h.icon),
      color: Value(h.color),
      habitType: Value(h.habitType.value),
      behaviorDirection: Value(h.behaviorDirection.value),
      scheduleJson: Value(h.schedule.toJsonString()),
      targetValue: Value(h.targetValue),
      unit: Value(h.unit),
      dailyLimit: Value(h.dailyLimit),
      allowMultipleLogs: Value(h.allowMultipleLogs),
      startDate: Value(h.startDate),
      endDate: Value(h.endDate),
      reminderConfigJson: Value(h.reminderConfigJson),
      notes: Value(h.notes),
      isActive: Value(h.isActive),
      sortOrder: Value(h.sortOrder),
      version: Value(h.version),
      createdAt: Value(h.createdAt.toUtc()),
      updatedAt: Value(h.updatedAt.toUtc()),
      deletedAt: Value(h.deletedAt?.toUtc()),
      syncedAt: Value(h.syncedAt?.toUtc()),
    );
  }

  static HabitLogsCompanion _toLogCompanion(HabitLogEntity l) {
    return HabitLogsCompanion(
      id: Value(l.id),
      userId: Value(l.userId),
      habitId: Value(l.habitId),
      localDate: Value(l.localDate),
      valueNumeric: Value(l.valueNumeric),
      durationSeconds: Value(l.durationSeconds),
      isCompleted: Value(l.isCompleted),
      isSkipped: Value(l.isSkipped),
      note: Value(l.note),
      occurredAt: Value(l.occurredAt.toUtc()),
      operationId: Value(l.operationId),
      version: Value(l.version),
      createdAt: Value(l.createdAt.toUtc()),
      updatedAt: Value(l.updatedAt.toUtc()),
      deletedAt: Value(l.deletedAt?.toUtc()),
      syncedAt: Value(l.syncedAt?.toUtc()),
    );
  }
}
