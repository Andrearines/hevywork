import 'package:flutter/material.dart';

import 'skeleton_loader.dart';
import 'skeleton_theme.dart';

/// A skeleton placeholder that mimics a list of items with 1:1 geometry
/// to the real list content (item height 88dp).
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.itemCount = 6,
    this.itemHeight = 88.0,
    this.itemBuilder,
    this.padding = const EdgeInsets.symmetric(vertical: 8),
    this.spacing,
    this.shrinkWrap = false,
    this.physics,
  });

  final int itemCount;
  final double itemHeight;
  final Widget Function(BuildContext, int)? itemBuilder;
  final EdgeInsetsGeometry padding;
  final double? spacing;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    final theme = SkeletonTheme.of(context);
    final effectiveSpacing = spacing ?? theme.spacing;

    return ListView.builder(
      shrinkWrap: shrinkWrap,
      physics: physics,
      padding: padding,
      itemCount: itemCount,
      itemBuilder: (context, index) {
        return Padding(
          padding: EdgeInsets.only(bottom: effectiveSpacing),
          child: itemBuilder?.call(context, index) ??
              SkeletonLoader(
                enabled: true,
                height: itemHeight,
                width: double.infinity,
                borderRadius: theme.borderRadius,
              ),
        );
      },
    );
  }
}