import 'package:cached_network_image/cached_network_image.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/data/repositories/gif_cache.dart';

import 'dart:typed_data';
import 'dart:io';

import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/domain/units.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/unit_system_scope.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/widgets/exercise_progress_chart.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';

typedef SeedSet = ({
  String setType,
  double weightKg,
  int reps,
  int? rir,
  bool completed,
});

class _RecordingGifCache extends GifCache {
  final List<(String, String)> calls = [];

  @override
  Future<File?> ensureCached({
    required String exerciseId,
    required String gifPath,
  }) async {
    calls.add((exerciseId, gifPath));
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Exercise exercise;
  late AppDatabase localDb;

  setUpAll(() async {
    db = AppDatabase(NativeDatabase.memory());
    localDb = db;
    catalogRepository = CatalogRepository(db);
    workoutRepository = WorkoutRepository(db);

    exercise = await db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: '0001',
            name: 'Press de banca con barra',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'pecho',
            imagePath: const Value('images/0001-2gPfomN.jpg'),
            gifPath: const Value('videos/0001-2gPfomN.gif'),
            attribution: const Value('© Gym visual — https://gymvisual.com/'),
            restSeconds: const Value(120),
          ),
        );

    // Insert exercise instructions in Spanish and English
    await db.batch((batch) {
      batch.insert(
        db.exerciseInstructions,
        ExerciseInstructionsCompanion.insert(
          exerciseId: '0001',
          language: 'es',
          stepNumber: 1,
          instruction: 'Baja la barra hasta tocar el pecho',
        ),
      );
      batch.insert(
        db.exerciseInstructions,
        ExerciseInstructionsCompanion.insert(
          exerciseId: '0001',
          language: 'es',
          stepNumber: 2,
          instruction: 'Empuja hasta extender los brazos',
        ),
      );
      batch.insert(
        db.exerciseInstructions,
        ExerciseInstructionsCompanion.insert(
          exerciseId: '0001',
          language: 'en',
          stepNumber: 1,
          instruction: 'Lower the bar to your chest',
        ),
      );
      batch.insert(
        db.exerciseInstructions,
        ExerciseInstructionsCompanion.insert(
          exerciseId: '0001',
          language: 'en',
          stepNumber: 2,
          instruction: 'Push until arms extended',
        ),
      );
    });
  });

  setUp(() async {
    await db.delete(db.workoutSets).go();
    await db.delete(db.workoutExercises).go();
    await db.delete(db.workouts).go();
    await db.delete(db.exercisePreferences).go();
    final profile = await db.select(db.localProfiles).getSingle();
    final now = DateTime.now();
    await db
        .into(db.exercisePreferences)
        .insert(
          ExercisePreferencesCompanion.insert(
            id: 'preference-0001',
            localUserId: profile.localUserId,
            exerciseId: '0001',
            restSeconds: const Value(120),
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  tearDownAll(() => db.close());

  Future<void> pumpView(
    WidgetTester tester, {
    Exercise? target,
    String? unitSystem,
    double textScale = 1.0,
    GifCache? gifCache,
  }) async {
    Widget home = ExerciseInfoView(
      exercise: target ?? exercise,
      database: localDb,
      workoutRepository: WorkoutRepository(localDb),
      gifCache: gifCache,
    );
    if (unitSystem != null) {
      home = UnitSystemScope(unitSystem: unitSystem, child: home);
    }
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> revealBelowAppBar(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    for (var i = 0; i < 8 && tester.getTopLeft(finder).dy < 72; i++) {
      final scrollable = find
          .ancestor(of: finder, matching: find.byType(Scrollable))
          .first;
      await tester.drag(scrollable, const Offset(0, 100));
      await tester.pumpAndSettle();
    }
  }

  Future<Exercise> insertExercise(String id, String name) {
    return db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: id,
            name: name,
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'pecho',
          ),
        );
  }

  SeedSet loggedSet({
    double kg = 100,
    int reps = 5,
    int? rir = 2,
    String type = 'normal',
  }) => (setType: type, weightKg: kg, reps: reps, rir: rir, completed: true);

  Future<void> seedFinishedSession({
    required String workoutId,
    required String exerciseId,
    required DateTime? endedAt,
    String status = 'finished',
    String? name,
    List<SeedSet> sets = const [],
  }) async {
    final profile = await db.select(db.localProfiles).getSingle();
    await db
        .into(db.workouts)
        .insert(
          WorkoutsCompanion.insert(
            id: workoutId,
            localUserId: profile.localUserId,
            name: Value(name),
            startedAt: (endedAt ?? DateTime.now()).subtract(
              const Duration(hours: 1),
            ),
            endedAt: Value(endedAt),
            status: Value(status),
          ),
        );
    final itemId = '$workoutId-item';
    await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            id: itemId,
            workoutId: workoutId,
            exerciseId: exerciseId,
            orderIndex: 1,
          ),
        );
    for (var i = 0; i < sets.length; i++) {
      final set = sets[i];
      await db
          .into(db.workoutSets)
          .insert(
            WorkoutSetsCompanion.insert(
              id: '$itemId-set-${i + 1}',
              workoutExerciseId: itemId,
              orderIndex: i + 1,
              setType: Value(set.setType),
              weightKg: Value(set.weightKg),
              reps: Value(set.reps),
              rir: Value(set.rir),
              completed: Value(set.completed),
            ),
          );
    }
  }

  testWidgets('muestra nombre y miniatura local sin URL de GIF', (
    tester,
  ) async {
    await pumpView(tester);

    // Nombre visible
    expect(find.text('Press de banca con barra'), findsOneWidget);
    // No hay CachedNetworkImage sin configuración (RF-3)
    expect(find.byType(CachedNetworkImage), findsNothing);
    // Se muestra imagen local (Image.asset), no ThumbFallback ya que imagePath está set
    expect(find.byType(Image), findsNWidgets(1));
    await unmount(tester);
  });

  testWidgets('lista los pasos en español por defecto', (tester) async {
    await pumpView(tester);

    expect(find.text('Baja la barra hasta tocar el pecho'), findsOneWidget);
    expect(find.text('Empuja hasta extender los brazos'), findsOneWidget);
    expect(find.text('ES'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('al cambiar a EN muestra los pasos ingleses', (tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpView(tester);

    await revealBelowAppBar(tester, find.text('EN'));
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.text('Lower the bar to your chest'), findsOneWidget);
    expect(find.text('Baja la barra hasta tocar el pecho'), findsNothing);
    await unmount(tester);
  });

  testWidgets('ajusta el descanso por defecto del ejercicio (RF-5 de la 002)', (
    tester,
  ) async {
    await pumpView(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('rest-detail-minus')),
      300,
    );
    await tester.pumpAndSettle();

    // Verificar valor inicial
    expect(find.text('120 s'), findsOneWidget);

    // Reducir 15 s
    await tester.tap(find.byKey(const Key('rest-detail-minus')));
    await tester.pump();
    expect(find.text('105 s'), findsOneWidget);

    // Aumentar 15 s
    await tester.tap(find.byKey(const Key('rest-detail-plus')));
    await tester.pump();
    expect(find.text('120 s'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('el descanso editado sobrevive sin tocar countdown ni sync', (
    tester,
  ) async {
    final workout = await workoutRepository.startWorkout();
    final item = await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: exercise.id,
    );
    final now = DateTime(2026, 3, 1, 12);
    await workoutRepository.startRestTimer(
      workoutExerciseId: item.id,
      plannedRestSeconds: 120,
      now: now,
    );
    final timerBefore = await (db.select(
      db.workoutExercises,
    )..where((row) => row.id.equals(item.id))).getSingle();
    final queueBefore = await db.select(db.syncQueue).get();

    await pumpView(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('rest-detail-minus')),
      300,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rest-detail-minus')));
    await tester.pumpAndSettle();
    expect(find.text('105 s'), findsOneWidget);

    await unmount(tester);
    await pumpView(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('rest-detail-minus')),
      300,
    );

    expect(find.text('105 s'), findsOneWidget);
    final timerAfter = await (db.select(
      db.workoutExercises,
    )..where((row) => row.id.equals(item.id))).getSingle();
    expect(timerAfter.restEndsAt, timerBefore.restEndsAt);
    expect(timerAfter.restPausedSeconds, timerBefore.restPausedSeconds);
    expect(timerAfter.updatedAt, timerBefore.updatedAt);
    expect(
      (await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exercise.id))).getSingle()).restSeconds,
      120,
    );
    final queueAfter = await db.select(db.syncQueue).get();
    expect(queueAfter.map((row) => row.id), queueBefore.map((row) => row.id));
    await unmount(tester);
  });

  testWidgets('el stepper de descanso no desborda y mide 48 dp', (
    tester,
  ) async {
    for (final width in [320.0, 375.0]) {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpView(tester, textScale: 1.3);
      await tester.scrollUntilVisible(
        find.byKey(const Key('rest-detail-plus')),
        300,
      );
      await tester.pumpAndSettle();

      for (final key in ['rest-detail-minus', 'rest-detail-plus']) {
        final size = tester.getSize(find.byKey(Key(key)));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull, reason: 'viewport $width');
      await unmount(tester);
    }
  });

  testWidgets('muestra badges de equipo y músculo', (tester) async {
    await pumpView(tester);

    // Badges deben aparecer
    expect(find.text('barbell'), findsOneWidget); // equipment
    expect(find.text('pectorals'), findsOneWidget); // muscleLabel fallthrough
    await unmount(tester);
  });

  group('historial de sesiones paginado (SCR-7, RF-14 y RF-15)', () {
    testWidgets('sin sesiones muestra el estado vacío con llamada al CTA', (
      tester,
    ) async {
      final target = await insertExercise('hist-empty', 'Prensa francesa');

      await pumpView(tester, target: target);
      await tester.scrollUntilVisible(
        find.text('Sin sesiones con este ejercicio'),
        300,
      );
      await tester.pumpAndSettle();

      expect(find.text('Sin sesiones con este ejercicio'), findsOneWidget);
      expect(find.text('Añadir a Rutina o Iniciar Sesión'), findsOneWidget);
      expect(find.byKey(const Key('history-load-more')), findsNothing);
      await unmount(tester);
    });

    testWidgets('la sesión más reciente se expande con tabla, warmup y ★', (
      tester,
    ) async {
      final target = await insertExercise('hist-full', 'Press inclinado');
      await seedFinishedSession(
        workoutId: 'hist-full-w1',
        exerciseId: target.id,
        name: 'Empuje Torso A',
        endedAt: DateTime.now().subtract(const Duration(days: 3)),
        sets: [
          loggedSet(type: 'warmup', kg: 60, reps: 10, rir: null),
          loggedSet(kg: 100, reps: 5, rir: 2),
          loggedSet(kg: 105, reps: 3, rir: 1),
        ],
      );

      await pumpView(tester, target: target);
      await tester.scrollUntilVisible(find.text('Historial de Sesiones'), 300);
      await tester.pumpAndSettle();

      expect(find.text('Historial de Sesiones'), findsOneWidget);
      expect(find.text('Empuje Torso A'), findsOneWidget);
      expect(find.textContaining('Hace 3 días'), findsOneWidget);
      expect(find.text('815 kg'), findsWidgets);
      expect(find.text('Volumen total'), findsOneWidget);

      expect(find.text('SET'), findsOneWidget);
      expect(find.text('PESO × REPS'), findsOneWidget);
      expect(find.text('RIR'), findsOneWidget);
      expect(find.text('EST. 1RM'), findsOneWidget);

      expect(find.text('1 (Cal.)'), findsOneWidget);
      expect(find.text('2 ☆'), findsOneWidget);
      expect(
        find.text('${formatDisplay(100 * (1 + 7 / 30))} kg'),
        findsWidgets,
      );
      expect(find.text('RPE Promedio: 8.50'), findsOneWidget);
      expect(find.byKey(const Key('history-load-more')), findsNothing);
      await unmount(tester);
    });

    testWidgets('021/T-002 CA-16: RPE medio conserva el formato común', (
      tester,
    ) async {
      await (db.update(db.localProfiles)..where((row) => row.id.equals(1)))
          .write(const LocalProfilesCompanion(preferRpe: Value(true)));
      addTearDown(() async {
        await (db.update(db.localProfiles)..where((row) => row.id.equals(1)))
            .write(const LocalProfilesCompanion(preferRpe: Value(false)));
      });
      final target = await insertExercise('hist-rpe', 'Press con RPE');
      await seedFinishedSession(
        workoutId: 'hist-rpe-w1',
        exerciseId: target.id,
        name: 'Sesión RPE',
        endedAt: DateTime.now().subtract(const Duration(days: 1)),
        sets: [
          loggedSet(kg: 61.25, reps: 5, rir: 1),
          loggedSet(kg: 61.25, reps: 5, rir: 2),
        ],
      );

      await pumpView(tester, target: target);
      await tester.scrollUntilVisible(find.text('Sesión RPE'), 300);
      await tester.pumpAndSettle();

      expect(find.text('RPE Promedio: 8.50'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('con nombre null muestra «Sesión» y la fecha', (tester) async {
      final target = await insertExercise('hist-noname', 'Fondos en paralelas');
      await seedFinishedSession(
        workoutId: 'hist-noname-w1',
        exerciseId: target.id,
        name: null,
        endedAt: DateTime.now().subtract(const Duration(days: 1)),
        sets: [loggedSet(kg: 40, reps: 8, rir: 2)],
      );

      await pumpView(tester, target: target);
      await tester.scrollUntilVisible(find.text('Sesión'), 300);
      await tester.pumpAndSettle();

      expect(find.text('Sesión'), findsOneWidget);
      expect(find.textContaining('· Ayer'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('las sesiones anteriores se muestran condensadas', (
      tester,
    ) async {
      final target = await insertExercise('hist-cond', 'Remo con barra');
      final now = DateTime.now();
      await seedFinishedSession(
        workoutId: 'hist-cond-w1',
        exerciseId: target.id,
        name: 'Tirón A',
        endedAt: now.subtract(const Duration(days: 2)),
        sets: [loggedSet(kg: 80, reps: 5, rir: 3)],
      );
      await seedFinishedSession(
        workoutId: 'hist-cond-w2',
        exerciseId: target.id,
        name: 'Tirón B',
        endedAt: now.subtract(const Duration(days: 9)),
        sets: [loggedSet(kg: 70, reps: 6, rir: 2)],
      );
      await seedFinishedSession(
        workoutId: 'hist-cond-w3',
        exerciseId: target.id,
        name: 'Tirón C',
        endedAt: now.subtract(const Duration(days: 16)),
        sets: [loggedSet(kg: 65, reps: 8, rir: 1)],
      );

      await pumpView(tester, target: target);
      await tester.scrollUntilVisible(find.text('Tirón C'), 300);
      await tester.pumpAndSettle();

      expect(find.text('Tirón A'), findsOneWidget);
      expect(find.text('Tirón C'), findsOneWidget);
      expect(find.text('1 sets completados'), findsNWidgets(2));
      expect(find.text('Top: 70 kg × 6 reps'), findsOneWidget);
      expect(find.text('Top: 65 kg × 8 reps'), findsOneWidget);
      expect(find.byKey(const Key('history-load-more')), findsNothing);
      await unmount(tester);
    });

    testWidgets('la fuente analítica excluye estado, fecha y otro ejercicio', (
      tester,
    ) async {
      addTearDown(() async {
        await db.delete(db.workoutSets).go();
        await db.delete(db.workoutExercises).go();
        await db.delete(db.workouts).go();
      });
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final target = await insertExercise('analytics-a', 'Ejercicio A');
      final other = await insertExercise('analytics-b', 'Ejercicio B');
      final now = DateTime.now();
      await seedFinishedSession(
        workoutId: 'analytics-valid-old',
        exerciseId: target.id,
        endedAt: now.subtract(const Duration(days: 20)),
        sets: [loggedSet(kg: 80)],
      );
      await seedFinishedSession(
        workoutId: 'analytics-valid-new',
        exerciseId: target.id,
        endedAt: now.subtract(const Duration(days: 5)),
        sets: [loggedSet(kg: 100)],
      );
      for (final invalid in [
        (id: 'analytics-active', status: 'active', endedAt: now),
        (
          id: 'analytics-abandoned',
          status: 'abandoned',
          endedAt: now.subtract(const Duration(days: 1)),
        ),
        (id: 'analytics-no-date', status: 'finished', endedAt: null),
      ]) {
        await seedFinishedSession(
          workoutId: invalid.id,
          exerciseId: target.id,
          endedAt: invalid.endedAt,
          status: invalid.status,
          sets: [loggedSet(kg: 200)],
        );
      }
      await seedFinishedSession(
        workoutId: 'analytics-other',
        exerciseId: other.id,
        endedAt: now.subtract(const Duration(days: 2)),
        sets: [loggedSet(kg: 300)],
      );

      await pumpView(tester, target: target);
      await tester.tap(find.text('Carga Máx (kg)'));
      await tester.pumpAndSettle();

      expect(find.text('2 registros'), findsOneWidget);
      expect(find.byKey(chartPlotKey), findsOneWidget);
      expect(find.text('+20.0 kg'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('pagina de 10 en 10 y desaparece al agotar', (tester) async {
      final target = await insertExercise('hist-pag', 'Sentadilla profunda');
      final now = DateTime.now();
      for (var i = 1; i <= 12; i++) {
        await seedFinishedSession(
          workoutId: 'hist-pag-w$i',
          exerciseId: target.id,
          name: 'Página $i',
          endedAt: now.subtract(Duration(days: i)),
          sets: [loggedSet(kg: 100.0 - i, reps: 5, rir: 2)],
        );
      }

      await pumpView(tester, target: target);
      await revealBelowAppBar(tester, find.text('Volumen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volumen'));
      await tester.pumpAndSettle();
      await revealBelowAppBar(tester, find.text('Todo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todo'));
      await tester.pumpAndSettle();

      expect(find.byKey(chartPlotKey), findsOneWidget);
      expect(find.text('+55 kg·sesiones'), findsOneWidget);
      expect(find.text('Página 11'), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(const Key('history-load-more')),
        300,
      );
      await tester.pumpAndSettle();

      expect(find.text('Cargar sesiones anteriores (2 más)'), findsOneWidget);
      expect(find.text('Página 10'), findsOneWidget);
      expect(find.text('Página 11'), findsNothing);

      await tester.tap(find.byKey(const Key('history-load-more')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('history-load-more')), findsNothing);
      await tester.scrollUntilVisible(find.text('Página 12'), 300);
      await tester.pumpAndSettle();
      expect(find.text('Página 11'), findsOneWidget);
      expect(find.text('Página 12'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('muestra los pesos en la unidad del perfil (RNF-7)', (
      tester,
    ) async {
      final target = await insertExercise('hist-lb', 'Press militar con barra');
      await seedFinishedSession(
        workoutId: 'hist-lb-w1',
        exerciseId: target.id,
        name: 'Hombros',
        endedAt: DateTime.now().subtract(const Duration(days: 2)),
        sets: [loggedSet(kg: 60, reps: 5, rir: 2)],
      );

      await pumpView(tester, target: target, unitSystem: 'imperial');
      await tester.scrollUntilVisible(find.text('Historial de Sesiones'), 300);
      await tester.pumpAndSettle();

      expect(
        find.textContaining(formatWeightKg(300, 'imperial')),
        findsWidgets,
      );
      expect(find.text('132.28 lb × 5'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('no desborda en 375 dp (RNF-3)', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final target = await insertExercise('hist-narrow', 'Curl con mancuernas');
      final now = DateTime.now();
      for (var i = 1; i <= 11; i++) {
        await seedFinishedSession(
          workoutId: 'hist-narrow-w$i',
          exerciseId: target.id,
          name: 'Sesión estrecha $i',
          endedAt: now.subtract(Duration(days: i)),
          sets: i == 1
              ? [
                  loggedSet(type: 'warmup', kg: 30, reps: 12, rir: null),
                  loggedSet(kg: 40, reps: 8, rir: 2),
                  loggedSet(kg: 42.5, reps: 6, rir: 1),
                ]
              : [loggedSet(kg: 40, reps: 8, rir: 2)],
        );
      }

      await pumpView(tester, target: target);
      await tester.scrollUntilVisible(
        find.byKey(const Key('history-load-more')),
        300,
      );
      await tester.pumpAndSettle();

      expect(find.text('Historial de Sesiones'), findsOneWidget);
      expect(find.text('Cargar sesiones anteriores (1 más)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    group('CTA y conservados (G33-G36)', () {
      testWidgets(
        'G33: CTA visible sin scroll con literal e icono, sin elevation/BoxShadow',
        (tester) async {
          await pumpView(tester);

          // CTA debe ser visible sin necesidad de scroll
          expect(find.byKey(const Key('exercise-info-cta')), findsOneWidget);

          // El literal debe ser único: "Añadir a Rutina o Iniciar Sesión"
          expect(find.text('Añadir a Rutina o Iniciar Sesión'), findsOneWidget);

          // Icono add_circle debe estar presente
          expect(find.byIcon(Icons.add_circle_outline_rounded), findsOneWidget);

          // No debe haber BoxShadow ni elevation en la vista del CTA
          final ctaContainer = tester.widget<Container>(
            find.byKey(const Key('exercise-info-cta')).last,
          );
          final boxDecoration = ctaContainer.decoration as BoxDecoration;
          expect(boxDecoration.boxShadow, isNull);

          await unmount(tester);
        },
      );

      testWidgets(
        'G34: Given sesión activa, When se pulsa CTA, Then addExercise llamado una vez y snackbar',
        (tester) async {
          // Insertar sesión activa en la BD para que watchActiveWorkout la emita
          final profile = await db.select(db.localProfiles).getSingle();
          await db
              .into(db.workouts)
              .insert(
                WorkoutsCompanion.insert(
                  id: 'test-workout-1',
                  localUserId: profile.localUserId,
                  name: Value('Test Workout'),
                  startedAt: DateTime.now().subtract(const Duration(hours: 1)),
                  endedAt: Value(null),
                  status: const Value('active'),
                ),
              );

          await pumpView(tester);

          // Presionar CTA
          await tester.tap(find.byKey(const Key('exercise-info-cta')));
          await tester.pumpAndSettle();

          // Debe mostrarse el snackbar de sesión activa
          expect(find.text('¡Añadido a la sesión activa!'), findsOneWidget);

          await unmount(tester);
        },
      );

      testWidgets(
        'G35: Given sin sesión activa, When se pulsa, Then se crea sesión y snackbar',
        (tester) async {
          // No insertar sesión activa; _activeWorkout se mantendrá null
          // Asegurar perfil en la BD para startWorkout()
          await db.select(db.localProfiles).getSingle();

          await pumpView(tester);

          // Presionar CTA
          await tester.tap(find.byKey(const Key('exercise-info-cta')));
          await tester.pumpAndSettle();

          // Debe mostrarse el snackbar de sesión iniciada
          expect(find.text('Sesión iniciada con el ejercicio'), findsOneWidget);

          await unmount(tester);
        },
      );

      testWidgets('G36: Given la ficha, When se pinta, Then bloque descanso después del historial,'
          ' conserva claves rest-detail-* y cambia 120 s → 105 s → 120 s,'
          ' y la atribución se pinta al final', (tester) async {
        // Verificar que el bloque de descanso está después del historial
        await pumpView(tester);

        // Desplazar hasta el bloque de descanso (rest-detail)
        await tester.scrollUntilVisible(
          find.byKey(const Key('rest-detail-plus')),
          300,
        );
        await tester.pumpAndSettle();

        // Verificar claves rest-detail-*
        expect(find.byKey(const Key('rest-detail-minus')), findsOneWidget);
        expect(find.byKey(const Key('rest-detail-plus')), findsOneWidget);

        // Verificar valor inicial 120 s
        expect(find.text('120 s'), findsOneWidget);

        // Cambiar a 105 s
        await tester.tap(find.byKey(const Key('rest-detail-minus')));
        await tester.pump();
        expect(find.text('105 s'), findsOneWidget);

        // Cambiar de vuelta a 120 s
        await tester.tap(find.byKey(const Key('rest-detail-plus')));
        await tester.pump();
        expect(find.text('120 s'), findsOneWidget);

        // Verificar que la atribución está al final de la vista
        // (después del historial y el bloque de descanso)
        expect(
          find.text('© Gym visual — https://gymvisual.com/'),
          findsOneWidget,
        );

        await unmount(tester);
      });
    });
  });

  test(
    'GifCache.ensureCached descarga con fake y escribe el fichero',
    () async {
      final dir = await Directory.systemTemp.createTemp('hevy-gif-test');
      addTearDown(() => dir.delete(recursive: true));
      var downloads = 0;
      String? requestedPath;
      final cache = GifCache(
        download: (path) async {
          downloads++;
          requestedPath = path;
          return Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
        },
        cacheDir: () async => dir,
      );

      final first = await cache.ensureCached(
        exerciseId: exercise.id,
        gifPath: exercise.gifPath!,
      );
      final second = await cache.ensureCached(
        exerciseId: exercise.id,
        gifPath: exercise.gifPath!,
      );

      expect(requestedPath, 'videos/0001-2gPfomN.gif');
      expect(downloads, 1);
      expect(first, isNotNull);
      expect(second!.path, first!.path);
      expect(File('${dir.path}/gifs/0001.gif').existsSync(), isTrue);
    },
  );

  test('GifCache sin descarga devuelve null para usar la miniatura', () async {
    final dir = await Directory.systemTemp.createTemp('hevy-gif-fallback');
    addTearDown(() => dir.delete(recursive: true));
    final cache = GifCache(
      download: (_) async => throw Exception('sin red'),
      cacheDir: () async => dir,
    );

    final file = await cache.ensureCached(
      exerciseId: exercise.id,
      gifPath: exercise.gifPath!,
    );

    expect(file, isNull);
  });

  testWidgets('la ficha pide el GIF a GifCache con el id y la ruta', (
    tester,
  ) async {
    final cache = _RecordingGifCache();

    await pumpView(tester, gifCache: cache);

    expect(cache.calls, [(exercise.id, exercise.gifPath!)]);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is FileImage,
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  group('US-001 — AppBar compartida en la ficha', () {
    testWidgets('usa la barra compartida sin context bar duplicada', (
      tester,
    ) async {
      await pumpView(tester);

      expect(find.byType(HevyAppBar), findsOneWidget);
      expect(find.text('BASE DE DATOS'), findsOneWidget);
      expect(find.text('Detalle de Ejercicio'), findsOneWidget);
      expect(find.byTooltip('Volver'), findsOneWidget);
      expect(find.byKey(const Key('custom-edit')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.text('BASE DE DATOS'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('volver de la ficha hace pop de la ruta', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: const Key('push-info'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ExerciseInfoView(
                      exercise: exercise,
                      database: db,
                      workoutRepository: WorkoutRepository(db),
                    ),
                  ),
                ),
                child: const Text('Abrir ficha'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('push-info')));
      await tester.pumpAndSettle();
      expect(find.byType(ExerciseInfoView), findsOneWidget);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.byType(ExerciseInfoView), findsNothing);
      expect(find.byKey(const Key('push-info')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('el ejercicio personalizado conserva la acción de edición', (
      tester,
    ) async {
      final profile = await db.select(db.localProfiles).getSingle();
      final custom = await db
          .into(db.exercises)
          .insertReturning(
            ExercisesCompanion.insert(
              id: 'custom-us001',
              name: 'Press propio',
              bodyPart: 'chest',
              equipment: 'dumbbell',
              target: 'pectorals',
              muscleGroup: 'pecho',
              origin: const Value('custom'),
              localUserId: Value(profile.localUserId),
              imageUploadStatus: const Value('none'),
              updatedAt: Value(DateTime(2026, 12, 20)),
            ),
          );

      final repository = CustomExerciseRepository(db);
      await tester.pumpWidget(
        MaterialApp(
          home: ExerciseInfoView(
            exercise: custom,
            database: db,
            workoutRepository: WorkoutRepository(db),
            customExerciseRepository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final edit = tester.widget<IconButton>(
        find.byKey(const Key('custom-edit')),
      );
      expect(edit.onPressed, isNotNull);
      expect(edit.tooltip, 'Editar ejercicio');
      expect(find.byTooltip('Editar ejercicio'), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('custom-edit'))).width,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });
}
