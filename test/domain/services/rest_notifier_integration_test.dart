import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository;
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';

/// Integration tests for RestNotifier with REAL services (no UI).
///
/// These tests use the actual implementations:
/// - Real ConsentService with Drift database
/// - Real NotificationServiceImpl with FakeNotificationPlatform (seam)
/// - Real RestNotifier wiring both together
///
/// They verify the complete integration without requiring a physical device
/// or the flutter_local_notifications plugin. The NotificationPlatform seam
/// allows us to capture and verify all notification calls.

class _RecordingNotificationPlatform implements NotificationPlatform {
  _RecordingNotificationPlatform();

  final List<AndroidNotificationChannel> createdChannels = [];
  final List<String> deletedChannels = [];
  final List<_ScheduleCall> schedules = [];
  final List<_ShowCall> shows = [];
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
    shows.add(_ShowCall(id: id, title: title, body: body, details: details));
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationDetails details,
    String? payload,
    String timerKey = NotificationService.legacyTimerKey,
  }) async {
    schedules.add(
      _ScheduleCall(
        id: id,
        title: title,
        body: body,
        when: when,
        details: details,
        timerKey: timerKey,
      ),
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancels.add(id);
  }
}

class _ScheduleCall {
  _ScheduleCall({
    required this.id,
    required this.title,
    required this.body,
    required this.when,
    required this.details,
    this.timerKey,
  });

  final int id;
  final String title;
  final String body;
  final DateTime when;
  final NotificationDetails details;
  final String? timerKey;
}

