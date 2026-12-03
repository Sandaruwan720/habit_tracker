import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/settings/data/datasources/preferences_local_datasource.dart';
import '../../features/settings/data/models/user_preferences_model.dart';
import '../../features/settings/domain/entities/user_preferences_entity.dart';

class AccentColorOption {
  const AccentColorOption({
    required this.key,
    required this.label,
    required this.color,
    required this.lightColor,
  });

  final String key;
  final String label;
  final Color color;
  final Color lightColor;
}

/// Offline-first preferences provider managing theme, accent, date/time,
/// habit defaults, notifications, sync, and privacy flags.
class PreferencesProvider extends ChangeNotifier {
  PreferencesProvider({
    PreferencesLocalDatasource? local,
    Future<void> Function()? onSync,
    Future<void> Function()? onLocalSaveSuccess,
    void Function(Object error)? onLocalSaveError,
    void Function(UserPreferencesEntity prefs)? onPreferencesApplied,
    String? Function()? userIdProvider,
    Stream<String>? remoteSyncStream,
  })  : _local = local ?? PreferencesLocalDatasource(),
        _onSync = onSync,
        _onLocalSaveSuccess = onLocalSaveSuccess,
        _onLocalSaveError = onLocalSaveError,
        _onPreferencesApplied = onPreferencesApplied,
        _userIdProvider = userIdProvider {
    if (remoteSyncStream != null) {
      _remoteSub = remoteSyncStream.listen((syncedUserId) {
        if (_currentUserId == syncedUserId) {
          refreshFromLocal();
        }
      });
    }
  }

  static const List<AccentColorOption> accentOptions = [
    AccentColorOption(
      key: 'indigo',
      label: 'Indigo',
      color: Color(0xFF6366F1),
      lightColor: Color(0xFF4F46E5),
    ),
    AccentColorOption(
      key: 'emerald',
      label: 'Emerald',
      color: Color(0xFF10B981),
      lightColor: Color(0xFF059669),
    ),
    AccentColorOption(
      key: 'cyan',
      label: 'Cyan',
      color: Color(0xFF06B6D4),
      lightColor: Color(0xFF0891B2),
    ),
    AccentColorOption(
      key: 'amber',
      label: 'Amber',
      color: Color(0xFFF59E0B),
      lightColor: Color(0xFFD97706),
    ),
    AccentColorOption(
      key: 'rose',
      label: 'Rose',
      color: Color(0xFFF43F5E),
      lightColor: Color(0xFFE11D48),
    ),
  ];

  static const String _deviceThemeKey = 'habitflow_device_theme_mode';
  static const String _deviceAccentKey = 'habitflow_device_accent_key';

  final PreferencesLocalDatasource _local;
  final Future<void> Function()? _onSync;
  final Future<void> Function()? _onLocalSaveSuccess;
  final void Function(Object error)? _onLocalSaveError;
  final void Function(UserPreferencesEntity prefs)? _onPreferencesApplied;
  final String? Function()? _userIdProvider;

  StreamSubscription<String>? _remoteSub;
  UserPreferencesEntity _preferences = UserPreferencesEntity.defaults('device');

  UserPreferencesEntity get preferences => _preferences;
  ThemeMode get themeMode => _preferences.flutterThemeMode;

  AccentColorOption get accentOption => accentOptions.firstWhere(
        (o) => o.key == _preferences.accentColorKey,
        orElse: () => accentOptions.first,
      );

  String? get _currentUserId {
    if (_userIdProvider != null) return _userIdProvider();
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    super.dispose();
  }

