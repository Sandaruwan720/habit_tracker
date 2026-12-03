import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../features/habits/domain/entities/habit_entity.dart';
import '../../theme/app_colors.dart';
import 'habit_mobile_card.dart';
import 'habits_data_table.dart';

/// An adaptive layout that switches between a mobile card list,
/// a tablet grid, and a desktop data table based on available width.
class AdaptiveHabitsLayout extends StatelessWidget {
  const AdaptiveHabitsLayout({
    super.key,
    required this.habits,
    required this.completedIds,
    this.skippedIds = const {},
    required this.onToggle,
    this.onSkip,
    this.onEdit,
    this.onTapHabit,
    this.onAddHabit,
    this.emptyMessage = 'No habits yet. Add your first habit!',
  });

  final List<HabitEntity> habits;
  final Set<String> completedIds;
  final Set<String> skippedIds;
  final void Function(String id) onToggle;
  final void Function(String id)? onSkip;
  final void Function(HabitEntity habit)? onEdit;
  final void Function(HabitEntity habit)? onTapHabit;
  final VoidCallback? onAddHabit;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;

        if (width >= 760) {
          return HabitsDataTable(
            habits: habits,
            completedIds: completedIds,
            skippedIds: skippedIds,
            onToggle: onToggle,
            onSkip: onSkip,
            onEdit: onEdit,
            onTapHabit: onTapHabit,
            onAddHabit: onAddHabit,
            emptyMessage: emptyMessage,
          );
        }

        // ── Mobile / Narrow Tablet ──────────────────────────────────────────
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  "Today's Habits",
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                if (onAddHabit != null)
                  TextButton.icon(
                    onPressed: onAddHabit,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: c.completion,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(
                      'Add Habit',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (habits.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Text(
                      emptyMessage,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: c.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    if (onAddHabit != null) ...[
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: onAddHabit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.accent,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Create Habit'),
                      ),
                    ],
                  ],
                ),
              )
            else if (width < 560)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: habits.asMap().entries.map((entry) {
                  final habit = entry.value;
                  final completed = completedIds.contains(habit.id);
                  return HabitMobileCard(
                    habit: habit,
                    isCompleted: completed,
                    isSkipped: !completed && skippedIds.contains(habit.id),
                    index: entry.key,
                    onToggle: () => onToggle(habit.id),
                    onSkip: onSkip != null ? () => onSkip!(habit.id) : null,
                    onEdit: (onTapHabit ?? onEdit) != null
                        ? () => (onTapHabit ?? onEdit)!(habit)
                        : null,
                  );
                }).toList(),
              )
            else
              Wrap(
                spacing: 16,
                runSpacing: 0,
                children: habits.asMap().entries.map((entry) {
                  final habit = entry.value;
                  final completed = completedIds.contains(habit.id);
                  return SizedBox(
                    width: (width - 16) / 2,
                    child: HabitMobileCard(
                      habit: habit,
                      isCompleted: completed,
                      isSkipped: !completed && skippedIds.contains(habit.id),
                      index: entry.key,
                      onToggle: () => onToggle(habit.id),
                      onSkip: onSkip != null ? () => onSkip!(habit.id) : null,
                      onEdit: (onTapHabit ?? onEdit) != null
                          ? () => (onTapHabit ?? onEdit)!(habit)
                          : null,
                    ),
                  );
                }).toList(),
              ),
          ],
        );
      },
    );
  }
}
