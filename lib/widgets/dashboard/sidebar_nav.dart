import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';

/// Left-side navigation sidebar (Master Plan Section 07).
class SidebarNav extends StatelessWidget {
  const SidebarNav({
    super.key,
    required this.selectedIndex,
    required this.onItemTap,
    required this.userName,
    this.userSubtitle = 'Active Member',
    this.onProfileTap,
  });

  final int selectedIndex;
  final void Function(int) onItemTap;
  final String userName;
  final String userSubtitle;
  final VoidCallback? onProfileTap;

  static const List<_NavItem> _items = [
    _NavItem(icon: Icons.today_rounded, label: 'Today'),
    _NavItem(icon: Icons.repeat_rounded, label: 'Habits'),
    _NavItem(icon: Icons.bar_chart_rounded, label: 'Progress'),
    _NavItem(icon: Icons.emoji_events_rounded, label: 'Goals'),
    _NavItem(icon: Icons.settings_rounded, label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    Widget logo = Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: AppColors.progressGradient,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: AppColors.greenGlow,
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Center(
              child: Text(
                'H',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HabitFlow',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  'Daily Planner',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: c.completion,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!reduceMotion) {
      logo = logo.animate().fadeIn(duration: 400.ms);
    }

    Widget profileFooter = Padding(
      padding: const EdgeInsets.all(12),
      child: Semantics(
        button: true,
        label: 'Open profile and settings for $userName',
        child: InkWell(
          onTap: onProfileTap ?? () => onItemTap(4),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.subtleFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    gradient: AppColors.accentGradient,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      Text(
                        userSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
    if (!reduceMotion) {
      profileFooter = profileFooter.animate().fadeIn(duration: 400.ms, delay: 300.ms);
    }

    return Container(
      width: 224,
      height: double.infinity,
      decoration: BoxDecoration(
        color: c.sidebarBackground,
        border: Border(
          right: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          logo,
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                final selected = index == selectedIndex;
                return _NavTile(
                  item: item,
                  selected: selected,
                  onTap: () => onItemTap(index),
                  delay: (index * 45).ms,
                  reduceMotion: reduceMotion,
                );
              },
            ),
          ),
          profileFooter,
        ],
      ),
    );
  }
}

class _NavTile extends StatefulWidget {
  const _NavTile({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.delay,
    required this.reduceMotion,
  });
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;
  final Duration delay;
  final bool reduceMotion;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    Widget tile = Semantics(
      button: true,
      selected: widget.selected,
      label: widget.item.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(11),
              child: AnimatedContainer(
                duration: widget.reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                constraints: const BoxConstraints(minHeight: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: widget.selected
                      ? c.completion.withValues(alpha: 0.14)
                      : _hovered
                          ? c.subtleFill
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: widget.selected
                        ? c.completion.withValues(alpha: 0.35)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.item.icon,
                      size: 19,
                      color: widget.selected ? c.completion : c.textMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: widget.selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color:
                              widget.selected ? c.textPrimary : c.textSecondary,
                        ),
                      ),
                    ),
                    if (widget.selected)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: c.completion,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!widget.reduceMotion) {
      tile = tile.animate().fadeIn(duration: 300.ms, delay: widget.delay).slideX(
            begin: -0.15,
            end: 0,
            duration: 300.ms,
            delay: widget.delay,
            curve: Curves.easeOutCubic,
          );
    }
    return tile;
  }
}

class _NavItem {
  const _NavItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}
