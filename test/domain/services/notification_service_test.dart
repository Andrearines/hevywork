import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';

class ScheduleCall {
  const ScheduleCall({
    required this.id,
    required this.title,
    required this.body,
    required this.when,
    required this.details,
  });

  final int id;
  final String title;
  final String body;
  final DateTime when;
  final NotificationDetails details;
}

class ShowCall {
  const ShowCall({
    required this.id,
    required this.title,
    required this.body,
    required this.details,
  });

  final int id;
  final String title;
  final String body;
  final NotificationDetails details;
}

class FakeNotificationPlatform implements NotificationPlatform {
  final List<AndroidNotificationChannel> createdChannels = [];
  final List<String> deletedChannels = [];
  final List<ScheduleCall> schedules = [];
  final List<ShowCall> shows = [];
  final List<int> cancels = [];
  int initializeCalls = 0;
  InitializationSettings? lastSettings;
  bool permissionResult = true;
  bool enabledResult = true;
  bool permissionRequested = false;
  bool enabledChecked = false;

  @override
  Future<void> initialize(InitializationSettings settings) async {
    initializeCalls++;
    lastSettings = settings;
  }

  @override
  Future<void> createChannel(AndroidNotificationChannel channel) async {
    createdChannels.add(channel);
  }

  @override
  Future<void> deleteChannel(String channelId) async {
    deletedChannels.add(channelId);
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequested = true;
    return permissionResult;
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    enabledChecked = true;
    return enabledResult;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationDetails details,
    String? payload,
  }) async {
    shows.add(ShowCall(id: id, title: title, body: body, details: details));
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
      ScheduleCall(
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
    cancels.add(id);
  }
}

AndroidNotificationDetails androidOf(NotificationDetails details) {
  final android = details.android;
  if (android == null) throw StateError('missing Android details');
  return android;
}

DarwinNotificationDetails darwinOf(NotificationDetails details) {
  final darwin = details.iOS;
  if (darwin == null) throw StateError('missing Darwin details');
  return darwin;
}

