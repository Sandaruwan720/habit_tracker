import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/services/export/csv_export_service.dart';
import 'package:habitflow/services/export/csv_file_writer_stub.dart'
    if (dart.library.io) 'package:habitflow/services/export/csv_file_writer_io.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

@immutable
class JsonBackupResult {
  const JsonBackupResult({
    required this.filename,
    required this.jsonContent,
    required this.totalRecords,
    this.filePath,
    this.shared = false,
    this.shareNote,
  });

  final String filename;
  final String jsonContent;
  final int totalRecords;
  final String? filePath;
  final bool shared;
  final String? shareNote;
}

@immutable
class JsonRestoreSummary {
  const JsonRestoreSummary({
    required this.categoriesRestored,
    required this.routinesRestored,
    required this.habitsRestored,
    required this.logsRestored,
    required this.goalsRestored,
    required this.goalLinksRestored,
    required this.remindersRestored,
    required this.achievementsRestored,
    required this.preferencesRestored,
  });

  final int categoriesRestored;
  final int routinesRestored;
  final int habitsRestored;
  final int logsRestored;
  final int goalsRestored;
  final int goalLinksRestored;
  final int remindersRestored;
  final int achievementsRestored;
  final bool preferencesRestored;

  int get totalRestored =>
      categoriesRestored +
      routinesRestored +
      habitsRestored +
      logsRestored +
      goalsRestored +
      goalLinksRestored +
      remindersRestored +
      achievementsRestored +
      (preferencesRestored ? 1 : 0);
}

/// Generates and restores full account-isolated JSON backups (`habitflow_backup_v1`)
/// backed by transactional Drift SQLite persistence and outbox enqueueing (§2.9, §9.12, §17).
class JsonBackupService {
  JsonBackupService({
    CsvFileWriterFn? fileWriter,
    CsvShareFn? fileSharer,
    Uuid? uuid,
  }) : _fileWriter = fileWriter ?? writeCsvFileImpl,
       _fileSharer = fileSharer ?? _defaultShareJson,
       _uuid = uuid ?? const Uuid();

  final CsvFileWriterFn _fileWriter;
  final CsvShareFn _fileSharer;
  final Uuid _uuid;

  static const String formatVersion = 'habitflow_backup_v1';

