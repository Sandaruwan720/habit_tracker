import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';

/// Truthful local/cloud sync indicator state reflecting outbox, connectivity,
/// conflict, and cloud sync state.
enum FoundationSyncState {
  awaitingSupabaseConfig,
  supabaseInitFailed,
  signedOut,
  syncing,
  conflictDetected,
  authExpired,
  schemaNotDeployed,
  offlinePending,
  pendingLocalChanges,
  synced,
  syncError,
  localDbReady,
}

@immutable
class FoundationSyncStatus {
  const FoundationSyncStatus({
    required this.state,
    required this.label,
    required this.detail,
  });

  final FoundationSyncState state;
  final String label;
  final String detail;
}

/// Active compile-time environment configuration.
final appEnvironmentProvider = Provider<AppEnvironment>((ref) {
  return AppEnvironment.fromDartDefines();
});

/// Startup validation result for [AppEnvironment].
final environmentValidationProvider = Provider<EnvironmentValidationResult>((
  ref,
) {
  return ref.watch(appEnvironmentProvider).validate();
});

/// Result of initializing the Supabase SDK during bootstrap.
final supabaseBootstrapStateProvider = Provider<SupabaseBootstrapState>((ref) {
  return const SupabaseBootstrapState(phase: SupabaseInitPhase.unconfigured);
});

/// Detected platform capabilities for the running OS.
final platformCapabilitiesProvider = Provider<PlatformCapabilities>((ref) {
  return PlatformCapabilities.detect();
});

/// Collapsible state for the Windows / desktop navigation sidebar.
class SidebarCollapsedController extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void setCollapsed(bool collapsed) => state = collapsed;
}

final sidebarCollapsedProvider =
    NotifierProvider<SidebarCollapsedController, bool>(
      SidebarCollapsedController.new,
    );

/// Provides an accurate live status indicator combining Supabase init,
/// authentication, active sync state, conflict count, and Drift outbox counts.
final foundationSyncStatusProvider = Provider<FoundationSyncStatus>((ref) {
  final validation = ref.watch(environmentValidationProvider);
  final supabaseState = ref.watch(supabaseBootstrapStateProvider);
  final authState = ref.watch(currentAuthStateProvider);
  final outboxSummary =
      ref.watch(outboxSummaryStreamProvider).asData?.value ??
      OutboxSummary.empty;
  final conflicts =
      ref.watch(unresolvedConflictsStreamProvider).asData?.value ?? const [];
  final syncMeta = ref.watch(syncMetadataStreamProvider).asData?.value;
  final syncState = ref.watch(syncControllerProvider);
  final remote = ref.watch(remoteSyncDataSourceProvider);

  if (!validation.isConfigured) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.awaitingSupabaseConfig,
      label: 'Setup Needed',
      detail: 'Provide SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY.',
    );
  }
  if (supabaseState.phase == SupabaseInitPhase.failed) {
    return FoundationSyncStatus(
      state: FoundationSyncState.supabaseInitFailed,
      label: 'Supabase Init Failed',
      detail:
          supabaseState.errorMessage ?? 'Unable to initialize Supabase SDK.',
    );
  }
  if (!authState.isAuthenticated) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.signedOut,
      label: 'Auth Ready • Signed Out',
      detail: 'Sign in to access your local database and cloud sync.',
    );
  }
  if (syncState.isSyncing) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.syncing,
      label: 'Syncing...',
      detail: 'Pushing pending outbox mutations and pulling cloud changes.',
    );
  }

  final conflictCount = conflicts.isNotEmpty
      ? conflicts.length
      : outboxSummary.conflictCount;
  if (conflictCount > 0) {
    return FoundationSyncStatus(
      state: FoundationSyncState.conflictDetected,
      label: '$conflictCount Sync Conflict${conflictCount == 1 ? '' : 's'}',
      detail: 'Conflicting edits across devices require review in Settings.',
    );
  }

  final lastReport = syncState.lastReport;
  if (lastReport?.state == SyncRunState.authExpired) {
    return FoundationSyncStatus(
      state: FoundationSyncState.authExpired,
      label: 'Session Expired • Paused',
      detail:
          lastReport?.errorMessage ??
          'Sign in again to sync pending local changes.',
    );
  }
  if (lastReport?.state == SyncRunState.schemaNotDeployed) {
    return FoundationSyncStatus(
      state: FoundationSyncState.schemaNotDeployed,
      label: 'Migration Required',
      detail:
          lastReport?.errorMessage ??
          'Apply Phase 4 Supabase SQL migration to enable cloud sync.',
    );
  }
  if (outboxSummary.failedCount > 0) {
    return FoundationSyncStatus(
      state: FoundationSyncState.syncError,
      label: '${outboxSummary.failedCount} Sync Error(s)',
      detail:
          lastReport?.errorMessage ??
          syncMeta?.lastError ??
          'Inspect failed outbox items in Settings.',
    );
  }
  if (outboxSummary.hasPendingWork) {
    if (lastReport?.state == SyncRunState.offlinePaused) {
      return FoundationSyncStatus(
        state: FoundationSyncState.offlinePending,
        label: 'Offline (${outboxSummary.totalUnresolved} pending)',
        detail: 'Changes are saved safely in SQLite and will push once back online.',
      );
    }
    return FoundationSyncStatus(
      state: FoundationSyncState.pendingLocalChanges,
      label: 'Saved locally (${outboxSummary.totalUnresolved} pending)',
      detail: 'Queued in durable SQLite outbox for cloud synchronization.',
    );
  }
  if (remote == null) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.localDbReady,
      label: 'Local DB Ready',
      detail: 'Drift SQLite v2 active with 0 pending outbox operations.',
    );
  }
  if (lastReport?.state == SyncRunState.offlinePaused) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.offlinePending,
      label: 'Offline Mode',
      detail: 'Connected to local SQLite; cloud sync resumes when online.',
    );
  }
  if (syncMeta?.lastSuccessfulSyncAt != null ||
      lastReport?.state == SyncRunState.idle) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.synced,
      label: 'Synced',
      detail: 'All local changes are backed up cleanly to Supabase.',
    );
  }

  return const FoundationSyncStatus(
    state: FoundationSyncState.localDbReady,
    label: 'Cloud Sync Ready',
    detail: 'Drift SQLite v2 active with 0 pending outbox operations.',
  );
});
