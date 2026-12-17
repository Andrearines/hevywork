import 'package:hevywork/domain/services/consent_service.dart';

class PrivacyService {
  PrivacyService({
    required this.consentService,
    required this.markHealthDataForSuppression,
    required this.sendInformationalPush,
    required this.deleteAccountRemote,
  });

  final ConsentService consentService;
  final Future<void> Function() markHealthDataForSuppression;
  final Future<void> Function(String title, String body) sendInformationalPush;
  final Future<void> Function() deleteAccountRemote;

  static const String healthDataWithdrawalTitle = 'Datos de salud';
  static const String healthDataWithdrawalBody =
      'Tu consentimiento de datos de salud ha sido retirado. '
      'Los datos se eliminarán en 30 días.';

  Future<bool> hasHealthDataConsent() =>
      consentService.has(ConsentId.healthData);

  Future<bool> hasAnalyticsConsent() => consentService.has(ConsentId.analytics);

  Future<void> withdrawHealthDataConsent() async {
    await consentService.revoke(ConsentId.healthData);
    await markHealthDataForSuppression();
    await sendInformationalPush(
      healthDataWithdrawalTitle,
      healthDataWithdrawalBody,
    );
  }

  Future<void> setAnalyticsEnabled(bool enabled) async {
    if (enabled) {
      await consentService.grant(ConsentId.analytics, 'analytics-v1.0');
    } else {
      await consentService.revoke(ConsentId.analytics);
    }
  }

  Future<void> grantHealthDataConsent() async {
    await consentService.grant(ConsentId.healthData, 'privacidad-v1.0');
  }

  Future<void> deleteAccount() async {
    await deleteAccountRemote();
    for (final id in ConsentId.values) {
      if (await consentService.has(id)) {
        await consentService.revoke(id);
      }
    }
  }
}
