import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../database/database_helper.dart';
import '../sync/sync_outbox_item.dart';
import '../sync/sync_outbox_repository.dart';

class RestoreSummary {
  const RestoreSummary({
    required this.habitsRestored,
    required this.logsRestored,
    required this.tasksRestored,
    required this.profileRestored,
    required this.preferencesRestored,
  });

  final int habitsRestored;
  final int logsRestored;
  final int tasksRestored;
  final bool profileRestored;
  final bool preferencesRestored;
}

/// Non-destructive personal data export (JSON/CSV) and validated JSON restore.
/// Preserves all unsynchronized local changes and queues restored items for sync.
class DataExportBackupService {
  DataExportBackupService({
    Future<Database> Function()? dbProvider,
    SyncOutboxRepository? outbox,
  })  : _dbProvider = dbProvider ?? (() => DatabaseHelper.database),
        _outbox = outbox ?? SyncOutboxRepository();

  final Future<Database> Function() _dbProvider;
  final SyncOutboxRepository _outbox;

  Future<String> exportUserJson(String userId) async {
    final db = await _dbProvider();
    final profile = await db.query(
      'user_profiles',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
    );
    final prefs = await db.query(
      'user_preferences',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
    );
    final habits = await db.query(
      'habits',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
    );
    final logs = await db.query(
      'habit_logs',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
    );
    final tasks = await db.query(
      'tasks',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
    );

    final sanitizedProfile = profile.map((row) {
      final copy = Map<String, Object?>.from(row);
      copy.remove('local_avatar_bytes');
      copy.remove('local_avatar_path');
      return copy;
    }).toList();

    final payload = {
      'schema': 'habitflow_backup_v1',
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'user_id': userId,
      'profile': sanitizedProfile.isNotEmpty ? sanitizedProfile.first : null,
      'preferences': prefs.isNotEmpty ? prefs.first : null,
      'habits': habits,
      'habit_logs': logs,
      'tasks': tasks,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<String> exportUserCsv(String userId) async {
    final db = await _dbProvider();
    final habits = await db.query(
      'habits',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      orderBy: 'created_at ASC',
    );
    final logs = await db.query(
      'habit_logs',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      orderBy: 'completed_at DESC',
    );
    final habitNames = {
      for (final h in habits) (h['id'] as String): (h['name'] as String? ?? ''),
    };

    final buf = StringBuffer()
      ..writeln('type,id,name_or_title,frequency_or_status,timestamp_or_due,note');
    for (final h in habits) {
      buf.writeln([
        'habit',
        _csvCell(h['id']),
        _csvCell(h['name']),
        _csvCell(h['frequency']),
        _csvCell(h['created_at']),
        _csvCell(h['description']),
      ].join(','));
    }
    for (final l in logs) {
      final hId = l['habit_id'] as String?;
      buf.writeln([
        'habit_log',
        _csvCell(l['id']),
        _csvCell(habitNames[hId] ?? hId),
        'completed',
        _csvCell(l['completed_at']),
        _csvCell(l['note']),
      ].join(','));
    }
    final tasks = await db.query(
      'tasks',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      orderBy: 'created_at ASC',
    );
    for (final t in tasks) {
      buf.writeln([
        'task',
        _csvCell(t['id']),
        _csvCell(t['title']),
        _csvCell(t['status']),
        _csvCell(t['due_on']),
        _csvCell(t['description']),
      ].join(','));
    }
    return buf.toString();
  }

  Future<String?> saveExportToFile({
    required String content,
    required String filename,
  }) async {
    if (kIsWeb) return null;
    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, filename);
    final file = File(filePath);
    await file.writeAsString(content, flush: true);
    return filePath;
  }

  /// Restores from JSON backup non-destructively:
  /// existing rows with `sync_pending = 1` are never overwritten,
  /// and restored rows are enqueued to `sync_outbox`.
  Future<RestoreSummary> restoreFromJson({
    required String currentUserId,
    required String jsonText,
  }) async {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic> ||
        decoded['schema'] != 'habitflow_backup_v1') {
      throw FormatException(
        'Invalid backup format. Please select a valid HabitFlow JSON backup.',
      );
    }

    final db = await _dbProvider();
    int habitsRestored = 0;
    int logsRestored = 0;
    int tasksRestored = 0;
    bool profileRestored = false;
    bool prefsRestored = false;

    await db.transaction((txn) async {
      final habitsList = (decoded['habits'] as List?) ?? const [];
      for (final raw in habitsList) {
        if (raw is! Map) continue;
        final row = Map<String, Object?>.from(raw);
        final id = row['id'] as String?;
        if (id == null || id.isEmpty) continue;
        row['user_id'] = currentUserId;
        final pending = await _hasUnsyncedPending(txn, 'habits', id, currentUserId);
        if (pending) continue;
        row['sync_pending'] = 1;
        row['version'] = ((row['version'] as num?)?.toInt() ?? 1) + 1;
        await txn.insert('habits', row, conflictAlgorithm: ConflictAlgorithm.replace);
        await _outbox.enqueueInTransaction(
          txn,
          userId: currentUserId,
          entity: 'habits',
          recordId: id,
          operationType: SyncOperationType.upsert,
          payload: row,
          baseVersion: (row['version'] as num).toInt(),
        );
        habitsRestored++;
      }

      final tasksList = (decoded['tasks'] as List?) ?? const [];
      for (final raw in tasksList) {
        if (raw is! Map) continue;
        final row = Map<String, Object?>.from(raw);
        final id = row['id'] as String?;
        if (id == null || id.isEmpty) continue;
        row['user_id'] = currentUserId;
        final pending = await _hasUnsyncedPending(txn, 'tasks', id, currentUserId);
        if (pending) continue;
        row['sync_pending'] = 1;
        row['version'] = ((row['version'] as num?)?.toInt() ?? 1) + 1;
        await txn.insert('tasks', row, conflictAlgorithm: ConflictAlgorithm.replace);
        await _outbox.enqueueInTransaction(
          txn,
          userId: currentUserId,
          entity: 'tasks',
          recordId: id,
          operationType: SyncOperationType.upsert,
          payload: row,
          baseVersion: (row['version'] as num).toInt(),
        );
        tasksRestored++;
      }

      final logsList = (decoded['habit_logs'] as List?) ?? const [];
      for (final raw in logsList) {
        if (raw is! Map) continue;
        final row = Map<String, Object?>.from(raw);
        final id = row['id'] as String?;
        if (id == null || id.isEmpty) continue;
        row['user_id'] = currentUserId;
        final pending =
            await _hasUnsyncedPending(txn, 'habit_logs', id, currentUserId);
        if (pending) continue;
        row['sync_pending'] = 1;
        row['version'] = ((row['version'] as num?)?.toInt() ?? 1) + 1;
        await txn.insert('habit_logs', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
        await _outbox.enqueueInTransaction(
          txn,
          userId: currentUserId,
          entity: 'habit_logs',
          recordId: id,
          operationType: SyncOperationType.upsert,
          payload: row,
          baseVersion: (row['version'] as num).toInt(),
        );
        logsRestored++;
      }

      final rawProfile = decoded['profile'];
      if (rawProfile is Map) {
        final pending = await _hasUnsyncedPending(
            txn, 'user_profiles', currentUserId, currentUserId);
        if (!pending) {
          final existing = await txn.query(
            'user_profiles',
            where: 'user_id = ?',
            whereArgs: [currentUserId],
            limit: 1,
          );
          final row = Map<String, Object?>.from(rawProfile);
          row['id'] = currentUserId;
          row['user_id'] = currentUserId;
          if (existing.isNotEmpty) {
            row['local_avatar_path'] = existing.first['local_avatar_path'];
            row['local_avatar_bytes'] = existing.first['local_avatar_bytes'];
          }
          row['sync_pending'] = 1;
          row['version'] = ((row['version'] as num?)?.toInt() ?? 1) + 1;
          await txn.insert('user_profiles', row,
              conflictAlgorithm: ConflictAlgorithm.replace);
          await _outbox.enqueueInTransaction(
            txn,
            userId: currentUserId,
            entity: 'user_profiles',
            recordId: currentUserId,
            operationType: SyncOperationType.upsert,
            payload: row,
            baseVersion: (row['version'] as num).toInt(),
          );
          profileRestored = true;
        }
      }

      final rawPrefs = decoded['preferences'];
      if (rawPrefs is Map) {
        final pending = await _hasUnsyncedPending(
            txn, 'user_preferences', currentUserId, currentUserId);
        if (!pending) {
          final row = Map<String, Object?>.from(rawPrefs);
          row['id'] = currentUserId;
          row['user_id'] = currentUserId;
          row['sync_pending'] = 1;
          row['version'] = ((row['version'] as num?)?.toInt() ?? 1) + 1;
          await txn.insert('user_preferences', row,
              conflictAlgorithm: ConflictAlgorithm.replace);
          await _outbox.enqueueInTransaction(
            txn,
            userId: currentUserId,
            entity: 'user_preferences',
            recordId: currentUserId,
            operationType: SyncOperationType.upsert,
            payload: row,
            baseVersion: (row['version'] as num).toInt(),
          );
          prefsRestored = true;
        }
      }
    });

    return RestoreSummary(
      habitsRestored: habitsRestored,
      logsRestored: logsRestored,
      tasksRestored: tasksRestored,
      profileRestored: profileRestored,
      preferencesRestored: prefsRestored,
    );
  }

  Future<bool> _hasUnsyncedPending(
    Transaction txn,
    String table,
    String recordId,
    String userId,
  ) async {
    final rows = await txn.query(
      table,
      columns: ['sync_pending'],
      where: 'id = ? AND user_id = ?',
      whereArgs: [recordId, userId],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    return ((rows.single['sync_pending'] as num?)?.toInt() ?? 0) == 1;
  }

  String _csvCell(Object? value) {
    final text = (value ?? '').toString().replaceAll('"', '""');
    return '"$text"';
  }
}
