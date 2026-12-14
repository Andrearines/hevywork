import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/services/privacy_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final privacyServiceProvider = Provider<PrivacyService>((ref) {
  final consentService = ref.watch(consentServiceProvider);
  final db = ref.watch(appDatabaseProvider);
  final syncEngine = ref.watch(syncEngineProvider);

  return PrivacyService(
    consentService: consentService,
    markHealthDataForSuppression: () =>
        markHealthDataForSuppression(db, syncEngine),
    sendInformationalPush: _sendInformationalPush,
    deleteAccountRemote: _deleteAccountRemote,
  );
});

Future<void> markHealthDataForSuppression(
  AppDatabase db,
  SyncEngine syncEngine,
) async {
  final metrics = await db.select(db.bodyMetrics).get();
  for (final metric in metrics) {
    await syncEngine.enqueueLocalMutation(
      'delete',
      'body_metrics',
      <String, dynamic>{'date': metric.date.toIso8601String()},
    );
  }
  final photos = await db.select(db.progressPhotos).get();
  for (final photo in photos) {
    await syncEngine.enqueueLocalMutation(
      'delete',
      'progress_photos',
      <String, dynamic>{'id': photo.id, 'path': photo.storagePath},
    );
  }
}

Future<void> _sendInformationalPush(String title, String body) async {
  try {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'privacy_notices',
        'Privacidad',
        channelDescription: 'Avisos sobre tus consentimientos y datos',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: false,
      ),
    );
    await FlutterLocalNotificationsPlugin().show(
      id: 9001,
      title: title,
      body: body,
      notificationDetails: details,
    );
  } catch (_) {}
}

Future<void> _deleteAccountRemote() async {
  await Supabase.instance.client.functions.invoke('delete_account_and_data');
}
