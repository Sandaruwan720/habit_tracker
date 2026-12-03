import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/providers/habits_provider.dart';
import 'package:habit_tracker/core/providers/tasks_provider.dart';
import 'package:habit_tracker/features/habits/domain/entities/habit_entity.dart';
import 'package:habit_tracker/features/habits/domain/repositories/habits_repository.dart';
import 'package:habit_tracker/features/tasks/domain/entities/task_entity.dart';
import 'package:habit_tracker/features/tasks/domain/repositories/tasks_repository.dart';
import 'package:habit_tracker/main.dart';

class _FakeHabitsRepository implements HabitsRepository {
  @override
  Future<HabitEntity> createHabit(HabitEntity habit) async => habit;

  @override
  Future<void> deleteHabit(String habitId) async {}

  @override
  Future<void> deleteLog(String logId) async {}

  @override
  Future<List<HabitEntity>> getHabits(String userId) async => const [];

  @override
  Future<List<HabitLogEntity>> getLogs(
    String habitId, {
    DateTime? from,
    DateTime? to,
  }) async =>
      const [];

  @override
  Future<List<HabitLogEntity>> getUserLogs(
    String userId, {
    DateTime? from,
    DateTime? to,
  }) async =>
      const [];

  @override
  Future<HabitLogEntity> logCompletion(HabitLogEntity log) async => log;

  @override
  Future<void> syncAll() async {}

  @override
  Future<HabitEntity> updateHabit(HabitEntity habit) async => habit;
}

class _FakeTasksRepository implements TasksRepository {
  @override
  Future<TaskEntity> createTask(TaskEntity task) async => task;

  @override
  Future<void> deleteTask(String taskId) async {}

  @override
  Future<List<TaskEntity>> getTasks(String userId) async => const [];

  @override
  Future<TaskEntity> updateTask(TaskEntity task) async => task;
}

void main() {
  testWidgets('App smoke test — renders with injected fake providers',
      (WidgetTester tester) async {
    final habitsProvider = HabitsProvider(
      repository: _FakeHabitsRepository(),
      userIdProvider: () => 'test-user',
    );
    final tasksProvider = TasksProvider(
      repository: _FakeTasksRepository(),
      userIdProvider: () => 'test-user',
    );

    await tester.pumpWidget(
      HabitTrackerApp(
        habitsProvider: habitsProvider,
        tasksProvider: tasksProvider,
        home: const Scaffold(body: Center(child: Text('HabitFlow Ready'))),
      ),
    );
    await tester.pump();

    expect(find.byType(HabitTrackerApp), findsOneWidget);
    expect(find.text('HabitFlow Ready'), findsOneWidget);
  });
}
