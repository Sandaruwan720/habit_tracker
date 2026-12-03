import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/database/sync_manager.dart';
import '../core/notifications/reminder_notification_service.dart';
import '../core/providers/habits_provider.dart';
import '../core/providers/preferences_provider.dart';
import '../core/providers/profile_provider.dart';
import '../core/providers/tasks_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/dashboard/sidebar_nav.dart';
import 'achievements_screen.dart';
import 'daily_progress_screen.dart';
import 'dashboard_page.dart';
import 'progress_analytics_screen.dart';
import 'settings_screen.dart';

export 'settings_screen.dart';

/// Full app shell shown after login — responsive navigation across
/// Today (Dashboard), Habits, Progress, and Settings.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.syncListenable,
    this.onRetrySync,
    this.onSyncAndWait,
    this.reminderService,
  });

  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;
  final Future<void> Function()? onSyncAndWait;
  final ReminderNotificationService? reminderService;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;

  late final List<Widget> _screens = [
    DashboardPage(
      showSidebar: false,
      onNavigateTab: (i) => setState(() => _currentIndex = i),
      syncListenable: widget.syncListenable,
      onRetrySync: widget.onRetrySync,
    ),
    const DailyProgressScreen(),
    const ProgressAnalyticsScreen(),
    SettingsScreen(
      syncListenable: widget.syncListenable,
      onRetrySync: widget.onRetrySync,
      onSyncAndWait: widget.onSyncAndWait,
      reminderService: widget.reminderService,
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      context.read<HabitsProvider>().loadHabits();
      context.read<TasksProvider>().loadTasks();
      context.read<ProfileProvider?>()?.loadProfile();
      final prefsProvider = context.read<PreferencesProvider?>();
      if (prefsProvider != null) {
        await prefsProvider.loadPreferences();
        if (!mounted) return;
        final landing = prefsProvider.preferences.defaultDashboardView;
        final initialTab = switch (landing) {
          'habits' => 1,
          'progress' => 2,
          _ => 0,
        };
        if (initialTab != _currentIndex) {
          setState(() => _currentIndex = initialTab);
        }
      }
    });
  }

  String _resolveDisplayName(BuildContext context) {
    final profileName =
        context.watch<ProfileProvider?>()?.profile?.effectiveShortName;
    if (profileName != null && profileName.trim().isNotEmpty) {
      return profileName.trim();
    }
    try {
      final email = Supabase.instance.client.auth.currentUser?.email ?? '';
      if (email.contains('@')) {
        final name = email.split('@').first;
        if (name.isNotEmpty) {
          return name[0].toUpperCase() + name.substring(1);
        }
      }
    } catch (_) {}
    return 'User';
  }

  int get _sidebarSelectedIndex {
    switch (_currentIndex) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 2:
        return 2;
      case 3:
        return 4;
      default:
        return 0;
    }
  }

  void _handleSidebarTap(int sidebarIndex) {
    switch (sidebarIndex) {
      case 0:
        setState(() => _currentIndex = 0);
        break;
      case 1:
        setState(() => _currentIndex = 1);
        break;
      case 2:
        setState(() => _currentIndex = 2);
        break;
      case 3:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AchievementsScreen()),
        );
        break;
      case 4:
        setState(() => _currentIndex = 3);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final useSidebar = MediaQuery.of(context).size.width >= 800;
    final activeProfile = context.watch<ProfileProvider?>()?.profile;
    final displayName = _resolveDisplayName(context);

    return Scaffold(
      backgroundColor: c.background,
      body: Row(
        children: [
          if (useSidebar)
            SidebarNav(
              selectedIndex: _sidebarSelectedIndex,
              onItemTap: _handleSidebarTap,
              userName: displayName,
              profile: activeProfile,
              onProfileTap: () => setState(() => _currentIndex = 3),
            ),
          Expanded(
            child: IndexedStack(index: _currentIndex, children: _screens),
          ),
        ],
      ),
      bottomNavigationBar: useSidebar ? null : _buildBottomNav(c),
    );
  }

  Widget _buildBottomNav(AppThemeColors c) {
    return Container(
      decoration: BoxDecoration(
        color: c.sidebarBackground,
        border: Border(
          top: BorderSide(color: c.border),
        ),
      ),
      child: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        backgroundColor: Colors.transparent,
        elevation: 0,
        indicatorColor: c.accent.withValues(alpha: 0.16),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.today_outlined, color: c.textMuted),
            selectedIcon: Icon(Icons.today_rounded, color: c.accent),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.repeat_rounded, color: c.textMuted),
            selectedIcon: Icon(Icons.repeat_rounded, color: c.accent),
            label: 'Habits',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined, color: c.textMuted),
            selectedIcon: Icon(Icons.bar_chart_rounded, color: c.accent),
            label: 'Progress',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined, color: c.textMuted),
            selectedIcon: Icon(Icons.settings_rounded, color: c.accent),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
