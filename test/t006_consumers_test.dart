import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/gif_cache.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/template_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_state.dart';
import 'package:hevywork/domain/custom_exercise_image.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/live_workout_view.dart';
import 'package:hevywork/ui/views/past_workout_editor_view.dart';
import 'package:hevywork/ui/views/progress_view.dart';
import 'package:hevywork/ui/widgets/exercise_picker.dart';

import 'custom_image_fixtures.dart';

const String uid = '11111111-1111-1111-1111-111111111111';

// Doble para la zona fake-async de estos tests de UI: el validador real,
// incluido el codec, se ejerce en `custom_exercise_draft_test.dart` y
// `t006_iter5_test.dart` con zona real.
Future<ValidatedCustomImage> widgetImageBytesValidator(Uint8List bytes) async =>
    (bytes: bytes, extension: 'jpg', mimeType: 'image/jpeg');

class _Storage implements MediaGateway {
  final Map<String, Uint8List> objects = {};

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    objects[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> download(String path) async => objects[path];

  @override
  Future<void> remove(String path) async => objects.remove(path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory documents;
  late _Storage storage;
  final DateTime now = DateTime(2026, 11, 30, 10);
  int resumePushes = 0;
  Completer<void>? resumeGate;
  late String preResolvedPhotoPath;

  setUpAll(() async {
    documents = await Directory.systemTemp.createTemp('t006-consumers-');
    // I/O real en zona real: dentro de `testWidgets` el fake-async bloquea
    // `File.writeAsBytes`. La ruta ya utilizable se inyecta sin I/O.
    preResolvedPhotoPath = '${documents.path}/photo-cons.jpg';
    await File(preResolvedPhotoPath)
        .writeAsBytes(validJpegImageBytes(), flush: true);
    storage = _Storage();
    localDb = AppDatabase(NativeDatabase.memory());
    syncEngine = SyncEngine(
      localDb,
      null,
      pusher: (table, op, row) async {
        resumePushes++;
        final gate = resumeGate;
        if (gate != null) await gate.future;
      },
      userIdProvider: () => uid,
      status: SyncStatusNotifier(
        imageBytesValidator: widgetImageBytesValidator,
        readImageBytes: (_) async => validJpegImageBytes(),
      ),
      clock: () => now,
    );
    fatigueRepository = FatigueRepository(localDb);
    catalogRepository = CatalogRepository(localDb);
    customExerciseRepository = CustomExerciseRepository(localDb);
    workoutRepository = WorkoutRepository(localDb);
    routineRepository = RoutineRepository(localDb, workoutRepository);
    goalRepository = GoalRepository(localDb);
    bodyMetricRepository = BodyMetricRepository(localDb);
    profileRepository = ProfileRepository(localDb);
    photoRepository = PhotoRepository(
      localDb,
      documentsDir: () async => documents,
      downloader: (remotePath) async {
        final bytes = storage.objects[remotePath];
        if (bytes == null) throw StateError('objeto no encontrado');
        return bytes;
      },
    );
    templateRepository = TemplateRepository(localDb, routineRepository);
    gifCache = GifCache();
    catalogReady = null;
  });

  tearDownAll(() async {
    await localDb.close();
    if (documents.existsSync()) documents.deleteSync(recursive: true);
  });

  setUp(() async {
    for (final table in <dynamic>[
      localDb.workoutSets,
      localDb.workoutExercises,
      localDb.workouts,
      localDb.routineSets,
      localDb.routineExercises,
      localDb.routines,
      localDb.exercisePreferences,
      localDb.progressPhotos,
      localDb.bodyMetrics,
      localDb.goals,
    ]) {
      await localDb.delete(table).go();
    }
    await (localDb.delete(
      localDb.exercises,
    )..where((t) => t.origin.equals('custom'))).go();
  });

  /// Réplica vacía + hidratación completa: exactamente lo que hace el pull.
  /// La descarga por codec se ejerce en tests de repositorio (el codec de
  /// imagen no se ejecuta dentro del fake-async de `testWidgets`); aqui se
  /// inyectan bytes ya válidos para que el custom `uploaded` tenga archivo
  /// utilizable, que es el estado que exige el contrato de bytes.
  Future<void> hydrateReplica() async {
    storage.objects['$uid/custom_cons'] = validJpegImageBytes();
    storage.objects['$uid/photo-cons.jpg'] = validJpegImageBytes();
    final sink = DefaultHydrationSink(
      db: localDb,
      imageBytesValidator: widgetImageBytesValidator,
      imageHydrator: (exerciseId, remotePath, mimeType) async {
        await (localDb.update(localDb.exercises)
              ..where((t) => t.id.equals(exerciseId)))
            .write(ExercisesCompanion(imagePath: Value(preResolvedPhotoPath)));
        return ImageHydrationResult.resolved;
      },
      // Sin I/O en fake-async: `hydrateRemotePhoto` (descarga + escritura)
      // se cubre en `t006_iter2_test.dart` con `test()` de zona real.
      photoHydrator: (photoId, remotePath) async =>
          PhotoHydrationResult.resolved(preResolvedPhotoPath),
    );
    final owner =
        (await localDb.select(localDb.localProfiles).getSingle()).localUserId;
    final stamp = now.toIso8601String();

    await sink.call(
      'custom_exercises',
      [
        {
          'id': 'custom_cons',
          'name': 'Curl predicador propio',
          'body_part': 'upper arms',
          'equipment': 'dumbbell',
          'target': 'biceps',
          'muscle_group': 'biceps',
          'secondary_muscles': ['brachialis'],
          'rest_seconds': 105,
          'image_path': '$uid/custom_cons',
          'image_mime_type': 'image/jpeg',
          'updated_at': stamp,
        },
      ],
      {'custom_cons'},
    );
    await sink.call(
      'exercise_preferences',
      [
        {
          'id': 'pref-cons',
          'exercise_id': 'bench-press',
          'rest_seconds': 135,
          'target': 'triceps',
          'muscle_group': 'triceps',
          'secondary_muscles': ['triceps'],
          'updated_at': stamp,
        },
      ],
      {'bench-press'},
    );
    await sink.call(
      'routines',
      [
        {'id': 'r-cons', 'name': 'Rutina réplica', 'updated_at': stamp},
      ],
      {'r-cons'},
    );
    await sink.call(
      'routine_exercises',
      [
        {
          'id': 're-cons',
          'routine_id': 'r-cons',
          'exercise_id': 'custom_cons',
          'order_index': 1,
          'target_sets': 3,
          'updated_at': stamp,
        },
      ],
      {'re-cons'},
    );
    await sink.call(
      'workouts',
      [
        {
          'id': 'w-cons',
          'name': 'Sesión réplica',
          'status': 'finished',
          'started_at': stamp,
          'ended_at': now.add(const Duration(hours: 1)).toIso8601String(),
          'updated_at': stamp,
        },
      ],
      {'w-cons'},
    );
    await sink.call(
      'workout_exercises',
      [
        {
          'id': 'we-cons',
          'workout_id': 'w-cons',
          'exercise_id': 'custom_cons',
          'order_index': 1,
          'rest_ends_at': now
              .add(const Duration(seconds: 60))
              .toIso8601String(),
          'rest_paused_seconds': null,
          'updated_at': stamp,
        },
      ],
      {'we-cons'},
    );
    await sink.call(
      'workout_sets',
      [
        {
          'id': 'set-cons',
          'workout_exercise_id': 'we-cons',
          'order_index': 1,
          'set_type': 'normal',
          'weight_kg': 42.5,
          'reps': 8,
          'rest_seconds': 150,
          'completed': true,
          'updated_at': stamp,
        },
      ],
      {'set-cons'},
    );
    // Sesión ACTIVA con countdown running replicado: la primera tarjeta se
    // expande por defecto y debe mostrar el módulo de descanso del custom.
    await sink.call(
      'workouts',
      [
        {
          'id': 'w-live',
          'name': 'Sesión viva',
          'status': 'active',
          'started_at': stamp,
          'updated_at': stamp,
        },
      ],
      {'w-live'},
    );
    await sink.call(
      'workout_exercises',
      [
        {
          'id': 'we-live',
          'workout_id': 'w-live',
          'exercise_id': 'custom_cons',
          'order_index': 1,
          'rest_ends_at': now
              .add(const Duration(seconds: 60))
              .toIso8601String(),
          'rest_paused_seconds': null,
          'updated_at': stamp,
        },
      ],
      {'we-live'},
    );
    await sink.call(
      'workout_sets',
      [
        {
          'id': 'set-live',
          'workout_exercise_id': 'we-live',
          'order_index': 1,
          'set_type': 'normal',
          'weight_kg': 42.5,
          'reps': 8,
          'rest_seconds': 150,
          'completed': true,
          'updated_at': stamp,
        },
      ],
      {'set-live'},
    );
    await sink.call(
      'progress_photos',
      [
        {
          'id': 'photo-cons',
          'date': '2026-11-30',
          'view': 'front',
          'path': '$uid/photo-cons.jpg',
          'created_at': stamp,
          'updated_at': stamp,
        },
      ],
      {'photo-cons'},
    );
    final photo = (await localDb.select(localDb.progressPhotos).get()).single;
    expect(photo.path, isNotEmpty);
    expect(File(photo.path).existsSync(), isTrue);
    expect(owner, isNotEmpty);
  }

  Future<void> pumpView(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('picker resuelve el custom hidratado con imagen y descanso', (
    tester,
  ) async {
    await hydrateReplica();
    final catalog = CatalogRepository(localDb);
    final exercise = await catalog.exerciseById('custom_cons');
    expect(exercise, isNotNull);
    expect(exercise!.imageUploadStatus, 'uploaded');
    expect(exercise.imageStoragePath, '$uid/custom_cons');
    expect(exercise.imagePath, preResolvedPhotoPath);
    expect(await catalog.effectiveRestSeconds('custom_cons'), 105);

    await pumpView(tester, const ExercisePicker());
    expect(find.text('Curl predicador propio'), findsWidgets);
    await unmount(tester);
  });

  testWidgets('Live muestra el custom y su countdown replicado en running', (
    tester,
  ) async {
    await hydrateReplica();
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: LiveWorkoutView(workoutId: 'w-live', clock: () => now),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Curl predicador propio'), findsWidgets);
    expect(find.text('DESCANSO · Curl predicador propio'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);
    // Controles del módulo scopeados por workoutExerciseId.
    expect(find.byKey(const Key('rest-plus-we-live')), findsOneWidget);
    expect(find.byKey(const Key('rest-pause-we-live')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets(
    'historial y rutinas representan el custom sin perder sets/cargas',
    (tester) async {
      await hydrateReplica();
      final finished = await (localDb.select(
        localDb.workouts,
      )..where((t) => t.id.equals('w-cons'))).getSingle();
      expect(finished.status, 'finished');
      final sets = await (localDb.select(
        localDb.workoutSets,
      )..where((t) => t.id.equals('set-cons'))).getSingle();
      expect(sets.weightKg, 42.5);
      expect(sets.restSeconds, 150);

      // Consumidor real de rutinas: el join resuelve el custom por nombre,
      // no solo la referencia en texto de la tabla hija.
      final routineItems = await routineRepository.routineExercises('r-cons');
      expect(routineItems, hasLength(1));
      expect(routineItems.single.item.exerciseId, 'custom_cons');
      expect(routineItems.single.exercise?.name, 'Curl predicador propio');
      expect(routineItems.single.exercise?.origin, 'custom');

      // Consumidor real de historial: el selector del editor lista el custom
      // y, al seleccionarlo, el editor representa su nombre en el borrador.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: PastWorkoutEditorView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 100));

      final addButton = find.widgetWithText(OutlinedButton, 'Añadir ejercicio');
      await tester.tap(addButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final searchField = find.descendant(
        of: find.byType(ExercisePicker),
        matching: find.byType(TextField),
      );
      expect(searchField, findsOneWidget);
      await tester.enterText(searchField, 'Curl');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Curl predicador propio'), findsWidgets);
      await tester.tap(find.text('Curl predicador propio').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Curl predicador propio'), findsWidgets);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );

  testWidgets('progreso muestra la foto hidratada con ruta local real', (
    tester,
  ) async {
    await hydrateReplica();
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: ProgressView()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    // La sección de fotos vive al final del scroll: hay que construirla.
    await tester.dragUntilVisible(
      find.text('Fotos de Progreso'),
      find.byType(CustomScrollView),
      const Offset(0, -300),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Fotos de Progreso'), findsOneWidget);
    // `_PhotoImage` consume la ruta local resuelta: FileImage, no `''`.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is FileImage,
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
    final photo = (await localDb.select(localDb.progressPhotos).get()).single;
    expect(photo.path, isNotEmpty);
    expect(File(photo.path).existsSync(), isTrue);
    expect(photo.uploadStatus, 'uploaded');
    await unmount(tester);
  });

  testWidgets(
    'resumed con el primer ciclo bloqueado en vuelo no solapa ni relanza',
    (tester) async {
      await hydrateReplica();
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HevyWorkApp()),
      );
      await tester.pumpAndSettle();
      expect(
        tester.state<State<HevyWorkApp>>(find.byType(HevyWorkApp)),
        isA<WidgetsBindingObserver>(),
      );

      await localDb
          .into(localDb.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: 'q-resume',
              operation: 'upsert',
              targetTable: 'workouts',
              payload: '{"id":"w-cons"}',
              nextAttemptAt: now,
            ),
          );
      // El pusher queda BLOQUEADO en el await: el primer ciclo sigue en
      // vuelo (`_isSyncing = true`) mientras llega la segunda señal.
      resumeGate = Completer<void>();
      addTearDown(() {
        if (!(resumeGate?.isCompleted ?? true)) resumeGate!.complete();
        resumeGate = null;
      });
      final before = resumePushes;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(resumePushes, before + 1);
      expect(
        await localDb.select(localDb.syncQueue).get(),
        isNotEmpty,
        reason: 'el push aún no confirmó: el item sigue en cola',
      );

      // Segunda señal DURANTE el vuelo: el guard anti-solape impide otro
      // ciclo y, por tanto, otro push.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(resumePushes, before + 1);

      // Se desbloquea el único ciclo: confirma su item sin relanzar nada.
      resumeGate!.complete();
      resumeGate = null;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(resumePushes, before + 1);
      expect(await localDb.select(localDb.syncQueue).get(), isEmpty);
      await unmount(tester);
    },
  );
}
