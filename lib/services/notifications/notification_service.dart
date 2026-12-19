import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/services/notifications/reminder_planner.dart';
import 'package:timezone/timezone.dart' as tz;

@immutable
class NotificationPermissionStatus {
  const NotificationPermissionStatus({
    required this.isGranted,
    required this.canPrompt,
    required this.statusLabel,
    required this.platformDeliveryNote,
  });

  final bool isGranted;
  final bool canPrompt;
  final String statusLabel;
  final String platformDeliveryNote;
}

@immutable
class NotificationSyncStatus {
  const NotificationSyncStatus({
    this.initialized = false,
    this.scheduledCount = 0,
    this.deferredForQuietHoursCount = 0,
    this.permission = const NotificationPermissionStatus(
      isGranted: false,
      canPrompt: true,
      statusLabel: 'Not checked yet',
      platformDeliveryNote: 'Operating systems may delay background notifications based on battery and focus modes.',
    ),
    this.lastSyncedAt,
    this.errorMessage,
  });

  final bool initialized;
  final int scheduledCount;
  final int deferredForQuietHoursCount;
  final NotificationPermissionStatus permission;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  NotificationSyncStatus copyWith({
    bool? initialized,
    int? scheduledCount,
    int? deferredForQuietHoursCount,
    NotificationPermissionStatus? permission,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationSyncStatus(
      initialized: initialized ?? this.initialized,
      scheduledCount: scheduledCount ?? this.scheduledCount,
      deferredForQuietHoursCount:
          deferredForQuietHoursCount ?? this.deferredForQuietHoursCount,
      permission: permission ?? this.permission,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Abstract gateway isolating `flutter_local_notifications` for reliable testing.
abstract interface class LocalNotificationGateway {
  Future<bool> initialize();

  Future<NotificationPermissionStatus> checkPermissionStatus();

  Future<NotificationPermissionStatus> requestPermission();

  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelKey,
    String? payload,
  });

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledAt,
    required String channelKey,
    String? payload,
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();
}

/// Production gateway backed by `flutter_local_notifications` v23.2.0 across
/// Android, iOS, and Windows Desktop (§9.10).
class FlutterLocalNotificationGateway implements LocalNotificationGateway {
  FlutterLocalNotificationGateway({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const WindowsInitializationSettings _windowsSettings =
      WindowsInitializationSettings(
        appName: 'HabitFlow',
        appUserModelId: 'com.habitflow.habitflow',
        guid: '9e2d8a67-670e-4f0b-9e65-2e66a41b6d9a',
        groupName: 'habitflow_reminders',
      );

  static String describeDeliveryCaveat() {
    if (kIsWeb) {
      return 'Browser tabs restrict background reminder scheduling.';
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Scheduled using Android inexact allow-while-idle notifications; OEM battery savers or Doze may delay delivery.',
      TargetPlatform.iOS => 'Scheduled via iOS UserNotifications (max 64 pending alerts); Focus modes or Low Power Mode may delay delivery.',
      TargetPlatform.windows => 'Windows Desktop uses WinRT toast notifications (flutter_local_notifications_windows 4.1.0). Single-shot scheduled reminders are queued per open session/MSIX packaging; repeating schedules are expanded cleanly into upcoming occurrences.',
      _ => 'OS power management may delay or suppress background notification delivery.',
    };
  }

  @override
  Future<bool> initialize() async {
    if (_initialized) {
      return true;
    }
    if (kIsWeb) {
      return false;
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      // Never request iOS alert permissions automatically on cold startup (§9.10).
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      windows: _windowsSettings,
    );

    final ok = await _plugin.initialize(settings: settings);
    _initialized = ok ?? true;

    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'habitflow_reminders',
          'Habit Reminders',
          description: 'Scheduled daily and weekly habit check-in reminders.',
          importance: Importance.defaultImportance,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'habitflow_daily_review',
          'Daily Review',
          description: 'End-of-day summary reminder for pending habits.',
          importance: Importance.defaultImportance,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'habitflow_milestones',
          'Goal Milestones',
          description: 'Celebratory notices when goal milestones are reached.',
          importance: Importance.defaultImportance,
        ),
      );
    }

    return _initialized;
  }

  @override
  Future<NotificationPermissionStatus> checkPermissionStatus() async {
    final caveat = describeDeliveryCaveat();
    if (kIsWeb) {
      return NotificationPermissionStatus(
        isGranted: false,
        canPrompt: false,
        statusLabel: 'Unsupported in browser',
        platformDeliveryNote: caveat,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final enabled = await android?.areNotificationsEnabled();
      return NotificationPermissionStatus(
        isGranted: enabled ?? true,
        canPrompt: enabled != true,
        statusLabel: enabled == false ? 'Permission denied' : 'Enabled',
        platformDeliveryNote: caveat,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final options = await ios?.checkPermissions();
      final granted = options?.isEnabled ?? false;
      return NotificationPermissionStatus(
        isGranted: granted,
        canPrompt: !granted,
        statusLabel: granted ? 'Authorized' : 'Permission not granted',
        platformDeliveryNote: caveat,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.windows) {
      return NotificationPermissionStatus(
        isGranted: true,
        canPrompt: false,
        statusLabel: 'Windows Toast Ready',
        platformDeliveryNote: caveat,
      );
    }

    return NotificationPermissionStatus(
      isGranted: true,
      canPrompt: false,
      statusLabel: 'Available',
      platformDeliveryNote: caveat,
    );
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    await initialize();
    final caveat = describeDeliveryCaveat();

    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final granted = await android?.requestNotificationsPermission() ?? false;
      return NotificationPermissionStatus(
        isGranted: granted,
        canPrompt: !granted,
        statusLabel: granted ? 'Enabled' : 'Permission denied',
        platformDeliveryNote: caveat,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final granted =
          await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
      return NotificationPermissionStatus(
        isGranted: granted,
        canPrompt: !granted,
        statusLabel: granted ? 'Authorized' : 'Permission denied',
        platformDeliveryNote: caveat,
      );
    }

    return checkPermissionStatus();
  }

  NotificationDetails _detailsForChannel(String channelKey) {
    final channelName = switch (channelKey) {
      'habitflow_daily_review' => 'Daily Review',
      'habitflow_milestones' => 'Goal Milestones',
      _ => 'Habit Reminders',
    };
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelKey,
        channelName,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentSound: true,
      ),
      windows: const WindowsNotificationDetails(),
    );
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelKey,
    String? payload,
  }) async {
    await initialize();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _detailsForChannel(channelKey),
      payload: payload,
    );
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledAt,
    required String channelKey,
    String? payload,
  }) async {
    await initialize();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledAt,
      notificationDetails: _detailsForChannel(channelKey),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await initialize();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    await initialize();
    await _plugin.cancelAll();
  }
}

