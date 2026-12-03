import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/habit_model.dart';

/// Remote Supabase CRUD operations for `public.habits` and `public.habit_logs`.
class HabitsRemoteDatasource {
  HabitsRemoteDatasource({SupabaseClient? client}) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  static const Duration requestTimeout = Duration(seconds: 15);
  static const int defaultPageSize = 100;

  bool _isMissingVersionColumn(Object error) =>
      error is PostgrestException &&
      (error.code == 'PGRST204' || error.code == '42703') &&
      error.message.toLowerCase().contains('version');

  // ── Habits ─────────────────────────────────────────────────────────────────

  Future<void> upsertHabit(HabitModel habit) async {
    _requireOwner(habit.userId);
    try {
      await _client
          .from('habits')
          .upsert(habit.toSupabaseMap(includeVersion: true), onConflict: 'id')
          .timeout(requestTimeout);
    } on PostgrestException catch (e) {
      if (_isMissingVersionColumn(e)) {
        await _client
            .from('habits')
            .upsert(habit.toSupabaseMap(includeVersion: false), onConflict: 'id')
            .timeout(requestTimeout);
        return;
      }
      rethrow;
    }
  }

  /// Returns all habits modified at or after [since] (ISO-8601) in pages.
  Future<List<HabitModel>> getHabitsSince(
    String? since, {
    String? userId,
    int pageSize = defaultPageSize,
  }) async {
    final ownerId = userId ?? currentUserId;
    _requireOwner(ownerId);
    final results = <HabitModel>[];
    int offset = 0;

    while (true) {
      var filter = _client.from('habits').select().eq('user_id', ownerId);
      if (since != null) {
        filter = filter.gte('updated_at', since);
      }
      final rows = await filter
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1)
          .timeout(requestTimeout);

      final batch = (rows as List)
          .map((r) => HabitModel.fromSupabase(r as Map<String, dynamic>))
          .toList();
      results.addAll(batch);
      if (batch.length < pageSize) break;
      offset += pageSize;
    }

    return results;
  }

  // ── Habit Logs ─────────────────────────────────────────────────────────────

  Future<void> upsertLog(HabitLogModel log) async {
    _requireOwner(log.userId);
    try {
      await _client
          .from('habit_logs')
          .upsert(log.toSupabaseMap(includeVersion: true), onConflict: 'id')
          .timeout(requestTimeout);
    } on PostgrestException catch (e) {
      if (_isMissingVersionColumn(e)) {
        await _client
            .from('habit_logs')
            .upsert(log.toSupabaseMap(includeVersion: false), onConflict: 'id')
            .timeout(requestTimeout);
        return;
      }
      rethrow;
    }
  }

  Future<List<HabitLogModel>> getLogsSince(
    String? since, {
    String? userId,
    int pageSize = defaultPageSize,
  }) async {
    final ownerId = userId ?? currentUserId;
    _requireOwner(ownerId);
    final results = <HabitLogModel>[];
    int offset = 0;

    while (true) {
      var filter = _client.from('habit_logs').select().eq('user_id', ownerId);
      if (since != null) {
        filter = filter.gte('updated_at', since);
      }
      final rows = await filter
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1)
          .timeout(requestTimeout);

      final batch = (rows as List)
          .map((r) => HabitLogModel.fromSupabase(r as Map<String, dynamic>))
          .toList();
      results.addAll(batch);
      if (batch.length < pageSize) break;
      offset += pageSize;
    }

    return results;
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String get currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('Not authenticated');
    return user.id;
  }

  void _requireOwner(String userId) {
    if (currentUserId != userId) {
      throw StateError('The signed-in account changed during sync.');
    }
  }
}
