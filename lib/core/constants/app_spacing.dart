/// Standard layout spacing and corner radius tokens for HabitFlow.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Standard corner radius tokens for HabitFlow cards, controls, and pills.
abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;
}

/// Responsive layout breakpoints shared across Android, iOS, and Windows.
abstract final class AppBreakpoints {
  /// Width below this uses compact phone navigation (bottom bar + drawer).
  static const double tablet = 600;

  /// Width at or above this uses full Windows/desktop navigation sidebar.
  static const double desktop = 1024;

  /// Maximum readable content width inside wide desktop layouts.
  static const double maxContentWidth = 1200;
}
