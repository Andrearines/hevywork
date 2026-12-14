import 'package:flutter_local_notifications/flutter_local_notifications.dart';

typedef ApplyNotificationSettings = Future<void> Function({
  required bool restEnabled,
  required bool soundEnabled,
  required bool vibrationEnabled,
});

abstract class NotificationService {
  factory NotificationService({
    required ApplyNotificationSettings applySettings,
    required Future<void> Function() openSystemSettings,
  }) = _CallbackNotificationService;

  static const String restChannelId = 'rest_timer_v2';
  static const String restChannelName = 'Avisos de descanso';
  static const String restChannelDescription =
      'Suena cuando el timer de descanso llega a 0';
  static const String restSmallIcon = '@drawable/ic_stat_logo';
  static const String consentVersion = 'notificaciones-v1.0';
  static const String legacyTimerKey = 'legacy-workout';
  static const String defaultTitle = 'Descanso terminado';
  static const String defaultBody = 'Reanuda tu sesión';

  Future<void> initialize();

  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  });

  Future<bool> requestPermission();

  Future<bool> areNotificationsEnabled();

  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = legacyTimerKey,
    String title = defaultTitle,
    String body = defaultBody,
  });

  Future<void> showNow({
    String timerKey = legacyTimerKey,
    String title = defaultTitle,
    String body = defaultBody,
  });

  Future<void> cancel({String timerKey = legacyTimerKey});

  Future<void> openSystemSettings();
}

class _CallbackNotificationService implements NotificationService {
  _CallbackNotificationService({
    required ApplyNotificationSettings applySettings,
    required Future<void> Function() openSystemSettings,
  }) {
    _apply = applySettings;
    _openSystemSettings = openSystemSettings;
  }

  late final ApplyNotificationSettings _apply;
  late final Future<void> Function() _openSystemSettings;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) {
    return _apply(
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
  }) async {}

  @override
  Future<void> cancel({
    String timerKey = NotificationService.legacyTimerKey,
  }) async {}

  @override
  Future<void> openSystemSettings() => _openSystemSettings();
}

AndroidNotificationChannel buildRestNotificationChannel({
  required bool soundEnabled,
  required bool vibrationEnabled,
}) {
  return AndroidNotificationChannel(
    NotificationService.restChannelId,
    NotificationService.restChannelName,
    description: NotificationService.restChannelDescription,
    importance: Importance.high,
    playSound: soundEnabled,
    enableVibration: vibrationEnabled,
    audioAttributesUsage: AudioAttributesUsage.alarm,
  );
}

AndroidNotificationDetails buildRestAndroidNotificationDetails({
  required bool soundEnabled,
  required bool vibrationEnabled,
}) {
  return AndroidNotificationDetails(
    NotificationService.restChannelId,
    NotificationService.restChannelName,
    channelDescription: NotificationService.restChannelDescription,
    icon: NotificationService.restSmallIcon,
    importance: Importance.high,
    priority: Priority.high,
    playSound: soundEnabled,
    enableVibration: vibrationEnabled,
    audioAttributesUsage: AudioAttributesUsage.alarm,
  );
}

DarwinNotificationDetails buildRestDarwinNotificationDetails({
  required bool soundEnabled,
}) {
  return DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: false,
    presentSound: soundEnabled,
  );
}

NotificationDetails buildRestNotificationDetails({
  required bool soundEnabled,
  required bool vibrationEnabled,
}) {
  return NotificationDetails(
    android: buildRestAndroidNotificationDetails(
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
    ),
    iOS: buildRestDarwinNotificationDetails(soundEnabled: soundEnabled),
    macOS: buildRestDarwinNotificationDetails(soundEnabled: soundEnabled),
  );
}

int restNotificationIdFor(String timerKey) {
  if (timerKey == NotificationService.legacyTimerKey) return 1;
  var hash = 0x811c9dc5;
  for (final codeUnit in timerKey.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  final id = hash & 0x7fffffff;
  return id < 2 ? id + 2 : id;
}
