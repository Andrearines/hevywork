import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/domain/exercise_stats.dart';

/// Provider for the catalog repository instance.
final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  throw UnimplementedError(
    'catalogRepositoryProvider must be overridden with a concrete CatalogRepository instance',
  );
});

/// Provider for the workout repository instance.
final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  throw UnimplementedError(
    'workoutRepositoryProvider must be overridden with a concrete WorkoutRepository instance',
  );
});

/// Provider for exercise KPIs (1RM, max load, volume, total sets).
/// Computed from the exercise's session history.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseKpisProvider = FutureProvider.family.autoDispose<ExerciseKpis, String>((
  ref,
  exerciseId,
) async {
  final repository = ref.watch(workoutRepositoryProvider);
  final history = await repository.exerciseHistory(exerciseId: exerciseId, limit: 50);
  return exerciseKpis(history);
});

/// Provider for exercise session history (paginated).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseHistoryProvider = FutureProvider.family.autoDispose<
    List<ExerciseSessionSummary>, ({String exerciseId, int offset, int limit})>((
  ref,
  params,
) async {
  final repository = ref.watch(workoutRepositoryProvider);
  return repository.exerciseHistory(
    exerciseId: params.exerciseId,
    offset: params.offset,
    limit: params.limit,
  );
});

/// Provider for exercise steps (instructions).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseStepsProvider = FutureProvider.family.autoDispose<
    Map<String, List<String>>, String>((ref, exerciseId) async {
  final repository = ref.watch(catalogRepositoryProvider);
  // Note: This uses the database directly via the catalog repository
  // In a real implementation, this would be a method on the repository
  throw UnimplementedError('exerciseStepsProvider needs repository method');
});

/// Provider for whether exercise has muscle override.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseMuscleOverrideProvider = StreamProvider.family.autoDispose<bool, String>((
  ref,
  exerciseId,
) {
  final repository = ref.watch(catalogRepositoryProvider);
  return repository.watchHasMuscleOverride(exerciseId);
});

/// Provider for effective rest seconds for an exercise.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseRestSecondsProvider = StreamProvider.family.autoDispose<int, String>((
  ref,
  exerciseId,
) {
  final repository = ref.watch(catalogRepositoryProvider);
  return repository.watchEffectiveRestSeconds(exerciseId);
});

/// Provider for exercise detail (for live updates).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseDetailProvider = StreamProvider.family.autoDispose<Exercise?, String>((
  ref,
  exerciseId,
) {
  final repository = ref.watch(catalogRepositoryProvider);
  return repository.watchExerciseById(exerciseId);
});
