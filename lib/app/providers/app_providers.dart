import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';

/// Truthful local/cloud sync indicator state reflecting outbox queue state.
enum FoundationSyncState {
  awaitingSupabaseConfig,
  supabaseInitFailed,
  signedOut,
  pendingLocalChanges,
  localDbReadySyncPhase4,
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

/// Provides an honest Phase 2 status indicator reflecting Supabase init,
/// authentication, and real Drift outbox queue counts.
final foundationSyncStatusProvider = Provider<FoundationSyncStatus>((ref) {
  final validation = ref.watch(environmentValidationProvider);
  final supabaseState = ref.watch(supabaseBootstrapStateProvider);
  final authState = ref.watch(currentAuthStateProvider);
  final outboxSummary =
      ref.watch(outboxSummaryStreamProvider).asData?.value ??
      OutboxSummary.empty;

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
      detail: 'Sign in to access your local database and cloud profile.',
    );
  }
  if (outboxSummary.hasPendingWork) {
    return FoundationSyncStatus(
      state: FoundationSyncState.pendingLocalChanges,
      label: 'Saved locally (${outboxSummary.totalUnresolved} pending)',
      detail: 'Local mutations are queued in SQLite outbox; cloud push sync activates in Phase 4.',
    );
  }
  return const FoundationSyncStatus(
    state: FoundationSyncState.localDbReadySyncPhase4,
    label: 'Local DB Ready • Sync Phase 4',
    detail: 'Drift SQLite v2 active with 0 pending outbox operations.',
  );
});
