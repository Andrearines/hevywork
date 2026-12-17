import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/repositories/consent_repository.dart'
    show ConsentRepository;
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRecord;
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';

/// Minimal fake ConsentService for legacy tests.
class _FakeConsentService extends ConsentService {
  _FakeConsentService()
      : super(
          _FakeConsentRepository(),
          localUserId: 'test-user',
        );

  @override
  Future<bool> has(ConsentId id) async => true;

  @override
  Future<void> grant(ConsentId id, String version) async {}

  @override
  Future<void> revoke(ConsentId id) async {}
}

class _FakeConsentRepository implements ConsentRepository {
  @override
  Future<bool> isGranted(String consentKey) async => true;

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
  Stream<List<UserConsentRecord>> watchConsents(String localUserId) =>
      const Stream.empty();

  @override
  Future<List<Map<String, dynamic>>> getConsentsForSync(
          String localUserId) async =>
      [];

  @override
  void invalidateCache() {}
}

void main() {
  late RestNotifier notifier;

  setUp(() {
    notifier = RestNotifier(consent: _FakeConsentService());
  });

  group('IDs por timer', () {
    test('legacy conserva 1 y los IDs de items son estables y distintos', () {
      expect(
        RestNotifier.notificationIdFor(RestNotificationService.legacyKey),
        1,
      );
      expect(RestNotifier.notificationIdFor('workout-exercise-a'), 1089720387);
      expect(RestNotifier.notificationIdFor('workout-exercise-b'), 1106498006);
      expect(
        RestNotifier.notificationIdFor('workout-exercise-a'),
        isNot(RestNotifier.notificationIdFor('workout-exercise-b')),
      );
    });
  });

  group('alertNow', () {
    test('no lanza excepción en llamadas múltiples', () async {
      // Primeira llamada
      await notifier.alertNow();
      // Segunda llamada (debe ser no-op gracias a la bandera interna)
      await notifier.alertNow();
      // Tercera llamada después de llamar a resetAlertFlag
      notifier.resetAlertFlag();
      await notifier.alertNow();
    });
  });

  group('resetAlertFlag', () {
    test('prepara el sistema para un nuevo aviso', () async {
      // Llamar alertNow varias veces para marcar la bandera
      await notifier.alertNow();
      await notifier.alertNow();
      // Resetear bandera
      notifier.resetAlertFlag();
      // El siguiente alertNow debería completar sin error (al aguardarlo)
      await notifier.alertNow();
    });
  });
}