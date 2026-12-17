import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/providers/notification_providers.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/ui/widgets/onboarding/onboarding_step_indicator.dart';

class NotificationPermissionView extends ConsumerStatefulWidget {
  const NotificationPermissionView({
    super.key,
    required this.onPermissionResult,
    required this.onContinue,
    this.notificationService,
  });

  final ValueChanged<bool> onPermissionResult;
  final VoidCallback onContinue;
  final NotificationService? notificationService;

  @override
  ConsumerState<NotificationPermissionView> createState() =>
      _NotificationPermissionViewState();
}

class _NotificationPermissionViewState
    extends ConsumerState<NotificationPermissionView> {
  bool _permissionRequested = false;
  bool _permissionGranted = false;
  bool _isLoading = false;
  late final NotificationService _service;

  @override
  void initState() {
    super.initState();
    _service =
        widget.notificationService ?? ref.read(notificationServiceProvider);
    _checkAndRequestPermission();
  }

  Future<void> _checkAndRequestPermission() async {
    await _service.initialize();
    final alreadyEnabled = await _service.areNotificationsEnabled();
    if (alreadyEnabled) {
      setState(() {
        _permissionGranted = true;
        _permissionRequested = true;
      });
      widget.onPermissionResult(true);
      widget.onContinue();
      return;
    }

    await _requestPermission();
  }

  Future<void> _requestPermission() async {
    if (_permissionRequested) return;

    setState(() => _isLoading = true);

    try {
      final granted = await _service.requestPermission();

      setState(() {
        _permissionGranted = granted;
        _permissionRequested = true;
        _isLoading = false;
      });

      widget.onPermissionResult(granted);
      if (granted) {
        widget.onContinue();
      }
    } catch (_) {
      setState(() {
        _permissionGranted = false;
        _permissionRequested = true;
        _isLoading = false;
      });
      widget.onPermissionResult(false);
    }
  }

  Future<void> _openSystemSettings() => _service.openSystemSettings();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_isLoading) ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              'Solicitando permiso...',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (_permissionGranted) ...[
            Icon(
              Icons.check_circle_outline,
              size: 80,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              '¡Permiso concedido!',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Recibirás avisos de fin de descanso con sonido y vibración.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: widget.onContinue,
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
          ] else ...[
            Icon(
              Icons.notifications_off_outlined,
              size: 80,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 24),
            Text(
              'Permiso denegado',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No podrás recibir avisos de descanso. Podrás activarlos más tarde en Ajustes → Notificaciones.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton.icon(
                onPressed: _openSystemSettings,
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Abrir ajustes del sistema'),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: widget.onContinue,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Continuar sin notificaciones',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          const SizedBox(height: 32),
          const OnboardingStepIndicator(currentStep: 2, totalSteps: 4),
        ],
      ),
    );
  }
}
