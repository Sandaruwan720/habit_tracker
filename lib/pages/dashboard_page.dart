import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/app_text_styles.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/database/sync_manager.dart';
import '../core/providers/habits_provider.dart';
import '../core/providers/profile_provider.dart';
import '../core/providers/tasks_provider.dart';
import '../features/analytics/domain/habit_analytics.dart';
import '../features/habits/domain/entities/habit_entity.dart';
import '../features/habits/presentation/screens/add_habit_screen.dart';
import '../features/habits/presentation/screens/edit_habit_screen.dart';
import '../features/habits/presentation/screens/habit_detail_screen.dart';
import '../features/tasks/domain/entities/task_entity.dart';
import '../features/tasks/presentation/widgets/task_editor_dialog.dart';
import '../theme/app_colors.dart';
import '../widgets/dashboard/activity_feed_card.dart';
import '../widgets/dashboard/adaptive_habits_layout.dart';
import '../widgets/dashboard/category_donut_chart.dart';
import '../widgets/dashboard/completion_line_chart.dart';
import '../widgets/dashboard/dashboard_empty_state.dart';
import '../widgets/dashboard/dashboard_insight_banner.dart';
import '../widgets/dashboard/dashboard_loading_skeleton.dart';
import '../widgets/dashboard/monthly_bar_chart.dart';
import '../widgets/dashboard/sidebar_nav.dart';
import '../widgets/dashboard/stat_metric_card.dart';
import '../widgets/dashboard/streak_achievements_card.dart';
import '../widgets/dashboard/tasks_section_card.dart';
import '../widgets/dashboard/top_dashboard_header.dart';
import 'achievements_screen.dart';

