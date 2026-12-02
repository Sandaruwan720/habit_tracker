import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/database/sync_manager.dart';
import '../../theme/app_colors.dart';

/// Displays real-time offline/sync health alongside a data-backed daily insight (FR04).
class DashboardInsightBanner extends StatelessWidget {
  const DashboardInsightBanner({
    super.key,
    required this.insightText,
    this.syncListenable,
    this.onRetrySync,
  });

  final String insightText;
  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
                  builder: (_, state, _) => _SyncStatusPill(
                    state: state,
                    onRetry: onRetrySync,
                  ),
                ),
            ],
          ),
        ),
        if (syncListenable != null)
          ValueListenableBuilder<SyncUiState>(
            valueListenable: syncListenable!,
            builder: (context, state, _) {
              if (state.health != SyncHealth.offline &&
                  state.health != SyncHealth.error) {
                return const SizedBox.shrink();
              }
              final isError = state.health == SyncHealth.error;
              final bannerColor = isError ? c.error : c.pending;
              final title = isError
                  ? 'Sync paused due to a connection or server error.'
                  : 'Offline with cached data • Changes are queued locally.';
              return Container(
                margin: const EdgeInsets.only(top: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: bannerColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: bannerColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isError
                          ? Icons.error_outline_rounded
                          : Icons.cloud_off_rounded,
                      size: 18,
                      color: bannerColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    if (onRetrySync != null)
                      TextButton(
                        onPressed: onRetrySync,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          foregroundColor: bannerColor,
                        ),
                        child: Text(
                          'Retry',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  const _SyncStatusPill({required this.state, this.onRetry});

  final SyncUiState state;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    late final Color color;
    late final IconData icon;
    late final String label;

    switch (state.health) {
      case SyncHealth.synced:
        color = c.completion;
        icon = Icons.cloud_done_outlined;
        label = 'Online • Synced';
        break;
      case SyncHealth.syncing:
        color = c.accent;
        icon = Icons.sync_rounded;
        label = 'Syncing...';
        break;
      case SyncHealth.offline:
        color = c.pending;
        icon = Icons.cloud_off_rounded;
        label = 'Offline • Saved locally';
        break;
      case SyncHealth.error:
        color = c.error;
        icon = Icons.sync_problem_rounded;
        label = 'Sync issue • Retry';
        break;
    }

    return Semantics(
      button: state.health == SyncHealth.error || state.health == SyncHealth.synced,
      label: 'Sync status: $label',
      child: InkWell(
        onTap: state.health == SyncHealth.error ||
                state.health == SyncHealth.synced
            ? onRetry
            : null,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
