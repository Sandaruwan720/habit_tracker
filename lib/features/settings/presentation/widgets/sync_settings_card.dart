import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/sync/sync_models.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Live two-way cloud synchronization control, outbox inspector, and
/// explicit conflict resolution card in Settings (§10.4–10.7).
class CloudSyncControlCard extends ConsumerWidget {
  const CloudSyncControlCard({super.key, required this.userId});

  final String? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    if (userId == null) {
      return AppCard(
        child: Text(
          'Sign in to inspect synchronization status, push queued outbox changes, or resolve cross-device conflicts.',
          style: textTheme.bodyMedium,
        ),
      );
    }

    final syncStatus = ref.watch(foundationSyncStatusProvider);
    final syncState = ref.watch(syncControllerProvider);
    final remoteAvailable = ref.watch(remoteSyncDataSourceProvider) != null;
    final outbox =
        ref.watch(outboxSummaryStreamProvider).asData?.value ??
        OutboxSummary.empty;
    final syncMeta = ref.watch(syncMetadataStreamProvider).asData?.value;
    final conflicts =
        ref.watch(unresolvedConflictsStreamProvider).asData?.value ?? const [];
    final recentOps =
        ref.watch(recentOutboxOperationsProvider).asData?.value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cloud Synchronization',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(syncStatus.detail, style: textTheme.bodySmall),
                    ],
                  ),
                  StatusBadge(
                    label: syncStatus.label,
                    icon: _iconFor(syncStatus.state),
                    tone: _toneFor(syncStatus.state),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _SyncInfoRow(
                label: 'Last Successful Sync',
                value: _formatTimestamp(syncMeta?.lastSuccessfulSyncAt),
              ),
              Divider(height: AppSpacing.lg, color: colors.borderSubtle),
              _SyncInfoRow(
                label: 'Last Push Attempt',
                value: _formatTimestamp(syncMeta?.lastPushAt),
              ),
              Divider(height: AppSpacing.lg, color: colors.borderSubtle),
              _SyncInfoRow(
                label: 'Incremental Pull Cursor',
                value: _formatTimestamp(syncMeta?.lastPullCursor),
              ),
              Divider(height: AppSpacing.lg, color: colors.borderSubtle),
              _SyncInfoRow(
                label: 'Outbox Queue',
                value:
                    '${outbox.pendingCount} pending • ${outbox.failedCount} failed • ${conflicts.length} conflict(s)',
              ),
              if (syncMeta?.lastError != null &&
                  syncMeta!.lastError!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.warningSoft.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(
                      color: colors.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: colors.warning,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          syncMeta.lastError!,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.end,
                children: [
                  if (outbox.failedCount > 0)
                    OutlinedButton.icon(
                      onPressed: syncState.isSyncing || !remoteAvailable
                          ? null
                          : () => ref
                                .read(syncControllerProvider.notifier)
                                .retryFailedOperations(),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('Retry Failed'),
                    ),
                  OutlinedButton.icon(
                    onPressed: syncState.isSyncing || !remoteAvailable
                        ? null
                        : () => ref
                              .read(syncControllerProvider.notifier)
                              .syncNow(fullReconciliation: true),
                    icon: const Icon(Icons.manage_history_rounded, size: 18),
                    label: const Text('Full Reconciliation'),
                  ),
                  FilledButton.icon(
                    onPressed: syncState.isSyncing || !remoteAvailable
                        ? null
                        : () => ref
                              .read(syncControllerProvider.notifier)
                              .syncNow(),
                    icon: syncState.isSyncing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      syncState.isSyncing ? 'Syncing...' : 'Sync Now',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (conflicts.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          for (final conflict in conflicts) ...[
            _ConflictCard(conflict: conflict),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        if (recentOps.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Recent Outbox Inspector', style: textTheme.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                for (var i = 0; i < recentOps.length && i < 8; i++) ...[
                  _OutboxItemTile(op: recentOps[i]),
                  if (i < recentOps.length - 1 && i < 7)
                    Divider(height: AppSpacing.md, color: colors.borderSubtle),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String _formatTimestamp(DateTime? ts) {
    if (ts == null) return 'Never';
    return DateFormat('MMM d, HH:mm:ss').format(ts.toLocal());
  }

  static IconData _iconFor(FoundationSyncState state) => switch (state) {
    FoundationSyncState.syncing => Icons.sync_rounded,
    FoundationSyncState.synced => Icons.cloud_done_outlined,
    FoundationSyncState.conflictDetected => Icons.merge_type_rounded,
    FoundationSyncState.authExpired => Icons.lock_clock_outlined,
    FoundationSyncState.schemaNotDeployed => Icons.build_outlined,
    FoundationSyncState.offlinePending => Icons.cloud_off_outlined,
    FoundationSyncState.pendingLocalChanges => Icons.outbox_outlined,
    FoundationSyncState.syncError => Icons.error_outline_rounded,
    FoundationSyncState.localDbReady => Icons.offline_pin_outlined,
    _ => Icons.info_outline_rounded,
  };

  static StatusTone _toneFor(FoundationSyncState state) => switch (state) {
    FoundationSyncState.synced => StatusTone.success,
    FoundationSyncState.syncing => StatusTone.info,
    FoundationSyncState.conflictDetected ||
    FoundationSyncState.syncError ||
    FoundationSyncState.supabaseInitFailed => StatusTone.danger,
    FoundationSyncState.pendingLocalChanges ||
    FoundationSyncState.offlinePending ||
    FoundationSyncState.authExpired ||
    FoundationSyncState.schemaNotDeployed ||
    FoundationSyncState.awaitingSupabaseConfig => StatusTone.warning,
    _ => StatusTone.brand,
  };
}

class _ConflictCard extends ConsumerWidget {
  const _ConflictCard({required this.conflict});

  final ConflictRecord conflict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    final isSyncing = ref.watch(syncControllerProvider).isSyncing;

    final localSummary = _summarizePayload(conflict.localPayloadJson);
    final remoteSummary = _summarizePayload(conflict.remotePayloadJson);

    return AppCard(
      borderColor: colors.danger.withValues(alpha: 0.45),
      backgroundColor: colors.dangerSoft.withValues(alpha: 0.16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.merge_type_rounded, color: colors.danger),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      'Sync Conflict (${conflict.entityType})',
                      style: textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              StatusBadge(
                label:
                    'Local v${conflict.localVersion ?? '?'} vs Cloud v${conflict.remoteVersion ?? '?'}',
                icon: Icons.compare_arrows_rounded,
                tone: StatusTone.danger,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'This record changed on another device while offline edits were waiting locally.',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colors.surfaceMuted,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This device: $localSummary',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cloud device: $remoteSummary',
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.end,
            children: [
              OutlinedButton(
                onPressed: isSyncing
                    ? null
                    : () => ref
                          .read(syncControllerProvider.notifier)
                          .resolveConflict(
                            conflictId: conflict.id,
                            choice: ConflictResolutionChoice.useCloud,
                          ),
                child: const Text('Use Cloud'),
              ),
              OutlinedButton(
                onPressed: isSyncing
                    ? null
                    : () => ref
                          .read(syncControllerProvider.notifier)
                          .resolveConflict(
                            conflictId: conflict.id,
                            choice: ConflictResolutionChoice.autoMerge,
                          ),
                child: const Text('Auto-Merge'),
              ),
              FilledButton(
                onPressed: isSyncing
                    ? null
                    : () => ref
                          .read(syncControllerProvider.notifier)
                          .resolveConflict(
                            conflictId: conflict.id,
                            choice: ConflictResolutionChoice.keepLocal,
                          ),
                child: const Text('Keep Local'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _summarizePayload(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return rawJson;
      if (decoded['deleted_at'] != null) {
        final name = decoded['name'] ?? decoded['title'] ?? 'record';
        return '$name (Deleted)';
      }
      final label =
          decoded['name'] ??
          decoded['title'] ??
          decoded['theme'] ??
          decoded['local_date'] ??
          decoded['id'];
      final target = decoded['target_value'] != null
          ? ' • target ${decoded['target_value']}'
          : '';
      final note = decoded['description'] ?? decoded['note'];
      final noteSuffix = note != null && note.toString().trim().isNotEmpty
          ? ' • "$note"'
          : '';
      return '$label$target$noteSuffix';
    } catch (_) {
      return rawJson;
    }
  }
}

class _OutboxItemTile extends StatelessWidget {
  const _OutboxItemTile({required this.op});

  final OutboxOperation op;

  @override
  Widget build(BuildContext context) {
    final tone = switch (op.status) {
      'completed' => StatusTone.success,
      'conflict' || 'failed' => StatusTone.danger,
      'processing' => StatusTone.info,
      _ => StatusTone.warning,
    };

    final icon = switch (op.status) {
      'completed' => Icons.check_circle_outline_rounded,
      'conflict' || 'failed' => Icons.error_outline_rounded,
      'processing' => Icons.sync_rounded,
      _ => Icons.schedule_rounded,
    };

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${op.entityType} • ${op.operationType.toUpperCase()}',
                style: context.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                op.lastError ??
                    'Attempts: ${op.attemptCount} • ID ${op.entityId.substring(0, op.entityId.length >= 8 ? 8 : op.entityId.length)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        StatusBadge(label: op.status, icon: icon, tone: tone),
      ],
    );
  }
}

class _SyncInfoRow extends StatelessWidget {
  const _SyncInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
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
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: context.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