/// Full analytics & productivity dashboard (Master Plan Screen 4 / FR03 / FR04).
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    this.showSidebar = true,
    this.userName,
    this.onNavigateTab,
    this.syncListenable,
    this.onRetrySync,
  });

  final bool showSidebar;
  final String? userName;
  final ValueChanged<int>? onNavigateTab;
  final ValueListenable<SyncUiState>? syncListenable;
  final VoidCallback? onRetrySync;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedNavIndex = 0;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _chartsKey = GlobalKey();
  final _habitsKey = GlobalKey();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String get _displayName {
    if (widget.userName != null && widget.userName!.trim().isNotEmpty) {
      return widget.userName!.trim();
    }
    final profileName =
        context.read<ProfileProvider?>()?.profile?.effectiveShortName;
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
    } catch (_) {
      // Safe fallback when Supabase is not initialized (e.g. widget tests).
    }
    return 'User';
  }

  void _handleSidebarTap(int index) {
    setState(() => _selectedNavIndex = index);
    switch (index) {
      case 0:
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
        }
        break;
      case 1:
        if (widget.onNavigateTab != null) {
          widget.onNavigateTab!(1);
        } else {
          _scrollToKey(_habitsKey);
        }
        break;
      case 2:
        if (widget.onNavigateTab != null) {
          widget.onNavigateTab!(2);
        } else {
          _scrollToKey(_chartsKey);
        }
        break;
      case 3:
        _openAchievements();
        break;
      case 4:
        widget.onNavigateTab?.call(3);
        break;
    }
  }

  void _openHabitDetails(HabitsProvider provider, HabitEntity habit) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: HabitDetailScreen(habitId: habit.id),
        ),
      ),
    );
  }

  void _openAchievements() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const AchievementsScreen(),
      ),
    );
  }

  void _scrollToKey(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _openAddHabit(HabitsProvider provider) async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: const AddHabitScreen(),
        ),
      ),
    );
    if (added == true && mounted) {
      provider.loadHabits();
    }
  }

  Future<void> _openEditHabit(
      HabitsProvider provider, HabitEntity habit) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: provider,
          child: EditHabitScreen(habit: habit),
        ),
      ),
    );
    if (updated == true && mounted) {
      provider.loadHabits();
    }
  }

  void _showUndoSnackBar({
    required String message,
    required VoidCallback onUndo,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final c = context.appColors;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: c.surfaceElevated,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.border),
        ),
        action: SnackBarAction(
          label: 'Undo',
          textColor: c.completion,
          onPressed: onUndo,
        ),
      ),
    );
  }

  Future<void> _toggleHabitWithUndo(
    HabitsProvider provider,
    HabitEntity habit,
  ) async {
    final wasCompleted = provider.isCompletedToday(habit.id);
    try {
      await provider.toggleTodayCompletion(habit.id);
    } catch (_) {
      if (!mounted) return;
      _showLocalSaveFailureSnackBar();
      return;
    }
    if (!mounted) return;
    _showUndoSnackBar(
      message: wasCompleted
          ? 'Marked "${habit.name}" pending'
          : 'Completed "${habit.name}"',
      onUndo: () => provider.toggleTodayCompletion(habit.id),
    );
  }

  void _toggleSkipWithUndo(
    HabitsProvider provider,
    HabitEntity habit,
  ) {
    final wasSkipped = provider.isSkippedToday(habit.id);
    provider.toggleSkipToday(habit.id);
    _showUndoSnackBar(
      message: wasSkipped
          ? 'Restored "${habit.name}" for today'
          : 'Skipped "${habit.name}" for today',
      onUndo: () => provider.toggleSkipToday(habit.id),
    );
  }

  Future<void> _toggleTaskWithUndo(
    TasksProvider provider,
    TaskEntity task,
  ) async {
    final wasCompleted = task.isCompleted;
    try {
      await provider.toggleTaskCompletion(task.id);
    } catch (_) {
      if (!mounted) return;
      _showLocalSaveFailureSnackBar();
      return;
    }
    if (!mounted) return;
    _showUndoSnackBar(
      message: wasCompleted
          ? 'Reopened "${task.title}"'
          : 'Completed "${task.title}"',
      onUndo: () => provider.toggleTaskCompletion(task.id),
    );
  }

  void _showLocalSaveFailureSnackBar() {
    final c = context.appColors;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: c.surfaceElevated,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        content: Text(
          'Unable to save changes on this device. Please try again.',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Future<void> _openQuickAddSheet(
    HabitsProvider habitsProvider,
    TasksProvider tasksProvider,
  ) async {
    final c = context.appColors;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Add',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                minVerticalPadding: 12,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                leading: CircleAvatar(
                  backgroundColor: c.completion.withValues(alpha: 0.14),
                  child: Icon(Icons.repeat_rounded, color: c.completion),
                ),
                title: Text(
                  'New Habit',
                  style: GoogleFonts.plusJakartaSans(
                      color: c.textPrimary, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Recurring daily or scheduled behavior',
                  style: GoogleFonts.plusJakartaSans(
                      color: c.textSecondary, fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openAddHabit(habitsProvider);
                },
              ),
              const SizedBox(height: 6),
              ListTile(
                minVerticalPadding: 12,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                leading: CircleAvatar(
                  backgroundColor: c.accent.withValues(alpha: 0.14),
                  child: Icon(Icons.check_box_outlined, color: c.accent),
                ),
                title: Text(
                  'New Task',
                  style: GoogleFonts.plusJakartaSans(
                      color: c.textPrimary, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Actionable item with priority and optional due date',
                  style: GoogleFonts.plusJakartaSans(
                      color: c.textSecondary, fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showTaskEditorDialog(
                    context: context,
                    provider: tasksProvider,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPendingDialog(
    List<HabitEntity> pendingHabits,
    List<TaskEntity> pendingTasks,
    HabitsProvider habitsProvider,
    TasksProvider tasksProvider,
  ) async {
    final c = context.appColors;
    final totalRemaining = pendingHabits.length + pendingTasks.length;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          totalRemaining == 0
              ? 'All Caught Up! 🎉'
              : '$totalRemaining Items Remaining Today',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
          ).withEmojiFallback(),
        ),
        content: totalRemaining == 0
            ? Text(
                'You have completed every scheduled habit and task for today.',
                style: GoogleFonts.plusJakartaSans(
                  color: c.textSecondary,
                  fontSize: 13,
                ),
              )
            : SizedBox(
                width: 340,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (pendingHabits.isNotEmpty) ...[
                        Text(
                          'HABITS (${pendingHabits.length})',
                          style: GoogleFonts.plusJakartaSans(
                            color: c.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        ...pendingHabits.take(4).map(
                              (h) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  h.name,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: c.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                trailing: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    _toggleHabitWithUndo(habitsProvider, h);
                                  },
                                  child: Text(
                                    'Done',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: c.completion,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                      ],
                      if (pendingTasks.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'TASKS (${pendingTasks.length})',
                          style: GoogleFonts.plusJakartaSans(
                            color: c.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        ...pendingTasks.take(4).map(
                              (t) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  t.title,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: c.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                trailing: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    _toggleTaskWithUndo(tasksProvider, t);
                                  },
                                  child: Text(
                                    'Done',
                                    style: GoogleFonts.plusJakartaSans(
                                      color: c.accent,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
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
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Close',
              style: GoogleFonts.plusJakartaSans(
                color: c.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _buildInsight({
    required int completedHabits,
    required int totalHabits,
    required int completedTasks,
    required int totalTasks,
    required int overdueTasks,
    required HabitAnalyticsSummary analytics,
  }) {
    if (totalHabits == 0 && totalTasks == 0) {
      return 'Use Quick Add to create your first habit or daily task.';
    }
    final parts = <String>[];
    if (totalHabits > 0) {
      if (completedHabits == totalHabits) {
        parts.add('All $totalHabits habits completed today');
      } else {
        parts.add('$completedHabits of $totalHabits habits done today');
      }
    }
    if (overdueTasks > 0) {
      parts.add('$overdueTasks overdue ${overdueTasks == 1 ? 'task' : 'tasks'}');
    } else if (totalTasks > 0) {
      parts.add('$completedTasks of $totalTasks tasks done');
    }
    if (analytics.currentStreak > 0) {
      parts.add('${analytics.currentStreak}-day streak active');
    } else if (totalHabits > 0) {
      parts.add('${analytics.consistency28Days.toInt()}% 28-day consistency');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 800;
    final isTablet = screenWidth >= 800 && screenWidth < 1200;
    final isDesktop = screenWidth >= 1200;

    return Consumer2<HabitsProvider, TasksProvider>(
      builder: (context, habitsProvider, tasksProvider, _) {
        final habits = habitsProvider.habits.toList();
        final completedIds = {
          for (final h in habits)
            if (habitsProvider.isCompletedToday(h.id)) h.id,
        };
        final skippedIds = habitsProvider.skippedTodayIds;
        final completedCount = completedIds.length;
        final totalCount = habits.length;
        final completionPercent = habitsProvider.todayCompletionPercent;
        final analytics = habitsProvider.analytics;

        final todayTasks = tasksProvider.todayTasks();
        final upcomingTasks = tasksProvider.upcomingTasks();
        final completedTasksList = tasksProvider.completedTasks;
        final overdueTasks = tasksProvider.overdueTasks();
        final tasksDoneToday = tasksProvider.todayCompletedCount();
        final tasksTotalToday = tasksProvider.todayTotalCount();

        final query = _searchQuery.trim().toLowerCase();
        final filteredHabits = query.isEmpty
            ? habits
            : habits
                .where((h) =>
                    h.name.toLowerCase().contains(query) ||
                    (h.description?.toLowerCase().contains(query) ?? false) ||
                    h.frequency.toLowerCase().contains(query))
                .toList();

        List<TaskEntity> filterTasks(List<TaskEntity> src) {
          if (query.isEmpty) return src;
          return src
              .where((t) =>
                  t.title.toLowerCase().contains(query) ||
                  (t.description?.toLowerCase().contains(query) ?? false))
              .toList();
        }

        final pendingHabits = habits
            .where((h) =>
                !completedIds.contains(h.id) && !skippedIds.contains(h.id))
            .toList();
        final pendingTodayTasks =
            todayTasks.where((t) => !t.isCompleted).toList();

        final insightText = _buildInsight(
          completedHabits: completedCount,
          totalHabits: totalCount,
          completedTasks: tasksDoneToday,
          totalTasks: tasksTotalToday,
          overdueTasks: overdueTasks.length,
          analytics: analytics,
        );

        final activeProfile = context.watch<ProfileProvider?>()?.profile;
        final isLoading = habitsProvider.isLoading || tasksProvider.isLoading;
        final errorMessage =
            habitsProvider.errorMessage ?? tasksProvider.errorMessage;
        final isFirstUseEmpty = habits.isEmpty &&
            tasksProvider.tasks.isEmpty &&
            query.isEmpty;

        return Scaffold(
          backgroundColor: c.background,
          body: Row(
            children: [
              if (widget.showSidebar && !isMobile)
                  SidebarNav(
                  selectedIndex: _selectedNavIndex,
                  onItemTap: _handleSidebarTap,
                  userName: _displayName,
                  profile: activeProfile,
                ),
              Expanded(
                child: Column(
                  children: [
                    TopDashboardHeader(
                      userName: _displayName,
                      profile: activeProfile,
                      searchController: _searchController,
                      onSearchChanged: (v) =>
                          setState(() => _searchQuery = v),
                      pendingCount:
                          pendingHabits.length + pendingTodayTasks.length,
                      onNotificationsTap: () => _showPendingDialog(
                        pendingHabits,
                        pendingTodayTasks,
                        habitsProvider,
                        tasksProvider,
                      ),
                      onAddHabitTap: () =>
                          _openQuickAddSheet(habitsProvider, tasksProvider),
                      onProfileTap: () => widget.onNavigateTab?.call(3),
                    ),
                    Expanded(
                      child: isLoading
                          ? const DashboardLoadingSkeleton()
                          : errorMessage != null
                              ? _ErrorView(
                                  message: errorMessage,
                                  onRetry: () {
                                    habitsProvider.loadHabits();
                                    tasksProvider.loadTasks();
                                  },
                                )
                              : RefreshIndicator(
                                  onRefresh: () async {
                                    await habitsProvider.loadHabits();
                                    await tasksProvider.loadTasks();
                                  },
                                  color: c.completion,
                                  backgroundColor: c.surface,
                                  child: SingleChildScrollView(
                                    controller: _scrollController,
                                    physics:
                                        const AlwaysScrollableScrollPhysics(
                                      parent: BouncingScrollPhysics(),
                                    ),
                                    padding:
                                        EdgeInsets.all(isMobile ? 16 : 24),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // 0. Insight & Offline/Sync Banner (FR04)
                                        DashboardInsightBanner(
                                          insightText: insightText,
                                          syncListenable: widget.syncListenable,
                                          onRetrySync: widget.onRetrySync,
                                        ),
                                        const SizedBox(height: 18),

                                        if (isFirstUseEmpty) ...[
                                          DashboardEmptyState(
                                            onCreateHabit: () =>
                                                _openAddHabit(habitsProvider),
                                            onCreateTask: () =>
                                                showTaskEditorDialog(
                                              context: context,
                                              provider: tasksProvider,
                                            ),
                                          ),
                                          const SizedBox(height: 24),
                                        ] else ...[
                                          // 1. KPI Stats (Separate Habit & Task denominators)
                                          _buildStatsSection(
                                            isMobile,
                                            isTablet,
                                            isDesktop,
                                            completedCount,
                                            totalCount,
                                            completionPercent,
                                            tasksDoneToday,
                                            tasksTotalToday,
                                            overdueTasks.length,
                                            analytics,
                                          ),
                                          const SizedBox(height: 24),

                                          // 2. Charts
                                          Container(
                                            key: _chartsKey,
                                            child: _buildChartsSection(
                                              isMobile,
                                              isTablet,
                                              isDesktop,
                                              analytics,
                                              habitsProvider,
                                            ),
                                          ),
                                          const SizedBox(height: 24),

                                          // 3. Daily Tasks section (FR03 / FR04)
                                          TasksSectionCard(
                                            todayTasks: filterTasks(todayTasks),
                                            upcomingTasks:
                                                filterTasks(upcomingTasks),
                                            completedTasks:
                                                filterTasks(completedTasksList),
                                            overdueCount: overdueTasks.length,
                                            onToggle: (id) {
                                              final task = tasksProvider.tasks
                                                  .firstWhere(
                                                      (t) => t.id == id);
                                              _toggleTaskWithUndo(
                                                  tasksProvider, task);
                                            },
                                            onEdit: (task) =>
                                                showTaskEditorDialog(
                                              context: context,
                                              provider: tasksProvider,
                                              existingTask: task,
                                            ),
                                            onAddTask: () =>
                                                showTaskEditorDialog(
                                              context: context,
                                              provider: tasksProvider,
                                            ),
                                          ),
                                          const SizedBox(height: 24),

                                          // 4. Habits + Streaks & Goals + Activity
                                          Container(
                                            key: _habitsKey,
                                            child: _buildHabitsSection(
                                              isMobile,
                                              isTablet,
                                              isDesktop,
                                              filteredHabits,
                                              completedIds,
                                              skippedIds,
                                              completedCount,
                                              totalCount,
                                              completionPercent,
                                              analytics,
                                              habitsProvider,
                                              tasksProvider,
                                              isFiltered: query.isNotEmpty,
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── 1. Stats Section ──────────────────────────────────────────────────────

  Widget _buildStatsSection(
    bool isMobile,
    bool isTablet,
    bool isDesktop,
    int completedCount,
    int totalCount,
    double completionPercent,
    int tasksDoneToday,
    int tasksTotalToday,
    int overdueTasksCount,
    HabitAnalyticsSummary analytics,
  ) {
    final weeklySparkline = analytics.weeklyPoints
        .map((p) => p.eligibleCount == 0 ? 0.0 : (p.rate / 100.0))
        .toList();
    final taskRatio =
        tasksTotalToday == 0 ? 0.0 : (tasksDoneToday / tasksTotalToday);
    final taskSparkline = List<double>.generate(
      7,
      (i) => i == 6 ? taskRatio : taskRatio * 0.6,
    );
    final streakRatio = analytics.bestStreak == 0
        ? 0.0
        : (analytics.currentStreak / analytics.bestStreak).clamp(0.0, 1.0);
    final streakSparkline = List<double>.generate(
      7,
      (i) => i == 6 ? streakRatio : (streakRatio * ((i + 1) / 7)),
    );

    final cards = [
      StatMetricCard(
        label: "Today's Habits",
        value: '${completionPercent.toInt()}',
        unit: '%',
        change: analytics.weeklyDelta,
        subtitle: '$completedCount of $totalCount done • 7d delta',
        sparklineValues: weeklySparkline,
        icon: Icons.donut_large_rounded,
        gradient: AppColors.progressGradient,
        glowColor: AppColors.greenGlow,
        animationDelay: 50.ms,
      ),
      StatMetricCard(
        label: 'Tasks Today',
        value: '$tasksDoneToday / $tasksTotalToday',
        unit: '',
        subtitle: overdueTasksCount > 0
            ? '$overdueTasksCount overdue'
            : 'separate task target',
        sparklineValues: taskSparkline,
        icon: Icons.task_alt_rounded,
        gradient: AppColors.accentGradient,
        glowColor: AppColors.indigoGlow,
        animationDelay: 120.ms,
      ),
      StatMetricCard(
        label: 'Current Streak',
        value: '${analytics.currentStreak}',
        unit: analytics.currentStreak == 1 ? 'day' : 'days',
        subtitle: 'best: ${analytics.bestStreak} days',
        sparklineValues: streakSparkline,
        icon: Icons.local_fire_department_rounded,
        gradient: AppColors.streakGradient,
        glowColor: AppColors.orangeGlow,
        animationDelay: 190.ms,
      ),
      StatMetricCard(
        label: '28-Day Consistency',
        value: '${analytics.consistency28Days.toInt()}',
        unit: '%',
        subtitle: '${analytics.totalCompletions} total completions',
        sparklineValues: weeklySparkline,
        icon: Icons.insights_rounded,
        gradient: AppColors.progressGradient,
        glowColor: AppColors.greenGlow,
        animationDelay: 260.ms,
      ),
    ];

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: cards
            .map((c) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: c == cards.last ? 0 : 16),
                    child: c,
                  ),
                ))
            .toList(),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledFont = MediaQuery.textScalerOf(context).scale(14);
        final colCount =
            (constraints.maxWidth < 500 && scaledFont > 20) ? 1 : 2;
        const spacing = 12.0;
        final cardWidth =
            (constraints.maxWidth - (spacing * (colCount - 1))) / colCount;
        final effectiveWidth = cardWidth < 140 ? constraints.maxWidth : cardWidth;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map((c) => SizedBox(width: effectiveWidth, child: c))
              .toList(),
        );
      },
    );
  }

  // ── 2. Charts Section ─────────────────────────────────────────────────────

  Widget _buildChartsSection(
    bool isMobile,
    bool isTablet,
    bool isDesktop,
    HabitAnalyticsSummary analytics,
    HabitsProvider habitsProvider,
  ) {
    final lineChart = CompletionLineChart(
      points: analytics.weeklyPoints,
      overallRate: analytics.weeklyRate,
      delta: analytics.weeklyDelta,
      onEmptyAction: () => _openAddHabit(habitsProvider),
      onViewReport: widget.onNavigateTab != null
          ? () => widget.onNavigateTab!(2)
          : null,
    );
    final donutChart = CategoryDonutChart(
      items: analytics.breakdown,
      totalCompletions: analytics.totalCompletions,
      onEmptyAction: () => _openAddHabit(habitsProvider),
    );
    final barChart = MonthlyBarChart(
      points: analytics.monthlyPoints,
      currentMonthRate: analytics.currentMonthRate,
      delta: analytics.monthlyDelta,
      onEmptyAction: () => _openAddHabit(habitsProvider),
      onViewCalendar: widget.onNavigateTab != null
          ? () => widget.onNavigateTab!(2)
          : null,
    );

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: lineChart),
          const SizedBox(width: 16),
          Expanded(flex: 3, child: donutChart),
          const SizedBox(width: 16),
          Expanded(flex: 4, child: barChart),
        ],
      );
    } else if (isTablet) {
      return Column(
        children: [
          lineChart,
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: donutChart),
              const SizedBox(width: 16),
              Expanded(child: barChart),
            ],
          ),
        ],
      );
    } else {
      return Column(
        children: [
          lineChart,
          const SizedBox(height: 16),
          donutChart,
          const SizedBox(height: 16),
          barChart,
        ],
      );
    }
  }

  // ── 4. Habits Section ─────────────────────────────────────────────────────

  Widget _buildHabitsSection(
    bool isMobile,
    bool isTablet,
    bool isDesktop,
    List<HabitEntity> habits,
    Set<String> completedIds,
    Set<String> skippedIds,
    int completedCount,
    int totalCount,
    double completionPercent,
    HabitAnalyticsSummary analytics,
    HabitsProvider provider,
    TasksProvider tasksProvider, {
    bool isFiltered = false,
  }) {
    final milestones = HabitAnalytics.evaluateMilestones(
      summary: analytics,
      totalTasksCompleted: tasksProvider.completedTasks.length,
      todayHabitPercent: completionPercent,
      totalActiveHabits: provider.habits.length,
    );
    final unlockedMilestones = milestones.where((m) => m.isUnlocked).length;

    final habitsLayout = AdaptiveHabitsLayout(
      habits: habits,
      completedIds: completedIds,
      skippedIds: skippedIds,
      onToggle: (id) {
        final habit = provider.habits.firstWhere((h) => h.id == id);
        _toggleHabitWithUndo(provider, habit);
      },
      onSkip: (id) {
        final habit = provider.habits.firstWhere((h) => h.id == id);
        _toggleSkipWithUndo(provider, habit);
      },
      onEdit: (habit) => _openEditHabit(provider, habit),
      onTapHabit: (habit) => _openHabitDetails(provider, habit),
      onAddHabit: () => _openAddHabit(provider),
      emptyMessage: isFiltered
          ? 'No habits match "$_searchQuery".'
          : 'No habits yet. Add your first habit!',
    );

    final achievementsCard = StreakAchievementsCard(
      completedCount: completedCount,
      totalCount: totalCount,
      completionPercent: completionPercent,
      currentStreak: analytics.currentStreak,
      bestStreak: analytics.bestStreak,
      unlockedMilestones: unlockedMilestones,
      totalMilestones: milestones.length,
      onTap: _openAchievements,
    );

    final activityCard = ActivityFeedCard(
      habits: provider.habits.toList(),
      completedIds: completedIds,
      skippedIds: skippedIds,
      completionPercent: completionPercent,
      onHabitTap: (habit) => _openHabitDetails(provider, habit),
    );

    if (isDesktop) {
      return Column(
        children: [
          habitsLayout,
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: achievementsCard),
              const SizedBox(width: 16),
              Expanded(child: activityCard),
            ],
          ),
        ],
      );
    } else if (isTablet) {
      return Column(
        children: [
          habitsLayout,
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: achievementsCard),
              const SizedBox(width: 16),
              Expanded(child: activityCard),
            ],
          ),
        ],
      );
    } else {
      return Column(
        children: [
          habitsLayout,
          const SizedBox(height: 16),
          achievementsCard,
          const SizedBox(height: 16),
          activityCard,
        ],
      );
    }
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, color: c.error, size: 48),
            const SizedBox(height: 12),
            Text(
              'Unable to load dashboard',
              style: GoogleFonts.plusJakartaSans(
                color: c.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                color: c.textSecondary,
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: c.accent,
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
