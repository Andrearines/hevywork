import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'custom_image_fixtures.dart';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/photo_repository.dart'
    show PhotoCycleResult, PhotoObjectNotFoundException, PhotoRepository;
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_records.dart';
import 'package:hevywork/data/sync/sync_state.dart';

const String userA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
final DateTime fixedNow = DateTime(2026, 12, 1, 10);

class MemRemote {
  final Map<String, List<Map<String, dynamic>>> rows = {};
  final List<Map<String, dynamic>> pushes = [];
  final Set<String> failingPrefetch = <String>{};
  String currentUser = userA;
  int fetchCalls = 0;
  bool prefetchFails = false;

  Future<void> push(String table, String op, Map<String, dynamic> row) async {
    pushes.add({'table': table, 'op': op, ...row});
    final list = rows.putIfAbsent(table, () => <Map<String, dynamic>>[]);
    if (op == 'delete') {
      list.removeWhere((r) => r['id'] == row['id']);
      return;
    }
    list.removeWhere(
      (r) =>
          r['user_id'] == row['user_id'] &&
          (table == 'body_metrics'
              ? r['date'] == row['date']
              : r['id'] == row['id']),
    );
    list.add(Map<String, dynamic>.from(row));
  }

  Future<List<Map<String, dynamic>>> fetch(
    String table,
    int offset,
    int limit,
  ) async {
    fetchCalls++;
    if (prefetchFails || failingPrefetch.contains(table)) {
      throw Exception('prefetch/página incompleta');
    }
    final visible = (rows[table] ?? const <Map<String, dynamic>>[])
        .where((r) => r['user_id'] == currentUser || r['id'] == currentUser)
        .toList();
    return visible.skip(offset).take(limit).toList();
  }

  void seed(String table, Map<String, dynamic> row) {
    rows.putIfAbsent(table, () => <Map<String, dynamic>>[]).add({
      ...row,
      'user_id': row['user_id'] ?? userA,
    });
  }
}

