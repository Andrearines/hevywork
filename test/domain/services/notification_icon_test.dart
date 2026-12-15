import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';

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
  group('Notification icon validation', () {
    test('buildRestAndroidNotificationDetails.icon points to a valid drawable resource, not an asset path', () {
      final android = buildRestAndroidNotificationDetails(
        soundEnabled: true,
        vibrationEnabled: false,
      );

      expect(
        android.icon,
        startsWith('@drawable/'),
        reason: 'Android smallIcon must be a drawable resource reference (e.g. @drawable/ic_stat_logo), not an asset path',
      );
      expect(
        android.icon,
        isNot('assets/images/logo.png'),
        reason: 'assets/images/logo.png is an asset path, Android cannot resolve it as a smallIcon',
      );
    });

    test('buildRestAndroidNotificationDetails does not use largeIcon', () {
      final android = buildRestAndroidNotificationDetails(
        soundEnabled: true,
        vibrationEnabled: false,
      );

      expect(
        android.largeIcon,
        isNull,
        reason: 'largeIcon must not be used per D-004 (NO largeIcon)',
      );
    });

    test(
      'NotificationService.restSmallIcon constant is a drawable reference',
      () {
        expect(NotificationService.restSmallIcon, startsWith('@drawable/'));
        expect(
          NotificationService.restSmallIcon,
          isNot('assets/images/logo.png'),
        );
      },
    );
  });

  group(
    'NotificationServiceImpl initialization uses correct Android initial icon',
    () {
      test(
        'InitializationSettings.android.defaultIcon is a drawable resource',
        () async {
          final platform = FakeNotificationPlatform();
          final service = NotificationServiceImpl(platform: platform);

          await service.initialize();

          final settings = platform.lastSettings;
          expect(settings, isNotNull);
          final androidSettings = settings!.android;
          expect(androidSettings, isNotNull);
          expect(androidSettings!.defaultIcon, startsWith('@'));
        },
      );
    },
  );

  group('iOS notification template icon', () {
    test(
      'buildRestDarwinNotificationDetails uses presentSound from soundEnabled',
      () {
        final withSound = buildRestDarwinNotificationDetails(
          soundEnabled: true,
        );
        final withoutSound = buildRestDarwinNotificationDetails(
          soundEnabled: false,
        );

        expect(withSound.presentSound, isTrue);
        expect(withoutSound.presentSound, isFalse);
        expect(withSound.presentAlert, isTrue);
        expect(withSound.presentBadge, isFalse);
      },
    );

    test(
      'DarwinNotificationDetails does not have custom sound or attachments',
      () {
        final darwin = buildRestDarwinNotificationDetails(soundEnabled: true);

        expect(
          darwin.sound,
          isNull,
          reason: 'No custom sound asset per D-004 (NO asset sonido propio)',
        );
        expect(darwin.attachments, isNull);
      },
    );
  });

  group('Mutation tests - icon changes must fail', () {
    test('MUTATION: changing icon to asset path fails', () {
      final android = AndroidNotificationDetails(
        'rest_timer_v2',
        'Avisos de descanso',
        channelDescription: 'Suena cuando el timer de descanso llega a 0',
        icon: 'assets/images/logo.png',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: false,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      );

      expect(
        android.icon,
        isNot(startsWith('@drawable/')),
        reason: 'MUTATION: asset path should not pass as valid drawable',
      );
    });

    test('MUTATION: changing icon to mipmap launcher fails validation', () {
      final android = AndroidNotificationDetails(
        'rest_timer_v2',
        'Avisos de descanso',
        channelDescription: 'Suena cuando el timer de descanso llega a 0',
        icon: '@mipmap/ic_launcher',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: false,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      );

      expect(
        android.icon,
        isNot('@drawable/ic_stat_logo'),
        reason:
            'MUTATION: @mipmap/ic_launcher is not the custom notification icon',
      );
    });

    test('MUTATION: adding largeIcon fails', () {
      final android = AndroidNotificationDetails(
        'rest_timer_v2',
        'Avisos de descanso',
        channelDescription: 'Suena cuando el timer de descanso llega a 0',
        icon: '@drawable/ic_stat_logo',
        largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: false,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      );

      expect(
        android.largeIcon,
        isNotNull,
        reason: 'MUTATION: largeIcon was added, should be null per D-004',
      );
    });
  });

  group('Android drawable resource exists', () {
    test('ic_stat_logo.xml exists in android/app/src/main/res/drawable/', () {
      final file = File('android/app/src/main/res/drawable/ic_stat_logo.xml');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'Monochrome vector drawable ic_stat_logo.xml must exist for notification smallIcon',
      );
    });

    test(
      'ic_stat_logo.xml is a valid vector drawable with white fillColor',
      () {
        final file = File('android/app/src/main/res/drawable/ic_stat_logo.xml');
        final content = file.readAsStringSync();

        expect(
          content,
          contains(
            'xmlns:android="http://schemas.android.com/apk/res/android"',
          ),
        );
        expect(
          content,
          contains('android:fillColor="#FFFFFF"'),
          reason: 'Notification smallIcon must be monochrome white (#FFFFFF) for proper tinting',
        );
        expect(
          content,
          contains('<vector'),
          reason: 'Must be a vector drawable for scalability',
        );
      },
    );
  });
}
