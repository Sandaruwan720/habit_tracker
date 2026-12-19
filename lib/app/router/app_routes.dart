import 'package:material_ui/material_ui.dart';

/// Named route paths and destination metadata for HabitFlow's 8 primary
/// information architecture sections plus authentication/onboarding flows.
abstract final class AppRoutes {
  static const String overview = '/overview';
  static const String habits = '/habits';
  static const String newHabit = '/habits/new';
  static String habitDetail(String id) => '/habits/$id';
  static String editHabit(String id) => '/habits/$id/edit';
  static const String routines = '/routines';
  static const String calendar = '/calendar';
  static const String analytics = '/analytics';
  static const String goals = '/goals';
  static const String achievements = '/achievements';
  static const String settings = '/settings';
  static const String settingsProfile = '/settings/profile';
  static const String changePassword = '/settings/change-password';

  // Phase 1 authentication routes
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String verifyEmail = '/auth/verify-email';
  static const String forgotPassword = '/auth/forgot-password';
  static const String resetPassword = '/auth/reset-password';
  static const String onboarding = '/onboarding';
}

/// Primary navigation destination descriptor shared across mobile bottom bar,
/// mobile drawer, tablet rail, and Windows desktop sidebar.
@immutable
class AppDestination {
  const AppDestination({
    required this.branchIndex,
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.isPrimaryMobileTab,
  });

  final int branchIndex;
  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool isPrimaryMobileTab;
}

const List<AppDestination> appDestinations = [
  AppDestination(
    branchIndex: 0,
    route: AppRoutes.overview,
    label: 'Overview',
    icon: Icons.space_dashboard_outlined,
    selectedIcon: Icons.space_dashboard_rounded,
    isPrimaryMobileTab: true,
  ),
  AppDestination(
    branchIndex: 1,
    route: AppRoutes.habits,
    label: 'My Habits',
    icon: Icons.check_circle_outline_rounded,
    selectedIcon: Icons.check_circle_rounded,
    isPrimaryMobileTab: true,
  ),
  AppDestination(
    branchIndex: 2,
    route: AppRoutes.routines,
    label: 'Routines',
    icon: Icons.wb_sunny_outlined,
    selectedIcon: Icons.wb_sunny_rounded,
    isPrimaryMobileTab: false,
  ),
  AppDestination(
    branchIndex: 3,
    route: AppRoutes.calendar,
    label: 'Calendar',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month_rounded,
    isPrimaryMobileTab: true,
  ),
  AppDestination(
    branchIndex: 4,
    route: AppRoutes.analytics,
    label: 'Analytics',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights_rounded,
    isPrimaryMobileTab: true,
  ),
  AppDestination(
    branchIndex: 5,
    route: AppRoutes.goals,
    label: 'Goals',
    icon: Icons.flag_outlined,
    selectedIcon: Icons.flag_rounded,
    isPrimaryMobileTab: false,
  ),
  AppDestination(
    branchIndex: 6,
    route: AppRoutes.achievements,
    label: 'Achievements',
    icon: Icons.emoji_events_outlined,
    selectedIcon: Icons.emoji_events_rounded,
    isPrimaryMobileTab: false,
  ),
  AppDestination(
    branchIndex: 7,
    route: AppRoutes.settings,
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    isPrimaryMobileTab: false,
  ),
];
