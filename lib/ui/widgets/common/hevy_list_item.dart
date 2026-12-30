import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';

/// Unified list item with consistent styling
class HevyListItem extends StatelessWidget {
  const HevyListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.isSelected = false,
    this.showDivider = true,
    this.padding,
    this.backgroundColor,
    this.semanticLabel,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool isSelected;
  final bool showDivider;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final bgColor = backgroundColor ?? (isSelected ? DesignTokens.surfaceContainerHigh : Colors.transparent);

    final content = Container(
      padding: padding ?? const EdgeInsets.symmetric(
        horizontal: DesignTokens.margin,
        vertical: DesignTokens.spaceMd,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        border: showDivider
            ? const Border(
                bottom: BorderSide(
                  color: DesignTokens.surfaceContainerHighest,
                  width: 1,
                ),
              )
            : null,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: DesignTokens.spaceMd),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    color: DesignTokens.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: DesignTokens.spaceXs),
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
          ],
        ],
      ),
    );

    if (onTap == null) return content;

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        highlightColor: DesignTokens.surfaceContainerHigh,
        child: content,
      ),
    );
  }
}

/// List item with icon leading
class HevyIconListItem extends StatelessWidget {
  const HevyIconListItem({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconColor,
    this.isSelected = false,
    this.showDivider = true,
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;
  final bool isSelected;
  final bool showDivider;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final color = isDestructive ? DesignTokens.error : (iconColor ?? DesignTokens.secondary);

    return HevyListItem(
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      onTap: onTap,
      isSelected: isSelected,
      showDivider: showDivider,
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: DesignTokens.surfaceContainerHigh,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 18, color: color),
      ),
    );
  }
}

/// Two-line list item with value on the right
class HevyValueListItem extends StatelessWidget {
  const HevyValueListItem({
    super.key,
    required this.title,
    required this.value,
    this.unit,
    this.subtitle,
    this.icon,
    this.onTap,
    this.valueColor,
    this.showDivider = true,
  });

  final String title;
  final String value;
  final String? unit;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? valueColor;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return HevyListItem(
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      showDivider: showDivider,
      leading: icon != null
          ? Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: DesignTokens.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: DesignTokens.secondary),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            value,
            style: textTheme.titleMedium?.copyWith(
              color: valueColor ?? DesignTokens.primary,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (unit != null) ...[
            const SizedBox(width: DesignTokens.spaceXs),
            Text(
              unit!,
              style: textTheme.bodySmall?.copyWith(
                color: DesignTokens.secondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}