import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/analytics/domain/habit_analytics.dart';
import '../../features/habits/data/datasources/habits_local_datasource.dart';
import '../../features/habits/data/datasources/habits_remote_datasource.dart';
import '../../features/habits/data/repositories/habits_repository_impl.dart';
import '../../features/habits/domain/entities/habit_entity.dart';
import '../../features/habits/domain/repositories/habits_repository.dart';

enum HabitsStatus { idle, loading, loaded, error }

/// Central state management for all habit + log data.
/// Provided at the top of the widget tree via [ChangeNotifierProvider].
class HabitsProvider extends ChangeNotifier {
  HabitsProvider({
    HabitsRepository? repository,
    this._onSync,
    this._onLocalSaveStart,
    this._onLocalSaveSuccess,
    this._onLocalSaveError,
    this._userIdProvider,
    Stream<String>? remoteSyncStream,
  })  : _repo = repository ??
            HabitsRepositoryImpl(
              local: HabitsLocalDatasource(),
              remote: HabitsRemoteDatasource(),
            ) {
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

  final HabitsRepository _repo;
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

  // ── State ───────────────────────────────────────────────────────────────────

  HabitsStatus _status = HabitsStatus.idle;
  List<HabitEntity> _habits = [];
  /// habitId → list of today's completion logs
  Map<String, List<HabitLogEntity>> _todayLogs = {};
  List<HabitLogEntity> _allLogs = [];
  final Set<String> _skippedTodayIds = {};
  String? _errorMessage;

  // ── Getters ─────────────────────────────────────────────────────────────────

  HabitsStatus get status => _status;
  List<HabitEntity> get habits => List.unmodifiable(_habits);
  List<HabitLogEntity> get allLogs => List.unmodifiable(_allLogs);
  Set<String> get skippedTodayIds => Set.unmodifiable(_skippedTodayIds);
  String? get errorMessage => _errorMessage;

  HabitAnalyticsSummary get analytics =>
      HabitAnalytics.summarize(habits: _habits, logs: _allLogs);

  bool get isLoading => _status == HabitsStatus.loading;

  /// How many habits are completed today.
  int get completedTodayCount =>
      _habits.where((h) => isCompletedToday(h.id)).length;

  /// Today's completion percentage (0–100).
  double get todayCompletionPercent => _habits.isEmpty
      ? 0
      : (completedTodayCount / _habits.length) * 100;

  /// Whether a habit has been completed today.
  bool isCompletedToday(String habitId) {
    final logs = _todayLogs[habitId];
    return logs != null && logs.isNotEmpty;
  }

  /// Whether a habit has been skipped for today.
  bool isSkippedToday(String habitId) =>
      !isCompletedToday(habitId) && _skippedTodayIds.contains(habitId);

  /// Toggles skip state for [habitId] on today's dashboard.
  void toggleSkipToday(String habitId) {
    if (isCompletedToday(habitId)) return;
    if (_skippedTodayIds.contains(habitId)) {
      _skippedTodayIds.remove(habitId);
    } else {
      _skippedTodayIds.add(habitId);
    }
    notifyListeners();
  }

  // ── Current user ID ─────────────────────────────────────────────────────────

  String get _userId {
    if (_userIdProvider != null) return _userIdProvider();
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) throw StateError('Not authenticated');
    return user.id;
  }

  // ── Load ────────────────────────────────────────────────────────────────────

  Future<void> loadHabits() async {
    _setLoading();
    try {
      final userId = _userId;
      _habits = await _repo.getHabits(userId);
      _allLogs = await _repo.getUserLogs(userId);
      _rebuildTodayLogs();
      _setLoaded();
      unawaited(_syncSilently());
    } catch (e) {
      _setError(e.toString());
    }
  }

  /// Refreshes UI directly from local SQLite without toggling loading spinner.
  Future<void> refreshFromLocal() async {
    try {
      final userId = _userId;
      _habits = await _repo.getHabits(userId);
      _allLogs = await _repo.getUserLogs(userId);
      _rebuildTodayLogs();
      _setLoaded();
    } catch (_) {}
  }

