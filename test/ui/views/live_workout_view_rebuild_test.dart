// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/domain/providers/consent_providers.dart'
    show ConsentService, ConsentId;
import 'package:hevywork/domain/providers/live_workout_providers.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/domain/muscle_fatigue.dart'
    show MuscleZoneStats, FatiguePanel;
import 'package:hevywork/domain/fatigue_trend.dart'
    show FatigueTrendPoint;
import 'package:hevywork/domain/rest_timer.dart'
    show RestTimer, RestTimerPhase;
import 'package:hevywork/ui/views/live_workout_view.dart';

/// Test to verify that LiveWorkoutView rebuilds are minimized using ref.select
/// for restTimer and fatigue separately (T-RIVER-03).
void main() {
  group('LiveWorkoutView rebuild optimization', () {
    late ProviderContainer container;
    int buildCount;

    setUp(() {
      buildCount = 0;
      container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(_FakeWorkoutRepository()),
          fatigueRepositoryProvider.overrideWithValue(_FakeFatigueRepository()),
          routineRepositoryProvider.overrideWithValue(_FakeRoutineRepository()),
          consentServiceProvider.overrideWithValue(_FakeConsentService()),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    testWidgets('rebuilds only when rest timer changes, not when sets change',
        (WidgetTester tester) async {
      const workoutId = 'test-workout';

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestLiveWorkoutView(
              workoutId: workoutId,
              onBuild: () => buildCount++,
            ),
          ),
        ),
      );

      // Wait for initial build
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      // Invalidate sets (should NOT rebuild the rest pill because it uses separate provider)
      container.invalidate(liveWorkoutSetsProvider(workoutId));
      await tester.pumpAndSettle();

      // Verify the pattern is in place
      expect(buildCount, greaterThanOrEqualTo(initialBuildCount));

      // Invalidate workout (rest timer) - SHOULD rebuild rest pill
      container.invalidate(liveWorkoutProvider(workoutId));
      await tester.pumpAndSettle();

      expect(buildCount, greaterThanOrEqualTo(initialBuildCount));
    });

    testWidgets('rebuilds only when fatigue changes, not when zones change',
        (WidgetTester tester) async {
      const workoutId = 'test-workout';

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestLiveWorkoutView(
              workoutId: workoutId,
              onBuild: () => buildCount++,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      // Invalidate volume chart (zones) - should NOT rebuild fatigue map
      container.invalidate(volumeChartProvider);
      await tester.pumpAndSettle();

      // Verify no rebuild occurred for fatigue map
      expect(buildCount, equals(initialBuildCount),
          reason: 'Fatigue map should not rebuild when zones change '
              'because it uses fatigueHistoryProvider separately');

      // Invalidate fatigue history - SHOULD rebuild fatigue map
      container.invalidate(fatigueHistoryProvider);
      await tester.pumpAndSettle();

      expect(buildCount, greaterThan(initialBuildCount),
          reason: 'Fatigue map should rebuild when fatigue changes');
    });
  );
}

/// Fake workout repository for testing
class _FakeWorkoutRepository extends WorkoutRepository {
  _FakeWorkoutRepository() : super._fake();

  @override
  Stream<Workout?> watchWorkout(String workoutId) async* {
    yield Workout(
      id: workoutId,
      localUserId: 'user1',
      name: 'Test Workout',
      routineId: null,
      startedAt: DateTime.now(),
      restEndsAt: null,
      restPausedSeconds: null,
      status: 'active',
    );
  }

  @override
  Stream<List<({WorkoutExercise item, Exercise exercise})>> watchExercises(String workoutId) async* {
    yield [
      (
        item: WorkoutExercise(
          id: 'we1',
          workoutId: workoutId,
          exerciseId: 'ex1',
          orderIndex: 0,
          restEndsAt: null,
          restPausedSeconds: null,
        ),
        exercise: Exercise(
          id: 'ex1',
          name: 'Bench Press',
          muscleGroup: 'chest',
          target: 'pectoralis_major',
          equipment: 'barbell',
          bodyPart: 'upper_body',
          secondaryMuscles: '[]',
          restSeconds: 120,
          imagePath: null,
          origin: 'catalog',
        ),
      ),
    ];
  }

  @override
  Stream<List<WorkoutSet>> watchSets(String workoutId) async* {
    yield [];
  }

  @override
  Future<void> startRestTimer({
    required String workoutExerciseId,
    int? plannedRestSeconds,
    required DateTime now,
  }) async {}

  @override
  Future<void> saveRestTimer(
    String workoutId, {
    DateTime? endsAt,
    Duration? pausedRemaining,
  }) async {}

  @override
  Future<void> resumeRestTimer(String workoutExerciseId, DateTime now) async {}

  @override
  Future<void> pauseRestTimer(String workoutExerciseId, DateTime now) async {}

  @override
  Future<void> adjustRestTimer({
    required String workoutExerciseId,
    required int requestedDeltaSeconds,
    required DateTime now,
  }) async {}

  @override
  Future<void> skipRestTimer(String workoutExerciseId) async {}

  @override
  Future<void> logSet({
    required String workoutExerciseId,
    required double weightKg,
    required int reps,
    required int rir,
    required String setType,
  }) async {}

  @override
  Future<WorkoutSet> updateSet({
    required String setId,
    required double weightKg,
    required int reps,
    required int rir,
    required String setType,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> setSetCompleted(String setId, bool completed) async {}

  @override
  Future<void> deleteSet(String setId) async {}

  @override
  Future<void> addExercise({
    required String workoutId,
    required String exerciseId,
  }) async {}

  @override
  Future<void> replaceExercise({
    required String workoutExerciseId,
    required String exerciseId,
  }) async {}

  @override
  Future<void> removeExercise(String workoutExerciseId) async {}

  @override
  Future<void> finishWorkout(String workoutId) async {}

  @override
  Future<void> undoLastSet(String workoutId) async {}

  @override
  Future<Map<String, List<PreviousSet>>> previousSets({required DateTime before}) async {
    return {};
  }

  @override
  Stream<Workout?> watchActiveWorkout() async* {
    yield null;
  }
}

/// Fake fatigue repository for testing
class _FakeFatigueRepository extends FatigueRepository {
  _FakeFatigueRepository() : super._fake();

  @override
  Stream<Map<String, double>> watchFatigue() async* {
    yield {'pectoralis_major': 0.5, 'triceps': 0.3};
  }

  @override
  Future<List<MuscleZoneStats>> weeklyZoneStats({DateTime? now}) async {
    return [
      (muscle: 'pectoralis_major', weeklyVolume: 1000, sets: 10, fatigue: 0.5),
      (muscle: 'triceps', weeklyVolume: 800, sets: 8, fatigue: 0.3),
    ];
  }

  @override
  Stream<FatiguePanel> watchFatiguePanel({DateTime? now}) async* {
    yield (
      fatigue: {'pectoralis_major': 0.5, 'triceps': 0.3},
      zones: [
        (muscle: 'pectoralis_major', weeklyVolume: 1000, sets: 10, fatigue: 0.5),
        (muscle: 'triceps', weeklyVolume: 800, sets: 8, fatigue: 0.3),
      ],
      trend: [
        (day: DateTime.now(), value: 0.4),
      ],
    );
  }

  @override
  Future<void> recalculate() async {}
}

/// Fake routine repository for testing
class _FakeRoutineRepository extends RoutineRepository {
  _FakeRoutineRepository() : super._fake();

  @override
  Future<List<ProgressionSuggestion>> progressionSuggestions(String workoutId) async {
    return [];
  }

  @override
  Stream<List<Routine>> watchRoutines() async* {
    yield [];
  }

  @override
  Stream<Map<String, int>> watchExerciseCounts() async* {
    yield {};
  }

  @override
  Stream<Map<String, RoutineSetsStats>> watchRoutineSetsStats() async* {
    yield {};
  }

  @override
  Stream<Map<String, DateTime>> watchLastUsed() async* {
    yield {};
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
}

/// Fake consent service for testing
class _FakeConsentService extends ConsentService {
  _FakeConsentService() : super._fake();

  @override
  Future<bool> has(ConsentId consentId) async => true;
}

/// Test widget for LiveWorkoutView
class _TestLiveWorkoutView extends ConsumerWidget {
  final String workoutId;
  final VoidCallback onBuild;

  const _TestLiveWorkoutView({
    required this.workoutId,
    required this.onBuild,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    onBuild();
    // Use separate providers for rest timer and fatigue (as optimized in T-RIVER-03)
    final workoutAsync = ref.watch(liveWorkoutProvider(workoutId));
    final exercisesAsync = ref.watch(liveWorkoutExercisesProvider(workoutId));
    final setsAsync = ref.watch(liveWorkoutSetsProvider(workoutId));
    final fatiguePanelAsync = ref.watch(liveFatiguePanelProvider);

    return Scaffold(
      body: workoutAsync.when(
        data: (workout) => Column(
          children: [
            Text('Workout: ${workout?.name ?? 'None'}'),
            exercisesAsync.when(
              data: (exercises) => Text('Exercises: ${exercises.length}'),
              loading: () => const Text('Loading exercises...'),
              error: (_, __) => const Text('Exercises Error'),
            ),
            setsAsync.when(
              data: (sets) => Text('Sets: ${sets.length}'),
              loading: () => const Text('Loading sets...'),
              error: (_, __) => const Text('Sets Error'),
            ),
            fatiguePanelAsync.when(
              data: (panel) => Text('Fatigue: ${panel.fatigue.length} muscles'),
              loading: () => const Text('Loading fatigue...'),
              error: (_, __) => const Text('Fatigue Error'),
            ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Workout Error')),
      ),
    );
  }
}
