import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/providers/tasks_provider.dart';
import 'package:habit_tracker/features/tasks/domain/entities/task_entity.dart';
import 'package:habit_tracker/features/tasks/domain/repositories/tasks_repository.dart';

class _InMemoryTasksRepository implements TasksRepository {
  final List<TaskEntity> _store = [];
  int _seq = 1;

  @override
  Future<TaskEntity> createTask(TaskEntity task) async {
    final created = task.copyWith(id: 'task-${_seq++}');
    _store.add(created);
    return created;
  }

  @override
  Future<void> deleteTask(String taskId) async {
    _store.removeWhere((t) => t.id == taskId);
  }

  @override
  Future<List<TaskEntity>> getTasks(String userId) async =>
      _store.where((t) => t.userId == userId).toList();

  @override
  Future<TaskEntity> updateTask(TaskEntity task) async {
    final idx = _store.indexWhere((t) => t.id == task.id);
    if (idx != -1) _store[idx] = task;
    return task;
  }
}

void main() {
  group('TaskEntity & TasksProvider', () {
    test('detects overdue, today, and upcoming dates accurately', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final overdue = TaskEntity(
        id: '1',
        userId: 'u1',
        title: 'Overdue task',
        dueOn: DateTime(2026, 11, 29),
        createdAt: now,
        updatedAt: now,
      );
      final today = TaskEntity(
        id: '2',
        userId: 'u1',
        title: 'Today task',
        dueOn: DateTime(2026, 12, 1),
        createdAt: now,
        updatedAt: now,
      );
      final upcoming = TaskEntity(
        id: '3',
        userId: 'u1',
        title: 'Upcoming task',
        dueOn: DateTime(2026, 12, 3),
        createdAt: now,
        updatedAt: now,
      );

      expect(overdue.isOverdue(now), isTrue);
      expect(today.isDueToday(now), isTrue);
      expect(upcoming.isUpcoming(now), isTrue);
    });

    test('toggles completion, reopens, and clears on sign-out', () async {
      final repo = _InMemoryTasksRepository();
      final provider = TasksProvider(
        repository: repo,
        userIdProvider: () => 'u1',
      );

      await provider.addTask(
        title: 'Pay electric bill',
        priority: 3,
        dueOn: DateTime.now(),
      );
      expect(provider.todayTotalCount(), 1);
      expect(provider.todayCompletedCount(), 0);

      final taskId = provider.tasks.first.id;
      await provider.toggleTaskCompletion(taskId);
      expect(provider.todayCompletedCount(), 1);
      expect(provider.tasks.first.isCompleted, isTrue);

      await provider.toggleTaskCompletion(taskId);
      expect(provider.todayCompletedCount(), 0);
      expect(provider.tasks.first.isCompleted, isFalse);

      provider.clear();
      expect(provider.tasks, isEmpty);
    });
  });
}
