import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';
import 'app_text_styles.dart';

/// Material 3 ThemeData configuration for the Habit Tracker app.
class AppTheme {
  AppTheme._();

  static ThemeData get dark => buildDark();

  static ThemeData buildDark({Color? accent}) {
    final effectiveAccent = accent ?? AppThemeColors.dark.accent;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppThemeColors.dark.background,
      colorScheme: ColorScheme.dark(
        surface: const Color(0xFF111827),
        primary: effectiveAccent,
        secondary: AppColors.secondary,
        error: AppColors.error,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.textPrimary,
      ),
      extensions: [AppThemeColors.dark.copyWith(accent: effectiveAccent)],
      textTheme: GoogleFonts.plusJakartaSansTextTheme(
        ThemeData.dark().textTheme,
      ).apply(fontFamilyFallback: const [emojiFontFamily]),
      iconTheme: const IconThemeData(color: AppColors.textSecondary),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.textPrimary,
      ),
    );
  }

  static ThemeData get light => buildLight();

  static ThemeData buildLight({Color? accent}) {
    final effectiveAccent = accent ?? AppThemeColors.light.accent;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppThemeColors.light.background,
      colorScheme: ColorScheme.light(
        surface: const Color(0xFFFFFFFF),
        primary: effectiveAccent,
        secondary: const Color(0xFF059669),
        error: const Color(0xFFDC2626),
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: const Color(0xFF0F172A),
      ),
      extensions: [AppThemeColors.light.copyWith(accent: effectiveAccent)],
      textTheme: GoogleFonts.plusJakartaSansTextTheme(
        ThemeData.light().textTheme,
      ).apply(fontFamilyFallback: const [emojiFontFamily]),
      iconTheme: const IconThemeData(color: Color(0xFF475569)),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Color(0xFF0F172A),
      ),
    );
  }
}
