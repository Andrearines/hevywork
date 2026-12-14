import 'dart:developer' as developer;

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

abstract class RestNotificationService {
  static const String legacyKey = 'legacy-workout';

  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = legacyKey,
    String title = 'Descanso terminado',
    String body = 'Reanuda tu sesión',
  });

  Future<void> cancel({String timerKey = legacyKey});

  Future<void> alertNow({String timerKey = legacyKey});

  void resetAlertFlag({String timerKey = legacyKey});
}

/// Avisos del temporizador de descanso (RF-7 de la 002).
///
/// - En primer plano: sonido + vibración con el SDK de Flutter.
/// - En background: notificación local programada en el instante exacto
///   (`zonedSchedule`), aprobada en la spec 002 (§2 de la constitución).
///
/// Todos los fallos (plataforma sin soporte, permisos denegados) se tragan:
/// el descanso y la sesión nunca pueden romperse por un aviso.
///
/// Gates de consentimiento (C-05 avisos, C-06 sonido, C-07 vibración):
/// - foreground `alertNow`: si no C-05 → no suena; si C-05 → canal rest_timer_v2;
///   si C-06 → playSound, si no → silent; si C-07 → vibración
/// - background `scheduleAt`: zonedSchedule solo si C-05
/// - Consentimientos checked en tiempo real (watch/has fresco)
class RestNotifier implements RestNotificationService {
  final ConsentService _consent;
  final NotificationService? _notificationService;
  final Set<String> _alertDismissed = {};

  static const String _restTimerChannelId = 'rest_timer_v2';

