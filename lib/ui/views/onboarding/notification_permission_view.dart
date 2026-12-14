import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hevywork/ui/widgets/onboarding/onboarding_step_indicator.dart';

class NotificationPermissionView extends ConsumerStatefulWidget {
  const NotificationPermissionView({
    super.key,
    required this.onPermissionResult,
    required this.onContinue,
  });

  final ValueChanged<bool> onPermissionResult;
  final VoidCallback onContinue;

  @override
  ConsumerState<NotificationPermissionView> createState() => _NotificationPermissionViewState();
}

class _NotificationPermissionViewState extends ConsumerState<NotificationPermissionView> {
  bool _permissionRequested = false;
  bool _permissionGranted = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _checkAndRequestPermission();
  }

  Future<void> _checkAndRequestPermission() async {
    // First check if notifications are already enabled
    final alreadyEnabled = await _areNotificationsEnabled();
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

  Future<bool> _areNotificationsEnabled() async {
    final plugin = FlutterLocalNotificationsPlugin();
    try {
      if (Platform.isAndroid) {
        final androidImpl = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (androidImpl != null) {
          return await androidImpl.areNotificationsEnabled() ?? false;
        }
      } else if (Platform.isIOS || Platform.isMacOS) {
        final iosImpl = plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        if (iosImpl != null) {
          return await iosImpl.requestPermissions(alert: true, badge: true, sound: true) ?? false;
        }
      }
    } catch (_) {
      // Ignore errors, fallback to requesting
    }
    return false;
  }

  Future<void> _requestPermission() async {
    if (_permissionRequested) return;

    setState(() => _isLoading = true);

    try {
      final plugin = FlutterLocalNotificationsPlugin();
      bool granted = false;

      if (Platform.isAndroid) {
        final androidImpl = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (androidImpl != null) {
          final result = await androidImpl.requestNotificationsPermission();
          granted = result ?? false;
        }
      } else if (Platform.isIOS || Platform.isMacOS) {
        final iosImpl = plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        if (iosImpl != null) {
          final result = await iosImpl.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          );
          granted = result ?? false;
        }
      }

      setState(() {
        _permissionGranted = granted;
        _permissionRequested = true;
        _isLoading = false;
      });

      widget.onPermissionResult(granted);
      widget.onContinue();
    } catch (e) {
      setState(() {
        _permissionGranted = false;
        _permissionRequested = true;
        _isLoading = false;
      });
      widget.onPermissionResult(false);
      widget.onContinue();
    }
  }

  Future<void> _openSystemSettings() async {
    try {
      if (Platform.isAndroid) {
        const MethodChannel('flutter.baseflow.com/app_settings')
            .invokeMethod('openAppSettings');
      } else if (Platform.isIOS) {
        // iOS doesn't have a direct URL scheme for app settings
        // The user needs to manually go to Settings
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ve a Ajustes → hevywork → Notificaciones para activarlas',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo abrir ajustes. Ve a Ajustes del sistema manualmente.',
          ),
        ),
      );
    }
  }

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
