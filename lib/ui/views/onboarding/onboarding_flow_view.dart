import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/onboarding_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/ui/layout/responsive_layout.dart';
import 'package:hevywork/ui/views/onboarding/analytics_consent_view.dart';
import 'package:hevywork/ui/views/onboarding/notification_permission_view.dart';
import 'package:hevywork/ui/views/onboarding/terms_privacy_consent_view.dart';
import 'package:hevywork/ui/views/onboarding/welcome_view.dart';

class OnboardingFlowView extends ConsumerStatefulWidget {
  const OnboardingFlowView({super.key});

  @override
  ConsumerState<OnboardingFlowView> createState() => _OnboardingFlowViewState();
}

class _OnboardingFlowViewState extends ConsumerState<OnboardingFlowView> {
  int _currentStep = 0;
  bool _termsAccepted = false;
  bool _privacyAccepted = false;
  bool _notificationPermissionGranted = false;
  bool _analyticsEnabled = false;
  bool _completing = false;

  static const int _totalSteps = 4;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: ResponsiveContainer(
          mode: ResponsiveWidthMode.reading,
          child: _buildCurrentStep(),
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case 0:
        return WelcomeView(onContinue: () => _nextStep());
      case 1:
        return TermsPrivacyConsentView(
          onContinue: () => _nextStep(),
          onTermsChanged: (value) => _termsAccepted = value,
          onPrivacyChanged: (value) => _privacyAccepted = value,
        );
      case 2:
        return NotificationPermissionView(
          onPermissionResult: (granted) =>
              _notificationPermissionGranted = granted,
          onContinue: () => _nextStep(),
        );
      case 3:
        return AnalyticsConsentView(
          onContinue: _completeOnboarding,
          onAnalyticsChanged: (value) => _analyticsEnabled = value,
          isCompleting: _completing,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  void _nextStep() {
    if (_currentStep < _totalSteps - 1) {
      setState(() => _currentStep++);
    }
  }

  Future<void> _completeOnboarding() async {
    if (_completing) return;
    setState(() => _completing = true);

    const termsVersion = 'terminos-v1.0';
    const privacyVersion = 'privacidad-v1.0';
    const notificationsVersion = 'notificaciones-v1.0';
    const analyticsVersion = 'analytics-v1.0';

    try {
      final consentService = ref.read(consentServiceProvider);
      if (_termsAccepted) {
        await consentService.grant(ConsentId.terms, termsVersion);
      }
      if (_privacyAccepted) {
        await consentService.grant(ConsentId.privacy, privacyVersion);
      }
      if (_notificationPermissionGranted) {
        await consentService.grant(
          ConsentId.notifications,
          notificationsVersion,
        );
        await consentService.grant(
          ConsentId.restNotifications,
          notificationsVersion,
        );
        await consentService.grant(ConsentId.restSound, notificationsVersion);
        await consentService.grant(
          ConsentId.restVibration,
          notificationsVersion,
        );
      }
      if (_analyticsEnabled) {
        await consentService.grant(ConsentId.analytics, analyticsVersion);
      }
      if (!mounted) return;
      ref.read(onboardingCompleteProvider.notifier).state = true;
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo guardar la configuración. Inténtalo de nuevo.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _completing = false);
      }
    }
  }
}
