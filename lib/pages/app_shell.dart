import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/database/sync_manager.dart';
import '../core/providers/habits_provider.dart';
import '../core/providers/tasks_provider.dart';
import '../features/auth/data/datasources/auth_remote_datasource.dart';
import '../theme/app_colors.dart';
import '../widgets/dashboard/sidebar_nav.dart';
import 'achievements_screen.dart';
import 'daily_progress_screen.dart';
import 'dashboard_page.dart';
import 'progress_analytics_screen.dart';

/// Settings & Profile screen — sign out, account info.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    User? user;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (_) {}

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0F17),
        elevation: 0,
        title: Text(
          'Settings',
          style: GoogleFonts.plusJakartaSans(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // ── Profile card ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF334155)),
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      (user?.email?.substring(0, 1).toUpperCase()) ?? 'U',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.email ?? 'Not signed in',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Signed in with Supabase',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          color: const Color(0xFF64748B),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // ── About section ─────────────────────────────────────────────────
          _sectionHeader('About'),
          _settingTile(
            icon: Icons.info_outline_rounded,
            label: 'App Version',
            trailing: Text('1.0.0',
                style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF64748B), fontSize: 14)),
          ),
          _settingTile(
            icon: Icons.track_changes_rounded,
            label: 'HabitFlow',
            trailing: Text('Build better habits',
                style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF64748B), fontSize: 14)),
          ),

          const SizedBox(height: 24),

          // ── Danger zone ───────────────────────────────────────────────────
          _sectionHeader('Account'),
          _settingTile(
            icon: Icons.logout_rounded,
            label: 'Sign Out',
            iconColor: const Color(0xFFEF4444),
            labelColor: const Color(0xFFEF4444),
            onTap: () => _signOut(context),
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('Sign Out',
            style: GoogleFonts.plusJakartaSans(
                color: Colors.white, fontWeight: FontWeight.w700)),
        content: Text(
          'Are you sure you want to sign out?',
          style: GoogleFonts.plusJakartaSans(color: const Color(0xFF94A3B8)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel',
                style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF94A3B8))),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Sign Out',
                style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFFEF4444),
                    fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final habitsProvider = context.read<HabitsProvider>();
      final tasksProvider = context.read<TasksProvider>();
      habitsProvider.clear();
      tasksProvider.clear();
      await AuthRemoteDatasource().signOut();
      // _AuthGate stream automatically redirects to LoginScreen — no manual navigation needed.
    }
  }

  Widget _sectionHeader(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          title.toUpperCase(),
          style: GoogleFonts.plusJakartaSans(
            color: const Color(0xFF64748B),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
      );

  Widget _settingTile({
    required IconData icon,
    required String label,
    Widget? trailing,
    Color iconColor = const Color(0xFF94A3B8),
    Color labelColor = const Color(0xFFE2E8F0),
    VoidCallback? onTap,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF334155)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(icon, color: iconColor, size: 22),
            title: Text(label,
                style: GoogleFonts.plusJakartaSans(
                    color: labelColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w500)),
            trailing: trailing ??
                const Icon(Icons.chevron_right_rounded,
                    color: Color(0xFF475569)),
            onTap: onTap,
          ),
        ),
      );
}

// ── Main App Shell with bottom navigation ─────────────────────────────────────

/// Full app shell shown after login — responsive navigation across
/// Today (Dashboard), Habits, Progress, and Settings (Master Plan Section 07).
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.syncListenable,
    this.onRetrySync,
  });

  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;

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
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    // Load habits & tasks on app start
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<HabitsProvider>().loadHabits();
      context.read<TasksProvider>().loadTasks();
    });
  }

  String get _displayName {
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
        return 0; // Today
      case 1:
        return 1; // Habits
      case 2:
        return 2; // Progress
      case 3:
        return 4; // Settings (index 3 in sidebar is Goals)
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

    return Scaffold(
      backgroundColor: c.background,
      body: Row(
        children: [
          if (useSidebar)
            SidebarNav(
              selectedIndex: _sidebarSelectedIndex,
              onItemTap: _handleSidebarTap,
              userName: _displayName,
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
