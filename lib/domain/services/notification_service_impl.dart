import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

abstract class NotificationPlatform {
  Future<void> initialize(InitializationSettings settings);

  Future<void> createChannel(AndroidNotificationChannel channel);

  Future<void> deleteChannel(String channelId);

  Future<bool> requestPermission();

  Future<bool> areNotificationsEnabled();

  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationDetails details,
  });

  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationDetails details,
  });

  Future<void> cancel(int id);
}

class FlutterLocalNotificationPlatform implements NotificationPlatform {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _timezonesReady = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize(InitializationSettings settings) async {
    _ensureTimezones();
    await _plugin.initialize(settings: settings);
  }

  @override
  Future<void> createChannel(AndroidNotificationChannel channel) async {
    await _android?.createNotificationChannel(channel);
  }

  @override
  Future<void> deleteChannel(String channelId) async {
    await _android?.deleteNotificationChannel(channelId: channelId);
  }

  @override
  Future<bool> requestPermission() async {
    final android = _android;
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return true;
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    return await _android?.areNotificationsEnabled() ?? true;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required NotificationDetails details,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationDetails details,
  }) async {
    _ensureTimezones();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(when, tz.UTC),
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id: id);
  }

  void _ensureTimezones() {
    if (_timezonesReady) return;
    tz_data.initializeTimeZones();
    _timezonesReady = true;
  }
}

class _PendingNotification {
  const _PendingNotification({
    required this.id,
    required this.timerKey,
    required this.title,
    required this.body,
    required this.when,
  });

  final int id;
  final String timerKey;
  final String title;
  final String body;
  final DateTime when;
}

class NotificationServiceImpl implements NotificationService {
  NotificationServiceImpl({
    required NotificationPlatform platform,
    Future<void> Function()? openSystemSettings,
  }) {
    _platform = platform;
    _openSystemSettings = openSystemSettings ?? _defaultOpenSystemSettings;
  }

  late final NotificationPlatform _platform;
  late final Future<void> Function() _openSystemSettings;
  final Map<int, _PendingNotification> _pending = {};

  bool _ready = false;
  bool _channelCreated = false;
  bool _channelSound = true;
  bool _channelVibration = true;
  bool _restEnabled = true;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;

  @override
  Future<void> initialize() async {
    if (_ready) return;
    await _platform.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: false,
          requestSoundPermission: true,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: false,
          requestSoundPermission: true,
        ),
        linux: LinuxInitializationSettings(defaultActionName: 'Reanudar'),
      ),
    );
    await _recreateChannel();
    _ready = true;
  }

  @override
  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {
    final channelChanged =
        !_channelCreated ||
        soundEnabled != _channelSound ||
        vibrationEnabled != _channelVibration;
    _restEnabled = restEnabled;
    _soundEnabled = soundEnabled;
    _vibrationEnabled = vibrationEnabled;
    if (channelChanged) {
      await _recreateChannel();
    }
    await _reschedulePending();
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
    await initialize();
    final id = restNotificationIdFor(timerKey);
    _pending[id] = _PendingNotification(
      id: id,
      timerKey: timerKey,
      title: title,
      body: body,
      when: when,
    );
    await _platform.zonedSchedule(
      id: id,
      title: title,
      body: body,
      when: when,
      details: _details(),
    );
  }

  @override
  Future<void> showNow({
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {
    await initialize();
    await _platform.show(
      id: restNotificationIdFor(timerKey),
      title: title,
      body: body,
      details: _details(),
    );
  }

  @override
  Future<void> cancel({
    String timerKey = NotificationService.legacyTimerKey,
  }) async {
    final id = restNotificationIdFor(timerKey);
    _pending.remove(id);
    await _platform.cancel(id);
  }

  @override
  Future<void> openSystemSettings() => _openSystemSettings();

  NotificationDetails _details() => buildRestNotificationDetails(
    soundEnabled: _soundEnabled,
    vibrationEnabled: _vibrationEnabled,
  );

  Future<void> _recreateChannel() async {
    await _platform.deleteChannel(NotificationService.restChannelId);
    await _platform.createChannel(
      buildRestNotificationChannel(
        soundEnabled: _soundEnabled,
        vibrationEnabled: _vibrationEnabled,
      ),
    );
    _channelCreated = true;
    _channelSound = _soundEnabled;
    _channelVibration = _vibrationEnabled;
  }

  Future<void> _reschedulePending() async {
    if (_pending.isEmpty) return;
    final pending = _pending.values.toList();
    for (final notification in pending) {
      await _platform.cancel(notification.id);
    }
    _pending.clear();
    if (!_restEnabled) return;
    for (final notification in pending) {
      _pending[notification.id] = notification;
      await _platform.zonedSchedule(
        id: notification.id,
        title: notification.title,
        body: notification.body,
        when: notification.when,
        details: _details(),
      );
    }
  }

  static Future<void> _defaultOpenSystemSettings() async {
    try {
      await const MethodChannel('flutter.baseflow.com/app_settings')
          .invokeMethod('openAppSettings');
    } catch (_) {}
  }
}
