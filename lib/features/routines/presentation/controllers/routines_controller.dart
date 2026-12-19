import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/domain/entities/habit_entity.dart';
import 'package:habitflow/domain/entities/habit_routine.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// Controller for managing and reordering routines and habit assignments (§9.9).
class RoutinesController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  String _requireUser() {
    final uid = ref.read(activeUserIdProvider);
    if (uid == null) {
      throw const AuthenticationFailure(
        userMessage: 'Please sign in before managing routines.',
        debugCode: 'UNAUTHENTICATED_ROUTINE_MUTATION',
      );
    }
    return uid;
  }

  Future<HabitRoutine?> createRoutine({
    required String name,
    String? description,
    RoutineTimeOfDay timeOfDay = RoutineTimeOfDay.anytime,
    int sortOrder = 0,
  }) async {
    state = const AsyncLoading();
    try {
      final userId = _requireUser();
      final created = await ref
          .read(routineLocalRepositoryProvider)
          .createRoutine(
            userId: userId,
            name: name,
            description: description,
            timeOfDay: timeOfDay,
            sortOrder: sortOrder,
          );
      state = const AsyncData(null);
      return created;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<HabitRoutine?> updateRoutine(HabitRoutine routine) async {
    state = const AsyncLoading();
    try {
      _requireUser();
      final updated = await ref
          .read(routineLocalRepositoryProvider)
          .updateRoutine(routine);
      state = const AsyncData(null);
      return updated;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> deleteRoutine(String routineId) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(routineLocalRepositoryProvider)
          .softDeleteRoutine(userId: userId, routineId: routineId);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> reorderRoutines(List<String> orderedIds) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(routineLocalRepositoryProvider)
          .reorderRoutines(userId: userId, orderedRoutineIds: orderedIds);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> reorderHabits(List<String> orderedHabitIds) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      final userId = _requireUser();
      await ref
          .read(habitLocalRepositoryProvider)
          .reorderHabits(userId: userId, orderedHabitIds: orderedHabitIds);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> assignHabitToRoutine({
    required HabitEntity habit,
    required String? routineId,
  }) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      _requireUser();
      final updated = routineId == null
          ? habit.copyWith(clearRoutineId: true)
          : habit.copyWith(routineId: routineId);
      await ref.read(habitLocalRepositoryProvider).updateHabit(updated);
    });
    state = result;
    return !result.hasError;
  }

  String? get errorMessage {
    final err = state.error;
    if (err == null) return null;
    if (err is AppFailure) return err.userMessage;
    return 'Unable to update routine.';
  }
}

final routinesControllerProvider =
    NotifierProvider<RoutinesController, AsyncValue<void>>(
      RoutinesController.new,
    );
