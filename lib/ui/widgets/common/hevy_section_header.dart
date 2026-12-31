import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';

/// Unified section header following the design system
class HevySectionHeader extends StatelessWidget {
  const HevySectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.action,
    this.actionLabel,
    this.onActionTap,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final IconData? action;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(
        top: DesignTokens.spaceXl,
        bottom: DesignTokens.spaceMd,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    color: DesignTokens.onSurface,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: DesignTokens.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: DesignTokens.spaceSm),
            trailing!,
          ] else if (action != null || actionLabel != null) ...[
            const SizedBox(width: DesignTokens.spaceSm),
            if (actionLabel != null)
              TextButton.icon(
                onPressed: onActionTap,
                icon: action != null ? Icon(action, size: 18) : null,
                label: Text(actionLabel!),
                style: TextButton.styleFrom(
                  foregroundColor: DesignTokens.onSurfaceVariant,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
              )
            else if (action != null)
              IconButton(
                onPressed: onActionTap,
                icon: Icon(action, size: 20, color: DesignTokens.onSurfaceVariant),
                style: IconButton.styleFrom(
                  minimumSize: Size(DesignTokens.touchTargetMin, DesignTokens.touchTargetMin),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Compact section header for tighter layouts
class HevyCompactSectionHeader extends StatelessWidget {
  const HevyCompactSectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.showDivider = false,
  });

  final String title;
  final Widget? trailing;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: DesignTokens.spaceLg,
            bottom: DesignTokens.spaceSm,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: DesignTokens.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: DesignTokens.spaceSm),
                trailing!,
              ],
            ],
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            color: DesignTokens.surfaceContainerHighest,
          ),
      ],
    );
  }
}

/// Header with metric badge (for lists with counts)
class HevyHeaderWithCount extends StatelessWidget {
  const HevyHeaderWithCount({
    super.key,
    required this.title,
    required this.count,
    this.trailing,
  });

  final String title;
  final int count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(
        top: DesignTokens.spaceXl,
        bottom: DesignTokens.spaceMd,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      color: DesignTokens.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DesignTokens.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: textTheme.labelSmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: DesignTokens.spaceSm),
            trailing!,
          ],
        ],
      ),
    );
  }
}