import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/config/app_environment_loader.dart';
import 'package:habitflow/core/diagnostics/app_diagnostics_service.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/sync_local_store.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/data/sync/supabase_remote_sync_data_source.dart';
import 'package:habitflow/data/sync/sync_manager.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

/// Top-level background callback entrypoint invoked by Android WorkManager and
/// iOS BGTaskScheduler (§5.2, §17). Runs best-effort sync without ever touching
/// or discarding unresolved outbox entries when offline or unauthenticated.
@pragma('vm:entry-point')
void habitflowBackgroundSyncDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final diagnostics = AppDiagnosticsService.instance;
    AppDatabase? db;
    try {
      final env = AppEnvironmentLoader.load();
      final init = await SupabaseClientService.initializeIfConfigured(env);
      if (!init.isReady) {
        diagnostics.recordInfo(
          'background_sync',
          'Skipped $taskName: Supabase client is not configured.',
        );
        return true;
      }

      final client = Supabase.instance.client;
      final sessionUser = client.auth.currentUser;
      if (sessionUser == null) {
        diagnostics.recordInfo(
          'background_sync',
          'Skipped $taskName: no signed-in session.',
        );
        return true;
      }

      db = await AppDatabase.openProduction();
      final manager = SyncManager(
        outboxDao: db.outboxDao,
        store: SyncLocalStore(db),
        remote: SupabaseRemoteSyncDataSource(client),
      );
      final report = await manager.synchronize(userId: sessionUser.id);
      diagnostics.recordInfo(
        'background_sync',
        'Task $taskName finished (${report.state.name}: pushed=${report.pushedCount}, pulled=${report.pulledCount}).',
      );
      return report.failedCount == 0;
    } catch (error, stackTrace) {
      diagnostics.recordError('background_sync', error, stackTrace);
      return false;
    } finally {
      await db?.close();
    }
  });
}

@immutable
class BackgroundSyncStatus {
  const BackgroundSyncStatus({
    required this.supportedByPlatform,
    required this.registered,
    required this.statusMessage,
  });

  final bool supportedByPlatform;
  final bool registered;
  final String statusMessage;
}

/// Abstract platform boundary around Workmanager registration for clean testing.
abstract interface class BackgroundSyncGateway {
  Future<void> initializeDispatcher();

  Future<void> registerPeriodicSync({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
  });

  Future<void> cancelAll();
}

class WorkmanagerBackgroundSyncGateway implements BackgroundSyncGateway {
  @override
  Future<void> initializeDispatcher() async {
    await Workmanager().initialize(habitflowBackgroundSyncDispatcher);
  }

  @override
  Future<void> registerPeriodicSync({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
  }) async {
    await Workmanager().registerPeriodicTask(
      uniqueName,
      taskName,
      frequency: frequency,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  @override
  Future<void> cancelAll() => Workmanager().cancelAll();
}

/// Configures best-effort background sync on Android and iOS while truthfully
/// falling back to foreground/lifecycle triggers on Windows Desktop (§17, §19.1).
class BackgroundSyncService {
  BackgroundSyncService({
    BackgroundSyncGateway? gateway,
    PlatformCapabilities? capabilities,
    AppDiagnosticsService? diagnostics,
  }) : _gateway = gateway ?? WorkmanagerBackgroundSyncGateway(),
       _capabilities = capabilities ?? PlatformCapabilities.detect(),
       _diagnostics = diagnostics ?? AppDiagnosticsService.instance;

  static const String uniqueTaskName = 'com.habitflow.habitflow.backgroundSync';
  static const String taskName = 'habitflow_periodic_sync';
  static const Duration syncFrequency = Duration(hours: 6);

  final BackgroundSyncGateway _gateway;
  final PlatformCapabilities _capabilities;
  final AppDiagnosticsService _diagnostics;

  Future<BackgroundSyncStatus> configureBestEffortSync() async {
    if (!_capabilities.supportsWorkmanagerBackgroundSync) {
      return BackgroundSyncStatus(
        supportedByPlatform: false,
        registered: false,
        statusMessage: _capabilities.backgroundSyncNote,
      );
    }

    try {
      await _gateway.initializeDispatcher();
      await _gateway.registerPeriodicSync(
        uniqueName: uniqueTaskName,
        taskName: taskName,
        frequency: syncFrequency,
      );
      _diagnostics.recordInfo(
        'background_sync',
        'Best-effort periodic sync registered (${_capabilities.platformName}).',
      );
      return BackgroundSyncStatus(
        supportedByPlatform: true,
        registered: true,
        statusMessage: _capabilities.backgroundSyncNote,
      );
    } catch (error, stackTrace) {
      _diagnostics.recordError('background_sync', error, stackTrace);
      return const BackgroundSyncStatus(
        supportedByPlatform: true,
        registered: false,
        statusMessage: 'Could not register OS background sync; foreground & resume sync remain active.',
      );
    }
  }

  Future<void> cancelScheduledSync() async {
    if (!_capabilities.supportsWorkmanagerBackgroundSync) {
      return;
    }
    try {
      await _gateway.cancelAll();
    } catch (error, stackTrace) {
      _diagnostics.recordError('background_sync', error, stackTrace);
    }
  }
}

final backgroundSyncServiceProvider = Provider<BackgroundSyncService>(
  (ref) => BackgroundSyncService(),
);

final backgroundSyncStatusProvider = Provider<BackgroundSyncStatus>((ref) {
  final caps = PlatformCapabilities.detect();
  return BackgroundSyncStatus(
    supportedByPlatform: caps.supportsWorkmanagerBackgroundSync,
    registered: caps.supportsWorkmanagerBackgroundSync,
    statusMessage: caps.backgroundSyncNote,
  );
});
