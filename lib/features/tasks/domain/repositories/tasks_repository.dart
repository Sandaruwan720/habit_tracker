import '../entities/task_entity.dart';

/// Contract for one-time task CRUD operations.
abstract class TasksRepository {
  Future<List<TaskEntity>> getTasks(String userId);
  Future<TaskEntity> createTask(TaskEntity task);
  Future<TaskEntity> updateTask(TaskEntity task);
  Future<void> deleteTask(String taskId);
}
