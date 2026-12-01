import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_outbox.dart';
import 'package:hevywork/data/sync/sync_payload.dart';
import 'package:hevywork/data/sync/sync_records.dart';
import 'package:hevywork/data/sync/sync_state.dart';

const String authUid = 'auth-uid-uno';

class FakeBackend {
  final Map<String, List<Map<String, dynamic>>> tables = {};
  final List<({String table, String op, Map<String, dynamic> row})> pushes = [];
  final Set<String> failingTables = {};
  final Set<String> failingPages = {};
  bool claimFails = false;
  int claimCalls = 0;
  int pageCalls = 0;
  MediaCycleResult mediaResult = MediaCycleResult.clean;
  String? Function()? userId;

  Future<void> push(String table, String op, Map<String, dynamic> row) async {
    if (failingTables.contains(table)) throw Exception('sin red');
    pushes.add((table: table, op: op, row: row));
    final rows = tables.putIfAbsent(table, () => []);
    if (op == 'delete') {
      rows.removeWhere(
        (r) =>
            r['id'] == row['id'] ||
            (table == 'exercise_preferences' &&
                r['exercise_id'] == row['exercise_id']),
      );
    } else {
      final key = table == 'exercise_preferences'
          ? (dynamic r) => r['exercise_id'] == row['exercise_id']
          : (dynamic r) => r['id'] == row['id'];
      rows.removeWhere(key);
      rows.add(Map<String, dynamic>.from(row));
    }
  }

  Future<List<Map<String, dynamic>>> fetch(
    String table,
    int offset,
    int limit,
  ) async {
    pageCalls++;
    if (failingPages.contains(table)) throw Exception('página incompleta');
    final rows = tables[table] ?? const <Map<String, dynamic>>[];
    return rows.skip(offset).take(limit).toList();
  }

  Future<MediaCycleResult> media() async => mediaResult;

  Future<void> claim(AppDatabase db, String localUserId) async {
    claimCalls++;
    if (claimFails) throw Exception('claim falló');
    // Seam realista: solo ejecuta el RPC. La persistencia de auth_user_id
    // es responsabilidad del motor, no del fake.
  }
}

