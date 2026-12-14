import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// Individual segment of the front/back toggle.
class _ToggleSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ToggleSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  Duration _animationDuration(BuildContext context) {
    return MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
  }

  @override
  Widget build(BuildContext context) {
    final duration = _animationDuration(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeInOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
        decoration: BoxDecoration(
          color: selected ? kOnSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedSwitcher(
          duration: duration,
          switchInCurve: Curves.easeInOutCubic,
          switchOutCurve: Curves.easeInOutCubic,
          child: Text(
            label,
            key: ValueKey<String>('$label-$selected'),
            style: TextStyle(
              color: selected ? kSurface : kOnSurfaceVariant,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared front/back pill toggle for the muscle map.
///
/// The selected segment fades its background over 200ms (`easeInOutCubic`) and
/// cross-fades its label with [AnimatedSwitcher]. No shadows or elevation.
class ViewToggle extends StatelessWidget {
  final bool showBack;
  final ValueChanged<bool> onChanged;

  const ViewToggle({
    required this.showBack,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: kSurfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleSegment(
            label: 'Frente',
            selected: !showBack,
            onTap: () => onChanged(false),
          ),
          _ToggleSegment(
            label: 'Espalda',
            selected: showBack,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}
