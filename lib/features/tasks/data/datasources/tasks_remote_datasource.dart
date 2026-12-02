import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/task_model.dart';

/// Remote Supabase CRUD operations for `public.tasks`.
class TasksRemoteDatasource {
  final SupabaseClient _client = Supabase.instance.client;

  Future<void> upsertTask(TaskModel task) async {
    await _client.from('tasks').upsert(task.toSupabaseMap());
  }

  Future<List<TaskModel>> getTasksSince(String? since) async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Not authenticated');

    var query = _client.from('tasks').select().eq('user_id', user.id);
    if (since != null) {
      query = query.gt('updated_at', since);
    }

    final rows = await query;
    return (rows as List)
        .map((r) => TaskModel.fromSupabase(r as Map<String, dynamic>))
        .toList();
  }
}
