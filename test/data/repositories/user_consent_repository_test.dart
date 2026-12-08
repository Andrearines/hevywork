import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart' show UserConsentRepository, UserConsentRecord;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_consent_'
      '${DateTime.now().microsecondsSinceEpoch}_$pid.sqlite',
    );
  });

  tearDown(() {
    if (file.existsSync()) file.deleteSync();
  });

  Future<AppDatabase> createDb() async {
    final db = AppDatabase(NativeDatabase(file));
    await db.select(db.localProfiles).get();
    return db;
  }

  test('watchConsents emite lista vacía y reacciona a cambios', () async {
    final db = await createDb();
    final repo = UserConsentRepository(db);

    final profile = await db.select(db.localProfiles).getSingle();
    
    // Verificar que la tabla existe y está vacía inicialmente
    final initialRows = await db.select(db.userConsents).get();
    expect(initialRows, isEmpty);

    final stream = repo.watchConsents(profile.localUserId);

    // Recopilar eventos con listen
    final events = <List<UserConsentRecord>>[];
    final subscription = stream.listen((event) {
      events.add(event);
    });

    // Dar tiempo para que se emita el valor inicial
    await Future.delayed(const Duration(milliseconds: 200));

    // Verificar que se emitió el valor inicial (lista vacía)
    expect(events, hasLength(1));
    expect(events[0], isEmpty);

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.0',
    );

    // Dar tiempo para que se emita el cambio
    await Future.delayed(const Duration(milliseconds: 200));

    expect(events, hasLength(2));
    expect(events[1], hasLength(1));
    expect(events[1].single.consentKey, 'C-01');
    expect(events[1].single.granted, isTrue);

    await repo.revoke(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
    );

    // Dar tiempo para que se emita el cambio
    await Future.delayed(const Duration(milliseconds: 200));

    expect(events, hasLength(3));
    expect(events[2], hasLength(1));
    expect(events[2].single.granted, isFalse);
    expect(events[2].single.revokedAt, isNot(equals(null)));

    await subscription.cancel();
    await db.close();
  });

  test('grant upsert por clave única (local_user_id, consent_key)', () async {
    final db = await createDb();
    final repo = UserConsentRepository(db);

    final profile = await db.select(db.localProfiles).getSingle();

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.0',
    );

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.1',
    );

    final rows = await db.select(db.userConsents).get();
    expect(rows, hasLength(1));
    expect(rows.single.version, 'terminos-v1.1');
    expect(rows.single.granted, 1);

    await db.close();
  });

  test('revoke pone granted=0 y rellena revoked_at', () async {
    final db = await createDb();
    final repo = UserConsentRepository(db);

    final profile = await db.select(db.localProfiles).getSingle();

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-05',
      version: 'notificaciones-v1.0',
    );

    await repo.revoke(
      localUserId: profile.localUserId,
      consentKey: 'C-05',
    );

    final rows = await db.select(db.userConsents).get();
    expect(rows, hasLength(1));
    expect(rows.single.granted, 0);
    expect(rows.single.revokedAt, isNot(equals(null)));

    await db.close();
  });

  test('isGranted usa cache local', () async {
    final db = await createDb();
    final repo = UserConsentRepository(db);

    final profile = await db.select(db.localProfiles).getSingle();

    // Primera llamada: cache miss -> lee de BD
    expect(await repo.isGranted('C-01'), isFalse);

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.0',
    );

    // Segunda llamada: cache hit
    expect(await repo.isGranted('C-01'), isTrue);

    await repo.revoke(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
    );

    // Cache invalida tras revoke
    expect(await repo.isGranted('C-01'), isFalse);

    await db.close();
  });

  test('invalidateCache limpia el cache local', () async {
    final db = await createDb();
    final repo = UserConsentRepository(db);

    final profile = await db.select(db.localProfiles).getSingle();

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.0',
    );

    expect(await repo.isGranted('C-01'), isTrue);

    repo.invalidateCache();

    // Tras invalidar, lee de BD (que sigue teniendo granted=1)
    expect(await repo.isGranted('C-01'), isTrue);

    await db.close();
  });

  test('getConsentsForSync serializa payload para cola de sync', () async {
    final db = await createDb();
    final repo = UserConsentRepository(db);

    final profile = await db.select(db.localProfiles).getSingle();

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.0',
    );
    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-02',
      version: 'privacidad-v1.0',
    );
    await repo.revoke(
      localUserId: profile.localUserId,
      consentKey: 'C-02',
    );

    final payload = await repo.getConsentsForSync(profile.localUserId);

    expect(payload, hasLength(2));

    final c01 = payload.firstWhere((p) => p['consent_key'] == 'C-01');
    expect(c01['granted'], isTrue);
    expect(c01['version'], 'terminos-v1.0');
    expect(c01['granted_at'], isNot(equals(null)));
    expect(c01['revoked_at'], equals(null));

    final c02 = payload.firstWhere((p) => p['consent_key'] == 'C-02');
    expect(c02['granted'], isFalse);
    expect(c02['version'], 'privacidad-v1.0');
    expect(c02['granted_at'], isNot(equals(null)));
    expect(c02['revoked_at'], isNot(equals(null)));

    await db.close();
  });

  test('grant/revoke encola en MutationEnqueuer', () async {
    final db = await createDb();
    final enqueued = <Map<String, dynamic>>[];

    final repo = UserConsentRepository(
      db,
      enqueue: (op, table, json) async {
        enqueued.add({
          'operation': op,
          'table': table,
          'payload': json,
        });
      },
    );

    final profile = await db.select(db.localProfiles).getSingle();

    await repo.grant(
      localUserId: profile.localUserId,
      consentKey: 'C-04',
      version: 'notificaciones-v1.0',
    );

    expect(enqueued, hasLength(1));
    expect(enqueued.first['operation'], 'upsert');
    expect(enqueued.first['table'], 'user_consents');
    final grantPayload = jsonDecode(enqueued.first['payload'] as String) as Map<String, dynamic>;
    expect(grantPayload['consent_key'], 'C-04');
    expect(grantPayload['granted'], isTrue);
    expect(grantPayload['version'], 'notificaciones-v1.0');

    enqueued.clear();

    await repo.revoke(
      localUserId: profile.localUserId,
      consentKey: 'C-04',
    );

    expect(enqueued, hasLength(1));
    final revokePayload = jsonDecode(enqueued.first['payload'] as String) as Map<String, dynamic>;
    expect(revokePayload['consent_key'], 'C-04');
    expect(revokePayload['granted'], isFalse);
    expect(revokePayload['revoked_at'], isNot(equals(null)));

    await db.close();
  });
}