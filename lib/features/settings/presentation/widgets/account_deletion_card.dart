import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/features/settings/presentation/controllers/account_deletion_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Account privacy & permanent account deletion card with multi-step `"DELETE"`
/// verification and backup reminder (§9.12, §16.5).
class AccountDeletionCard extends ConsumerWidget {
  const AccountDeletionCard({
    super.key,
    required this.userId,
    required this.onExportJsonBackup,
  });

  final String? userId;
  final VoidCallback onExportJsonBackup;

  Future<void> _openDeletionDialog(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _AccountDeletionConfirmDialog(onExportBackup: onExportJsonBackup),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }

    final ok = await ref
        .read(accountDeletionControllerProvider.notifier)
        .deleteCurrentAccount();
    if (!context.mounted) {
      return;
    }
    if (!ok) {
      final err = ref
          .read(accountDeletionControllerProvider.notifier)
          .errorMessage;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(err ?? 'Could not complete account deletion.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    final state = ref.watch(accountDeletionControllerProvider);
    final busy = state.isLoading;

    return AppCard(
      borderColor: colors.danger.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.delete_forever_outlined, color: colors.danger),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Permanent Account Deletion',
                  style: context.textTheme.titleMedium?.copyWith(
                    color: colors.danger,
                  ),
                ),
              ),
              const StatusBadge(
                label: 'Server-Verified',
                icon: Icons.verified_user_outlined,
                tone: StatusTone.danger,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Deletes your Supabase auth user, private avatar files, cloud habits/logs/goals/reminders, and all local SQLite data on this device. Export a JSON or CSV backup beforehand if you want a personal copy.',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed: userId == null ? null : onExportJsonBackup,
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Export JSON Backup First'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.danger,
                  foregroundColor: colors.surface,
                ),
                onPressed: (userId == null || busy)
                    ? null
                    : () => _openDeletionDialog(context, ref),
                icon: busy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_forever_outlined, size: 16),
                label: Text(busy ? 'Deleting Account...' : 'Delete My Account'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountDeletionConfirmDialog extends StatefulWidget {
  const _AccountDeletionConfirmDialog({required this.onExportBackup});

  final VoidCallback onExportBackup;

  @override
  State<_AccountDeletionConfirmDialog> createState() =>
      _AccountDeletionConfirmDialogState();
}

class _AccountDeletionConfirmDialogState
    extends State<_AccountDeletionConfirmDialog> {
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _matchesDelete = false;

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return AlertDialog(
      title: const Text('Confirm Permanent Account Deletion'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This permanently deletes your cloud account, avatars, and local device history. This action cannot be undone.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton.icon(
              onPressed: widget.onExportBackup,
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Download JSON Backup Before Deleting'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _confirmCtrl,
              decoration: const InputDecoration(
                labelText: 'Type DELETE to confirm',
                hintText: 'DELETE',
              ),
              onChanged: (value) => setState(() {
                _matchesDelete = value.trim() == 'DELETE';
              }),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.danger,
            foregroundColor: colors.surface,
          ),
          onPressed: _matchesDelete
              ? () => Navigator.of(context).pop(true)
              : null,
          child: const Text('Permanently Delete'),
        ),
      ],
    );
  }
}
