import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';
import 'hevy_buttons.dart';

/// Unified empty state component
class HevyEmptyState extends StatelessWidget {
  const HevyEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onActionTap,
    this.iconSize = 48,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final double iconSize;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(DesignTokens.spaceXl),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: iconSize,
              color: iconColor ?? DesignTokens.onSurfaceVariant,
            ),
            const SizedBox(height: DesignTokens.spaceMd),
            Text(
              title,
              textAlign: TextAlign.center,
              style: textTheme.headlineSmall?.copyWith(
                color: DesignTokens.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: DesignTokens.spaceSm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: DesignTokens.onSurfaceVariant,
                ),
              ),
            ],
            if (actionLabel != null && onActionTap != null) ...[
              const SizedBox(height: DesignTokens.spaceLg),
              HevyPrimaryButton(
                label: actionLabel!,
                onPressed: onActionTap,
                isFullWidth: false,
                minWidth: 200,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Empty state for list views
class HevyListEmptyState extends StatelessWidget {
  const HevyListEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onActionTap,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(DesignTokens.cardPadding),
      decoration: BoxDecoration(
        color: DesignTokens.surfaceContainerLow,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: DesignTokens.onSurfaceVariant),
          const SizedBox(height: DesignTokens.spaceSm),
          Text(
            title,
            style: textTheme.titleSmall?.copyWith(color: DesignTokens.onSurfaceVariant),
          ),
          if (message != null) ...[
            const SizedBox(height: DesignTokens.spaceXs),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: DesignTokens.onSurfaceVariant),
            ),
          ],
          if (actionLabel != null && onActionTap != null) ...[
            const SizedBox(height: DesignTokens.spaceMd),
            HevyPrimaryButton(
              label: actionLabel!,
              onPressed: onActionTap,
              isFullWidth: false,
              minWidth: 180,
            ),
          ],
        ],
      ),
    );
  }
}

/// Error placeholder with retry action
class HevyErrorPlaceholder extends StatelessWidget {
  const HevyErrorPlaceholder({
    super.key,
    required this.message,
    this.onRetry,
    this.icon = Icons.error_outline,
  });

  final String message;
  final VoidCallback? onRetry;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(DesignTokens.spaceXl),
      decoration: BoxDecoration(
        color: DesignTokens.surfaceContainerLow,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
        border: Border.all(color: DesignTokens.surfaceContainerHighest),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: DesignTokens.error),
          const SizedBox(height: DesignTokens.spaceSm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurfaceVariant),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: DesignTokens.spaceMd),
            HevySecondaryButton(
              label: 'Reintentar',
              onPressed: onRetry,
              icon: Icons.refresh,
              isFullWidth: false,
              minWidth: 140,
            ),
          ],
        ],
      ),
    );
  }
}

/// Inline error message
class HevyInlineError extends StatelessWidget {
  const HevyInlineError({
    super.key,
    required this.message,
    this.onDismiss,
  });

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(DesignTokens.cardPaddingSm),
      decoration: BoxDecoration(
        color: DesignTokens.errorContainer.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        border: Border.all(color: DesignTokens.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 18, color: DesignTokens.error),
          const SizedBox(width: DesignTokens.spaceSm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(color: DesignTokens.error),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              onPressed: onDismiss,
              icon: Icon(Icons.close, size: 18, color: DesignTokens.error),
              style: IconButton.styleFrom(
                minimumSize: Size(DesignTokens.touchTargetMin, DesignTokens.touchTargetMin),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
            ),
        ],
      ),
    );
  }
}