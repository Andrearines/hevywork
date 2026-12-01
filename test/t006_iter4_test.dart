import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'custom_image_fixtures.dart';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/photo_repository.dart'
    show PhotoCycleResult;
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_outbox.dart';
import 'package:hevywork/data/sync/sync_records.dart';
import 'package:hevywork/data/sync/sync_state.dart';

const String userA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
final DateTime fixedNow = DateTime(2026, 12, 1, 10);

class PrefetchRemote {
  final Map<String, List<Map<String, dynamic>>> rows = {};
  final List<Map<String, dynamic>> pushes = [];
  String currentUser = userA;
  bool prefetchFails = false;
  bool incompletePrefetch = false;
  Future<void> Function()? duringPrefetch;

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
    if (prefetchFails) throw Exception('prefetch caído');
    if (incompletePrefetch && offset > 0) {
      throw Exception('página incompleta');
    }
    if (offset == 0) {
      final hook = duringPrefetch;
      if (hook != null) await hook();
    }
    final visible = (rows[table] ?? const <Map<String, dynamic>>[])
        .where((r) => r['user_id'] == currentUser || r['id'] == currentUser)
        .toList();
    if (incompletePrefetch) {
      return List<Map<String, dynamic>>.generate(
        limit,
        (index) => <String, dynamic>{
          'id': 'pagina-incompleta-$index',
          'user_id': currentUser,
        },
      );
    }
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
  final List<String> uploads = [];
  Uint8List? Function(String path)? downloadOverride;
  Completer<void>? downloadGate;

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    uploads.add(path);
    objects[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> download(String path) async {
    final gate = downloadGate;
    if (gate != null) await gate.future;
    return downloadOverride?.call(path) ?? objects[path];
  }

  @override
  Future<void> remove(String path) async => objects.remove(path);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> seedLegacy(
    AppDatabase db, {
    DateTime? updatedAt,
    String name = 'Rutina local pre-T-006',
  }) async {
    final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
    final rev = updatedAt ?? fixedNow.subtract(const Duration(days: 3));
    await db
        .into(db.routines)
        .insert(
          RoutinesCompanion.insert(
            id: 'r-old',
            localUserId: owner,
            name: name,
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
            name: Value('Sesión local'),
            status: const Value('finished'),
            createdAt: Value(rev),
            updatedAt: Value(rev),
          ),
        );
  }

  SyncEngine buildEngine(
    AppDatabase db,
    PrefetchRemote remote,
    DefaultHydrationSink sink,
  ) => SyncEngine(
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
    photoRunner: () async => PhotoCycleResult.clean,
    pullTables: syncEntityOrder,
    clock: () => fixedNow,
  );

  void seedRemotePair(
    PrefetchRemote remote,
    DateTime remoteRevision,
    String name,
  ) {
    remote.seed('routines', {
      'id': 'r-old',
      'name': name,
      'updated_at': remoteRevision.toUtc().toIso8601String(),
    });
    remote.seed('workouts', {
      'id': 'w-old',
      'name': 'Sesión remota $name',
      'status': 'finished',
      'started_at': remoteRevision.toUtc().toIso8601String(),
      'updated_at': remoteRevision.toUtc().toIso8601String(),
    });
  }

  group('D-169: adopción sin relojes, remoto prevalece siempre', () {
    test('skew local+días / remoto−días: 0 upsert, remoto hidratado', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final remote = PrefetchRemote();
      await seedLegacy(
        db,
        updatedAt: fixedNow.add(const Duration(days: 5)),
        name: 'Rutina local MUY nueva',
      );
      seedRemotePair(
        remote,
        fixedNow.subtract(const Duration(days: 5)),
        'Rutina remota vieja',
      );
      await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

      expect(
        remote.pushes.where((p) => p['table'] == 'routines'),
        isEmpty,
        reason: 'sin comparación de relojes: remoto existe → prevalece',
      );
      expect(remote.pushes.where((p) => p['table'] == 'workouts'), isEmpty);
      expect(
        (await db.select(db.routines).getSingle()).name,
        'Rutina remota vieja',
      );
    });

    test('skew local−días / remoto+días: 0 upsert, remoto hidratado', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final remote = PrefetchRemote();
      await seedLegacy(
        db,
        updatedAt: fixedNow.subtract(const Duration(days: 9)),
        name: 'Rutina local MUY vieja',
      );
      seedRemotePair(
        remote,
        fixedNow.add(const Duration(days: 2)),
        'Rutina remota nueva',
      );
      await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

      expect(remote.pushes.where((p) => p['table'] == 'routines'), isEmpty);
      expect(
        (await db.select(db.routines).getSingle()).name,
        'Rutina remota nueva',
      );
    });

    test(
      'local-only adopta y el reintento es idempotente (único adopt_*)',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = PrefetchRemote();
        await seedLegacy(db, name: 'Rutina sólo local');
        final engine = buildEngine(db, remote, DefaultHydrationSink(db: db));

        await engine.runCycle();
        expect(remote.rows['routines']!.single['name'], 'Rutina sólo local');
        expect(await db.select(db.syncQueue).get(), isEmpty);
        final pushesAfterFirst = remote.pushes.length;
        await engine.runCycle();
        expect(remote.pushes.length, pushesAfterFirst);
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );

    test(
      'pending/dead-letter: no adopta ni borra/reemplaza el outbox',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = PrefetchRemote();
        seedRemotePair(remote, fixedNow, 'Rutina remota');
        await seedLegacy(db, name: 'Rutina local con pendiente');
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-pending',
                operation: 'upsert',
                targetTable: 'routines',
                payload: '{"id":"r-old"}',
                status: const Value('dead_letter'),
                attempts: const Value(11),
                nextAttemptAt: fixedNow,
              ),
            );
        await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

