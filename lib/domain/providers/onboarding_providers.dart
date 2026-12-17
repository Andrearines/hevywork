import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provider que indica si el onboarding legal ya se completó.
/// Se usa para decidir si mostrar el flujo de onboarding o la app principal.
final onboardingCompleteProvider = StateProvider<bool>((ref) => false);

/// Provider para el paso actual del onboarding (0-3).
/// Permite persistir y restaurar el estado si la app se cierra durante el flujo.
final onboardingStepProvider = StateProvider<int>((ref) => 0);

/// Provider para el estado de los checkboxes obligatorios (C-01, C-02).
final onboardingTermsAcceptedProvider = StateProvider<bool>((ref) => false);
final onboardingPrivacyAcceptedProvider = StateProvider<bool>((ref) => false);

/// Provider para el resultado del permiso de notificaciones (C-04).
final onboardingNotificationPermissionProvider = StateProvider<bool?>((ref) => null);

/// Provider para el toggle de analytics (C-08) - default OFF.
final onboardingAnalyticsEnabledProvider = StateProvider<bool>((ref) => false);

/// Provider combinado que indica si se puede avanzar del paso 1 (términos/privacidad).
final canContinueFromTermsProvider = Provider<bool>((ref) {
  final terms = ref.watch(onboardingTermsAcceptedProvider);
  final privacy = ref.watch(onboardingPrivacyAcceptedProvider);
  return terms && privacy;
});

/// Provider que expone el estado completo del onboarding para testing/debug.
final onboardingStateProvider = Provider<OnboardingState>((ref) {
  return OnboardingState(
    step: ref.watch(onboardingStepProvider),
    termsAccepted: ref.watch(onboardingTermsAcceptedProvider),
    privacyAccepted: ref.watch(onboardingPrivacyAcceptedProvider),
    notificationPermissionGranted: ref.watch(onboardingNotificationPermissionProvider),
    analyticsEnabled: ref.watch(onboardingAnalyticsEnabledProvider),
    isComplete: ref.watch(onboardingCompleteProvider),
  );
});

/// Estado inmutable del flujo de onboarding.
class OnboardingState {
  const OnboardingState({
    required this.step,
    required this.termsAccepted,
    required this.privacyAccepted,
    required this.notificationPermissionGranted,
    required this.analyticsEnabled,
    required this.isComplete,
  });

  final int step;
  final bool termsAccepted;
  final bool privacyAccepted;
  final bool? notificationPermissionGranted;
  final bool analyticsEnabled;
  final bool isComplete;

  /// Si el usuario puede continuar desde el paso de términos/privacidad.
  bool get canContinueFromTerms => termsAccepted && privacyAccepted;

  /// Si todos los consentimientos obligatorios están concedidos.
  bool get requiredConsentsGranted => termsAccepted && privacyAccepted;

  Map<String, dynamic> toJson() => {
        'step': step,
        'termsAccepted': termsAccepted,
        'privacyAccepted': privacyAccepted,
        'notificationPermissionGranted': notificationPermissionGranted,
        'analyticsEnabled': analyticsEnabled,
        'isComplete': isComplete,
      };
}
