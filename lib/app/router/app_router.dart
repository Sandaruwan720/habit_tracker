import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/app/shell/adaptive_app_shell.dart';
import 'package:habitflow/core/widgets/phase_placeholder_screen.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/authentication/presentation/screens/forgot_password_screen.dart';
import 'package:habitflow/features/authentication/presentation/screens/login_screen.dart';
import 'package:habitflow/features/authentication/presentation/screens/register_screen.dart';
import 'package:habitflow/features/authentication/presentation/screens/reset_password_screen.dart';
import 'package:habitflow/features/authentication/presentation/screens/verify_email_screen.dart';
import 'package:habitflow/features/dashboard/presentation/overview_screen.dart';
import 'package:habitflow/features/habits/presentation/screens/habit_detail_screen.dart';
import 'package:habitflow/features/habits/presentation/screens/habit_editor_screen.dart';
import 'package:habitflow/features/habits/presentation/screens/my_habits_screen.dart';
import 'package:habitflow/features/profile/presentation/screens/profile_screen.dart';
import 'package:habitflow/features/routines/presentation/screens/routines_screen.dart';
import 'package:habitflow/features/settings/presentation/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Application router provider configured with GoRouter's indexed stateful shell
/// across all 8 HabitFlow sections plus session-aware auth/profile/habit routes.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ref.watch(authRouterRefreshNotifierProvider);

  return GoRouter(
    initialLocation: AppRoutes.overview,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(currentAuthStateProvider);
      final location = state.matchedLocation;
      final isAuthRoute = location.startsWith('/auth');
      final isDiagnosticsAllowed = location == AppRoutes.settings;

      if (authState.status == AuthSessionStatus.passwordRecovery) {
        if (location != AppRoutes.resetPassword) {
          return AppRoutes.resetPassword;
        }
        return null;
      }

      if (!authState.isAuthenticated) {
        if (isAuthRoute || isDiagnosticsAllowed) {
          return null;
        }
        return AppRoutes.login;
      }

      if (location == '/' ||
          location == AppRoutes.login ||
          location == AppRoutes.register ||
          location == AppRoutes.verifyEmail ||
          location == AppRoutes.forgotPassword) {
        return AppRoutes.overview;
      }

      return null;
    },
    routes: [
      GoRoute(path: '/', redirect: (_, _) => AppRoutes.overview),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) =>
            LoginScreen(initialEmail: state.uri.queryParameters['email']),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        builder: (context, state) =>
            VerifyEmailScreen(email: state.uri.queryParameters['email']),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Welcome Setup')),
          body: const PhasePlaceholderScreen(
            title: 'Guided Onboarding',
            phaseBadge: 'Phase 6',
            description:
                'Starter habit templates and guided setup arrive in Phase 6.',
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
                builder: (context, state) => const MyHabitsScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => const HabitEditorScreen(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        HabitDetailScreen(habitId: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) => HabitEditorScreen(
                          habitId: state.pathParameters['id'],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.routines,
                builder: (context, state) => const RoutinesScreen(),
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
                routes: [
                  GoRoute(
                    path: 'profile',
                    builder: (context, state) => const ProfileScreen(),
                  ),
                  GoRoute(
                    path: 'change-password',
                    builder: (context, state) =>
                        const ResetPasswordScreen(isInAppChange: true),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