/// Coordinates local notification initialization, permission requests,
/// upcoming schedule syncing, snooze scheduling, and milestone alerts (§9.10).
class NotificationService {
  NotificationService(this._gateway);

  final LocalNotificationGateway _gateway;

  Future<bool> initialize() => _gateway.initialize();

  Future<NotificationPermissionStatus> checkPermissionStatus() =>
      _gateway.checkPermissionStatus();

  Future<NotificationPermissionStatus> requestPermission() =>
      _gateway.requestPermission();

  Future<void> syncPlannedNotifications(
    List<PlannedNotification> planned,
  ) async {
    await _gateway.cancelAll();
    // Respect iOS 64-pending notification limit cleanly across platforms.
    for (final item in planned.take(48)) {
      await _gateway.schedule(
        id: item.notificationId,
        title: item.title,
        body: item.body,
        scheduledAt: item.scheduledAt,
        channelKey: item.channelKey,
        payload: item.payload,
      );
    }
  }

  Future<PlannedNotification> scheduleSnooze({
    required HabitEntity habit,
    required int snoozeMinutes,
    required String timezoneName,
    required String? quietHoursJson,
    DateTime? nowUtc,
  }) async {
    final planned = ReminderPlanner.buildSnoozeNotification(
      habit: habit,
      snoozeMinutes: snoozeMinutes,
      timezoneName: timezoneName,
      quietHoursJson: quietHoursJson,
      nowUtc: nowUtc ?? DateTime.now().toUtc(),
    );
    await _gateway.schedule(
      id: planned.notificationId,
      title: planned.title,
      body: planned.body,
      scheduledAt: planned.scheduledAt,
      channelKey: planned.channelKey,
      payload: planned.payload,
    );
    return planned;
  }

