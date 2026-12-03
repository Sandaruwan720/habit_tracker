import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

/// Top header bar — welcome message, live search bar, pending notifications, quick add, profile.
class TopDashboardHeader extends StatelessWidget {
  const TopDashboardHeader({
    super.key,
    required this.userName,
    required this.searchController,
    required this.onSearchChanged,
    required this.pendingCount,
    this.onNotificationsTap,
    this.onAddHabitTap,
    this.onProfileTap,
  });

  final String userName;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final int pendingCount;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onAddHabitTap;
  final VoidCallback? onProfileTap;

  static const List<String> _dayNames = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];
  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final now = DateTime.now();
    final dateStr =
        '${_dayNames[now.weekday - 1]}, ${_monthNames[now.month - 1]} ${now.day}, ${now.year}';
    final isCompact = MediaQuery.of(context).size.width < 750;

    Widget greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        RichText(
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Welcome back, ',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: isCompact ? 16 : 20,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              TextSpan(
                text: '$userName! ',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: isCompact ? 16 : 20,
                  fontWeight: FontWeight.w800,
                  color: c.completion,
                  letterSpacing: -0.3,
                ),
              ),
              TextSpan(
                text: '👋',
                style: TextStyle(
                  fontFamily: emojiFontFamily,
                  fontSize: isCompact ? 16 : 20,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          dateStr,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: c.textSecondary,
          ),
        ),
      ],
    );
    if (!reduceMotion) {
      greeting = greeting.animate().fadeIn(duration: 350.ms);
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 16 : 28,
        vertical: isCompact ? 12 : 16,
      ),
      decoration: BoxDecoration(
        color: c.background,
        border: Border(
          bottom: BorderSide(color: c.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: greeting),

              if (!isCompact) ...[
                const SizedBox(width: 20),
                SizedBox(width: 230, child: _buildSearchField(c)),
              ],

              const SizedBox(width: 10),

              // ── Shared Quick Add button (FR04) ─────────────────────────────
              if (onAddHabitTap != null) ...[
                Semantics(
                  button: true,
                  label: 'Quick Add habit or task',
                  child: Tooltip(
                    message: 'Quick Add Habit or Task',
                    child: InkWell(
                      onTap: onAddHabitTap,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 12 : 14,
                        ),
                        decoration: BoxDecoration(
                          gradient: AppColors.progressGradient,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.add_rounded,
                                size: 20, color: Colors.white),
                            if (!isCompact) ...[
                              const SizedBox(width: 6),
                              Text(
                                'Quick Add',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],

              // ── Pending items bell (48dp target) ───────────────────────────
              Semantics(
                button: true,
                label: pendingCount > 0
                    ? '$pendingCount items remaining today'
                    : 'All habits and tasks completed today',
                child: Tooltip(
                  message: pendingCount > 0
                      ? '$pendingCount items remaining today'
                      : 'All caught up today!',
                  child: InkWell(
                    onTap: onNotificationsTap,
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: c.subtleFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: c.border),
                          ),
                          child: Icon(
                            Icons.notifications_rounded,
                            size: 20,
                            color: c.textSecondary,
                          ),
                        ),
                        if (pendingCount > 0)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: c.error,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              constraints: const BoxConstraints(
                                  minWidth: 16, minHeight: 16),
                              child: Center(
                                child: Text(
                                  pendingCount > 9 ? '9+' : '$pendingCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              if (!isCompact) ...[
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'Open profile and settings for $userName',
                  child: InkWell(
                    onTap: onProfileTap,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: c.subtleFill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: const BoxDecoration(
                              gradient: AppColors.accentGradient,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                userName.isNotEmpty
                                    ? userName[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            userName,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (isCompact) ...[
            const SizedBox(height: 12),
            _buildSearchField(c),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchField(AppThemeColors c) {
    return Semantics(
      textField: true,
      label: 'Search habits and tasks',
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: c.subtleFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Center(
          child: TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: c.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'Search habits & tasks...',
              hintStyle: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: c.textMuted,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 18,
                color: c.textMuted,
              ),
              suffixIcon: searchController.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: c.textMuted,
                      ),
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              isDense: true,
            ),
          ),
        ),
      ),
    );
  }
}