  void _rebuildTodayLogs() {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final end = start.add(const Duration(days: 1));
    _todayLogs = {};
    for (final log in _allLogs) {
      final local = log.completedAt.toLocal();
      if (!local.isBefore(start) && local.isBefore(end)) {
        _todayLogs.putIfAbsent(log.habitId, () => []).add(log);
      }
    }
  }

  // ── Create ──────────────────────────────────────────────────────────────────

  Future<void> addHabit({
    required String name,
    String? description,
    int color = 0xFF22C55E,
    String icon = 'check_circle',
    String frequency = 'daily',
    int targetCount = 1,
  }) async {
    final userId = _userId;
    final now = DateTime.now();
    final entity = HabitEntity(
      id: '', // repo will generate
      userId: userId,
      name: name,
      description: description,
      color: color,
      icon: icon,
      frequency: frequency,
      targetCount: targetCount,
      createdAt: now,
      updatedAt: now,
    );
    try {
      _onLocalSaveStart?.call();
      final created = await _repo.createHabit(entity);
      _habits = [..._habits, created];
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  // ── Update ──────────────────────────────────────────────────────────────────

  Future<void> updateHabit(HabitEntity habit) async {
    try {
      _onLocalSaveStart?.call();
      final updated = await _repo.updateHabit(habit);
      _habits = _habits.map((h) => h.id == updated.id ? updated : h).toList();
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  // ── Delete ──────────────────────────────────────────────────────────────────

  Future<void> deleteHabit(String habitId) async {
    try {
      _onLocalSaveStart?.call();
      await _repo.deleteHabit(habitId);
      _habits = _habits.where((h) => h.id != habitId).toList();
      _todayLogs.remove(habitId);
      _allLogs = _allLogs.where((l) => l.habitId != habitId).toList();
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
    } catch (e) {
      _notifyLocalSaveError(e);
      rethrow;
    }
  }

  // ── Toggle completion (today) ───────────────────────────────────────────────

  Future<void> toggleTodayCompletion(String habitId) async {
    final userId = _userId;
    try {
      _onLocalSaveStart?.call();
      if (isCompletedToday(habitId)) {
        // Undo — soft-delete the most recent log
        final logs = _todayLogs[habitId]!;
        if (logs.isNotEmpty) {
          final removed = logs.last;
          await _repo.deleteLog(removed.id);
          _todayLogs[habitId] = logs.sublist(0, logs.length - 1);
          _allLogs = _allLogs.where((l) => l.id != removed.id).toList();
        }
      } else {
        _skippedTodayIds.remove(habitId);
        // Log completion
        final log = HabitLogEntity(
          id: '',
          habitId: habitId,
          userId: userId,
          completedAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        final created = await _repo.logCompletion(log);
        _todayLogs[habitId] = [...(_todayLogs[habitId] ?? []), created];
        _allLogs = [created, ..._allLogs];
      }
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
    debugPrint('[HabitsProvider] Local save failed: $error');
    _onLocalSaveError?.call(error);
  }

  Future<void> _syncSilently() async {
    try {
      await _onSync?.call();
    } catch (_) {
      // Offline or transient error — periodic SyncManager will retry.
    }
  }

  // ── State helpers ────────────────────────────────────────────────────────────

  void _setLoading() {
    _status = HabitsStatus.loading;
    _errorMessage = null;
    notifyListeners();
  }

  void _setLoaded() {
    _status = HabitsStatus.loaded;
    notifyListeners();
  }

  void _setError(String msg) {
    _status = HabitsStatus.error;
    _errorMessage = msg;
    notifyListeners();
  }

  /// Call this after sign-out to wipe local state.
  void clear() {
    _habits = [];
    _todayLogs = {};
    _allLogs = [];
    _skippedTodayIds.clear();
    _status = HabitsStatus.idle;
    _errorMessage = null;
    notifyListeners();
  }
}
