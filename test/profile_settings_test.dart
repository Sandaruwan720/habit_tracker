import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/core/database/database_helper.dart';
import 'package:habit_tracker/core/database/sync_manager.dart';
import 'package:habit_tracker/core/network/connectivity_service.dart';
import 'package:habit_tracker/core/notifications/reminder_notification_service.dart';
import 'package:habit_tracker/core/providers/preferences_provider.dart';
import 'package:habit_tracker/core/providers/profile_provider.dart';
import 'package:habit_tracker/core/security/app_lock_service.dart';
import 'package:habit_tracker/core/sync/data_export_backup_service.dart';
import 'package:habit_tracker/core/sync/retry_handler.dart';
import 'package:habit_tracker/core/sync/sync_outbox_repository.dart';
import 'package:habit_tracker/features/habits/data/datasources/habits_local_datasource.dart';
import 'package:habit_tracker/features/habits/data/datasources/habits_remote_datasource.dart';
import 'package:habit_tracker/features/habits/data/models/habit_model.dart';
import 'package:habit_tracker/features/profile/data/datasources/profile_local_datasource.dart';
import 'package:habit_tracker/features/profile/data/datasources/profile_remote_datasource.dart';
import 'package:habit_tracker/features/profile/data/models/user_profile_model.dart';
import 'package:habit_tracker/features/profile/data/services/avatar_image_service.dart';
import 'package:habit_tracker/features/profile/domain/entities/user_profile_entity.dart';
import 'package:habit_tracker/features/settings/data/datasources/preferences_local_datasource.dart';
import 'package:habit_tracker/features/settings/data/datasources/preferences_remote_datasource.dart';
import 'package:habit_tracker/features/settings/data/models/user_preferences_model.dart';
import 'package:habit_tracker/features/tasks/data/datasources/tasks_local_datasource.dart';
import 'package:habit_tracker/features/tasks/data/datasources/tasks_remote_datasource.dart';
import 'package:habit_tracker/features/tasks/data/models/task_model.dart';
import 'package:habit_tracker/pages/settings_screen.dart';
import 'package:habit_tracker/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeConnectivity extends ConnectivityService {
  _FakeConnectivity({bool online = true}) : _online = online;
  bool _online;
  final _ctrl = StreamController<bool>.broadcast();

  void setOnline(bool v) {
    _online = v;
    _ctrl.add(v);
  }

  @override
  Stream<bool> get onConnectivityChanged => _ctrl.stream;

  @override
  void initialize() {}

  @override
  Future<bool> isConnected() async => _online;

  @override
  void dispose() {
    _ctrl.close();
  }
}

class _FakeProfileCloudStore {
  final Map<String, UserProfileModel> profiles = {};
  final Map<String, Uint8List> storageObjects = {};
  final Map<String, UserPreferencesModel> prefs = {};
  final List<String> deletedStoragePaths = [];
  Object? nextStorageError;
  Object? nextProfileError;
  int uploadCounter = 0;
}

class _FakeHabitsRemote extends HabitsRemoteDatasource {
  @override
  String get currentUserId => 'user-a';
  @override
  Future<List<HabitModel>> getHabitsSince(
    String? since, {
    String? userId,
    int pageSize = 500,
  }) async =>
      [];
  @override
  Future<List<HabitLogModel>> getLogsSince(
    String? since, {
    String? userId,
    int pageSize = 500,
  }) async =>
      [];
  @override
  Future<void> upsertHabit(HabitModel habit) async {}
  @override
  Future<void> upsertLog(HabitLogModel log) async {}
}

class _FakeTasksRemote extends TasksRemoteDatasource {
  @override
  Future<List<TaskModel>> getTasksSince(
    String? since, {
    String? userId,
    int pageSize = 500,
  }) async =>
      [];
  @override
  Future<void> upsertTask(TaskModel task) async {}
}

class _FakeProfileRemote extends ProfileRemoteDatasource {
  _FakeProfileRemote(this.cloud);
  final _FakeProfileCloudStore cloud;

  @override
  Future<UserProfileModel?> fetchProfile(String userId) async {
    return cloud.profiles[userId];
  }

  @override
  Future<void> upsertProfile(UserProfileModel profile) async {
    if (cloud.nextProfileError != null) {
      final err = cloud.nextProfileError!;
      cloud.nextProfileError = null;
      throw err;
    }
    cloud.profiles[profile.userId] = profile;
  }

