import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/diagnostics/app_diagnostics_service.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/services/background/background_sync_service.dart';
import 'package:material_ui/material_ui.dart';

/// Displays sanitized runtime diagnostics, background sync capability truth,
/// and share-safe report export without exposing secrets or emails (§15.3, §17).
class DiagnosticsCard extends ConsumerWidget {
  const DiagnosticsCard({super.key});

  Future<void> _copyReport(BuildContext context, WidgetRef ref) async {
    final capabilities = ref.read(platformCapabilitiesProvider);
    final env = ref.read(appEnvironmentProvider);
    final diagnostics = ref.read(appDiagnosticsServiceProvider);
    final report = diagnostics.buildSanitizedReport(
      platformName: capabilities.platformName,
      safeHostLabel: env.safeHostLabel,
      databaseSchemaVersion: AppDatabase.currentSchemaVersion,
      backgroundSyncNote: capabilities.backgroundSyncNote,
    );
    await Clipboard.setData(ClipboardData(text: report));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Sanitized diagnostics report copied to clipboard.'),
        ),
      );
  }

  Future<void> _viewEntries(BuildContext context, WidgetRef ref) async {
    final entries = ref.read(appDiagnosticsServiceProvider).entries;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sanitized Session Diagnostics'),
        content: SizedBox(
          width: 520,
          child: entries.isEmpty
              ? const Text(
                  'No warnings or errors have been recorded in this session.',
                )
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: entries
                        .map(
                          (e) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: SelectableText(
                              e.formattedLine,
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .bodySmall,
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              ref.read(appDiagnosticsServiceProvider).clear();
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Clear Log'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    final bgStatus = ref.watch(backgroundSyncStatusProvider);
    final entries = ref.watch(appDiagnosticsServiceProvider).entries;
    final errorCount = entries
        .where((e) => e.severity == DiagnosticSeverity.error)
        .length;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: bgStatus.supportedByPlatform
                    ? 'Workmanager Best-Effort Background Sync Active'
                    : 'Foreground & Connectivity Sync (No OS Background Worker)',
                icon: bgStatus.supportedByPlatform
                    ? Icons.sync_lock_rounded
                    : Icons.desktop_windows_outlined,
                tone: bgStatus.supportedByPlatform
                    ? StatusTone.success
                    : StatusTone.info,
              ),
              StatusBadge(
                label: errorCount == 0
                    ? '0 session errors'
                    : '$errorCount session error(s)',
                icon: errorCount == 0
                    ? Icons.verified_user_outlined
                    : Icons.warning_amber_rounded,
                tone: errorCount == 0 ? StatusTone.neutral : StatusTone.warning,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            bgStatus.statusMessage,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Diagnostic logs automatically strip tokens, keys, and email addresses before storage or export.',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed: () => _viewEntries(context, ref),
                icon: const Icon(Icons.receipt_long_outlined, size: 16),
                label: Text('View Logs (${entries.length})'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _copyReport(context, ref),
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: const Text('Copy Sanitized Report'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
