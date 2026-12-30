import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';

/// Primary CTA button - white background, dark text
class HevyPrimaryButton extends StatelessWidget {
  const HevyPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.iconColor,
    this.isLoading = false,
    this.isFullWidth = true,
    this.height,
    this.minWidth,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? iconColor;
  final bool isLoading;
  final bool isFullWidth;
  final double? height;
  final double? minWidth;

  @override
  Widget build(BuildContext context) {
    final effectiveHeight = height ?? DesignTokens.buttonHeight;
    final effectiveMinWidth = minWidth ?? (isFullWidth ? double.infinity : DesignTokens.touchTargetMin);

    return SizedBox(
      width: isFullWidth ? double.infinity : null,
      height: effectiveHeight,
      child: ElevatedButton.icon(
        onPressed: isLoading ? null : onPressed,
        icon: isLoading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(DesignTokens.onPrimary),
                ),
              )
            : icon != null
                ? Icon(icon, size: 20, color: iconColor ?? DesignTokens.onPrimary)
                : null,
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: DesignTokens.primary,
          foregroundColor: DesignTokens.onPrimary,
          disabledBackgroundColor: DesignTokens.surfaceContainerHigh,
          disabledForegroundColor: DesignTokens.outline,
          elevation: 0,
          minimumSize: Size(effectiveMinWidth, effectiveHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          ),
          textStyle: const TextStyle(
            fontFamily: DesignTokens.fontFamilyBody,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.01 * 16,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// Secondary button - surface container background
class HevySecondaryButton extends StatelessWidget {
  const HevySecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isFullWidth = true,
    this.height,
    this.minWidth,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isFullWidth;
  final double? height;
  final double? minWidth;

  @override
  Widget build(BuildContext context) {
    final effectiveHeight = height ?? DesignTokens.buttonHeight;
    final effectiveMinWidth = minWidth ?? (isFullWidth ? double.infinity : DesignTokens.touchTargetMin);

    return SizedBox(
      width: isFullWidth ? double.infinity : null,
      height: effectiveHeight,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: icon != null ? Icon(icon, size: 20) : null,
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: DesignTokens.surfaceContainer,
          foregroundColor: DesignTokens.primary,
          disabledBackgroundColor: DesignTokens.surfaceContainerHigh,
          disabledForegroundColor: DesignTokens.outline,
          elevation: 0,
          minimumSize: Size(effectiveMinWidth, effectiveHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          ),
          side: const BorderSide(color: DesignTokens.surfaceContainerHighest),
          textStyle: const TextStyle(
            fontFamily: DesignTokens.fontFamilyBody,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.01 * 16,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// Ghost/Text button - transparent background
class HevyGhostButton extends StatelessWidget {
  const HevyGhostButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isDestructive = false,
    this.height,
    this.minWidth,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isDestructive;
  final double? height;
  final double? minWidth;

  @override
  Widget build(BuildContext context) {
    final effectiveHeight = height ?? DesignTokens.buttonHeightSm;
    final effectiveMinWidth = minWidth ?? DesignTokens.touchTargetMin;
    final color = isDestructive ? DesignTokens.error : DesignTokens.onSurfaceVariant;

    return SizedBox(
      height: effectiveHeight,
      child: TextButton.icon(
        onPressed: onPressed,
        icon: icon != null ? Icon(icon, size: 18, color: color) : null,
        label: Text(
          label,
          style: TextStyle(color: color),
        ),
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: Size(effectiveMinWidth, effectiveHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// Outlined button - surface container background with border
class HevyOutlinedButton extends StatelessWidget {
  const HevyOutlinedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isFullWidth = true,
    this.height,
    this.minWidth,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isFullWidth;
  final double? height;
  final double? minWidth;

  @override
  Widget build(BuildContext context) {
    final effectiveHeight = height ?? DesignTokens.buttonHeight;
    final effectiveMinWidth = minWidth ?? (isFullWidth ? double.infinity : DesignTokens.touchTargetMin);

    return SizedBox(
      width: isFullWidth ? double.infinity : null,
      height: effectiveHeight,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: icon != null ? Icon(icon, size: 20) : null,
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: DesignTokens.onSurface,
          backgroundColor: DesignTokens.surfaceContainerHigh,
          disabledBackgroundColor: DesignTokens.surfaceContainerHigh,
          disabledForegroundColor: DesignTokens.onSurfaceVariant,
          side: BorderSide.none,
          minimumSize: Size(effectiveMinWidth, effectiveHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          ),
          textStyle: const TextStyle(
            fontFamily: DesignTokens.fontFamilyBody,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// Icon button with consistent sizing
class HevyIconButton extends StatelessWidget {
  const HevyIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = DesignTokens.iconSizeLg,
    this.backgroundColor,
    this.foregroundColor,
    this.borderRadius,
    this.padding,
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final bgColor = backgroundColor ?? DesignTokens.surfaceContainerHigh;
    final fgColor = foregroundColor ?? DesignTokens.onSurfaceVariant;
    final radius = borderRadius ?? DesignTokens.roundedSm;

    return Semantics(
      button: true,
      label: semanticLabel ?? tooltip,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: size, color: fgColor),
        style: IconButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          padding: padding ?? EdgeInsets.zero,
          minimumSize: Size(DesignTokens.touchTargetMin, DesignTokens.touchTargetMin),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// Pill toggle button (for segmented controls)
class HevyPillButton extends StatelessWidget {
  const HevyPillButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.expand = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          highlightColor: DesignTokens.surfaceContainerHigh,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: selected ? DesignTokens.surfaceContainerHighest : Colors.transparent,
              borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? DesignTokens.primary : DesignTokens.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium?.copyWith(
                      color: selected ? DesignTokens.primary : DesignTokens.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating action button style (for bottom sheets, etc.)
class HevyFabButton extends StatelessWidget {
  const HevyFabButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.backgroundColor,
    this.foregroundColor,
    this.size = 56,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      onPressed: onPressed,
      tooltip: tooltip,
      backgroundColor: backgroundColor ?? DesignTokens.primary,
      foregroundColor: foregroundColor ?? DesignTokens.onPrimary,
      elevation: 0,
      shape: const CircleBorder(),
      child: Icon(icon, size: size * 0.35),
    );
  }
}