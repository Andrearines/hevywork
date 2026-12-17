import 'package:flutter/material.dart';

import '../../theme/colors.dart';

/// A placeholder shown when an error occurs, occupying the same space as the
/// skeleton/content it replaces. Provides a retry action.
class ErrorPlaceholder extends StatelessWidget {
  const ErrorPlaceholder({
    super.key,
    required this.message,
    this.onRetry,
    this.icon = Icons.error_outline,
    this.height,
    this.width,
  });

  final String message;
  final VoidCallback? onRetry;
  final IconData icon;
  final double? height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final child = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 48, color: kOnSurfaceVariant),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: kOnSurfaceVariant),
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Reintentar'),
            style: FilledButton.styleFrom(
              backgroundColor: kPrimary,
              foregroundColor: kOnPrimary,
            ),
          ),
        ],
      ],
    );

    if (height != null || width != null) {
      return SizedBox(
        height: height,
        width: width,
        child: Center(child: child),
      );
    }

    return Center(child: child);
  }
}