        final queue = await db.select(db.syncQueue).get();
        expect(queue.length, 1);
        expect(queue.single.id, 'q-pending');
        expect(queue.single.status, 'dead_letter');
        expect(remote.pushes.where((p) => p['table'] == 'routines'), isEmpty);
        expect(
          (await db.select(db.routines).getSingle()).name,
          'Rutina local con pendiente',
        );
      },
    );

    test(
      'mutación DURANTE el prefetch impide adoptar ni hidratar encima',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = PrefetchRemote();
        seedRemotePair(remote, fixedNow, 'Rutina remota');
        await seedLegacy(db, name: 'Rutina local');
        remote.duringPrefetch = () async {
          await db
              .into(db.syncQueue)
              .insert(
                SyncQueueCompanion.insert(
                  id: 'q-during',
                  operation: 'upsert',
                  targetTable: 'routines',
                  payload: '{"id":"r-old"}',
                  nextAttemptAt: fixedNow,
                ),
              );
        };
        await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

        final queue = await db.select(db.syncQueue).get();
        expect(queue.length, 1);
        expect(queue.single.id, 'q-during');
        expect(
          (await db.select(db.routines).getSingle()).name,
          'Rutina local',
          reason: 'recheck transaccional: no se hidrata sobre la mutación',
        );
      },
    );

    test(
      'adopt_* anterior no confirmado se retira si el remoto ya existe',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = PrefetchRemote();
        await seedLegacy(db, name: 'Rutina local');
        final staleId = adoptionId('routines', 'r-old');
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: staleId,
                operation: 'upsert',
                targetTable: 'routines',
                payload: '{"id":"r-old"}',
                nextAttemptAt: fixedNow,
              ),
            );
        seedRemotePair(remote, fixedNow, 'Rutina remota ya presente');
        await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

        expect(
          await (db.select(
            db.syncQueue,
          )..where((t) => t.id.equals(staleId))).getSingleOrNull(),
          isNull,
          reason: 'intención de adopción retirada: el remoto ya existe',
        );
        expect(
          (await db.select(db.routines).getSingle()).name,
          'Rutina remota ya presente',
        );
      },
    );

    test('segundo dispositivo: sin relojes, remoto prevalece', () async {
      final remote = PrefetchRemote();
      seedRemotePair(remote, fixedNow, 'Rutina del dispositivo 1');
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await seedLegacy(db, name: 'Rutina del dispositivo 2');
      await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

      expect(
        remote.rows['routines']!.single['name'],
        'Rutina del dispositivo 1',
      );
      expect(
        (await db.select(db.routines).getSingle()).name,
        'Rutina del dispositivo 1',
      );
      expect(remote.pushes.where((p) => p['table'] == 'routines'), isEmpty);
    });

    test('prefetch fallo o incompleto: aborta sin push/marca/fecha, datos '
        'intactos y atención', () async {
      for (final incomplete in [false, true]) {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final remote = PrefetchRemote()
          ..prefetchFails = !incomplete
          ..incompletePrefetch = incomplete;
        await seedLegacy(db, name: 'Rutina intacta');
        await buildEngine(db, remote, DefaultHydrationSink(db: db)).runCycle();

        expect(remote.pushes, isEmpty);
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.adoptionAuthUserId, isNull);
        expect(profile.lastSuccessfulSyncAt, isNull);
        expect(profile.syncNeedsAttention, isTrue);
        expect(await db.select(db.syncQueue).get(), isEmpty);
        expect(
          (await db.select(db.routines).getSingle()).name,
          'Rutina intacta',
        );
      }
    });
  });

  group('D-170: bytes custom obligatorios', () {
    Future<void> seedCustom(AppDatabase db, {String? imagePath}) async {
      final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        LocalProfilesCompanion(adoptionAuthUserId: Value(userA)),
      );
      await db
          .into(db.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: 'custom_bytes',
              name: 'Curl propio',
              bodyPart: 'upper arms',
              equipment: 'dumbbell',
              target: 'biceps',
              muscleGroup: 'biceps',
              imagePath: Value(imagePath),
              createdAt: Value(fixedNow.subtract(const Duration(days: 1))),
              origin: const Value('custom'),
              localUserId: Value(owner),
              imageStoragePath: const Value('$userA/custom_bytes'),
              imageMimeType: const Value('image/jpeg'),
              imageUploadStatus: const Value('uploaded'),
              imageHasRemote: const Value(true),
              updatedAt: Value(fixedNow.subtract(const Duration(days: 1))),
            ),
          );
    }

    Map<String, dynamic> remoteCustom() => {
      'id': 'custom_bytes',
      'name': 'Curl propio',
      'body_part': 'upper arms',
      'equipment': 'dumbbell',
      'target': 'biceps',
      'muscle_group': 'biceps',
      'secondary_muscles': [],
      'rest_seconds': 90,
      'image_path': '$userA/custom_bytes',
      'image_mime_type': 'image/jpeg',
      'updated_at': fixedNow.toUtc().toIso8601String(),
    };

    Future<CustomExerciseMediaService> mediaService(
      AppDatabase db,
      Directory documents,
      GateMedia gateway,
    ) async => CustomExerciseMediaService(
      db: db,
      gateway: gateway,
      authUserIdProvider: () => userA,
      documentsDir: () async => documents,
      enqueueMetadata: (table, payload) async {},
    );

    test('hydrator ausente / null / corrupto / download fallido: ciclo '
        'incompleto, atención, sin fecha; siguiente pull converge', () async {
      for (final scenario in ['no-hydrator', 'null', 'corrupt', 'download']) {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter4-bytes-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final jpeg = validJpegImageBytes();
        final remote = PrefetchRemote();
        remote.seed('custom_exercises', remoteCustom());
        final gateway = GateMedia();
        switch (scenario) {
          case 'download':
            gateway.downloadOverride = (_) => throw StateError('sin red');
            break;
          case 'corrupt':
            gateway.downloadOverride = (_) => Uint8List.fromList([1, 2, 3, 4]);
            break;
          case 'null':
            gateway.downloadOverride = (_) => null;
            break;
          default:
            gateway.objects['$userA/custom_bytes'] = jpeg;
        }
        final media = await mediaService(db, documents, gateway);
        Future<ImageHydrationResult> Function(String, String, String?)?
        hydrator;
        if (scenario != 'no-hydrator') {
          hydrator = (id, path, mime) => media.hydrateImage(
            exerciseId: id,
            remotePath: path,
            mimeType: mime,
          );
        }
        final firstSink = DefaultHydrationSink(db: db, imageHydrator: hydrator);
        final firstEngine = buildEngine(db, remote, firstSink);

        await firstEngine.runCycle();
        var profile = await db.select(db.localProfiles).getSingle();
        expect(
          profile.lastSuccessfulSyncAt,
          isNull,
          reason: '$scenario no debe fijar fecha',
        );
        expect(profile.syncNeedsAttention, isTrue, reason: scenario);
        expect(
          firstEngine.status.value.mediaPendingCount,
          greaterThan(0),
          reason: scenario,
        );
        var row = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_bytes'))).getSingle();
        expect(
          row.imageStoragePath,
          '$userA/custom_bytes',
          reason: 'conserva metadata/key; offline fallback',
        );
        expect(row.imagePath, isNull, reason: scenario);

        // Siguiente pull reintenta el MISMO objeto y converge sin upload.
        gateway.downloadOverride = null;
        gateway.objects['$userA/custom_bytes'] = jpeg;
        final retrySink = DefaultHydrationSink(
          db: db,
          imageHydrator: (id, path, mime) => media.hydrateImage(
            exerciseId: id,
            remotePath: path,
            mimeType: mime,
          ),
        );
        final retryEngine = buildEngine(db, remote, retrySink);
        await retryEngine.runCycle();
        profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, fixedNow, reason: scenario);
        expect(profile.syncNeedsAttention, isFalse, reason: scenario);
        row = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_bytes'))).getSingle();
        expect(row.imagePath, isNotNull, reason: scenario);
        expect(File(row.imagePath!).existsSync(), isTrue);
        expect(await File(row.imagePath!).readAsBytes(), jpeg);
        expect(
          gateway.uploads,
          isEmpty,
          reason: 'nunca se sube un custom remoto como alta nueva',
        );
        expect(await db.select(db.exercises).get(), hasLength(1));
        expect(retryEngine.status.value.mediaPendingCount, 0);
      }
    });

    test(
      'path corrupto/offline fallback mantiene atención hasta ciclo completo',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter4-corrupt-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final corrupt = File('${documents.path}/corrupt.jpg');
        await corrupt.writeAsBytes(
          Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]),
          flush: true,
        );
        await seedCustom(db, imagePath: corrupt.path);
        final notifier = SyncStatusNotifier()..hasSession = true;
        await notifier.refresh(db);
        expect(notifier.value.mediaPendingCount, greaterThan(0));
        expect(notifier.value.status, isNot(SyncStatus.upToDate));
      },
    );

    test(
      'race A→B: cancelación no acredita A, manda B/pending/outbox/bytes',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter4-race-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final jpegA = validJpegImageBytes();
        final pngB = validPngImageBytes();
        final pathB = File('${documents.path}/b.png');
        await pathB.writeAsBytes(pngB, flush: true);
        await seedCustom(db);
        final gateway = GateMedia()
          ..objects['$userA/custom_bytes'] = jpegA
          ..downloadGate = Completer<void>();
        final media = await mediaService(db, documents, gateway);

        final pending = media.hydrateImage(
          exerciseId: 'custom_bytes',
          remotePath: '$userA/custom_bytes',
          mimeType: 'image/jpeg',
        );

        await (db.update(
          db.exercises,
        )..where((t) => t.id.equals('custom_bytes'))).write(
          ExercisesCompanion(
            imagePath: Value(pathB.path),
            imageMimeType: const Value('image/png'),
            imageUploadStatus: const Value('pending_upload'),
            updatedAt: Value(fixedNow),
          ),
        );
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-custom-b',
                operation: 'upsert',
                targetTable: 'custom_exercises',
                payload: '{"id":"custom_bytes"}',
                nextAttemptAt: fixedNow,
              ),
            );

        gateway.downloadGate!.complete();
        final outcome = await pending;
        expect(outcome, ImageHydrationResult.cancelled);
        var row = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_bytes'))).getSingle();
        expect(row.imageUploadStatus, 'pending_upload');
        expect(row.imagePath, pathB.path);
        expect(await File(pathB.path).readAsBytes(), pngB);
        expect(await db.select(db.syncQueue).get(), hasLength(1));
        expect(gateway.uploads, isEmpty);

        await db.delete(db.syncQueue).go();
        final cancelledSink = DefaultHydrationSink(
          db: db,
          imageHydrator: (id, path, mime) async =>
              ImageHydrationResult.cancelled,
        );
        await expectLater(
          cancelledSink.call(
            'custom_exercises',
            [remoteCustom()],
            {'custom_bytes'},
          ),
          completes,
          reason: 'una cancelación por edición local no es un fallo de bytes',
        );
        final failedSink = DefaultHydrationSink(
          db: db,
          imageHydrator: (id, path, mime) async => ImageHydrationResult.failed,
        );
        await expectLater(
          failedSink.call(
            'custom_exercises',
            [remoteCustom()],
            {'custom_bytes'},
          ),
          throwsA(isA<CustomImageHydrationException>()),
        );
        row = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_bytes'))).getSingle();
        expect(row.imageStoragePath, '$userA/custom_bytes');
        expect(row.imagePath, pathB.path);
        expect(
          await File(row.imagePath!).readAsBytes(),
          pngB,
          reason: 'los bytes de B no se sustituyen por los de A',
        );
      },
    );
  });
}
