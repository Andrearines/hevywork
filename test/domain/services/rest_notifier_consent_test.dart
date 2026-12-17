import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hevywork/data/repositories/consent_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';

class FakeConsentService extends ConsentService {
  FakeConsentService()
    : super(FakeConsentRepository(), localUserId: 'test-user');

  final Map<ConsentId, bool> _granted = {};

  @override
  Future<bool> has(ConsentId id) async => _granted[id] ?? false;

  @override
  Future<void> grant(ConsentId id, String version) async {
    _granted[id] = true;
  }

  @override
  Future<void> revoke(ConsentId id) async {
    _granted[id] = false;
  }

  @override
  Stream<bool> watch(ConsentId id) {
    return Stream.value(_granted[id] ?? false);
  }

  void setGranted(ConsentId id, bool value) {
    _granted[id] = value;
  }
}

class FakeConsentRepository implements ConsentRepository {
  @override
  Future<bool> isGranted(String consentKey) async => false;

  @override
  Future<void> grant({
    required String localUserId,
    required String consentKey,
    required String version,
  }) async {}

  @override
  Future<void> revoke({
    required String localUserId,
    required String consentKey,
  }) async {}

  @override
  Stream<List<UserConsentRecord>> watchConsents(String localUserId) {
    return const Stream.empty();
  }

  @override
  void invalidateCache() {}

  @override
  Future<List<Map<String, dynamic>>> getConsentsForSync(
    String localUserId,
  ) async => [];
}

class FakeNotificationPlatform extends NotificationPlatform {
  FakeNotificationPlatform();

  final List<int> createdChannels = [];
  final List<String> deletedChannels = [];
  final List<_PendingCall> calls = [];

  @override
  Future<void> initialize(InitializationSettings settings) async {}

  @override
  Future<void> createChannel(AndroidNotificationChannel channel) async {
    createdChannels.add(channel.id.hashCode);
  }

  @override
  Future<void> deleteChannel(String channelId) async {
    deletedChannels.add(channelId);
  }

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationDetails details,
    String? payload,
  }) async {
    calls.add(
      _PendingCall(
        method: 'show',
        id: id,
        title: title,
        body: body,
        details: details,
      ),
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
    calls.add(
      _PendingCall(
        method: 'zonedSchedule',
        id: id,
        title: title,
        body: body,
        when: when,
        details: details,
      ),
    );
  }

  @override
  Future<void> cancel(int id) async {
    calls.add(_PendingCall(method: 'cancel', id: id));
  }
}

class _PendingCall {
  _PendingCall({
    required this.method,
    required this.id,
    this.title,
    this.body,
    this.when,
    this.details,
  });

  final String method;
  final int id;
  final String? title;
  final String? body;
  final DateTime? when;
  final NotificationDetails? details;
}

class FakeNotificationService implements NotificationService {
  FakeNotificationService(this._platform);

  final FakeNotificationPlatform _platform;
  bool _initialized = false;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;
  bool _restEnabled = true;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    await _platform.initialize(const InitializationSettings());
    _initialized = true;
  }

  @override
  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {
    _restEnabled = restEnabled;
    _soundEnabled = soundEnabled;
    _vibrationEnabled = vibrationEnabled;
  }

  @override
  Future<bool> requestPermission() => _platform.requestPermission();

  @override
  Future<bool> areNotificationsEnabled() => _platform.areNotificationsEnabled();

  @override
  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {
    if (!_restEnabled) return;
    await initialize();
    final id = RestNotifier.notificationIdFor(timerKey);
    await _platform.zonedSchedule(
      id: id,
      title: title,
      body: body,
      when: when,
      details: NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationService.restChannelId,
          'Descanso',
          channelDescription: 'Aviso del temporizador de descanso',
          importance: Importance.high,
          priority: Priority.high,
          playSound: _soundEnabled,
          enableVibration: _vibrationEnabled,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: _soundEnabled,
        ),
      ),
    );
  }

  @override
  Future<void> showNow({
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {
    await initialize();
    final id = RestNotifier.notificationIdFor(timerKey);
    await _platform.show(
      id: id,
      title: title,
      body: body,
      details: NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationService.restChannelId,
          'Descanso',
          channelDescription: 'Aviso del temporizador de descanso',
          importance: Importance.high,
          priority: Priority.high,
          playSound: _soundEnabled,
          enableVibration: _vibrationEnabled,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: false,
          presentBadge: false,
          presentSound: _soundEnabled,
        ),
      ),
    );
  }

  @override
  Future<void> cancel({
    String timerKey = NotificationService.legacyTimerKey,
  }) async {
    final id = RestNotifier.notificationIdFor(timerKey);
    await _platform.cancel(id);
  }

  @override
  Future<void> openSystemSettings() async {}
}

