import 'package:material_ui/material_ui.dart';

/// Curated icon and color tokens for habits and categories so visuals remain
/// cohesive across Light and Dark themes.
abstract final class HabitVisualTokens {
  static const Map<String, ({IconData icon, String label})> icons = {
    'check_circle': (icon: Icons.check_circle_outline_rounded, label: 'Check'),
    'water_drop': (icon: Icons.water_drop_outlined, label: 'Hydration'),
    'directions_run': (icon: Icons.directions_run_rounded, label: 'Run'),
    'fitness_center': (icon: Icons.fitness_center_rounded, label: 'Workout'),
    'menu_book': (icon: Icons.menu_book_outlined, label: 'Reading'),
    'self_improvement': (
      icon: Icons.self_improvement_rounded,
      label: 'Mindfulness',
    ),
    'bedtime': (icon: Icons.bedtime_outlined, label: 'Sleep'),
    'edit_note': (icon: Icons.edit_note_rounded, label: 'Journal'),
    'laptop_mac': (icon: Icons.laptop_mac_rounded, label: 'Deep Work'),
    'favorite': (icon: Icons.favorite_border_rounded, label: 'Wellness'),
    'timer': (icon: Icons.timer_outlined, label: 'Focus'),
    'local_cafe': (icon: Icons.local_cafe_outlined, label: 'Caffeine'),
    'no_drinks': (icon: Icons.block_rounded, label: 'Limit / Quit'),
    'psychology': (icon: Icons.psychology_outlined, label: 'Study'),
    'savings': (icon: Icons.savings_outlined, label: 'Finance'),
    'music_note': (icon: Icons.music_note_outlined, label: 'Practice'),
  };

  static const List<({int argb, String label})> colors = [
    (argb: 0xFF0F766E, label: 'Teal'),
    (argb: 0xFF0369A1, label: 'Ocean'),
    (argb: 0xFF15803D, label: 'Emerald'),
    (argb: 0xFF4338CA, label: 'Indigo'),
    (argb: 0xFF7C3AED, label: 'Violet'),
    (argb: 0xFFB45309, label: 'Amber'),
    (argb: 0xFFBE123C, label: 'Rose'),
    (argb: 0xFF334155, label: 'Slate'),
  ];

  static IconData iconFor(String key) {
    return icons[key]?.icon ?? Icons.check_circle_outline_rounded;
  }

  static Color colorFor(int argb) => Color(argb);
}
