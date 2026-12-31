import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';

/// Unified card component following the Obsidian Kinetic design system.
/// All cards use tonal depth with hairline borders, no elevation/shadows.
class HevyCard extends StatelessWidget {
  const HevyCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.onTap,
    this.borderRadius,
    this.backgroundColor,
    this.borderColor,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final double? borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? DesignTokens.roundedLg;
    final bgColor = backgroundColor ?? DesignTokens.surfaceContainer;
    final bColor = borderColor ?? DesignTokens.surfaceContainerHighest;

    final card = Container(
      margin: margin,
      padding: padding ?? EdgeInsets.all(DesignTokens.cardPadding),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: bColor, width: 1.0),
      ),
      child: child,
    );

    if (onTap == null) return card;

    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        highlightColor: DesignTokens.surfaceContainerHigh,
        child: card,
      ),
    );
  }
}

/// Card variant for exercise/routine cards with accent top border
class HevyAccentCard extends StatelessWidget {
  const HevyAccentCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.accentColor = DesignTokens.primary,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color accentColor;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: DesignTokens.surfaceContainerLow,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Accent top border
          Container(
            height: 2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accentColor,
                  DesignTokens.secondary,
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Padding(
            padding: padding ?? EdgeInsets.all(DesignTokens.cardPadding),
            child: child,
          ),
        ],
      ),
    );

    if (onTap == null) return card;

    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
        highlightColor: DesignTokens.surfaceContainerHigh,
        child: card,
      ),
    );
  }
}

/// Card for list items (compact)
class HevyListCard extends StatelessWidget {
  const HevyListCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.onTap,
    this.semanticLabel,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final bgColor = backgroundColor ?? DesignTokens.surfaceContainerLow;

    final card = Container(
      margin: margin ?? const EdgeInsets.symmetric(
        horizontal: DesignTokens.margin,
        vertical: DesignTokens.spaceSm / 2,
      ),
      padding: padding ?? EdgeInsets.all(DesignTokens.cardPadding),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
      ),
      child: child,
    );

    if (onTap == null) return card;

    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
        highlightColor: DesignTokens.surfaceContainerHigh,
        child: card,
      ),
    );
  }
}

/// Metric card for KPI displays
class HevyMetricCard extends StatelessWidget {
  const HevyMetricCard({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.chip,
    this.actionIcon,
    this.onActionTap,
    this.isPrimary = false,
  });

  final String label;
  final String value;
  final String? subtitle;
  final String? chip;
  final IconData? actionIcon;
  final VoidCallback? onActionTap;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: DesignTokens.surfaceContainer,
        borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
        border: Border.all(color: DesignTokens.surfaceContainerHighest),
      ),
      padding: EdgeInsets.all(DesignTokens.cardPaddingSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: textTheme.labelSmall?.copyWith(
                    color: DesignTokens.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (chip != null && chip!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: DesignTokens.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(DesignTokens.roundedXs),
                  ),
                  child: Text(
                    chip!,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: DesignTokens.onSurface,
                    ),
                  ),
                ),
              if (actionIcon != null) ...[
                const SizedBox(width: 4),
                Icon(
                  actionIcon,
                  size: 16,
                  color: DesignTokens.onSurfaceVariant,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: DesignTokens.onSurface,
              height: 1.1,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: const TextStyle(
                fontSize: 11,
                color: DesignTokens.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}