  @override
  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    String extension = 'png',
  }) async {
    if (cloud.nextStorageError != null) {
      final err = cloud.nextStorageError!;
      cloud.nextStorageError = null;
      throw err;
    }
    cloud.uploadCounter++;
    final path = '$userId/avatar_${cloud.uploadCounter}.$extension';
    cloud.storageObjects[path] = bytes;
    return path;
  }

  @override
  Future<void> deleteAvatarObject(String objectPath) async {
    cloud.deletedStoragePaths.add(objectPath);
    cloud.storageObjects.remove(objectPath);
  }

  @override
  Future<Uint8List?> downloadAvatarBytes(String objectPath) async {
    return cloud.storageObjects[objectPath];
  }
}

class _FakePreferencesRemote extends PreferencesRemoteDatasource {
  _FakePreferencesRemote(this.cloud);
  final _FakeProfileCloudStore cloud;

  @override
  Future<UserPreferencesModel?> fetchPreferences(String userId) async {
    return cloud.prefs[userId];
  }

  @override
  Future<void> upsertPreferences(UserPreferencesModel prefs) async {
    cloud.prefs[prefs.userId] = prefs;
  }
}

class _InMemoryProfileLocal extends ProfileLocalDatasource {
  UserProfileModel? stored;

  @override
  Future<UserProfileModel?> getProfile(String userId) async => stored;

  @override
  Future<UserProfileModel> upsertProfile(
    UserProfileModel profile, {
    bool enqueueOutbox = true,
  }) async {
    stored = profile;
    return profile;
  }
}

class _InMemoryPrefsLocal extends PreferencesLocalDatasource {
  UserPreferencesModel? stored;

  @override
  Future<UserPreferencesModel?> getPreferences(String userId) async => stored;

  @override
  Future<UserPreferencesModel> upsertPreferences(
    UserPreferencesModel prefs, {
    bool enqueueOutbox = true,
  }) async {
    stored = prefs;
    return prefs;
  }
}

Future<Uint8List> _createSamplePngBytes({int width = 16, int height = 16}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF10B981),
  );
  final pic = recorder.endRecording();
  final img = await pic.toImage(width, height);
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bd!.buffer.asUint8List();
}