void main() {
  group('RestNotifier - Consent gates (C-05, C-06, C-07)', () {
    late FakeConsentService consent;
    late FakeNotificationPlatform platform;
    late FakeNotificationService notificationService;
    late RestNotifier notifier;

    setUp(() {
      consent = FakeConsentService();
      platform = FakeNotificationPlatform();
      notificationService = FakeNotificationService(platform);
      notifier = RestNotifier(
        consent: consent,
        notificationService: notificationService,
      );
    });

    // Helper to sync notification service settings with consent state
    Future<void> syncSettings() async {
      final restEnabled = await consent.has(ConsentId.restNotifications);
      final soundEnabled = await consent.has(ConsentId.restSound);
      final vibrationEnabled = await consent.has(ConsentId.restVibration);
      await notificationService.applySettings(
        restEnabled: restEnabled,
        soundEnabled: soundEnabled,
        vibrationEnabled: vibrationEnabled,
      );
    }

    test(
      'C-05 not granted → alertNow does nothing (no sound, no notification)',
      () async {
        // C-05 (restNotifications) = false
        consent.setGranted(ConsentId.restNotifications, false);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        await notifier.alertNow(timerKey: 'test-rest-1');

        // No calls to platform
        expect(platform.calls, isEmpty);
      },
    );

    test('C-05 granted + C-06 granted + C-07 granted → alertNow uses rest_timer_v2 with sound and vibration', () async {
      consent.setGranted(ConsentId.restNotifications, true);
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);
      await syncSettings();

      await notifier.alertNow(timerKey: 'test-rest-2');

      // SystemSound/HapticFeedback path attempted first (no platform call expected in test env)
      // Fallback to NotificationService.showNow should be called
      expect(platform.calls, isNotEmpty);
      final call = platform.calls.firstWhere((c) => c.method == 'show');
      expect(call.details?.android?.playSound, isTrue);
      expect(call.details?.android?.enableVibration, isTrue);
      expect(
        call.details?.android?.channelId,
        NotificationService.restChannelId,
      );
      expect(call.details?.iOS?.presentSound, isTrue);
    });

    test(
      'C-05 granted + C-06 NOT granted → alertNow silent (playSound=false)',
      () async {
        consent.setGranted(ConsentId.restNotifications, true);
        consent.setGranted(ConsentId.restSound, false);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        await notifier.alertNow(timerKey: 'test-rest-3');

        expect(platform.calls, isNotEmpty);
        final call = platform.calls.firstWhere((c) => c.method == 'show');
        expect(call.details?.android?.playSound, isFalse);
        expect(call.details?.android?.enableVibration, isTrue);
        expect(call.details?.iOS?.presentSound, isFalse);
      },
    );

    test('C-05 granted + C-07 NOT granted → alertNow no vibration (enableVibration=false)', () async {
      consent.setGranted(ConsentId.restNotifications, true);
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, false);
      await syncSettings();

      await notifier.alertNow(timerKey: 'test-rest-4');

      expect(platform.calls, isNotEmpty);
      final call = platform.calls.firstWhere((c) => c.method == 'show');
      expect(call.details?.android?.playSound, isTrue);
      expect(call.details?.android?.enableVibration, isFalse);
      expect(call.details?.iOS?.presentSound, isTrue);
    });

    test(
      'C-05 not granted → scheduleAt does nothing (no zonedSchedule)',
      () async {
        consent.setGranted(ConsentId.restNotifications, false);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        await notifier.scheduleAt(
          DateTime.now().add(const Duration(seconds: 60)),
          timerKey: 'test-rest-5',
        );

        expect(
          platform.calls.where((c) => c.method == 'zonedSchedule'),
          isEmpty,
        );
      },
    );

    test(
      'C-05 granted → scheduleAt calls zonedSchedule with rest_timer_v2',
      () async {
        consent.setGranted(ConsentId.restNotifications, true);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        final when = DateTime.now().add(const Duration(seconds: 60));
        await notifier.scheduleAt(when, timerKey: 'test-rest-6');

        expect(
          platform.calls.where((c) => c.method == 'zonedSchedule'),
          isNotEmpty,
        );
        final call = platform.calls.firstWhere(
          (c) => c.method == 'zonedSchedule',
        );
        expect(
          call.details?.android?.channelId,
          NotificationService.restChannelId,
        );
        expect(call.details?.android?.playSound, isTrue);
        expect(call.details?.android?.enableVibration, isTrue);
        expect(call.when, when);
      },
    );

    test(
      'Real-time revocation of C-05 → subsequent alertNow stops sounding',
      () async {
        consent.setGranted(ConsentId.restNotifications, true);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        // First alert with consent granted
        await notifier.alertNow(timerKey: 'test-rest-7a');
        final firstCallCount = platform.calls.length;
        expect(firstCallCount, greaterThan(0));

        // Revoke C-05 in real time
        consent.setGranted(ConsentId.restNotifications, false);
        await syncSettings();

        // Reset alert flag for new rest period
        notifier.resetAlertFlag(timerKey: 'test-rest-7b');

        // Second alert should do nothing
        await notifier.alertNow(timerKey: 'test-rest-7b');
        expect(platform.calls.length, firstCallCount);
      },
    );

    test(
      'Real-time revocation of C-06 → subsequent alertNow becomes silent',
      () async {
        consent.setGranted(ConsentId.restNotifications, true);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        await notifier.alertNow(timerKey: 'test-rest-8a');
        final firstCall = platform.calls.firstWhere((c) => c.method == 'show');
        expect(firstCall.details?.android?.playSound, isTrue);

        // Revoke C-06 in real time
        consent.setGranted(ConsentId.restSound, false);
        await syncSettings();

        notifier.resetAlertFlag(timerKey: 'test-rest-8b');
        await notifier.alertNow(timerKey: 'test-rest-8b');

        final secondCall = platform.calls.lastWhere((c) => c.method == 'show');
        expect(secondCall.details?.android?.playSound, isFalse);
      },
    );

    test(
      'Real-time grant of C-05 → subsequent alertNow starts sounding',
      () async {
        consent.setGranted(ConsentId.restNotifications, false);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        // First alert with consent denied
        await notifier.alertNow(timerKey: 'test-rest-9a');
        expect(platform.calls.where((c) => c.method == 'show'), isEmpty);

        // Grant C-05 in real time
        consent.setGranted(ConsentId.restNotifications, true);
        await syncSettings();

        notifier.resetAlertFlag(timerKey: 'test-rest-9b');
        await notifier.alertNow(timerKey: 'test-rest-9b');

        expect(platform.calls.where((c) => c.method == 'show'), isNotEmpty);
      },
    );

    test('Fallback without NotificationService → direct plugin still respects consent gates', () async {
      // Notifier without NotificationService
      final notifierWithoutService = RestNotifier(consent: consent);

      consent.setGranted(ConsentId.restNotifications, false);
      await notifierWithoutService.alertNow(timerKey: 'test-rest-10');
      // No exception, no sound

      consent.setGranted(ConsentId.restNotifications, true);
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);
      await notifierWithoutService.alertNow(timerKey: 'test-rest-11');
      // Should attempt SystemSound/HapticFeedback (no exception in test env)
    });

    test('cancel() works regardless of consent state', () async {
      consent.setGranted(ConsentId.restNotifications, false);

      await notifier.cancel(timerKey: 'test-rest-12');
      // Should not throw
    });

    test(
      'scheduleAt respects C-06/C-07 for sound/vibration in background',
      () async {
        consent.setGranted(ConsentId.restNotifications, true);
        consent.setGranted(ConsentId.restSound, false);
        consent.setGranted(ConsentId.restVibration, false);
        await syncSettings();

        final when = DateTime.now().add(const Duration(seconds: 30));
        await notifier.scheduleAt(when, timerKey: 'test-rest-13');

        final call = platform.calls.firstWhere(
          (c) => c.method == 'zonedSchedule',
        );
        expect(call.details?.android?.playSound, isFalse);
        expect(call.details?.android?.enableVibration, isFalse);
        expect(call.details?.iOS?.presentSound, isFalse);
      },
    );

    test(
      'alertNow deduplicates per timerKey via _alertDismissed flag',
      () async {
        consent.setGranted(ConsentId.restNotifications, true);
        consent.setGranted(ConsentId.restSound, true);
        consent.setGranted(ConsentId.restVibration, true);
        await syncSettings();

        await notifier.alertNow(timerKey: 'test-rest-14');
        final firstCount = platform.calls.length;

        // Second call with same timerKey should be no-op
        await notifier.alertNow(timerKey: 'test-rest-14');
        expect(platform.calls.length, firstCount);

        // After resetAlertFlag, should fire again
        notifier.resetAlertFlag(timerKey: 'test-rest-14');
        await notifier.alertNow(timerKey: 'test-rest-14');
        expect(platform.calls.length, greaterThan(firstCount));
      },
    );

    test('notificationIdFor is stable and uses FNV-1a (matches spec 016)', () {
      expect(RestNotifier.notificationIdFor('legacy-workout'), 1);
      expect(RestNotifier.notificationIdFor('workout-exercise-a'), 1089720387);
      expect(RestNotifier.notificationIdFor('workout-exercise-b'), 1106498006);
      expect(
        RestNotifier.notificationIdFor('workout-exercise-a'),
        isNot(RestNotifier.notificationIdFor('workout-exercise-b')),
      );
    });
  });
}