void main() {
  tz_data.initializeTimeZones();

  group('Notification scheduling instant', () {
    test('scheduledDateFor conserva el instante con offset local no UTC', () {
      final when = DateTime.parse('2026-03-01T12:00:00.000+02:00');

      final scheduled = FlutterLocalNotificationPlatform.scheduledDateFor(
        when,
      );

      expect(scheduled.millisecondsSinceEpoch, when.millisecondsSinceEpoch);
      expect(scheduled.toUtc().hour, 10);
    });
  });

  group('NotificationServiceImpl channel configuration', () {
    test('applySettings configures rest_timer_v2 with alarm sound and no vibration', () async {
      final platform = FakeNotificationPlatform();
      final service = NotificationServiceImpl(platform: platform);

      await service.initialize();
      await service.applySettings(
        restEnabled: true,
        soundEnabled: true,
        vibrationEnabled: false,
      );

      final channel = platform.createdChannels.last;
      expect(channel.id, 'rest_timer_v2');
      expect(channel.name, 'Avisos de descanso');
      expect(channel.importance, Importance.high);
      expect(channel.playSound, isTrue);
      expect(channel.enableVibration, isFalse);
      expect(channel.audioAttributesUsage, AudioAttributesUsage.alarm);

      final android = buildRestAndroidNotificationDetails(
        soundEnabled: true,
        vibrationEnabled: false,
      );
      expect(android.channelId, 'rest_timer_v2');
      expect(android.importance, Importance.high);
      expect(android.priority, Priority.high);
      expect(android.playSound, isTrue);
      expect(android.enableVibration, isFalse);
      expect(android.audioAttributesUsage, AudioAttributesUsage.alarm);
      expect(android.icon, '@drawable/ic_stat_logo');

      final darwin = buildRestDarwinNotificationDetails(soundEnabled: true);
      expect(darwin.presentAlert, isTrue);
      expect(darwin.presentBadge, isFalse);
      expect(darwin.presentSound, isTrue);
    });

    test('delete then create recreates the channel when sound or vibration changes', () async {
      final platform = FakeNotificationPlatform();
      final service = NotificationServiceImpl(platform: platform);
      await service.initialize();
      final initialCount = platform.createdChannels.length;

      await service.applySettings(
        restEnabled: true,
        soundEnabled: true,
        vibrationEnabled: false,
      );
      expect(platform.deletedChannels.length, 2);
      expect(platform.createdChannels.length, initialCount + 1);
      expect(platform.createdChannels.last.enableVibration, isFalse);

      await service.applySettings(
        restEnabled: true,
        soundEnabled: true,
        vibrationEnabled: false,
      );
      expect(platform.deletedChannels.length, 2);
      expect(platform.createdChannels.length, initialCount + 1);

      await service.applySettings(
        restEnabled: false,
        soundEnabled: false,
        vibrationEnabled: false,
      );
      expect(platform.deletedChannels.length, 3);
      expect(platform.createdChannels.length, initialCount + 2);
      expect(platform.createdChannels.last.playSound, isFalse);
    });

    test('initialize builds the channel once and is idempotent', () async {
      final platform = FakeNotificationPlatform();
      final service = NotificationServiceImpl(platform: platform);

      await service.initialize();
      await service.initialize();

      expect(platform.initializeCalls, 1);
      expect(platform.deletedChannels, ['rest_timer_v2']);
      expect(platform.createdChannels.length, 1);
      expect(platform.lastSettings, isNotNull);
    });
  });

  group('NotificationServiceImpl pending notifications', () {
    test('applySettings cancels and reschedules pending notifications with new details', () async {
      final platform = FakeNotificationPlatform();
      final service = NotificationServiceImpl(platform: platform);
      final when = DateTime.utc(2026, 12, 20, 10, 30);
      await service.initialize();
      await service.scheduleAt(
        when,
        timerKey: 'rest-1',
        title: 'Descanso',
        body: 'Vuelve al entrenamiento',
      );
      final scheduledBefore = platform.schedules.length;

      await service.applySettings(
        restEnabled: true,
        soundEnabled: false,
        vibrationEnabled: true,
      );

      final id = restNotificationIdFor('rest-1');
      expect(platform.cancels, contains(id));
      expect(platform.schedules.length, scheduledBefore + 1);
      final rescheduled = platform.schedules.last;
      expect(rescheduled.id, id);
      expect(rescheduled.title, 'Descanso');
      expect(rescheduled.body, 'Vuelve al entrenamiento');
      expect(rescheduled.when, when);
      final android = androidOf(rescheduled.details);
      expect(android.playSound, isFalse);
      expect(android.enableVibration, isTrue);
      expect(android.priority, Priority.high);
      expect(android.audioAttributesUsage, AudioAttributesUsage.alarm);
      expect(android.icon, '@drawable/ic_stat_logo');
      expect(darwinOf(rescheduled.details).presentSound, isFalse);
    });

    test(
      'restEnabled false cancels pending notifications without rescheduling',
      () async {
        final platform = FakeNotificationPlatform();
        final service = NotificationServiceImpl(platform: platform);
        await service.initialize();
        await service.scheduleAt(
          DateTime.utc(2026, 12, 20, 10, 30),
          timerKey: 'rest-2',
        );
        final scheduledBefore = platform.schedules.length;

        await service.applySettings(
          restEnabled: false,
          soundEnabled: true,
          vibrationEnabled: false,
        );

        expect(platform.cancels, contains(restNotificationIdFor('rest-2')));
        expect(platform.schedules.length, scheduledBefore);
      },
    );

    test(
      'scheduleAt and showNow use the rest_timer_v2 details with logo icon',
      () async {
        final platform = FakeNotificationPlatform();
        final service = NotificationServiceImpl(platform: platform);

        await service.scheduleAt(
          DateTime.utc(2026, 12, 20, 10, 30),
          timerKey: 'rest-3',
        );
        await service.showNow(timerKey: 'rest-3');

        expect(platform.schedules.length, 1);
        expect(platform.shows.length, 1);
        for (final details in [
          platform.schedules.single.details,
          platform.shows.single.details,
        ]) {
          final android = androidOf(details);
          expect(android.channelId, 'rest_timer_v2');
          expect(android.icon, '@drawable/ic_stat_logo');
          expect(android.importance, Importance.high);
          expect(android.priority, Priority.high);
          expect(android.audioAttributesUsage, AudioAttributesUsage.alarm);
          expect(darwinOf(details).presentSound, isTrue);
        }
      },
    );

    test('cancel removes the pending notification from the platform', () async {
      final platform = FakeNotificationPlatform();
      final service = NotificationServiceImpl(platform: platform);
      await service.scheduleAt(
        DateTime.utc(2026, 12, 20, 10, 30),
        timerKey: 'rest-4',
      );

      await service.cancel(timerKey: 'rest-4');

      expect(platform.cancels, contains(restNotificationIdFor('rest-4')));
      await service.applySettings(
        restEnabled: true,
        soundEnabled: true,
        vibrationEnabled: false,
      );
      expect(platform.schedules.length, 1);
    });
  });

  group('NotificationServiceImpl permissions', () {
    test(
      'requestPermission and areNotificationsEnabled delegate to the platform',
      () async {
        final platform = FakeNotificationPlatform()
          ..permissionResult = false
          ..enabledResult = true;
        final service = NotificationServiceImpl(platform: platform);

        expect(await service.requestPermission(), isFalse);
        expect(await service.areNotificationsEnabled(), isTrue);
        expect(platform.permissionRequested, isTrue);
        expect(platform.enabledChecked, isTrue);
      },
    );

    test('openSystemSettings uses the injected callback', () async {
      var opens = 0;
      final service = NotificationServiceImpl(
        platform: FakeNotificationPlatform(),
        openSystemSettings: () async {
          opens++;
        },
      );

      await service.openSystemSettings();

      expect(opens, 1);
    });
  });

  group('NotificationService seam', () {
    test('legacy callback constructor still delegates applySettings', () async {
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

      await service.applySettings(
        restEnabled: true,
        soundEnabled: true,
        vibrationEnabled: false,
      );

      expect(calls, [(rest: true, sound: true, vibration: false)]);
    });
  });
}
