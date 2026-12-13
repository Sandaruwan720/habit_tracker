import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/database/sync_manager.dart';
import '../../theme/app_colors.dart';

/// Displays a data-backed daily insight alongside a clean local-save / sync status badge.
class DashboardInsightBanner extends StatelessWidget {
  const DashboardInsightBanner({
    super.key,
    required this.insightText,
    this.syncListenable,
    this.onRetrySync,
  });

  final String insightText;
  final ValueListenable<SyncUiState>? syncListenable;

  /// Retained for backward compatibility; manual retry & diagnostics live in Settings.
  final VoidCallback? onRetrySync;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: c.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: c.accent,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Text(
                    insightText,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (syncListenable != null)
            ValueListenableBuilder<SyncUiState>(
              valueListenable: syncListenable!,
              builder: (_, state, _) => _SyncStatusPill(state: state),
            ),
        ],
      ),
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  const _SyncStatusPill({required this.state});

  final SyncUiState state;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final kind = state.resolvedKind;

    late final Color color;
    late final IconData icon;
    late final String label;

    if (kind == SyncStatusKind.localSaveFailed) {
      color = c.error;
      icon = Icons.error_outline_rounded;
      label = 'Unable to save locally';
    } else if (kind == SyncStatusKind.saving) {
      color = c.accent;
      icon = Icons.save_outlined;
      label = 'Saving...';
    } else if (kind == SyncStatusKind.syncing) {
      color = c.accent;
      icon = Icons.sync_rounded;
      label = 'Syncing…';
    } else if (kind == SyncStatusKind.synced &&
        state.pendingCount == 0 &&
        state.failedCount == 0) {
      color = c.completion;
      icon = Icons.cloud_done_outlined;
      label = 'All changes synced';
    } else {
      // Data is safely persisted locally while offline, queued, or awaiting cloud sync.
      color = c.completion;
      icon = Icons.check_circle_rounded;
      label = 'Saved locally';
    }

    return Semantics(
      label: 'Sync status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
