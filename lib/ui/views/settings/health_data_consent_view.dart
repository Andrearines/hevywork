import 'package:flutter/material.dart';
import 'package:hevywork/ui/layout/responsive_layout.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';
import 'package:hevywork/domain/services/privacy_service.dart';

class HealthDataConsentView extends StatefulWidget {
  const HealthDataConsentView({
    super.key,
    required this.privacyService,
    this.onWithdrawn,
  });

  final PrivacyService privacyService;
  final VoidCallback? onWithdrawn;

  @override
  State<HealthDataConsentView> createState() => _HealthDataConsentViewState();
}

class _HealthDataConsentViewState extends State<HealthDataConsentView> {
  bool _busy = false;
  String? _error;

  Future<void> _withdraw() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.privacyService.withdrawHealthDataConsent();
      if (!mounted) return;
      final onWithdrawn = widget.onWithdrawn;
      if (onWithdrawn != null) {
        onWithdrawn();
      } else {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'No se pudo retirar el consentimiento. Inténtalo de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      extendBodyBehindAppBar: true,
      appBar: hevySecondaryAppBar(
        context,
        title: 'Retirar consentimiento de datos de salud',
      ),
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
                  'Datos de salud (C-03)',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Si retiras el consentimiento, dejaremos de tratar tus datos '
                  'corporales, fotos de progreso y fatiga muscular inferida. '
                  'Los datos se marcarán para supresión en 30 días y el mapa '
                  'de fatiga dejará de mostrarse.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                _BulletList(
                  items: const <String>[
                    'Peso y medidas corporales',
                    'Fotos de progreso',
                    'Mapa de fatiga muscular',
                  ],
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.outline.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Text(
                    'Estado del mapa de fatiga: Consentimiento requerido',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : _withdraw,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          _busy ? 'Retirando…' : 'Retirar consentimiento',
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

class _BulletList extends StatelessWidget {
  const _BulletList({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 12),
                  child: Icon(
                    Icons.circle,
                    size: 6,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Expanded(
                  child: Text(
                    item,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