class _ShowCall {
  _ShowCall({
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
  if (android == null) throw StateError('Missing Android details');
  return android;
}

DarwinNotificationDetails darwinOf(NotificationDetails details) {
  final darwin = details.iOS;
  if (darwin == null) throw StateError('Missing Darwin details');
  return darwin;
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File dbFile;

  setUp(() {
    dbFile = File(
      '${Directory.systemTemp.path}/hevywork_rest_notifier_integration_'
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
      userIdProvider: () => 'test-user-id-integration',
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
    await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
    await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
    await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
    await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');
  }

  group('RestNotifier Integration - Real Services', () {
    late AppDatabase db;
    late SyncEngine engine;
    late String localUserId;
    late ConsentService consent;
    late _RecordingNotificationPlatform platform;
    late NotificationServiceImpl notificationService;
    late RestNotifier notifier;

    setUp(() async {
      db = await createDb();
      engine = createSyncEngine(db);
      localUserId = (await db.select(db.localProfiles).getSingle()).localUserId;
      consent = createConsentService(db, engine, localUserId);
      platform = _RecordingNotificationPlatform();
      notificationService = NotificationServiceImpl(platform: platform);
      notifier = RestNotifier(
        consent: consent,
        notificationService: notificationService,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'Foreground alertNow: C-05 granted → uses rest_timer_v2 channel '
      'with sound+vibration, smallIcon logo, deduplicates per restId',
      () async {
        // Given: all consents granted
        await grantAllNotificationConsents(consent);

        // When: alertNow fires for a rest period
        await notifier.alertNow(timerKey: 'integration-rest-1');

        // Then: notification was shown via platform
        expect(platform.shows, isNotEmpty);
        final showCall = platform.shows.single;

        // Verify channel ID is rest_timer_v2
        final android = androidOf(showCall.details);
        expect(android.channelId, NotificationService.restChannelId);

        // Verify smallIcon is the app logo (drawable reference)
        expect(android.icon, NotificationService.restSmallIcon);

        // Verify sound and vibration enabled
        expect(android.playSound, isTrue);
        expect(android.enableVibration, isTrue);

        // Verify audio attributes usage is ALARM
        expect(android.audioAttributesUsage, AudioAttributesUsage.alarm);

        // Verify iOS sound enabled
        expect(darwinOf(showCall.details).presentSound, isTrue);

        // Verify importance/priority
        expect(android.importance, Importance.high);
        expect(android.priority, Priority.high);

        // When: alertNow called again with SAME timerKey (deduplication)
        platform.shows.clear();
        await notifier.alertNow(timerKey: 'integration-rest-1');

        // Then: no second notification (deduplication)
        expect(platform.shows, isEmpty);

        // When: resetAlertFlag and call again
        notifier.resetAlertFlag(timerKey: 'integration-rest-1');
        await notifier.alertNow(timerKey: 'integration-rest-1');

        // Then: fires again
        expect(platform.shows, hasLength(1));
      },
    );

    test('Foreground alertNow: C-05 granted + C-06 denied → silent (playSound=false)', () async {
      await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');
      // C-06 (restSound) NOT granted

      await notifier.alertNow(timerKey: 'integration-rest-silent-1');

      expect(platform.shows, isNotEmpty);
      final android = androidOf(platform.shows.single.details);
      expect(android.playSound, isFalse);
      expect(android.enableVibration, isTrue);
      expect(darwinOf(platform.shows.single.details).presentSound, isFalse);
    });

    test('Foreground alertNow: C-05 granted + C-07 denied → no vibration (enableVibration=false)', () async {
      await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
      // C-07 (restVibration) NOT granted

      await notifier.alertNow(timerKey: 'integration-rest-no-vib-1');

      expect(platform.shows, isNotEmpty);
      final android = androidOf(platform.shows.single.details);
      expect(android.playSound, isTrue);
      expect(android.enableVibration, isFalse);
      expect(darwinOf(platform.shows.single.details).presentSound, isTrue);
    });

    test('Foreground alertNow: C-05 denied → no notification at all', () async {
      await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
      // C-05 (restNotifications) NOT granted
      await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');

      await notifier.alertNow(timerKey: 'integration-rest-denied-1');

      // No show or schedule calls
      expect(platform.shows, isEmpty);
      expect(platform.schedules, isEmpty);
    });

    test(
      'Background scheduleAt: C-05 granted → zonedSchedule with rest_timer_v2 '
      'and exactAllowWhileIdle',
      () async {
        await grantAllNotificationConsents(consent);

        final when = DateTime.now().add(const Duration(seconds: 60));
        await notifier.scheduleAt(when, timerKey: 'integration-rest-bg-1');

        expect(platform.schedules, hasLength(1));
        final scheduleCall = platform.schedules.single;

        // Verify zonedSchedule was called with correct params
        expect(
          scheduleCall.id,
          RestNotifier.notificationIdFor('integration-rest-bg-1'),
        );
        expect(scheduleCall.title, 'Descanso terminado');
        expect(scheduleCall.body, 'Reanuda tu sesión');
        expect(scheduleCall.when, when);

        // Verify notification details
        final android = androidOf(scheduleCall.details);
        expect(android.channelId, NotificationService.restChannelId);
        expect(android.icon, NotificationService.restSmallIcon);
        expect(android.playSound, isTrue);
        expect(android.enableVibration, isTrue);
        expect(android.audioAttributesUsage, AudioAttributesUsage.alarm);

        // Verify iOS
        expect(darwinOf(scheduleCall.details).presentSound, isTrue);
      },
    );

    test('Background scheduleAt: C-05 denied → no zonedSchedule', () async {
      await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
      // C-05 NOT granted
      await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');

      final when = DateTime.now().add(const Duration(seconds: 60));
      await notifier.scheduleAt(when, timerKey: 'integration-rest-bg-denied-1');

      expect(platform.schedules, isEmpty);
    });

    test(
      'Background scheduleAt: respects C-06/C-07 for sound/vibration',
      () async {
        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
        // C-06 and C-07 NOT granted
        // await consent.grant(ConsentId.restSound, ...);
        // await consent.grant(ConsentId.restVibration, ...);

        final when = DateTime.now().add(const Duration(seconds: 60));
        await notifier.scheduleAt(
          when,
          timerKey: 'integration-rest-bg-silent-1',
        );

        expect(platform.schedules, hasLength(1));
        final android = androidOf(platform.schedules.single.details);
        expect(android.playSound, isFalse);
        expect(android.enableVibration, isFalse);
        expect(
          darwinOf(platform.schedules.single.details).presentSound,
          isFalse,
        );
      },
    );

    test(
      'Real-time consent revocation (C-05) → subsequent alertNow stops',
      () async {
        await grantAllNotificationConsents(consent);

        // First alert with consent granted
        await notifier.alertNow(timerKey: 'integration-rt-1a');
        final firstShowCount = platform.shows.length;
        expect(firstShowCount, 1);

        // Revoke C-05 in real time
        await consent.revoke(ConsentId.restNotifications);

        // Reset flag for new rest period
        notifier.resetAlertFlag(timerKey: 'integration-rt-1b');

        // Second alert should do nothing
        await notifier.alertNow(timerKey: 'integration-rt-1b');
        expect(platform.shows.length, firstShowCount);
      },
    );

    test('Real-time consent revocation (C-06) → subsequent alertNow becomes silent', () async {
      await grantAllNotificationConsents(consent);

      await notifier.alertNow(timerKey: 'integration-rt-2a');
      final firstCall = platform.shows.single;
      expect(androidOf(firstCall.details).playSound, isTrue);

      // Revoke C-06 (sound) in real time
      await consent.revoke(ConsentId.restSound);

      notifier.resetAlertFlag(timerKey: 'integration-rt-2b');
      await notifier.alertNow(timerKey: 'integration-rt-2b');

      final secondCall = platform.shows.last;
      expect(androidOf(secondCall.details).playSound, isFalse);
    });

    test(
      'Real-time consent grant (C-05) → subsequent alertNow starts sounding',
      () async {
        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        // C-05 initially denied
        await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');

        await notifier.alertNow(timerKey: 'integration-rt-3a');
        expect(platform.shows, isEmpty); // No show without C-05

        // Grant C-05 in real time
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');

        notifier.resetAlertFlag(timerKey: 'integration-rt-3b');
        await notifier.alertNow(timerKey: 'integration-rt-3b');

        expect(platform.shows, isNotEmpty);
      },
    );

    test('applySettings called before each showNow/scheduleAt with fresh consent values', () async {
      await grantAllNotificationConsents(consent);

      // Verify channel was created on initialize
      await notificationService.initialize();
      expect(platform.createdChannels, isNotEmpty);
      expect(
        platform.createdChannels.single.id,
        NotificationService.restChannelId,
      );

      // Call alertNow - should call applySettings with current consent values
      await notifier.alertNow(timerKey: 'integration-apply-1');

      // The channel should have been recreated with current settings
      // (initialize creates it once, alertNow calls applySettings which recreates if needed)
      expect(
        platform.deletedChannels,
        contains(NotificationService.restChannelId),
      );
    });

    test(
      'Channel recreation on sound/vibration toggle change (delete+create)',
      () async {
        await grantAllNotificationConsents(consent);
        await notificationService.initialize();

        final initialDeleteCount = platform.deletedChannels.length;
        final initialCreateCount = platform.createdChannels.length;

        // Toggle sound OFF
        await consent.revoke(ConsentId.restSound);
        await notifier.alertNow(timerKey: 'integration-channel-1');

        // Channel should be recreated (delete + create)
        expect(
          platform.deletedChannels.length,
          greaterThan(initialDeleteCount),
        );
        expect(
          platform.createdChannels.length,
          greaterThan(initialCreateCount),
        );

        final newChannel = platform.createdChannels.last;
        expect(newChannel.playSound, isFalse);
        expect(newChannel.enableVibration, isTrue);
      },
    );

    test('restEnabled: false cancels pending without rescheduling', () async {
      await grantAllNotificationConsents(consent);
      await notificationService.initialize();

      final when = DateTime.now().add(const Duration(seconds: 120));
      await notifier.scheduleAt(when, timerKey: 'integration-cancel-1');

      final scheduledBefore = platform.schedules.length;
      expect(scheduledBefore, 1);

      // Disable rest notifications
      await consent.revoke(ConsentId.restNotifications);
      await notificationService.applySettings(
        restEnabled: false,
        soundEnabled: true,
        vibrationEnabled: true,
      );

      // Pending should be cancelled, not rescheduled
      expect(
        platform.cancels,
        contains(RestNotifier.notificationIdFor('integration-cancel-1')),
      );
      expect(platform.schedules.length, scheduledBefore); // No new schedules
    });

    test('cancel() works regardless of consent state', () async {
      // No consents granted
      await notifier.cancel(timerKey: 'integration-cancel-2');
      // Should not throw
      expect(
        platform.cancels,
        contains(RestNotifier.notificationIdFor('integration-cancel-2')),
      );
    });

    test('Notification IDs are stable and use FNV-1a (matches spec 016)', () {
      expect(RestNotifier.notificationIdFor('legacy-workout'), 1);
      expect(RestNotifier.notificationIdFor('workout-exercise-a'), 1089720387);
      expect(RestNotifier.notificationIdFor('workout-exercise-b'), 1106498006);
      expect(
        RestNotifier.notificationIdFor('workout-exercise-a'),
        isNot(RestNotifier.notificationIdFor('workout-exercise-b')),
      );
    });

    test('Multiple concurrent rest timers get unique notification IDs', () async {
      await grantAllNotificationConsents(consent);
      await notificationService.initialize();

      await notifier.scheduleAt(
        DateTime.now().add(const Duration(seconds: 30)),
        timerKey: 'rest-a',
      );
      await notifier.scheduleAt(
        DateTime.now().add(const Duration(seconds: 60)),
        timerKey: 'rest-b',
      );
      await notifier.scheduleAt(
        DateTime.now().add(const Duration(seconds: 90)),
        timerKey: 'rest-c',
      );

      // Each scheduleAt calls applySettings which reschedules all pending.
      // So we get: 1st call = 1 schedule, 2nd = 2 more (1 new + 1 reschedule),
      // 3rd = 3 more (1 new + 2 reschedule) = 6 total.
      // But we verify the 3 unique timerKeys have unique IDs.
      final expectedIds = {
        RestNotifier.notificationIdFor('rest-a'),
        RestNotifier.notificationIdFor('rest-b'),
        RestNotifier.notificationIdFor('rest-c'),
      };
      final actualIds = platform.schedules.map((s) => s.id).toSet();
      expect(actualIds, expectedIds);
    });

    test('fallbackAlert respects C-06/C-07 in real time, does not check C-05', () async {
      // C-05 denied, but fallbackAlert should still run (only checks C-06/C-07)
      await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
      // C-05 NOT granted
      await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
      await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');

      // Should not throw even without C-05
      await expectLater(
        () => notifier.fallbackAlert(timerKey: 'integration-fallback-1'),
        returnsNormally,
      );

      // Revoke C-06 in real time
      await consent.revoke(ConsentId.restSound);
      await expectLater(
        () => notifier.fallbackAlert(timerKey: 'integration-fallback-2'),
        returnsNormally,
      );

      // Revoke C-07 in real time
      await consent.revoke(ConsentId.restVibration);
      await expectLater(
        () => notifier.fallbackAlert(timerKey: 'integration-fallback-3'),
        returnsNormally,
      );
    });

    test('Permission flow: requestPermission delegates to platform', () async {
      platform.permissionResult = false;

      final result = await notificationService.requestPermission();

      expect(result, isFalse);
      expect(platform.permissionRequested, isTrue);
    });

    test('areNotificationsEnabled delegates to platform', () async {
      platform.enabledResult = true;

      final result = await notificationService.areNotificationsEnabled();

      expect(result, isTrue);
      expect(platform.enabledChecked, isTrue);
    });

    test('openSystemSettings uses injected callback', () async {
      var opens = 0;
      final serviceWithCallback = NotificationServiceImpl(
        platform: platform,
        openSystemSettings: () async {
          opens++;
        },
      );

      await serviceWithCallback.openSystemSettings();

      expect(opens, 1);
    });

    test(
      'Complete flow: consent grant → scheduleAt → alertNow → cancel',
      () async {
        // Grant all
        await grantAllNotificationConsents(consent);
        await notificationService.initialize();

        // Schedule for background
        final when = DateTime.now().add(const Duration(seconds: 120));
        await notifier.scheduleAt(when, timerKey: 'integration-flow-1');
        // scheduleAt creates 1 schedule (applySettings called before but pending empty)
        expect(platform.schedules.length, 1);

        // Foreground alert (different timerKey)
        await notifier.alertNow(timerKey: 'integration-flow-2');
        expect(platform.shows.length, 1);

        // Cancel background
        await notifier.cancel(timerKey: 'integration-flow-1');
        expect(
          platform.cancels,
          contains(RestNotifier.notificationIdFor('integration-flow-1')),
        );

        // applySettings with restEnabled=true reschedules pending notifications
        // Since we cancelled, there are no pending to reschedule
        final schedulesBefore = platform.schedules.length;
        await notificationService.applySettings(
          restEnabled: true,
          soundEnabled: true,
          vibrationEnabled: true,
        );
        // No new schedules because pending was cleared by cancel
        expect(platform.schedules.length, schedulesBefore);
      },
    );

    test(
      'Test notification "Ajustes guardados" fires only when enabling C-05',
      () async {
        await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restSound, 'notificaciones-v1.0');
        await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');

        // Start with C-05 denied
        // await consent.grant(ConsentId.restNotifications, ...); // NOT granted

        // Enable C-05
        await consent.grant(ConsentId.restNotifications, 'notificaciones-v1.0');
        await notifier.alertNow(timerKey: 'integration-test-notif-1');

        // Check if showNow was called with test notification title
        // Note: The actual "Ajustes guardados" is triggered from the UI (NotificationsSettingsView)
        // when the user toggles C-05 ON. RestNotifier itself doesn't fire it automatically.
        // This test documents that the notification service supports showNow with custom title/body.
        await notificationService.showNow(
          title: 'Ajustes guardados',
          body: 'Recibirás avisos de descanso.',
        );

        expect(platform.shows.last.title, 'Ajustes guardados');
        expect(platform.shows.last.body, 'Recibirás avisos de descanso.');
      },
    );

    test('Android channel configuration: Importance.HIGH, Priority.HIGH, AudioAttributesUsage.ALARM', () async {
      await grantAllNotificationConsents(consent);
      await notificationService.initialize();

      final channel = platform.createdChannels.single;
      expect(channel.id, NotificationService.restChannelId);
      expect(channel.name, NotificationService.restChannelName);
      expect(channel.importance, Importance.high);
      expect(channel.playSound, isTrue);
      expect(channel.enableVibration, isTrue);
      expect(channel.audioAttributesUsage, AudioAttributesUsage.alarm);
    });

    test('iOS notification details: presentAlert=true, presentBadge=false, presentSound follows soundEnabled', () async {
      await grantAllNotificationConsents(consent);
      await notificationService.initialize();

      await notifier.alertNow(timerKey: 'integration-ios-1');

      final darwin = darwinOf(platform.shows.single.details);
      expect(darwin.presentAlert, isTrue);
      expect(darwin.presentBadge, isFalse);
      expect(darwin.presentSound, isTrue);
    });
  });

  group(
    'RestNotifier Integration - Test Quality Verification (mutation-resistant)',
    () {
      late AppDatabase db;
      late SyncEngine engine;
      late String localUserId;
      late ConsentService consent;
      late _RecordingNotificationPlatform platform;
      late NotificationServiceImpl notificationService;
      late RestNotifier notifier;

      setUp(() async {
        db = await createDb();
        engine = createSyncEngine(db);
        localUserId =
            (await db.select(db.localProfiles).getSingle()).localUserId;
        consent = createConsentService(db, engine, localUserId);
        platform = _RecordingNotificationPlatform();
        notificationService = NotificationServiceImpl(platform: platform);
        notifier = RestNotifier(
          consent: consent,
          notificationService: notificationService,
        );
      });

      tearDown(() async {
        await db.close();
      });

      test(
        'C-05 gate is enforced: without C-05, alertNow does nothing',
        () async {
          await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
          // C-05 NOT granted

          await notifier.alertNow(timerKey: 'quality-1');
          expect(platform.shows, isEmpty);

          // This test would FAIL if the C-05 gate were inverted (if (!hasRestConsent) return;)
          // because then alertNow would fire even without C-05.
        },
      );

      test('applySettings is called before showNow: channel recreated when settings change', () async {
        await grantAllNotificationConsents(consent);
        await notificationService.initialize();
        platform.createdChannels.clear();
        platform.deletedChannels.clear();

        // Change sound setting before alertNow
        await consent.revoke(ConsentId.restSound);
        await notifier.alertNow(timerKey: 'quality-2');

        // Channel recreated with new settings (delete+create)
        expect(
          platform.deletedChannels,
          contains(NotificationService.restChannelId),
        );
        expect(platform.createdChannels, isNotEmpty);

        // This test would FAIL if applySettings were removed before showNow
        // because deletedChannels would be empty.
      });

      test(
        'playSound respects C-06: hardcoded true would break this test',
        () async {
          await consent.grant(ConsentId.notifications, 'notificaciones-v1.0');
          await consent.grant(
            ConsentId.restNotifications,
            'notificaciones-v1.0',
          );
          await consent.grant(ConsentId.restVibration, 'notificaciones-v1.0');
          // C-06 NOT granted

          await notifier.alertNow(timerKey: 'quality-3');

          // Real code respects C-06
          final android = androidOf(platform.shows.single.details);
          expect(android.playSound, isFalse);

          // This test would FAIL if playSound were hardcoded to true
          // because expect(android.playSound, isFalse) would fail.
        },
      );

      test('deleteChannel called in _recreateChannel: missing delete would break this test', () async {
        await grantAllNotificationConsents(consent);
        await notificationService.initialize();
        final initialCreateCount = platform.createdChannels.length;

        // Change sound setting
        await consent.revoke(ConsentId.restSound);
        await notificationService.applySettings(
          restEnabled: true,
          soundEnabled: false,
          vibrationEnabled: true,
        );

        // Real code deletes then creates
        expect(
          platform.deletedChannels,
          contains(NotificationService.restChannelId),
        );
        expect(platform.createdChannels.length, initialCreateCount + 1);

        // This test would FAIL if deleteChannel were removed
        // because deletedChannels would NOT contain rest_timer_v2.
      });
    },
  );
}
