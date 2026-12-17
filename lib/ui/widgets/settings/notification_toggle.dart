import 'package:flutter/material.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/ui/widgets/settings/consent_toggle.dart';

class NotificationToggle extends StatelessWidget {
  const NotificationToggle({
    super.key,
    required this.consentId,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.icon,
  });

  final ConsentId consentId;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ConsentToggle(
      key: key ?? Key('notification-toggle-${consentId.key}'),
      icon: icon,
      title: title,
      subtitle: subtitle,
      value: value,
      onChanged: onChanged,
      enabled: enabled,
    );
  }
}
