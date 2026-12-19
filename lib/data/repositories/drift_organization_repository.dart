import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/habit_category.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:uuid/uuid.dart';

class DriftCategoryRepository implements CategoryLocalRepository {
  DriftCategoryRepository(this._db, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  @override
  Stream<List<HabitCategory>> watchCategories(String userId) {
    return _db.organizationDao
        .watchActiveCategories(userId)
        .map(
          (rows) => rows.map(DriftMappers.toCategory).toList(growable: false),
        );
  }

  @override
  Future<HabitCategory> createCategory({
    required String userId,
    required String name,
    required String icon,
    required int color,
    int sortOrder = 0,
  }) async {
    final trimmed = _validateName(name, 'Category');
    final now = DateTime.now().toUtc();
    final category = HabitCategory(
      id: _uuid.v4(),
      userId: userId,
      name: trimmed,
      icon: icon.trim().isEmpty ? 'folder' : icon.trim(),
      color: color,
      sortOrder: sortOrder,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await _db.runSafe(() async {
      await _db.transaction(() async {
        await _db.organizationDao.upsertCategory(_toCompanion(category));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'category',
          entityId: category.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(category.toPayloadJson()),
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to save category locally.');

    return category;
  }

  @override
  Future<HabitCategory> updateCategory(HabitCategory category) async {
    final trimmed = _validateName(category.name, 'Category');
    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.organizationDao.getCategory(
          category.userId,
          category.id,
        );
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Category was not found for this account.',
            debugCode: 'CATEGORY_NOT_FOUND',
          );
        }
        final updated = category.copyWith(
          name: trimmed,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.organizationDao.upsertCategory(_toCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: updated.userId,
          entityType: 'category',
          entityId: updated.id,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update category locally.');
  }

  @override
  Future<void> softDeleteCategory({
    required String userId,
    required String categoryId,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final existing = await _db.organizationDao.getCategory(
          userId,
          categoryId,
        );
        if (existing == null || existing.deletedAt != null) {
          return;
        }
        final tombstone = DriftMappers.toCategory(existing).copyWith(
          deletedAt: now,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.organizationDao.upsertCategory(_toCompanion(tombstone));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'category',
          entityId: categoryId,
          operationType: OutboxOperationType.delete.value,
          payloadJson: jsonEncode(tombstone.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to delete category locally.');
  }

  static CategoriesCompanion _toCompanion(HabitCategory c) {
    return CategoriesCompanion(
      id: Value(c.id),
      userId: Value(c.userId),
      name: Value(c.name),
      icon: Value(c.icon),
      color: Value(c.color),
      sortOrder: Value(c.sortOrder),
      version: Value(c.version),
      createdAt: Value(c.createdAt.toUtc()),
      updatedAt: Value(c.updatedAt.toUtc()),
      deletedAt: Value(c.deletedAt?.toUtc()),
      syncedAt: Value(c.syncedAt?.toUtc()),
    );
  }
}

class DriftRoutineRepository implements RoutineLocalRepository {
  DriftRoutineRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  @override
  Stream<List<HabitRoutine>> watchRoutines(String userId) {
    return _db.organizationDao
        .watchActiveRoutines(userId)
        .map(
          (rows) => rows.map(DriftMappers.toRoutine).toList(growable: false),
        );
  }

  @override
  Future<HabitRoutine> createRoutine({
    required String userId,
    required String name,
    String? description,
    RoutineTimeOfDay timeOfDay = RoutineTimeOfDay.anytime,
    int sortOrder = 0,
  }) async {
    final trimmed = _validateName(name, 'Routine');
    final now = DateTime.now().toUtc();
    final routine = HabitRoutine(
      id: _uuid.v4(),
      userId: userId,
      name: trimmed,
      description: description?.trim().isEmpty == true
          ? null
          : description?.trim(),
      timeOfDay: timeOfDay,
      sortOrder: sortOrder,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    await _db.runSafe(() async {
      await _db.transaction(() async {
        await _db.organizationDao.upsertRoutine(_toCompanion(routine));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'routine',
          entityId: routine.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(routine.toPayloadJson()),
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to save routine locally.');

    return routine;
  }

  @override
  Future<HabitRoutine> updateRoutine(HabitRoutine routine) async {
    final trimmed = _validateName(routine.name, 'Routine');
    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.organizationDao.getRoutine(
          routine.userId,
          routine.id,
        );
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Routine was not found for this account.',
            debugCode: 'ROUTINE_NOT_FOUND',
          );
        }
        final updated = routine.copyWith(
          name: trimmed,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.organizationDao.upsertRoutine(_toCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: updated.userId,
          entityType: 'routine',
          entityId: updated.id,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update routine locally.');
  }

  @override
  Future<void> softDeleteRoutine({
    required String userId,
    required String routineId,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final existing = await _db.organizationDao.getRoutine(
          userId,
          routineId,
        );
        if (existing == null || existing.deletedAt != null) {
          return;
        }
        final tombstone = DriftMappers.toRoutine(existing).copyWith(
          deletedAt: now,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db.organizationDao.upsertRoutine(_toCompanion(tombstone));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'routine',
          entityId: routineId,
          operationType: OutboxOperationType.delete.value,
          payloadJson: jsonEncode(tombstone.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to delete routine locally.');
  }

  @override
  Future<void> reorderRoutines({
    required String userId,
    required List<String> orderedRoutineIds,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        for (var i = 0; i < orderedRoutineIds.length; i++) {
          final existing = await _db.organizationDao.getRoutine(
            userId,
            orderedRoutineIds[i],
          );
          if (existing == null ||
              existing.deletedAt != null ||
              existing.sortOrder == i) {
            continue;
          }
          final updated = DriftMappers.toRoutine(existing).copyWith(
            sortOrder: i,
            version: existing.version + 1,
            updatedAt: now,
          );
          await _db.organizationDao.upsertRoutine(_toCompanion(updated));
          await _db.outboxDao.enqueueOperation(
            operationId: _uuid.v4(),
            userId: userId,
            entityType: 'routine',
            entityId: updated.id,
            operationType: OutboxOperationType.update.value,
            payloadJson: jsonEncode(updated.toPayloadJson()),
            baseServerVersion: existing.version,
            baseUpdatedAt: existing.updatedAt,
            createdAt: now,
          );
        }
      });
    }, fallbackMessage: 'Unable to reorder routines locally.');
  }

  static RoutinesCompanion _toCompanion(HabitRoutine r) {
    return RoutinesCompanion(
      id: Value(r.id),
      userId: Value(r.userId),
      name: Value(r.name),
      description: Value(r.description),
      timeOfDay: Value(r.timeOfDay.value),
      sortOrder: Value(r.sortOrder),
      version: Value(r.version),
      createdAt: Value(r.createdAt.toUtc()),
      updatedAt: Value(r.updatedAt.toUtc()),
      deletedAt: Value(r.deletedAt?.toUtc()),
      syncedAt: Value(r.syncedAt?.toUtc()),
    );
  }
}

String _validateName(String raw, String entityLabel) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw ValidationFailure(
      userMessage: '$entityLabel name cannot be empty.',
      debugCode: 'EMPTY_${entityLabel.toUpperCase()}_NAME',
    );
  }
  return trimmed;
}
