import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/app/router/app_routes.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/platform/platform_capabilities.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/configuration_banner.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:habitflow/domain/services/habit_progress_calculator.dart';
import 'package:habitflow/domain/services/local_date_service.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:habitflow/features/dashboard/presentation/widgets/habit_checkin_card.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Phase 3 Today Dashboard powered strictly by local Drift SQLite streams (§9.5).
class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(todayDashboardProvider);
    final environment = ref.watch(appEnvironmentProvider);
    final validation = ref.watch(environmentValidationProvider);
    final syncStatus = ref.watch(foundationSyncStatusProvider);
    final syncState = ref.watch(syncControllerProvider);
    final authState = ref.watch(currentAuthStateProvider);
    final canSync =
        ref.watch(remoteSyncDataSourceProvider) != null &&
        authState.isAuthenticated;
    final profileState = ref.watch(profileControllerProvider).asData?.value;
    final groupingMode = ref.watch(dashboardGroupingProvider);
    final colors = context.flowColors;
    final textTheme = context.textTheme;

    final greetingName =
        profileState?.profile?.effectiveDisplayName ??
        authState.user?.displayNameHint ??
        'HabitFlow';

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
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome, $greetingName',
                            style: textTheme.headlineMedium,
                          ),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                            _formatHeaderDate(
                              dashboardAsync.asData?.value.todayLocalDate,
                            ),
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(
                            label: syncStatus.label,
                            icon: _syncBadgeIcon(syncStatus.state),
                            tone: _syncBadgeTone(syncStatus.state),
                          ),
                          if (canSync)
                            IconButton(
                              tooltip: 'Sync now',
                              onPressed: syncState.isSyncing
                                  ? null
                                  : () => ref
                                        .read(syncControllerProvider.notifier)
                                        .syncNow(),
                              icon: syncState.isSyncing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.sync_rounded),
                            ),
                          FilledButton.icon(
                            onPressed: () => context.go(AppRoutes.newHabit),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('New Habit'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                context.go(AppRoutes.settingsProfile),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.account_circle_outlined, size: 18),
                                SizedBox(width: AppSpacing.xs),
                                Flexible(
                                  child: Text(
                                    'Edit Profile & Avatar',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (!validation.isConfigured) ...[
                    ConfigurationBanner(
                      environment: environment,
                      validation: validation,
                      onOpenSettings: () => context.go(AppRoutes.settings),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ] else if (syncStatus.state ==
                          FoundationSyncState.conflictDetected ||
                      syncStatus.state == FoundationSyncState.authExpired) ...[
                    AppCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      backgroundColor: colors.warningSoft.withValues(
                        alpha: 0.4,
                      ),
                      borderColor: colors.warning.withValues(alpha: 0.45),
                      child: Row(
                        children: [
                          Icon(
                            syncStatus.state ==
                                    FoundationSyncState.conflictDetected
                                ? Icons.merge_type_rounded
                                : Icons.lock_clock_outlined,
                            color: colors.warning,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              syncStatus.detail,
                              style: textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          OutlinedButton(
                            onPressed: () => context.go(
                              syncStatus.state ==
                                      FoundationSyncState.authExpired
                                  ? AppRoutes.login
                                  : AppRoutes.settings,
                            ),
                            child: Text(
                              syncStatus.state ==
                                      FoundationSyncState.authExpired
                                  ? 'Sign In'
                                  : 'Review',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  dashboardAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(AppSpacing.xxl),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, _) => EmptyStateView(
                      icon: Icons.error_outline_rounded,
                      title: 'Unable to load Today dashboard',
                      description: err.toString(),
                      badgeLabel: 'Local DB Error',
                      badgeTone: StatusTone.danger,
                    ),
                    data: (data) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TodaySummaryCard(data: data, isWide: isWide),
                        const SizedBox(height: AppSpacing.lg),
                        if (data.hasNoHabitsYet)
                          EmptyStateView(
                            icon: Icons.track_changes_rounded,
                            title: 'No habits yet',
                            description: 'Start with one small routine. Your habits save to SQLite on this device first and work completely offline.',
                            badgeLabel: 'Offline-First',
                            badgeIcon: Icons.offline_pin_outlined,
                            badgeTone: StatusTone.brand,
                            actionLabel: 'Create Your First Habit',
                            onAction: () => context.go(AppRoutes.newHabit),
                          )
                        else if (data.hasNoHabitsDueToday)
                          EmptyStateView(
                            icon: Icons.weekend_outlined,
                            title: 'No habits due today',
                            description:
                                'None of your active habits are scheduled for ${data.todayLocalDate}. Enjoy your scheduled rest day or manage schedules in My Habits.',
                            badgeLabel: 'Rest / Unscheduled',
                            badgeTone: StatusTone.info,
                            actionLabel: 'View My Habits',
                            onAction: () => context.go(AppRoutes.habits),
                          )
                        else ...[
                          if (data.allCompletedToday) ...[
                            AppCard(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              backgroundColor: colors.successSoft.withValues(
                                alpha: 0.45,
                              ),
                              borderColor: colors.success.withValues(
                                alpha: 0.35,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.celebration_outlined,
                                    color: colors.success,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      'All ${data.dueHabitsCount} scheduled habits completed today.',
                                      style: textTheme.titleSmall?.copyWith(
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          SectionHeader(
                            title: 'Today\'s Habits',
                            subtitle: data.insightMessage,
                            trailing: SegmentedButton<DashboardGroupingMode>(
                              segments: const [
                                ButtonSegment(
                                  value: DashboardGroupingMode.routine,
                                  label: Text('Routine'),
                                ),
                                ButtonSegment(
                                  value: DashboardGroupingMode.category,
                                  label: Text('Category'),
                                ),
                              ],
                              selected: {groupingMode},
                              onSelectionChanged: (sel) {
                                if (sel.isNotEmpty) {
                                  ref
                                      .read(dashboardGroupingProvider.notifier)
                                      .setMode(sel.first);
                                }
                              },
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          for (final section in data.groupedSections) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.xs,
                              ),
                              child: Text(
                                section.title,
                                style: textTheme.titleSmall?.copyWith(
                                  color: colors.textMuted,
                                ),
                              ),
                            ),
                            for (final eval in section.items) ...[
                              HabitCheckinCard(
                                evaluation: eval,
                                streak:
                                    data.streaksByHabitId[eval.habit.id] ??
                                    HabitStreakSummary.empty,
                                localDate: data.todayLocalDate,
                                category:
                                    data.categoriesById[eval.habit.categoryId],
                                onOpenDetail: () => context.go(
                                  AppRoutes.habitDetail(eval.habit.id),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            const SizedBox(height: AppSpacing.sm),
                          ],
                        ],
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

  static String _formatHeaderDate(String? localDate) {
    final date = localDate != null
        ? LocalDateService.parseDateOnly(localDate)
        : DateTime.now();
    return DateFormat('EEEE, MMMM d, y').format(date);
  }

  static IconData _syncBadgeIcon(FoundationSyncState state) => switch (state) {
    FoundationSyncState.syncing => Icons.sync_rounded,
    FoundationSyncState.synced => Icons.cloud_done_outlined,
    FoundationSyncState.conflictDetected => Icons.merge_type_rounded,
    FoundationSyncState.authExpired => Icons.lock_clock_outlined,
    FoundationSyncState.offlinePending => Icons.cloud_off_outlined,
    FoundationSyncState.pendingLocalChanges => Icons.outbox_outlined,
    FoundationSyncState.syncError => Icons.error_outline_rounded,
    _ => Icons.offline_pin_outlined,
  };

  static StatusTone _syncBadgeTone(FoundationSyncState state) =>
      switch (state) {
        FoundationSyncState.synced => StatusTone.success,
        FoundationSyncState.syncing => StatusTone.info,
        FoundationSyncState.conflictDetected ||
        FoundationSyncState.syncError ||
        FoundationSyncState.supabaseInitFailed => StatusTone.danger,
        FoundationSyncState.pendingLocalChanges ||
        FoundationSyncState.offlinePending ||
        FoundationSyncState.authExpired ||
        FoundationSyncState.schemaNotDeployed => StatusTone.warning,
        _ => StatusTone.brand,
      };
}

class _TodaySummaryCard extends StatelessWidget {
  const _TodaySummaryCard({required this.data, required this.isWide});

  final TodayDashboardData data;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final textTheme = context.textTheme;
    final pct = data.completionPercent.round();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 62,
                    height: 62,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: (data.completionPercent / 100).clamp(0.0, 1.0),
                          strokeWidth: 7,
                          backgroundColor: colors.surfaceMuted,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            pct == 100 && data.dueHabitsCount > 0
                                ? colors.success
                                : colors.brandAccent,
                          ),
                        ),
                        Text('$pct%', style: textTheme.titleSmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Today\'s Progress', style: textTheme.titleLarge),
                        const SizedBox(height: 2),
                        Text(
                          '${data.completedTodayCount} completed • '
                          '${data.dueHabitsCount} due • '
                          '${data.remainingTodayCount} remaining',
                          style: textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [
                  _MiniStat(
                    icon: Icons.local_fire_department_outlined,
                    label: 'Top Active Streak',
                    value: '${data.topCurrentStreak}',
                  ),
                  _MiniStat(
                    icon: Icons.emoji_events_outlined,
                    label: 'Best Streak',
                    value: '${data.bestStreakOverall}',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Text(
            'This Week Preview',
            style: textTheme.labelMedium?.copyWith(color: colors.textMuted),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final day in data.weeklyPreview)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        day.shortDayLabel,
                        style: textTheme.labelMedium?.copyWith(
                          color: day.isToday
                              ? colors.brandAccent
                              : colors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: day.isFuture
                              ? colors.surfaceMuted
                              : (day.scheduledCount > 0 &&
                                        day.completedCount >= day.scheduledCount
                                    ? colors.successSoft
                                    : (day.completedCount > 0
                                          ? colors.brandAccentSoft
                                          : colors.surfaceMuted)),
                          border: day.isToday
                              ? Border.all(color: colors.brandAccent, width: 2)
                              : null,
                        ),
                        child: Icon(
                          day.isFuture
                              ? Icons.remove_rounded
                              : (day.scheduledCount > 0 &&
                                        day.completedCount >= day.scheduledCount
                                    ? Icons.check_rounded
                                    : (day.completedCount > 0
                                          ? Icons.timelapse_rounded
                                          : Icons.circle_outlined)),
                          size: 14,
                          color: day.isFuture
                              ? colors.textMuted
                              : (day.scheduledCount > 0 &&
                                        day.completedCount >= day.scheduledCount
                                    ? colors.success
                                    : (day.completedCount > 0
                                          ? colors.brandAccent
                                          : colors.textMuted)),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: context.flowColors.brandAccent),
        const SizedBox(width: AppSpacing.xxs),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: context.textTheme.titleMedium),
            Text(label, style: context.textTheme.bodySmall),
          ],
        ),
      ],
    );
  }
}