void main() {
  sqfliteFfiInit();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.openForTesting(factory: databaseFactoryFfi);
  });

  tearDown(() async {
    await DatabaseHelper.close();
  });

  test(
      'Offline profile & avatar save persists locally first, handles Storage RLS failure gracefully, uploads and cleans orphan on sync, and restores cleanly',
      () async {
    final cloud = _FakeProfileCloudStore();
    final conn = _FakeConnectivity(online: false);
    String currentUid = 'user-a';

    final sync = SyncManager(
      local: HabitsLocalDatasource(),
      remote: _FakeHabitsRemote(),
      tasksLocal: TasksLocalDatasource(),
      tasksRemote: _FakeTasksRemote(),
      profileLocal: ProfileLocalDatasource(),
      profileRemote: _FakeProfileRemote(cloud),
      preferencesLocal: PreferencesLocalDatasource(),
      preferencesRemote: _FakePreferencesRemote(cloud),
      connectivity: conn,
      retryHandler: RetryHandler(
        baseDelay: Duration.zero,
        maxDelay: Duration.zero,
      ),
      userIdProvider: () => currentUid,
      ensureValidSession: () async => true,
      observeLifecycle: false,
    );
    addTearDown(() {
      conn.dispose();
      sync.dispose();
    });

    final profileProvider = ProfileProvider(
      userIdProvider: () => currentUid,
      emailProvider: () => 'alex@habitflow.app',
      onSync: () => sync.syncNow(),
      onLocalSaveSuccess: () => sync.recordLocalSaveSuccess(),
      onLocalSaveError: sync.recordLocalSaveFailure,
      remoteSyncStream: sync.onRemoteChangesApplied,
    );
    await profileProvider.loadProfile();

    // 1. Offline profile edit saves immediately in SQLite and queues outbox
    await profileProvider.updateProfile(
      profileProvider.profile!.copyWith(
        fullName: 'Alex Fernando',
        username: 'alex_f',
        bio: 'Consistent daily habits.',
      ),
    );
    expect(profileProvider.profile!.fullName, 'Alex Fernando');
    expect(cloud.profiles['user-a'], isNull);

    final outbox = SyncOutboxRepository();
    var counts = await outbox.getCounts('user-a');
    expect(counts.totalUnsynced, 1);

    // 2. Crop, compress & persist PNG avatar offline
    final rawPng = await _createSamplePngBytes(width: 64, height: 64);
    final compressedPng =
        await AvatarImageService().cropAndCompress(sourceBytes: rawPng);
    expect(compressedPng.isNotEmpty, isTrue);

    await profileProvider.saveAvatarBytes(compressedPng);
    expect(profileProvider.profile!.avatarUploadStatus, 'pending_upload');
    expect(profileProvider.profile!.localAvatarBytesBase64, isNotNull);

    // 3. Online Storage RLS denial retains local avatar & marks failure internally
    conn.setOnline(true);
    cloud.nextStorageError =
        const StorageException('new row violates row-level security policy', statusCode: '403');
    await sync.syncNow();
    expect(sync.state.value.resolvedKind, SyncStatusKind.failed);
    expect(profileProvider.profile!.localAvatarBytesBase64, isNotNull);

    // 4. Retry succeeds: uploads avatar, upserts cloud profile, marks synced
    await sync.syncNow(forceRetryFailed: true);
    expect(sync.state.value.resolvedKind, SyncStatusKind.synced);
    final firstRemotePath = cloud.profiles['user-a']?.avatarPath;
    expect(firstRemotePath, 'user-a/avatar_1.png');
    expect(cloud.storageObjects[firstRemotePath], isNotNull);

    final localAfterSync =
        await ProfileLocalDatasource().getProfile('user-a');
    expect(localAfterSync!.avatarUploadStatus, 'uploaded');
    expect(localAfterSync.syncPending, isFalse);

    // 5. Replacing avatar uploads new object AND removes old remote object
    final replacementBytes = await _createSamplePngBytes(width: 32, height: 32);
    await profileProvider.saveAvatarBytes(replacementBytes);
    await sync.syncNow();
    final secondRemotePath = cloud.profiles['user-a']?.avatarPath;
    expect(secondRemotePath, 'user-a/avatar_2.png');
    expect(cloud.deletedStoragePaths, contains(firstRemotePath));
    expect(cloud.storageObjects[firstRemotePath], isNull);

    // 6. Account isolation: Account B sees zero Account A profile rows
    currentUid = 'user-b';
    final profileB = await ProfileLocalDatasource().getProfile('user-b');
    expect(profileB, isNull);
    final bCounts = await outbox.getCounts('user-b');
    expect(bCounts.totalUnsynced, 0);

    // 7. Removing avatar clears remote object on sync
    currentUid = 'user-a';
    await profileProvider.refreshFromLocal();
    await profileProvider.removeAvatar();
    await sync.syncNow();
    expect(cloud.deletedStoragePaths, contains(secondRemotePath));
    expect(cloud.profiles['user-a']?.avatarPath, isNull);
  });

  test('Preferences, AppLockService PIN hashing, QuietHours, Export & non-destructive Restore work reliably',
      () async {
    final cloud = _FakeProfileCloudStore();
    final conn = _FakeConnectivity(online: true);
    final sync = SyncManager(
      local: HabitsLocalDatasource(),
      remote: _FakeHabitsRemote(),
      tasksLocal: TasksLocalDatasource(),
      tasksRemote: _FakeTasksRemote(),
      profileLocal: ProfileLocalDatasource(),
      profileRemote: _FakeProfileRemote(cloud),
      preferencesLocal: PreferencesLocalDatasource(),
      preferencesRemote: _FakePreferencesRemote(cloud),
      connectivity: conn,
      userIdProvider: () => 'user-a',
      ensureValidSession: () async => true,
      observeLifecycle: false,
    );
    addTearDown(() {
      conn.dispose();
      sync.dispose();
    });

    final prefsProvider = PreferencesProvider(
      userIdProvider: () => 'user-a',
      onSync: () => sync.syncNow(),
    );
    await prefsProvider.loadPreferences();
    await prefsProvider.updatePreferences(
      (p) => p.copyWith(
        themeMode: 'light',
        accentColorKey: 'emerald',
        weekStart: 7,
        use24HourFormat: true,
        notificationsEnabled: true,
        quietHoursEnabled: true,
        quietHoursStart: '22:00',
        quietHoursEnd: '07:00',
      ),
    );
    expect(prefsProvider.themeMode, ThemeMode.light);
    expect(prefsProvider.accentOption.key, 'emerald');

    await sync.syncNow();
    expect(cloud.prefs['user-a']?.themeMode, 'light');
    expect(cloud.prefs['user-a']?.weekStart, 7);

    // Quiet hours overnight window check
    expect(
      ReminderNotificationService.isWithinQuietHours(
        prefsProvider.preferences,
        now: DateTime(2026, 12, 4, 23, 30),
      ),
      isTrue,
    );
    expect(
      ReminderNotificationService.isWithinQuietHours(
        prefsProvider.preferences,
        now: DateTime(2026, 12, 4, 14, 0),
      ),
      isFalse,
    );

    // AppLock PIN salted hash verification
    final lock = AppLockService();
    await lock.setPin(userId: 'user-a', pin: '2468');
    expect(await lock.hasPin('user-a'), isTrue);
    expect(await lock.verifyPin(userId: 'user-a', pin: '2468'), isTrue);
    expect(await lock.verifyPin(userId: 'user-a', pin: '0000'), isFalse);

    // Export JSON + CSV & non-destructive restore preserving sync_pending=1 rows
    final exportSvc = DataExportBackupService();
    final habitsLocal = HabitsLocalDatasource();
    final now = DateTime.now().toUtc();
    await habitsLocal.insertOrReplaceHabit(
      HabitModel(
        id: 'h-pending',
        userId: 'user-a',
        name: 'Local Pending Edit',
        color: 4284717203,
        icon: 'check_circle',
        frequency: 'daily',
        targetCount: 1,
        createdAt: now.toIso8601String(),
        updatedAt: now.toIso8601String(),
        isDeleted: 0,
        syncPending: 1,
      ),
    );
    final jsonBackup = await exportSvc.exportUserJson('user-a');
    final csvExport = await exportSvc.exportUserCsv('user-a');
    expect(csvExport, contains('Local Pending Edit'));

    // Mutate backup JSON for h-pending and restore: pending local edit must win
    final map = jsonDecode(jsonBackup) as Map<String, dynamic>;
    final habits = (map['habits'] as List).cast<Map<String, dynamic>>();
    habits.first['name'] = 'Old Backup Name';
    habits.add({
      'id': 'h-restored',
      'user_id': 'user-a',
      'name': 'Restored Habit',
      'color': 4284717203,
      'icon': 'check_circle',
      'frequency': 'daily',
      'target_count': 1,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
      'is_deleted': 0,
      'sync_pending': 0,
      'version': 1,
    });

    final summary = await exportSvc.restoreFromJson(
      currentUserId: 'user-a',
      jsonText: jsonEncode(map),
    );
    expect(summary.habitsRestored, 1); // Only h-restored, NOT h-pending!
    final allHabits = await habitsLocal.getHabits('user-a');
    expect(
      allHabits.firstWhere((h) => h.id == 'h-pending').name,
      'Local Pending Edit',
    );
    expect(
      allHabits.firstWhere((h) => h.id == 'h-restored').name,
      'Restored Habit',
    );
  });

  testWidgets('SettingsScreen & EditProfileScreen validate, warn on unsaved changes, and save cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime.now().toUtc();
    final profileProvider = ProfileProvider(
      local: _InMemoryProfileLocal(),
      userIdProvider: () => 'u1',
      emailProvider: () => 'sandaruwan@habitflow.app',
    );
    await profileProvider.loadProfile();
    await profileProvider.updateProfile(
      UserProfileEntity(
        userId: 'u1',
        email: 'sandaruwan@habitflow.app',
        fullName: 'Sandaruwan Perera',
        username: 'sandaruwan',
        createdAt: now,
        updatedAt: now,
      ),
    );
    final prefsProvider = PreferencesProvider(
      local: _InMemoryPrefsLocal(),
      userIdProvider: () => 'u1',
    );
    await prefsProvider.loadPreferences();

    final syncNotifier = ValueNotifier(
      const SyncUiState(
        health: SyncHealth.synced,
        kind: SyncStatusKind.pending,
        pendingCount: 1,
      ),
    );
    addTearDown(syncNotifier.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: profileProvider),
          ChangeNotifierProvider.value(value: prefsProvider),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: SettingsScreen(syncListenable: syncNotifier),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sandaruwan Perera'), findsOneWidget);
    expect(find.text('@sandaruwan'), findsOneWidget);
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Saved locally'), findsOneWidget);

    // Navigate to EditProfileScreen
    await tester.tap(find.text('Edit Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);

    // Modify Full Name and press Back -> verify unsaved confirmation appears
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Sandaruwan Perera'),
      'Sandaruwan Silva',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Discard unsaved changes?'), findsOneWidget);

    await tester.tap(find.text('Keep Editing'));
    await tester.pumpAndSettle();

    // Save Changes -> updates ProfileProvider & returns to SettingsScreen
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Sandaruwan Silva'), findsOneWidget);

    // Appearance screen theme update switches provider immediately
    await tester.scrollUntilVisible(
      find.text('Appearance'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light Mode'));
    await tester.pumpAndSettle();
    expect(prefsProvider.themeMode, ThemeMode.light);
  });
}
