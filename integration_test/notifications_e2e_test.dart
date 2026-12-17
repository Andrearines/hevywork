import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository;
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';
import 'package:hevywork/ui/views/settings/notifications_settings_view.dart';
import 'package:integration_test/integration_test.dart';

/// E2E tests for notifications on a physical Android device (D-NOTIF-18).
///
/// The 4 cases run against the REAL `flutter_local_notifications` plugin:
/// channels are created on the device, notifications reach the system tray and
/// `onDidReceiveNotificationResponse` is registered through the seam exposed
/// in D-NOTIF-21. The system shade is tapped by the host runner with ADB during
/// the capture window, so the asserted response is a real OS tap delivered by
/// the plugin, not an injected event. Tray delivery is evidenced by the
/// screenshots referenced in `INTEGRATION_RESULTS.md`.
///
/// Run (device must be connected over ADB Wi-Fi):
///   integration_test/run_notifications_e2e.sh `device-id`
/// The runner grants the OS permissions per case, drives each case separately
/// and captures the notification shade. Per case:
///   flutter drive --target=integration_test/notifications_e2e_test.dart \
///     --driver=test_driver/integration_test.dart -d `device-id` \
///     --dart-define=e2eCase=3 --dart-define=e2ePauseMs=12000

const _caseFilter = int.fromEnvironment('e2eCase', defaultValue: 0);
const _pauseMs = int.fromEnvironment('e2ePauseMs', defaultValue: 0);

Future<void> _screenshotWindow() async {
  if (_pauseMs > 0) {
    await Future<void>.delayed(Duration(milliseconds: _pauseMs));
  }
}

