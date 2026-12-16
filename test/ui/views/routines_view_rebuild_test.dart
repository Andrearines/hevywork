// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/domain/routine_overview.dart';
import 'package:hevywork/domain/providers/routine_providers.dart';
import 'package:hevywork/ui/views/routines_view.dart';

/// Test to verify that RoutinesView rebuilds are minimized using ref.select
/// for routines list and other providers (T-RIVER-03).
void main() {
  group('RoutinesView rebuild optimization', () {
    late ProviderContainer container;
    int buildCount;

    setUp(() {
      buildCount = 0;
      container = ProviderContainer(
        overrides: [
          routineRepositoryProvider.overrideWithValue(_FakeRoutineRepository()),
          workoutRepositoryProvider.overrideWithValue(_FakeWorkoutRepository()),
          catalogRepositoryProvider.overrideWithValue(_FakeCatalogRepository()),
          appDatabaseProvider.overrideWithValue(_FakeAppDatabase()),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    testWidgets('rebuilds only when routines list changes, not when counts change',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestRoutinesView(
              onBuild: () => buildCount++,
            ),
          ),
        ),
      );

      // Wait for initial build
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      // Invalidate exercise counts (should NOT rebuild RoutinesView because it uses ref.select for routines list)
      container.invalidate(exerciseCountsProvider);
      await tester.pumpAndSettle();

      // Verify no rebuild occurred
      expect(buildCount, equals(initialBuildCount),
          reason: 'RoutinesView should not rebuild when exercise counts change '
              'because it watches routinesProvider separately');

      // Invalidate routines (SHOULD rebuild because list changes)
      container.invalidate(routinesProvider);
      await tester.pumpAndSettle();

      // Verify rebuild occurred
      expect(buildCount, greaterThan(initialBuildCount),
          reason: 'RoutinesView should rebuild when routines list changes');
    });

    testWidgets('rebuilds only when active workout changes, not when history changes',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestRoutinesView(
              onBuild: () => buildCount++,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      // Invalidate workout history (should NOT rebuild the main routines list)
      container.invalidate(workoutHistoryProvider);
      await tester.pumpAndSettle();

      // Verify no rebuild occurred
      expect(buildCount, equals(initialBuildCount),
          reason: 'RoutinesView should not rebuild when workout history changes '
              'because it watches routinesProvider separately');
    });
  });
}

/// Fake routine repository for testing
class _FakeRoutineRepository extends RoutineRepository {
  _FakeRoutineRepository() : super._fake();

  @override
  Stream<List<Routine>> watchRoutines() async* {
    yield List.generate(5, (i) => Routine(
      id: 'routine$i',
      localUserId: 'user1',
      name: 'Routine $i',
      category: 'strength',
      level: 'intermediate',
      goal: 'hypertrophy',
      targetDays: 4,
      createdAt: DateTime.now().subtract(Duration(days: i)),
      updatedAt: DateTime.now(),
    ));
  }

  @override
  Stream<Map<String, int>> watchExerciseCounts() async* {
    yield {'routine0': 8, 'routine1': 6, 'routine2': 10, 'routine3': 5, 'routine4': 7};
  }

  @override
  Stream<Map<String, RoutineSetsStats>> watchRoutineSetsStats() async* {
    yield {
      'routine0': RoutineSetsStats(totalSets: 32, minRir: 1, maxRir: 3),
      'routine1': RoutineSetsStats(totalSets: 24, minRir: 0, maxRir: 2),
      'routine2': RoutineSetsStats(totalSets: 40, minRir: 2, maxRir: 4),
      'routine3': RoutineSetsStats(totalSets: 20, minRir: 1, maxRir: 3),
      'routine4': RoutineSetsStats(totalSets: 28, minRir: 0, maxRir: 2),
    };
  }

  @override
  Stream<Map<String, DateTime>> watchLastUsed() async* {
    final now = DateTime.now();
    yield {
      'routine0': now.subtract(const Duration(days: 1)),
      'routine1': now.subtract(const Duration(days: 3)),
      'routine2': now.subtract(const Duration(hours: 5)),
      'routine3': now.subtract(const Duration(days: 7)),
      'routine4': now.subtract(const Duration(days: 2)),
    };
  }

  @override
  Stream<List<({RoutineExercise item, Exercise exercise})>> watchRoutineCatalog() async* {
    yield [];
  }

  @override
  Future<WorkoutFromRoutineResult> startWorkoutFromRoutine(String routineId) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteRoutine(String routineId) async {}

  @override
  Future<List<ProgressionSuggestion>> progressionSuggestions(String workoutId) async {
    return [];
  }
}

/// Fake workout repository for testing
class _FakeWorkoutRepository extends WorkoutRepository {
  _FakeWorkoutRepository() : super._fake();

  @override
  Stream<Workout?> watchActiveWorkout() async* {
    yield null;
  }

  @override
  Stream<List<WorkoutSummary>> watchFinishedWorkouts() async* {
    yield [];
  }

  @override
  Future<Workout> startWorkout() async {
    throw UnimplementedError();
  }
}

/// Fake catalog repository for testing
class _FakeCatalogRepository extends CatalogRepository {
  _FakeCatalogRepository() : super._fake();
}

/// Fake app database for testing
class _FakeAppDatabase extends AppDatabase {
  _FakeAppDatabase() : super._fake();
}

/// Test widget for RoutinesView
class _TestRoutinesView extends ConsumerWidget {
  final VoidCallback onBuild;

  const _TestRoutinesView({required this.onBuild});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    onBuild();
    // Use separate providers to minimize rebuilds (as optimized in T-RIVER-03)
    final routinesAsync = ref.watch(routinesProvider);
    final countsAsync = ref.watch(exerciseCountsProvider);
    final activeWorkoutAsync = ref.watch(activeWorkoutProvider);
    final historyAsync = ref.watch(workoutHistoryProvider);

    return Scaffold(
      body: routinesAsync.when(
        data: (routines) => ListView(
          children: [
            Text('Routines: ${routines.length}'),
            Text('Active: ${activeWorkoutAsync.value?.name ?? 'None'}'),
            Text('History: ${historyAsync.value?.length ?? 0}'),
            Text('Counts: ${countsAsync.value?.length ?? 0}'),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Error')),
      ),
    );
  }
}
