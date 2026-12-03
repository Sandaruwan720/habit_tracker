import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_colors.dart';

/// Professional KPI metric card — shows value, label, optional delta badge,
/// icon, and a data-driven mini sparkline bar.
class StatMetricCard extends StatelessWidget {
  const StatMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    this.change,
    this.subtitle = 'vs last week',
    this.sparklineValues,
    required this.icon,
    required this.gradient,
    required this.glowColor,
    required this.animationDelay,
  });

  final String label;
  final String value;
  final String unit;
  final double? change; // null hides trend badge
  final String subtitle;
  /// Normalized [0.0..1.0] values derived from real records.
  final List<double>? sparklineValues;
  final IconData icon;
  final LinearGradient gradient;
  final Color glowColor;
  final Duration animationDelay;

  bool get _isPositive => (change ?? 0) >= 0;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    Widget card = Semantics(
      label: '$label: $value $unit. $subtitle',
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
            BoxShadow(
              color: glowColor.withValues(alpha: 0.12),
              blurRadius: 20,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Top row: icon + change badge ──────────────────────────────
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: gradient,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [
                      BoxShadow(
                        color: glowColor.withValues(alpha: 0.35),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                if (change != null)
                  _ChangeBadge(
                    change: change!,
                    isPositive: _isPositive,
                  ),
              ],
            ),

            const SizedBox(height: 14),

            // ── Value + unit ──────────────────────────────────────────────
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                      letterSpacing: -0.8,
                      height: 1.05,
                    ),
                  ),
                  if (unit.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.textMuted,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),

            const SizedBox(height: 6),

            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: c.textSecondary,
              ),
            ),

            const SizedBox(height: 12),

            // ── Data-driven mini sparkline ────────────────────────────────
            _MiniSparkline(
              gradient: gradient,
              values: sparklineValues,
              emptyBarColor: c.subtleFill,
            ),

            const SizedBox(height: 6),

            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                color: c.textMuted,
              ),
            ),
          ],
        ),
      ),
    );

    if (!reduceMotion) {
      card = card
          .animate()
          .fadeIn(duration: 380.ms, delay: animationDelay)
          .slideY(
            begin: 0.2,
            end: 0,
            duration: 380.ms,
            delay: animationDelay,
            curve: Curves.easeOutCubic,
          );
    }
    return card;
  }
}

class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge({required this.change, required this.isPositive});

  final double change;
  final bool isPositive;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final color = isPositive ? c.completion : c.error;
    final bg = color.withValues(alpha: 0.12);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 11,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            '${change.abs().toStringAsFixed(1)}%',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniSparkline extends StatelessWidget {
  const _MiniSparkline({
    required this.gradient,
    required this.values,
    required this.emptyBarColor,
  });

  final LinearGradient gradient;
  final List<double>? values;
  final Color emptyBarColor;

  @override
  Widget build(BuildContext context) {
    final bars = (values != null && values!.isNotEmpty)
        ? values!
        : List<double>.filled(7, 0.0);

    return SizedBox(
      height: 24,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: bars.map((raw) {
          final v = raw.clamp(0.0, 1.0);
          final isZero = v <= 0.0;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Container(
                height: isZero ? 4.0 : (4.0 + 20.0 * v),
                decoration: BoxDecoration(
                  gradient: isZero ? null : gradient,
                  color: isZero ? emptyBarColor : null,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
