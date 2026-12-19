import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// Individual starter habit blueprint inside a [RoutineTemplate] (§9.9).
@immutable
class RoutineTemplateHabitSpec {
  const RoutineTemplateHabitSpec({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.habitType,
    this.behaviorDirection = BehaviorDirection.positive,
    required this.schedule,
    this.targetValue,
    this.unit,
    this.dailyLimit,
  });

  final String id;
  final String name;
  final String description;
  final String icon;
  final int color;
  final HabitType habitType;
  final BehaviorDirection behaviorDirection;
  final HabitSchedule schedule;
  final double? targetValue;
  final String? unit;
  final double? dailyLimit;
}

/// Curated routine starter template (§9.9). Applying a template always adds a
/// new routine and selected habits without overwriting existing user habits.
@immutable
class RoutineTemplate {
  const RoutineTemplate({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.timeOfDay,
    required this.accentColor,
    required this.iconKey,
    required this.habits,
  });

  final String id;
  final String name;
  final String subtitle;
  final RoutineTimeOfDay timeOfDay;
  final int accentColor;
  final String iconKey;
  final List<RoutineTemplateHabitSpec> habits;
}

/// Official starter routine templates required by §9.9:
/// Study, Fitness, Reading, Hydration, Mindfulness, and Sleep.
abstract final class RoutineTemplates {
  static const List<RoutineTemplate> all = [
    RoutineTemplate(
      id: 'study',
      name: 'Study',
      subtitle: 'Focused deep-work blocks paired with spaced recall review.',
      timeOfDay: RoutineTimeOfDay.afternoon,
      accentColor: 0xFF4338CA,
      iconKey: 'psychology',
      habits: [
        RoutineTemplateHabitSpec(
          id: 'study_focus',
          name: 'Deep Focus Study Block',
          description: 'Distraction-free session with phone on silent.',
          icon: 'timer',
          color: 0xFF4338CA,
          habitType: HabitType.duration,
          schedule: HabitSchedule.everyDay(),
          targetValue: 45,
          unit: 'min',
        ),
        RoutineTemplateHabitSpec(
          id: 'study_recall',
          name: 'Active Recall Practice',
          description: 'Summarize key concepts without looking at notes.',
          icon: 'psychology',
          color: 0xFF7C3AED,
          habitType: HabitType.boolean,
          schedule: HabitSchedule(
            type: ScheduleRuleType.selectedWeekdays,
            weekdays: [
              DateTime.monday,
              DateTime.tuesday,
              DateTime.wednesday,
              DateTime.thursday,
              DateTime.friday,
            ],
          ),
        ),
        RoutineTemplateHabitSpec(
          id: 'study_notes',
          name: 'Review & Organize Notes',
          description: 'Capture action items or flashcards from today.',
          icon: 'edit_note',
          color: 0xFF0369A1,
          habitType: HabitType.boolean,
          schedule: HabitSchedule.everyDay(),
        ),
      ],
    ),
    RoutineTemplate(
      id: 'fitness',
      name: 'Fitness',
      subtitle: 'Sustainable movement, mobility, and structured workouts.',
      timeOfDay: RoutineTimeOfDay.morning,
      accentColor: 0xFF15803D,
      iconKey: 'fitness_center',
      habits: [
        RoutineTemplateHabitSpec(
          id: 'fitness_mobility',
          name: 'Morning Mobility Stretch',
          description: 'Gentle joint mobility and core activation.',
          icon: 'directions_run',
          color: 0xFF15803D,
          habitType: HabitType.duration,
          schedule: HabitSchedule.everyDay(),
          targetValue: 10,
          unit: 'min',
        ),
        RoutineTemplateHabitSpec(
          id: 'fitness_workout',
          name: 'Structured Workout',
          description: 'Strength, cardio, or sport training session.',
          icon: 'fitness_center',
          color: 0xFF0F766E,
          habitType: HabitType.boolean,
          schedule: HabitSchedule(
            type: ScheduleRuleType.timesPerWeek,
            targetPerPeriod: 3,
          ),
        ),
        RoutineTemplateHabitSpec(
          id: 'fitness_steps',
          name: 'Daily Movement Target',
          description: 'Stay active throughout the day.',
          icon: 'directions_run',
          color: 0xFF0369A1,
          habitType: HabitType.count,
          schedule: HabitSchedule.everyDay(),
          targetValue: 8,
          unit: 'k steps',
        ),
      ],
    ),
    RoutineTemplate(
      id: 'reading',
      name: 'Reading',
      subtitle: 'Build a daily reading habit with reflective takeaways.',
      timeOfDay: RoutineTimeOfDay.evening,
      accentColor: 0xFFB45309,
      iconKey: 'menu_book',
      habits: [
        RoutineTemplateHabitSpec(
          id: 'reading_session',
          name: 'Daily Reading Time',
          description: 'Read a book or long-form article before screens.',
          icon: 'menu_book',
          color: 0xFFB45309,
          habitType: HabitType.duration,
          schedule: HabitSchedule.everyDay(),
          targetValue: 20,
          unit: 'min',
        ),
        RoutineTemplateHabitSpec(
          id: 'reading_highlight',
          name: 'Capture One Key Takeaway',
          description: 'Write one idea worth remembering.',
          icon: 'edit_note',
          color: 0xFF334155,
          habitType: HabitType.boolean,
          schedule: HabitSchedule.everyDay(),
        ),
      ],
    ),
    RoutineTemplate(
      id: 'hydration',
      name: 'Hydration',
      subtitle: 'Consistent water intake starting right after waking up.',
      timeOfDay: RoutineTimeOfDay.morning,
      accentColor: 0xFF0369A1,
      iconKey: 'water_drop',
      habits: [
        RoutineTemplateHabitSpec(
          id: 'hydration_wake',
          name: 'Morning Water Glass',
          description: 'Start the morning hydrated before caffeine.',
          icon: 'water_drop',
          color: 0xFF0369A1,
          habitType: HabitType.boolean,
          schedule: HabitSchedule.everyDay(),
        ),
        RoutineTemplateHabitSpec(
          id: 'hydration_glasses',
          name: 'Daily Water Intake',
          description: 'Track glasses of water across the day.',
          icon: 'water_drop',
          color: 0xFF0F766E,
          habitType: HabitType.count,
          schedule: HabitSchedule.everyDay(),
          targetValue: 8,
          unit: 'glasses',
        ),
      ],
    ),
    RoutineTemplate(
      id: 'mindfulness',
      name: 'Mindfulness',
      subtitle: 'Calm attention, gratitude, and intentional caffeine pacing.',
      timeOfDay: RoutineTimeOfDay.morning,
      accentColor: 0xFF0F766E,
      iconKey: 'self_improvement',
      habits: [
        RoutineTemplateHabitSpec(
          id: 'mindfulness_breathe',
          name: 'Quiet Breathing Session',
          description: 'Guided or silent breath awareness practice.',
          icon: 'self_improvement',
          color: 0xFF0F766E,
          habitType: HabitType.duration,
          schedule: HabitSchedule.everyDay(),
          targetValue: 10,
          unit: 'min',
        ),
        RoutineTemplateHabitSpec(
          id: 'mindfulness_gratitude',
          name: 'Daily Gratitude Reflection',
          description: 'Note one thing you appreciated today.',
          icon: 'favorite',
          color: 0xFFBE123C,
          habitType: HabitType.boolean,
          schedule: HabitSchedule.everyDay(),
        ),
        RoutineTemplateHabitSpec(
          id: 'mindfulness_caffeine',
          name: 'Keep Caffeine Moderate',
          description: 'Stay within your daily healthy caffeine cap.',
          icon: 'local_cafe',
          color: 0xFFB45309,
          habitType: HabitType.limit,
          behaviorDirection: BehaviorDirection.negative,
          schedule: HabitSchedule.everyDay(),
          dailyLimit: 2,
          unit: 'cups',
        ),
      ],
    ),
    RoutineTemplate(
      id: 'sleep',
      name: 'Sleep',
      subtitle: 'Evening wind-down habits protecting deep restorative rest.',
      timeOfDay: RoutineTimeOfDay.evening,
      accentColor: 0xFF334155,
      iconKey: 'bedtime',
      habits: [
        RoutineTemplateHabitSpec(
          id: 'sleep_screens',
          name: 'Digital Sunset Before Bed',
          description: 'Put away work screens 45 minutes before sleep.',
          icon: 'bedtime',
          color: 0xFF334155,
          habitType: HabitType.boolean,
          schedule: HabitSchedule.everyDay(),
        ),
        RoutineTemplateHabitSpec(
          id: 'sleep_winddown',
          name: 'Calm Wind-Down Routine',
          description: 'Dim lights, stretch, or read quietly.',
          icon: 'menu_book',
          color: 0xFF4338CA,
          habitType: HabitType.duration,
          schedule: HabitSchedule.everyDay(),
          targetValue: 15,
          unit: 'min',
        ),
      ],
    ),
  ];
}
