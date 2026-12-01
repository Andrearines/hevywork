import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';

void main() {
  late AppDatabase db;
  late CatalogRepository catalog;
  late String owner;
  final now = DateTime(2026, 11, 28, 12);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    catalog = CatalogRepository(db);
    owner = (await db.select(db.localProfiles).getSingle()).localUserId;
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'catalog-exercise',
            name: 'Press',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'pectorals',
            secondaryMuscles: const Value('[]'),
          ),
        );
  });

  tearDown(() => db.close());

  Future<void> seedWorkout({String status = 'finished'}) async {
    await db
        .into(db.workouts)
        .insert(
          WorkoutsCompanion.insert(
            id: 'workout',
            localUserId: owner,
            startedAt: now.subtract(const Duration(hours: 1)),
            endedAt: Value(status == 'finished' ? now : null),
            status: Value(status),
          ),
        );
    await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            id: 'workout-item',
            workoutId: 'workout',
            exerciseId: 'catalog-exercise',
            orderIndex: 1,
            restEndsAt: Value(now.add(const Duration(seconds: 75))),
          ),
        );
    await db
        .into(db.workoutSets)
        .insert(
          WorkoutSetsCompanion.insert(
            id: 'workout-set',
            workoutExerciseId: 'workout-item',
            orderIndex: 1,
            weightKg: const Value(100),
            reps: const Value(5),
            rir: const Value(2),
            completed: const Value(true),
          ),
        );
  }

  Future<void> seedRoutine() async {
    await db
        .into(db.routines)
        .insert(
          RoutinesCompanion.insert(
            id: 'routine',
            localUserId: owner,
            name: 'Rutina',
          ),
        );
    await db
        .into(db.routineExercises)
        .insert(
          RoutineExercisesCompanion.insert(
            id: 'routine-item',
            routineId: 'routine',
            exerciseId: 'catalog-exercise',
            orderIndex: 1,
          ),
        );
    await db
        .into(db.routineSets)
        .insert(
          RoutineSetsCompanion.insert(
            id: 'routine-set',
            routineExerciseId: 'routine-item',
            orderIndex: 1,
            weightKg: const Value(80),
            reps: const Value(8),
            rir: const Value(3),
          ),
        );
  }

  test(
    'workouts y rutinas proyectan músculos sin tocar sets ni timers',
    () async {
      await seedWorkout(status: 'active');
      await seedRoutine();
      final workouts = WorkoutRepository(db);
      final routines = RoutineRepository(db, workouts);
      final timerBefore = await db.select(db.workoutExercises).getSingle();
      final workoutSetBefore = await db.select(db.workoutSets).getSingle();
      final routineSetBefore = await db.select(db.routineSets).getSingle();

      await catalog.updateMuscles('catalog-exercise', target: 'biceps');

      final live = await workouts.watchExercises('workout').first;
      final routineList = await routines.watchRoutineCatalog().first;
      final routineDetail = await routines.routineExercises('routine');
      expect(live.single.exercise.target, 'biceps');
      expect(live.single.exercise.muscleGroup, 'biceps');
      expect(routineList.single.exercise.target, 'biceps');
      expect(routineDetail.single.exercise!.target, 'biceps');
      expect(live.single.item.toJson(), timerBefore.toJson());
      expect(
        (await db.select(db.workoutExercises).getSingle()).toJson(),
        timerBefore.toJson(),
      );
      expect(
        (await db.select(db.workoutSets).getSingle()).toJson(),
        workoutSetBefore.toJson(),
      );
      expect(
        (await db.select(db.routineSets).getSingle()).toJson(),
        routineSetBefore.toJson(),
      );
    },
  );

  test(
    'fatiga y zonas usan el override y vuelven al baseline al restaurar',
    () async {
      await seedWorkout();
      final fatigue = FatigueRepository(db);
      await fatigue.recalculate(now: now);
      var cache = await db.select(db.muscleFatigue).get();
      expect(cache.single.muscle, 'pectoralis_major');

      await catalog.updateMuscles('catalog-exercise', target: 'biceps');
      await fatigue.recalculate(now: now);
      cache = await db.select(db.muscleFatigue).get();
      expect(cache.single.muscle, 'biceps');
      expect(cache.single.raw, 500);
      expect((await fatigue.weeklyZoneStats(now: now)).single.muscle, 'biceps');
      expect((await db.select(db.workoutSets).getSingle()).weightKg, 100);

      await catalog.restoreMuscles('catalog-exercise');
      await fatigue.recalculate(now: now);
      cache = await db.select(db.muscleFatigue).get();
      expect(cache.single.muscle, 'pectoralis_major');
      expect(
        (await fatigue.weeklyZoneStats(now: now)).single.muscle,
        'pectoralis_major',
      );
    },
  );

  test(
    'watchFatiguePanel emite zonas efectivas al cambiar solo preferencias',
    () async {
      await seedWorkout();
      final fatigue = FatigueRepository(db);
      final expectation = expectLater(
        fatigue.watchFatiguePanel(now: now),
        emitsThrough(
          isA<FatiguePanel>().having(
            (panel) => panel.zones.map((zone) => zone.muscle),
            'zonas con override',
            contains('biceps'),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      await catalog.updateMuscles('catalog-exercise', target: 'biceps');

      await expectation;
    },
  );

  test('las metas de volumen usan el muscle_group efectivo', () async {
    await seedWorkout();
    for (final muscle in ['pectorals', 'biceps']) {
      await db
          .into(db.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'goal-$muscle',
              localUserId: owner,
              type: 'volume',
              targetValue: 1000,
              period: const Value('monthly'),
              metricRef: Value(muscle),
            ),
          );
    }
    final goals = GoalRepository(db);
    await goals.recalculate(now: now);

    expect(
      await (db.select(db.goals)
            ..where((row) => row.id.equals('goal-pectorals')))
          .getSingle()
          .then((g) => g.currentValue),
      500,
    );
    expect(
      await (db.select(db.goals)..where((row) => row.id.equals('goal-biceps')))
          .getSingle()
          .then((g) => g.currentValue),
      0,
    );

    await catalog.updateMuscles('catalog-exercise', target: 'biceps');
    await goals.recalculate(now: now);

    expect(
      await (db.select(db.goals)
            ..where((row) => row.id.equals('goal-pectorals')))
          .getSingle()
          .then((g) => g.currentValue),
      0,
    );
    expect(
      await (db.select(db.goals)..where((row) => row.id.equals('goal-biceps')))
          .getSingle()
          .then((g) => g.currentValue),
      500,
    );
  });

  for (final status in ['finished', 'active']) {
    test(
      'la tendencia usa objetivo/secundarios efectivos y restaura ($status)',
      () async {
        await seedWorkout(status: status);
        final fatigue = FatigueRepository(db);
        await fatigue.recalculate(now: now);

        Future<double> latestTrend() async {
          final panel = await fatigue.watchFatiguePanel(now: now).first;
          return panel.trend.last.value;
        }

        expect(await latestTrend(), 1.0);

        await catalog.updateMuscles(
          'catalog-exercise',
          target: 'cardiovascular system',
          secondaryMuscles: const ['biceps'],
        );
        await fatigue.recalculate(now: now);

        expect(await latestTrend(), 0.5);

        await catalog.restoreMuscles('catalog-exercise');
        await fatigue.recalculate(now: now);

        expect(await latestTrend(), 1.0);
        expect((await db.select(db.workoutSets).getSingle()).weightKg, 100);
        expect((await db.select(db.workoutSets).getSingle()).reps, 5);
      },
    );
  }

  test(
    'editar solo secundarios actualiza zonas y restaurar las revierte',
    () async {
      await seedWorkout();
      final fatigue = FatigueRepository(db);
      await fatigue.recalculate(now: now);

      await catalog.updateMuscles(
        'catalog-exercise',
        target: 'pectorals',
        secondaryMuscles: const ['biceps'],
      );
      await fatigue.recalculate(now: now);

      var zones = await fatigue.weeklyZoneStats(now: now);
      var byMuscle = {for (final zone in zones) zone.muscle: zone};
      expect(byMuscle['pectoralis_major']!.weeklyVolume, 500);
      expect(byMuscle['pectoralis_major']!.sets, 1);
      expect(byMuscle['biceps']!.weeklyVolume, 250);
      expect(byMuscle['biceps']!.sets, 1);
      expect(byMuscle['biceps']!.fatigue, 0.5);

      await catalog.restoreMuscles('catalog-exercise');
      await fatigue.recalculate(now: now);

      zones = await fatigue.weeklyZoneStats(now: now);
      byMuscle = {for (final zone in zones) zone.muscle: zone};
      expect(byMuscle.keys, ['pectoralis_major']);
      expect(byMuscle['pectoralis_major']!.weeklyVolume, 500);
      expect(byMuscle['pectoralis_major']!.sets, 1);
    },
  );
}
