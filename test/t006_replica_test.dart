import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart'
    show PhotoCycleResult, PhotoRepository;
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_outbox.dart';
import 'package:hevywork/data/sync/sync_records.dart';

import 'custom_image_fixtures.dart';

const String userA = '11111111-1111-1111-1111-111111111111';
const String userB = '22222222-2222-2222-2222-222222222222';

class SharedRemote {
  final Map<String, List<Map<String, dynamic>>> rows = {};
  final List<Map<String, dynamic>> pushes = [];
  String currentUser = userA;
  final Set<String> failingPages = {};

  Future<void> push(String table, String op, Map<String, dynamic> row) async {
    pushes.add({'table': table, 'op': op, ...row});
    final list = rows.putIfAbsent(table, () => <Map<String, dynamic>>[]);
    if (op == 'delete') {
      list.removeWhere(
        (r) =>
            r['id'] == row['id'] ||
            (table == 'exercise_preferences' &&
                r['exercise_id'] == row['exercise_id'] &&
                r['user_id'] == row['user_id']),
      );
      return;
    }
    list.removeWhere(
      (r) =>
          r['user_id'] == row['user_id'] &&
          (table == 'exercise_preferences'
              ? r['exercise_id'] == row['exercise_id']
              : r['id'] == row['id']),
    );
    list.add(Map<String, dynamic>.from(row));
  }

  Future<List<Map<String, dynamic>>> fetch(
    String table,
    int offset,
    int limit,
  ) async {
    if (failingPages.contains(table)) throw Exception('página incompleta');
    final visible = (rows[table] ?? const <Map<String, dynamic>>[])
        .where((r) => r['user_id'] == currentUser || r['id'] == currentUser)
        .toList();
    return visible.skip(offset).take(limit).toList();
  }
}

class SharedStorage implements MediaGateway {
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
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase dbA;
  late AppDatabase dbB;
  late SharedRemote remote;
  late SharedStorage storage;
  late Directory documentsA;
  late Directory documentsB;
  late DateTime now;
  late SyncEngine engineA;
  late SyncEngine engineSameAccount;
  late SyncEngine engineB;

  final List<String> tables = syncEntityOrder;

  Future<SyncEngine> buildEngine(
    AppDatabase db,
    String userId,
    Directory documents,
  ) async {
    final media = CustomExerciseMediaService(
      db: db,
      gateway: storage,
      authUserIdProvider: () => userId,
      documentsDir: () async => documents,
      enqueueMetadata: (table, payload) =>
          enqueueLocal(db, 'upsert', table, payload, now: now),
    );
    final photos = PhotoRepository(
      db,
      documentsDir: () async => documents,
      downloader: (remotePath) async {
        final bytes = storage.objects[remotePath];
        if (bytes == null) throw StateError('objeto no encontrado');
        return bytes;
      },
    );
    final hydration = DefaultHydrationSink(
      db: db,
      imageHydrator: (exerciseId, remotePath, mimeType) => media.hydrateImage(
        exerciseId: exerciseId,
        remotePath: remotePath,
        mimeType: mimeType,
      ),
      photoHydrator: (photoId, remotePath) =>
          photos.hydrateRemotePhoto(id: photoId, remotePath: remotePath),
    );
    return SyncEngine(
      db,
      null,
      pusher: remote.push,
      userIdProvider: () => userId,
      pageFetcher: (table, offset, limit) async {
        remote.currentUser = userId;
        return remote.fetch(table, offset, limit);
      },
      hydrationSink: hydration.call,
      absenceReconciler: hydration.reconcileAbsences,
      // Seam realista: solo simula el RPC. El motor persiste auth_user_id.
      claimInvoker: (localUserId) async {},
      mediaRunner: media.processPending,
      photoRunner: () async => PhotoCycleResult.clean,
      pullTables: tables,
      clock: () => now,
    );
  }

