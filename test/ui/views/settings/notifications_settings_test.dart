import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_notifications_'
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
    required NotificationService service,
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

  testWidgets('C-04 granted → cada toggle grant/revoke + applySettings con '
      'valores correctos; persiste en Drift y encola sync', (
    WidgetTester tester,
  ) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);

    await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
    await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
    await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');

    final calls = <({bool rest, bool sound, bool vibration})>[];
    var opens = 0;
    final service = NotificationService(
      applySettings:
          ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            calls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
      openSystemSettings: () async {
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
    expect(switchAt(tester, 'C-06').value, isTrue);
    expect(switchAt(tester, 'C-07').value, isFalse);

    await tester.tap(
      find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(calls.last, (rest: false, sound: true, vibration: false));

    var restRow = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-05'))).getSingle();
    expect(restRow.granted, 0);
    expect(restRow.revokedAt, isNotNull);
    expect(await consentRow(db, 'C-05', false), isNotNull);
    expect(switchAt(tester, 'C-05').value, isFalse);

    await tester.tap(
      find.descendant(of: toggle('C-06'), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(calls.last, (rest: false, sound: false, vibration: false));
    var soundRow = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-06'))).getSingle();
    expect(soundRow.granted, 0);
    expect(await consentRow(db, 'C-06', false), isNotNull);

    await tester.tap(
      find.descendant(of: toggle('C-07'), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(calls.last, (rest: false, sound: false, vibration: true));
    var vibrationRow = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-07'))).getSingle();
    expect(vibrationRow.granted, 1);
    expect(vibrationRow.grantedAt, isNotNull);
    expect(await consentRow(db, 'C-07', true), isNotNull);

    await tester.tap(
      find.descendant(of: toggle('C-05'), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(calls.last, (rest: true, sound: false, vibration: true));
    restRow = await (db.select(
      db.userConsents,
    )..where((t) => t.consentKey.equals('C-05'))).getSingle();
    expect(restRow.granted, 1);
    expect(restRow.grantedAt, isNotNull);
    expect(await consentRow(db, 'C-05', true), isNotNull);

    expect(calls, hasLength(4));
    expect(opens, 0);
    await closeDb(tester, db);
  });

  testWidgets('C-04 denegado → toggles deshabilitados + aviso + botón abre '
      'ajustes SO sin alternar nada', (WidgetTester tester) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);

    await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

    final calls = <({bool rest, bool sound, bool vibration})>[];
    var opens = 0;
    final service = NotificationService(
      applySettings:
          ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            calls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
      openSystemSettings: () async {
        opens++;
      },
    );

    await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
    await tester.pumpAndSettle();

    expect(find.text('Activa en ajustes del sistema'), findsOneWidget);
    for (final key in ['C-05', 'C-06', 'C-07']) {
      expect(switchAt(tester, key).onChanged, isNull);
    }

    await tester.tap(find.byKey(const Key('notification-permission-button')));
    await tester.pumpAndSettle();
    expect(opens, 1);
    expect(calls, isEmpty);

    await closeDb(tester, db);
  });

  testWidgets('enlace "Gestionar en ajustes del sistema" abre ajustes SO', (
    WidgetTester tester,
  ) async {
    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);
    await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');

    final calls = <({bool rest, bool sound, bool vibration})>[];
    var opens = 0;
    final service = NotificationService(
      applySettings:
          ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            calls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
      openSystemSettings: () async {
        opens++;
      },
    );

    await tester.pumpWidget(buildApp(db: db, engine: engine, service: service));
    await tester.pumpAndSettle();

    expect(find.text('Gestionar en ajustes del sistema'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('notification-system-settings-link')),
    );
    await tester.pumpAndSettle();

    expect(opens, 1);
    expect(calls, isEmpty);
    await closeDb(tester, db);
  });

  testWidgets('sin overflow a 320dp/textScaler 1.3', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = await createDb();
    final engine = createSyncEngine(db);
    final profile = await db.select(db.localProfiles).getSingle();
    final consent = createConsentService(db, engine, profile.localUserId);
    await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
    await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

    final calls = <({bool rest, bool sound, bool vibration})>[];
    final service = NotificationService(
      applySettings:
          ({
            required restEnabled,
            required soundEnabled,
            required vibrationEnabled,
          }) async {
            calls.add((
              rest: restEnabled,
              sound: soundEnabled,
              vibration: vibrationEnabled,
            ));
          },
      openSystemSettings: () async {},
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

    final view = tester.element(find.byType(NotificationsSettingsView));
    expect(MediaQuery.sizeOf(view).width, 320);
    expect(MediaQuery.textScalerOf(view).scale(16), closeTo(20.8, 0.01));
    expect(tester.takeException(), isNull);

    for (final key in ['C-05', 'C-06', 'C-07']) {
      await tester.ensureVisible(toggle(key));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.ensureVisible(
      find.byKey(const Key('notification-system-settings-link')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(of: toggle('C-06'), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(calls.last, (rest: true, sound: true, vibration: false));
    expect(tester.takeException(), isNull);

    await closeDb(tester, db);
  });

  test('buildRestNotificationChannel refleja sonido y vibración en el canal '
      'rest_timer_v2', () {
    final silent = buildRestNotificationChannel(
      soundEnabled: false,
      vibrationEnabled: false,
    );
    expect(silent.id, 'rest_timer_v2');
    expect(silent.name, 'Avisos de descanso');
    expect(silent.importance, Importance.high);
    expect(silent.audioAttributesUsage, AudioAttributesUsage.alarm);
    expect(silent.playSound, isFalse);
    expect(silent.enableVibration, isFalse);

    final full = buildRestNotificationChannel(
      soundEnabled: true,
      vibrationEnabled: true,
    );
    expect(full.playSound, isTrue);
    expect(full.enableVibration, isTrue);

    final mixed = buildRestNotificationChannel(
      soundEnabled: true,
      vibrationEnabled: false,
    );
    expect(mixed.playSound, isTrue);
    expect(mixed.enableVibration, isFalse);
  });
}
