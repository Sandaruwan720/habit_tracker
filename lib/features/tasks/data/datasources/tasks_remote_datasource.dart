import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/task_model.dart';

/// Remote Supabase CRUD operations for `public.tasks`.
class TasksRemoteDatasource {
  TasksRemoteDatasource({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  static const Duration requestTimeout = Duration(seconds: 15);
  static const int defaultPageSize = 100;

  bool _isMissingVersionColumn(Object error) =>
      error is PostgrestException &&
      (error.code == 'PGRST204' || error.code == '42703') &&
      error.message.toLowerCase().contains('version');

  Future<void> upsertTask(TaskModel task) async {
    _requireOwner(task.userId);
    try {
      await _client
          .from('tasks')
          .upsert(task.toSupabaseMap(includeVersion: true), onConflict: 'id')
          .timeout(requestTimeout);
    } on PostgrestException catch (e) {
      if (_isMissingVersionColumn(e)) {
        await _client
            .from('tasks')
            .upsert(task.toSupabaseMap(includeVersion: false), onConflict: 'id')
            .timeout(requestTimeout);
        return;
      }
      rethrow;
    }
  }

  Future<List<TaskModel>> getTasksSince(
    String? since, {
    String? userId,
    int pageSize = defaultPageSize,
  }) async {
    final ownerId = userId ?? _currentUserId;
    _requireOwner(ownerId);
    final results = <TaskModel>[];
    int offset = 0;

    while (true) {
      var filter = _client.from('tasks').select().eq('user_id', ownerId);
      if (since != null) {
        filter = filter.gte('updated_at', since);
      }
      final rows = await filter
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1)
          .timeout(requestTimeout);

      final batch = (rows as List)
          .map((r) => TaskModel.fromSupabase(r as Map<String, dynamic>))
          .toList();
      results.addAll(batch);
      if (batch.length < pageSize) break;
      offset += pageSize;
    }

    return results;
  }

  String get _currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Not authenticated');
    return user.id;
  }

  void _requireOwner(String userId) {
    if (_currentUserId != userId) {
      throw StateError('The signed-in account changed during sync.');
    }
  }
}
