import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/domain/custom_exercise.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart'
    show PhotoCycleResult, PhotoRepository;
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_outbox.dart';
import 'package:hevywork/data/sync/sync_state.dart';

import 'custom_image_fixtures.dart';

const String accountA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
const String accountB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbb';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late DateTime now;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime(2026, 11, 30, 10);
  });

  tearDown(() => db.close());

  Future<void> seedCatalog() async {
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

  Future<LocalProfile> profile() => db.select(db.localProfiles).getSingle();

  group('hallazgo 4: fotos de progreso dentro del ciclo', () {
    test('foto pendiente/fallo Storage impide Actualizado; éxito posterior fija fecha', () async {
      final documents = await Directory.systemTemp.createTemp('t006-photo-');
      addTearDown(() {
        if (documents.existsSync()) documents.deleteSync(recursive: true);
      });
      var storageFails = true;
      final uploaded = <String>[];
      final photos = PhotoRepository(
        db,
        documentsDir: () async => documents,
        uploader: (path, bytes) async {
          if (storageFails) throw Exception('Storage caído');
          uploaded.add(path);
        },
      );
      await photos.addPhoto(
        date: now,
        view: 'front',
        bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]),
      );

      var pulls = 0;
      final engine = SyncEngine(
        db,
        null,
        pusher: (table, op, row) async {},
        userIdProvider: () => accountA,
        pageFetcher: (table, offset, limit) async {
          pulls++;
          return <Map<String, dynamic>>[];
        },
        hydrationSink: (table, rows, keys) async {},
        claimInvoker: (localUserId) async {},
        mediaRunner: () async => MediaCycleResult.clean,
        photoRunner: photos.uploadPending,
        pullTables: const ['profiles', 'progress_photos'],
        clock: () => now,
      );

      await engine.runCycle();
      var p = await profile();
      expect(p.lastSuccessfulSyncAt, isNull);
      expect(p.syncNeedsAttention, isTrue);
      expect(engine.status.value.mediaPendingCount, 1);
      expect(engine.status.value.status, SyncStatus.needsAttention);
      expect(uploaded, isEmpty);

      storageFails = false;
      await engine.runCycle();
      p = await profile();
      expect(p.lastSuccessfulSyncAt, now);
      expect(p.syncNeedsAttention, isFalse);
      expect(uploaded, hasLength(1));
      expect(engine.status.value.mediaPendingCount, 0);
      expect(engine.status.value.status, SyncStatus.upToDate);
      expect(pulls, greaterThan(0));
    });

    test(
      'PhotoRepository propaga el fallo reintentable sin borrar la foto',
      () async {
        final documents = await Directory.systemTemp.createTemp('t006-photo2-');
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final photos = PhotoRepository(
          db,
          documentsDir: () async => documents,
          uploader: (path, bytes) async => throw Exception('sin red'),
        );
        await photos.addPhoto(
          date: now,
          view: 'front',
          bytes: Uint8List.fromList([1, 2, 3]),
        );
        final result = await photos.uploadPending();
        expect(result.fullyComplete, isFalse);
        expect(result.failed, 1);
        expect(result.pendingRemaining, 1);
        expect(await db.select(db.progressPhotos).get(), hasLength(1));
        expect(
          (await db.select(db.progressPhotos).getSingle()).uploadStatus,
          'pending',
        );
      },
    );
  });

  group('hallazgo 7: kick tras el commit y reanudación', () {
    test('CatalogRepository dispara el callback después del outbox', () async {
      await seedCatalog();
      final order = <String>[];
      final catalog = CatalogRepository(
        db,
        outbox: (op, table, payload) async {
          order.add('outbox:$table');
          await enqueueLocal(db, op, table, payload, now: now);
        },
        onCommitted: () => order.add('commit'),
      );
      await catalog.updateRestSeconds('0001', 120);
      expect(order, ['outbox:exercise_preferences', 'commit']);
      expect(await db.select(db.syncQueue).get(), hasLength(1));
    });

    test(
      'CustomExerciseRepository y WorkoutRepository también disparan',
      () async {
        await seedCatalog();
        final documents = await Directory.systemTemp.createTemp('t006-kick-');
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        var kicks = 0;
        final customs = CustomExerciseRepository(
          db,
          documentsDir: () async => documents,
          outbox: (op, table, payload) =>
              enqueueLocal(db, op, table, payload, now: now),
          onCommitted: () => kicks++,
        );
        await customs.createCustomExercise(
          draft: const CustomExerciseDraft(
            name: 'Press propio',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            secondaryMuscles: ['triceps'],
            restSeconds: 90,
          ),
        );
        expect(kicks, 1);

        final workouts = WorkoutRepository(
          db,
          timerOutbox: (op, table, payload) =>
              enqueueLocal(db, op, table, payload, now: now),
          onCommitted: () => kicks++,
        );
        await db
            .into(db.workouts)
            .insert(
              WorkoutsCompanion.insert(
                id: 'w-kick',
                localUserId: (await profile()).localUserId,
                startedAt: now,
              ),
            );
        await db
            .into(db.workoutExercises)
            .insert(
              WorkoutExercisesCompanion.insert(
                id: 'we-kick',
                workoutId: 'w-kick',
                exerciseId: '0001',
                orderIndex: 1,
              ),
            );
        await workouts.startRestTimer(workoutExerciseId: 'we-kick', now: now);
        expect(kicks, 2);
      },
    );
  });

  group('hallazgo 8: claim persistido por el motor, sin trabajo oculto', () {
    test('claim fallido→éxito no repite RPC en ciclos posteriores', () async {
      var claimCalls = 0;
      var claimFails = true;
      final engine = SyncEngine(
        db,
        null,
        pusher: (table, op, row) async {},
        userIdProvider: () => accountA,
        pageFetcher: (table, offset, limit) async => <Map<String, dynamic>>[],
        hydrationSink: (table, rows, keys) async {},
        claimInvoker: (localUserId) async {
          claimCalls++;
          if (claimFails) throw Exception('claim falló');
        },
        mediaRunner: () async => MediaCycleResult.clean,
        photoRunner: () async => PhotoCycleResult.clean,
        pullTables: const ['profiles'],
        clock: () => now,
      );

      await engine.runCycle();
      expect(claimCalls, 1);
      expect((await profile()).authUserId, isNull);
      expect((await profile()).syncNeedsAttention, isTrue);

      claimFails = false;
      await engine.runCycle();
      expect(claimCalls, 2);
      expect((await profile()).authUserId, accountA);

      await engine.runCycle();
      expect(claimCalls, 2);
      expect((await profile()).syncNeedsAttention, isFalse);
    });
  });

  group('hallazgo 9: estado derivado por cuenta', () {
    test(
      'un ciclo sano en curso muestra Sincronizando, nunca Actualizado antes',
      () {
        final snapshot = SyncStatusSnapshot.derive(
          hasSession: true,
          busy: true,
          claimComplete: true,
          pendingCount: 0,
          deadLetterCount: 0,
          mediaPendingCount: 0,
          lastPullComplete: true,
          needsAttention: false,
          lastSuccessfulSyncAt: null,
        );
        expect(snapshot.status, SyncStatus.syncing);
      },
    );

    test('A→B login real no hereda fecha, atención ni adopción de A', () async {
      var currentUser = accountA;
      var clockNow = now;
      final nowB = now.add(const Duration(hours: 1));
      var claimCalls = 0;
      final observed = <SyncStatusSnapshot>[];
      final engine = SyncEngine(
        db,
        null,
        pusher: (table, op, row) async {},
        userIdProvider: () => currentUser,
        pageFetcher: (table, offset, limit) async => <Map<String, dynamic>>[],
        hydrationSink: (table, rows, keys) async {},
        claimInvoker: (localUserId) async {
          claimCalls++;
        },
        mediaRunner: () async => MediaCycleResult.clean,
        photoRunner: () async => PhotoCycleResult.clean,
        pullTables: const ['profiles'],
        clock: () => clockNow,
      );
      final sub = engine.status.stream.listen(observed.add);
      addTearDown(sub.cancel);

      await engine.runCycle();
      var p = await profile();
      expect(p.authUserId, accountA);
      expect(p.lastSuccessfulSyncAt, now);
      expect(p.adoptionAuthUserId, accountA);
      expect(engine.status.value.status, SyncStatus.upToDate);

      // Segunda cuenta en el mismo dispositivo, con otro instante de reloj.
      currentUser = accountB;
      clockNow = nowB;
      await engine.runCycle();
      p = await profile();
      expect(p.authUserId, accountB);
      expect(
        p.lastSuccessfulSyncAt,
        nowB,
        reason: 'la fecha es del ciclo de B, no la heredada de A',
      );
      expect(p.syncNeedsAttention, isFalse);
      expect(p.adoptionAuthUserId, accountB);
      expect(claimCalls, 2);
      // `switchAccount` emite un estado sin fecha ni claim de A: el cambio
      // de identidad no muestra «Actualizado» heredado.
      final firstUpToDate = observed.indexWhere(
        (s) => s.status == SyncStatus.upToDate,
      );
      expect(firstUpToDate, greaterThanOrEqualTo(0));
      expect(
        observed
            .skip(firstUpToDate + 1)
            .where(
              (s) =>
                  s.hasSession &&
                  s.lastSuccessfulSyncAt == null &&
                  !s.claimComplete,
            )
            .toList(),
        isNotEmpty,
        reason: 'el cambio A→B debe resetear fecha, atención y claim',
      );
      expect(engine.status.value.status, SyncStatus.upToDate);
      expect(engine.status.value.lastSuccessfulSyncAt, nowB);
    });
  });

  group('hallazgo 10: paginación ordenada y snapshots atómicos', () {
    SyncEngine engineWith({
      required Future<List<Map<String, dynamic>>> Function(String, int, int)
      fetch,
      required Future<void> Function(
        String,
        List<Map<String, dynamic>>,
        Set<String>,
      )
      hydrate,
      Future<void> Function(Map<String, Set<String>>, String)? reconcile,
    }) => SyncEngine(
      db,
      null,
      pusher: (table, op, row) async {},
      userIdProvider: () => accountA,
      pageFetcher: fetch,
      hydrationSink: hydrate,
      absenceReconciler: reconcile,
      claimInvoker: (localUserId) async {},
      mediaRunner: () async => MediaCycleResult.clean,
      photoRunner: () async => PhotoCycleResult.clean,
      pullTables: const ['custom_exercises'],
      clock: () => now,
    );

    test('tres páginas completas se hidratan sin duplicados', () async {
      final rows = <Map<String, dynamic>>[
        for (var i = 0; i < 120; i++)
          {'id': 'custom_$i', 'name': 'Ejercicio $i'},
      ];
      final hydrated = <String>[];
      final engine = engineWith(
        fetch: (table, offset, limit) async =>
            rows.skip(offset).take(limit).toList(),
        hydrate: (table, page, keys) async {
          hydrated.addAll(page.map((r) => '${r['id']}'));
        },
      );
      await engine.runCycle();
      expect(hydrated, hasLength(120));
      expect(hydrated.toSet(), hasLength(120));
      expect((await profile()).syncNeedsAttention, isFalse);
    });

    test('clave duplicada entre páginas invalida el snapshot', () async {
      final rows = <Map<String, dynamic>>[
        for (var i = 0; i < 51; i++) {'id': i == 50 ? 'custom_0' : 'custom_$i'},
      ];
      var hydrated = 0;
      final engine = engineWith(
        fetch: (table, offset, limit) async =>
            rows.skip(offset).take(limit).toList(),
        hydrate: (table, page, keys) async => hydrated += page.length,
      );
      await engine.runCycle();
      expect(hydrated, 0, reason: 'no se hidrata nada con snapshot inválido');
      expect((await profile()).syncNeedsAttention, isTrue);
      expect((await profile()).lastSuccessfulSyncAt, isNull);
    });

    test('fallo en la página 2 no hidrata ni reconcilia nada', () async {
      final pages = <Map<String, dynamic>>[
        for (var i = 0; i < 50; i++) {'id': 'custom_$i'},
      ];
      var fetchCalls = 0;
      var hydrated = 0;
      var reconciled = 0;
      final engine = engineWith(
        fetch: (table, offset, limit) async {
          fetchCalls++;
          if (offset >= 50) throw Exception('página 2 incompleta');
          return pages;
        },
        hydrate: (table, page, keys) async => hydrated += page.length,
        reconcile: (keys, userId) async => reconciled++,
      );
      await engine.runCycle();
      expect(fetchCalls, 2);
      expect(hydrated, 0);
      expect(reconciled, 0);
      expect((await profile()).syncNeedsAttention, isTrue);
    });
  });

  group('hallazgo 5: descarga de imagen conectada', () {
    test(
      'remove remoto desvincula la referencia local sin perder pending',
      () async {
        final documents = await Directory.systemTemp.createTemp('t006-img-');
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final file = File('${documents.path}/image.jpg');
        await file.writeAsBytes(validJpegImageBytes(), flush: true);
        final owner = (await profile()).localUserId;
        await db
            .into(db.exercises)
            .insert(
              ExercisesCompanion.insert(
                id: 'custom_remote',
                name: 'Con imagen',
                bodyPart: 'chest',
                equipment: 'barbell',
                target: 'pectorals',
                muscleGroup: 'chest',
                imagePath: Value(file.path),
                createdAt: Value(now),
                origin: const Value('custom'),
                localUserId: Value(owner),
                imageStoragePath: Value('$accountA/custom_remote'),
                imageMimeType: const Value('image/jpeg'),
                imageUploadStatus: const Value('uploaded'),
                imageHasRemote: const Value(true),
                updatedAt: Value(now),
              ),
            );
        final sink = DefaultHydrationSink(db: db);
        await sink.call('custom_exercises', [
          {
            'id': 'custom_remote',
            'name': 'Con imagen',
            'body_part': 'chest',
            'equipment': 'barbell',
            'target': 'pectorals',
            'muscle_group': 'chest',
            'secondary_muscles': [],
            'rest_seconds': 90,
            'image_path': null,
            'image_mime_type': null,
            'updated_at': now.toIso8601String(),
          },
        ], <String>{});
        final updated = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_remote'))).getSingle();
        expect(updated.imageUploadStatus, 'none');
        expect(updated.imagePath, isNull);
        expect(updated.imageStoragePath, isNull);
        expect(updated.imageHasRemote, isNull);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'el archivo no se borra: aún puede necesitarlo un pending',
        );
      },
    );
  });
}