  setUp(() async {
    dbA = AppDatabase(NativeDatabase.memory());
    dbB = AppDatabase(NativeDatabase.memory());
    remote = SharedRemote();
    storage = SharedStorage();
    documentsA = await Directory.systemTemp.createTemp('hevywork-t006-a-');
    documentsB = await Directory.systemTemp.createTemp('hevywork-t006-b-');
    now = DateTime(2026, 11, 30, 10);
    engineA = await buildEngine(dbA, userA, documentsA);
    engineSameAccount = await buildEngine(dbB, userA, documentsB);
    engineB = await buildEngine(dbB, userB, documentsB);
  });

  tearDown(() async {
    await dbA.close();
    await dbB.close();
    if (documentsA.existsSync()) documentsA.deleteSync(recursive: true);
    if (documentsB.existsSync()) documentsB.deleteSync(recursive: true);
  });

  Future<void> seedCatalog(AppDatabase db) async {
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: '0001',
            name: 'Press de banca',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'chest',
          ),
        );
  }

  Future<String> seedCustomWithImage(AppDatabase db, Directory dir) async {
    final profile = await db.select(db.localProfiles).getSingle();
    final file = File('${dir.path}/custom_a.jpg');
    await file.writeAsBytes(validJpegImageBytes(), flush: true);
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'custom_a',
            name: 'Curl predicador propio',
            bodyPart: 'upper arms',
            equipment: 'dumbbell',
            target: 'biceps',
            muscleGroup: 'biceps',
            secondaryMuscles: const Value('["brachialis"]'),
            imagePath: Value(file.path),
            createdAt: Value(now),
            origin: const Value('custom'),
            localUserId: Value(profile.localUserId),
            imageStoragePath: Value('${profile.localUserId}/custom_a'),
            imageMimeType: const Value('image/jpeg'),
            imageUploadStatus: const Value('pending_upload'),
            imageHasRemote: const Value(false),
            updatedAt: Value(now),
            restSeconds: const Value(105),
          ),
        );
    return file.path;
  }

  Future<void> seedPreference(AppDatabase db) async {
    final profile = await db.select(db.localProfiles).getSingle();
    await db
        .into(db.exercisePreferences)
        .insert(
          ExercisePreferencesCompanion.insert(
            id: 'pref-0001',
            localUserId: profile.localUserId,
            exerciseId: '0001',
            restSeconds: const Value(135),
            target: const Value('triceps'),
            muscleGroup: const Value('triceps'),
            secondaryMuscles: const Value('["triceps"]'),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> seedWorkoutWithTimer(
    AppDatabase db, {
    bool withTimer = true,
  }) async {
    final profile = await db.select(db.localProfiles).getSingle();
    await db
        .into(db.workouts)
        .insert(
          WorkoutsCompanion.insert(
            id: 'w-replica',
            localUserId: profile.localUserId,
            startedAt: now,
          ),
        );
    await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            id: 'we-replica',
            workoutId: 'w-replica',
            exerciseId: 'custom_a',
            orderIndex: 1,
            restEndsAt: withTimer
                ? Value(now.add(const Duration(seconds: 90)))
                : const Value.absent(),
          ),
        );
    await db
        .into(db.workoutSets)
        .insert(
          WorkoutSetsCompanion.insert(
            id: 'set-replica',
            workoutExerciseId: 'we-replica',
            orderIndex: 1,
            restSeconds: const Value(150),
          ),
        );
  }

  /// Encola en A el ledger legacy completo para que el remoto sea la fuente
  /// de verdad de rutinas/hijos, workouts/items/sets, metas, medidas y fotos.
  /// B no siembra ninguna de esas referencias: deben reconstruirse por pull.
  Future<void> pushFullLedger(AppDatabase db) async {
    storage.objects['$userA/photo-replica.jpg'] = validJpegImageBytes();
    final iso = now.toIso8601String();
    final endIso = now.add(const Duration(hours: 1)).toIso8601String();
    final entries = <(String, Map<String, dynamic>)>[
      (
        'routines',
        {
          'id': 'r-replica',
          'name': 'Rutina A',
          'description': 'Fuerza',
          'category': 'PPL',
          'level': 'Intermedio',
          'goal': 'Fuerza',
          'target_days': 3,
        },
      ),
      (
        'routine_exercises',
        {
          'id': 're-replica',
          'routine_id': 'r-replica',
          'exercise_id': 'custom_a',
          'order_index': 1,
          'target_sets': 3,
          'target_reps': 8,
          'target_rir': 2,
          'auto_progress': true,
        },
      ),
      (
        'routine_sets',
        {
          'id': 'rs-replica',
          'routine_exercise_id': 're-replica',
          'order_index': 1,
          'set_type': 'normal',
          'weight_kg': 40.0,
          'reps': 8,
          'rir': 2,
          'rest_seconds': 120,
        },
      ),
      (
        'workouts',
        {
          'id': 'w-replica',
          'routine_id': 'r-replica',
          'name': 'Sesión A',
          'status': 'finished',
          'started_at': iso,
          'ended_at': endIso,
        },
      ),
      (
        'workout_exercises',
        {
          'id': 'we-replica',
          'workout_id': 'w-replica',
          'exercise_id': 'custom_a',
          'order_index': 1,
          'target_sets': 3,
          'target_reps': 8,
          'rest_ends_at': now
              .add(const Duration(seconds: 90))
              .toIso8601String(),
          'rest_paused_seconds': null,
        },
      ),
      (
        'workout_sets',
        {
          'id': 'set-replica',
          'workout_exercise_id': 'we-replica',
          'order_index': 1,
          'set_type': 'normal',
          'weight_kg': 42.5,
          'reps': 8,
          'rir': 2,
          'rest_seconds': 150,
          'completed': true,
        },
      ),
      (
        'goals',
        {
          'id': 'g-replica',
          'type': 'strength',
          'target_value': 80,
          'metric_ref': 'custom_a',
          'status': 'active',
          'current_value': 60,
        },
      ),
      (
        'body_metrics',
        {
          'date': iso,
          'weight_kg': 82.5,
          'body_fat_pct': 18.0,
          'measures_json': {'chest': 102.5},
          'notes': 'Mañana',
        },
      ),
      (
        'progress_photos',
        {
          'id': 'photo-replica',
          'date': iso,
          'view': 'front',
          'path': '$userA/photo-replica.jpg',
        },
      ),
    ];
    for (final entry in entries) {
      await enqueueLocal(db, 'upsert', entry.$1, entry.$2, now: now);
    }
  }

  /// Padres/hijos que deben existir en el remoto para que la reconciliación
  /// de ausencias de B no borre el workout (y, por FK, su countdown).
  Future<void> pushWorkoutParents(AppDatabase db) async {
    await enqueueLocal(db, 'upsert', 'workouts', {
      'id': 'w-replica',
      'name': 'Sesión A',
      'status': 'active',
      'started_at': now.toIso8601String(),
    }, now: now);
    await enqueueLocal(db, 'upsert', 'workout_sets', {
      'id': 'set-replica',
      'workout_exercise_id': 'we-replica',
      'order_index': 1,
      'set_type': 'normal',
      'weight_kg': 42.5,
      'reps': 8,
      'rest_seconds': 150,
      'completed': true,
    }, now: now);
  }

  test('réplica realmente vacía reconstruye custom, imagen, override, rutinas, '
      'workouts, historial y countdown', () async {
    await seedCatalog(dbA);
    final imagePath = await seedCustomWithImage(dbA, documentsA);
    await seedPreference(dbA);
    await seedWorkoutWithTimer(dbA);
    await pushFullLedger(dbA);

    await engineA.runCycle();
    await engineA.runCycle();
    expect(storage.objects.containsKey('$userA/custom_a'), isTrue);
    expect(File(imagePath).existsSync(), isTrue);

    // B arranca VACÍA salvo el catálogo maestro del asset (no sincronizable,
    // presente en toda instalación) y su propio perfil local. No se siembra
    // ninguna rutina, workout, item, set, meta, medida ni foto.
    await seedCatalog(dbB);
    await engineSameAccount.runCycle();
    await engineSameAccount.runCycle();

    final catalogB = CatalogRepository(dbB);
    final custom = await catalogB.exerciseById('custom_a');
    expect(custom, isNotNull);
    expect(custom!.origin, 'custom');
    expect(custom.name, 'Curl predicador propio');
    expect(custom.restSeconds, 105);
    expect(await catalogB.effectiveRestSeconds('custom_a'), 105);
    final page = await catalogB.searchPage(query: 'Curl predicador');
    expect(page.exercises.map((e) => e.id), contains('custom_a'));

    expect(await catalogB.effectiveRestSeconds('0001'), 135);
    expect(await catalogB.hasMuscleOverride('0001'), isTrue);
    final overridden = await catalogB.exerciseById('0001');
    expect(overridden!.target, 'triceps');

    final restored = await catalogB.restoreMuscles('0001');
    expect(restored.target, 'pectorals');
    expect(await catalogB.effectiveRestSeconds('0001'), 135);
    expect(await catalogB.hasMuscleOverride('0001'), isFalse);

    final imageB = await (dbB.select(
      dbB.exercises,
    )..where((t) => t.id.equals('custom_a'))).getSingle();
    expect(imageB.imageUploadStatus, 'uploaded');
    expect(imageB.imageHasRemote, isTrue);
    expect(imageB.imageStoragePath, '$userA/custom_a');
    // La descarga bajo demanda está conectada: bytes reales en B.
    expect(imageB.imagePath, isNotNull);
    expect(File(imageB.imagePath!).existsSync(), isTrue);
    expect(File(imageB.imagePath!).readAsBytesSync(), validJpegImageBytes());

    // Entidades legacy reconstruidas por el pull, sin siembra local.
    expect((await dbB.select(dbB.routines).get()).single.name, 'Rutina A');
    expect(
      (await dbB.select(dbB.routineExercises).get()).single.exerciseId,
      'custom_a',
    );
    expect((await dbB.select(dbB.routineSets).get()).single.weightKg, 40.0);
    final workoutB = await dbB.select(dbB.workouts).getSingle();
    expect(workoutB.status, 'finished');
    expect(
      workoutB.localUserId,
      (await dbB.select(dbB.localProfiles).getSingle()).localUserId,
    );
    final itemB = await dbB.select(dbB.workoutExercises).getSingle();
    expect(itemB.restEndsAt, isNotNull);
    expect(itemB.restPausedSeconds, isNull);
    final setB = await dbB.select(dbB.workoutSets).getSingle();
    expect(setB.restSeconds, 150);
    expect(setB.completed, isTrue);
    expect((await dbB.select(dbB.goals).get()).single.type, 'strength');
    expect((await dbB.select(dbB.bodyMetrics).get()).single.weightKg, 82.5);
    final photoB = (await dbB.select(dbB.progressPhotos).get()).single;
    expect(photoB.uploadStatus, 'uploaded');
    expect(
      photoB.path,
      isNotEmpty,
      reason: 'la réplica debe resolver una ruta local utilizable',
    );
    expect(File(photoB.path).existsSync(), isTrue);
    expect(File(photoB.path).readAsBytesSync(), validJpegImageBytes());
  });

  test('segunda descarga es idempotente y no duplica filas', () async {
    await seedCatalog(dbA);
    await seedCustomWithImage(dbA, documentsA);
    await seedPreference(dbA);
    await engineA.runCycle();
    await engineA.runCycle();

    await seedCatalog(dbB);
    await engineSameAccount.runCycle();
    await engineSameAccount.runCycle();
    final first = await dbB.select(dbB.exercises).get();
    final prefs = await dbB.select(dbB.exercisePreferences).get();

    await engineSameAccount.runCycle();
    expect(await dbB.select(dbB.exercises).get(), hasLength(first.length));
    expect(
      await dbB.select(dbB.exercisePreferences).get(),
      hasLength(prefs.length),
    );
    expect(await dbB.select(dbB.syncQueue).get(), isEmpty);
  });

  test('usuarioB no ve ni modifica filas ni objetos de A', () async {
    await seedCatalog(dbA);
    await seedCustomWithImage(dbA, documentsA);
    await seedPreference(dbA);
    await engineA.runCycle();
    await engineA.runCycle();

    await seedCatalog(dbB);
    await engineB.runCycle();
    await engineB.runCycle();

    final customsB = await (dbB.select(
      dbB.exercises,
    )..where((t) => t.origin.equals('custom'))).get();
    expect(customsB, isEmpty);
    expect(await dbB.select(dbB.exercisePreferences).get(), isEmpty);
    expect(
      remote.rows['custom_exercises']!.every((r) => r['user_id'] == userA),
      isTrue,
    );
  });

  test('pendiente local no se sobrescribe por la descarga', () async {
    await seedCatalog(dbA);
    await seedPreference(dbA);
    await engineA.runCycle();

    await seedCatalog(dbB);
    await seedPreference(dbB);
    await (dbB.update(dbB.exercisePreferences)
          ..where((t) => t.exerciseId.equals('0001')))
        .write(const ExercisePreferencesCompanion(restSeconds: Value(200)));
    await dbB
        .into(dbB.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: 'q-local-pending',
            operation: 'upsert',
            targetTable: 'exercise_preferences',
            payload: jsonEncode({'exercise_id': '0001', 'rest_seconds': 200}),
            nextAttemptAt: now,
          ),
        );

    await engineSameAccount.runCycle();

    final stored = await dbB.select(dbB.exercisePreferences).getSingle();
    expect(stored.restSeconds, 200);
  });

  test(
    'countdown: start, pause, resume y skip replican nulos exactos',
    () async {
      await seedCatalog(dbA);
      await seedCustomWithImage(dbA, documentsA);
      await seedWorkoutWithTimer(dbA);
      await pushWorkoutParents(dbA);
      await seedCatalog(dbB);
      await seedWorkoutWithTimer(dbB, withTimer: false);

      final fixed = now;
      var transition = 0;
      final workoutsA = WorkoutRepository(
        dbA,
        timerOutbox: (op, table, payload) {
          transition++;
          return enqueueLocal(
            dbA,
            op,
            table,
            payload,
            now: now,
            createdAt: now.add(Duration(seconds: transition)),
          );
        },
      );

      // running: solo rest_ends_at.
      await workoutsA.startRestTimer(
        workoutExerciseId: 'we-replica',
        now: fixed,
      );
      var item = await (dbA.select(
        dbA.workoutExercises,
      )..where((t) => t.id.equals('we-replica'))).getSingle();
      expect(item.restEndsAt, isNotNull);
      expect(item.restPausedSeconds, isNull);

      // paused: solo rest_paused_seconds.
      await workoutsA.pauseRestTimer('we-replica', fixed);
      item = await (dbA.select(
        dbA.workoutExercises,
      )..where((t) => t.id.equals('we-replica'))).getSingle();
      expect(item.restEndsAt, isNull);
      expect(item.restPausedSeconds, isNotNull);

      // resume: vuelve a solo rest_ends_at.
      await workoutsA.resumeRestTimer('we-replica', fixed);
      item = await (dbA.select(
        dbA.workoutExercises,
      )..where((t) => t.id.equals('we-replica'))).getSingle();
      expect(item.restEndsAt, isNotNull);
      expect(item.restPausedSeconds, isNull);

      // skip: ambos nulos.
      await workoutsA.skipRestTimer('we-replica');
      item = await (dbA.select(
        dbA.workoutExercises,
      )..where((t) => t.id.equals('we-replica'))).getSingle();
      expect(item.restEndsAt, isNull);
      expect(item.restPausedSeconds, isNull);

      await engineA.runCycle();
      await engineA.runCycle();
      await engineSameAccount.runCycle();
      await engineSameAccount.runCycle();

      final replicated = await (dbB.select(
        dbB.workoutExercises,
      )..where((t) => t.id.equals('we-replica'))).getSingle();
      expect(replicated.restEndsAt, isNull);
      expect(replicated.restPausedSeconds, isNull);
      final planned = await (dbB.select(
        dbB.workoutSets,
      )..where((t) => t.id.equals('set-replica'))).getSingle();
      expect(planned.restSeconds, 150);

      final timerPushes = remote.pushes
          .where((r) => r['table'] == 'workout_exercises')
          .toList();
      expect(timerPushes, isNotEmpty);
      for (final push in timerPushes) {
        expect(push.containsKey('rest_ends_at'), isTrue);
        expect(push.containsKey('rest_paused_seconds'), isTrue);
        expect(
          push['rest_ends_at'] == null || push['rest_paused_seconds'] == null,
          isTrue,
        );
        expect(push.containsKey('rest_seconds'), isFalse);
      }
      final phases = timerPushes
          .map(
            (p) => p['rest_ends_at'] != null
                ? 'running'
                : p['rest_paused_seconds'] != null
                ? 'paused'
                : 'idle',
          )
          .toSet();
      expect(phases, containsAll(['running', 'paused', 'idle']));
      final remoteItem = remote.rows['workout_exercises']!.firstWhere(
        (r) => r['id'] == 'we-replica',
      );
      expect(remoteItem['rest_ends_at'], isNull);
      expect(remoteItem['rest_paused_seconds'], isNull);
    },
  );

  test(
    'adjust replica default y countdown sin mezclar la serie planificada',
    () async {
      await seedCatalog(dbA);
      await seedCustomWithImage(dbA, documentsA);
      await seedWorkoutWithTimer(dbA);
      final captured = <(String, Map<String, dynamic>)>[];
      final workoutsA = WorkoutRepository(
        dbA,
        timerOutbox: (op, table, payload) async {
          captured.add((table, payload));
          await enqueueLocal(dbA, op, table, payload);
        },
      );

      final adjustment = await workoutsA.adjustRestTimer(
        workoutExerciseId: 'we-replica',
        requestedDeltaSeconds: 30,
        now: now,
      );

      expect(adjustment.defaultSeconds, 135);
      expect(
        captured.map((entry) => entry.$1),
        containsAll(['custom_exercises', 'workout_exercises']),
      );
      final timer = captured
          .firstWhere((entry) => entry.$1 == 'workout_exercises')
          .$2;
      expect(timer.containsKey('rest_ends_at'), isTrue);
      expect(timer.containsKey('rest_paused_seconds'), isTrue);
      expect(timer.containsKey('rest_seconds'), isFalse);
      final custom = captured
          .firstWhere((entry) => entry.$1 == 'custom_exercises')
          .$2;
      expect(custom['rest_seconds'], 135);
      expect(custom.containsKey('image_upload_status'), isFalse);
      final planned = await (dbA.select(
        dbA.workoutSets,
      )..where((t) => t.id.equals('set-replica'))).getSingle();
      expect(planned.restSeconds, 150);
    },
  );

  test(
    'el descanso planificado de la serie sigue separado del countdown',
    () async {
      await seedCatalog(dbA);
      await seedWorkoutWithTimer(dbA);
      final payload = timerPayload(
        await (dbA.select(
          dbA.workoutExercises,
        )..where((t) => t.id.equals('we-replica'))).getSingle(),
      );
      expect(payload.containsKey('rest_ends_at'), isTrue);
      expect(payload.containsKey('rest_seconds'), isFalse);
      final set = await (dbA.select(
        dbA.workoutSets,
      )..where((t) => t.id.equals('set-replica'))).getSingle();
      expect(set.restSeconds, 150);
    },
  );
}
