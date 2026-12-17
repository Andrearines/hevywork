import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/ui/views/onboarding/legal_texts.dart';
import 'package:hevywork/ui/widgets/onboarding/consent_checkbox.dart';
import 'package:hevywork/ui/widgets/onboarding/onboarding_step_indicator.dart';

class AnalyticsConsentView extends ConsumerStatefulWidget {
  const AnalyticsConsentView({
    super.key,
    required this.onContinue,
    required this.onAnalyticsChanged,
    this.isCompleting = false,
  });

  final VoidCallback onContinue;
  final ValueChanged<bool> onAnalyticsChanged;
  final bool isCompleting;

  @override
  ConsumerState<AnalyticsConsentView> createState() =>
      _AnalyticsConsentViewState();
}

class _AnalyticsConsentViewState extends ConsumerState<AnalyticsConsentView> {
  bool _analyticsEnabled = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ayúdanos a mejorar',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Los datos de uso anonimizados nos ayudan a entender cómo se usa la app y a priorizar mejoras.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      color: colorScheme.primary,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Analytics anonimizados',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    Switch(
                      value: _analyticsEnabled,
                      onChanged: (value) {
                        setState(() => _analyticsEnabled = value);
                        widget.onAnalyticsChanged(value);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Recopilamos eventos de uso sin identificar tu cuenta: pantallas visitadas, acciones, errores. No incluimos datos personales, entrenamientos ni medidas corporales.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () {
                    showDialog<void>(
                      context: context,
                      builder: (context) => LegalDialog(
                        title: 'Política de Privacidad — §10',
                        content: kPrivacidadContent,
                      ),
                    );
                  },
                  child: Text(
                    'Más información en la Política de Privacidad',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton(
              onPressed: widget.isCompleting ? null : widget.onContinue,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: widget.isCompleting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Finalizar configuración',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          const OnboardingStepIndicator(currentStep: 3, totalSteps: 4),
        ],
      ),
    );
  }
}
