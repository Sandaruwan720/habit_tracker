import 'package:uuid/uuid.dart';
import '../../domain/entities/task_entity.dart';
import '../../domain/repositories/tasks_repository.dart';
import '../datasources/tasks_local_datasource.dart';
import '../models/task_model.dart';

/// Offline-first repository for tasks (reads/writes SQLite immediately).
class TasksRepositoryImpl implements TasksRepository {
  TasksRepositoryImpl({required this.local});

  final TasksLocalDatasource local;
  static const _uuid = Uuid();

  @override
  Future<List<TaskEntity>> getTasks(String userId) async {
    final models = await local.getTasks(userId);
    return models.map((m) => m.toEntity()).toList();
  }

  @override
  Future<TaskEntity> createTask(TaskEntity task) async {
    final now = DateTime.now();
    final withId = task.copyWith(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
    );
    await local.insertOrReplaceTask(TaskModel.fromEntity(withId, syncPending: true));
    return withId;
  }

  @override
  Future<TaskEntity> updateTask(TaskEntity task) async {
    final updated = task.copyWith(updatedAt: DateTime.now());
    await local.insertOrReplaceTask(TaskModel.fromEntity(updated, syncPending: true));
    return updated;
  }

  @override
  Future<void> deleteTask(String taskId) async {
    await local.softDeleteTask(taskId);
  }
}
