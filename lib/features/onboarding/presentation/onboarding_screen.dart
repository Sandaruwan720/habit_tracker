import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/features/routines/presentation/controllers/routines_controller.dart';
import 'package:habitflow/features/routines/presentation/widgets/routine_templates_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Guided onboarding setup screen allowing users to review starter routine
/// templates, configure profile/timezone preferences, and begin tracking (§9.9, §9.12).
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  Future<void> _openStarterTemplates(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final choice = await showRoutineTemplatesDialog(context);
    if (choice == null || choice.selectedHabitSpecIds.isEmpty) {
      return;
    }
    final outcome = await ref
        .read(routinesControllerProvider.notifier)
        .applyRoutineTemplate(
          template: choice.template,
          selectedHabitSpecIds: choice.selectedHabitSpecIds,
        );
    if (!context.mounted || outcome == null) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added "${outcome.routine.name}" routine with ${outcome.habitsAddedCount} starter habit(s).',
        ),
      ),
    );
    context.go(AppRoutes.overview);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.flowColors;
    return Scaffold(
      appBar: AppBar(title: const Text('Welcome Setup')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(
                  title: 'Welcome to HabitFlow',
                  subtitle: 'Start with a calm, offline-first daily routine or customize your preferences before beginning.',
                ),
                const SizedBox(height: AppSpacing.md),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.auto_awesome_outlined,
                          color: colors.brandAccent,
                        ),
                        title: const Text('1. Try a Starter Routine Template'),
                        subtitle: const Text(
                          'Preview Study, Fitness, Reading, Hydration, Mindfulness, or Sleep habits without overwriting your data.',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () => _openStarterTemplates(context, ref),
                          child: const Text('Browse'),
                        ),
                      ),
                      Divider(
                        height: AppSpacing.lg,
                        color: colors.borderSubtle,
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.tune_rounded,
                          color: colors.brandAccent,
                        ),
                        title: const Text(
                          '2. Review Timezone & Reminder Settings',
                        ),
                        subtitle: const Text(
                          'Configure your IANA timezone, week start day, quiet hours, and optional rewards.',
                        ),
                        trailing: OutlinedButton(
                          onPressed: () =>
                              context.go(AppRoutes.settingsProfile),
                          child: const Text('Profile'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => context.go(AppRoutes.overview),
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: const Text('Go to Today Dashboard'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
