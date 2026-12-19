import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/quiet_hours_config.dart';
import 'package:habitflow/domain/entities/reminder_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:uuid/uuid.dart';

class DriftReminderRepository implements ReminderLocalRepository {
  DriftReminderRepository(this._db, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  static final RegExp _hhmmPattern = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

  @override
  Stream<List<ReminderEntity>> watchReminders(String userId) {
    return (_db.select(_db.reminders)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.reminderTime)]))
        .watch()
        .map(
          (rows) => rows.map(DriftMappers.toReminder).toList(growable: false),
        );
  }

  @override
  Stream<List<ReminderEntity>> watchRemindersForHabit(
    String userId,
    String habitId,
  ) {
    return (_db.select(_db.reminders)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.habitId.equals(habitId) &
                t.deletedAt.isNull(),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.reminderTime)]))
        .watch()
        .map(
          (rows) => rows.map(DriftMappers.toReminder).toList(growable: false),
        );
  }

  @override
  Future<ReminderEntity> createReminder({
    required String userId,
    required String habitId,
    required String reminderTime,
    required String timezone,
    List<int> daysOfWeek = const [],
    bool enabled = true,
  }) async {
    final normalizedTime = _validateAndNormalizeTime(reminderTime);
    final normalizedDays = _normalizeDays(daysOfWeek);
    final now = DateTime.now().toUtc();
    final reminder = ReminderEntity(
      id: _uuid.v4(),
      userId: userId,
      habitId: habitId,
      reminderTime: normalizedTime,
      timezone: timezone.trim().isEmpty ? 'UTC' : timezone.trim(),
      daysOfWeek: normalizedDays,
      enabled: enabled,
      version: 1,
      createdAt: now,
      updatedAt: now,
    );

    return _db.runSafe(() async {
      await _db.transaction(() async {
        final habit = await _db.habitDao.getHabit(userId, habitId);
        if (habit == null || habit.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Habit not found for this account.',
            debugCode: 'REMINDER_HABIT_NOT_FOUND',
          );
        }
        await _db
            .into(_db.reminders)
            .insertOnConflictUpdate(_toCompanion(reminder));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'reminder',
          entityId: reminder.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(reminder.toPayloadJson()),
          createdAt: now,
        );
      });
      return reminder;
    }, fallbackMessage: 'Unable to save reminder locally.');
  }

  @override
  Future<ReminderEntity> updateReminder(ReminderEntity reminder) async {
    final normalizedTime = _validateAndNormalizeTime(reminder.reminderTime);
    final normalizedDays = _normalizeDays(reminder.daysOfWeek);
    final now = DateTime.now().toUtc();

    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing =
            await (_db.select(_db.reminders)..where(
                  (t) =>
                      t.userId.equals(reminder.userId) &
                      t.id.equals(reminder.id),
                ))
                .getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          throw const ValidationFailure(
            userMessage: 'Reminder was not found for this account.',
            debugCode: 'REMINDER_NOT_FOUND',
          );
        }
        final updated = reminder.copyWith(
          reminderTime: normalizedTime,
          daysOfWeek: normalizedDays,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db
            .into(_db.reminders)
            .insertOnConflictUpdate(_toCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: updated.userId,
          entityType: 'reminder',
          entityId: updated.id,
          operationType: OutboxOperationType.update.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to update reminder locally.');
  }

  @override
  Future<void> softDeleteReminder({
    required String userId,
    required String reminderId,
  }) async {
    final now = DateTime.now().toUtc();
    await _db.runSafe(() async {
      await _db.transaction(() async {
        final existing =
            await (_db.select(_db.reminders)..where(
                  (t) => t.userId.equals(userId) & t.id.equals(reminderId),
                ))
                .getSingleOrNull();
        if (existing == null || existing.deletedAt != null) {
          return;
        }
        final tombstone = DriftMappers.toReminder(existing).copyWith(
          enabled: false,
          deletedAt: now,
          version: existing.version + 1,
          updatedAt: now,
        );
        await _db
            .into(_db.reminders)
            .insertOnConflictUpdate(_toCompanion(tombstone));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'reminder',
          entityId: reminderId,
          operationType: OutboxOperationType.delete.value,
          payloadJson: jsonEncode(tombstone.toPayloadJson()),
          baseServerVersion: existing.version,
          baseUpdatedAt: existing.updatedAt,
          createdAt: now,
        );
      });
    }, fallbackMessage: 'Unable to delete reminder locally.');
  }

  static String _validateAndNormalizeTime(String raw) {
    final trimmed = raw.trim();
    if (!_hhmmPattern.hasMatch(trimmed)) {
      final parsed = QuietHoursConfig.parseTime(trimmed);
      if (trimmed.isEmpty) {
        throw const ValidationFailure(
          userMessage: 'Reminder time must use HH:mm format.',
          debugCode: 'REMINDER_INVALID_TIME',
        );
      }
      return '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
    }
    return trimmed;
  }

  static List<int> _normalizeDays(List<int> days) {
    return days
        .where((d) => d >= DateTime.monday && d <= DateTime.sunday)
        .toSet()
        .toList()
      ..sort();
  }

  static RemindersCompanion _toCompanion(ReminderEntity r) {
    return RemindersCompanion(
      id: Value(r.id),
      userId: Value(r.userId),
      habitId: Value(r.habitId),
      reminderTime: Value(r.reminderTime),
      timezone: Value(r.timezone),
      daysOfWeekJson: Value(r.daysOfWeekJson),
      enabled: Value(r.enabled),
      version: Value(r.version),
      createdAt: Value(r.createdAt.toUtc()),
      updatedAt: Value(r.updatedAt.toUtc()),
      deletedAt: Value(r.deletedAt?.toUtc()),
      syncedAt: Value(r.syncedAt?.toUtc()),
    );
  }
}
