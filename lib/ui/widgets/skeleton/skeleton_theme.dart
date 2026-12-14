import 'package:flutter/material.dart';

import '../../../app/theme/palette.dart';

@immutable
class SkeletonTheme extends ThemeExtension<SkeletonTheme> {
  const SkeletonTheme({
    this.shimmerDuration = const Duration(milliseconds: 1500),
    this.baseColor = kSurfaceContainerLow,
    this.highlightColor = kSurfaceContainer,
    this.borderRadius = 12.0,
    this.spacing = 8.0,
  });

  final Duration shimmerDuration;
  final Color baseColor;
  final Color highlightColor;
  final double borderRadius;
  final double spacing;

  static const SkeletonTheme standard = SkeletonTheme();

  static SkeletonTheme of(BuildContext context) =>
      Theme.of(context).extension<SkeletonTheme>() ?? standard;

  @override
  SkeletonTheme copyWith({
    Duration? shimmerDuration,
    Color? baseColor,
    Color? highlightColor,
    double? borderRadius,
    double? spacing,
  }) {
    return SkeletonTheme(
      shimmerDuration: shimmerDuration ?? this.shimmerDuration,
      baseColor: baseColor ?? this.baseColor,
      highlightColor: highlightColor ?? this.highlightColor,
      borderRadius: borderRadius ?? this.borderRadius,
      spacing: spacing ?? this.spacing,
    );
  }

  @override
  SkeletonTheme lerp(SkeletonTheme? other, double t) {
    if (other is! SkeletonTheme) return this;
    return SkeletonTheme(
      shimmerDuration: t < 0.5 ? shimmerDuration : other.shimmerDuration,
      baseColor: Color.lerp(baseColor, other.baseColor, t)!,
      highlightColor: Color.lerp(highlightColor, other.highlightColor, t)!,
      borderRadius: borderRadius + (other.borderRadius - borderRadius) * t,
      spacing: spacing + (other.spacing - spacing) * t,
    );
  }
}
