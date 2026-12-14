import 'package:flutter/material.dart';

import 'skeleton_loader.dart';
import 'skeleton_theme.dart';

/// A skeleton placeholder that mimics a grid of items with 1:1 geometry
/// to the real grid content (2 columns, item aspectRatio 0.8).
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({
    super.key,
    this.itemCount = 6,
    this.crossAxisCount = 2,
    this.itemAspectRatio = 0.8,
    this.itemBuilder,
    this.padding = const EdgeInsets.all(16),
    this.crossAxisSpacing = 12,
    this.mainAxisSpacing = 12,
    this.shrinkWrap = false,
    this.physics,
  });

  final int itemCount;
  final int crossAxisCount;
  final double itemAspectRatio;
  final Widget Function(BuildContext, int)? itemBuilder;
  final EdgeInsetsGeometry padding;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: physics,
      padding: padding,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: itemAspectRatio,
        crossAxisSpacing: crossAxisSpacing,
        mainAxisSpacing: mainAxisSpacing,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        return itemBuilder?.call(context, index) ??
            const _SkeletonGridItem();
      },
    );
  }
}

class _SkeletonGridItem extends StatelessWidget {
  const _SkeletonGridItem();

  @override
  Widget build(BuildContext context) {
    final theme = SkeletonTheme.of(context);
    return SkeletonLoader(
      enabled: true,
      height: double.infinity,
      width: double.infinity,
      borderRadius: theme.borderRadius,
    );
  }
}