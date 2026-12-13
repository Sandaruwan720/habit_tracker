import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/tasks/data/datasources/tasks_local_datasource.dart';
import '../../features/tasks/data/repositories/tasks_repository_impl.dart';
import '../../features/tasks/domain/entities/task_entity.dart';
import '../../features/tasks/domain/repositories/tasks_repository.dart';

enum TasksStatus { idle, loading, loaded, error }

/// State management for daily/upcoming/completed tasks with separate denominators.
class TasksProvider extends ChangeNotifier {
  TasksProvider({
    TasksRepository? repository,
    this._onSync,
    this._onLocalSaveStart,
    this._onLocalSaveSuccess,
    this._onLocalSaveError,
    this._userIdProvider,
    Stream<String>? remoteSyncStream,
  }) : _repo = repository ?? TasksRepositoryImpl(local: TasksLocalDatasource()) {
    if (remoteSyncStream != null) {
      _remoteSub = remoteSyncStream.listen((syncedUserId) {
        try {
          if (_userId == syncedUserId) {
            refreshFromLocal();
          }
        } catch (_) {}
      });
    }
  }

  final TasksRepository _repo;
  final Future<void> Function()? _onSync;
  final VoidCallback? _onLocalSaveStart;
  final Future<void> Function()? _onLocalSaveSuccess;
  final void Function(Object error)? _onLocalSaveError;
  final String Function()? _userIdProvider;
  StreamSubscription<String>? _remoteSub;

  @override
  void dispose() {
    _remoteSub?.cancel();
    super.dispose();
  }

  TasksStatus _status = TasksStatus.idle;
  List<TaskEntity> _tasks = [];
  String? _errorMessage;

  TasksStatus get status => _status;
  List<TaskEntity> get tasks => List.unmodifiable(_tasks);
  String? get errorMessage => _errorMessage;
  bool get isLoading => _status == TasksStatus.loading;

  /// Tasks relevant to Today: due today, overdue pending, or undated pending,
  /// plus tasks completed today.
  List<TaskEntity> todayTasks([DateTime? now]) {
    final ref = now ?? DateTime.now();
    return _tasks.where((t) {
      if (t.isDeleted) return false;
      if (t.isCompleted) {
        final done = t.completedAt;
        if (done != null &&
            done.year == ref.year &&
            done.month == ref.month &&
            done.day == ref.day) {
          return true;
        }
        return t.isDueToday(ref);
      }
      return t.dueOn == null || t.isDueToday(ref) || t.isOverdue(ref);
    }).toList();
  }

  List<TaskEntity> overdueTasks([DateTime? now]) {
    final ref = now ?? DateTime.now();
    return _tasks.where((t) => !t.isDeleted && t.isOverdue(ref)).toList();
  }

  List<TaskEntity> upcomingTasks([DateTime? now]) {
    final ref = now ?? DateTime.now();
    return _tasks.where((t) => !t.isDeleted && t.isUpcoming(ref)).toList();
  }

  List<TaskEntity> get completedTasks =>
      _tasks.where((t) => !t.isDeleted && t.isCompleted).toList();

  int todayCompletedCount([DateTime? now]) =>
      todayTasks(now).where((t) => t.isCompleted).length;

  int todayTotalCount([DateTime? now]) => todayTasks(now).length;

  double todayCompletionPercent([DateTime? now]) {
    final total = todayTotalCount(now);
    if (total == 0) return 0;
    return (todayCompletedCount(now) / total) * 100.0;
  }

  String get _userId {
    if (_userIdProvider != null) return _userIdProvider();
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) throw StateError('Not authenticated');
    return user.id;
  }

  Future<void> loadTasks() async {
    _status = TasksStatus.loading;
    _errorMessage = null;
    notifyListeners();
    try {
      final userId = _userId;
      _tasks = await _repo.getTasks(userId);
      _status = TasksStatus.loaded;
      notifyListeners();
      unawaited(_syncSilently());
    } catch (e) {
      _status = TasksStatus.error;
      _errorMessage = e.toString();
      notifyListeners();
    }
  }

  Future<void> refreshFromLocal() async {
    try {
      final userId = _userId;
      _tasks = await _repo.getTasks(userId);
      _status = TasksStatus.loaded;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> addTask({
    required String title,
    String? description,
    int priority = 2,
    DateTime? dueOn,
  }) async {
    final userId = _userId;
    final now = DateTime.now();
    try {
      _onLocalSaveStart?.call();
      final created = await _repo.createTask(TaskEntity(
        id: '',
        userId: userId,
        title: title.trim(),
        description:
            (description != null && description.trim().isNotEmpty)
                ? description.trim()
                : null,
        priority: priority,
        dueOn: dueOn,
        status: 'pending',
        createdAt: now,
        updatedAt: now,
      ));
      _tasks = [created, ..._tasks];
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  Future<void> updateTask(TaskEntity task) async {
    try {
      _onLocalSaveStart?.call();
      final updated = await _repo.updateTask(task);
      _tasks = _tasks.map((t) => t.id == updated.id ? updated : t).toList();
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  Future<void> toggleTaskCompletion(String taskId) async {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;
    final existing = _tasks[idx];
    final nextCompleted = !existing.isCompleted;
    try {
      _onLocalSaveStart?.call();
      final updated = await _repo.updateTask(
        existing.copyWith(
          status: nextCompleted ? 'completed' : 'pending',
          completedAt: nextCompleted ? DateTime.now() : null,
          clearCompletedAt: !nextCompleted,
        ),
      );
      _tasks = _tasks.map((t) => t.id == updated.id ? updated : t).toList();
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  Future<void> deleteTask(String taskId) async {
    try {
      _onLocalSaveStart?.call();
      await _repo.deleteTask(taskId);
      _tasks = _tasks.where((t) => t.id != taskId).toList();
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  void _notifyLocalSaveSuccess() {
    final cb = _onLocalSaveSuccess;
    if (cb == null) return;
    unawaited(cb().catchError((_) {}));
  }

  void _notifyLocalSaveError(Object error) {
    debugPrint('[TasksProvider] Local save failed: $error');
    _onLocalSaveError?.call(error);
  }

  Future<void> _syncSilently() async {
    try {
      await _onSync?.call();
    } catch (_) {}
  }

  void clear() {
    _tasks = [];
    _status = TasksStatus.idle;
    _errorMessage = null;
    notifyListeners();
  }
}