class GateMedia implements MediaGateway {
  final Map<String, Uint8List> objects = {};
  Completer<void>? downloadGate;
  int downloads = 0;
  final List<String> uploads = [];

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    uploads.add(path);
    objects[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> download(String path) async {
    downloads++;
    final gate = downloadGate;
    if (gate != null) await gate.future;
    return objects[path];
  }

  @override
  Future<void> remove(String path) async => objects.remove(path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> seedLegacy(AppDatabase db, {DateTime? updatedAt}) async {
    final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
    final rev = updatedAt ?? fixedNow.subtract(const Duration(days: 3));
    await db
        .into(db.routines)
        .insert(
          RoutinesCompanion.insert(
            id: 'r-old',
            localUserId: owner,
            name: 'Rutina local vieja',
            createdAt: Value(rev),
            updatedAt: Value(rev),
          ),
        );
    await db
        .into(db.workouts)
        .insert(
          WorkoutsCompanion.insert(
            id: 'w-old',
            localUserId: owner,
            startedAt: rev,
            name: const Value('Sesión local vieja'),
            status: const Value('finished'),
            createdAt: Value(rev),
            updatedAt: Value(rev),
          ),
        );
  }

  SyncEngine buildEngine(
    AppDatabase db,
    MemRemote remote,
    DefaultHydrationSink sink, {
    PhotoCycleRunner? photoRunner,
  }) => SyncEngine(
    db,
    null,
    pusher: remote.push,
    userIdProvider: () => userA,
    pageFetcher: (table, offset, limit) async {
      remote.currentUser = userA;
      return remote.fetch(table, offset, limit);
    },
    hydrationSink: sink.call,
    absenceReconciler: sink.reconcileAbsences,
    claimInvoker: (localUserId) async {},
    mediaRunner: () async => MediaCycleResult.clean,
    photoRunner: photoRunner ?? (() async => PhotoCycleResult.clean),
    pullTables: syncEntityOrder,
    clock: () => fixedNow,
  );

  group('hallazgo 1: adopción remote-aware / conflict-aware', () {
    test(
      'remoto más nuevo se conserva: no se adopta ni se sube copia vieja',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = MemRemote();
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        final newer = fixedNow.subtract(const Duration(hours: 1));
        remote.seed('routines', {
          'id': 'r-old',
          'name': 'Rutina remota NUEVA',
          'updated_at': newer.toUtc().toIso8601String(),
        });
        remote.seed('workouts', {
          'id': 'w-old',
          'name': 'Sesión remota NUEVA',
          'status': 'finished',
          'started_at': newer.toUtc().toIso8601String(),
          'updated_at': newer.toUtc().toIso8601String(),
        });
        final engine = buildEngine(db, remote, sink);

        await engine.runCycle();

        final pushedRoutines = remote.pushes
            .where((p) => p['table'] == 'routines')
            .toList();
        final pushedWorkouts = remote.pushes
            .where((p) => p['table'] == 'workouts')
            .toList();
        expect(
          pushedRoutines,
          isEmpty,
          reason: 'no se debe subir la copia local antigua de routines',
        );
        expect(
          pushedWorkouts,
          isEmpty,
          reason: 'no se debe subir la copia local antigua de workouts',
        );
        expect(remote.rows['routines']!.single['name'], 'Rutina remota NUEVA');
        expect(remote.rows['workouts']!.single['name'], 'Sesión remota NUEVA');
        // El pull hidrata la versión del servidor en el dispositivo.
        final localRoutine = await (db.select(
          db.routines,
        )..where((t) => t.id.equals('r-old'))).getSingle();
        expect(localRoutine.name, 'Rutina remota NUEVA');
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.adoptionAuthUserId, userA);
        expect(profile.syncNeedsAttention, isFalse);
        expect(profile.lastSuccessfulSyncAt, fixedNow);
      },
    );

    test(
      'remoto ausente adopta y sube la fila local en orden referencial',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = MemRemote();
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        await buildEngine(db, remote, sink).runCycle();

        expect(
          remote.pushes.map((p) => p['table']).toSet(),
          containsAll(['routines', 'workouts']),
        );
        expect(remote.rows['routines']!.single['name'], 'Rutina local vieja');
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );

    test(
      'sin relojes: remoto existente prevalece aunque el local sea más nuevo',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = MemRemote();
        final sink = DefaultHydrationSink(db: db);
        // Local con revisión POSTERIOR a la remota: NO se compara.
        await seedLegacy(
          db,
          updatedAt: fixedNow.subtract(const Duration(hours: 1)),
        );
        final older = fixedNow.subtract(const Duration(days: 5));
        remote.seed('routines', {
          'id': 'r-old',
          'name': 'Rutina remota VIEJA',
          'updated_at': older.toUtc().toIso8601String(),
        });
        remote.seed('workouts', {
          'id': 'w-old',
          'name': 'Sesión remota VIEJA',
          'status': 'finished',
          'started_at': older.toUtc().toIso8601String(),
          'updated_at': older.toUtc().toIso8601String(),
        });
        await buildEngine(db, remote, sink).runCycle();

        expect(remote.pushes.where((p) => p['table'] == 'routines'), isEmpty);
        expect(remote.pushes.where((p) => p['table'] == 'workouts'), isEmpty);
        expect(remote.rows['routines']!.single['name'], 'Rutina remota VIEJA');
        expect(remote.rows['workouts']!.single['name'], 'Sesión remota VIEJA');
        expect(
          (await db.select(db.routines).getSingle()).name,
          'Rutina remota VIEJA',
        );
      },
    );

    test(
      'fallo de prefetch aborta antes de push/adoption marker sin pérdida',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = MemRemote()..prefetchFails = true;
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        final beforeRows = await db.select(db.routines).get();
        await buildEngine(db, remote, sink).runCycle();

        expect(
          remote.pushes,
          isEmpty,
          reason: '0 push si falla la lectura previa',
        );
        final profile = await db.select(db.localProfiles).getSingle();
        expect(
          profile.adoptionAuthUserId,
          isNull,
          reason: 'no se fija la marca si el prefetch falla',
        );
        expect(profile.lastSuccessfulSyncAt, isNull);
        expect(profile.syncNeedsAttention, isTrue);
        expect(
          await db.select(db.routines).get(),
          hasLength(beforeRows.length),
        );
        expect(await db.select(db.workouts).get(), hasLength(1));
        expect(
          await db.select(db.syncQueue).get(),
          isEmpty,
          reason: 'la adopción no debe encolar nada si aborta',
        );
      },
    );

