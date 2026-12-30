import 'package:flutter/material.dart';
import 'package:hevywork/ui/layout/responsive_layout.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';
import 'package:hevywork/domain/services/privacy_service.dart';

class DeleteAccountView extends StatefulWidget {
  const DeleteAccountView({
    super.key,
    required this.privacyService,
    this.onDeleted,
  });

  final PrivacyService privacyService;
  final VoidCallback? onDeleted;

  @override
  State<DeleteAccountView> createState() => _DeleteAccountViewState();
}

class _DeleteAccountViewState extends State<DeleteAccountView> {
  static const String _confirmationWord = 'ELIMINAR';

  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canDelete => _controller.text == _confirmationWord;

  Future<void> _delete() async {
    if (!_canDelete) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.privacyService.deleteAccount();
      if (!mounted) return;
      final onDeleted = widget.onDeleted;
      if (onDeleted != null) {
        onDeleted();
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'No se pudo eliminar la cuenta. Inténtalo de nuevo.';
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
      appBar: hevySecondaryAppBar(context, title: 'Eliminar cuenta y datos'),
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
                  'Eliminar cuenta y todos los datos',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Esta acción es IRREVERSIBLE. Se borrarán permanentemente tus '
                  'datos y tu cuenta.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.error,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                _BulletList(
                  items: const <String>[
                    'Tu cuenta y credenciales',
                    'Todos tus entrenamientos',
                    'Peso, medidas y fotos de progreso',
                    'Ejercicios personalizados',
                    'Preferencias y ajustes',
                  ],
                ),
                const SizedBox(height: 24),
                TextField(
                  key: const Key('delete-account-confirmation-field'),
                  controller: _controller,
                  enabled: !_busy,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Escribe "ELIMINAR" para confirmar',
                    border: OutlineInputBorder(),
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
                        key: const Key('delete-account-confirm-button'),
                        onPressed: _canDelete && !_busy ? _delete : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: colorScheme.error,
                          foregroundColor: colorScheme.onError,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(_busy ? 'Eliminando…' : 'Eliminar todo'),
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
