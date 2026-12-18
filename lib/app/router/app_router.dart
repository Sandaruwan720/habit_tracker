import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/app/shell/adaptive_app_shell.dart';
import 'package:habitflow/core/widgets/phase_placeholder_screen.dart';
import 'package:habitflow/features/dashboard/presentation/overview_screen.dart';
import 'package:habitflow/features/settings/presentation/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Application router provider configured with GoRouter's indexed stateful shell
/// across all 8 HabitFlow information architecture destinations.
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.overview,
    routes: [
      GoRoute(path: '/', redirect: (_, _) => AppRoutes.overview),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Sign In')),
          body: const PhasePlaceholderScreen(
            title: 'Authentication & Profile',
            phaseBadge: 'Phase 1',
            description: 'Supabase Auth login, registration, email verification, password reset, and account-scoped profile management are scheduled for Phase 1.',
            icon: Icons.lock_outline_rounded,
            plannedCapabilities: [
              'Email/password registration and login via supabase_flutter',
              'Email verification and password reset workflows',
              'Session persistence and offline-capable authenticated grace policy',
              'User profile with avatar storage and timezone configuration',
            ],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Create Account')),
          body: const PhasePlaceholderScreen(
            title: 'Registration',
            phaseBadge: 'Phase 1',
            description: 'Account creation and verification activate in Phase 1 once Supabase public client credentials are configured.',
            icon: Icons.person_add_alt_1_outlined,
            plannedCapabilities: [
              'Validated registration with email verification',
              'Automatic profile row initialization protected by RLS',
            ],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Welcome Setup')),
          body: const PhasePlaceholderScreen(
            title: 'Guided Onboarding',
            phaseBadge: 'Phase 1 / 3',
            description: 'Guided first-run preferences and starter habit templates will live here.',
            icon: Icons.explore_outlined,
            plannedCapabilities: [
              'Timezone, locale, and theme preferences',
              'Optional starter habit suggestions',
            ],
          ),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AdaptiveAppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.overview,
                builder: (context, state) => const OverviewScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.habits,
                builder: (context, state) => const PhasePlaceholderScreen(
                  title: 'My Habits',
                  phaseBadge: 'Phase 3',
                  description: 'Full habit creation, editing, categories, flexible schedules, and measurement types arrive after the Drift local database in Phase 2.',
                  icon: Icons.check_circle_outline_rounded,
                  plannedCapabilities: [
                    'Boolean, Count, Duration, Measurement, and Limit/Quit habit types',
                    'Flexible schedules: daily, weekdays, every N days, N times/week or month',
                    'SQLite-first persistence with atomic durable outbox writes',
                  ],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.routines,
                builder: (context, state) => const PhasePlaceholderScreen(
                  title: 'Routines & Templates',
                  phaseBadge: 'Phase 3 & 6',
                  description: 'Group habits into Morning, Afternoon, Evening, or custom routines and preview starter templates non-destructively.',
                  icon: Icons.wb_sunny_outlined,
                  plannedCapabilities: [
                    'Morning, Afternoon, Evening, and custom routine groups',
                    'Reorderable habits and starter templates (Study, Fitness, Reading, etc.)',
                  ],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.calendar,
                builder: (context, state) => const PhasePlaceholderScreen(
                  title: 'Calendar & History',
                  phaseBadge: 'Phase 5',
                  description: 'Inspect month, week, and day completion history with distinct scheduled, completed, skipped, and missed states.',
                  icon: Icons.calendar_month_outlined,
                  plannedCapabilities: [
                    'Month grid, week strip, and day detail panel',
                    'Accessible status markers (never color alone)',
                    'Historical check-in edits without marking future dates missed',
                  ],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.analytics,
                builder: (context, state) => const PhasePlaceholderScreen(
                  title: 'Analytics & Reports',
                  phaseBadge: 'Phase 5',
                  description: 'Weekly, monthly, and yearly reports, streak analytics, activity heatmaps, fl_chart trends, and CSV export.',
                  icon: Icons.insights_outlined,
                  plannedCapabilities: [
                    'Schedule-aware completion percentages and streak calculations',
                    'Yearly consistency heatmap and category breakdown',
                    'Downloadable CSV reports and accessible chart summaries',
                  ],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.goals,
                builder: (context, state) => const PhasePlaceholderScreen(
                  title: 'Goals & Milestones',
                  phaseBadge: 'Phase 6',
                  description: 'Create long-term goals, link contributing habits, and track milestone progress locally and across devices.',
                  icon: Icons.flag_outlined,
                  plannedCapabilities: [
                    'Target-based goals with start and due dates',
                    'Habit-to-goal linking and milestone tracking',
                  ],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.achievements,
                builder: (context, state) => const PhasePlaceholderScreen(
                  title: 'Optional Achievements',
                  phaseBadge: 'Phase 6',
                  description: 'Calm, opt-in rewards, milestones, and badges that celebrate consistency without shaming missed days.',
                  icon: Icons.emoji_events_outlined,
                  plannedCapabilities: [
                    'Points, milestones, and badges (off by default, user-toggleable)',
                    'Zero penalties or point removal on missed days',
                  ],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