void main() {
  late AppDatabase db;
  late FakeBackend backend;
  late DateTime now;
  late SyncEngine engine;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    backend = FakeBackend();
    now = DateTime(2026, 11, 30, 10);
    engine = SyncEngine(
      db,
      null,
      pusher: backend.push,
      userIdProvider: () => authUid,
      pageFetcher: backend.fetch,
      hydrationSink: DefaultHydrationSink(db: db).call,
      claimInvoker: (localUserId) => backend.claim(db, localUserId),
      mediaRunner: backend.media,
      pullTables: syncEntityOrder,
      clock: () => now,
    );
  });

  tearDown(() => db.close());

  Future<Exercise> seedCustom({String id = 'custom_a'}) async {
    final profile = await db.select(db.localProfiles).getSingle();
    return db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: id,
            name: 'Curl propio',
            bodyPart: 'upper arms',
            equipment: 'dumbbell',
            target: 'biceps',
            muscleGroup: 'biceps',
            secondaryMuscles: const Value('["brachialis"]'),
            createdAt: Value(now),
            origin: const Value('custom'),
            localUserId: Value(profile.localUserId),
            imageUploadStatus: const Value('none'),
            updatedAt: Value(now),
            restSeconds: const Value(90),
          ),
        );
  }

  Future<ExercisePreference> seedPreference({
    String exerciseId = '0001',
    int? rest = 120,
  }) async {
    final profile = await db.select(db.localProfiles).getSingle();
    return db
        .into(db.exercisePreferences)
        .insertReturning(
          ExercisePreferencesCompanion.insert(
            id: 'pref-$exerciseId',
            localUserId: profile.localUserId,
            exerciseId: exerciseId,
            restSeconds: Value(rest),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  SyncQueueCompanion queueItem({
    required String id,
    required String table,
    required Map<String, dynamic> payload,
    String operation = 'upsert',
    DateTime? createdAt,
  }) => SyncQueueCompanion.insert(
    id: id,
    operation: operation,
    targetTable: table,
    payload: jsonEncode(payload),
    nextAttemptAt: createdAt ?? now,
    createdAt: Value(createdAt ?? now),
  );

  group('outbox atómico y adopción', () {
    test(
      'fila y outbox se confirman juntas y el fallo hace rollback',
      () async {
        final sink = <Map<String, dynamic>>[];
        await db.transaction(() async {
          final profile = await db.select(db.localProfiles).getSingle();
          await db
              .into(db.exercises)
              .insert(
                ExercisesCompanion.insert(
                  id: 'custom_atomic',
                  name: 'Atómico',
                  bodyPart: 'chest',
                  equipment: 'barbell',
                  target: 'pectorals',
                  muscleGroup: 'chest',
                  createdAt: Value(now),
                  origin: const Value('custom'),
                  localUserId: Value(profile.localUserId),
                  imageUploadStatus: const Value('none'),
                  updatedAt: Value(now),
                ),
              );
          await enqueueLocal(db, 'upsert', 'custom_exercises', {
            'id': 'custom_atomic',
            'name': 'Atómico',
          });
          sink.add({'step': 'inside'});
        });

        expect(await db.select(db.exercises).get(), hasLength(1));
        expect(await db.select(db.syncQueue).get(), hasLength(1));

        await expectLater(
          db.transaction(() async {
            await enqueueLocal(db, 'upsert', 'custom_exercises', {
              'id': 'custom_fallido',
            });
            throw StateError('fallo tras encolar');
          }),
          throwsStateError,
        );
        expect(await db.select(db.syncQueue).get(), hasLength(1));
        expect(sink, hasLength(1));
      },
    );

    test('adopta pre-T-006 en orden referencial y es idempotente', () async {
      await seedCustom(id: 'custom_a');
      await seedCustom(id: 'custom_b');
      await seedPreference(exerciseId: '0001');
      await seedPreference(exerciseId: '0002', rest: null);

      final adopted = await adoptPreSyncData(db, userId: authUid, now: now);
      expect(adopted, 5);
      final items =
          await (db.select(db.syncQueue)..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
              .get();
      expect(items.map((i) => i.targetTable).toSet(), {
        'profiles',
        'custom_exercises',
        'exercise_preferences',
      });
      final customIds = items
          .where((i) => i.targetTable == 'custom_exercises')
          .map((i) => i.id)
          .toList();
      expect(customIds, [
        adoptionId('custom_exercises', 'custom_a'),
        adoptionId('custom_exercises', 'custom_b'),
      ]);
      expect(items.every((i) => i.id.startsWith('adopt_')), isTrue);

      final second = await adoptPreSyncData(db, userId: authUid, now: now);
      expect(second, 0);
      expect(await db.select(db.syncQueue).get(), hasLength(5));
    });

    test(
      'la adopción no vuelve a encolar tras confirmar (ack) la cola',
      () async {
        await seedCustom(id: 'custom_ack');
        final first = await adoptPreSyncData(db, userId: authUid, now: now);
        expect(first, greaterThan(0));
        // Simula el ack del push: todos los items confirmados se borran.
        await db.delete(db.syncQueue).go();
        final second = await adoptPreSyncData(db, userId: authUid, now: now);
        expect(
          second,
          0,
          reason: 'la marca durable debe impedir re-encolar y revertir remoto',
        );
        expect(await db.select(db.syncQueue).get(), isEmpty);
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.adoptionAuthUserId, authUid);
      },
    );

    test('la adopción se re-deriva al cambiar de cuenta', () async {
      await seedCustom(id: 'custom_account');
      expect(
        await adoptPreSyncData(db, userId: 'user-a', now: now),
        greaterThan(0),
      );
      await db.delete(db.syncQueue).go();
      expect(await adoptPreSyncData(db, userId: 'user-a', now: now), 0);

      expect(
        await adoptPreSyncData(db, userId: 'user-b', now: now),
        greaterThan(0),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.adoptionAuthUserId, 'user-b');
      await db.delete(db.syncQueue).go();
      expect(await adoptPreSyncData(db, userId: 'user-b', now: now), 0);
      expect(
        await adoptPreSyncData(db, userId: 'user-a', now: now),
        greaterThan(0),
      );
    });
  });

  group('push FIFO por entidad', () {
    test('un fallo bloquea su entidad pero otras avanzan', () async {
      await db
          .into(db.syncQueue)
          .insert(
            queueItem(
              id: 'q1',
              table: 'workouts',
              payload: {'id': 'w1'},
              createdAt: now,
            ),
          );
      await db
          .into(db.syncQueue)
          .insert(
            queueItem(
              id: 'q2',
              table: 'workouts',
              payload: {'id': 'w1'},
              createdAt: now,
            ),
          );
      await db
          .into(db.syncQueue)
          .insert(
            queueItem(
              id: 'q3',
              table: 'routines',
              payload: {'id': 'r1'},
              createdAt: now,
            ),
          );
      backend.failingTables.add('workouts');

      await engine.processQueue();

      expect(backend.pushes.map((p) => p.table), ['routines']);
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining, hasLength(2));
      expect(remaining.where((i) => i.attempts == 0), hasLength(1));
      expect(remaining.where((i) => i.attempts == 1), hasLength(1));
    });

    test('borra solo el item confirmado, no uno nuevo en vuelo', () async {
      await db
          .into(db.syncQueue)
          .insert(
            queueItem(
              id: 'q-confirm',
              table: 'workouts',
              payload: {'id': 'w1'},
            ),
          );
      var inserted = false;
      final engineWithInFlight = SyncEngine(
        db,
        null,
        pusher: (table, op, row) async {
          if (!inserted) {
            inserted = true;
            await db
                .into(db.syncQueue)
                .insert(
                  queueItem(
                    id: 'q-new',
                    table: 'workouts',
                    payload: {'id': 'w2'},
                  ),
                );
          }
          await backend.push(table, op, row);
        },
        userIdProvider: () => authUid,
        clock: () => now,
      );

      await engineWithInFlight.processQueue();
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining.map((i) => i.id), ['q-new']);
    });

    test(
      'preferencias usan identidad (usuario, ejercicio) y nulos viajan',
      () async {
        await db
            .into(db.syncQueue)
            .insert(
              queueItem(
                id: 'q-pref',
                table: 'exercise_preferences',
                payload: restoredPreferencePayload('0001', restSeconds: 120),
              ),
            );
        await engine.processQueue();

        final row = backend.pushes.single.row;
        expect(row['user_id'], authUid);
        expect(row['exercise_id'], '0001');
        expect(row['rest_seconds'], 120);
        expect(row['target'], isNull);
        expect(row['muscle_group'], isNull);
        expect(row['secondary_muscles'], isNull);
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );
  });

  group('ciclo completo, claim, pull y estado', () {
    test('un ciclo correcto fija la fecha y limpia la atención', () async {
      await db
          .into(db.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: '0001',
              name: 'Press',
              bodyPart: 'chest',
              equipment: 'barbell',
              target: 'pectorals',
              muscleGroup: 'chest',
            ),
          );
      await engine.runCycle();

      expect(backend.claimCalls, 1);
      // El prefetch de adopción lee una página por cada tabla de adopción
      // legacy ANTES del push; el pull lee el resto del orden referencial.
      expect(
        backend.pageCalls,
        syncEntityOrder.length + legacyAdoptionColumns.length,
      );
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.authUserId, authUid);
      expect(profile.lastSuccessfulSyncAt, now);
      expect(profile.syncNeedsAttention, isFalse);
      expect(engine.status.value.status, SyncStatus.upToDate);
    });

    test('fallo de claim conserva sesión, cola y activa atención', () async {
      backend.claimFails = true;
      await db
          .into(db.syncQueue)
          .insert(
            queueItem(id: 'q-claim', table: 'workouts', payload: {'id': 'w1'}),
          );

      await engine.runCycle();

      expect(backend.pushes, isEmpty);
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.authUserId, isNull);
      expect(profile.syncNeedsAttention, isTrue);
      expect(profile.lastSuccessfulSyncAt, isNull);
      expect(await db.select(db.syncQueue).get(), hasLength(1));
      expect(engine.status.value.status, SyncStatus.needsAttention);
    });

    test('snapshot parcial no borra datos ni marca Actualizado', () async {
      await seedPreference(exerciseId: '0001');
      backend.failingPages.add('exercise_preferences');

      await engine.runCycle();

      expect(await db.select(db.exercisePreferences).get(), hasLength(1));
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.lastSuccessfulSyncAt, isNull);
      expect(profile.syncNeedsAttention, isTrue);
    });

    test('pull no sobrescribe una mutación local pendiente', () async {
      await seedPreference(exerciseId: '0001', rest: 120);
      final profile = await db.select(db.localProfiles).getSingle();
      backend.tables['exercise_preferences'] = [
        {
          'id': 'pref-remota',
          'exercise_id': '0001',
          'rest_seconds': 200,
          'target': 'triceps',
          'muscle_group': 'triceps',
          'secondary_muscles': ['triceps'],
          'updated_at': now.toIso8601String(),
        },
      ];
      await db
          .into(db.syncQueue)
          .insert(
            queueItem(
              id: 'q-pending-pref',
              table: 'exercise_preferences',
              payload: {'exercise_id': '0001', 'rest_seconds': 120},
            ),
          );

      await engine.runCycle();

      final stored = await db.select(db.exercisePreferences).getSingle();
      expect(stored.restSeconds, 120);
      expect(stored.localUserId, profile.localUserId);
      expect(stored.target, isNull);
    });

    test('un fallo posterior conserva la fecha y activa atención', () async {
      await engine.runCycle();
      final first = await db.select(db.localProfiles).getSingle();
      expect(first.lastSuccessfulSyncAt, now);

      backend.failingPages.add('workouts');
      await engine.runCycle();

      final after = await db.select(db.localProfiles).getSingle();
      expect(after.lastSuccessfulSyncAt, now);
      expect(after.syncNeedsAttention, isTrue);
      expect(engine.status.value.status, SyncStatus.needsAttention);

      backend.failingPages.clear();
      await engine.runCycle();
      final recovered = await db.select(db.localProfiles).getSingle();
      expect(recovered.syncNeedsAttention, isFalse);
      expect(recovered.lastSuccessfulSyncAt, now);
    });

    test(
      'media pendiente impide Actualizado aunque la cola esté vacía',
      () async {
        backend.mediaResult = const MediaCycleResult(
          uploaded: 0,
          deleted: 0,
          failed: 1,
          pendingRemaining: 1,
        );
        await engine.runCycle();

        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, isNull);
        expect(profile.syncNeedsAttention, isTrue);
      },
    );

    test('retry reactiva dead-letter sin borrar payload ni ficheros', () async {
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: 'q-dead',
              operation: 'upsert',
              targetTable: 'workouts',
              payload: '{"id":"w1"}',
              status: const Value('dead_letter'),
              attempts: const Value(11),
              nextAttemptAt: now.add(const Duration(days: 1)),
            ),
          );
      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        const LocalProfilesCompanion(syncNeedsAttention: Value(true)),
      );

      await engine.retryDeadLetters();

      final item = await db.select(db.syncQueue).getSingleOrNull();
      expect(item, isNull);
      expect(backend.pushes, isNotEmpty);
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.syncNeedsAttention, isFalse);
      expect(profile.lastSuccessfulSyncAt, now);
    });

    test('el payload de custom deriva image_path del Auth UID real', () async {
      await seedCustom(id: 'custom_img');
      await (db.update(
        db.exercises,
      )..where((t) => t.id.equals('custom_img'))).write(
        const ExercisesCompanion(
          imageUploadStatus: Value('uploaded'),
          imageStoragePath: Value('local-user/custom_img'),
          imageMimeType: Value('image/jpeg'),
          imageHasRemote: Value(true),
        ),
      );
      final exercise = await (db.select(
        db.exercises,
      )..where((t) => t.id.equals('custom_img'))).getSingle();
      final row = buildRemoteRow(
        table: 'custom_exercises',
        payloadJson: jsonEncode(customExercisePayload(exercise)),
        userId: authUid,
      );
      expect(row['image_path'], '$authUid/custom_img');
      expect(row.containsKey('image_upload_status'), isFalse);
      expect(row.containsKey('image_has_remote'), isFalse);
      expect(row.containsKey('origin'), isFalse);
    });
  });
}