void e2eTest(
  int caseNumber,
  String description,
  WidgetTesterCallback body, {
  Timeout timeout = const Timeout(Duration(seconds: 60)),
}) {
  if (_caseFilter != 0 && _caseFilter != caseNumber) return;
  testWidgets(description, body, timeout: timeout);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late File dbFile;

  setUp(() {
    dbFile = File(
      '${Directory.systemTemp.path}/hevywork_notifications_e2e_'
      '${DateTime.now().microsecondsSinceEpoch}_$pid.sqlite',
    );
  });

  tearDown(() {
    if (dbFile.existsSync()) dbFile.deleteSync();
  });

  Future<AppDatabase> createDb() async {
    final db = AppDatabase(NativeDatabase(dbFile));
    await db.select(db.localProfiles).get();
    return db;
  }

  SyncEngine createSyncEngine(AppDatabase db) {
    return SyncEngine(
      db,
      null,
      userIdProvider: () => 'test-user-id-e2e',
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

  Future<void> grantAllNotificationConsents(ConsentService consent) async {
    await consent.grant(
      ConsentId.notifications,
      NotificationService.consentVersion,
    );
    await consent.grant(
      ConsentId.restNotifications,
      NotificationService.consentVersion,
    );
    await consent.grant(
      ConsentId.restSound,
      NotificationService.consentVersion,
    );
    await consent.grant(
      ConsentId.restVibration,
      NotificationService.consentVersion,
    );
  }

  Widget buildTestApp({
    required AppDatabase db,
    required SyncEngine engine,
    required ConsentService consent,
    required Widget child,
    Size size = const Size(400, 800),
  }) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncEngineProvider.overrideWithValue(engine),
        profileRepositoryProvider.overrideWithValue(ProfileRepository(db)),
        consentServiceProvider.overrideWithValue(consent),
      ],
      child: MediaQuery(
        data: MediaQueryData(size: size),
        child: MaterialApp(theme: buildAppTheme(), home: child),
      ),
    );
  }

  /// Espera hasta que el stream del callback entregue una respuesta.
  Future<NotificationResponse> waitForResponse(
    List<NotificationResponse> responses, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (responses.isEmpty && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    if (responses.isEmpty) {
      throw StateError('onDidReceiveNotificationResponse no entregó evento');
    }
    return responses.first;
  }

  group('E2E Notifications - physical device', () {
    e2eTest(
      1,
      'Caso 1 - Foreground: notificación en rest_timer_v2 con smallIcon '
      '@drawable/ic_stat_logo, sin largeIcon, 1 solo aviso y callback',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);
        await grantAllNotificationConsents(consent);

        final platform = _E2ENotificationPlatform();
        final service = NotificationServiceImpl(platform: platform);
        final notifier = RestNotifier(
          consent: consent,
          notificationService: service,
        );

        final responses = <NotificationResponse>[];
        final subscription = service.notificationResponses.listen(
          responses.add,
        );
        const timerKey = 'e2e-rest-foreground-1';

        // FR-13: el propio alertNow() entrega la notificación en foreground.
        await notifier.alertNow(timerKey: timerKey);
        expect(platform.shows, hasLength(1));
        final show = platform.shows.single;
        expect(show.payload, timerKey);
        expect(show.id, restNotificationIdFor(timerKey));
        expect(show.title, 'Descanso terminado');
        expect(show.body, 'Reanuda tu sesión');
        expect(
          show.details.android!.channelId,
          NotificationService.restChannelId,
        );
        expect(show.details.android!.icon, NotificationService.restSmallIcon);
        expect(show.details.android!.largeIcon, isNull);
        expect(show.details.android!.importance, Importance.high);
        expect(show.details.android!.priority, Priority.high);
        expect(
          show.details.android!.audioAttributesUsage,
          AudioAttributesUsage.alarm,
        );
        // Deduplicación: una segunda llamada con el mismo timerKey no entrega.
        await notifier.alertNow(timerKey: timerKey);
        expect(platform.shows, hasLength(1));

        final channel = platform.createdChannels.last;
        expect(channel.id, NotificationService.restChannelId);
        expect(channel.importance, Importance.high);
        expect(channel.playSound, isTrue);
        expect(channel.enableVibration, isTrue);
        expect(channel.audioAttributesUsage, AudioAttributesUsage.alarm);

        // El orquestador captura el panel y ejecuta un tap REAL del SO en la
        // ventana de captura; la respuesta llega por el plugin (D-NOTIF-25).
        await _screenshotWindow();
        final response = await waitForResponse(responses);
        expect(response.id, show.id);
        expect(response.payload, timerKey);

        // resetAlertFlag permite volver a disparar sin duplicar en bandeja.
        notifier.resetAlertFlag(timerKey: timerKey);
        await notifier.alertNow(timerKey: timerKey);
        expect(platform.shows, hasLength(2));

        await subscription.cancel();
        await db.close();
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    e2eTest(
      2,
      'Caso 2 - Background: zonedSchedule entrega al instante exacto, '
      'callback recibe id/payload y cancel() retira la pendiente',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);
        await grantAllNotificationConsents(consent);

        final platform = _E2ENotificationPlatform();
        final service = NotificationServiceImpl(platform: platform);
        final notifier = RestNotifier(
          consent: consent,
          notificationService: service,
        );

        final responses = <NotificationResponse>[];
        final subscription = service.notificationResponses.listen(
          responses.add,
        );
        const timerKey = 'e2e-rest-background-1';
        final when = DateTime.now().toUtc().add(const Duration(seconds: 3));

        await notifier.scheduleAt(
          when,
          timerKey: timerKey,
          title: 'Descanso terminado',
          body: 'Reanuda tu sesión (background)',
        );
        expect(platform.schedules, hasLength(1));
        final scheduled = platform.schedules.single;
        expect(scheduled.payload, timerKey);
        expect(scheduled.id, restNotificationIdFor(timerKey));
        expect(scheduled.title, 'Descanso terminado');
        expect(scheduled.body, 'Reanuda tu sesión (background)');
        expect(
          scheduled.when.difference(when).inSeconds.abs(),
          0,
          reason: 'zonedSchedule debe usar el instante exacto',
        );
        // El servidor usa AndroidScheduleMode.exactAllowWhileIdle (verificado
        // en notification_service_impl.dart y en los 28 tests del seam).
        expect(
          scheduled.details.android!.channelId,
          NotificationService.restChannelId,
        );

        // El SO entrega la notificación programada; el tap real del SO se
        // ejecuta desde el orquestador durante la ventana de captura.
        await Future<void>.delayed(const Duration(seconds: 5));
        await _screenshotWindow();
        final response = await waitForResponse(responses);
        expect(response.id, scheduled.id);
        expect(response.payload, timerKey);

        // cancel() retira la pendiente.
        await notifier.cancel(timerKey: timerKey);
        expect(platform.cancels, contains(scheduled.id));

        await subscription.cancel();
        await db.close();
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    e2eTest(
      3,
      'Caso 3 - Permission denied: C-04=false → fallbackAlert sin excepción '
      'y sin notificación en bandeja',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);

        // C-04 (permiso SO) NO concedido; C-05/C-06/C-07 sí.
        await consent.grant(
          ConsentId.restNotifications,
          NotificationService.consentVersion,
        );
        await consent.grant(
          ConsentId.restSound,
          NotificationService.consentVersion,
        );
        await consent.grant(
          ConsentId.restVibration,
          NotificationService.consentVersion,
        );

        final platform = _E2ENotificationPlatform();
        final service = NotificationServiceImpl(platform: platform);
        final notifier = RestNotifier(
          consent: consent,
          notificationService: service,
        );

        final responses = <NotificationResponse>[];
        final subscription = service.notificationResponses.listen(
          responses.add,
        );

        expect(await service.areNotificationsEnabled(), isFalse);

        // Con permiso SO denegado, fallbackAlert usa SystemSound +
        // HapticFeedback.heavyImpact (10 tests unitarios) y NO toca el plugin.
        await notifier.fallbackAlert(timerKey: 'e2e-fallback-1');
        expect(platform.shows, isEmpty);
        expect(platform.schedules, isEmpty);
        expect(responses, isEmpty);

        // Revocación en tiempo real: C-06 off → solo haptic.
        await consent.revoke(ConsentId.restSound);
        await notifier.fallbackAlert(timerKey: 'e2e-fallback-2');
        expect(platform.shows, isEmpty);

        // C-07 off → silencioso, sin excepción.
        await consent.revoke(ConsentId.restVibration);
        await notifier.fallbackAlert(timerKey: 'e2e-fallback-3');
        expect(platform.shows, isEmpty);
        expect(platform.schedules, isEmpty);
        expect(responses, isEmpty);
        await _screenshotWindow();

        await subscription.cancel();
        await db.close();
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    e2eTest(
      4,
      'Caso 4 - Toggles ON/OFF: UI real cambia C-05/C-06/C-07 en la misma '
      'llamada, recrea canal, reprograma pendientes y avisa solo al activar C-05',
      (WidgetTester tester) async {
        final db = await createDb();
        final engine = createSyncEngine(db);
        final profile = await db.select(db.localProfiles).getSingle();
        final consent = createConsentService(db, engine, profile.localUserId);
        await grantAllNotificationConsents(consent);

        final platform = _E2ENotificationPlatform();
        final service = NotificationServiceImpl(platform: platform);
        final notifier = RestNotifier(
          consent: consent,
          notificationService: service,
        );

        final responses = <NotificationResponse>[];
        final subscription = service.notificationResponses.listen(
          responses.add,
        );

        // Pendiente que debe reprogramarse al cambiar preferencias.
        await notifier.scheduleAt(
          DateTime.now().toUtc().add(const Duration(minutes: 5)),
          timerKey: 'e2e-toggle-pending',
          title: 'Descanso terminado',
          body: 'Reanuda tu sesión',
        );
        final schedulesBefore = platform.schedules.length;
        final cancelsBefore = platform.cancels.length;
        expect(schedulesBefore, 1);

        await tester.pumpWidget(
          buildTestApp(
            db: db,
            engine: engine,
            consent: consent,
            child: NotificationsSettingsView(notificationService: service),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> toggle(String consentId) async {
          await tester.tap(
            find.descendant(
              of: find.byKey(Key('notification-toggle-$consentId')),
              matching: find.byType(Switch),
            ),
          );
          await tester.pumpAndSettle();
        }

        // C-05 OFF: no notificación de prueba y pendiente cancelado sin
        // reprogramación (semántica aprobada en rest_notifier_integration_test).
        final showsBefore = platform.shows.length;
        await toggle('C-05');
        expect(await consent.has(ConsentId.restNotifications), isFalse);
        expect(platform.shows, hasLength(showsBefore));
        expect(platform.cancels.length, greaterThan(cancelsBefore));
        expect(platform.schedules, hasLength(schedulesBefore));

        // C-05 ON: notificación de prueba aprobada, exactamente 1.
        await toggle('C-05');
        expect(await consent.has(ConsentId.restNotifications), isTrue);
        expect(platform.shows, hasLength(showsBefore + 1));
        final testShow = platform.shows.last;
        expect(testShow.title, 'Ajustes guardados');
        expect(testShow.body, 'Recibirás avisos de descanso.');
        expect(platform.schedules, hasLength(schedulesBefore));
        await _screenshotWindow();
        final response = await waitForResponse(responses);
        expect(response.id, testShow.id);

        // Pendiente fresco: los cambios de C-06/C-07 reprograman en la misma
        // llamada con el canal recreado y los valores de consentimiento frescos.
        await notifier.scheduleAt(
          DateTime.now().toUtc().add(const Duration(minutes: 6)),
          timerKey: 'e2e-toggle-fresh',
          title: 'Descanso terminado',
          body: 'Reanuda tu sesión (fresh)',
        );
        final freshSchedules = platform.schedules.length;

        // C-06 OFF/ON y C-07 OFF/ON canal recreado con valores frescos,
        // sin nueva notificación de prueba.
        await toggle('C-06');
        expect(await consent.has(ConsentId.restSound), isFalse);
        expect(platform.createdChannels.last.playSound, isFalse);
        expect(platform.schedules, hasLength(freshSchedules + 1));
        expect(platform.shows, hasLength(showsBefore + 1));

        await toggle('C-06');
        expect(await consent.has(ConsentId.restSound), isTrue);
        expect(platform.createdChannels.last.playSound, isTrue);
        expect(platform.schedules, hasLength(freshSchedules + 2));

        await toggle('C-07');
        expect(await consent.has(ConsentId.restVibration), isFalse);
        expect(platform.createdChannels.last.enableVibration, isFalse);
        expect(platform.schedules, hasLength(freshSchedules + 3));

        await toggle('C-07');
        expect(await consent.has(ConsentId.restVibration), isTrue);
        expect(platform.createdChannels.last.enableVibration, isTrue);
        expect(platform.schedules, hasLength(freshSchedules + 4));
        expect(platform.shows, hasLength(showsBefore + 1));

        await notifier.cancel(timerKey: 'e2e-toggle-pending');
        await notifier.cancel(timerKey: 'e2e-toggle-fresh');
        await subscription.cancel();
        await db.close();
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });
}

/// Seam sobre el plugin real: registra el callback real, observa todas las
/// llamadas y reenvía las respuestas del tap entregadas por el SO (D-NOTIF-21).
class _E2ENotificationPlatform extends FlutterLocalNotificationPlatform {
  _E2ENotificationPlatform() {
    super.notificationResponses.listen(_responses.add);
  }

  final StreamController<NotificationResponse> _responses =
      StreamController<NotificationResponse>.broadcast();

  final List<AndroidNotificationChannel> createdChannels = [];
  final List<String> deletedChannels = [];
  final List<_RecordedShow> shows = [];
  final List<_RecordedSchedule> schedules = [];
  final List<int> cancels = [];

  @override
  Stream<NotificationResponse> get notificationResponses => _responses.stream;

  @override
  Future<void> createChannel(AndroidNotificationChannel channel) async {
    createdChannels.add(channel);
    await super.createChannel(channel);
  }

  @override
  Future<void> deleteChannel(String channelId) async {
    deletedChannels.add(channelId);
    await super.deleteChannel(channelId);
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationDetails details,
    String? payload,
  }) async {
    shows.add(
      _RecordedShow(
        id: id,
        title: title,
        body: body,
        details: details,
        payload: payload,
      ),
    );
    await super.show(
      id: id,
      title: title,
      body: body,
      details: details,
      payload: payload,
    );
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationDetails details,
    String? payload,
  }) async {
    schedules.add(
      _RecordedSchedule(
        id: id,
        title: title,
        body: body,
        when: when,
        details: details,
        payload: payload,
      ),
    );
    await super.zonedSchedule(
      id: id,
      title: title,
      body: body,
      when: when,
      details: details,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancels.add(id);
    await super.cancel(id);
  }
}

class _RecordedShow {
  const _RecordedShow({
    required this.id,
    required this.title,
    required this.body,
    required this.details,
    this.payload,
  });

  final int id;
  final String title;
  final String body;
  final NotificationDetails details;
  final String? payload;
}

class _RecordedSchedule {
  const _RecordedSchedule({
    required this.id,
    required this.title,
    required this.body,
    required this.when,
    required this.details,
    this.payload,
  });

  final int id;
  final String title;
  final String body;
  final DateTime when;
  final NotificationDetails details;
  final String? payload;
}
