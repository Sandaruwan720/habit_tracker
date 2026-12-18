import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:material_ui/material_ui.dart';

/// Reusable empty/placeholder state card with icon, badge, explanation, and
/// optional action button.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.badgeLabel,
    this.badgeIcon,
    this.badgeTone = StatusTone.info,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? badgeLabel;
  final IconData? badgeIcon;
  final StatusTone badgeTone;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: AppCard(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.brandAccentSoft,
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                ),
                child: Icon(icon, size: 28, color: colors.brandAccent),
              ),
              const SizedBox(height: AppSpacing.md),
              if (badgeLabel != null) ...[
                StatusBadge(
                  label: badgeLabel!,
                  icon: badgeIcon ?? Icons.layers_outlined,
                  tone: badgeTone,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                description,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
