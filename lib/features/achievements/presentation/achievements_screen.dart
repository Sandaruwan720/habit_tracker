import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:habitflow/core/constants/habit_visual_tokens.dart';
import 'package:habitflow/core/theme/app_colors.dart';
import 'package:habitflow/core/widgets/app_card.dart';
import 'package:habitflow/core/widgets/empty_state_view.dart';
import 'package:habitflow/core/widgets/section_header.dart';
import 'package:habitflow/core/widgets/status_badge.dart';
import 'package:habitflow/domain/services/gamification_engine.dart';
import 'package:habitflow/features/achievements/presentation/controllers/achievements_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Optional, non-punitive Gamification & Custom Rewards screen (§9.11).
class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  Future<void> _openCreateRewardDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final result = await showDialog<({String title, int cost})>(
      context: context,
      builder: (_) => const _CustomRewardDialog(),
    );
    if (result == null) {
      return;
    }
    await ref
        .read(achievementsControllerProvider.notifier)
        .createCustomReward(title: result.title, pointsCost: result.cost);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshotAsync = ref.watch(gamificationSnapshotProvider);
    final colors = context.flowColors;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.maxContentWidth,
          ),
          child: snapshotAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xxxl),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => AppCard(
              child: EmptyStateView(
                icon: Icons.error_outline_rounded,
                title: 'Unable to load milestones',
                description: err.toString(),
                badgeTone: StatusTone.danger,
              ),
            ),
            data: (snapshot) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: 'Optional Achievements',
                  subtitle: 'Calm, opt-in milestones and personal rewards. Missed days never deduct points or penalize your progress.',
                  trailing: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: snapshot.enabled,
                    onChanged: (v) => ref
                        .read(achievementsControllerProvider.notifier)
                        .setGamificationEnabled(v),
                    title: Text(
                      snapshot.enabled ? 'Enabled' : 'Disabled',
                      style: context.textTheme.labelLarge,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (!snapshot.enabled)
                  AppCard(
                    child: EmptyStateView(
                      icon: Icons.emoji_events_outlined,
                      title: 'Optional Rewards Are Turned Off',
                      description: 'Your core habit progress, streaks, and analytics work fully without points. Turn this on anytime if badges and personal rewards motivate you.',
                      badgeLabel: 'Zero Pressure & No Penalties',
                      badgeTone: StatusTone.brand,
                      actionLabel: 'Enable Optional Rewards',
                      onAction: () => ref
                          .read(achievementsControllerProvider.notifier)
                          .setGamificationEnabled(true),
                    ),
                  )
                else ...[
                  _LevelAndPointsCard(snapshot: snapshot),
                  const SizedBox(height: AppSpacing.lg),
                  SectionHeader(
                    title:
                        'Meaningful Badges (${snapshot.earnedBadgeCount}/${snapshot.badges.length})',
                    subtitle: 'Earned strictly from consistency milestones — never lost on rest or missed days.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _BadgesGrid(badges: snapshot.badges),
                  const SizedBox(height: AppSpacing.lg),
                  SectionHeader(
                    title: 'Personal Custom Rewards',
                    subtitle:
                        'Define motivating treats you unlock with earned points (${snapshot.availablePoints} pts available).',
                    trailing: FilledButton.tonalIcon(
                      onPressed: () => _openCreateRewardDialog(context, ref),
                      icon: const Icon(Icons.card_giftcard_outlined, size: 18),
                      label: const Text('Add Reward'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (snapshot.customRewards.isEmpty)
                    AppCard(
                      child: EmptyStateView(
                        icon: Icons.card_giftcard_outlined,
                        title: 'No custom rewards yet',
                        description: 'Add meaningful personal rewards like a slow weekend brunch or a new book to redeem with earned points.',
                        actionLabel: 'Create Custom Reward',
                        onAction: () => _openCreateRewardDialog(context, ref),
                      ),
                    )
                  else
                    Column(
                      children: snapshot.customRewards
                          .map((reward) {
                            final canClaim =
                                !reward.isClaimed &&
                                snapshot.availablePoints >= reward.pointsCost;
                            return Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.sm,
                              ),
                              child: AppCard(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          reward.title,
                                          style: context.textTheme.titleSmall,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${reward.pointsCost} points required',
                                          style: context.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.textMuted,
                                              ),
                                        ),
                                      ],
                                    ),
                                    Wrap(
                                      spacing: AppSpacing.xs,
                                      runSpacing: AppSpacing.xs,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (reward.isClaimed)
                                          const StatusBadge(
                                            label: 'Claimed',
                                            icon: Icons.check_circle_rounded,
                                            tone: StatusTone.success,
                                          )
                                        else
                                          FilledButton(
                                            onPressed: canClaim
                                                ? () => ref
                                                      .read(
                                                        achievementsControllerProvider
                                                            .notifier,
                                                      )
                                                      .claimCustomReward(reward)
                                                : null,
                                            child: Text(
                                              canClaim
                                                  ? 'Claim Reward'
                                                  : 'Need ${reward.pointsCost - snapshot.availablePoints} more pts',
                                            ),
                                          ),
                                        IconButton(
                                          tooltip: 'Remove reward',
                                          onPressed: () => ref
                                              .read(
                                                achievementsControllerProvider
                                                    .notifier,
                                              )
                                              .archiveCustomReward(reward),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          })
                          .toList(growable: false),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelAndPointsCard extends StatelessWidget {
  const _LevelAndPointsCard({required this.snapshot});

  final GamificationSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final ratio = (snapshot.pointsIntoCurrentLevel / snapshot.pointsPerLevel)
        .clamp(0.0, 1.0);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Level ${snapshot.level} • ${snapshot.levelTitle}',
                    style: context.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${snapshot.totalPoints} lifetime pts • ${snapshot.availablePoints} pts ready for rewards',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              const StatusBadge(
                label: 'Positive-only: 0 penalties',
                icon: Icons.favorite_outline_rounded,
                tone: StatusTone.success,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: colors.surfaceMuted,
              color: colors.brandAccent,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${snapshot.pointsIntoCurrentLevel} / ${snapshot.pointsPerLevel} points toward Level ${snapshot.level + 1}',
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgesGrid extends StatelessWidget {
  const _BadgesGrid({required this.badges});

  final List<EvaluatedBadgeStatus> badges;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        const spacing = AppSpacing.sm;
        final itemWidth = (constraints.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: badges
              .map((badge) {
                final def = badge.definition;
                return SizedBox(
                  width: itemWidth,
                  child: AppCard(
                    backgroundColor: badge.isEarned
                        ? colors.surface
                        : colors.surfaceMuted,
                    borderColor: badge.isEarned
                        ? colors.brandAccent
                        : colors.borderSubtle,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(
                              HabitVisualTokens.iconFor(def.iconKey),
                              color: badge.isEarned
                                  ? colors.brandAccent
                                  : colors.textMuted,
                            ),
                            StatusBadge(
                              label: badge.isEarned
                                  ? '+${def.pointsBonus} pts'
                                  : 'Locked',
                              icon: badge.isEarned
                                  ? Icons.check_circle_rounded
                                  : Icons.lock_outline_rounded,
                              tone: badge.isEarned
                                  ? StatusTone.success
                                  : StatusTone.neutral,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(def.title, style: context.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          def.description,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              })
              .toList(growable: false),
        );
      },
    );
  }
}

class _CustomRewardDialog extends StatefulWidget {
  const _CustomRewardDialog();

  @override
  State<_CustomRewardDialog> createState() => _CustomRewardDialogState();
}

class _CustomRewardDialogState extends State<_CustomRewardDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _costCtrl = TextEditingController(text: '50');

  @override
  void dispose() {
    _titleCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Personal Reward'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reward title',
                  hintText: 'e.g., Specialty coffee or movie night',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter a reward title'
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _costCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Point cost'),
                validator: (v) {
                  final parsed = int.tryParse((v ?? '').trim());
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a positive integer';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) {
              return;
            }
            Navigator.of(context).pop((
              title: _titleCtrl.text.trim(),
              cost: int.parse(_costCtrl.text.trim()),
            ));
          },
          child: const Text('Add Reward'),
        ),
      ],
    );
  }
}
