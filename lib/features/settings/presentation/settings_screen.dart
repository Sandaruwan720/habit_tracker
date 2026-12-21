import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/configuration_banner.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/daos/account_dao.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/domain/services/analytics_calculator.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/features/profile/presentation/widgets/user_avatar.dart';
import 'package:habitflow/features/settings/presentation/widgets/account_deletion_card.dart';
import 'package:habitflow/features/settings/presentation/widgets/diagnostics_card.dart';
import 'package:habitflow/features/settings/presentation/widgets/notifications_settings_card.dart';
import 'package:habitflow/features/settings/presentation/widgets/sync_settings_card.dart';
import 'package:habitflow/services/export/csv_export_service.dart';
import 'package:habitflow/services/export/json_backup_service.dart';
import 'package:material_ui/material_ui.dart';

typedef BackupJsonFileReaderFn = Future<String?> Function();

/// Overridable JSON backup file reader using `file_selector` in production.
final backupJsonFileReaderProvider = Provider<BackupJsonFileReaderFn>((ref) {
  return () async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'HabitFlow JSON Backup', extensions: ['json']),
      ],
    );
    if (file == null) {
      return null;
    }
    return file.readAsString();
  };
});

/// Phase 1 Settings screen providing account/profile management, Light/Dark/System
/// theme switching, and environment/Supabase initialization diagnostics.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _exportSummaryCsv(BuildContext context, WidgetRef ref) async {
    try {
      final habits =
          ref.read(localAllHabitsStreamProvider).asData?.value ?? const [];
      final logs =
          ref.read(localAllLogsStreamProvider).asData?.value ?? const [];
      final categories =
          ref.read(localCategoriesStreamProvider).asData?.value ?? const [];
      final today = ref.read(todayLocalDateProvider);
      final weekStartsOn = ref.read(userWeekStartsOnProvider);

      final report = AnalyticsCalculator.buildReport(
        habits: habits.where((h) => !h.isDeleted).toList(growable: false),
        logs: logs.where((l) => !l.isDeleted).toList(growable: false),
        categories: categories
            .where((c) => !c.isDeleted)
            .toList(growable: false),
        period: AnalyticsPeriodRange.month30,
        todayLocalDate: today,
        weekStartsOn: weekStartsOn,
      );
      final result = await ref
          .read(csvExportServiceProvider)
          .exportAnalyticsReport(report: report);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.filePath != null
                ? 'Exported summary CSV (${result.rowCount} rows) to ${result.filePath}'
                : 'Exported ${result.filename}',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Summary CSV export failed: $e')));
    }
  }

  Future<void> _exportLogsCsv(BuildContext context, WidgetRef ref) async {
    try {
      final habits =
          ref.read(localAllHabitsStreamProvider).asData?.value ?? const [];
      final logs =
          ref.read(localAllLogsStreamProvider).asData?.value ?? const [];
      final today = ref.read(todayLocalDateProvider);
      final result = await ref
          .read(csvExportServiceProvider)
          .exportHabitLogs(habits: habits, logs: logs, todayLocalDate: today);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.filePath != null
                ? 'Exported ${result.rowCount} check-in logs to ${result.filePath}'
                : 'Exported ${result.filename}',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Check-in CSV export failed: $e')));
    }
  }

  Future<void> _exportJsonBackup(BuildContext context, WidgetRef ref) async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) {
      return;
    }
    try {
      final db = ref.read(appDatabaseProvider);
      final today = ref.read(todayLocalDateProvider);
      final result = await ref
          .read(jsonBackupServiceProvider)
          .exportAccountBackup(db: db, userId: userId, todayLocalDate: today);
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.filePath != null
                  ? 'Exported JSON backup (${result.totalRecords} records) to ${result.filePath}'
                  : 'Exported ${result.filename}',
            ),
          ),
        );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('JSON backup export failed: $e')),
        );
    }
  }

  Future<void> _restoreJsonBackup(BuildContext context, WidgetRef ref) async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) {
      return;
    }
    try {
      final rawJson = await ref.read(backupJsonFileReaderProvider)();
      if (rawJson == null || rawJson.trim().isEmpty) {
        return;
      }
      final summary = await ref
          .read(jsonBackupServiceProvider)
          .restoreAccountBackup(
            db: ref.read(appDatabaseProvider),
            userId: userId,
            rawJson: rawJson,
          );
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Restored ${summary.totalRestored} record(s) into local SQLite & outbox.',
            ),
          ),
        );
    } catch (e) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('JSON restore failed: $e')));
    }
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final pending =
        ref.read(outboxSummaryStreamProvider).asData?.value ??
        OutboxSummary.empty;
    final hasPending = pending.hasPendingWork;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out of HabitFlow?'),
        content: Text(
          hasPending
              ? 'You have ${pending.totalUnresolved} unsynced change(s) in the local outbox. '
                    'Signing out preserves them safely for your account on this device.'
              : 'Your local profile cache for this session will be cleared on this device. '
                    'Cloud data stays safe in Supabase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authActionControllerProvider.notifier).signOut();
    }
  }

  Future<void> _clearLocalAccountCache(
    BuildContext context,
    WidgetRef ref,
    String userId,
    AccountStorageCounts counts,
  ) async {
    if (counts.pendingOutbox > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Blocked: ${counts.pendingOutbox} pending outbox operation(s) have not synced yet.',
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear local cache for this account?'),
        content: const Text(
          'Removes locally stored habits, logs, categories, routines, and goals for the signed-in account. '
          'Other accounts on this device are unaffected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear Cache'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await ref.read(outboxLocalRepositoryProvider).clearAccountLocalData(userId);
    ref.invalidate(accountStorageCountsProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account local cache cleared.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeControllerProvider);
    final environment = ref.watch(appEnvironmentProvider);
    final validation = ref.watch(environmentValidationProvider);
    final supabaseState = ref.watch(supabaseBootstrapStateProvider);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final authState = ref.watch(currentAuthStateProvider);
    final profileState = ref.watch(profileControllerProvider).asData?.value;
    final profile = profileState?.profile;
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader(
                title: 'Account & Profile',
                subtitle: 'Manage your profile, avatar, timezone, password, and active Supabase session.',
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: authState.isAuthenticated && authState.user != null
                    ? LayoutBuilder(
                        builder: (context, constraints) {
                          final compact = constraints.maxWidth < 520;
                          final info = Row(
                            children: [
                              UserAvatar(
                                initials: profile?.initials ?? 'HF',
                                imageUrl: profileState?.avatarUrl,
                                radius: 26,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profile?.effectiveDisplayName ??
                                          authState.user!.displayNameHint ??
                                          'HabitFlow User',
                                      style: textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      authState.user!.email,
                                      style: textTheme.bodyMedium,
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Wrap(
                                      spacing: AppSpacing.xs,
                                      runSpacing: AppSpacing.xs,
                                      children: [
                                        StatusBadge(
                                          label: authState.user!.isEmailVerified
                                              ? 'Verified'
                                              : 'Email Unverified',
                                          icon: authState.user!.isEmailVerified
                                              ? Icons.verified_outlined
                                              : Icons
                                                    .mark_email_unread_outlined,
                                          tone: authState.user!.isEmailVerified
                                              ? StatusTone.success
                                              : StatusTone.warning,
                                        ),
                                        if (profile != null)
                                          StatusBadge(
                                            label: profile.timezone,
                                            icon: Icons.public_outlined,
                                            tone: StatusTone.neutral,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );

                          final actions = Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              FilledButton.icon(
                                onPressed: () =>
                                    context.go(AppRoutes.settingsProfile),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('Edit Profile'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _confirmSignOut(context, ref),
                                icon: const Icon(
                                  Icons.logout_rounded,
                                  size: 18,
                                ),
                                label: const Text('Sign Out'),
                              ),
                            ],
                          );

                          if (compact) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                info,
                                const SizedBox(height: AppSpacing.md),
                                actions,
                              ],
                            );
                          }

                          return Row(
                            children: [
                              Expanded(child: info),
                              const SizedBox(width: AppSpacing.md),
                              actions,
                            ],
                          );
                        },
                      )
                    : Row(
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            color: colors.textMuted,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'You are not signed in. Sign in to access your profile and cloud sync.',
                              style: textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          FilledButton(
                            onPressed: () => context.go(AppRoutes.login),
                            child: const Text('Sign In'),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Appearance',
                subtitle: 'Saved locally immediately so the selected theme renders without startup flicker.',
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Theme Mode', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Choose how HabitFlow adapts across Light, Dark, and OS system preferences.',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto_outlined),
                          label: Text('System'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {themeMode},
                      onSelectionChanged: (selected) {
                        if (selected.isNotEmpty) {
                          ref
                              .read(themeModeControllerProvider.notifier)
                              .setThemeMode(selected.first);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Environment & Platform Diagnostics',
                subtitle: 'Safe inspection of public client configuration, Supabase SDK init, and OS capabilities.',
              ),
              const SizedBox(height: AppSpacing.md),
              ConfigurationBanner(
                environment: environment,
                validation: validation,
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DiagnosticRow(
                      label: 'Build Flavor',
                      value: environment.flavor.nameValue,
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Supabase Host',
                      value: environment.safeHostLabel,
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Supabase SDK Status',
                      value: switch (supabaseState.phase) {
                        SupabaseInitPhase.initialized => 'Initialized',
                        SupabaseInitPhase.unconfigured => 'Not configured',
                        SupabaseInitPhase.failed =>
                          'Failed: ${supabaseState.errorMessage ?? 'unknown'}',
                      },
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Publishable Key Status',
                      value: environment.supabasePublishableKey.isEmpty
                          ? 'Not configured'
                          : (validation.hasSecurityViolation
                                ? 'Blocked (secret key detected)'
                                : 'Present (masked)'),
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Active Platform',
                      value: capabilities.platformName,
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Background Sync Policy',
                      value: capabilities.backgroundSyncNote,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Two-Way Cloud Sync & Conflicts',
                subtitle: 'Idempotent Supabase outbox push, paginated incremental pull, and conflict resolution.',
              ),
              const SizedBox(height: AppSpacing.md),
              CloudSyncControlCard(userId: authState.user?.id),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Local SQLite Database & Outbox',
                subtitle:
                    'Offline-first Drift storage (schema v${AppDatabase.currentSchemaVersion}) scoped strictly to your signed-in account.',
              ),
              const SizedBox(height: AppSpacing.md),
              _LocalStorageCard(
                userId: authState.user?.id,
                onClearCache: (counts) {
                  final uid = authState.user?.id;
                  if (uid != null) {
                    _clearLocalAccountCache(context, ref, uid, counts);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Data Export & Backup',
                subtitle: 'Download formula-safe RFC-4180 CSV reports or full account-scoped JSON backups and restore locally offline.',
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Export Analytics, Check-ins & Full JSON Backup',
                          style: context.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Works completely offline and writes to HabitFlowExports.',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.flowColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => _exportSummaryCsv(context, ref),
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Export Summary CSV'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _exportLogsCsv(context, ref),
                          icon: const Icon(Icons.table_rows_outlined, size: 18),
                          label: const Text('Export Logs CSV'),
                        ),
                        OutlinedButton.icon(
                          onPressed: authState.user == null
                              ? null
                              : () => _exportJsonBackup(context, ref),
                          icon: const Icon(Icons.backup_outlined, size: 18),
                          label: const Text('Export JSON Backup'),
                        ),
                        OutlinedButton.icon(
                          onPressed: authState.user == null
                              ? null
                              : () => _restoreJsonBackup(context, ref),
                          icon: const Icon(Icons.restore_outlined, size: 18),
                          label: const Text('Restore JSON Backup'),
                        ),
                        TextButton(
                          onPressed: () => context.go(AppRoutes.analytics),
                          child: const Text('Open Analytics'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Reminders, Quiet Hours & Rewards',
                subtitle: 'Timezone-aware local notifications, daily review nudges, quiet hours, and optional gamification preferences.',
              ),
              const SizedBox(height: AppSpacing.md),
              NotificationsSettingsCard(userId: authState.user?.id),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Diagnostics & Background Sync',
                subtitle: 'Platform background execution status and secret-redacted runtime diagnostics.',
              ),
              const SizedBox(height: AppSpacing.md),
              const DiagnosticsCard(),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Account Privacy & Deletion',
                subtitle: 'Permanently erase cloud auth, private Storage avatars, and local device records.',
              ),
              const SizedBox(height: AppSpacing.md),
              AccountDeletionCard(
                userId: authState.user?.id,
                onExportJsonBackup: () => _exportJsonBackup(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiagnosticRow extends StatelessWidget {
  const _DiagnosticRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.flowColors.textMuted,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.flowColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _LocalStorageCard extends ConsumerWidget {
  const _LocalStorageCard({required this.userId, required this.onClearCache});

  final String? userId;
  final void Function(AccountStorageCounts counts) onClearCache;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    if (userId == null) {
      return AppCard(
        child: Text(
          'Sign in to inspect account-scoped SQLite tables and durable outbox operations.',
          style: textTheme.bodyMedium,
        ),
      );
    }

    final countsAsync = ref.watch(accountStorageCountsProvider);
    final outbox =
        ref.watch(outboxSummaryStreamProvider).asData?.value ??
        OutboxSummary.empty;

    return countsAsync.when(
      loading: () =>
          const AppCard(child: Center(child: CircularProgressIndicator())),
      error: (err, _) =>
          AppCard(child: Text('Could not read local SQLite counts: $err')),
      data: (counts) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Drift SQLite Schema v${AppDatabase.currentSchemaVersion}',
                    style: textTheme.titleMedium,
                  ),
                ),
                StatusBadge(
                  label: outbox.hasPendingWork
                      ? '${outbox.totalUnresolved} Pending Sync'
                      : 'Queue Empty',
                  icon: outbox.hasPendingWork
                      ? Icons.outbox_outlined
                      : Icons.check_circle_outline_rounded,
                  tone: outbox.hasPendingWork
                      ? StatusTone.warning
                      : StatusTone.success,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _DiagnosticRow(
              label: 'Pending Outbox Operations',
              value: '${counts.pendingOutbox}',
            ),
            Divider(height: AppSpacing.lg, color: colors.borderSubtle),
            _DiagnosticRow(
              label: 'Local Habits / Logs',
              value:
                  '${counts.activeHabits} habits • ${counts.activeLogs} logs',
            ),
            Divider(height: AppSpacing.lg, color: colors.borderSubtle),
            _DiagnosticRow(
              label: 'Categories / Routines / Goals',
              value:
                  '${counts.activeCategories} • ${counts.activeRoutines} • ${counts.activeGoals}',
            ),
            Divider(height: AppSpacing.lg, color: colors.borderSubtle),
            _DiagnosticRow(
              label: 'Unresolved Conflicts',
              value: '${counts.unresolvedConflicts}',
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => onClearCache(counts),
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: const Text('Clear Local Account Cache'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
