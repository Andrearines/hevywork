import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart'
    show ProgressionSuggestion;
import 'package:hevywork/domain/rest_timer.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart'
    show FatiguePanel, fatigueRepositoryProvider;
import 'package:hevywork/domain/providers/routine_providers.dart'
    show routineRepositoryProvider, workoutRepositoryProvider;

/// Provider for the list of exercises in the current workout.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final liveWorkoutExercisesProvider = StreamProvider.family.autoDispose<
    List<({WorkoutExercise item, Exercise exercise})>, String>((ref, workoutId) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchExercises(workoutId);
});

/// Provider for the sets in the current workout.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final liveWorkoutSetsProvider = StreamProvider.family.autoDispose<List<WorkoutSet>, String>((
  ref,
  workoutId,
) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchSets(workoutId);
});

/// Provider for the fatigue panel (combined fatigue, zones, trend).
/// Re-exports from fatigue_providers.dart for convenience.
final liveFatiguePanelProvider = StreamProvider.autoDispose<FatiguePanel>((ref) {
  final repository = ref.watch(fatigueRepositoryProvider);
  return repository.watchFatiguePanel();
});

/// Provider for rest timer of the workout (legacy).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final workoutRestTimerProvider = StreamProvider.family.autoDispose<RestTimer, String>((
  ref,
  workoutId,
) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchWorkout(workoutId).map((workout) {
    if (workout == null) return const RestTimer();
    return RestTimer(
      endsAt: workout.restEndsAt,
      pausedRemaining: workout.restPausedSeconds == null
          ? null
          : Duration(seconds: workout.restPausedSeconds!),
    );
  });
});

/// Provider for rest timer of a specific workout exercise.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseRestTimerProvider = StreamProvider.family.autoDispose<RestTimer, String>((
  ref,
  workoutExerciseId,
) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchExercises('').asyncMap((exercises) async {
    final entry = exercises.firstWhere(
      (e) => e.item.id == workoutExerciseId,
      orElse: () => exercises.first,
    );
    return RestTimer(
      endsAt: entry.item.restEndsAt,
      pausedRemaining: entry.item.restPausedSeconds == null
          ? null
          : Duration(seconds: entry.item.restPausedSeconds!),
    );
  });
});

/// Provider for the workout detail during live workout.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final liveWorkoutProvider = StreamProvider.family.autoDispose<Workout?, String>((ref, workoutId) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchWorkout(workoutId);
});

/// Provider for progression suggestions during live workout.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final liveProgressionSuggestionsProvider = FutureProvider.family.autoDispose<
    List<ProgressionSuggestion>, String>((ref, workoutId) async {
  final repository = ref.watch(routineRepositoryProvider);
  return repository.progressionSuggestions(workoutId);
});
