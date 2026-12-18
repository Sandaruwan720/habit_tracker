import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/configuration_banner.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:material_ui/material_ui.dart';

/// Phase 0 Settings screen providing working Light/Dark/System theme control
/// persisted locally, environment validation diagnostics, and clear phase notes.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeControllerProvider);
    final environment = ref.watch(appEnvironmentProvider);
    final validation = ref.watch(environmentValidationProvider);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader(
                title: 'Appearance',
                subtitle: 'Saved locally immediately so the selected theme renders without startup flicker.',
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Theme Mode', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Choose how HabitFlow adapts across Light, Dark, and OS system preferences.',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto_outlined),
                          label: Text('System'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {themeMode},
                      onSelectionChanged: (selected) {
                        if (selected.isNotEmpty) {
                          ref
                              .read(themeModeControllerProvider.notifier)
                              .setThemeMode(selected.first);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Environment & Platform Diagnostics',
                subtitle: 'Safe inspection of public client configuration and OS capabilities.',
              ),
              const SizedBox(height: AppSpacing.md),
              ConfigurationBanner(
                environment: environment,
                validation: validation,
              ),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DiagnosticRow(
                      label: 'Build Flavor',
                      value: environment.flavor.nameValue,
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Supabase Host',
                      value: environment.safeHostLabel,
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Publishable Key Status',
                      value: environment.supabasePublishableKey.isEmpty
                          ? 'Not configured'
                          : (validation.hasSecurityViolation
                                ? 'Blocked (secret key detected)'
                                : 'Present (masked)'),
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Active Platform',
                      value: capabilities.platformName,
                    ),
                    Divider(height: AppSpacing.lg, color: colors.borderSubtle),
                    _DiagnosticRow(
                      label: 'Background Sync Policy',
                      value: capabilities.backgroundSyncNote,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const SectionHeader(
                title: 'Upcoming Settings Modules',
                subtitle:
                    'Implemented cleanly as their backing data layers arrive.',
              ),
              const SizedBox(height: AppSpacing.md),
              const AppCard(
                child: Column(
                  children: [
                    _PlannedSettingTile(
                      icon: Icons.person_outline_rounded,
                      title: 'Profile, Avatar & Timezone',
                      phase: 'Phase 1',
                    ),
                    Divider(height: AppSpacing.lg),
                    _PlannedSettingTile(
                      icon: Icons.sync_outlined,
                      title: 'Two-Way Cloud Sync & Outbox Inspector',
                      phase: 'Phase 2 & 4',
                    ),
                    Divider(height: AppSpacing.lg),
                    _PlannedSettingTile(
                      icon: Icons.download_outlined,
                      title: 'CSV & JSON Data Export',
                      phase: 'Phase 5',
                    ),
                    Divider(height: AppSpacing.lg),
                    _PlannedSettingTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Daily Review & Quiet Hours Reminders',
                      phase: 'Phase 6',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiagnosticRow extends StatelessWidget {
  const _DiagnosticRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        const SizedBox(width: AppSpacing.md),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.flowColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _PlannedSettingTile extends StatelessWidget {
  const _PlannedSettingTile({
    required this.icon,
    required this.title,
    required this.phase,
  });

  final IconData icon;
  final String title;
  final String phase;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: context.flowColors.textMuted),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(title, style: context.textTheme.bodyLarge)),
        StatusBadge(
          label: phase,
          icon: Icons.schedule_rounded,
          tone: StatusTone.neutral,
        ),
      ],
    );
  }
}
