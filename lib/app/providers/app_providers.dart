import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';

/// Truthful local/cloud sync indicator state before Phase 2/4 are built.
enum FoundationSyncState { localFoundationOnly, awaitingSupabaseConfig }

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

/// Provides an honest Phase 0 sync status indicator (never claims synced until
/// Supabase + Drift sync engine exist and confirm cloud writes).
final foundationSyncStatusProvider = Provider<FoundationSyncStatus>((ref) {
  final validation = ref.watch(environmentValidationProvider);
  if (!validation.isConfigured) {
    return const FoundationSyncStatus(
      state: FoundationSyncState.awaitingSupabaseConfig,
      label: 'Phase 0 Foundation',
      detail: 'Local DB (Phase 2) and Supabase sync (Phase 4) pending setup.',
    );
  }
  return const FoundationSyncStatus(
    state: FoundationSyncState.localFoundationOnly,
    label: 'Env Ready • Local Foundation',
    detail:
        'Supabase client keys detected; Drift & Auth initialize in Phase 1–2.',
  );
});
