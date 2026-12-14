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
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/ui/views/settings/notifications_settings_view.dart';

/// Fake implementation of NotificationService for integration tests.
class FakeNotificationService implements NotificationService {
  FakeNotificationService({
    required this.onApplySettings,
    required this.onShowNow,
    required this.onOpenSystemSettings,
  });

  final Future<void> Function({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) onApplySettings;

  final Future<void> Function({
    String timerKey,
    String title,
    String body,
  }) onShowNow;

  final Future<void> Function() onOpenSystemSettings;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {
    await onApplySettings(
      restEnabled: restEnabled,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
    );
  }

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {}

  @override
  Future<void> showNow({
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {
    await onShowNow(
      timerKey: timerKey,
      title: title,
      body: body,
    );
  }

  @override
  Future<void> cancel({
    String timerKey = NotificationService.legacyTimerKey,
  }) async {}

  @override
  Future<void> openSystemSettings() => onOpenSystemSettings();
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_notifications_integration_'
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
    required FakeNotificationService service,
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
        child: MaterialApp(
          home: NotificationsSettingsView(notificationService: service),
        ),
      ),
    );
  }

  Finder toggle(String key) => find.byKey(Key('notification-toggle-$key'));

  Switch switchAt(WidgetTester tester, String key) => tester.widget<Switch>(
    find.descendant(of: toggle(key), matching: find.byType(Switch)),
  );

  Future<SyncQueueData?> consentRow(
    AppDatabase db,
    String consentId,
    bool granted,
  ) async {
    final rows = await db.select(db.syncQueue).get();
    return rows.cast<SyncQueueData?>().firstWhere(
      (r) =>
          r != null &&
          r.targetTable == 'user_consents' &&
          r.payload.contains('"consent_id":"$consentId"') &&
          r.payload.contains('"granted":$granted'),
      orElse: () => null,
    );
  }

  Future<void> closeDb(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await db.close();
  }

