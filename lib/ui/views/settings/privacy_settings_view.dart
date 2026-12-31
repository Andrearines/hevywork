import 'package:flutter/material.dart';
import 'package:hevywork/ui/layout/responsive_layout.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/privacy_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/privacy_service.dart';
import 'package:hevywork/ui/views/settings/delete_account_view.dart';
import 'package:hevywork/ui/views/settings/health_data_consent_view.dart';
import 'package:hevywork/ui/widgets/settings/consent_toggle.dart';

class PrivacySettingsView extends ConsumerStatefulWidget {
  const PrivacySettingsView({super.key, this.privacyService});

  final PrivacyService? privacyService;

  @override
  ConsumerState<PrivacySettingsView> createState() =>
      _PrivacySettingsViewState();
}

class _PrivacySettingsViewState extends ConsumerState<PrivacySettingsView> {
  PrivacyService get _service =>
      widget.privacyService ?? ref.read(privacyServiceProvider);

  Future<void> _openHealthDataConfirmation() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => HealthDataConsentView(privacyService: _service),
      ),
    );
  }

  Future<void> _openDeleteAccount() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DeleteAccountView(privacyService: _service),
      ),
    );
  }

  Future<void> _grantHealthData() async {
    try {
      await _service.grantHealthDataConsent();
    } catch (_) {
      _showError('No se pudo actualizar el consentimiento de datos de salud.');
    }
  }

  Future<void> _setAnalytics(bool enabled) async {
    try {
      await _service.setAnalyticsEnabled(enabled);
    } catch (_) {
      _showError('No se pudo actualizar el consentimiento de analytics.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final healthGranted =
        ref.watch(consentStateProvider(ConsentId.healthData)).valueOrNull ??
        false;
    final analyticsGranted =
        ref.watch(consentStateProvider(ConsentId.analytics)).valueOrNull ??
        false;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      extendBodyBehindAppBar: true,
      appBar: hevySecondaryAppBar(context, title: 'Privacidad'),
      body: Padding(
        padding: hevyAppBarTopPadding(context),
        child: SafeArea(
          top: false,
          child: ResponsiveContainer(
            mode: ResponsiveWidthMode.reading,
            child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tus datos y consentimientos',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Gestiona el tratamiento de tus datos de salud, analytics y '
                  'la eliminación de tu cuenta.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Datos de salud',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsCard(
                  children: [
                    _FatigueMapStatus(granted: healthGranted),
                    const Divider(height: 1),
                    ConsentToggle(
                      key: const Key('retirar-salud-toggle'),
                      icon: Icons.favorite_outline,
                      title: 'Retirar consentimiento de datos de salud',
                      subtitle: healthGranted
                          ? 'Consentimiento activo (C-03). Desactívalo para '
                                'retirarlo y marcar tus datos para supresión.'
                          : 'Consentimiento retirado. Puedes volver a activarlo.',
                      value: healthGranted,
                      onChanged: (value) {
                        if (value) {
                          _grantHealthData();
                        } else {
                          _openHealthDataConfirmation();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Analytics',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsCard(
                  children: [
                    ConsentToggle(
                      key: const Key('analytics-toggle'),
                      icon: Icons.analytics_outlined,
                      title: 'Analytics anonimizados (C-08)',
                      subtitle: 'Eventos de uso sin identificar tu cuenta.',
                      value: analyticsGranted,
                      onChanged: _setAnalytics,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Cuenta',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                _SettingsCard(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('delete-account-button'),
                        onPressed: _openDeleteAccount,
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                        ),
                        label: Text(
                          'Eliminar cuenta',
                          style: TextStyle(color: colorScheme.error),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          side: BorderSide(color: colorScheme.error),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

class _FatigueMapStatus extends StatelessWidget {
  const _FatigueMapStatus({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final label = granted
        ? 'Mapa de fatiga activo'
        : 'Consentimiento requerido';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(
            granted ? Icons.accessibility_new : Icons.lock_outline,
            size: 22,
            color: granted ? colorScheme.primary : colorScheme.outline,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: granted
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
