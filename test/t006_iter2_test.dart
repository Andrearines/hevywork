import 'dart:io';
import 'dart:typed_data';

import 'custom_image_fixtures.dart';
import 'fake_supabase.dart';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/photo_repository.dart'
    show PhotoCycleResult, PhotoRepository;
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_outbox.dart';
import 'package:hevywork/data/sync/sync_records.dart';
import 'package:hevywork/data/sync/sync_state.dart';
import 'package:hevywork/domain/services/auth_service.dart';

const String _legacyUserA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

class MiniBackend {
  final Map<String, List<Map<String, dynamic>>> rows = {};
  final List<Map<String, dynamic>> pushes = [];
  String currentUser = _legacyUserA;
  final Set<String> failingPages = <String>{};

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
    if (failingPages.contains(table)) throw Exception('página incompleta');
    final visible = (rows[table] ?? const <Map<String, dynamic>>[])
        .where((r) => r['user_id'] == currentUser || r['id'] == currentUser)
        .toList();
    return visible.skip(offset).take(limit).toList();
  }
}

class CountingGateway implements MediaGateway {
  final Map<String, Uint8List> objects = {};
  int downloads = 0;

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    objects[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> download(String path) async {
    downloads++;
    return objects[path];
  }

  @override
  Future<void> remove(String path) async => objects.remove(path);
}

void main() {
  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_t006_iter2_'
      '${DateTime.now().microsecondsSinceEpoch}_$pid.sqlite',
    );
  });

  tearDown(() {
    if (file.existsSync()) file.deleteSync();
  });

  group('hallazgo 1: reparación de v21 intermedia en apertura', () {
    test('PRAGMA user_version=21 sin adoption_auth_user_id se repara al abrir '
        'sin bajar versión', () async {
      // Se crea una base v21 REAL (esquema completo de la entrega actual)
      // y se elimina SOLO la columna añadida en la iteración 1, sin tocar
      // user_version. Es el estado de una v21 intermedia real.
      final db = AppDatabase(NativeDatabase(file));
      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        const LocalProfilesCompanion(
          displayName: Value('Atleta'),
          unitSystem: Value('imperial'),
          sex: Value('female'),
          heightCm: Value(170.5),
          avatarUrl: Value('https://cdn.example/avatar.jpg'),
          syncNeedsAttention: Value(true),
        ),
      );
      await db.customStatement(
        'ALTER TABLE local_profiles DROP COLUMN adoption_auth_user_id',
      );
      final versionBefore = await db
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(versionBefore.read<int>('user_version'), 22);
      await db.close();

      // Reapertura: beforeOpen debe reparar la columna que falta.
      final reopened = AppDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final columns = await reopened
          .customSelect("PRAGMA table_info('local_profiles')")
          .get();
      expect(
        columns.map((r) => r.read<String>('name')),
        contains('adoption_auth_user_id'),
      );
      final versionAfter = await reopened
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(versionAfter.read<int>('user_version'), 22);

      // LocalProfile completo y datos conservados (incluida la corrección
      // T-001 de avatar_url y los metadatos de sync).
      final profile = await reopened.select(reopened.localProfiles).getSingle();
      expect(profile.displayName, 'Atleta');
      expect(profile.unitSystem, 'imperial');
      expect(profile.sex, 'female');
      expect(profile.heightCm, 170.5);
      expect(profile.avatarUrl, 'https://cdn.example/avatar.jpg');
      expect(profile.syncNeedsAttention, isTrue);
      expect(profile.adoptionAuthUserId, isNull);

      // Reapertura posterior: no reescribe DDL ni rootpage.
      final before = await reopened
          .customSelect(
            "SELECT rootpage, sql FROM sqlite_master "
            "WHERE type = 'table' AND name = 'local_profiles'",
          )
          .getSingle();
      await reopened.close();
      final again = AppDatabase(NativeDatabase(file));
      addTearDown(again.close);
      final after = await again
          .customSelect(
            "SELECT rootpage, sql FROM sqlite_master "
            "WHERE type = 'table' AND name = 'local_profiles'",
          )
          .getSingle();
      expect(after.read<int>('rootpage'), before.read<int>('rootpage'));
      expect(after.read<String>('sql'), before.read<String>('sql'));
    });
  });

  group('hallazgo 7: DATE civil sin conversión UTC', () {
    test('civilDateSeconds usa medianoche local y conserva año/mes/día', () {
      final civil = civilDateSeconds('2026-11-30')!;
      final localMidnight =
          DateTime(2026, 11, 30).millisecondsSinceEpoch ~/ 1000;
      expect(civil, localMidnight);
      final fromSeconds = DateTime.fromMillisecondsSinceEpoch(civil * 1000);
      expect(fromSeconds.year, 2026);
      expect(fromSeconds.month, 11);
      expect(fromSeconds.day, 30);
      expect(fromSeconds.hour, 0);
      expect(fromSeconds.minute, 0);
      // Propiedad válida en cualquier zona (incluida UTC): la medianoche
      // LOCAL difiere de la medianoche UTC exactamente en el offset local,
      // mientras que `DateTime.parse('2026-11-30')` daría siempre la UTC.
      final utcMidnight =
          DateTime.utc(2026, 11, 30).millisecondsSinceEpoch ~/ 1000;
      final localOffset = DateTime(2026, 11, 30).timeZoneOffset.inSeconds;
      expect(civil - utcMidnight, -localOffset);
      expect(
        civil,
        isNot(
          DateTime.parse('2026-11-30T12:00:00Z').millisecondsSinceEpoch ~/ 1000,
        ),
        reason: 'un instante UTC con hora nunca es una fecha civil',
      );
      expect(civilDateSeconds('2026-11-30T00:00:00.000'), civil);
      expect(civilDateSeconds('2026-11-30T23:45:00Z'), civil);
      expect(
        instantSeconds('2026-11-30T23:45:00Z'),
        DateTime.parse('2026-11-30T23:45:00Z').millisecondsSinceEpoch ~/ 1000,
      );
    });

    test(
      'body_metrics y progress_photos hidratan la fecha civil sin duplicar',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final sink = DefaultHydrationSink(db: db);
        final row = {
          'date': '2026-03-08',
          'weight_kg': 82.5,
          'body_fat_pct': 18.0,
          'measures_json': {'chest': 102.5},
          'notes': 'Mañana',
          'created_at': '2026-03-08T07:00:00Z',
          'updated_at': '2026-03-08T07:00:00Z',
        };
        await sink.call(
          'body_metrics',
          [row],
          {syncEntityKey('body_metrics', row)},
        );
        final metrics = await db.select(db.bodyMetrics).get();
        expect(metrics, hasLength(1));
        expect(metrics.single.date.year, 2026);
        expect(metrics.single.date.month, 3);
        expect(metrics.single.date.day, 8);
        expect(metrics.single.date.hour, 0);
        expect(metrics.single.weightKg, 82.5);
        //created_at/updated_at conservan el instante UTC, no la fecha civil.
        expect(metrics.single.createdAt.toUtc().hour, 7);

        await sink.call(
          'body_metrics',
          [row],
          {syncEntityKey('body_metrics', row)},
        );
        expect(await db.select(db.bodyMetrics).get(), hasLength(1));
        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(adoptionAuthUserId: Value('uid-civil')),
        );
        await sink.reconcileAbsences({
          'body_metrics': {syncEntityKey('body_metrics', row)},
        }, 'uid-civil');
        expect(await db.select(db.bodyMetrics).get(), hasLength(1));

        final photo = {
          'id': 'photo-civil',
          'date': '2026-03-08',
          'view': 'front',
          'path': 'uid/photo-civil.jpg',
          'created_at': '2026-03-08T07:00:00Z',
          'updated_at': '2026-03-08T07:00:00Z',
        };
        await sink.call('progress_photos', [photo], {'photo-civil'});
        final stored = await db.select(db.progressPhotos).getSingle();
        expect(stored.date.year, 2026);
        expect(stored.date.month, 3);
        expect(stored.date.day, 8);
        await sink.reconcileAbsences({
          'progress_photos': {'photo-civil'},
        }, 'uid-civil');
        expect(await db.select(db.progressPhotos).get(), hasLength(1));
      },
    );
  });

  group('hallazgo 2: perfil protegido por outbox', () {
    Future<void> seedProfile(AppDatabase db) async {
      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        const LocalProfilesCompanion(
          displayName: Value('Nombre local'),
          unitSystem: Value('metric'),
          sex: Value('male'),
          heightCm: Value(181.0),
          avatarUrl: Value('https://cdn.example/local.jpg'),
        ),
      );
    }

    final staleSnapshot = [
      {
        'id': 'auth-uid',
        'display_name': 'Nombre remoto viejo',
        'unit_system': 'imperial',
        'sex': 'female',
        'height_cm': 160.0,
        'avatar_url': 'https://cdn.example/remoto.jpg',
        'updated_at': '2020-01-01T00:00:00Z',
      },
    ];

    test(
      'pending/backoff/dead_letter impiden que un snapshot viejo pise campos',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await seedProfile(db);
        await enqueueLocal(db, 'upsert', 'profiles', {
          'display_name': 'Nombre local',
        }, now: DateTime(2026, 11, 30));
        // Backoff futuro: sigue siendo `pending`, debe proteger igual.
        await (db.update(db.syncQueue)
              ..where((t) => t.targetTable.equals('profiles')))
            .write(SyncQueueCompanion(nextAttemptAt: Value(DateTime(2027))));
        final sink = DefaultHydrationSink(db: db);
        await sink.call('profiles', staleSnapshot, {'profile'});
        var profile = await db.select(db.localProfiles).getSingle();
        expect(profile.displayName, 'Nombre local');
        expect(profile.unitSystem, 'metric');
        expect(profile.sex, 'male');
        expect(profile.heightCm, 181.0);
        expect(profile.avatarUrl, 'https://cdn.example/local.jpg');

        // dead_letter también protege.
        await (db.update(db.syncQueue)
              ..where((t) => t.targetTable.equals('profiles')))
            .write(const SyncQueueCompanion(status: Value('dead_letter')));
        await sink.call('profiles', staleSnapshot, {'profile'});
        profile = await db.select(db.localProfiles).getSingle();
        expect(profile.displayName, 'Nombre local');
        expect(profile.avatarUrl, 'https://cdn.example/local.jpg');
      },
    );

    test(
      'sin mutación sin confirmar, el snapshot confirmado sí hidrata',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await seedProfile(db);
        final sink = DefaultHydrationSink(db: db);
        await sink.call('profiles', staleSnapshot, {'profile'});
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.displayName, 'Nombre remoto viejo');
        expect(profile.unitSystem, 'imperial');
        expect(profile.avatarUrl, 'https://cdn.example/remoto.jpg');
      },
    );
  });

  group('hallazgo 3: adopción legacy y reconciliación por propietario', () {
    const userA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
    const userB = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbb';
    final now = DateTime(2026, 11, 30, 10);

    Future<void> seedLegacy(AppDatabase db) async {
      final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
      await db
          .into(db.routines)
          .insert(
            RoutinesCompanion.insert(
              id: 'r-legacy',
              localUserId: owner,
              name: 'Rutina pre-T-006',
            ),
          );
      await db
          .into(db.workouts)
          .insert(
            WorkoutsCompanion.insert(
              id: 'w-legacy',
              localUserId: owner,
              startedAt: now,
            ),
          );
      await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              id: 'we-legacy',
              workoutId: 'w-legacy',
              exerciseId: '0001',
              orderIndex: 1,
            ),
          );
      await db
          .into(db.workoutSets)
          .insert(
            WorkoutSetsCompanion.insert(
              id: 's-legacy',
              workoutExerciseId: 'we-legacy',
              orderIndex: 1,
            ),
          );
      await db
          .into(db.goals)
          .insert(
            GoalsCompanion.insert(
              id: 'g-legacy',
              localUserId: owner,
              type: 'strength',
              targetValue: 80,
            ),
          );
      await db
          .into(db.bodyMetrics)
          .insert(
            BodyMetricsCompanion.insert(
              localUserId: owner,
              date: DateTime(2026, 11, 29),
              weightKg: const Value(82.5),
            ),
          );
      await db
          .into(db.progressPhotos)
          .insert(
            ProgressPhotosCompanion.insert(
              id: 'p-legacy',
              localUserId: owner,
              date: DateTime(2026, 11, 29),
              view: 'front',
              path: '/tmp/local-p-legacy.jpg',
              storagePath: '$userA/p-legacy.jpg',
            ),
          );
    }

    SyncEngine engine(
      AppDatabase db,
      MiniBackend backend,
      DefaultHydrationSink sink,
      String userId,
    ) => SyncEngine(
      db,
      null,
      pusher: backend.push,
      userIdProvider: () => userId,
      pageFetcher: (table, offset, limit) async {
        backend.currentUser = userId;
        return backend.fetch(table, offset, limit);
      },
      hydrationSink: sink.call,
      absenceReconciler: sink.reconcileAbsences,
      claimInvoker: (localUserId) async {},
      mediaRunner: () async => MediaCycleResult.clean,
      photoRunner: () async => PhotoCycleResult.clean,
      pullTables: syncEntityOrder,
      clock: () => now,
    );

    test(
      'filas pre-T-006 sin cola sobreviven al pull y al ack posterior',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final backend = MiniBackend();
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        expect(await db.select(db.syncQueue).get(), isEmpty);
        expect(await db.select(db.routines).get(), hasLength(1));

        final sync = engine(db, backend, sink, userA);
        await sync.runCycle();
        expect(
          await db.select(db.syncQueue).get(),
          isEmpty,
          reason: 'los items de adopción se confirmaron (ack)',
        );
        expect(await db.select(db.routines).get(), hasLength(1));
        expect(await db.select(db.workouts).get(), hasLength(1));
        expect(await db.select(db.workoutSets).get(), hasLength(1));
        expect(await db.select(db.goals).get(), hasLength(1));
        expect(await db.select(db.bodyMetrics).get(), hasLength(1));
        expect(await db.select(db.progressPhotos).get(), hasLength(1));
        final adoptedTables = backend.pushes.map((p) => p['table']).toSet();
        expect(
          adoptedTables,
          containsAll([
            'routines',
            'workouts',
            'workout_exercises',
            'workout_sets',
            'goals',
            'body_metrics',
            'progress_photos',
          ]),
        );

        // Segundo ciclo completo: la marca durable impide re-adoptar y nada
        // se borra ni se revierte.
        final pushesBefore = backend.pushes.length;
        await sync.runCycle();
        expect(backend.pushes.length, pushesBefore);
        expect(await db.select(db.routines).get(), hasLength(1));
        expect(await db.select(db.progressPhotos).get(), hasLength(1));
      },
    );

    test('cambio A→B re-deriva la adopción y no destruye datos de A', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final backend = MiniBackend();
      final sink = DefaultHydrationSink(db: db);
      await seedLegacy(db);
      await engine(db, backend, sink, userA).runCycle();
      expect(await db.select(db.routines).get(), hasLength(1));

      // Segunda cuenta: el motor resetea y re-adopta para B.
      await engine(db, backend, sink, userB).runCycle();
      expect(
        (await db.select(db.localProfiles).getSingle()).adoptionAuthUserId,
        userB,
      );
      expect(await db.select(db.routines).get(), hasLength(1));
      expect(await db.select(db.workouts).get(), hasLength(1));
      expect(await db.select(db.progressPhotos).get(), hasLength(1));
      expect(
        backend.rows['routines']!.any(
          (r) => r['id'] == 'r-legacy' && r['user_id'] == userB,
        ),
        isTrue,
      );
    });

    test(
      'snapshot de otra identidad nunca borra datos del propietario',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(
            adoptionAuthUserId: Value(userA),
            authUserId: Value(userA),
          ),
        );
        final emptyKeys = <String, Set<String>>{
          for (final table in syncEntityOrder) table: <String>{},
        };
        await sink.reconcileAbsences(emptyKeys, userB);
        expect(await db.select(db.routines).get(), hasLength(1));
        expect(await db.select(db.workouts).get(), hasLength(1));
        expect(await db.select(db.goals).get(), hasLength(1));
        expect(await db.select(db.bodyMetrics).get(), hasLength(1));
        expect(await db.select(db.progressPhotos).get(), hasLength(1));
      },
    );

    test(
      'dead_letter/rechazo protege su entidad y borrado remoto legítimo',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final backend = MiniBackend();
        final sink = DefaultHydrationSink(db: db);
        await seedLegacy(db);
        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(
            adoptionAuthUserId: Value(userA),
            authUserId: Value(userA),
          ),
        );
        // Mutación local sin confirmar para w-legacy: la adopción no debe
        // crear un item que revierta su estado.
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-dead',
                operation: 'upsert',
                targetTable: 'workouts',
                payload: '{"id":"w-legacy"}',
                status: const Value('dead_letter'),
                attempts: const Value(11),
                nextAttemptAt: now,
              ),
            );
        final adopted = await adoptPreSyncData(db, userId: userB, now: now);
        final queue = await db.select(db.syncQueue).get();
        expect(
          queue.where((i) => i.targetTable == 'workouts').length,
          1,
          reason: 'w-legacy ya tiene dead_letter, no se adopta',
        );
        expect(adopted, greaterThan(0));
        expect(await db.select(db.workouts).get(), hasLength(1));

        // Reconciliación legítima: sin pending para r-legacy y con snapshot
        // vacío de la identidad vigente, la fila sí desaparece.
        await db.delete(db.syncQueue).go();
        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(adoptionAuthUserId: Value(userB)),
        );
        final emptyKeys = <String, Set<String>>{
          for (final table in syncEntityOrder) table: <String>{},
        };
        await sink.reconcileAbsences(emptyKeys, userB);
        expect(await db.select(db.routines).get(), isEmpty);
        expect(backend.rows['routines'], isNull);
      },
    );
  });

  group('hallazgo 4: replace remoto con la misma clave Storage', () {
    const uid = '11111111-1111-1111-1111-111111111111';

    test(
      'bytes A→B con la misma clave fuerzan descarga; idempotencia y remove',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter2-replace-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final bytesA = validJpegImageBytes();
        final bytesB = validPngImageBytes();
        final oldFile = File('${documents.path}/old-a.jpg');
        await oldFile.writeAsBytes(bytesA, flush: true);
        final gateway = CountingGateway()..objects['$uid/custom_x'] = bytesB;
        final media = CustomExerciseMediaService(
          db: db,
          gateway: gateway,
          authUserIdProvider: () => uid,
          documentsDir: () async => documents,
          enqueueMetadata: (table, payload) async {},
        );
        final sink = DefaultHydrationSink(
          db: db,
          imageHydrator: (id, path, mime) => media.hydrateImage(
            exerciseId: id,
            remotePath: path,
            mimeType: mime,
          ),
        );
        final owner =
            (await db.select(db.localProfiles).getSingle()).localUserId;
        final t1 = DateTime(2026, 11, 30, 9);
        await db
            .into(db.exercises)
            .insert(
              ExercisesCompanion.insert(
                id: 'custom_x',
                name: 'Con imagen',
                bodyPart: 'chest',
                equipment: 'barbell',
                target: 'pectorals',
                muscleGroup: 'chest',
                imagePath: Value(oldFile.path),
                createdAt: Value(t1),
                origin: const Value('custom'),
                localUserId: Value(owner),
                imageStoragePath: const Value('$uid/custom_x'),
                imageMimeType: const Value('image/jpeg'),
                imageUploadStatus: const Value('uploaded'),
                imageHasRemote: const Value(true),
                updatedAt: Value(t1),
              ),
            );

        Map<String, dynamic> remoteRow(String? path, DateTime revision) => {
          'id': 'custom_x',
          'name': 'Con imagen',
          'body_part': 'chest',
          'equipment': 'barbell',
          'target': 'pectorals',
          'muscle_group': 'chest',
          'secondary_muscles': [],
          'rest_seconds': 90,
          'image_path': path,
          'image_mime_type': path == null ? null : 'image/png',
          'updated_at': revision.toIso8601String(),
        };

        final t2 = DateTime(2026, 11, 30, 10);
        await sink.call(
          'custom_exercises',
          [remoteRow('$uid/custom_x', t2)],
          {'custom_x'},
        );
        var stored = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_x'))).getSingle();
        expect(stored.imageUploadStatus, 'uploaded');
        expect(stored.imageStoragePath, '$uid/custom_x');
        expect(stored.imageMimeType, 'image/png');
        expect(stored.updatedAt, t2);
        expect(stored.imagePath, isNotNull);
        expect(
          await File(stored.imagePath!).readAsBytes(),
          bytesB,
          reason: 'el archivo/UI debe mostrar el contenido de B, no de A',
        );
        expect(gateway.downloads, 1);
        expect(
          oldFile.existsSync(),
          isTrue,
          reason: 'el archivo original no se borra: puede ser necesario',
        );

        // Misma clave y misma revisión: no hay descarga innecesaria.
        await sink.call(
          'custom_exercises',
          [remoteRow('$uid/custom_x', t2)],
          {'custom_x'},
        );
        expect(gateway.downloads, 1);
        stored = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_x'))).getSingle();
        expect(await File(stored.imagePath!).readAsBytes(), bytesB);

        // Remove remoto: desvincula la referencia sin borrar archivos.
        await sink.call(
          'custom_exercises',
          [remoteRow(null, t2)],
          {'custom_x'},
        );
        stored = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals('custom_x'))).getSingle();
        expect(stored.imageUploadStatus, 'none');
        expect(stored.imagePath, isNull);
        expect(stored.imageStoragePath, isNull);
        expect(stored.imageHasRemote, isNull);
        expect(oldFile.existsSync(), isTrue);
      },
    );
  });

  group('hallazgo 5: ruta local de fotos hidratadas', () {
    test(
      'ensureLocal resuelve path vacío, actualiza la fila y es idempotente',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter2-photo-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final bytes = validJpegImageBytes();
        var downloads = 0;
        final photos = PhotoRepository(
          db,
          documentsDir: () async => documents,
          downloader: (remotePath) async {
            downloads++;
            return bytes;
          },
        );
        final owner =
            (await db.select(db.localProfiles).getSingle()).localUserId;
        await db
            .into(db.progressPhotos)
            .insert(
              ProgressPhotosCompanion.insert(
                id: 'p-hydrated',
                localUserId: owner,
                date: DateTime(2026, 11, 30),
                view: 'front',
                path: '',
                storagePath: 'uid/p-hydrated.jpg',
                uploadStatus: const Value('uploaded'),
              ),
            );
        final before = await (db.select(
          db.progressPhotos,
        )..where((t) => t.id.equals('p-hydrated'))).getSingle();
        expect(before.path, isEmpty);

        final resolved = await photos.ensureLocal(before);
        expect(resolved, isNotNull);
        expect(resolved, isNotEmpty);
        expect(File(resolved!).existsSync(), isTrue);
        expect(await File(resolved).readAsBytes(), bytes);
        final updated = await (db.select(
          db.progressPhotos,
        )..where((t) => t.id.equals('p-hydrated'))).getSingle();
        expect(updated.path, resolved);
        final photo = await photos.ensureLocalPhoto(updated);
        expect(photo?.path, resolved);

        // Idempotencia: con archivo presente no vuelve a descargar.
        final again = await photos.ensureLocal(updated);
        expect(again, resolved);
        expect(downloads, 1);
      },
    );

    test(
      'fallo de descarga deja fallback explícito y bloquea Actualizado',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await Directory.systemTemp.createTemp(
          't006-iter2-photo-fail-',
        );
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final photos = PhotoRepository(
          db,
          documentsDir: () async => documents,
          downloader: (remotePath) async => throw StateError('Storage caído'),
        );
        final owner =
            (await db.select(db.localProfiles).getSingle()).localUserId;
        await db
            .into(db.progressPhotos)
            .insert(
              ProgressPhotosCompanion.insert(
                id: 'p-fail',
                localUserId: owner,
                date: DateTime(2026, 11, 30),
                view: 'front',
                path: '',
                storagePath: 'uid/p-fail.jpg',
                uploadStatus: const Value('uploaded'),
              ),
            );
        final stored = await db.select(db.progressPhotos).getSingle();
        expect(await photos.ensureLocal(stored), isNull);
        expect(await photos.ensureLocalPhoto(stored), isNull);
        expect((await db.select(db.progressPhotos).getSingle()).path, isEmpty);

        final result = await photos.uploadPending();
        expect(result.fullyComplete, isFalse);
        expect(result.failed, greaterThan(0));
        expect(result.pendingRemaining, greaterThan(0));
      },
    );
  });

  group('hallazgo 6: reset A→B con AuthService real', () {
    test(
      'authUserId=B escrito antes del ciclo no hereda Actualizado de A',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final backend = MiniBackend();
        final sink = DefaultHydrationSink(db: db);
        final now = DateTime(2026, 11, 30, 10);
        var currentUser = 'user-A';
        var claimCalls = 0;
        final engine = SyncEngine(
          db,
          null,
          pusher: backend.push,
          userIdProvider: () => currentUser,
          pageFetcher: (table, offset, limit) async {
            backend.currentUser = currentUser;
            return backend.fetch(table, offset, limit);
          },
          hydrationSink: sink.call,
          absenceReconciler: sink.reconcileAbsences,
          claimInvoker: (localUserId) async => claimCalls++,
          mediaRunner: () async => MediaCycleResult.clean,
          photoRunner: () async => PhotoCycleResult.clean,
          pullTables: syncEntityOrder,
          clock: () => now,
        );

        // Login A real: AuthService persiste auth_user_id = user-A.
        final authA = AuthService(
          FakeSupabase(FakeGoTrue()..overrideUserId = 'user-A'),
          db,
        );
        await authA.signInWithEmail(email: 'a@example.com', password: 'clave');
        expect(
          (await db.select(db.localProfiles).getSingle()).authUserId,
          'user-A',
        );
        await engine.runCycle();
        var profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, now);
        expect(profile.adoptionAuthUserId, 'user-A');
        expect(engine.status.value.status, SyncStatus.upToDate);

        // Login B real: escribe auth_user_id = user-B ANTES de runCycle.
        // El motor NO puede fiarse de `authUserId != userId`.
        final authB = AuthService(
          FakeSupabase(FakeGoTrue()..overrideUserId = 'user-B'),
          db,
        );
        await authB.signInWithEmail(email: 'b@example.com', password: 'clave');
        profile = await db.select(db.localProfiles).getSingle();
        expect(profile.authUserId, 'user-B');
        expect(profile.adoptionAuthUserId, 'user-A');
        currentUser = 'user-B';
        // Fallo del pull de B: nunca debe mostrarse «Actualizado» de A.
        // Tabla que SÍ se descarga en el pull pero NO se prefetchea en la
        // adopción: el prefetch tiene éxito, la adopción se fija para B y el
        // fallo posterior es del pull (no de la lectura previa).
        backend.failingPages.add('exercise_preferences');
        await engine.runCycle();

        profile = await db.select(db.localProfiles).getSingle();
        expect(
          profile.lastSuccessfulSyncAt,
          isNull,
          reason: 'la fecha de A se resetea con la identidad persistente',
        );
        expect(profile.syncNeedsAttention, isTrue);
        expect(profile.adoptionAuthUserId, 'user-B');
        expect(engine.status.value.status, SyncStatus.needsAttention);
        expect(engine.status.value.lastSuccessfulSyncAt, isNull);
        expect(
          claimCalls,
          0,
          reason:
              'el claim lo ejecutó AuthService en el login; el motor '
              'no repite la RPC cuando auth_user_id ya está persistido',
        );
      },
    );
  });

  group('hallazgo 1: preservación de la reparación v20', () {
    test(
      'la reparación v20 intermedia sigue activa con user_version=21',
      () async {
        // Esquema v20 intermedia real (sin image_has_remote y con CHECK viejo)
        // pero con user_version=21: beforeOpen debe seguir reparando exercises.
        final db = AppDatabase(NativeDatabase(file));
        await db.customStatement('PRAGMA foreign_keys = OFF');
        await db.customStatement('DROP TABLE exercises');
        await db.customStatement('''
        CREATE TABLE exercises (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          body_part TEXT NOT NULL,
          equipment TEXT NOT NULL,
          target TEXT NOT NULL,
          muscle_group TEXT NOT NULL,
          secondary_muscles TEXT NULL,
          media_id TEXT NULL,
          image_path TEXT NULL,
          gif_path TEXT NULL,
          attribution TEXT NULL,
          created_at INTEGER NULL,
          origin TEXT NOT NULL DEFAULT 'catalog'
            CHECK(origin IN ('catalog','custom')),
          local_user_id TEXT NULL CHECK((origin = 'custom' AND
            local_user_id IS NOT NULL) OR (origin = 'catalog' AND
            local_user_id IS NULL)),
          image_storage_path TEXT NULL,
          image_mime_type TEXT NULL CHECK(image_mime_type IS NULL OR
            image_mime_type IN ('image/jpeg','image/png','image/webp')),
          image_upload_status TEXT NULL,
          updated_at INTEGER NULL,
          rest_seconds INTEGER NOT NULL DEFAULT 90
        )
      ''');
        await db.customStatement(
          "INSERT INTO exercises (id, name, body_part, equipment, target, "
          "muscle_group, origin, local_user_id, image_upload_status, "
          "updated_at) VALUES ('custom_legacy', 'Custom', 'chest', 'barbell', "
          "'pectorals', 'pectorals', 'custom', 'owner-local', NULL, 1)",
        );
        await db.customStatement('PRAGMA user_version = 21');
        await db.close();

        final reopened = AppDatabase(NativeDatabase(file));
        addTearDown(reopened.close);
        final columns = await reopened
            .customSelect("PRAGMA table_info('exercises')")
            .get();
        expect(
          columns.map((r) => r.read<String>('name')),
          contains('image_has_remote'),
        );
        final legacy = await (reopened.select(
          reopened.exercises,
        )..where((t) => t.id.equals('custom_legacy'))).getSingle();
        expect(legacy.imageUploadStatus, 'none');
        final version = await reopened
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), 22);
      },
    );
  });
}
