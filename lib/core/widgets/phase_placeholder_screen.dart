import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:material_ui/material_ui.dart';

/// Honest Phase 0 placeholder view for feature modules scheduled in Phases 1–6.
/// Avoids fake data or non-functional action controls.
class PhasePlaceholderScreen extends StatelessWidget {
  const PhasePlaceholderScreen({
    super.key,
    required this.title,
    required this.phaseBadge,
    required this.description,
    required this.icon,
    required this.plannedCapabilities,
  });

  final String title;
  final String phaseBadge;
  final String description;
  final IconData icon;
  final List<String> plannedCapabilities;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.maxContentWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EmptyStateView(
                icon: icon,
                title: title,
                description: description,
                badgeLabel: phaseBadge,
                badgeIcon: Icons.construction_outlined,
                badgeTone: StatusTone.info,
                actionLabel: 'Back to Overview',
                onAction: () => context.go(AppRoutes.overview),
              ),
              if (plannedCapabilities.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Planned Specification Scope',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            for (final item in plannedCapabilities)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xs,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 18,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Expanded(child: Text(item)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
