import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/domain/routine_overview.dart';

/// Provider for the routine repository instance.
final routineRepositoryProvider = Provider<RoutineRepository>((ref) {
  throw UnimplementedError(
    'routineRepositoryProvider must be overridden with a concrete RoutineRepository instance',
  );
});

/// Provider for the workout repository instance (needed for active workout).
final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  throw UnimplementedError(
    'workoutRepositoryProvider must be overridden with a concrete WorkoutRepository instance',
  );
});

/// Provider for the list of routines.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final routinesProvider = StreamProvider.autoDispose<List<Routine>>((ref) {
  final repository = ref.watch(routineRepositoryProvider);
  return repository.watchRoutines();
});

/// Provider for exercise counts per routine.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseCountsProvider = StreamProvider.autoDispose<Map<String, int>>((ref) {
  final repository = ref.watch(routineRepositoryProvider);
  return repository.watchExerciseCounts();
});

/// Provider for routine sets stats (volume, RIR range) per routine.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final routineSetsStatsProvider = StreamProvider.autoDispose<Map<String, RoutineSetsStats>>((ref) {
  final repository = ref.watch(routineRepositoryProvider);
  return repository.watchRoutineSetsStats();
});

/// Provider for last used date per routine.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final routineLastUsedProvider = StreamProvider.autoDispose<Map<String, DateTime>>((ref) {
  final repository = ref.watch(routineRepositoryProvider);
  return repository.watchLastUsed();
});

/// Provider for routine catalog (exercises in routines).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final routineCatalogProvider = StreamProvider.autoDispose<
    List<({RoutineExercise item, Exercise exercise})>>((ref) {
  final repository = ref.watch(routineRepositoryProvider);
  return repository.watchRoutineCatalog();
});

/// Provider for the active workout.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final activeWorkoutProvider = StreamProvider.autoDispose<Workout?>((ref) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchActiveWorkout();
});

/// Provider for finished workouts history.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final workoutHistoryProvider = StreamProvider.autoDispose<List<WorkoutSummary>>((ref) {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.watchFinishedWorkouts();
});