  /// Builds a sanitized full JSON backup of all active records owned by [userId].
  Future<({String jsonContent, int totalRecords})> buildAccountBackupJson({
    required AppDatabase db,
    required String userId,
  }) async {
    final prefs = await db.accountDao.getPreferences(userId);
    final categories = await (db.select(
      db.categories,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final routines = await (db.select(
      db.routines,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final habits = await (db.select(
      db.habits,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final logs = await (db.select(
      db.habitLogs,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final goals = await (db.select(
      db.goals,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final goalHabits = await (db.select(
      db.goalHabits,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final reminders = await (db.select(
      db.reminders,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).get();
    final achievements = await (db.select(
      db.achievements,
    )..where((t) => t.userId.equals(userId))).get();

    final payload = <String, dynamic>{
      'format': formatVersion,
      'schema_version': AppDatabase.currentSchemaVersion,
      'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
      'data': <String, dynamic>{
        'preferences': prefs == null
            ? null
            : DriftMappers.toPreferences(prefs).toPayloadJson(),
        'categories': categories
            .map((e) => DriftMappers.toCategory(e).toPayloadJson())
            .toList(growable: false),
        'routines': routines
            .map((e) => DriftMappers.toRoutine(e).toPayloadJson())
            .toList(growable: false),
        'habits': habits
            .map((e) => DriftMappers.toHabit(e).toPayloadJson())
            .toList(growable: false),
        'habit_logs': logs
            .map((e) => DriftMappers.toHabitLog(e).toPayloadJson())
            .toList(growable: false),
        'goals': goals
            .map((e) => DriftMappers.toGoal(e).toPayloadJson())
            .toList(growable: false),
        'goal_habits': goalHabits
            .map(
              (link) => <String, dynamic>{
                'id': link.id,
                'goal_id': link.goalId,
                'habit_id': link.habitId,
                'created_at': link.createdAt.toUtc().toIso8601String(),
                'updated_at': link.updatedAt.toUtc().toIso8601String(),
              },
            )
            .toList(growable: false),
        'reminders': reminders
            .map((e) => DriftMappers.toReminder(e).toPayloadJson())
            .toList(growable: false),
        'achievements': achievements
            .map((e) => DriftMappers.toAchievement(e).toPayloadJson())
            .toList(growable: false),
      },
    };

    final totalRecords =
        (prefs != null ? 1 : 0) +
        categories.length +
        routines.length +
        habits.length +
        logs.length +
        goals.length +
        goalHabits.length +
        reminders.length +
        achievements.length;

    const encoder = JsonEncoder.withIndent('  ');
    return (jsonContent: encoder.convert(payload), totalRecords: totalRecords);
  }

  /// Writes the account JSON backup to disk and optionally invokes the share sheet.
  Future<JsonBackupResult> exportAccountBackup({
    required AppDatabase db,
    required String userId,
    required String todayLocalDate,
    bool openShareSheet = true,
  }) async {
    final built = await buildAccountBackupJson(db: db, userId: userId);
    final filename = 'habitflow_backup_$todayLocalDate.json';
    final path = await _fileWriter(
      filename: filename,
      content: built.jsonContent,
    );

    var shared = false;
    String? shareNote;
    if (openShareSheet) {
      try {
        shared = await _fileSharer(
          filePath: path,
          subject: 'HabitFlow Backup ($todayLocalDate)',
        );
        if (!shared) {
          shareNote = 'Saved to $path';
        }
      } catch (e) {
        shareNote = 'Saved to $path (share sheet unavailable: $e)';
      }
    }

    return JsonBackupResult(
      filename: filename,
      jsonContent: built.jsonContent,
      totalRecords: built.totalRecords,
      filePath: path,
      shared: shared,
      shareNote: shareNote,
    );
  }

  /// Parses and validates a JSON backup payload without mutating local storage.
  static Map<String, dynamic> parseAndValidateBackup(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (error) {
      throw ValidationFailure(
        userMessage: 'Selected file is not valid JSON.',
        debugCode: 'BACKUP_INVALID_JSON',
        cause: error,
      );
    }
    if (decoded is! Map) {
      throw const ValidationFailure(
        userMessage: 'Backup file root must be a JSON object.',
        debugCode: 'BACKUP_INVALID_ROOT',
      );
    }
    final root = Map<String, dynamic>.from(decoded);
    if (root['format'] != formatVersion || root['data'] is! Map) {
      throw const ValidationFailure(
        userMessage: 'Unsupported backup format. Please select a HabitFlow v1 JSON backup.',
        debugCode: 'BACKUP_UNSUPPORTED_FORMAT',
      );
    }
    return Map<String, dynamic>.from(root['data'] as Map);
  }

  /// Restores a validated JSON backup strictly scoped to [userId] inside one
  /// atomic SQLite transaction, queuing outbox operations so restored records
  /// synchronize safely to Supabase when online.
  Future<JsonRestoreSummary> restoreAccountBackup({
    required AppDatabase db,
    required String userId,
    required String rawJson,
  }) async {
    final data = parseAndValidateBackup(rawJson);
    final now = DateTime.now().toUtc();

    final prefsRaw = data['preferences'];
    final categoriesList = _readMapList(data['categories']);
    final routinesList = _readMapList(data['routines']);
    final habitsList = _readMapList(data['habits']);
    final logsList = _readMapList(data['habit_logs']);
    final goalsList = _readMapList(data['goals']);
    final linksList = _readMapList(data['goal_habits']);
    final remindersList = _readMapList(data['reminders']);
    final achievementsList = _readMapList(data['achievements']);

    return db.runSafe(() async {
      return db.transaction(() async {
        var preferencesRestored = false;
        if (prefsRaw is Map) {
          final row = Map<String, dynamic>.from(prefsRaw);
          final existingPrefs = await db.accountDao.getPreferences(userId);
          final prefId =
              existingPrefs?.id ?? (row['id']?.toString() ?? _uuid.v4());
          final quietRaw = row['quiet_hours'] ?? row['quiet_hours_json'];
          final quietStr = quietRaw == null
              ? null
              : (quietRaw is String ? quietRaw : jsonEncode(quietRaw));
          final version = (existingPrefs?.version ?? 0) + 1;
          await db.accountDao.upsertPreferences(
            UserPreferencesTableCompanion(
              id: Value(prefId),
              userId: Value(userId),
              theme: Value((row['theme'] ?? 'system').toString()),
              dateFormat: Value((row['date_format'] ?? 'MMM d, y').toString()),
              timeFormat: Value((row['time_format'] ?? '12h').toString()),
              notificationsEnabled: Value(
                row['notifications_enabled'] != false,
              ),
              quietHoursJson: Value(quietStr),
              dailyReviewTime: Value(row['daily_review_time']?.toString()),
              gamificationEnabled: Value(row['gamification_enabled'] == true),
              version: Value(version),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              syncedAt: const Value(null),
            ),
          );
          final savedPref = await db.accountDao.getPreferences(userId);
          if (savedPref != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'user_preferences',
              entityId: prefId,
              operationType: existingPrefs == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toPreferences(savedPref).toPayloadJson(),
              ),
              baseServerVersion: existingPrefs?.version,
              createdAt: now,
            );
          }
          preferencesRestored = true;
        }

        final categoryIds = <String>{};
        var categoriesRestored = 0;
        for (final row in categoriesList) {
          final id = row['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;
          final existing = await db.organizationDao.getCategory(userId, id);
          final version = (existing?.version ?? 0) + 1;
          await db.organizationDao.upsertCategory(
            CategoriesCompanion(
              id: Value(id),
              userId: Value(userId),
              name: Value((row['name'] ?? 'Category').toString()),
              icon: Value((row['icon'] ?? 'folder').toString()),
              color: Value(_asInt(row['color']) ?? 0xFF0F766E),
              sortOrder: Value(_asInt(row['sort_order']) ?? 0),
              version: Value(version),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncedAt: const Value(null),
            ),
          );
          final saved = await db.organizationDao.getCategory(userId, id);
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'category',
              entityId: id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toCategory(saved).toPayloadJson(),
              ),
              baseServerVersion: existing?.version,
              createdAt: now,
            );
            categoryIds.add(id);
            categoriesRestored++;
          }
        }

        final routineIds = <String>{};
        var routinesRestored = 0;
        for (final row in routinesList) {
          final id = row['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;
          final existing = await db.organizationDao.getRoutine(userId, id);
          final version = (existing?.version ?? 0) + 1;
          await db.organizationDao.upsertRoutine(
            RoutinesCompanion(
              id: Value(id),
              userId: Value(userId),
              name: Value((row['name'] ?? 'Routine').toString()),
              description: Value(row['description']?.toString()),
              timeOfDay: Value((row['time_of_day'] ?? 'anytime').toString()),
              sortOrder: Value(_asInt(row['sort_order']) ?? 0),
              version: Value(version),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncedAt: const Value(null),
            ),
          );
          final saved = await db.organizationDao.getRoutine(userId, id);
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'routine',
              entityId: id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toRoutine(saved).toPayloadJson(),
              ),
              baseServerVersion: existing?.version,
              createdAt: now,
            );
            routineIds.add(id);
            routinesRestored++;
          }
        }

        final habitIds = <String>{};
        var habitsRestored = 0;
        for (final row in habitsList) {
          final id = row['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;
          final existing = await db.habitDao.getHabit(userId, id);
          final version = (existing?.version ?? 0) + 1;

          final rawCat = row['category_id']?.toString();
          final validCat =
              rawCat != null &&
                  (categoryIds.contains(rawCat) ||
                      await db.organizationDao.getCategory(userId, rawCat) !=
                          null)
              ? rawCat
              : null;
          final rawRoutine = row['routine_id']?.toString();
          final validRoutine =
              rawRoutine != null &&
                  (routineIds.contains(rawRoutine) ||
                      await db.organizationDao.getRoutine(userId, rawRoutine) !=
                          null)
              ? rawRoutine
              : null;

          final rawSchedule = row['schedule_json'];
          final scheduleJson = rawSchedule is String
              ? rawSchedule
              : rawSchedule is Map
              ? jsonEncode(
                  HabitSchedule.fromJson(Map<String, dynamic>.from(rawSchedule))
                      .toJson(),
                )
              : const HabitSchedule.everyDay().toJsonString();
          final rawReminder = row['reminder_config'];
          final reminderStr = rawReminder == null
              ? null
              : (rawReminder is String ? rawReminder : jsonEncode(rawReminder));

          await db.habitDao.upsertHabit(
            HabitsCompanion(
              id: Value(id),
              userId: Value(userId),
              categoryId: Value(validCat),
              routineId: Value(validRoutine),
              name: Value((row['name'] ?? 'Habit').toString()),
              description: Value(row['description']?.toString()),
              icon: Value((row['icon'] ?? 'check_circle').toString()),
              color: Value(_asInt(row['color']) ?? 0xFF0F766E),
              habitType: Value((row['habit_type'] ?? 'boolean').toString()),
              behaviorDirection: Value(
                (row['behavior_direction'] ?? 'positive').toString(),
              ),
              scheduleJson: Value(scheduleJson),
              targetValue: Value(_asDouble(row['target_value'])),
              unit: Value(row['unit']?.toString()),
              dailyLimit: Value(_asDouble(row['daily_limit'])),
              allowMultipleLogs: Value(row['allow_multiple_logs'] == true),
              startDate: Value((row['start_date'] ?? '2026-01-01').toString()),
              endDate: Value(row['end_date']?.toString()),
              reminderConfigJson: Value(reminderStr),
              notes: Value(row['notes']?.toString()),
              isActive: Value(row['is_active'] != false),
              sortOrder: Value(_asInt(row['sort_order']) ?? 0),
              version: Value(version),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncedAt: const Value(null),
            ),
          );
          final saved = await db.habitDao.getHabit(userId, id);
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'habit',
              entityId: id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toHabit(saved).toPayloadJson(),
              ),
              baseServerVersion: existing?.version,
              createdAt: now,
            );
            habitIds.add(id);
            habitsRestored++;
          }
        }

        var logsRestored = 0;
        for (final row in logsList) {
          final id = row['id']?.toString().trim() ?? '';
          final habitId = row['habit_id']?.toString().trim() ?? '';
          if (id.isEmpty ||
              habitId.isEmpty ||
              (!habitIds.contains(habitId) &&
                  await db.habitDao.getHabit(userId, habitId) == null)) {
            continue;
          }
          final existing = await db.habitDao.getHabitLog(userId, id);
          final version = (existing?.version ?? 0) + 1;
          await db.habitDao.upsertHabitLog(
            HabitLogsCompanion(
              id: Value(id),
              userId: Value(userId),
              habitId: Value(habitId),
              localDate: Value((row['local_date'] ?? '2026-01-01').toString()),
              valueNumeric: Value(_asDouble(row['value_numeric'])),
              durationSeconds: Value(_asInt(row['duration_seconds'])),
              isCompleted: Value(row['is_completed'] == true),
              isSkipped: Value(row['is_skipped'] == true),
              note: Value(row['note']?.toString()),
              occurredAt: Value(_parseDateTime(row['occurred_at']) ?? now),
              operationId: Value(row['operation_id']?.toString()),
              version: Value(version),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncedAt: const Value(null),
            ),
          );
          final saved = await db.habitDao.getHabitLog(userId, id);
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'habit_log',
              entityId: id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toHabitLog(saved).toPayloadJson(),
              ),
              baseServerVersion: existing?.version,
              createdAt: now,
            );
            logsRestored++;
          }
        }

        final goalIds = <String>{};
        var goalsRestored = 0;
        for (final row in goalsList) {
          final id = row['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;
          final existing = await db.goalDao.getGoal(userId, id);
          final version = (existing?.version ?? 0) + 1;
          await db.goalDao.upsertGoal(
            GoalsCompanion(
              id: Value(id),
              userId: Value(userId),
              title: Value((row['title'] ?? 'Goal').toString()),
              description: Value(row['description']?.toString()),
              targetValue: Value(_asDouble(row['target_value']) ?? 1.0),
              unit: Value((row['unit'] ?? 'units').toString()),
              startDate: Value((row['start_date'] ?? '2026-01-01').toString()),
              dueDate: Value(row['due_date']?.toString()),
              status: Value((row['status'] ?? 'active').toString()),
              version: Value(version),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncedAt: const Value(null),
            ),
          );
          final saved = await db.goalDao.getGoal(userId, id);
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'goal',
              entityId: id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toGoal(saved).toPayloadJson(),
              ),
              baseServerVersion: existing?.version,
              createdAt: now,
            );
            goalIds.add(id);
            goalsRestored++;
          }
        }

        var goalLinksRestored = 0;
        for (final row in linksList) {
          final id = row['id']?.toString().trim() ?? '';
          final goalId = row['goal_id']?.toString().trim() ?? '';
          final habitId = row['habit_id']?.toString().trim() ?? '';
          if (id.isEmpty ||
              (!goalIds.contains(goalId) &&
                  await db.goalDao.getGoal(userId, goalId) == null) ||
              (!habitIds.contains(habitId) &&
                  await db.habitDao.getHabit(userId, habitId) == null)) {
            continue;
          }
          await db.goalDao.upsertGoalHabit(
            GoalHabitsCompanion(
              id: Value(id),
              userId: Value(userId),
              goalId: Value(goalId),
              habitId: Value(habitId),
              createdAt: Value(_parseDateTime(row['created_at']) ?? now),
              updatedAt: Value(now),
              deletedAt: const Value(null),
              syncedAt: const Value(null),
            ),
          );
          await db.outboxDao.enqueueOperation(
            operationId: _uuid.v4(),
            userId: userId,
            entityType: 'goal_habit',
            entityId: id,
            operationType: OutboxOperationType.insert.value,
            payloadJson: jsonEncode({
              'id': id,
              'user_id': userId,
              'goal_id': goalId,
              'habit_id': habitId,
              'created_at': now.toIso8601String(),
              'updated_at': now.toIso8601String(),
            }),
            createdAt: now,
          );
          goalLinksRestored++;
        }

        var remindersRestored = 0;
        for (final row in remindersList) {
          final id = row['id']?.toString().trim() ?? '';
          final habitId = row['habit_id']?.toString().trim() ?? '';
          if (id.isEmpty ||
              (!habitIds.contains(habitId) &&
                  await db.habitDao.getHabit(userId, habitId) == null)) {
            continue;
          }
          final existing =
              await (db.select(db.reminders)
                    ..where((t) => t.userId.equals(userId) & t.id.equals(id)))
                  .getSingleOrNull();
          final version = (existing?.version ?? 0) + 1;
          final daysRaw = row['days_of_week'];
          final daysJson = daysRaw == null
              ? '[]'
              : (daysRaw is String ? daysRaw : jsonEncode(daysRaw));
          await db
              .into(db.reminders)
              .insertOnConflictUpdate(
                RemindersCompanion(
                  id: Value(id),
                  userId: Value(userId),
                  habitId: Value(habitId),
                  reminderTime: Value(
                    (row['reminder_time'] ?? '09:00').toString(),
                  ),
                  timezone: Value((row['timezone'] ?? 'UTC').toString()),
                  daysOfWeekJson: Value(daysJson),
                  enabled: Value(row['enabled'] != false),
                  version: Value(version),
                  createdAt: Value(_parseDateTime(row['created_at']) ?? now),
                  updatedAt: Value(now),
                  deletedAt: const Value(null),
                  syncedAt: const Value(null),
                ),
              );
          final saved =
              await (db.select(db.reminders)
                    ..where((t) => t.userId.equals(userId) & t.id.equals(id)))
                  .getSingleOrNull();
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'reminder',
              entityId: id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toReminder(saved).toPayloadJson(),
              ),
              baseServerVersion: existing?.version,
              createdAt: now,
            );
            remindersRestored++;
          }
        }

        var achievementsRestored = 0;
        for (final row in achievementsList) {
          final id = row['id']?.toString().trim() ?? '';
          final key = row['achievement_key']?.toString().trim() ?? '';
          if (id.isEmpty || key.isEmpty) continue;
          final metaRaw = row['metadata'];
          final metaJson = metaRaw == null
              ? '{}'
              : (metaRaw is String ? metaRaw : jsonEncode(metaRaw));
          final existing =
              await (db.select(db.achievements)..where(
                    (t) =>
                        t.userId.equals(userId) & t.achievementKey.equals(key),
                  ))
                  .getSingleOrNull();
          final targetId = existing?.id ?? id;
          await db
              .into(db.achievements)
              .insertOnConflictUpdate(
                AchievementsCompanion(
                  id: Value(targetId),
                  userId: Value(userId),
                  achievementKey: Value(key),
                  earnedAt: Value(_parseDateTime(row['earned_at']) ?? now),
                  metadataJson: Value(metaJson),
                  syncedAt: const Value(null),
                ),
              );
          final saved =
              await (db.select(db.achievements)..where(
                    (t) =>
                        t.userId.equals(userId) & t.achievementKey.equals(key),
                  ))
                  .getSingleOrNull();
          if (saved != null) {
            await db.outboxDao.enqueueOperation(
              operationId: _uuid.v4(),
              userId: userId,
              entityType: 'achievement',
              entityId: saved.id,
              operationType: existing == null
                  ? OutboxOperationType.insert.value
                  : OutboxOperationType.update.value,
              payloadJson: jsonEncode(
                DriftMappers.toAchievement(saved).toPayloadJson(),
              ),
              createdAt: now,
            );
            achievementsRestored++;
          }
        }

        return JsonRestoreSummary(
          categoriesRestored: categoriesRestored,
          routinesRestored: routinesRestored,
          habitsRestored: habitsRestored,
          logsRestored: logsRestored,
          goalsRestored: goalsRestored,
          goalLinksRestored: goalLinksRestored,
          remindersRestored: remindersRestored,
          achievementsRestored: achievementsRestored,
          preferencesRestored: preferencesRestored,
        );
      });
    }, fallbackMessage: 'Unable to restore JSON backup locally.');
  }

  static List<Map<String, dynamic>> _readMapList(Object? raw) {
    if (raw is! List) {
      return const [];
    }
    return raw
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList(growable: false);
  }

  static DateTime? _parseDateTime(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim())?.toUtc();
    }
    return null;
  }

  static int? _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return raw == null ? null : int.tryParse(raw.toString());
  }

  static double? _asDouble(Object? raw) {
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    return raw == null ? null : double.tryParse(raw.toString());
  }

  static Future<bool> _defaultShareJson({
    required String filePath,
    required String subject,
  }) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath, mimeType: 'application/json')],
        subject: subject,
      ),
    );
    return result.status == ShareResultStatus.success;
  }
}

final jsonBackupServiceProvider = Provider<JsonBackupService>(
  (ref) => JsonBackupService(),
);
