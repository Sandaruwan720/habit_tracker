import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';

/// Achievements & streak milestone card — driven by real data passed in (FR08).
class StreakAchievementsCard extends StatelessWidget {
  const StreakAchievementsCard({
    super.key,
    required this.completedCount,
    required this.totalCount,
    required this.completionPercent,
    this.currentStreak = 0,
    this.bestStreak = 0,
    this.unlockedMilestones = 0,
    this.totalMilestones = 0,
    this.onTap,
  });

  final int completedCount;
  final int totalCount;
  final double completionPercent;
  final int currentStreak;
  final int bestStreak;
  final int unlockedMilestones;
  final int totalMilestones;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final achievements = [
      _AchievementData(
        title: 'Current Streak',
        subtitle: currentStreak == 1
            ? '1 day perfect streak'
            : '$currentStreak days perfect streak',
        icon: '🔥',
      ),
      _AchievementData(
        title: 'Best Streak',
        subtitle: bestStreak == 1
            ? '1 day personal best'
            : '$bestStreak days personal best',
        icon: '🏆',
      ),
      if (totalMilestones > 0)
        _AchievementData(
          title: 'Milestones',
          subtitle: '$unlockedMilestones of $totalMilestones badges unlocked',
          icon: '🎖️',
        ),
    ];

    Widget card = Semantics(
      button: onTap != null,
      label: 'Goals and achievements. Open details.',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
            boxShadow: [
              BoxShadow(
                color: c.cardShadow,
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Streaks & Goals',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (onTap != null)
                    Text(
                      'View all',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.accent,
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              ...achievements.map((item) => _AchievementTile(data: item)),

              const SizedBox(height: 8),

              // ── Today's progress ring ──────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      c.completion.withValues(alpha: 0.10),
                      c.accent.withValues(alpha: 0.10),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: totalCount == 0
                                ? 0
                                : (completionPercent / 100).clamp(0.0, 1.0),
                            strokeWidth: 5,
                            backgroundColor: c.border,
                            valueColor: AlwaysStoppedAnimation(
                              completionPercent >= 100
                                  ? c.completion
                                  : c.accent,
                            ),
                          ),
                          Text(
                            '${completionPercent.toInt()}%',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.completion,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Today's Habit Goal",
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            totalCount == 0
                                ? 'No habits scheduled today'
                                : '$completedCount of $totalCount habits done',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!reduceMotion) {
      card = card.animate().fadeIn(duration: 450.ms, delay: 380.ms);
    }
    return card;
  }
}

class _AchievementData {
  const _AchievementData({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String title;
  final String subtitle;
  final String icon;
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.data});
  final _AchievementData data;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.subtleFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.border),
            ),
            child: Center(
              child: Text(data.icon, style: const TextStyle(fontSize: 17)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                Text(
                  data.subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
        ],
      ),
    );
  }
}
