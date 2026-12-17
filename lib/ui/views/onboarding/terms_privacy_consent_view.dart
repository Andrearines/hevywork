import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/ui/views/onboarding/legal_texts.dart';
import 'package:hevywork/ui/widgets/onboarding/consent_checkbox.dart';
import 'package:hevywork/ui/widgets/onboarding/onboarding_step_indicator.dart';

class TermsPrivacyConsentView extends ConsumerStatefulWidget {
  const TermsPrivacyConsentView({
    super.key,
    required this.onContinue,
    required this.onTermsChanged,
    required this.onPrivacyChanged,
  });

  final VoidCallback onContinue;
  final ValueChanged<bool> onTermsChanged;
  final ValueChanged<bool> onPrivacyChanged;

  @override
  ConsumerState<TermsPrivacyConsentView> createState() => _TermsPrivacyConsentViewState();
}

class _TermsPrivacyConsentViewState extends ConsumerState<TermsPrivacyConsentView> {
  bool _termsAccepted = false;
  bool _privacyAccepted = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final canContinue = _termsAccepted && _privacyAccepted;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Términos y Privacidad',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Antes de continuar, necesitamos que aceptes nuestros términos y política de privacidad.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          ConsentCheckbox(
            consentId: ConsentId.terms,
            label: 'Acepto los Términos y Condiciones',
            linkText: 'Leer Términos y Condiciones',
            linkContent: kTerminosContent,
            required: true,
            initialValue: _termsAccepted,
            onChanged: (value) {
              _termsAccepted = value;
              widget.onTermsChanged(value);
              setState(() {});
            },
          ),
          const SizedBox(height: 24),
          ConsentCheckbox(
            consentId: ConsentId.privacy,
            label: 'He leído y acepto la Política de Privacidad',
            linkText: 'Leer Política de Privacidad',
            linkContent: kPrivacidadContent,
            required: true,
            initialValue: _privacyAccepted,
            onChanged: (value) {
              _privacyAccepted = value;
              widget.onPrivacyChanged(value);
              setState(() {});
            },
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton(
              onPressed: canContinue ? widget.onContinue : null,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Continuar',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const OnboardingStepIndicator(currentStep: 1, totalSteps: 4),
        ],
      ),
    );
  }
}
