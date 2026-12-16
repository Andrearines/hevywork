import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/domain/exercise_filter.dart';

/// Provider for the catalog repository instance.
final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  throw UnimplementedError(
    'catalogRepositoryProvider must be overridden with a concrete CatalogRepository instance',
  );
});

/// Provider for the custom exercise repository instance.
final customExerciseRepositoryProvider = Provider<CustomExerciseRepository>((
  ref,
) {
  throw UnimplementedError(
    'customExerciseRepositoryProvider must be overridden with a concrete CustomExerciseRepository instance',
  );
});

/// Provider for the full exercise catalog (1324 exercises from asset + custom).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseCatalogProvider = FutureProvider.autoDispose<List<Exercise>>((
  ref,
) {
  final repository = ref.watch(catalogRepositoryProvider);
  return repository.getAllExercises();
});

/// Provider for custom exercises only.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final customExercisesProvider = FutureProvider.autoDispose<List<Exercise>>((
  ref,
) {
  final repository = ref.watch(customExerciseRepositoryProvider);
  return repository.getAllCustomExercises();
});

/// Provider for exercise filter options (muscle groups, equipment, etc.).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final exerciseFilterOptionsProvider = FutureProvider.autoDispose<FilterOptions>(
  (ref) {
    final repository = ref.watch(catalogRepositoryProvider);
    return repository.filterOptions();
  },
);

/// Provider for searching exercises with query and filters.
/// Not autoDispose as it's used for pagination and should keep state during scroll.
final exerciseSearchProvider = FutureProvider.family
    .autoDispose<
      ExercisesPage,
      ({String query, ExerciseFilter filter, int offset, int pageSize})
    >((ref, params) {
      final repository = ref.watch(catalogRepositoryProvider);
      return repository.searchPage(
        query: params.query,
        filter: params.filter,
        offset: params.offset,
        pageSize: params.pageSize,
      );
    });