    test(
      'segundo dispositivo con remoto más nuevo no revierte el servidor',
      () async {
        final remote = MemRemote();
        final newer = fixedNow.subtract(const Duration(hours: 1));
        remote.seed('routines', {
          'id': 'r-old',
          'name': 'Rutina del dispositivo 1',
          'updated_at': newer.toUtc().toIso8601String(),
        });
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        await buildEngine(db, remote, sink).runCycle();

        expect(
          remote.rows['routines']!.single['name'],
          'Rutina del dispositivo 1',
        );
        expect(
          (await db.select(db.routines).getSingle()).name,
          'Rutina del dispositivo 1',
        );
        expect(remote.pushes.where((p) => p['table'] == 'routines'), isEmpty);
      },
    );
  });

  group('hallazgo 2: foto descubierta en pull con fallo de bytes', () {
    test('fallo de descarga en pull bloquea fecha/Actualizado; siguiente ciclo '
        'converge con path real y sin duplicados', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final documents = await Directory.systemTemp.createTemp(
        't006-iter3-photo-',
      );
      addTearDown(() {
        if (documents.existsSync()) documents.deleteSync(recursive: true);
      });
      final bytes = validJpegImageBytes();
      var downloadFails = true;
      final photos = PhotoRepository(
        db,
        documentsDir: () async => documents,
        downloader: (path) async {
          if (downloadFails) throw StateError('Storage caído');
          return bytes;
        },
      );
      final remote = MemRemote();
      final photoPath = '$userA/photo-new.jpg';
      remote.seed('progress_photos', {
        'id': 'photo-new',
        'date': '2026-12-01',
        'view': 'front',
        'path': photoPath,
        'created_at': fixedNow.toUtc().toIso8601String(),
        'updated_at': fixedNow.toUtc().toIso8601String(),
      });
      final sink = DefaultHydrationSink(
        db: db,
        photoHydrator: (id, path) =>
            photos.hydrateRemotePhoto(id: id, remotePath: path),
      );
      final engine = buildEngine(
        db,
        remote,
        sink,
        photoRunner: () => photos.uploadPending(),
      );

      await engine.runCycle();
      var profile = await db.select(db.localProfiles).getSingle();
      expect(
        profile.lastSuccessfulSyncAt,
        isNull,
        reason: 'un fallo de bytes en pull nunca fija fecha',
      );
      expect(profile.syncNeedsAttention, isTrue);
      expect(
        engine.status.value.status.toString(),
        isNot(contains('upToDate')),
      );
      final first = await db.select(db.progressPhotos).get();
      expect(first, hasLength(1));
      expect(first.single.uploadStatus, 'uploaded');
      expect(
        first.single.path,
        isEmpty,
        reason: 'queda intención reintentable, no una ruta falsa',
      );
      expect(engine.status.value.mediaPendingCount, greaterThan(0));

      // Siguiente ciclo: la descarga ya funciona.
      downloadFails = false;
      await engine.runCycle();
      profile = await db.select(db.localProfiles).getSingle();
      expect(profile.lastSuccessfulSyncAt, fixedNow);
      expect(profile.syncNeedsAttention, isFalse);
      final second = await db.select(db.progressPhotos).get();
      expect(second, hasLength(1), reason: 'sin filas duplicadas');
      expect(second.single.path, isNotEmpty);
      expect(File(second.single.path).existsSync(), isTrue);
      expect(await File(second.single.path).readAsBytes(), bytes);
      expect(engine.status.value.mediaPendingCount, 0);
      // La foto remota NUNCA se sube como si fuera nueva.
      expect(
        remote.pushes.where((p) => p['table'] == 'progress_photos').toList(),
        isEmpty,
      );
    });
  });

  group('hallazgo 3: race download remoto vs edición local', () {
    Future<void> seedCustom(
      AppDatabase db, {
      required String imagePath,
      required String status,
    }) async {
      final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
      await db
          .into(db.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: 'custom_race',
              name: 'Curl propio',
              bodyPart: 'upper arms',
              equipment: 'dumbbell',
              target: 'biceps',
              muscleGroup: 'biceps',
              imagePath: Value(imagePath),
              createdAt: Value(fixedNow.subtract(const Duration(days: 1))),
              origin: const Value('custom'),
              localUserId: Value(owner),
              imageStoragePath: const Value('$userA/custom_race'),
              imageMimeType: const Value('image/jpeg'),
              imageUploadStatus: Value(status),
              imageHasRemote: const Value(true),
              updatedAt: Value(fixedNow.subtract(const Duration(days: 1))),
            ),
          );
    }

    test(
      'descarga A bloqueada → edición B → liberar A conserva B y converge',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter3-race-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final jpegA = validJpegImageBytes();
        final pngB = validPngImageBytes();
        final oldA = File('${documents.path}/a.jpg');
        await oldA.writeAsBytes(jpegA, flush: true);
        final pathB = File('${documents.path}/b.png');
        await pathB.writeAsBytes(pngB, flush: true);
        // Sin archivo local válido: fuerza la descarga de A en vuelo.
        await seedCustom(db, imagePath: '', status: 'uploaded');

        final gateway = GateMedia()
          ..objects['$userA/custom_race'] = jpegA
          ..downloadGate = Completer<void>();
        final metadata = <Map<String, dynamic>>[];
        final media = CustomExerciseMediaService(
          db: db,
          gateway: gateway,
          authUserIdProvider: () => userA,
          documentsDir: () async => documents,
          enqueueMetadata: (table, payload) async => metadata.add(payload),
        );

        // La descarga de A queda en vuelo.
        final pending = media.hydrateImage(
          exerciseId: 'custom_race',
          remotePath: '$userA/custom_race',
          mimeType: 'image/jpeg',
        );

        // El usuario reemplaza por B DURANTE el vuelo.
        await (db.update(
          db.exercises,
        )..where((t) => t.id.equals('custom_race'))).write(
          ExercisesCompanion(
            imagePath: Value(pathB.path),
            imageMimeType: const Value('image/png'),
            imageUploadStatus: const Value('pending_upload'),
            updatedAt: Value(fixedNow),
          ),
        );

        gateway.downloadGate!.complete();
        await pending;

        var stored = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_race'))).getSingle();
        expect(
          stored.imageUploadStatus,
          'pending_upload',
          reason: 'no se marca uploaded con los bytes de A',
        );
        expect(
          stored.imagePath,
          pathB.path,
          reason: 'no se desvincula la imagen de B',
        );
        expect(stored.imageMimeType, 'image/png');
        expect(
          await File(pathB.path).readAsBytes(),
          pngB,
          reason: 'los bytes de B no se sobrescriben',
        );
        expect(
          metadata,
          isEmpty,
          reason: 'no se encola metadata confirmada de A',
        );
        expect(gateway.downloads, 1);

        // El ciclo de media sube B y converge.
        final result = await media.processPending();
        expect(result.uploaded, 1);
        stored = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_race'))).getSingle();
        expect(stored.imageUploadStatus, 'uploaded');
        expect(stored.imagePath, pathB.path);
        expect(gateway.objects['$userA/custom_race'], pngB);
        expect(metadata, hasLength(1));
      },
    );

    test(
      'mismo path destino y dead_letter conservan la edición local',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter3-race2-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final jpegA = validJpegImageBytes();
        final pngB = validPngImageBytes();
        final shared = File('${documents.path}/shared.jpg');
        // Bytes inválidos al inicio: obligan a descargar A. B reescribirá el
        // MISMO archivo durante el vuelo.
        await shared.writeAsBytes(
          Uint8List.fromList([1, 2, 3, 4]),
          flush: true,
        );
        await seedCustom(db, imagePath: shared.path, status: 'uploaded');
        // Mutación dead_letter para la misma entidad: también debe proteger.
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-dead-race',
                operation: 'upsert',
                targetTable: 'custom_exercises',
                payload: jsonEncode({'id': 'custom_race'}),
                status: const Value('dead_letter'),
                attempts: const Value(11),
                nextAttemptAt: fixedNow,
              ),
            );

        final gateway = GateMedia()
          ..objects['$userA/custom_race'] = jpegA
          ..downloadGate = Completer<void>();
        final media = CustomExerciseMediaService(
          db: db,
          gateway: gateway,
          authUserIdProvider: () => userA,
          documentsDir: () async => documents,
          enqueueMetadata: (table, payload) async {},
        );
        final pending = media.hydrateImage(
          exerciseId: 'custom_race',
          remotePath: '$userA/custom_race',
          mimeType: 'image/jpeg',
        );
        // B reescribe el MISMO archivo con su contenido válido.
        await shared.writeAsBytes(pngB, flush: true);
        await (db.update(
          db.exercises,
        )..where((t) => t.id.equals('custom_race'))).write(
          ExercisesCompanion(
            imageUploadStatus: const Value('pending_upload'),
            imageMimeType: const Value('image/png'),
            updatedAt: Value(fixedNow),
          ),
        );
        gateway.downloadGate!.complete();
        await pending;

        final stored = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_race'))).getSingle();
        expect(stored.imageUploadStatus, 'pending_upload');
        expect(stored.imagePath, shared.path);
        expect(await File(shared.path).readAsBytes(), pngB);
      },
    );
  });

  group('US-004 — foto remota huérfana sin bloquear el ciclo', () {
    test(
      'objeto ausente no bloquea el ciclo; la foto sana se hidrata',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-us004-photo-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final bytes = validJpegImageBytes();
        final downloads = <String>[];
        final photos = PhotoRepository(
          db,
          documentsDir: () async => documents,
          downloader: (path) async {
            downloads.add(path);
            if (path.endsWith('photo-orphan.jpg')) {
              throw const PhotoObjectNotFoundException();
            }
            return bytes;
          },
        );
        final remote = MemRemote();
        final iso = fixedNow.toUtc().toIso8601String();
        remote.seed('progress_photos', {
          'id': 'photo-healthy',
          'date': '2026-12-01',
          'view': 'front',
          'path': '$userA/photo-healthy.jpg',
          'created_at': iso,
          'updated_at': iso,
        });
        remote.seed('progress_photos', {
          'id': 'photo-orphan',
          'date': '2026-11-06',
          'view': 'front',
          'path': '$userA/photo-orphan.jpg',
          'created_at': iso,
          'updated_at': iso,
        });
        final sink = DefaultHydrationSink(
          db: db,
          photoHydrator: (id, path) =>
              photos.hydrateRemotePhoto(id: id, remotePath: path),
        );
        final engine = buildEngine(
          db,
          remote,
          sink,
          photoRunner: () => photos.uploadPending(),
        );

        await engine.runCycle();

        var profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, fixedNow);
        expect(profile.syncNeedsAttention, isFalse);
        expect(engine.status.value.status, SyncStatus.upToDate);
        expect(engine.status.value.mediaPendingCount, 0);
        final local = await db.select(db.progressPhotos).get();
        expect(local.map((row) => row.id), ['photo-healthy']);
        final healthy = local.single;
        expect(healthy.uploadStatus, 'uploaded');
        expect(healthy.path, isNotEmpty);
        expect(File(healthy.path).existsSync(), isTrue);
        expect(await File(healthy.path).readAsBytes(), bytes);
        expect(
          remote.pushes.where((p) => p['table'] == 'progress_photos'),
          isEmpty,
        );
        expect(downloads, hasLength(2));

        downloads.clear();
        await engine.runCycle();

        profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, fixedNow);
        expect(profile.syncNeedsAttention, isFalse);
        expect(engine.status.value.status, SyncStatus.upToDate);
        expect(engine.status.value.mediaPendingCount, 0);
        final after = await db.select(db.progressPhotos).get();
        expect(after.map((row) => row.id), ['photo-healthy']);
        expect(after.single.path, healthy.path);
        expect(downloads, hasLength(1));
        expect(downloads.single, '$userA/photo-orphan.jpg');
        expect(
          remote.pushes.where((p) => p['table'] == 'progress_photos'),
          isEmpty,
        );
      },
    );

    test(
      'fallo real de descarga bloquea el ciclo y conserva la fila',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-us004-fail-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final photos = PhotoRepository(
          db,
          documentsDir: () async => documents,
          downloader: (_) async => throw StateError('red caída'),
        );
        final remote = MemRemote();
        final iso = fixedNow.toUtc().toIso8601String();
        remote.seed('progress_photos', {
          'id': 'photo-net-fail',
          'date': '2026-12-01',
          'view': 'front',
          'path': '$userA/photo-net-fail.jpg',
          'created_at': iso,
          'updated_at': iso,
        });
        final sink = DefaultHydrationSink(
          db: db,
          photoHydrator: (id, path) =>
              photos.hydrateRemotePhoto(id: id, remotePath: path),
        );
        final engine = buildEngine(
          db,
          remote,
          sink,
          photoRunner: () => photos.uploadPending(),
        );

        await engine.runCycle();

        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, isNull);
        expect(profile.syncNeedsAttention, isTrue);
        expect(engine.status.value.status, isNot(SyncStatus.upToDate));
        final row = await db.select(db.progressPhotos).getSingle();
        expect(row.id, 'photo-net-fail');
        expect(row.uploadStatus, 'uploaded');
        expect(row.path, isEmpty);
        expect(engine.status.value.mediaPendingCount, greaterThan(0));
      },
    );

    test(
      'missing no elimina una fila local con mutación sin confirmar',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-us004-protected-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final owner =
            (await db.select(db.localProfiles).getSingle()).localUserId;
        await db
            .into(db.progressPhotos)
            .insert(
              ProgressPhotosCompanion.insert(
                id: 'photo-protected',
                localUserId: owner,
                date: DateTime(2026, 12, 1),
                view: 'front',
                path: '',
                storagePath: '$userA/photo-protected.jpg',
                uploadStatus: const Value('uploaded'),
              ),
            );
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-photo-local',
                operation: 'upsert',
                targetTable: 'progress_photos',
                payload: jsonEncode({'id': 'photo-protected'}),
                nextAttemptAt: fixedNow,
              ),
            );
        final photos = PhotoRepository(
          db,
          documentsDir: () async => documents,
          downloader: (_) async => throw const PhotoObjectNotFoundException(),
        );
        final sink = DefaultHydrationSink(
          db: db,
          photoHydrator: (id, path) =>
              photos.hydrateRemotePhoto(id: id, remotePath: path),
        );

        await sink.call(
          'progress_photos',
          [
            {
              'id': 'photo-protected',
              'date': '2026-12-01',
              'view': 'front',
              'path': '$userA/photo-protected.jpg',
              'created_at': fixedNow.toUtc().toIso8601String(),
              'updated_at': fixedNow.toUtc().toIso8601String(),
            },
          ],
          {'photo-protected'},
        );

        final rows = await db.select(db.progressPhotos).get();
        expect(rows.map((row) => row.id), ['photo-protected']);
        final queue = await db.select(db.syncQueue).get();
        expect(queue.map((item) => item.operation), ['upsert']);
        expect(queue.any((item) => item.operation == 'delete'), isFalse);
      },
    );
  });
}
