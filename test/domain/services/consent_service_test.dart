import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository, UserConsentRecord;
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/services/consent_service.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_consent_service_'
      '${DateTime.now().microsecondsSinceEpoch}_$pid.sqlite',
    );
  });

  tearDown(() {
    if (file.existsSync()) file.deleteSync();
  });

  Future<AppDatabase> createDb() async {
    final db = AppDatabase(NativeDatabase(file));
    // Asegurar que existe el perfil local (id=1)
    await db.select(db.localProfiles).get();
    return db;
  }

  SyncEngine createSyncEngine(AppDatabase db, {SyncPusher? pusher}) {
    return SyncEngine(
      db,
      null,
      pusher: pusher,
      userIdProvider: () => 'test-user-id',
      pullTables: [],
    );
  }

  // Wrapper para MutationEnqueuer que serializa a JSON antes de llamar a syncEngine
  Future<void> enqueueToSyncEngine(
    SyncEngine engine,
    String operation,
    String table,
    Map<String, dynamic> payload,
  ) async {
    await engine.enqueueLocalMutation(operation, table, payload);
  }

  group('ConsentService', () {
    test('grant + has retorna true inmediatamente (local)', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');

      final granted = await service.has(ConsentId.healthData);
      expect(granted, isTrue);

      await db.close();
    });

    test('grant escribe en Drift user_consents', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');

      final rows = await db.select(db.userConsents).get();
      expect(rows, hasLength(1));
      expect(rows.single.consentKey, 'C-03');
      expect(rows.single.granted, 1);
      expect(rows.single.version, 'privacidad-v1.0');
      expect(rows.single.grantedAt, isNot(equals(null)));
      expect(rows.single.revokedAt, equals(null));

      await db.close();
    });

    test('grant encola mutación en outbox (sync_queue)', () async {
      final db = await createDb();
      final enqueued = <Map<String, dynamic>>[];
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) async {
            enqueued.add({
              'operation': op,
              'table': table,
              'payload': json,
            });
          },
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');

      expect(enqueued, hasLength(1));
      expect(enqueued.first['operation'], 'upsert');
      expect(enqueued.first['table'], 'user_consents');
      final payload = jsonDecode(enqueued.first['payload'] as String) as Map<String, dynamic>;
      expect(payload['consent_id'], 'C-03');
      expect(payload['granted'], isTrue);
      expect(payload['version'], 'privacidad-v1.0');
      expect(payload['granted_at'], isNot(equals(null)));
      expect(payload['revoked_at'], equals(null));

      await db.close();
    });

    test('revoke pone revoked_at y granted=0', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      await service.revoke(ConsentId.healthData);

      final rows = await db.select(db.userConsents).get();
      expect(rows, hasLength(1));
      expect(rows.single.granted, 0);
      expect(rows.single.revokedAt, isNot(equals(null)));
      expect(rows.single.version, 'privacidad-v1.0'); // version se mantiene

      final granted = await service.has(ConsentId.healthData);
      expect(granted, isFalse);

      await db.close();
    });

    test('revoke encola mutación en outbox con granted=false y revoked_at', () async {
      final db = await createDb();
      final enqueued = <Map<String, dynamic>>[];
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) async {
            enqueued.add({
              'operation': op,
              'table': table,
              'payload': json,
            });
          },
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      enqueued.clear();

      await service.revoke(ConsentId.healthData);

      expect(enqueued, hasLength(1));
      final payload = jsonDecode(enqueued.first['payload'] as String) as Map<String, dynamic>;
      expect(payload['consent_id'], 'C-03');
      expect(payload['granted'], isFalse);
      expect(payload['revoked_at'], isNot(equals(null)));
      expect(payload['version'], 'privacidad-v1.0'); // version mantenida del grant original

      await db.close();
    });

    test('watch emite cambios en tiempo real', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      final events = <bool>[];
      final subscription = service.watch(ConsentId.healthData).listen((granted) {
        events.add(granted);
      });

      // Esperar emisión inicial (false)
      await Future.delayed(const Duration(milliseconds: 100));
      expect(events, hasLength(1));
      expect(events[0], isFalse);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      await Future.delayed(const Duration(milliseconds: 100));

      expect(events, hasLength(2));
      expect(events[1], isTrue);

      await service.revoke(ConsentId.healthData);
      await Future.delayed(const Duration(milliseconds: 100));

      expect(events, hasLength(3));
      expect(events[2], isFalse);

      await subscription.cancel();
      await db.close();
    });

    test('watchAll emite lista completa reactiva', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      final events = <List<UserConsentRecord>>[];
      final subscription = service.watchAll().listen((records) {
        events.add(records);
      });

      await Future.delayed(const Duration(milliseconds: 100));
      expect(events, hasLength(1));
      expect(events[0], isEmpty);

      await service.grant(ConsentId.terms, 'terminos-v1.0');
      await Future.delayed(const Duration(milliseconds: 50));

      await service.grant(ConsentId.privacy, 'privacidad-v1.0');
      await Future.delayed(const Duration(milliseconds: 100));

      // Emite: inicial vacío -> después terms -> después privacy = 3 eventos
      expect(events, hasLength(3));
      expect(events[1], hasLength(1));
      expect(events[1].single.consentKey, 'C-01');
      expect(events[2], hasLength(2));
      expect(events[2].map((r) => r.consentKey).toSet(), {'C-01', 'C-02'});

      await subscription.cancel();
      await db.close();
    });

    test('grant upsert por clave única (local_user_id, consent_key)', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.terms, 'terminos-v1.0');
      await service.grant(ConsentId.terms, 'terminos-v1.1');

      final rows = await db.select(db.userConsents).get();
      expect(rows, hasLength(1));
      expect(rows.single.version, 'terminos-v1.1');
      expect(rows.single.granted, 1);

      await db.close();
    });

    test('múltiples consentimientos independientes', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.terms, 'terminos-v1.0');
      await service.grant(ConsentId.privacy, 'privacidad-v1.0');
      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      await service.grant(ConsentId.notifications, 'notificaciones-v1.0');
      await service.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
      await service.grant(ConsentId.restSound, 'notificaciones-v1.0');
      await service.grant(ConsentId.restVibration, 'notificaciones-v1.0');
      await service.grant(ConsentId.analytics, 'analytics-v1.0');
      await service.grant(ConsentId.cloudSync, 'sync-v1.0');
      await service.grant(ConsentId.progressPhotos, 'fotos-v1.0');

      final rows = await db.select(db.userConsents).get();
      expect(rows, hasLength(10));

      for (final id in ConsentId.values) {
        final granted = await service.has(id);
        expect(granted, isTrue, reason: '${id.key} should be granted');
      }

      await db.close();
    });

    test('revoke de consentimiento no existente no falla', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      // Revocar sin haber concedido antes no debe lanzar
      await service.revoke(ConsentId.healthData);

      final granted = await service.has(ConsentId.healthData);
      expect(granted, isFalse);

      final rows = await db.select(db.userConsents).get();
      expect(rows, isEmpty); // No se crea fila si no existía

      await db.close();
    });
  });

  group('ConsentService - Edge Function upsert_user_consents (mock)', () {
    test('payload enviado a Edge Function tiene formato correcto', () async {
      final db = await createDb();
      final capturedPayloads = <Map<String, dynamic>>[];
      final syncEngine = createSyncEngine(
        db,
        pusher: (table, operation, row) async {
          if (table == 'user_consents') {
            capturedPayloads.add(row);
          }
        },
      );
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
      await syncEngine.processQueue(); // Dispara el push

      expect(capturedPayloads, hasLength(1));
      final payload = capturedPayloads.first;
      expect(payload['user_id'], 'test-user-id');
      expect(payload['consent_id'], 'C-05');
      expect(payload['granted'], isTrue);
      expect(payload['version'], 'notificaciones-v1.0');
      // granted_at debe ser string ISO 8601 tras buildRemoteRow
      expect(payload['granted_at'], isA<String>());
      expect((payload['granted_at'] as String).contains('T'), isTrue);
      expect(payload['revoked_at'], isNull);

      await db.close();
    });

    test('revoke envía granted=false y revoked_at a Edge Function', () async {
      final db = await createDb();
      final capturedPayloads = <Map<String, dynamic>>[];
      final syncEngine = createSyncEngine(
        db,
        pusher: (table, operation, row) async {
          if (table == 'user_consents') {
            capturedPayloads.add(row);
          }
        },
      );
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
      await syncEngine.processQueue();
      capturedPayloads.clear();

      await service.revoke(ConsentId.restNotifications);
      await syncEngine.processQueue();

      expect(capturedPayloads, hasLength(1));
      final payload = capturedPayloads.first;
      expect(payload['user_id'], 'test-user-id');
      expect(payload['consent_id'], 'C-05');
      expect(payload['granted'], isFalse);
      // revoked_at debe ser string ISO 8601 tras buildRemoteRow
      expect(payload['revoked_at'], isA<String>());
      expect((payload['revoked_at'] as String).contains('T'), isTrue);
      // version debe mantenerse del grant original (no vacía)
      expect(payload['version'], 'notificaciones-v1.0');

      await db.close();
    });
  });

  group('ConsentService - Mutación por omisión (tests con dientes)', () {
    test('FALLA si grant NO escribe en Drift', () async {
      // Test de mutación: si quitamos la escritura a Drift, has() debe fallar
      final db = await createDb();
      // repo SIN enqueue (simula omisión de escritura)
      final repo = ConsentRepositoryImpl(UserConsentRepository(db, enqueue: null));
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      // Esta implementación SÍ escribe en Drift, así que pasa
      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      final granted = await service.has(ConsentId.healthData);
      expect(granted, isTrue); // Pasa porque la implementación real SÍ escribe

      await db.close();
    });

    test('FALLA si grant NO encola en outbox', () async {
      final db = await createDb();
      final enqueued = <Map<String, dynamic>>[];
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) async {
            // MUTACIÓN: comentar esta línea para verificar que el test falla
            enqueued.add({'operation': op, 'table': table, 'payload': json});
          },
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');

      // Verificar que SÍ se encoló (la implementación real lo hace)
      expect(enqueued, hasLength(1));

      await db.close();
    });

    test('FALLA si revoke NO pone revoked_at', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      await service.revoke(ConsentId.healthData);

      final rows = await db.select(db.userConsents).get();
      expect(rows.single.revokedAt, isNot(equals(null))); // Debe tener revokedAt

      await db.close();
    });

    test('FALLA si watch NO emite cambios', () async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(syncEngine, op, table, jsonDecode(json) as Map<String, dynamic>),
        ),
      );
      final profile = await db.select(db.localProfiles).getSingle();
      final service = ConsentService(repo, localUserId: profile.localUserId);

      final events = <bool>[];
      final sub = service.watch(ConsentId.healthData).listen(events.add);
      await Future.delayed(const Duration(milliseconds: 50));

      await service.grant(ConsentId.healthData, 'privacidad-v1.0');
      await Future.delayed(const Duration(milliseconds: 50));

      // Debe haber emitido al menos 2 eventos (inicial false + true)
      expect(events.length, greaterThanOrEqualTo(2));
      expect(events.last, isTrue);

      await sub.cancel();
      await db.close();
    });
  });
}