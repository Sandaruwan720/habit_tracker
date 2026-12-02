import 'package:sqflite/sqflite.dart';
import '../../../../core/database/database_helper.dart';
import '../models/task_model.dart';

/// Local SQLite CRUD operations for one-time tasks.
class TasksLocalDatasource {
  Future<Database> get _db => DatabaseHelper.database;

  Future<List<TaskModel>> getTasks(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'tasks',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      orderBy: 'priority DESC, created_at DESC',
    );
    return rows.map(TaskModel.fromMap).toList();
  }

  Future<void> insertOrReplaceTask(TaskModel task) async {
    final db = await _db;
    await db.insert(
      'tasks',
      task.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteTask(String id) async {
    final db = await _db;
    await db.update(
      'tasks',
      {
        'is_deleted': 1,
        'sync_pending': 1,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markTaskSynced(String id) async {
    final db = await _db;
    await db.update(
      'tasks',
      {'sync_pending': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<TaskModel>> getPendingTasks({String? userId}) async {
    final db = await _db;
    final rows = await db.query(
      'tasks',
      where: userId != null ? 'sync_pending = 1 AND user_id = ?' : 'sync_pending = 1',
      whereArgs: userId != null ? [userId] : null,
    );
    return rows.map(TaskModel.fromMap).toList();
  }
}
