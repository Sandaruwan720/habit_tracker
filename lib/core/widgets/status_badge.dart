import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Semantic tone for [StatusBadge]. Always paired with an icon and text label
/// so status is never communicated by color alone.
enum StatusTone { neutral, brand, success, warning, danger, info }

/// Accessible badge pairing a semantic icon and concise label.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.icon,
    this.tone = StatusTone.neutral,
  });

  final String label;
  final IconData icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final (Color bg, Color fg) = switch (tone) {
      StatusTone.neutral => (colors.surfaceMuted, colors.textSecondary),
      StatusTone.brand => (colors.brandAccentSoft, colors.brandAccent),
      StatusTone.success => (colors.successSoft, colors.success),
      StatusTone.warning => (colors.warningSoft, colors.warning),
      StatusTone.danger => (colors.dangerSoft, colors.danger),
      StatusTone.info => (colors.infoSoft, colors.info),
    };

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs + 2,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: AppSpacing.xs - 2),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelMedium?.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
