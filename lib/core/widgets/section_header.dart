import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Consistent header for dashboard and management sections.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.flowColors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final headerText = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: textTheme.titleLarge),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                subtitle!,
                style: textTheme.bodyMedium?.copyWith(color: colors.textMuted),
              ),
            ],
          ],
        );

        if (trailing == null) {
          return headerText;
        }

        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              headerText,
              const SizedBox(height: AppSpacing.sm),
              trailing!,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: headerText),
            const SizedBox(width: AppSpacing.md),
            Flexible(fit: FlexFit.loose, child: trailing!),
          ],
        );
      },
    );
  }
}
