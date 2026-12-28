import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository;
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/privacy_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/privacy_service.dart';
import 'package:hevywork/ui/views/settings/delete_account_view.dart';
import 'package:hevywork/ui/views/settings/health_data_consent_view.dart';
import 'package:hevywork/ui/views/settings/privacy_settings_view.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_privacy_'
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

  SyncEngine createSyncEngine(AppDatabase db) {
    return SyncEngine(
      db,
      null,
      userIdProvider: () => 'test-user-id',
      pullTables: [],
    );
  }

  ConsentService createConsentService(
    AppDatabase db,
    SyncEngine engine,
    String localUserId,
  ) {
    final repo = ConsentRepositoryImpl(
      UserConsentRepository(
        db,
        enqueue: (op, table, json) => engine.enqueueLocalMutation(
          op,
          table,
          jsonDecode(json) as Map<String, dynamic>,
        ),
      ),
    );
    return ConsentService(repo, localUserId: localUserId);
  }

  Widget buildApp({
    required AppDatabase db,
    required SyncEngine engine,
    required PrivacyService service,
    Size size = const Size(900, 1200),
    TextScaler textScaler = const TextScaler.linear(1),
  }) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncEngineProvider.overrideWithValue(engine),
        profileRepositoryProvider.overrideWithValue(ProfileRepository(db)),
      ],
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: textScaler),
        child: MaterialApp(home: PrivacySettingsView(privacyService: service)),
      ),
    );
  }

  Future<void> seedHealthData(AppDatabase db, String localUserId) async {
    await db
        .into(db.bodyMetrics)
        .insert(
          BodyMetricsCompanion.insert(
            localUserId: localUserId,
            date: DateTime(2026, 12, 1),
            weightKg: const Value(72.5),
          ),
        );
    await db
        .into(db.progressPhotos)
        .insert(
          ProgressPhotosCompanion.insert(
            id: 'photo-1',
            localUserId: localUserId,
            date: DateTime(2026, 12, 1),
            view: 'front',
            path: '/tmp/photo-1.jpg',
            storagePath: '$localUserId/photo-1.jpg',
          ),
        );
  }

  Future<List<SyncQueueData>> syncRows(AppDatabase db) =>
      db.select(db.syncQueue).get();

  Future<void> closeDb(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await db.close();
  }

  testWidgets('C-03 granted → retirar → confirma → revoke + supresión + push + '
      'mapa "Consentimiento requerido"', (WidgetTester tester) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);

    await consent.grant(ConsentId.healthData, 'privacidad-v1.0');
    await seedHealthData(db, profile.localUserId);

    final pushes = <({String title, String body})>[];
    final service = PrivacyService(
      consentService: consent,
      markHealthDataForSuppression: () =>
          markHealthDataForSuppression(db, engine),
      sendInformationalPush: (title, body) async {
        pushes.add((title: title, body: body));
      },
      deleteAccountRemote: () async {},
    );

    await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
    await tester.pumpAndSettle();

    expect(find.text('Consentimiento requerido'), findsNothing);

    final healthSwitch = find.descendant(
      of: find.byKey(const Key('retirar-salud-toggle')),
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(healthSwitch).value, isTrue);
    await tester.tap(healthSwitch);
    await tester.pumpAndSettle();

    expect(find.byType(HealthDataConsentView), findsOneWidget);
    await tester.tap(find.text('Retirar consentimiento'));
    await tester.pumpAndSettle();

    expect(find.byType(HealthDataConsentView), findsNothing);
    expect(find.text('Consentimiento requerido'), findsOneWidget);
    expect(tester.widget<Switch>(healthSwitch).value, isFalse);

    final healthRows = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-03'))).get();
    expect(healthRows, hasLength(1));
    expect(healthRows.single.granted, 0);
    expect(healthRows.single.revokedAt, isNotNull);

    final rows = await syncRows(db);
    expect(
      rows.any(
        (r) =>
            r.targetTable == 'user_consents' &&
            r.payload.contains('"consent_id":"C-03"') &&
            r.payload.contains('"granted":false'),
      ),
      isTrue,
    );
    final metricDeletes = rows
        .where(
          (r) => r.targetTable == 'body_metrics' && r.operation == 'delete',
        )
        .toList();
    expect(metricDeletes, hasLength(1));
    expect(
      metricDeletes.single.payload,
      contains('"date":"2026-12-01T00:00:00.000"'),
    );
    final photoDeletes = rows
        .where(
          (r) => r.targetTable == 'progress_photos' && r.operation == 'delete',
        )
        .toList();
    expect(photoDeletes, hasLength(1));
    expect(photoDeletes.single.payload, contains('"id":"photo-1"'));
    expect(
      photoDeletes.single.payload,
      contains('"path":"${profile.localUserId}/photo-1.jpg"'),
    );

    expect(pushes, hasLength(1));
    expect(pushes.single.title, 'Datos de salud');
    expect(
      pushes.single.body,
      'Tu consentimiento de datos de salud ha sido retirado. '
      'Los datos se eliminarán en 30 días.',
    );

    await closeDb(tester, db);
  });

  testWidgets('Toggle Analytics C-08 cambia ON/OFF de inmediato y sincroniza', (
    WidgetTester tester,
  ) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);

    final service = PrivacyService(
      consentService: consent,
      markHealthDataForSuppression: () =>
          markHealthDataForSuppression(db, engine),
      sendInformationalPush: (title, body) async {},
      deleteAccountRemote: () async {},
    );

    await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
    await tester.pumpAndSettle();

    final analyticsSwitch = find.descendant(
      of: find.byKey(const Key('analytics-toggle')),
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(analyticsSwitch).value, isFalse);

    await tester.tap(analyticsSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(analyticsSwitch).value, isTrue);

    var rows = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-08'))).get();
    expect(rows, hasLength(1));
    expect(rows.single.granted, 1);
    var queued = await syncRows(db);
    expect(
      queued.any(
        (r) =>
            r.targetTable == 'user_consents' &&
            r.payload.contains('"consent_id":"C-08"') &&
            r.payload.contains('"granted":true'),
      ),
      isTrue,
    );

    await tester.tap(analyticsSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(analyticsSwitch).value, isFalse);

    rows = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-08'))).get();
    expect(rows.single.granted, 0);
    queued = await syncRows(db);
    expect(
      queued.any(
        (r) =>
            r.targetTable == 'user_consents' &&
            r.payload.contains('"consent_id":"C-08"') &&
            r.payload.contains('"granted":false'),
      ),
      isTrue,
    );

    await closeDb(tester, db);
  });

  testWidgets('Eliminar cuenta pide "ELIMINAR": texto incorrecto no elimina; '
      'correcto llama Edge Function y revoca todo', (
    WidgetTester tester,
  ) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);
    await consent.grant(ConsentId.analytics, 'analytics-v1.0');

    var deleteCalls = 0;
    final service = PrivacyService(
      consentService: consent,
      markHealthDataForSuppression: () =>
          markHealthDataForSuppression(db, engine),
      sendInformationalPush: (title, body) async {},
      deleteAccountRemote: () async {
        deleteCalls++;
      },
    );

    await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('delete-account-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-account-button')));
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountView), findsOneWidget);
    final confirmButton = find.byKey(
      const Key('delete-account-confirm-button'),
    );
    expect(tester.widget<ButtonStyleButton>(confirmButton).enabled, isFalse);

    final field = find.byKey(const Key('delete-account-confirmation-field'));
    await tester.enterText(field, 'eliminar');
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(confirmButton).enabled, isFalse);
    expect(deleteCalls, 0);

    await tester.enterText(field, 'ELIMINAR ');
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(confirmButton).enabled, isFalse);
    expect(deleteCalls, 0);

    await tester.enterText(field, 'ELIMINAR');
    await tester.pumpAndSettle();
    expect(tester.widget<ButtonStyleButton>(confirmButton).enabled, isTrue);

    await tester.tap(confirmButton);
    await tester.pumpAndSettle();
    expect(deleteCalls, 1);

    final analyticsRows = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-08'))).get();
    expect(analyticsRows.single.granted, 0);

    await closeDb(tester, db);
  });

  testWidgets('Sin overflow a 320dp/textScaler 1.3', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);
    await consent.grant(ConsentId.healthData, 'privacidad-v1.0');

    final service = PrivacyService(
      consentService: consent,
      markHealthDataForSuppression: () =>
          markHealthDataForSuppression(db, engine),
      sendInformationalPush: (title, body) async {},
      deleteAccountRemote: () async {},
    );

    await tester.pumpWidget(
      buildApp(
        db: db,
        engine: engine,
        service: service,
        size: const Size(320, 568),
        textScaler: const TextScaler.linear(1.3),
      ),
    );
    await tester.pumpAndSettle();
    final view = tester.element(find.byType(PrivacySettingsView));
    expect(MediaQuery.sizeOf(view).width, 320);
    expect(MediaQuery.textScalerOf(view).scale(16), closeTo(20.8, 0.01));
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('delete-account-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-account-button')));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountView), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountView), findsNothing);

    final healthSwitch = find.descendant(
      of: find.byKey(const Key('retirar-salud-toggle')),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(healthSwitch);
    await tester.pumpAndSettle();
    await tester.tap(healthSwitch);
    await tester.pumpAndSettle();
    expect(find.byType(HealthDataConsentView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await closeDb(tester, db);
  });

  testWidgets('Edge Function delete_account_and_data cumple el contrato', (
    _,
  ) async {
    final source = File('supabase/functions/delete_account_and_data/index.ts')
        .readAsStringSync();

    expect(source, contains('Missing authorization header'));
    expect(source, contains('supabase.auth.getUser(jwt)'));
    expect(source, contains("auth.admin.deleteUser(userId)"));
    expect(source, contains("from('user_consents')"));
    expect(source, contains('granted: false'));
    expect(source, contains("from('push_tokens')"));
    expect(source, contains('.remove(paths)'));
    expect(source, contains("'progress-photos'"));
    expect(source, contains("'custom-exercise-images'"));
    expect(source, contains("'profile-photos'"));
    expect(source.contains("req.json()"), isFalse);
  });

  testWidgets('Ajustes usa la AppBar compartida con su título', (tester) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);
    final service = PrivacyService(
      consentService: consent,
      markHealthDataForSuppression: () async {},
      sendInformationalPush: (_, _) async {},
      deleteAccountRemote: () async {},
    );

    await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
    await tester.pumpAndSettle();

    expect(find.byType(HevyAppBar), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Privacidad'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await closeDb(tester, db);
  });
}
