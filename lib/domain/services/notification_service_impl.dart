import 'dart:async';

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
    String? payload,
  });

  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationDetails details,
    String? payload,
  });

  Future<void> cancel(int id);
}

/// Contrato opcional para plataformas que exponen las respuestas del plugin
/// `onDidReceiveNotificationResponse` (D-NOTIF-21). Se mantiene separado de
/// [NotificationPlatform] para no romper los fakes que usan `implements`.
abstract class NotificationResponseSource {
  Stream<NotificationResponse> get notificationResponses;
}

class FlutterLocalNotificationPlatform
    implements NotificationPlatform, NotificationResponseSource {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<NotificationResponse> _notificationResponses =
      StreamController<NotificationResponse>.broadcast();
  bool _timezonesReady = false;

  @override
  Stream<NotificationResponse> get notificationResponses =>
      _notificationResponses.stream;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static tz.TZDateTime scheduledDateFor(DateTime when) =>
      tz.TZDateTime.fromMillisecondsSinceEpoch(
        tz.UTC,
        when.millisecondsSinceEpoch,
      );

  @override
  Future<void> initialize(InitializationSettings settings) async {
    _ensureTimezones();
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _notificationResponses.add,
    );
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
      final granted = await android.requestNotificationsPermission() ?? false;
      try {
        await android.requestExactAlarmsPermission();
      } catch (_) {}
      return granted;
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
    String? payload,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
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
    String? payload,
  }) async {
    _ensureTimezones();
    final scheduledDate = scheduledDateFor(when);
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        payload: payload,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } on PlatformException catch (error) {
      if (error.code != 'exact_alarms_not_permitted') rethrow;
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        payload: payload,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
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

  /// Eventos de respuesta a notificaciones (tap del usuario) expuestos
  /// por el plugin real a través del seam (D-NOTIF-21).
  Stream<NotificationResponse> get notificationResponses =>
      _platform is NotificationResponseSource
      ? (_platform as NotificationResponseSource).notificationResponses
      : const Stream<NotificationResponse>.empty();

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
    await initialize();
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
  Future<bool> requestPermission() async {
    await initialize();
    return _platform.requestPermission();
  }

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
      payload: timerKey,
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
      payload: timerKey,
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
        payload: notification.timerKey,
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
