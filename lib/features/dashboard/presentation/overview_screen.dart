import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/configuration_banner.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Phase 0 Overview screen introducing the responsive SaaS dashboard layout,
/// truthful configuration/sync status, and working theme/navigation links.
class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final environment = ref.watch(appEnvironmentProvider);
    final validation = ref.watch(environmentValidationProvider);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final syncStatus = ref.watch(foundationSyncStatusProvider);
    final themeMode = ref.watch(themeModeControllerProvider);
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    final formattedDate = DateFormat('EEEE, MMMM d, y').format(DateTime.now());

    return LayoutBuilder(
      builder: (context, constraints) {
        final sizeClass = resolveLayoutSizeClass(constraints.maxWidth);
        final isWide = sizeClass != LayoutSizeClass.compact;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isWide ? AppSpacing.xl : AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppBreakpoints.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Welcome to HabitFlow',
                              style: textTheme.headlineMedium,
                            ),
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              formattedDate,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      StatusBadge(
                        label: syncStatus.label,
                        icon: Icons.offline_pin_outlined,
                        tone: validation.isConfigured
                            ? StatusTone.brand
                            : StatusTone.info,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ConfigurationBanner(
                    environment: environment,
                    validation: validation,
                    onOpenSettings: () => context.go(AppRoutes.settings),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(
                    title: 'Phase 0 Foundation Status',
                    subtitle: 'Core multi-platform architecture, routing, theme system, and environment validation are active.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _FoundationMetricsGrid(
                    isWide: isWide,
                    themeMode: themeMode,
                    capabilities: capabilities,
                    isSupabaseConfigured: validation.isConfigured,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.rocket_launch_outlined,
                              color: colors.brandAccent,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Offline-First Roadmap Progress',
                                style: textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Habit creation, SQLite/Drift persistence, and Supabase two-way sync will unlock progressively through Phases 1–4. '
                          'No simulated or fake habits are displayed here.',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            FilledButton.icon(
                              onPressed: () => context.go(AppRoutes.settings),
                              icon: const Icon(Icons.tune_rounded, size: 18),
                              label: const Text('Appearance & Diagnostics'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => context.go(AppRoutes.habits),
                              icon: const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 18,
                              ),
                              label: const Text('Explore Habits Module'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => context.go(AppRoutes.login),
                              icon: const Icon(Icons.lock_outline, size: 18),
                              label: const Text('Phase 1 Auth Preview'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FoundationMetricsGrid extends StatelessWidget {
  const _FoundationMetricsGrid({
    required this.isWide,
    required this.themeMode,
    required this.capabilities,
    required this.isSupabaseConfigured,
  });

  final bool isWide;
  final ThemeMode themeMode;
  final PlatformCapabilities capabilities;
  final bool isSupabaseConfigured;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _SummaryTile(
        icon: Icons.palette_outlined,
        title: 'Theme System',
        value: switch (themeMode) {
          ThemeMode.system => 'System',
          ThemeMode.light => 'Light',
          ThemeMode.dark => 'Dark',
        },
        subtitle: 'Light, Dark & System persisted locally',
        tone: StatusTone.brand,
      ),
      _SummaryTile(
        icon: Icons.devices_outlined,
        title: 'Active Target',
        value: capabilities.platformName,
        subtitle: capabilities.backgroundSyncNote,
        tone: StatusTone.info,
      ),
      const _SummaryTile(
        icon: Icons.storage_outlined,
        title: 'Local Engine',
        value: 'Phase 2',
        subtitle: 'Drift + SQLite + durable outbox queued next',
        tone: StatusTone.neutral,
      ),
      _SummaryTile(
        icon: Icons.cloud_outlined,
        title: 'Cloud Backend',
        value: isSupabaseConfigured ? 'Configured' : 'Pending Keys',
        subtitle: isSupabaseConfigured
            ? 'Ready for Phase 1 Supabase Auth'
            : 'Requires SUPABASE_URL & publishable key',
        tone: isSupabaseConfigured ? StatusTone.success : StatusTone.warning,
      ),
    ];

    if (!isWide) {
      return Column(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            cards[i],
            if (i < cards.length - 1) const SizedBox(height: AppSpacing.sm),
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900 ? 4 : 2;
        const gap = AppSpacing.md;
        final itemWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.tone,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.flowColors;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: colors.brandAccent),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  title,
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(value, style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.xs),
          StatusBadge(label: title, icon: icon, tone: tone),
          const SizedBox(height: AppSpacing.xs),
          Text(subtitle, style: textTheme.bodySmall),
        ],
      ),
    );
  }
}
