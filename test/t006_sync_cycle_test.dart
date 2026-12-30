import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/consent_sync.dart';
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_outbox.dart';
import 'package:hevywork/data/sync/sync_payload.dart';
import 'package:hevywork/data/sync/sync_records.dart';
import 'package:hevywork/data/sync/sync_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const String authUid = 'auth-uid-uno';

const Map<String, String> consentVersions = <String, String>{
  'C-01': 'terminos-v1.0',
  'C-02': 'privacidad-v1.0',
};

const String legacyConsentAdoptId = 'adopt_12_user_consents_null';
const String legacyConsentStrayId = 'legacy-consent-without-consent-id';

const String us003WorkoutSetId = '00000000-0000-4000-8000-000000000001';
const String us003WorkoutExerciseId = '00000000-0000-4000-8000-000000000002';
const String us003WorkoutId = '00000000-0000-4000-8000-000000000003';
const String us003RoutineSetId = '10000000-0000-4000-8000-000000000001';
const String us003RoutineExerciseId = '10000000-0000-4000-8000-000000000002';
const String us003RoutineId = '10000000-0000-4000-8000-000000000003';
const String us003BoundaryWorkoutId = '50000000-0000-4000-8000-000000000003';
const String us003BlockedFirstWorkoutId =
    '20000000-0000-4000-8000-000000000001';
const String us003BlockedSecondWorkoutId =
    '20000000-0000-4000-8000-000000000002';
const String us003BlockingRoutineId = '20000000-0000-4000-8000-000000000003';

const Map<String, String> us003ParentTables = <String, String>{
  'workout_exercises': 'workouts',
  'workout_sets': 'workout_exercises',
  'routine_exercises': 'routines',
  'routine_sets': 'routine_exercises',
};

const Map<String, String> us003ParentKeyColumns = <String, String>{
  'workout_exercises': 'workout_id',
  'workout_sets': 'workout_exercise_id',
  'routine_exercises': 'routine_id',
  'routine_sets': 'routine_exercise_id',
};

class ReferentialBackend {
  ReferentialBackend(this.backend);

  final FakeBackend backend;
  final List<String> attemptedTables = <String>[];
  final List<Set<String>> parentIdsAtAttempt = <Set<String>>[];
  final List<String> violations = <String>[];

