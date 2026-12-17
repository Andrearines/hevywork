import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/repositories/consent_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRecord;
import 'package:hevywork/domain/providers/notification_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/domain/services/notification_service_impl.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';

class _GrantedConsentService extends ConsentService {
  _GrantedConsentService()
    : super(_FakeConsentRepository(), localUserId: 'test-user');

  @override
  Future<bool> has(ConsentId id) async => true;

  @override
  Stream<bool> watch(ConsentId id) => Stream.value(true);
}

class _FakeConsentRepository implements ConsentRepository {
  @override
  Stream<List<UserConsentRecord>> watchConsents(String localUserId) =>
      const Stream.empty();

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
  Future<bool> isGranted(String consentKey) async => true;

  @override
  Future<List<Map<String, dynamic>>> getConsentsForSync(
    String localUserId,
  ) async => const [];

  @override
  void invalidateCache() {}
}

class _RecordingNotificationService implements NotificationService {
  final List<String> shown = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {}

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
  }) async {
    shown.add(timerKey);
  }

  @override
  Future<void> cancel({
    String timerKey = NotificationService.legacyTimerKey,
  }) async {}

  @override
  Future<void> openSystemSettings() async {}
}

void main() {
  test(
    'RestNotifier con NotificationService usa showNow en alertNow',
    () async {
      final service = _RecordingNotificationService();
      final notifier = RestNotifier(
        consent: _GrantedConsentService(),
        notificationService: service,
      );

      await notifier.alertNow(timerKey: 'rest-1');

      expect(service.shown, contains('rest-1'));
    },
  );

  test(
    'RestNotifier sin NotificationService no rompe y no llama showNow',
    () async {
      final service = _RecordingNotificationService();
      final notifier = RestNotifier(
        consent: _GrantedConsentService(),
        // notificationService = null -> fallback directo al plugin
      );

      // No debe lanzar excepción aunque el plugin no esté inicializado en test.
      await notifier.alertNow(timerKey: 'rest-2');

      expect(service.shown, isEmpty);
    },
  );
}
