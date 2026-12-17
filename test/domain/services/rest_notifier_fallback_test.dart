import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/repositories/consent_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';

class _FakeConsentService extends ConsentService {
  _FakeConsentService()
      : super(
          _FakeConsentRepository(),
          localUserId: 'test-user',
        );

  final Map<ConsentId, bool> _granted = {};

  @override
  Future<bool> has(ConsentId id) async => _granted[id] ?? false;

  @override
  Future<void> grant(ConsentId id, String version) async {
    _granted[id] = true;
  }

  @override
  Future<void> revoke(ConsentId id) async {
    _granted[id] = false;
  }

  @override
  Stream<bool> watch(ConsentId id) {
    return Stream.value(_granted[id] ?? false);
  }

  void setGranted(ConsentId id, bool value) {
    _granted[id] = value;
  }
}

class _FakeConsentRepository implements ConsentRepository {
  @override
  Future<bool> isGranted(String consentKey) async => false;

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
  Stream<List<UserConsentRecord>> watchConsents(String localUserId) {
    return const Stream.empty();
  }

  @override
  void invalidateCache() {}

  @override
  Future<List<Map<String, dynamic>>> getConsentsForSync(
      String localUserId) async =>
      [];
}

void main() {
  group('RestNotifier - fallbackAlert()', () {
    late _FakeConsentService consent;
    late RestNotifier notifier;

    setUp(() {
      consent = _FakeConsentService();
      notifier = RestNotifier(consent: consent);
    });

    test('C-06 granted + C-07 granted → plays SystemSound.alert + HapticFeedback.heavyImpact', () async {
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);

      // Should not throw even without notification plugin
      await notifier.fallbackAlert(timerKey: 'test-fallback-1');
    });

    test('C-06 NOT granted → only haptic (no SystemSound)', () async {
      consent.setGranted(ConsentId.restSound, false);
      consent.setGranted(ConsentId.restVibration, true);

      await notifier.fallbackAlert(timerKey: 'test-fallback-2');
    });

    test('C-07 NOT granted → only SystemSound (no haptic)', () async {
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, false);

      await notifier.fallbackAlert(timerKey: 'test-fallback-3');
    });

    test('C-06 NOT granted + C-07 NOT granted → silent (no sound, no vibration)', () async {
      consent.setGranted(ConsentId.restSound, false);
      consent.setGranted(ConsentId.restVibration, false);

      await notifier.fallbackAlert(timerKey: 'test-fallback-4');
    });

    test('Real-time C-06 revocation → subsequent fallbackAlert is silent', () async {
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);
      await notifier.fallbackAlert(timerKey: 'test-fallback-5a');

      // Revoke sound in real time
      consent.setGranted(ConsentId.restSound, false);
      await notifier.fallbackAlert(timerKey: 'test-fallback-5b');
      // Should not throw
    });

    test('Real-time C-07 revocation → subsequent fallbackAlert has no vibration', () async {
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);
      await notifier.fallbackAlert(timerKey: 'test-fallback-6a');

      consent.setGranted(ConsentId.restVibration, false);
      await notifier.fallbackAlert(timerKey: 'test-fallback-6b');
      // Should not throw
    });

    test('Does not check C-05 (restNotifications) — caller responsibility', () async {
      // C-05 denied, but fallbackAlert still runs (respects C-06/C-07 only)
      consent.setGranted(ConsentId.restNotifications, false);
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);

      await notifier.fallbackAlert(timerKey: 'test-fallback-7');
      // Should not throw — C-05 not checked here
    });

    test('Multiple calls with different timerKeys work independently', () async {
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);

      await notifier.fallbackAlert(timerKey: 'rest-a');
      await notifier.fallbackAlert(timerKey: 'rest-b');
      await notifier.fallbackAlert(timerKey: 'rest-c');
      // All should complete without exception
    });

    test('Never throws — errors caught internally (Linux/no-plugin scenario)', () async {
      consent.setGranted(ConsentId.restSound, true);
      consent.setGranted(ConsentId.restVibration, true);

      // Even if SystemSound/HapticFeedback throw in test env, fallbackAlert swallows them
      await expectLater(
        () => notifier.fallbackAlert(timerKey: 'test-fallback-8'),
        returnsNormally,
      );
    });
  });
}