  Future<void> push(String table, String op, Map<String, dynamic> row) async {
    attemptedTables.add(table);
    final parentTable =
        us003ParentTables[table] ?? (table == 'workouts' ? 'routines' : null);
    final column =
        us003ParentKeyColumns[table] ??
        (table == 'workouts' ? 'routine_id' : null);
    if (parentTable == null || column == null) {
      parentIdsAtAttempt.add(const <String>{});
      await backend.push(table, op, row);
      return;
    }
    final parentIds =
        (backend.tables[parentTable] ?? const <Map<String, dynamic>>[])
            .map((r) => '${r['id']}')
            .toSet();
    parentIdsAtAttempt.add(parentIds);
    final parentId = row[column];
    if (parentId != null && !parentIds.contains('$parentId')) {
      final constraint = '${table}_${column}_fkey';
      violations.add(constraint);
      throw StateError(
        'insert or update on table "$table" violates foreign key '
        'constraint "$constraint"',
      );
    }
    await backend.push(table, op, row);
  }
}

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
    int attempts = 0,
    String status = 'pending',
    DateTime? createdAt,
    DateTime? nextAttemptAt,
  }) => SyncQueueCompanion.insert(
    id: id,
    operation: operation,
    targetTable: table,
    payload: jsonEncode(payload),
    attempts: Value(attempts),
    status: Value(status),
    nextAttemptAt: nextAttemptAt ?? createdAt ?? now,
    createdAt: Value(createdAt ?? now),
  );

  Future<void> seedConsents() async {
    final profile = await db.select(db.localProfiles).getSingle();
    final repository = createConsentRepositoryWithSync(db, engine);
    for (final entry in consentVersions.entries) {
      await repository.grant(
        localUserId: profile.localUserId,
        consentKey: entry.key,
        version: entry.value,
      );
    }
  }

  Map<String, dynamic> payloadOf(SyncQueueData item) =>
      jsonDecode(item.payload) as Map<String, dynamic>;

  Future<void> seedLegacyConsentIntents() async {
    final profile = await db.select(db.localProfiles).getSingle();
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: legacyConsentAdoptId,
            operation: 'upsert',
            targetTable: 'user_consents',
            payload: jsonEncode({
              'consent_key': 'C-01',
              'local_user_id': profile.localUserId,
              'granted': true,
              'version': consentVersions['C-01'],
            }),
            status: const Value('dead_letter'),
            attempts: const Value(11),
            nextAttemptAt: now.add(const Duration(days: 1)),
            createdAt: Value(now.subtract(const Duration(days: 1))),
          ),
        );
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: legacyConsentStrayId,
            operation: 'upsert',
            targetTable: 'user_consents',
            payload: jsonEncode({
              'consent_key': 'C-02',
              'local_user_id': profile.localUserId,
              'granted': true,
              'version': consentVersions['C-02'],
            }),
            nextAttemptAt: now,
            createdAt: Value(now),
          ),
        );
    await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
      const LocalProfilesCompanion(syncNeedsAttention: Value(true)),
    );
  }

  SyncEngine engineCapturingQueueAtPush(List<Set<String>> snapshots) =>
      SyncEngine(
        db,
        null,
        pusher: (table, op, row) async {
          final items = await db.select(db.syncQueue).get();
          snapshots.add(items.map((i) => i.id).toSet());
          await backend.push(table, op, row);
        },
        userIdProvider: () => authUid,
        pageFetcher: backend.fetch,
        hydrationSink: DefaultHydrationSink(db: db).call,
        claimInvoker: (localUserId) => backend.claim(db, localUserId),
        mediaRunner: backend.media,
        pullTables: syncEntityOrder,
        clock: () => now,
      );

  SyncEngine us003Engine(ReferentialBackend fake) => SyncEngine(
    db,
    null,
    pusher: fake.push,
    userIdProvider: () => authUid,
    clock: () => now,
  );

  Future<void> seedUs003(List<SyncQueueCompanion> items) async {
    for (final item in items) {
      await db.into(db.syncQueue).insert(item);
    }
  }

  List<SyncQueueCompanion> us003WorkoutChain({
    required String workoutId,
    required String exerciseId,
    required String setId,
  }) => [
    queueItem(
      id: workoutId,
      table: 'workouts',
      payload: {'id': 'w1', 'name': 'Sesión'},
      createdAt: now,
    ),
    queueItem(
      id: exerciseId,
      table: 'workout_exercises',
      payload: {
        'id': 'we1',
        'workout_id': 'w1',
        'exercise_id': '0001',
        'order_index': 0,
      },
      createdAt: now,
    ),
    queueItem(
      id: setId,
      table: 'workout_sets',
      payload: {'id': 'ws1', 'workout_exercise_id': 'we1', 'order_index': 0},
      createdAt: now,
    ),
  ];

  List<SyncQueueCompanion> us003RoutineChain({
    required String routineId,
    required String exerciseId,
    required String setId,
  }) => [
    queueItem(
      id: routineId,
      table: 'routines',
      payload: {'id': 'r1', 'name': 'Rutina'},
      createdAt: now,
    ),
    queueItem(
      id: exerciseId,
      table: 'routine_exercises',
      payload: {
        'id': 're1',
        'routine_id': 'r1',
        'exercise_id': '0001',
        'order_index': 0,
      },
      createdAt: now,
    ),
    queueItem(
      id: setId,
      table: 'routine_sets',
      payload: {'id': 'rs1', 'routine_exercise_id': 're1', 'order_index': 0},
      createdAt: now,
    ),
  ];

  String us003Date(int index) {
    final date = DateTime(2026, 1, 1).add(Duration(days: index));
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  List<SyncQueueCompanion> us003BodyMetrics(int count) => [
    for (var i = 0; i < count; i++)
      queueItem(
        id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
        table: 'body_metrics',
        payload: {'date': us003Date(i), 'weight_kg': 70},
        createdAt: now,
      ),
  ];

  group('US-001 consentimientos en el login', () {
    test('el whitelist de adopción legacy excluye user_consents', () {
      expect(legacyAdoptionColumns.containsKey('user_consents'), isFalse);
      expect(legacyAdoptionColumns, hasLength(9));
    });

    test(
      'la adopción no encola intenciones de user_consents ni identidad null',
      () async {
        await seedConsents();
        await adoptPreSyncData(db, userId: authUid, now: now);

        final items = await db.select(db.syncQueue).get();
        expect(
          items.where(
            (i) => i.id.startsWith('adopt_') && i.id.contains('user_consents'),
          ),
          isEmpty,
        );
        for (final item in items) {
          expect(
            syncEntityKey(item.targetTable, payloadOf(item)),
            isNot('null'),
          );
        }
        final consentItems = items
            .where((i) => i.targetTable == 'user_consents')
            .toList();
        expect(consentItems, hasLength(2));
        expect(
          consentItems
              .map((i) => syncEntityKey('user_consents', payloadOf(i)))
              .toSet(),
          {'C-01', 'C-02'},
        );
        expect(consentItems.every((i) => !i.id.startsWith('adopt_')), isTrue);
        expect(consentItems.every((i) => i.status == 'pending'), isTrue);
      },
    );

    test('el ciclo de login sube C-01/C-02 y termina Actualizado', () async {
      await seedConsents();
      await engine.runCycle();

      final consentPushes = backend.pushes
          .where((p) => p.table == 'user_consents')
          .toList();
      expect(consentPushes, hasLength(2));
      expect(consentPushes.map((p) => p.row['consent_id']).toSet(), {
        'C-01',
        'C-02',
      });
      for (final push in consentPushes) {
        final consentId = push.row['consent_id'] as String;
        expect(push.op, 'upsert');
        expect(push.row['user_id'], authUid);
        expect(push.row['granted'], isTrue);
        expect(push.row['version'], consentVersions[consentId]);
        expect(push.row['granted_at'], isA<String>());
        expect(DateTime.tryParse(push.row['granted_at'] as String), isNotNull);
        expect(push.row['revoked_at'], isNull);
      }

      final queue = await db.select(db.syncQueue).get();
      expect(queue.where((i) => i.targetTable == 'user_consents'), isEmpty);
      expect(queue.where((i) => i.id.contains('user_consents')), isEmpty);
      expect(queue.where((i) => i.status == 'dead_letter'), isEmpty);
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.syncNeedsAttention, isFalse);
      expect(engine.status.value.status, SyncStatus.upToDate);
      expect(engine.status.value.pendingCount, 0);
      expect(engine.status.value.deadLetterCount, 0);
    });
  });

  group('US-002 cola local con consentimientos legacy inválidos', () {
    test(
      'el ciclo purga la basura antes del push y conserva C-01/C-02',
      () async {
        await seedLegacyConsentIntents();
        await seedConsents();

        final initial = await db.select(db.syncQueue).get();
        final initialIds = initial.map((i) => i.id).toSet();
        expect(initialIds.contains(legacyConsentAdoptId), isTrue);
        expect(initialIds.contains(legacyConsentStrayId), isTrue);
        final validIds = initial
            .where(
              (i) =>
                  i.targetTable == 'user_consents' &&
                  payloadOf(i).containsKey('consent_id'),
            )
            .map((i) => i.id)
            .toSet();
        expect(validIds, hasLength(2));
        expect(
          (await db.select(db.localProfiles).getSingle()).syncNeedsAttention,
          isTrue,
        );

        final queueAtPush = <Set<String>>[];
        engine = engineCapturingQueueAtPush(queueAtPush);
        await engine.runCycle();

        expect(queueAtPush, isNotEmpty);
        for (final snapshot in queueAtPush) {
          expect(snapshot.contains(legacyConsentAdoptId), isFalse);
          expect(snapshot.contains(legacyConsentStrayId), isFalse);
        }
        expect(validIds.every(queueAtPush.first.contains), isTrue);
        final consentPushes = backend.pushes
            .where((p) => p.table == 'user_consents')
            .toList();
        expect(consentPushes, hasLength(2));
        expect(consentPushes.map((p) => p.row['consent_id']).toSet(), {
          'C-01',
          'C-02',
        });
        for (final push in consentPushes) {
          expect(push.op, 'upsert');
          expect(push.row['user_id'], authUid);
        }
        expect(await db.select(db.syncQueue).get(), isEmpty);
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.syncNeedsAttention, isFalse);
        expect(profile.lastSuccessfulSyncAt, now);
        expect(engine.status.value.status, SyncStatus.upToDate);
        expect(engine.status.value.pendingCount, 0);
        expect(engine.status.value.deadLetterCount, 0);
      },
    );

    test('un segundo ciclo no borra ni empuja de más', () async {
      await seedLegacyConsentIntents();
      await seedConsents();

      await engine.runCycle();
      final pushesAfterFirst = backend.pushes.length;
      expect(await db.select(db.syncQueue).get(), isEmpty);

      await engine.runCycle();

      expect(backend.pushes, hasLength(pushesAfterFirst));
      expect(
        backend.pushes
            .skip(pushesAfterFirst)
            .where((p) => p.table == 'user_consents'),
        isEmpty,
      );
      expect(await db.select(db.syncQueue).get(), isEmpty);
      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.syncNeedsAttention, isFalse);
      expect(profile.lastSuccessfulSyncAt, now);
      expect(engine.status.value.status, SyncStatus.upToDate);
    });

    test(
      'retryDeadLetters descarta el dead letter histórico y cierra el ciclo',
      () async {
        await seedLegacyConsentIntents();
        await seedConsents();

        await engine.retryDeadLetters();

        final queue = await db.select(db.syncQueue).get();
        expect(queue.map((i) => i.id).contains(legacyConsentAdoptId), isFalse);
        expect(queue.map((i) => i.id).contains(legacyConsentStrayId), isFalse);
        expect(queue.where((i) => i.status == 'dead_letter'), isEmpty);
        expect(queue, isEmpty);
        final consentPushes = backend.pushes
            .where((p) => p.table == 'user_consents')
            .toList();
        expect(consentPushes, hasLength(2));
        expect(consentPushes.map((p) => p.row['consent_id']).toSet(), {
          'C-01',
          'C-02',
        });
        for (final push in consentPushes) {
          expect(push.op, 'upsert');
          expect(push.row['user_id'], authUid);
        }
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.syncNeedsAttention, isFalse);
        expect(profile.lastSuccessfulSyncAt, now);
        expect(engine.status.value.status, SyncStatus.upToDate);
        expect(engine.status.value.pendingCount, 0);
        expect(engine.status.value.deadLetterCount, 0);
      },
    );

    test(
      'la limpieza respeta deletes, otras tablas y payloads no decodificables',
      () async {
        final later = now.add(const Duration(days: 1));
        final survivors = <String>[
          'consent-delete-intent',
          'adopt_07_workouts_w1',
          'consent-broken-payload',
          'consent-non-object-payload',
        ];
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: survivors[0],
                operation: 'delete',
                targetTable: 'user_consents',
                payload: '{"consent_id":"C-09"}',
                nextAttemptAt: later,
                createdAt: Value(now),
              ),
            );
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: survivors[1],
                operation: 'upsert',
                targetTable: 'workouts',
                payload: '{"id":"w1"}',
                nextAttemptAt: later,
                createdAt: Value(now),
              ),
            );
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: survivors[2],
                operation: 'upsert',
                targetTable: 'user_consents',
                payload: '{roto',
                nextAttemptAt: later,
                createdAt: Value(now),
              ),
            );
        await db
            .into(db.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: survivors[3],
                operation: 'upsert',
                targetTable: 'user_consents',
                payload: '[1,2]',
                nextAttemptAt: later,
                createdAt: Value(now),
              ),
            );
        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(syncNeedsAttention: Value(true)),
        );

        await engine.runCycle();

        final ids = (await db.select(db.syncQueue).get())
            .map((i) => i.id)
            .toSet();
        for (final id in survivors) {
          expect(ids.contains(id), isTrue);
        }
        expect(
          backend.pushes.where((p) => p.table == 'user_consents'),
          isEmpty,
        );
        final profile = await db.select(db.localProfiles).getSingle();
        // Con el fix: syncNeedsAttention se limpia cuando no hay fallos duros,
        // aunque queden items pendientes legítimos
        expect(profile.syncNeedsAttention, isFalse);
        expect(profile.lastSuccessfulSyncAt, isNull);
        expect(engine.status.value.pendingCount, survivors.length);
      },
    );
  });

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

  group('US-003 orden de push padre→hijo', () {
    test(
      'US-003 workout con el mismo createdAt se empuja padre→hijo',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        await seedUs003(
          us003WorkoutChain(
            workoutId: us003WorkoutId,
            exerciseId: us003WorkoutExerciseId,
            setId: us003WorkoutSetId,
          ),
        );

        await engine.processQueue();

        expect(fake.attemptedTables, [
          'workouts',
          'workout_exercises',
          'workout_sets',
        ]);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), [
          'workouts',
          'workout_exercises',
          'workout_sets',
        ]);
        expect(fake.parentIdsAtAttempt[1], contains('w1'));
        expect(fake.parentIdsAtAttempt[2], contains('we1'));
        expect(backend.pushes[1].row['workout_id'], 'w1');
        expect(backend.pushes[2].row['workout_exercise_id'], 'we1');
        final queue = await db.select(db.syncQueue).get();
        expect(queue, isEmpty);
        expect(queue.where((i) => i.attempts > 0), isEmpty);
      },
    );

    test(
      'US-003 routine con el mismo createdAt se empuja padre→hijo',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        await seedUs003(
          us003RoutineChain(
            routineId: us003RoutineId,
            exerciseId: us003RoutineExerciseId,
            setId: us003RoutineSetId,
          ),
        );

        await engine.processQueue();

        expect(fake.attemptedTables, [
          'routines',
          'routine_exercises',
          'routine_sets',
        ]);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), [
          'routines',
          'routine_exercises',
          'routine_sets',
        ]);
        expect(fake.parentIdsAtAttempt[1], contains('r1'));
        expect(fake.parentIdsAtAttempt[2], contains('re1'));
        expect(backend.pushes[1].row['routine_id'], 'r1');
        expect(backend.pushes[2].row['routine_exercise_id'], 're1');
        final queue = await db.select(db.syncQueue).get();
        expect(queue, isEmpty);
        expect(queue.where((i) => i.attempts > 0), isEmpty);
      },
    );

    test('US-003 el rango se ordena antes de take(50)', () async {
      final fake = ReferentialBackend(backend);
      engine = us003Engine(fake);
      final chain = us003WorkoutChain(
        workoutId: us003BoundaryWorkoutId,
        exerciseId: us003WorkoutExerciseId,
        setId: us003WorkoutSetId,
      );
      await seedUs003([...chain, ...us003BodyMetrics(49)]);
      expect(await db.select(db.syncQueue).get(), hasLength(52));

      await engine.processQueue();

      expect(fake.attemptedTables.take(3), [
        'workouts',
        'workout_exercises',
        'workout_sets',
      ]);
      expect(fake.violations, isEmpty);
      expect(fake.attemptedTables, hasLength(50));
      expect(backend.pushes, hasLength(50));
      expect(fake.parentIdsAtAttempt[1], contains('w1'));
      expect(fake.parentIdsAtAttempt[2], contains('we1'));
      expect(
        backend.pushes.where((p) => p.table == 'body_metrics'),
        hasLength(47),
      );

      final remaining = await db.select(db.syncQueue).get();
      expect(remaining, hasLength(2));
      expect(remaining.map((i) => i.targetTable), everyElement('body_metrics'));
      expect(
        remaining.every((i) => i.status == 'pending' && i.attempts == 0),
        isTrue,
      );
      final remainingDates = remaining.map((i) => payloadOf(i)['date']).toSet();
      final pushedDates = backend.pushes
          .where((p) => p.table == 'body_metrics')
          .map((p) => p.row['date'])
          .toSet();
      expect(remainingDates.intersection(pushedDates), isEmpty);
    });

    test('US-003 conserva bloqueo por entidad, backoff y contadores', () async {
      final fake = ReferentialBackend(backend);
      engine = us003Engine(fake);
      await seedUs003([
        queueItem(
          id: us003BlockedFirstWorkoutId,
          table: 'workouts',
          payload: {'id': 'w1'},
          createdAt: now,
        ),
        queueItem(
          id: us003BlockedSecondWorkoutId,
          table: 'workouts',
          payload: {'id': 'w1'},
          createdAt: now,
        ),
        queueItem(
          id: us003BlockingRoutineId,
          table: 'routines',
          payload: {'id': 'r1'},
          createdAt: now,
        ),
      ]);
      backend.failingTables.add('workouts');

      await engine.processQueue();

      expect(fake.attemptedTables, ['routines', 'workouts']);
      expect(backend.pushes.map((p) => p.table), ['routines']);
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining, hasLength(2));
      expect(remaining.every((i) => i.status == 'pending'), isTrue);
      expect(remaining.where((i) => i.attempts == 0), hasLength(1));
      expect(remaining.where((i) => i.attempts == 1), hasLength(1));
      expect(
        remaining.where((i) => i.nextAttemptAt.isAfter(now)),
        hasLength(1),
      );
    });
  });

  group('US-005 push seguro con padres no confirmados y limpieza', () {
    SyncEngine fullCycleEngine(ReferentialBackend fake) => SyncEngine(
      db,
      null,
      pusher: fake.push,
      userIdProvider: () => authUid,
      pageFetcher: backend.fetch,
      hydrationSink: DefaultHydrationSink(db: db).call,
      claimInvoker: (localUserId) => backend.claim(db, localUserId),
      mediaRunner: backend.media,
      pullTables: syncEntityOrder,
      clock: () => now,
    );

    Future<void> verifyBackoffChain({
      required List<SyncQueueCompanion> chain,
      required List<String> expectedTables,
    }) async {
      final fake = ReferentialBackend(backend);
      engine = us003Engine(fake);
      final backoff = now.add(const Duration(seconds: 30));
      await seedUs003(chain);

      await engine.processQueue();

      expect(fake.attemptedTables, isEmpty);
      expect(fake.violations, isEmpty);
      expect(backend.pushes, isEmpty);
      final queued = await db.select(db.syncQueue).get();
      final parent = queued.where((i) => i.attempts == 1).toList();
      expect(parent, hasLength(1));
      expect(parent.single.status, 'pending');
      expect(parent.single.nextAttemptAt, backoff);
      final children = queued.where((i) => i.attempts == 0).toList();
      expect(children, hasLength(2));
      for (final child in children) {
        expect(child.status, 'pending');
        expect(child.nextAttemptAt, now);
      }

      now = backoff;
      await engine.processQueue();

      expect(fake.attemptedTables, expectedTables);
      expect(fake.violations, isEmpty);
      expect(backend.pushes.map((p) => p.table), expectedTables);
      expect(await db.select(db.syncQueue).get(), isEmpty);
    }

    test(
      'US-005 padre en backoff no permite empujar hijos (workouts)',
      () async {
        final backoff = now.add(const Duration(seconds: 30));
        await verifyBackoffChain(
          chain: [
            queueItem(
              id: 'q-parent-workout',
              table: 'workouts',
              payload: {'id': 'w1', 'name': 'Sesión'},
              attempts: 1,
              createdAt: now,
              nextAttemptAt: backoff,
            ),
            queueItem(
              id: 'q-child-exercise',
              table: 'workout_exercises',
              payload: {
                'id': 'we1',
                'workout_id': 'w1',
                'exercise_id': '0001',
                'order_index': 0,
              },
              createdAt: now,
            ),
            queueItem(
              id: 'q-child-set',
              table: 'workout_sets',
              payload: {
                'id': 'ws1',
                'workout_exercise_id': 'we1',
                'order_index': 0,
              },
              createdAt: now,
            ),
          ],
          expectedTables: ['workouts', 'workout_exercises', 'workout_sets'],
        );
      },
    );

    test(
      'US-005 padre en backoff no permite empujar hijos (routines)',
      () async {
        final backoff = now.add(const Duration(seconds: 30));
        await verifyBackoffChain(
          chain: [
            queueItem(
              id: 'q-parent-routine',
              table: 'routines',
              payload: {'id': 'r1', 'name': 'Rutina'},
              attempts: 1,
              createdAt: now,
              nextAttemptAt: backoff,
            ),
            queueItem(
              id: 'q-child-routine-exercise',
              table: 'routine_exercises',
              payload: {
                'id': 're1',
                'routine_id': 'r1',
                'exercise_id': '0001',
                'order_index': 0,
              },
              createdAt: now,
            ),
            queueItem(
              id: 'q-child-routine-set',
              table: 'routine_sets',
              payload: {
                'id': 'rs1',
                'routine_exercise_id': 're1',
                'order_index': 0,
              },
              createdAt: now,
            ),
          ],
          expectedTables: ['routines', 'routine_exercises', 'routine_sets'],
        );
      },
    );

    test(
      'US-005 padre en dead letter bloquea y retryDeadLetters drena la cadena',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        final future = now.add(const Duration(days: 1));
        await seedUs003([
          queueItem(
            id: 'q-dead-parent',
            table: 'workouts',
            payload: {'id': 'w1', 'name': 'Sesión'},
            attempts: 11,
            status: 'dead_letter',
            createdAt: now,
            nextAttemptAt: future,
          ),
          queueItem(
            id: 'q-dead-exercise',
            table: 'workout_exercises',
            payload: {
              'id': 'we1',
              'workout_id': 'w1',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-dead-set',
            table: 'workout_sets',
            payload: {
              'id': 'ws1',
              'workout_exercise_id': 'we1',
              'order_index': 0,
            },
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, isEmpty);
        expect(fake.violations, isEmpty);
        expect(backend.pushes, isEmpty);
        final before = await db.select(db.syncQueue).get();
        final parentBefore = before.firstWhere((i) => i.id == 'q-dead-parent');
        expect(parentBefore.status, 'dead_letter');
        expect(parentBefore.attempts, 11);
        expect(parentBefore.nextAttemptAt, future);
        for (final child in before.where((i) => i.id != 'q-dead-parent')) {
          expect(child.status, 'pending');
          expect(child.attempts, 0);
          expect(child.nextAttemptAt, now);
        }

        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(
            adoptionAuthUserId: Value(authUid),
            authUserId: Value(authUid),
          ),
        );
        engine = fullCycleEngine(fake);
        await engine.retryDeadLetters();

        expect(fake.attemptedTables, [
          'workouts',
          'workout_exercises',
          'workout_sets',
        ]);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), [
          'workouts',
          'workout_exercises',
          'workout_sets',
        ]);
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );

    test(
      'US-005 fallo del padre bloquea descendientes sin consumir intentos',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        backend.failingTables.add('workouts');
        await seedUs003([
          queueItem(
            id: 'q-fail-parent',
            table: 'workouts',
            payload: {'id': 'w1', 'name': 'Sesión'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-fail-exercise',
            table: 'workout_exercises',
            payload: {
              'id': 'we1',
              'workout_id': 'w1',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-fail-set',
            table: 'workout_sets',
            payload: {
              'id': 'ws1',
              'workout_exercise_id': 'we1',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-independent',
            table: 'body_metrics',
            payload: {'date': '2026-01-01', 'weight_kg': 70},
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, ['workouts', 'body_metrics']);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), ['body_metrics']);
        final remaining = await db.select(db.syncQueue).get();
        expect(remaining.map((i) => i.id).toSet(), {
          'q-fail-parent',
          'q-fail-exercise',
          'q-fail-set',
        });
        final parent = remaining.firstWhere((i) => i.id == 'q-fail-parent');
        expect(parent.status, 'pending');
        expect(parent.attempts, 1);
        expect(parent.nextAttemptAt.isAfter(now), isTrue);
        for (final id in ['q-fail-exercise', 'q-fail-set']) {
          final child = remaining.firstWhere((i) => i.id == id);
          expect(child.status, 'pending');
          expect(child.attempts, 0);
          expect(child.nextAttemptAt, now);
        }
      },
    );

    test(
      'US-005 upserts obsoletos se purgan y los deletes legítimos se empujan',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        final older = now.subtract(const Duration(minutes: 1));
        await seedUs003([
          queueItem(
            id: 'q-delete-workout',
            table: 'workouts',
            operation: 'delete',
            payload: {'id': 'w-old'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-obsolete-we',
            table: 'workout_exercises',
            payload: {
              'id': 'we-old',
              'workout_id': 'w-old',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: older,
          ),
          queueItem(
            id: 'q-obsolete-ws',
            table: 'workout_sets',
            payload: {
              'id': 'ws-old',
              'workout_exercise_id': 'we-old',
              'order_index': 0,
            },
            status: 'dead_letter',
            attempts: 11,
            createdAt: older,
            nextAttemptAt: now.add(const Duration(days: 1)),
          ),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, ['workouts']);
        expect(fake.violations, isEmpty);
        expect(backend.pushes, hasLength(1));
        expect(backend.pushes.single.op, 'delete');
        expect(backend.pushes.single.row['id'], 'w-old');
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );

    test(
      'US-005 deletes de rutina no quedan bloqueados por upserts obsoletos',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        final older = now.subtract(const Duration(minutes: 1));
        await seedUs003([
          queueItem(
            id: 'q-delete-routine',
            table: 'routines',
            operation: 'delete',
            payload: {'id': 'r-old'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-delete-re',
            table: 'routine_exercises',
            operation: 'delete',
            payload: {'id': 're-old'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-delete-rs',
            table: 'routine_sets',
            operation: 'delete',
            payload: {'id': 'rs-old'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-obsolete-re',
            table: 'routine_exercises',
            payload: {
              'id': 're-old',
              'routine_id': 'r-old',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: older,
          ),
          queueItem(
            id: 'q-obsolete-rs',
            table: 'routine_sets',
            payload: {
              'id': 'rs-old',
              'routine_exercise_id': 're-old',
              'order_index': 0,
            },
            status: 'dead_letter',
            attempts: 11,
            createdAt: older,
            nextAttemptAt: now.add(const Duration(days: 1)),
          ),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, [
          'routines',
          'routine_exercises',
          'routine_sets',
        ]);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.op), everyElement('delete'));
        expect(backend.pushes.map((p) => p.table), [
          'routines',
          'routine_exercises',
          'routine_sets',
        ]);
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );

    test(
      'US-005 workout con routine_id local inexistente se normaliza al empujar',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        final profile = await db.select(db.localProfiles).getSingle();
        await db
            .into(db.workouts)
            .insert(
              WorkoutsCompanion.insert(
                id: 'w-orphan',
                localUserId: profile.localUserId,
                routineId: const Value('r-gone'),
                startedAt: now,
              ),
            );
        await seedUs003([
          queueItem(
            id: 'q-orphan-workout',
            table: 'workouts',
            payload: {
              'id': 'w-orphan',
              'name': 'Sesión',
              'routine_id': 'r-gone',
              'started_at': now.toIso8601String(),
            },
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, ['workouts']);
        expect(fake.violations, isEmpty);
        expect(backend.pushes, hasLength(1));
        final row = backend.pushes.single.row;
        expect(row['id'], 'w-orphan');
        expect(row.containsKey('routine_id'), isFalse);
        expect(await db.select(db.syncQueue).get(), isEmpty);
        final local = await (db.select(
          db.workouts,
        )..where((t) => t.id.equals('w-orphan'))).getSingle();
        expect(local.routineId, 'r-gone');
      },
    );

    test(
      'US-005 hijos bloqueados no consumen el cupo de 50 intentos reales',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        final future = now.add(const Duration(seconds: 30));
        await seedUs003([
          queueItem(
            id: 'q-cupo-parent',
            table: 'workouts',
            payload: {'id': 'w-blocked', 'name': 'Sesión'},
            attempts: 1,
            createdAt: now,
            nextAttemptAt: future,
          ),
          for (var i = 0; i < 50; i++)
            queueItem(
              id: 'q-cupo-child-$i',
              table: 'workout_exercises',
              payload: {
                'id': 'we-$i',
                'workout_id': 'w-blocked',
                'exercise_id': '0001',
                'order_index': i,
              },
              createdAt: now,
            ),
          ...us003BodyMetrics(2),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, ['body_metrics', 'body_metrics']);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), [
          'body_metrics',
          'body_metrics',
        ]);
        final remaining = await db.select(db.syncQueue).get();
        expect(remaining, hasLength(51));
        final parent = remaining.firstWhere((i) => i.id == 'q-cupo-parent');
        expect(parent.attempts, 1);
        expect(parent.nextAttemptAt, future);
        final children = remaining
            .where((i) => i.targetTable == 'workout_exercises')
            .toList();
        expect(children, hasLength(50));
        for (final child in children) {
          expect(child.status, 'pending');
          expect(child.attempts, 0);
          expect(child.nextAttemptAt, now);
        }
      },
    );

    test(
      'US-005 fallos reales consumen el cupo y no se superan 50 intentos',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        backend.failingTables.add('body_metrics');
        final future = now.add(const Duration(seconds: 30));
        await seedUs003([
          queueItem(
            id: 'q-fail-cupo-parent',
            table: 'workouts',
            payload: {'id': 'w-blocked', 'name': 'Sesión'},
            attempts: 1,
            createdAt: now,
            nextAttemptAt: future,
          ),
          for (var i = 0; i < 50; i++)
            queueItem(
              id: 'q-fail-cupo-child-$i',
              table: 'workout_exercises',
              payload: {
                'id': 'we-$i',
                'workout_id': 'w-blocked',
                'exercise_id': '0001',
                'order_index': i,
              },
              createdAt: now,
            ),
          ...us003BodyMetrics(55),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, hasLength(50));
        expect(
          fake.attemptedTables.every((table) => table == 'body_metrics'),
          isTrue,
        );
        expect(fake.violations, isEmpty);
        expect(backend.pushes, isEmpty);
        final remaining = await db.select(db.syncQueue).get();
        final children = remaining.where(
          (i) => i.targetTable == 'workout_exercises',
        );
        expect(children, hasLength(50));
        for (final child in children) {
          expect(child.status, 'pending');
          expect(child.attempts, 0);
          expect(child.nextAttemptAt, now);
        }
        final parent = remaining.firstWhere(
          (i) => i.id == 'q-fail-cupo-parent',
        );
        expect(parent.attempts, 1);
        final metrics = remaining
            .where((i) => i.targetTable == 'body_metrics')
            .toList();
        expect(metrics, hasLength(55));
        expect(metrics.where((i) => i.attempts == 1), hasLength(50));
        final untouched = metrics.where((i) => i.attempts == 0).toList();
        expect(untouched, hasLength(5));
        for (final metric in untouched) {
          expect(metric.status, 'pending');
          expect(metric.nextAttemptAt, now);
        }
      },
    );
  });

  group('US-006 autocuración de hijos huérfanos en el push', () {
    Future<void> seedWorkout({required String id, String? routineId}) async {
      final profile = await db.select(db.localProfiles).getSingle();
      await db
          .into(db.workouts)
          .insert(
            WorkoutsCompanion.insert(
              id: id,
              localUserId: profile.localUserId,
              routineId: Value(routineId),
              startedAt: now,
            ),
          );
    }

    Future<void> seedWorkoutExercise({
      required String id,
      required String workoutId,
    }) async {
      await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              id: id,
              workoutId: workoutId,
              exerciseId: '0001',
              orderIndex: 0,
            ),
          );
    }

    Future<void> seedWorkoutSet({
      required String id,
      required String workoutExerciseId,
    }) async {
      await db
          .into(db.workoutSets)
          .insert(
            WorkoutSetsCompanion.insert(
              id: id,
              workoutExerciseId: workoutExerciseId,
              orderIndex: 0,
            ),
          );
    }

    Future<void> seedRoutineExercise({
      required String id,
      required String routineId,
    }) async {
      await db
          .into(db.routineExercises)
          .insert(
            RoutineExercisesCompanion.insert(
              id: id,
              routineId: routineId,
              exerciseId: '0001',
              orderIndex: 0,
            ),
          );
    }

    Future<void> seedRoutineSet({
      required String id,
      required String routineExerciseId,
    }) async {
      await db
          .into(db.routineSets)
          .insert(
            RoutineSetsCompanion.insert(
              id: id,
              routineExerciseId: routineExerciseId,
              orderIndex: 0,
            ),
          );
    }

    SyncEngine fkEngine(ReferentialBackend fake, List<String> attempts) =>
        SyncEngine(
          db,
          null,
          pusher: (table, op, row) async {
            attempts.add(table);
            if (table == 'workout_exercises') {
              throw const PostgrestException(
                message:
                    'insert or update on table "workout_exercises" violates '
                    'foreign key constraint '
                    '"workout_exercises_workout_id_fkey"',
                code: '23503',
              );
            }
            await fake.push(table, op, row);
          },
          userIdProvider: () => authUid,
          clock: () => now,
        );

    test(
      'CA-027 purga hijo sin padre en cola ni local y otros avanzan',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        await seedWorkoutExercise(id: 'we-orphan', workoutId: 'w-missing');
        await seedUs003([
          queueItem(
            id: 'q-orphan-exercise',
            table: 'workout_exercises',
            payload: {
              'id': 'we-orphan',
              'workout_id': 'w-missing',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-us006-metric',
            table: 'body_metrics',
            payload: {'date': '2026-01-01', 'weight_kg': 70},
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        final ids = (await db.select(db.syncQueue).get())
            .map((i) => i.id)
            .toSet();
        expect(ids.contains('q-orphan-exercise'), isFalse);
        expect(ids.contains('q-us006-metric'), isFalse);
        expect(fake.attemptedTables, ['body_metrics']);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), ['body_metrics']);
        final local = await (db.select(
          db.workoutExercises,
        )..where((t) => t.id.equals('we-orphan'))).getSingleOrNull();
        expect(local, isNotNull);
      },
    );

    test('CA-028 revisada: hijo con cadena local completa se intenta y aplica backoff', () async {
      final fake = ReferentialBackend(backend);
      engine = us003Engine(fake);
      await seedWorkout(id: 'w-local');
      await seedWorkoutExercise(id: 'we-local', workoutId: 'w-local');
      await seedUs003([
        queueItem(
          id: 'q-blocked-child',
          table: 'workout_exercises',
          payload: {
            'id': 'we-local',
            'workout_id': 'w-local',
            'exercise_id': '0001',
            'order_index': 0,
          },
          createdAt: now,
        ),
        queueItem(
          id: 'q-us006-metric-2',
          table: 'body_metrics',
          payload: {'date': '2026-01-02', 'weight_kg': 71},
          createdAt: now,
        ),
      ]);

      await engine.processQueue();

      final remaining = await db.select(db.syncQueue).get();
      expect(remaining.map((i) => i.id), ['q-blocked-child']);
      final child = remaining.single;
      expect(child.status, 'pending');
      expect(child.attempts, 1);
      expect(child.nextAttemptAt.isAfter(now), isTrue);
      expect(fake.attemptedTables, ['workout_exercises', 'body_metrics']);
      expect(fake.violations, ['workout_exercises_workout_id_fkey']);
      expect(backend.pushes.map((p) => p.table), ['body_metrics']);
    });

    test(
      'CA-029 purga hijos sin padre en cola ni local en todas las tablas hijas',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        await seedWorkoutSet(id: 'ws-orphan', workoutExerciseId: 'we-missing');
        await seedRoutineExercise(id: 're-orphan', routineId: 'r-missing');
        await seedRoutineSet(id: 'rs-orphan', routineExerciseId: 're-missing');
        await seedUs003([
          queueItem(
            id: 'q-set-orphan',
            table: 'workout_sets',
            payload: {
              'id': 'ws-orphan',
              'workout_exercise_id': 'we-missing',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-re-orphan',
            table: 'routine_exercises',
            payload: {
              'id': 're-orphan',
              'routine_id': 'r-missing',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-rs-orphan',
            table: 'routine_sets',
            payload: {
              'id': 'rs-orphan',
              'routine_exercise_id': 're-missing',
              'order_index': 0,
            },
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(await db.select(db.syncQueue).get(), isEmpty);
        expect(fake.attemptedTables, isEmpty);
        expect(fake.violations, isEmpty);
        expect(backend.pushes, isEmpty);
      },
    );

    test(
      'CA-030 purga hijo con FK 23503 si el padre no existe localmente',
      () async {
        final fake = ReferentialBackend(backend);
        final attempts = <String>[];
        engine = fkEngine(fake, attempts);
        await seedUs003([
          queueItem(
            id: 'q-fk-parent',
            table: 'workouts',
            payload: {'id': 'w-remote-gone', 'name': 'Sesión'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-fk-child',
            table: 'workout_exercises',
            payload: {
              'id': 'we-fk',
              'workout_id': 'w-remote-gone',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(attempts, ['workouts', 'workout_exercises']);
        expect(await db.select(db.syncQueue).get(), isEmpty);
        expect(backend.pushes.map((p) => p.table), ['workouts']);

        await engine.processQueue();
        expect(attempts, ['workouts', 'workout_exercises']);
      },
    );

    test(
      'CA-031 mantiene backoff normal con FK 23503 y padre local existente',
      () async {
        final fake = ReferentialBackend(backend);
        final attempts = <String>[];
        engine = fkEngine(fake, attempts);
        await seedWorkout(id: 'w-local-fk');
        await seedUs003([
          queueItem(
            id: 'q-fk-backoff-parent',
            table: 'workouts',
            payload: {'id': 'w-local-fk', 'name': 'Sesión'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-fk-backoff-child',
            table: 'workout_exercises',
            payload: {
              'id': 'we-backoff',
              'workout_id': 'w-local-fk',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(attempts, ['workouts', 'workout_exercises']);
        final remaining = await db.select(db.syncQueue).get();
        expect(remaining, hasLength(1));
        final child = remaining.single;
        expect(child.id, 'q-fk-backoff-child');
        expect(child.status, 'pending');
        expect(child.attempts, 1);
        expect(child.nextAttemptAt.isAfter(now), isTrue);
        expect(backend.pushes.map((p) => p.table), ['workouts']);
      },
    );

    test(
      'US-006 conserva bloqueo previo, purga obsoletos e independientes',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        final future = now.add(const Duration(seconds: 30));
        await seedWorkout(id: 'w-backoff');
        await seedWorkoutExercise(id: 'we-blocked', workoutId: 'w-backoff');
        await seedWorkoutExercise(id: 'we-orphan-reg', workoutId: 'w-gone-reg');
        await seedUs003([
          queueItem(
            id: 'q-reg-parent',
            table: 'workouts',
            payload: {'id': 'w-backoff', 'name': 'Sesión'},
            attempts: 1,
            createdAt: now,
            nextAttemptAt: future,
          ),
          queueItem(
            id: 'q-reg-blocked',
            table: 'workout_exercises',
            payload: {
              'id': 'we-blocked',
              'workout_id': 'w-backoff',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-reg-orphan',
            table: 'workout_exercises',
            payload: {
              'id': 'we-orphan-reg',
              'workout_id': 'w-gone-reg',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-reg-delete',
            table: 'workouts',
            operation: 'delete',
            payload: {'id': 'w-deleted'},
            createdAt: now,
          ),
          queueItem(
            id: 'q-reg-obsolete',
            table: 'workout_exercises',
            payload: {
              'id': 'we-old',
              'workout_id': 'w-deleted',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: future,
          ),
          ...us003BodyMetrics(1),
        ]);

        await engine.processQueue();

        expect(fake.attemptedTables, ['workouts', 'body_metrics']);
        expect(fake.violations, isEmpty);
        expect(backend.pushes.map((p) => p.table), [
          'workouts',
          'body_metrics',
        ]);
        expect(backend.pushes.first.op, 'delete');
        final remaining = await db.select(db.syncQueue).get();
        expect(remaining.map((i) => i.id).toSet(), {
          'q-reg-parent',
          'q-reg-blocked',
        });
        final parent = remaining.firstWhere((i) => i.id == 'q-reg-parent');
        expect(parent.attempts, 1);
        expect(parent.nextAttemptAt, future);
        final blocked = remaining.firstWhere((i) => i.id == 'q-reg-blocked');
        expect(blocked.status, 'pending');
        expect(blocked.attempts, 0);
        expect(blocked.nextAttemptAt, now);
      },
    );
  });

  group('US-007 estabilidad de la cola y drenaje del aviso', () {
    Future<void> seedWorkoutLocal({required String id}) async {
      final profile = await db.select(db.localProfiles).getSingle();
      await db
          .into(db.workouts)
          .insert(
            WorkoutsCompanion.insert(
              id: id,
              localUserId: profile.localUserId,
              startedAt: now,
            ),
          );
    }

    Future<void> seedWorkoutExerciseLocal({
      required String id,
      required String workoutId,
    }) async {
      await db
          .into(db.workoutExercises)
          .insert(
            WorkoutExercisesCompanion.insert(
              id: id,
              workoutId: workoutId,
              exerciseId: '0001',
              orderIndex: 0,
            ),
          );
    }

    Future<void> seedWorkoutSetLocal({
      required String id,
      required String workoutExerciseId,
    }) async {
      await db
          .into(db.workoutSets)
          .insert(
            WorkoutSetsCompanion.insert(
              id: id,
              workoutExerciseId: workoutExerciseId,
              orderIndex: 0,
            ),
          );
    }

    Future<void> seedRoutineLocal({required String id}) async {
      final profile = await db.select(db.localProfiles).getSingle();
      await db
          .into(db.routines)
          .insert(
            RoutinesCompanion.insert(
              id: id,
              localUserId: profile.localUserId,
              name: 'Rutina',
            ),
          );
    }

    Future<void> seedRoutineExerciseLocal({
      required String id,
      required String routineId,
    }) async {
      await db
          .into(db.routineExercises)
          .insert(
            RoutineExercisesCompanion.insert(
              id: id,
              routineId: routineId,
              exerciseId: '0001',
              orderIndex: 0,
            ),
          );
    }

    Future<void> seedRoutineSetLocal({
      required String id,
      required String routineExerciseId,
    }) async {
      await db
          .into(db.routineSets)
          .insert(
            RoutineSetsCompanion.insert(
              id: id,
              routineExerciseId: routineExerciseId,
              orderIndex: 0,
            ),
          );
    }

    test(
      'CA-035 empuja sets con cadena local completa y padre ya sincronizado',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        backend.tables['workouts'] = [
          {'id': 'w-sync', 'name': 'Sesión'},
        ];
        backend.tables['workout_exercises'] = [
          {
            'id': 'we-sync',
            'workout_id': 'w-sync',
            'exercise_id': '0001',
            'order_index': 0,
          },
        ];
        backend.tables['routines'] = [
          {'id': 'r-sync', 'name': 'Rutina'},
        ];
        backend.tables['routine_exercises'] = [
          {
            'id': 're-sync',
            'routine_id': 'r-sync',
            'exercise_id': '0001',
            'order_index': 0,
          },
        ];
        await seedWorkoutLocal(id: 'w-sync');
        await seedWorkoutExerciseLocal(id: 'we-sync', workoutId: 'w-sync');
        await seedWorkoutSetLocal(id: 'ws-sync', workoutExerciseId: 'we-sync');
        await seedRoutineLocal(id: 'r-sync');
        await seedRoutineExerciseLocal(id: 're-sync', routineId: 'r-sync');
        await seedRoutineSetLocal(id: 'rs-sync', routineExerciseId: 're-sync');
        await seedUs003([
          queueItem(
            id: 'q-ws-sync',
            table: 'workout_sets',
            payload: {
              'id': 'ws-sync',
              'workout_exercise_id': 'we-sync',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-rs-sync',
            table: 'routine_sets',
            payload: {
              'id': 'rs-sync',
              'routine_exercise_id': 're-sync',
              'order_index': 0,
            },
            createdAt: now,
          ),
        ]);

        await engine.processQueue();

        expect(fake.violations, isEmpty);
        expect(
          fake.attemptedTables,
          unorderedEquals(['workout_sets', 'routine_sets']),
        );
        expect(
          backend.pushes.map((p) => p.table),
          unorderedEquals(['workout_sets', 'routine_sets']),
        );
        expect(await db.select(db.syncQueue).get(), isEmpty);
      },
    );

    test('CA-035 con FK 23503 y padre local conserva backoff normal', () async {
      final attempts = <String>[];
      engine = SyncEngine(
        db,
        null,
        pusher: (table, op, row) async {
          attempts.add(table);
          throw const PostgrestException(
            message:
                'insert or update on table "workout_sets" violates foreign '
                'key constraint "workout_sets_workout_exercise_id_fkey"',
            code: '23503',
          );
        },
        userIdProvider: () => authUid,
        clock: () => now,
      );
      await seedWorkoutLocal(id: 'w-fk-local');
      await seedWorkoutExerciseLocal(
        id: 'we-fk-local',
        workoutId: 'w-fk-local',
      );
      await seedWorkoutSetLocal(
        id: 'ws-fk-local',
        workoutExerciseId: 'we-fk-local',
      );
      await seedUs003([
        queueItem(
          id: 'q-ws-fk-local',
          table: 'workout_sets',
          payload: {
            'id': 'ws-fk-local',
            'workout_exercise_id': 'we-fk-local',
            'order_index': 0,
          },
          createdAt: now,
        ),
      ]);

      await engine.processQueue();

      expect(attempts, ['workout_sets']);
      final remaining = await db.select(db.syncQueue).get();
      expect(remaining, hasLength(1));
      final child = remaining.single;
      expect(child.id, 'q-ws-fk-local');
      expect(child.status, 'pending');
      expect(child.attempts, 1);
      expect(child.nextAttemptAt.isAfter(now), isTrue);
    });

    test(
      'CA-036 purga cadena workout rota sin push, intentos ni cupo',
      () async {
        final fake = ReferentialBackend(backend);
        engine = us003Engine(fake);
        await seedWorkoutExerciseLocal(
          id: 'we-zombie',
          workoutId: 'w-missing-zombie',
        );
        await seedWorkoutSetLocal(
          id: 'ws-zombie',
          workoutExerciseId: 'we-zombie',
        );
        await seedUs003([
          queueItem(
            id: 'q-we-zombie',
            table: 'workout_exercises',
            payload: {
              'id': 'we-zombie',
              'workout_id': 'w-missing-zombie',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-ws-zombie',
            table: 'workout_sets',
            payload: {
              'id': 'ws-zombie',
              'workout_exercise_id': 'we-zombie',
              'order_index': 0,
            },
            createdAt: now,
          ),
          ...us003BodyMetrics(50),
        ]);

        await engine.processQueue();

        expect(await db.select(db.syncQueue).get(), isEmpty);
        expect(fake.violations, isEmpty);
        expect(fake.attemptedTables, everyElement('body_metrics'));
        expect(fake.attemptedTables, hasLength(50));
        expect(backend.pushes, hasLength(50));
        expect(
          backend.pushes.map((p) => p.table),
          everyElement('body_metrics'),
        );
      },
    );

    test('CA-036 purga cadena routine rota en la misma pasada', () async {
      final fake = ReferentialBackend(backend);
      engine = us003Engine(fake);
      await seedRoutineExerciseLocal(
        id: 're-zombie',
        routineId: 'r-missing-zombie',
      );
      await seedRoutineSetLocal(
        id: 'rs-zombie',
        routineExerciseId: 're-zombie',
      );
      await seedUs003([
        queueItem(
          id: 'q-re-zombie',
          table: 'routine_exercises',
          payload: {
            'id': 're-zombie',
            'routine_id': 'r-missing-zombie',
            'exercise_id': '0001',
            'order_index': 0,
          },
          createdAt: now,
        ),
        queueItem(
          id: 'q-rs-zombie',
          table: 'routine_sets',
          payload: {
            'id': 'rs-zombie',
            'routine_exercise_id': 're-zombie',
            'order_index': 0,
          },
          createdAt: now,
        ),
      ]);

      await engine.processQueue();

      expect(await db.select(db.syncQueue).get(), isEmpty);
      expect(fake.attemptedTables, isEmpty);
      expect(fake.violations, isEmpty);
      expect(backend.pushes, isEmpty);
      expect(
        await (db.select(
          db.routineSets,
        )..where((t) => t.id.equals('rs-zombie'))).getSingleOrNull(),
        isNotNull,
      );
    });

    test(
      'CA-037 runCycle drena restos y limpia el aviso de sincronización',
      () async {
        await seedWorkoutExerciseLocal(
          id: 'we-zombie-cycle',
          workoutId: 'w-missing-cycle',
        );
        await seedWorkoutSetLocal(
          id: 'ws-zombie-cycle',
          workoutExerciseId: 'we-zombie-cycle',
        );
        await seedWorkoutLocal(id: 'w-cycle');
        await seedWorkoutExerciseLocal(id: 'we-cycle', workoutId: 'w-cycle');
        await seedWorkoutSetLocal(
          id: 'ws-cycle',
          workoutExerciseId: 'we-cycle',
        );
        await seedUs003([
          queueItem(
            id: 'q-we-zombie-cycle',
            table: 'workout_exercises',
            payload: {
              'id': 'we-zombie-cycle',
              'workout_id': 'w-missing-cycle',
              'exercise_id': '0001',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-ws-zombie-cycle',
            table: 'workout_sets',
            payload: {
              'id': 'ws-zombie-cycle',
              'workout_exercise_id': 'we-zombie-cycle',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-ws-cycle',
            table: 'workout_sets',
            payload: {
              'id': 'ws-cycle',
              'workout_exercise_id': 'we-cycle',
              'order_index': 0,
            },
            createdAt: now,
          ),
          queueItem(
            id: 'q-delete-cycle',
            table: 'workouts',
            operation: 'delete',
            payload: {'id': 'w-remote-delete'},
            createdAt: now,
          ),
        ]);
        await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
          LocalProfilesCompanion(
            adoptionAuthUserId: const Value(authUid),
            authUserId: const Value(authUid),
            syncNeedsAttention: const Value(true),
          ),
        );

        await engine.runCycle();

        expect(await db.select(db.syncQueue).get(), isEmpty);
        expect(
          backend.pushes.any((p) => p.row['id'] == 'we-zombie-cycle'),
          isFalse,
        );
        expect(
          backend.pushes.any((p) => p.row['id'] == 'ws-zombie-cycle'),
          isFalse,
        );
        expect(
          backend.pushes.any(
            (p) => p.table == 'workout_sets' && p.row['id'] == 'ws-cycle',
          ),
          isTrue,
        );
        expect(
          backend.pushes.any(
            (p) =>
                p.table == 'workouts' &&
                p.op == 'delete' &&
                p.row['id'] == 'w-remote-delete',
          ),
          isTrue,
        );
        final profile = await db.select(db.localProfiles).getSingle();
        expect(profile.syncNeedsAttention, isFalse);
        expect(profile.lastSuccessfulSyncAt, now);
        expect(engine.status.value.status, SyncStatus.upToDate);
        expect(engine.status.value.pendingCount, 0);
        expect(engine.status.value.deadLetterCount, 0);
        expect(engine.status.value.mediaPendingCount, 0);
      },
    );
  });
}
