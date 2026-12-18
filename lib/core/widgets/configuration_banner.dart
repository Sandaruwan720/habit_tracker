import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:material_ui/material_ui.dart';

/// Displays an honest, non-sensitive startup configuration status banner when
/// Supabase environment keys are absent or invalid.
class ConfigurationBanner extends StatelessWidget {
  const ConfigurationBanner({
    super.key,
    required this.environment,
    required this.validation,
    this.onOpenSettings,
  });

  final AppEnvironment environment;
  final EnvironmentValidationResult validation;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    if (validation.isConfigured) {
      return AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        backgroundColor: colors.successSoft.withValues(alpha: 0.45),
        borderColor: colors.success.withValues(alpha: 0.35),
        child: Row(
          children: [
            Icon(Icons.verified_user_outlined, color: colors.success),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Public Supabase environment configured (${environment.safeHostLabel}).',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            StatusBadge(
              label: environment.flavor.nameValue,
              icon: Icons.tune_rounded,
              tone: StatusTone.success,
            ),
          ],
        ),
      );
    }

    final isSecurityIssue = validation.hasSecurityViolation;
    final accent = isSecurityIssue ? colors.danger : colors.warning;
    final bg = isSecurityIssue ? colors.dangerSoft : colors.warningSoft;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      backgroundColor: bg.withValues(alpha: 0.38),
      borderColor: accent.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isSecurityIssue
                    ? Icons.gpp_bad_outlined
                    : Icons.cloud_off_outlined,
                color: accent,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  isSecurityIssue
                      ? 'Unsafe Supabase Configuration Blocked'
                      : 'Supabase Client Configuration Pending (Phase 1)',
                  style: textTheme.titleSmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              StatusBadge(
                label: isSecurityIssue ? 'Security Alert' : 'Setup Needed',
                icon: isSecurityIssue
                    ? Icons.warning_amber_rounded
                    : Icons.settings_outlined,
                tone: isSecurityIssue ? StatusTone.danger : StatusTone.warning,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final issue in validation.issues)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• $issue', style: textTheme.bodyMedium),
            ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Provide SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY via .env.development + --dart-define-from-file.',
                style: textTheme.bodySmall,
              ),
              if (onOpenSettings != null)
                TextButton(
                  onPressed: onOpenSettings,
                  child: const Text('View Diagnostics'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
