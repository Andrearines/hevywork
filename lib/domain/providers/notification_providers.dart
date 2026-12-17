import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';

final notificationPlatformProvider = Provider<NotificationPlatform>((ref) {
  return FlutterLocalNotificationPlatform();
});

final notificationServiceImplProvider = Provider<NotificationServiceImpl>((
  ref,
) {
  return NotificationServiceImpl(
    platform: ref.watch(notificationPlatformProvider),
  );
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return ref.watch(notificationServiceImplProvider);
});
