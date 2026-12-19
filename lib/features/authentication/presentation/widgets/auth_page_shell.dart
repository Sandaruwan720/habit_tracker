import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/configuration_banner.dart';
import 'package:material_ui/material_ui.dart';

/// Shared responsive card layout for sign-in, registration, verification, and
/// password recovery screens.
class AuthPageShell extends ConsumerWidget {
  const AuthPageShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.footer,
    this.showBackToLogin = false,
    this.onBackToLogin,
    this.onOpenDiagnostics,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? footer;
  final bool showBackToLogin;
  final VoidCallback? onBackToLogin;
  final VoidCallback? onOpenDiagnostics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeControllerProvider);
    final environment = ref.watch(appEnvironmentProvider);
    final validation = ref.watch(environmentValidationProvider);
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  if (showBackToLogin && onBackToLogin != null)
                    TextButton.icon(
                      onPressed: onBackToLogin,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Back to Sign In'),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: colors.brandAccent,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                          ),
                          child: const Icon(
                            Icons.track_changes_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text('HabitFlow', style: textTheme.titleMedium),
                      ],
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: switch (themeMode) {
                      ThemeMode.system => 'Theme: System',
                      ThemeMode.light => 'Theme: Light',
                      ThemeMode.dark => 'Theme: Dark',
                    },
                    onPressed: () => ref
                        .read(themeModeControllerProvider.notifier)
                        .cycleThemeMode(),
                    icon: Icon(switch (themeMode) {
                      ThemeMode.system => Icons.brightness_auto_outlined,
                      ThemeMode.light => Icons.light_mode_outlined,
                      ThemeMode.dark => Icons.dark_mode_outlined,
                    }),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!validation.isConfigured) ...[
                          ConfigurationBanner(
                            environment: environment,
                            validation: validation,
                            onOpenSettings: onOpenDiagnostics,
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(title, style: textTheme.headlineSmall),
                              const SizedBox(height: AppSpacing.xxs),
                              Text(subtitle, style: textTheme.bodyMedium),
                              const SizedBox(height: AppSpacing.lg),
                              child,
                            ],
                          ),
                        ),
                        if (footer != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          footer!,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