  static int notificationIdFor(String timerKey) {
    if (timerKey == RestNotificationService.legacyKey) return 1;
    var hash = 0x811c9dc5;
    for (final codeUnit in timerKey.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final id = hash & 0x7fffffff;
    return id < 2 ? id + 2 : id;
  }

  RestNotifier({
    required this._consent,
    this._notificationService,
  });

  /// Programa la notificación local para el instante [when].
  /// Solo programa si C-05 (restNotifications) está concedido.
  /// Consentimientos checked en tiempo real (has fresco, no cache).
  @override
  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = RestNotificationService.legacyKey,
    String title = 'Descanso terminado',
    String body = 'Reanuda tu sesión',
  }) async {
    final hasRestConsent = await _consent.has(ConsentId.restNotifications);
    if (!hasRestConsent) return;

    final soundEnabled = await _consent.has(ConsentId.restSound);
    final vibrationEnabled = await _consent.has(ConsentId.restVibration);

    if (_notificationService != null) {
      await _notificationService.applySettings(
        restEnabled: true,
        soundEnabled: soundEnabled,
        vibrationEnabled: vibrationEnabled,
      );
      await _notificationService.scheduleAt(
        when,
        timerKey: timerKey,
        title: title,
        body: body,
      );
      return;
    }

    // Fallback directo al plugin (sin NotificationService)
    try {
      tz_data.initializeTimeZones();

      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _restTimerChannelId,
          'Descanso',
          channelDescription: 'Aviso del temporizador de descanso',
          importance: Importance.high,
          priority: Priority.high,
          playSound: soundEnabled,
          enableVibration: vibrationEnabled,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: soundEnabled,
        ),
      );
      await FlutterLocalNotificationsPlugin().zonedSchedule(
        id: notificationIdFor(timerKey),
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(when, tz.UTC),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      // Sin soporte o sin permisos: el aviso en primer plano cubre el caso.
    }
  }

  /// Elimina la notificación programada pendiente.
  @override
  Future<void> cancel({
    String timerKey = RestNotificationService.legacyKey,
  }) async {
    if (_notificationService != null) {
      await _notificationService.cancel(timerKey: timerKey);
      return;
    }
    try {
      await FlutterLocalNotificationsPlugin().cancel(
        id: notificationIdFor(timerKey),
      );
    } catch (_) {}
  }

  /// Aviso en primer plano: sonido + vibración si el dispositivo lo soporta.
  /// Respeta consentimientos C-05 (aviso), C-06 (sonido), C-07 (vibración).
  /// Intenta SystemSound + vibración; si falla, fallback a notificación local
  /// con canal rest_timer_v2 (vía NotificationService o plugin directo).
  /// Consentimientos checked en tiempo real (has fresco, no cache).
  @override
  Future<void> alertNow({
    String timerKey = RestNotificationService.legacyKey,
  }) async {
    final hasRestConsent = await _consent.has(ConsentId.restNotifications);
    if (!hasRestConsent) return;

    // Evitar duplicados: solo un aviso por descanso
    if (_alertDismissed.contains(timerKey)) return;
    _alertDismissed.add(timerKey);

    final soundEnabled = await _consent.has(ConsentId.restSound);
    final vibrationEnabled = await _consent.has(ConsentId.restVibration);

    // Primero intenta SystemSound + HapticFeedback
    try {
      if (soundEnabled) {
        await SystemSound.play(SystemSoundType.alert);
      }
      if (vibrationEnabled) {
        await HapticFeedback.vibrate();
      }
      return;
    } catch (_) {
      // Fallback: notificación local con canal rest_timer_v2
    }

    // Fallback usando NotificationService si está inyectado, o plugin directo
    if (_notificationService != null) {
      try {
        await _notificationService.applySettings(
          restEnabled: true,
          soundEnabled: soundEnabled,
          vibrationEnabled: vibrationEnabled,
        );
        await _notificationService.showNow(
          timerKey: timerKey,
          title: 'Descanso terminado',
          body: 'Reanuda tu sesión',
        );
        return;
      } catch (_) {
        // Silenciar si falla: el descanso y la sesión nunca rompen.
      }
    }

    // Fallback directo al plugin
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _restTimerChannelId,
          'Descanso',
          channelDescription: 'Aviso del temporizador de descanso',
          importance: Importance.high,
          priority: Priority.high,
          playSound: soundEnabled,
          enableVibration: vibrationEnabled,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: false,
          presentBadge: false,
          presentSound: soundEnabled,
        ),
      );
      await FlutterLocalNotificationsPlugin().show(
        id: notificationIdFor(timerKey),
        title: 'Descanso terminado',
        body: 'Reanuda tu sesión',
        notificationDetails: details,
      );
    } catch (_) {
      // Silenciar si nada funciona: el descanso y la sesión nunca rompen.
    }
  }

  /// Restablece la bandera de aviso para un nuevo descanso.
  @override
  void resetAlertFlag({String timerKey = RestNotificationService.legacyKey}) {
    _alertDismissed.remove(timerKey);
  }

  /// Fallback alert using system sound + haptic feedback.
  ///
  /// Used when flutter_local_notifications plugin is unavailable,
  /// permissions are denied, or on platforms without notification support (Linux, etc.).
  /// Never throws — errors are caught and logged at debug level.
  ///
  /// Respects C-06 (sound) and C-07 (vibration) consent gates in real time.
  /// Does NOT check C-05 (restNotifications) — caller must ensure it's granted.
  Future<void> fallbackAlert({
    String timerKey = RestNotificationService.legacyKey,
  }) async {
    final soundEnabled = await _consent.has(ConsentId.restSound);
    final vibrationEnabled = await _consent.has(ConsentId.restVibration);

    try {
      if (soundEnabled) {
        await SystemSound.play(SystemSoundType.alert);
      }
      if (vibrationEnabled) {
        await HapticFeedback.heavyImpact();
      }
      developer.log('Fallback alert used', name: 'RestNotifier');
    } catch (_) {
      // Silenciar: el descanso y la sesión nunca rompen por un aviso.
      developer.log('Fallback alert failed', name: 'RestNotifier', level: 900);
    }
  }
}
