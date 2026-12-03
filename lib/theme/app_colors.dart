import 'package:material_ui/material_ui.dart';

/// Centralized color palette for the Habit Tracker app.
/// Dark-mode optimized with glassmorphism-friendly surface colors.
class AppColors {
  AppColors._();

  // ── Backgrounds ────────────────────────────────────────────────────────────
  static const Color background = Color(0xFF0B0F17);
  static const Color backgroundSecondary = Color(0xFF121826);
  static const Color backgroundTertiary = Color(0xFF1E293B);
  static const Color cardBackground = Color(0xFF121826);

  // ── Glass Surfaces ─────────────────────────────────────────────────────────
  static const Color glassSurface = Color(0x14FFFFFF); // rgba(255,255,255,0.08)
  static const Color glassBorder = Color(0x0FFFFFFF);  // rgba(255,255,255,0.06)
  static const Color glassHighlight = Color(0x26FFFFFF);
  static const Color glassInner = Color(0x08FFFFFF);

  // ── Primary Accent — Indigo ────────────────────────────────────────────────
  static const Color primary = Color(0xFF6366F1);
  static const Color primaryLight = Color(0xFF818CF8);
  static const Color primaryDark = Color(0xFF4F46E5);
  static const Color accentPurple = Color(0xFF6366F1);

  // ── Secondary — Green (Progress) ──────────────────────────────────────────
  static const Color secondary = Color(0xFF22C55E);
  static const Color secondaryLight = Color(0xFF4ADE80);
  static const Color progressGreen = Color(0xFF22C55E);
  static const Color progressGreenEnd = Color(0xFF10B981);

  // ── Semantic ───────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color streakOrange = Color(0xFFF97316);
  static const Color error = Color(0xFFEF4444);
  static const Color accentCyan = Color(0xFF06B6D4);

  // ── Text ───────────────────────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textTertiary = Color(0xFF475569);

  // ── Notification Badge ─────────────────────────────────────────────────────
  static const Color notificationBadge = Color(0xFFEF4444);
  static const Color onlineStatus = Color(0xFF22C55E);

  // ── Gradients ──────────────────────────────────────────────────────────────
  static const LinearGradient avatarBorderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6366F1), Color(0xFF22C55E), Color(0xFF06B6D4)],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0B0F17), Color(0xFF121826)],
  );

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B0F17), Color(0xFF131927)],
  );

  /// Progress ring & bar gradient — green sweep
  static const LinearGradient progressGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF22C55E), Color(0xFF10B981)],
  );

  /// Indigo accent gradient
  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
  );

  /// Warm orange gradient — streak fire
  static const LinearGradient streakGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF97316), Color(0xFFEF4444)],
  );

  /// Glow color helpers (low-opacity for box shadows)
  static Color get greenGlow =>
      const Color(0xFF22C55E).withValues(alpha: 0.25);
  static Color get indigoGlow =>
      const Color(0xFF6366F1).withValues(alpha: 0.25);
  static Color get orangeGlow =>
      const Color(0xFFF97316).withValues(alpha: 0.25);

  static const RadialGradient avatarGlow = RadialGradient(
    colors: [Color(0x3D6366F1), Colors.transparent],
    radius: 0.8,
  );
}

/// Theme-aware semantic & surface tokens derived from Master Plan Section 07:
/// - Dark: background #0B0F17, surface #111827, completion teal #10B981
/// - Light: background #F8FAFC, surface #FFFFFF, deeper completion teal #059669
class AppThemeColors extends ThemeExtension<AppThemeColors> {
  const AppThemeColors({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.sidebarBackground,
    required this.border,
    required this.subtleFill,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.completion,
    required this.pending,
    required this.skipped,
    required this.error,
    required this.accent,
    required this.cardShadow,
  });

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color sidebarBackground;
  final Color border;
  final Color subtleFill;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color completion;
  final Color pending;
  final Color skipped;
  final Color error;
  final Color accent;
  final Color cardShadow;

  static const dark = AppThemeColors(
    background: Color(0xFF0B0F17),
    surface: Color(0xFF111827),
    surfaceElevated: Color(0xFF1E293B),
    sidebarBackground: Color(0xFF0D1120),
    border: Color(0x14FFFFFF),
    subtleFill: Color(0x12FFFFFF),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    completion: Color(0xFF10B981),
    pending: Color(0xFFF59E0B),
    skipped: Color(0xFF94A3B8),
    error: Color(0xFFEF4444),
    accent: Color(0xFF6366F1),
    cardShadow: Color(0x40000000),
  );

  static const light = AppThemeColors(
    background: Color(0xFFF8FAFC),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF1F5F9),
    sidebarBackground: Color(0xFFFFFFFF),
    border: Color(0xFFE2E8F0),
    subtleFill: Color(0xFFF1F5F9),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    completion: Color(0xFF059669),
    pending: Color(0xFFB45309),
    skipped: Color(0xFF64748B),
    error: Color(0xFFDC2626),
    accent: Color(0xFF4F46E5),
    cardShadow: Color(0x140F172A),
  );

  @override
  AppThemeColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? sidebarBackground,
    Color? border,
    Color? subtleFill,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? completion,
    Color? pending,
    Color? skipped,
    Color? error,
    Color? accent,
    Color? cardShadow,
  }) {
    return AppThemeColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      sidebarBackground: sidebarBackground ?? this.sidebarBackground,
      border: border ?? this.border,
      subtleFill: subtleFill ?? this.subtleFill,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      completion: completion ?? this.completion,
      pending: pending ?? this.pending,
      skipped: skipped ?? this.skipped,
      error: error ?? this.error,
      accent: accent ?? this.accent,
      cardShadow: cardShadow ?? this.cardShadow,
    );
  }

  @override
  AppThemeColors lerp(ThemeExtension<AppThemeColors>? other, double t) {
    if (other is! AppThemeColors) return this;
    return AppThemeColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      sidebarBackground:
          Color.lerp(sidebarBackground, other.sidebarBackground, t)!,
      border: Color.lerp(border, other.border, t)!,
      subtleFill: Color.lerp(subtleFill, other.subtleFill, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      completion: Color.lerp(completion, other.completion, t)!,
      pending: Color.lerp(pending, other.pending, t)!,
      skipped: Color.lerp(skipped, other.skipped, t)!,
      error: Color.lerp(error, other.error, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
    );
  }
}

extension AppThemeColorsContext on BuildContext {
  AppThemeColors get appColors =>
      Theme.of(this).extension<AppThemeColors>() ?? AppThemeColors.dark;
}