  Future<void> loadDeviceAppearanceFallback() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final theme = prefs.getString(_deviceThemeKey);
      final accent = prefs.getString(_deviceAccentKey);
      if (theme != null || accent != null) {
        _preferences = _preferences.copyWith(
          themeMode: theme ?? _preferences.themeMode,
          accentColorKey: accent ?? _preferences.accentColorKey,
        );
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> loadPreferences() async {
    final userId = _currentUserId;
    if (userId == null) return;
    try {
      var local = await _local.getPreferences(userId);
      if (local == null) {
        local = UserPreferencesModel.fromEntity(
          UserPreferencesEntity.defaults(userId).copyWith(
            themeMode: _preferences.themeMode,
            accentColorKey: _preferences.accentColorKey,
          ),
        );
        await _local.upsertPreferences(local, enqueueOutbox: false);
      }
      _preferences = local;
      await _persistDeviceAppearance(local);
      _onPreferencesApplied?.call(_preferences);
      notifyListeners();
    } catch (e) {
      debugPrint('[PreferencesProvider] Local load failed: $e');
    }
  }

  Future<void> refreshFromLocal() async {
    final userId = _currentUserId;
    if (userId == null) return;
    try {
      final local = await _local.getPreferences(userId);
      if (local != null) {
        _preferences = local;
        await _persistDeviceAppearance(local);
        _onPreferencesApplied?.call(_preferences);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> updatePreferences(
    UserPreferencesEntity Function(UserPreferencesEntity current) transform,
  ) async {
    final userId = _currentUserId;
    final next = transform(_preferences).copyWith(
      updatedAt: DateTime.now().toUtc(),
      syncPending: true,
      version: _preferences.version + 1,
    );
    _preferences = next;
    _onPreferencesApplied?.call(next);
    notifyListeners();
    await _persistDeviceAppearance(next);

    if (userId == null) return;
    try {
      final model = UserPreferencesModel.fromEntity(
        UserPreferencesEntity(
          userId: userId,
          themeMode: next.themeMode,
          accentColorKey: next.accentColorKey,
          languageCode: next.languageCode,
          weekStart: next.weekStart,
          use24HourFormat: next.use24HourFormat,
          dateFormat: next.dateFormat,
          timeZone: next.timeZone,
          defaultReminderTime: next.defaultReminderTime,
          dailyResetHour: next.dailyResetHour,
          weeklyTargetMode: next.weeklyTargetMode,
          monthlyTargetMode: next.monthlyTargetMode,
          defaultDashboardView: next.defaultDashboardView,
          habitSortOrder: next.habitSortOrder,
          showStreaks: next.showStreaks,
          showProgressPercent: next.showProgressPercent,
          notificationsEnabled: next.notificationsEnabled,
          dailyHabitReminders: next.dailyHabitReminders,
          weeklyProgressReminders: next.weeklyProgressReminders,
          monthlyProgressSummaries: next.monthlyProgressSummaries,
          incompleteHabitReminders: next.incompleteHabitReminders,
          streakReminders: next.streakReminders,
          goalAchievementNotifications: next.goalAchievementNotifications,
          quietHoursEnabled: next.quietHoursEnabled,
          quietHoursStart: next.quietHoursStart,
          quietHoursEnd: next.quietHoursEnd,
          notificationSound: next.notificationSound,
          notificationVibration: next.notificationVibration,
          autoSyncEnabled: next.autoSyncEnabled,
          appLockEnabled: next.appLockEnabled,
          biometricsEnabled: next.biometricsEnabled,
          createdAt: next.createdAt,
          updatedAt: next.updatedAt,
          syncPending: true,
          version: next.version,
        ),
      );
      await _local.upsertPreferences(model, enqueueOutbox: true);
      _preferences = model;
      notifyListeners();
      _notifyLocalSaveSuccess();
      if (model.autoSyncEnabled) {
        _syncSilently();
      }
    } catch (e) {
      debugPrint('[PreferencesProvider] Local save failed: $e');
      _onLocalSaveError?.call(e);
      rethrow;
    }
  }

  Future<void> _persistDeviceAppearance(UserPreferencesEntity prefs) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_deviceThemeKey, prefs.themeMode);
      await sp.setString(_deviceAccentKey, prefs.accentColorKey);
    } catch (_) {}
  }

  void _notifyLocalSaveSuccess() {
    final cb = _onLocalSaveSuccess;
    if (cb == null) return;
    unawaited(cb().catchError((_) {}));
  }

  void _syncSilently() {
    final cb = _onSync;
    if (cb == null) return;
    unawaited(cb().catchError((_) {}));
  }

  void clear() {
    _preferences = UserPreferencesEntity.defaults('device').copyWith(
      themeMode: _preferences.themeMode,
      accentColorKey: _preferences.accentColorKey,
    );
    notifyListeners();
  }
}