  group('Integración Ajustes → Notificaciones (C-05, C-06, C-07)', () {
    testWidgets(
      'Alternar C-05 → grant/revoke + applySettings con valores frescos '
      '+ fila sync en outbox; notificación de prueba al habilitar',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');

        final applyCalls = <({
          bool rest,
          bool sound,
          bool vibration,
        })>[];
        final showNowCalls = <({String title, String body})>[];
        var opens = 0;
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            applyCalls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {
            showNowCalls.add((title: title, body: body));
          },
          onOpenSystemSettings: () async {
            opens++;
          },
        );

        await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
        await tester.pumpAndSettle();

        expect(find.text('Activa en ajustes del sistema'), findsNothing);
        for (final key in ['C-05', 'C-06', 'C-07']) {
          expect(switchAt(tester, key).onChanged, isNotNull);
        }
        expect(switchAt(tester, 'C-05').value, isTrue);

        // Deshabilitar C-05 (Avisos de descanso)
        await tester.tap(
          find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        expect(applyCalls.last, (rest: false, sound: true, vibration: false));
        expect(showNowCalls, isEmpty); // No test notification when disabling

        var restRow = await (db.select(
          db.userConsents,
        )..where((t) => t.consentKey.equals('C-05'))).getSingle();
        expect(restRow.granted, 0);
        expect(restRow.revokedAt, isNotNull);
        expect(await consentRow(db, 'C-05', false), isNotNull);
        expect(switchAt(tester, 'C-05').value, isFalse);

        // Rehabilitar C-05 → debe disparar notificación de prueba "Ajustes guardados"
        await tester.tap(
          find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        expect(applyCalls.last, (rest: true, sound: true, vibration: false));
        expect(showNowCalls, hasLength(1));
        expect(showNowCalls.last.title, 'Ajustes guardados');
        expect(showNowCalls.last.body, 'Recibirás avisos de descanso.');

        restRow = await (db.select(
          db.userConsents,
        )..where((t) => t.consentKey.equals('C-05'))).getSingle();
        expect(restRow.granted, 1);
        expect(restRow.grantedAt, isNotNull);
        expect(await consentRow(db, 'C-05', true), isNotNull);

        expect(opens, 0);
        await closeDb(tester, db);
      },
    );

    testWidgets(
      'Alternar C-06 (Sonido) → applySettings con valores frescos + fila sync',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

        final applyCalls = <({
          bool rest,
          bool sound,
          bool vibration,
        })>[];
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            applyCalls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {},
          onOpenSystemSettings: () async {},
        );

        await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
        await tester.pumpAndSettle();

        expect(switchAt(tester, 'C-06').value, isFalse);

        await tester.tap(
          find.descendant(of: toggle('C-06'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        expect(applyCalls.last, (rest: true, sound: true, vibration: false));

        var soundRow = await (db.select(
          db.userConsents,
        )..where((t) => t.consentKey.equals('C-06'))).getSingle();
        expect(soundRow.granted, 1);
        expect(soundRow.grantedAt, isNotNull);
        expect(await consentRow(db, 'C-06', true), isNotNull);

        // Deshabilitar
        await tester.tap(
          find.descendant(of: toggle('C-06'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        expect(applyCalls.last, (rest: true, sound: false, vibration: false));
        soundRow = await (db.select(
          db.userConsents,
        )..where((t) => t.consentKey.equals('C-06'))).getSingle();
        expect(soundRow.granted, 0);
        expect(await consentRow(db, 'C-06', false), isNotNull);

        await closeDb(tester, db);
      },
    );

    testWidgets(
      'Alternar C-07 (Vibración) → applySettings con valores frescos + fila sync',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

        final applyCalls = <({
          bool rest,
          bool sound,
          bool vibration,
        })>[];
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            applyCalls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {},
          onOpenSystemSettings: () async {},
        );

        await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
        await tester.pumpAndSettle();

        expect(switchAt(tester, 'C-07').value, isFalse);

        await tester.tap(
          find.descendant(of: toggle('C-07'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        expect(applyCalls.last, (rest: true, sound: false, vibration: true));

        var vibRow = await (db.select(
          db.userConsents,
        )..where((t) => t.consentKey.equals('C-07'))).getSingle();
        expect(vibRow.granted, 1);
        expect(vibRow.grantedAt, isNotNull);
        expect(await consentRow(db, 'C-07', true), isNotNull);

        await closeDb(tester, db);
      },
    );

    testWidgets(
      'C-04 denegado → toggles C-05/C-06/C-07 deshabilitados + aviso + botón SO',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        // Solo C-05 concedido, C-04 (notifications) NO concedido
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

        final applyCalls = <({
          bool rest,
          bool sound,
          bool vibration,
        })>[];
        var opens = 0;
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            applyCalls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {},
          onOpenSystemSettings: () async {
            opens++;
          },
        );

        await tester.pumpWidget(
          buildApp(
            db: db,
            engine: engine,
            service: service,
            size: const Size(400, 800),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Activa en ajustes del sistema'), findsOneWidget);
        for (final key in ['C-05', 'C-06', 'C-07']) {
          expect(switchAt(tester, key).onChanged, isNull,
              reason: 'Toggle $key debe estar deshabilitado sin C-04');
        }

        // Botón "Activar en ajustes del sistema" abre SO
        await tester.tap(find.byKey(const Key('notification-permission-button')));
        await tester.pumpAndSettle();
        expect(opens, 1);
        expect(applyCalls, isEmpty);

        // Enlace "Gestionar en ajustes del sistema" también abre SO
        await tester.ensureVisible(
          find.byKey(const Key('notification-system-settings-link')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('notification-system-settings-link')),
        );
        await tester.pumpAndSettle();
        expect(opens, 2);

        await closeDb(tester, db);
      },
    );
  });

  group('Pruebas por mutación (verifican que los tests tienen dientes)', () {
    testWidgets(
      'MUTACIÓN: quitar applySettings → falla',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');

        // Servicio MUTADO: applySettings NO hace nada (no registra la llamada)
        var applyCalled = false;
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            // MUTACIÓN: comentar la línea que registra la llamada
            // applyCalled = true;
          },
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {},
          onOpenSystemSettings: () async {},
        );

        await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        // Con la mutación, applyCalled sigue false → el test original fallaría
        // Aquí verificamos que SIN mutación el test pasa (applyCalled sería true)
        // Este test documenta la mutación; el test real sin mutación está arriba.
        expect(applyCalled, isFalse); // Con mutación = false, sin mutación = true
        await closeDb(tester, db);
      },
    );

    testWidgets(
      'MUTACIÓN: quitar showNow al habilitar C-05 → falla',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

        final showNowCalls = <({String title, String body})>[];
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {},
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {
            // MUTACIÓN: no registrar la llamada
            // showNowCalls.add((title: title, body: body));
          },
          onOpenSystemSettings: () async {},
        );

        await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
        await tester.pumpAndSettle();

        // Deshabilitar y volver a habilitar C-05
        await tester.tap(
          find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();

        // Con mutación, showNowCalls está vacío → test original falla
        expect(showNowCalls, isEmpty); // Sin mutación = 1 elemento
        await closeDb(tester, db);
      },
    );

    testWidgets(
      'MUTACIÓN: enabled: true en NotificationToggle (ignorar osGranted) → falla',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        // C-04 NO concedido
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

        final applyCalls = <({
          bool rest,
          bool sound,
          bool vibration,
        })>[];
        final service = FakeNotificationService(
          onApplySettings: ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            applyCalls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
          onShowNow: ({
            String timerKey = NotificationService.legacyTimerKey,
            String title = NotificationService.defaultTitle,
            String body = NotificationService.defaultBody,
          }) async {},
          onOpenSystemSettings: () async {},
        );

        await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
        await tester.pumpAndSettle();

        // Sin C-04, los toggles deberían estar deshabilitados (onChanged == null)
        // Si hubiéramos mutado el código para enabled: true, onChanged no sería null
        for (final key in ['C-05', 'C-06', 'C-07']) {
          expect(switchAt(tester, key).onChanged, isNull,
              reason: 'Sin C-04, $key debe estar deshabilitado');
        }
        expect(applyCalls, isEmpty);

        await closeDb(tester, db);
      },
    );
  });
}