  Future<void> showMilestoneNotification({
    required String goalId,
    required String goalTitle,
    required int milestonePercent,
  }) async {
    await _gateway.show(
      id: ReminderPlanner.stableNotificationId(
        'milestone:$goalId:$milestonePercent',
      ),
      title: 'Goal Milestone Reached ($milestonePercent%)',
      body: 'You reached $milestonePercent% of "$goalTitle". Keep going!',
      channelKey: 'habitflow_milestones',
      payload: 'goal:$goalId',
    );
  }

  Future<void> sendTestNotification() async {
    await _gateway.show(
      id: ReminderPlanner.stableNotificationId('habitflow:test'),
      title: 'HabitFlow Reminders Active',
      body: 'Local notifications are configured and respect your quiet hours & timezone.',
      channelKey: 'habitflow_reminders',
      payload: 'settings_test',
    );
  }
}

final notificationGatewayProvider = Provider<LocalNotificationGateway>((ref) {
  return FlutterLocalNotificationGateway();
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(ref.watch(notificationGatewayProvider));
});

class NotificationSyncController extends Notifier<NotificationSyncStatus> {
  String? _lastPlanSignature;

  @override
  NotificationSyncStatus build() {
    final habitsAsync = ref.watch(localHabitsStreamProvider);
    final logsAsync = ref.watch(localAllLogsStreamProvider);
    final remindersAsync = ref.watch(localRemindersStreamProvider);
    final prefsAsync = ref.watch(localPreferencesStreamProvider);
    final userId = ref.watch(activeUserIdProvider);
    final tzName = ref.watch(userTimezoneProvider);
    final weekStartsOn = ref.watch(userWeekStartsOnProvider);

    if (userId != null &&
        habitsAsync.hasValue &&
        logsAsync.hasValue &&
        remindersAsync.hasValue) {
      final prefs =
          prefsAsync.asData?.value ??
          UserPreferencesEntity(
            id: 'default',
            userId: userId,
            createdAt: DateTime.now().toUtc(),
            updatedAt: DateTime.now().toUtc(),
          );
      final planned = ReminderPlanner.buildUpcomingPlan(
        reminders: remindersAsync.requireValue,
        habits: habitsAsync.requireValue,
        logs: logsAsync.requireValue,
        preferences: prefs,
        timezoneName: tzName,
        weekStartsOn: weekStartsOn,
        nowUtc: DateTime.now().toUtc(),
      );

      final sig =
          '${userId}_${prefs.notificationsEnabled}_${prefs.quietHoursJson}_${prefs.dailyReviewTime}_${planned.map((e) => '${e.notificationId}:${e.scheduledAt.millisecondsSinceEpoch}').join(',')}';
      if (sig != _lastPlanSignature) {
        _lastPlanSignature = sig;
        unawaited(_applyPlan(planned));
      }
    }

    return const NotificationSyncStatus();
  }

  Future<void> _applyPlan(List<PlannedNotification> planned) async {
    try {
      final service = ref.read(notificationServiceProvider);
      await service.initialize();
      final permission = await service.checkPermissionStatus();
      await service.syncPlannedNotifications(planned);
      state = state.copyWith(
        initialized: true,
        scheduledCount: planned.length,
        deferredForQuietHoursCount: planned
            .where((p) => p.deferredFromQuietHours)
            .length,
        permission: permission,
        lastSyncedAt: DateTime.now().toUtc(),
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<NotificationPermissionStatus> requestPermission() async {
    final status = await ref
        .read(notificationServiceProvider)
        .requestPermission();
    state = state.copyWith(initialized: true, permission: status);
    return status;
  }

  Future<void> refreshPermissionStatus() async {
    final status = await ref
        .read(notificationServiceProvider)
        .checkPermissionStatus();
    state = state.copyWith(initialized: true, permission: status);
  }
}

final notificationSyncControllerProvider =
    NotifierProvider<NotificationSyncController, NotificationSyncStatus>(
      NotificationSyncController.new,
    );
