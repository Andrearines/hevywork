import 'package:flutter/material.dart';
import 'package:hevywork/ui/layout/responsive_layout.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/notification_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/ui/widgets/settings/notification_toggle.dart';

class NotificationsSettingsView extends ConsumerStatefulWidget {
  const NotificationsSettingsView({
    super.key,
    this.notificationService,
    this.openSystemSettings,
  });

  final NotificationService? notificationService;
  final Future<void> Function()? openSystemSettings;

  @override
  ConsumerState<NotificationsSettingsView> createState() =>
      _NotificationsSettingsViewState();
}

class _NotificationsSettingsViewState
    extends ConsumerState<NotificationsSettingsView> {
  NotificationService get _service =>
      widget.notificationService ?? ref.read(notificationServiceProvider);

  Future<void> Function() get _openSystemSettings =>
      widget.openSystemSettings ?? _service.openSystemSettings;

  Future<void> _setToggle({
    required ConsentId id,
    required bool enabled,
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {
    try {
      final consent = ref.read(consentServiceProvider);
      if (enabled) {
        await consent.grant(id, NotificationService.consentVersion);
      } else {
        await consent.revoke(id);
      }
      await _service.applySettings(
        restEnabled: restEnabled,
        soundEnabled: soundEnabled,
        vibrationEnabled: vibrationEnabled,
      );
      if (enabled && id == ConsentId.restNotifications) {
        await _service.showNow(
          title: 'Ajustes guardados',
          body: 'Recibirás avisos de descanso.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo actualizar la preferencia de notificaciones.',
          ),
        ),
      );
    }
  }

  Future<void> _openSettings() async {
    await _openSystemSettings();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final osGranted =
        ref.watch(consentStateProvider(ConsentId.notifications)).valueOrNull ??
        false;
    final restGranted =
        ref
            .watch(consentStateProvider(ConsentId.restNotifications))
            .valueOrNull ??
        false;
    final soundGranted =
        ref.watch(consentStateProvider(ConsentId.restSound)).valueOrNull ??
        false;
    final vibrationGranted =
        ref.watch(consentStateProvider(ConsentId.restVibration)).valueOrNull ??
        false;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      extendBodyBehindAppBar: true,
      appBar: hevySecondaryAppBar(context, title: 'Notificaciones'),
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
                  'Avisos de descanso',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Elige cómo quieres recibir el aviso cuando termine '
                  'el descanso.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                if (!osGranted) ...[
                  _PermissionNotice(onOpenSettings: _openSettings),
                  const SizedBox(height: 16),
                ],
                _SettingsCard(
                  children: [
                    NotificationToggle(
                      consentId: ConsentId.restNotifications,
                      icon: Icons.timer_outlined,
                      title: 'Avisos de descanso (C-05)',
                      subtitle: 'Recibe un aviso al terminar cada descanso.',
                      value: restGranted,
                      enabled: osGranted,
                      onChanged: (value) => _setToggle(
                        id: ConsentId.restNotifications,
                        enabled: value,
                        restEnabled: value,
                        soundEnabled: soundGranted,
                        vibrationEnabled: vibrationGranted,
                      ),
                    ),
                    const Divider(height: 1),
                    NotificationToggle(
                      consentId: ConsentId.restSound,
                      icon: Icons.volume_up_outlined,
                      title: 'Sonido (C-06)',
                      subtitle: 'Usa el sonido de alarma del sistema.',
                      value: soundGranted,
                      enabled: osGranted,
                      onChanged: (value) => _setToggle(
                        id: ConsentId.restSound,
                        enabled: value,
                        restEnabled: restGranted,
                        soundEnabled: value,
                        vibrationEnabled: vibrationGranted,
                      ),
                    ),
                    const Divider(height: 1),
                    NotificationToggle(
                      consentId: ConsentId.restVibration,
                      icon: Icons.vibration,
                      title: 'Vibración (C-07)',
                      subtitle: 'Vibra al recibir el aviso de descanso.',
                      value: vibrationGranted,
                      enabled: osGranted,
                      onChanged: (value) => _setToggle(
                        id: ConsentId.restVibration,
                        enabled: value,
                        restEnabled: restGranted,
                        soundEnabled: soundGranted,
                        vibrationEnabled: value,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    key: const Key('notification-system-settings-link'),
                    onPressed: () => _openSettings(),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Gestionar en ajustes del sistema'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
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

class _PermissionNotice extends StatelessWidget {
  const _PermissionNotice({required this.onOpenSettings});

  final Future<void> Function() onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_off_outlined,
                size: 20,
                color: colorScheme.outline,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Activa en ajustes del sistema',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'El sistema tiene desactivadas las notificaciones de hevywork. '
            'Actívalas para poder elegir tus avisos de descanso.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('notification-permission-button'),
              onPressed: () => onOpenSettings(),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Abrir ajustes del sistema'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
