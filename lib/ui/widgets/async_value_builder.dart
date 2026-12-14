import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'skeleton/error_placeholder.dart';
import 'skeleton/skeleton_loader.dart';
import 'skeleton/skeleton_chart.dart';
import 'skeleton/skeleton_map.dart';
import 'skeleton/skeleton_table.dart';
import 'skeleton/skeleton_theme.dart';

/// Standardized wrapper for `AsyncValue` states with `AnimatedCrossFade` transitions.
///
/// Handles loading (skeleton), data (content), and error (placeholder) states
/// with a unified 200ms `AnimatedCrossFade` using `Curves.easeInOutCubic`.
/// Respects `prefersReducedMotion` for instant transitions.
/// Ensures zero layout shift by reserving skeleton space equal to content size.
class AsyncValueBuilder<T> extends ConsumerWidget {
  const AsyncValueBuilder({
    super.key,
    required this.value,
    required this.data,
    required this.skeleton,
    this.errorMessage = 'Error al cargar',
    this.onRetry,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOutCubic,
    this.sizeCurve = Curves.easeInOutCubic,
    this.reservedHeight,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final Widget skeleton;
  final String errorMessage;
  final VoidCallback? onRetry;
  final Duration duration;
  final Curve curve;
  final Curve sizeCurve;
  final double? reservedHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    Widget buildError() {
      return ErrorPlaceholder(
        message: errorMessage,
        onRetry: onRetry,
      );
    }

    Widget buildData(T dataValue) {
      return data(dataValue);
    }

    Widget buildSkeleton() {
      return skeleton;
    }

    // When animations are disabled, skip AnimatedCrossFade entirely
    if (disableAnimations) {
      return value.when(
        data: buildData,
        loading: () => buildSkeleton(),
        error: (_, __) => buildError(),
      );
    }

    return AnimatedCrossFade(
      duration: effectiveDuration,
      firstCurve: curve,
      secondCurve: curve,
      sizeCurve: sizeCurve,
      crossFadeState: value.maybeWhen(
        loading: () => CrossFadeState.showFirst,
        data: (_) => CrossFadeState.showSecond,
        error: (_, _) => CrossFadeState.showSecond,
        orElse: () => CrossFadeState.showFirst,
      ),
      firstChild: _reserveSpace(skeleton),
      secondChild: value.when(
        data: buildData,
        loading: () => const SizedBox.shrink(),
        error: (_, __) => _reserveSpace(buildError()),
      ),
    );
  }

  Widget _reserveSpace(Widget child) {
    if (reservedHeight == null) return child;
    return SizedBox(
      height: reservedHeight,
      child: child,
    );
  }
}

/// Specialized builder for list-like content with item-by-item skeleton.
///
/// Provides a `SkeletonList` during loading and transitions to the actual
/// list content. The skeleton item count should match expected content.
class AsyncValueListBuilder<T> extends ConsumerWidget {
  const AsyncValueListBuilder({
    super.key,
    required this.value,
    required this.data,
    required this.itemCount,
    required this.itemBuilder,
    this.errorMessage = 'Error al cargar',
    this.onRetry,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOutCubic,
    this.skeletonItemHeight = 88.0,
    this.separatorBuilder,
    this.physics,
    this.shrinkWrap = false,
    this.reservedHeight,
  });

  final AsyncValue<List<T>> value;
  final Widget Function(List<T> items) data;
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final String errorMessage;
  final VoidCallback? onRetry;
  final Duration duration;
  final Curve curve;
  final double skeletonItemHeight;
  final Widget Function(BuildContext, int)? separatorBuilder;
  final ScrollPhysics? physics;
  final bool shrinkWrap;
  final double? reservedHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    Widget buildError() {
      return ErrorPlaceholder(
        message: errorMessage,
        onRetry: onRetry,
      );
    }

    Widget buildData(List<T> items) {
      return data(items);
    }

    Widget buildSkeleton() {
      return ListView.separated(
        shrinkWrap: shrinkWrap,
        physics: physics ?? const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: separatorBuilder ??
            (_, __) => SizedBox(height: SkeletonTheme.of(context).spacing),
        itemBuilder: (context, index) {
          return SkeletonLoader(
            enabled: true,
            height: skeletonItemHeight,
            width: double.infinity,
            borderRadius: SkeletonTheme.of(context).borderRadius,
          );
        },
      );
    }

    if (disableAnimations) {
      return value.when(
        data: buildData,
        loading: () => buildSkeleton(),
        error: (_, __) => buildError(),
      );
    }

    return AnimatedCrossFade(
      duration: effectiveDuration,
      firstCurve: curve,
      secondCurve: curve,
      sizeCurve: curve,
      crossFadeState: value.maybeWhen(
        loading: () => CrossFadeState.showFirst,
        data: (_) => CrossFadeState.showSecond,
        error: (_, _) => CrossFadeState.showSecond,
        orElse: () => CrossFadeState.showFirst,
      ),
      firstChild: _reserveSpace(buildSkeleton()),
      secondChild: value.when(
        data: buildData,
        loading: () => const SizedBox.shrink(),
        error: (_, __) => _reserveSpace(buildError()),
      ),
    );
  }

  Widget _reserveSpace(Widget child) {
    if (reservedHeight == null) return child;
    return SizedBox(
      height: reservedHeight,
      child: child,
    );
  }
}

/// Specialized builder for grid-like content with item-by-item skeleton.
///
/// Provides a `SkeletonGrid` during loading and transitions to the actual
/// grid content.
class AsyncValueGridBuilder<T> extends ConsumerWidget {
  const AsyncValueGridBuilder({
    super.key,
    required this.value,
    required this.data,
    required this.itemCount,
    required this.itemBuilder,
    this.errorMessage = 'Error al cargar',
    this.onRetry,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOutCubic,
    this.crossAxisCount = 2,
    this.childAspectRatio = 0.8,
    this.mainAxisSpacing = 8.0,
    this.crossAxisSpacing = 8.0,
    this.physics,
    this.shrinkWrap = false,
    this.reservedHeight,
  });

  final AsyncValue<List<T>> value;
  final Widget Function(List<T> items) data;
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final String errorMessage;
  final VoidCallback? onRetry;
  final Duration duration;
  final Curve curve;
  final int crossAxisCount;
  final double childAspectRatio;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final ScrollPhysics? physics;
  final bool shrinkWrap;
  final double? reservedHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    Widget buildError() {
      return ErrorPlaceholder(
        message: errorMessage,
        onRetry: onRetry,
      );
    }

    Widget buildData(List<T> items) {
      return data(items);
    }

    Widget buildSkeleton() {
      return GridView.builder(
        shrinkWrap: shrinkWrap,
        physics: physics ?? const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          childAspectRatio: childAspectRatio,
          mainAxisSpacing: mainAxisSpacing,
          crossAxisSpacing: crossAxisSpacing,
        ),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          return SkeletonLoader(
            enabled: true,
            height: double.infinity,
            width: double.infinity,
            borderRadius: SkeletonTheme.of(context).borderRadius,
          );
        },
      );
    }

    if (disableAnimations) {
      return value.when(
        data: buildData,
        loading: () => buildSkeleton(),
        error: (_, __) => buildError(),
      );
    }

    return AnimatedCrossFade(
      duration: effectiveDuration,
      firstCurve: curve,
      secondCurve: curve,
      sizeCurve: curve,
      crossFadeState: value.maybeWhen(
        loading: () => CrossFadeState.showFirst,
        data: (_) => CrossFadeState.showSecond,
        error: (_, _) => CrossFadeState.showSecond,
        orElse: () => CrossFadeState.showFirst,
      ),
      firstChild: _reserveSpace(buildSkeleton()),
      secondChild: value.when(
        data: buildData,
        loading: () => const SizedBox.shrink(),
        error: (_, __) => _reserveSpace(buildError()),
      ),
    );
  }

  Widget _reserveSpace(Widget child) {
    if (reservedHeight == null) return child;
    return SizedBox(
      height: reservedHeight,
      child: child,
    );
  }
}

/// Specialized builder for chart content.
///
/// Provides a `SkeletonChart` during loading and transitions to the actual
/// chart content.
class AsyncValueChartBuilder<T> extends ConsumerWidget {
  const AsyncValueChartBuilder({
    super.key,
    required this.value,
    required this.data,
    required this.chartHeight,
    this.errorMessage = 'Error al cargar el gráfico',
    this.onRetry,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOutCubic,
    this.showAxes = true,
    this.showLegend = true,
    this.showTooltipArea = true,
    this.reservedHeight,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final double chartHeight;
  final String errorMessage;
  final VoidCallback? onRetry;
  final Duration duration;
  final Curve curve;
  final bool showAxes;
  final bool showLegend;
  final bool showTooltipArea;
  final double? reservedHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    Widget buildError() {
      return ErrorPlaceholder(
        message: errorMessage,
        onRetry: onRetry,
        height: reservedHeight ?? chartHeight,
      );
    }

    Widget buildData(T dataValue) {
      return data(dataValue);
    }

    Widget buildSkeleton() {
      return SkeletonChart(
        enabled: true,
        chartHeight: chartHeight,
        showAxes: showAxes,
        showLegend: showLegend,
        showTooltipArea: showTooltipArea,
      );
    }

    if (disableAnimations) {
      return value.when(
        data: buildData,
        loading: () => buildSkeleton(),
        error: (_, __) => buildError(),
      );
    }

    return AnimatedCrossFade(
      duration: effectiveDuration,
      firstCurve: curve,
      secondCurve: curve,
      sizeCurve: curve,
      crossFadeState: value.maybeWhen(
        loading: () => CrossFadeState.showFirst,
        data: (_) => CrossFadeState.showSecond,
        error: (_, _) => CrossFadeState.showSecond,
        orElse: () => CrossFadeState.showFirst,
      ),
      firstChild: _reserveSpace(buildSkeleton()),
      secondChild: value.when(
        data: buildData,
        loading: () => const SizedBox.shrink(),
        error: (_, __) => _reserveSpace(buildError()),
      ),
    );
  }

  Widget _reserveSpace(Widget child) {
    if (reservedHeight == null) return child;
    return SizedBox(
      height: reservedHeight,
      child: child,
    );
  }
}

/// Specialized builder for table content.
///
/// Provides a `SkeletonTable` during loading and transitions to the actual
/// table content.
class AsyncValueTableBuilder<T> extends ConsumerWidget {
  const AsyncValueTableBuilder({
    super.key,
    required this.value,
    required this.data,
    required this.columns,
    required this.rowCount,
    required this.rowHeight,
    this.errorMessage = 'Error al cargar',
    this.onRetry,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOutCubic,
    this.headerHeight = 28.0,
    this.columnWidths,
    this.columnSpacing = 6.0,
    this.trailingWidth,
    this.reservedHeight,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final List<SkeletonTableColumn> columns;
  final int rowCount;
  final double rowHeight;
  final String errorMessage;
  final VoidCallback? onRetry;
  final Duration duration;
  final Curve curve;
  final double headerHeight;
  final List<double>? columnWidths;
  final double columnSpacing;
  final double? trailingWidth;
  final double? reservedHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    Widget buildError() {
      return ErrorPlaceholder(
        message: errorMessage,
        onRetry: onRetry,
        height: reservedHeight,
      );
    }

    Widget buildData(T dataValue) {
      return data(dataValue);
    }

    Widget buildSkeleton() {
      return SkeletonTable(
        columns: columns,
        rowCount: rowCount,
        rowHeight: rowHeight,
        headerHeight: headerHeight,
        columnWidths: columnWidths,
        columnSpacing: columnSpacing,
        trailingWidth: trailingWidth ?? 32.0,
        enabled: true,
      );
    }

    if (disableAnimations) {
      return value.when(
        data: buildData,
        loading: () => buildSkeleton(),
        error: (_, __) => buildError(),
      );
    }

    return AnimatedCrossFade(
      duration: effectiveDuration,
      firstCurve: curve,
      secondCurve: curve,
      sizeCurve: curve,
      crossFadeState: value.maybeWhen(
        loading: () => CrossFadeState.showFirst,
        data: (_) => CrossFadeState.showSecond,
        error: (_, _) => CrossFadeState.showSecond,
        orElse: () => CrossFadeState.showFirst,
      ),
      firstChild: _reserveSpace(buildSkeleton()),
      secondChild: value.when(
        data: buildData,
        loading: () => const SizedBox.shrink(),
        error: (_, __) => _reserveSpace(buildError()),
      ),
    );
  }

  Widget _reserveSpace(Widget child) {
    if (reservedHeight == null) return child;
    return SizedBox(
      height: reservedHeight,
      child: child,
    );
  }
}

/// Specialized builder for muscle map content.
///
/// Provides a `SkeletonMap` during loading and transitions to the actual
/// `MuscleMap` content.
class AsyncValueMapBuilder extends ConsumerWidget {
  const AsyncValueMapBuilder({
    super.key,
    required this.value,
    required this.buildMap,
    this.showBack = false,
    this.height = 300.0,
    this.selected,
    this.onMuscleTapped,
    this.errorMessage = 'Error cargando mapa muscular',
    this.onRetry,
    this.duration = const Duration(milliseconds: 200),
    this.curve = Curves.easeInOutCubic,
    this.reservedHeight,
  });

  final AsyncValue<Map<String, double>> value;
  final Widget Function(Map<String, double> fatigue) buildMap;
  final bool showBack;
  final double height;
  final String? selected;
  final ValueChanged<String>? onMuscleTapped;
  final String errorMessage;
  final VoidCallback? onRetry;
  final Duration duration;
  final Curve curve;
  final double? reservedHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final effectiveDuration = disableAnimations ? Duration.zero : duration;

    Widget buildError() {
      return ErrorPlaceholder(
        message: errorMessage,
        onRetry: onRetry,
        height: reservedHeight ?? height,
      );
    }

    Widget buildData(Map<String, double> fatigue) {
      return buildMap(fatigue);
    }

    Widget buildSkeleton() {
      return SkeletonMap(
        enabled: true,
        showBack: showBack,
        height: height,
        borderRadius: SkeletonTheme.of(context).borderRadius,
      );
    }

    if (disableAnimations) {
      return value.when(
        data: buildData,
        loading: () => buildSkeleton(),
        error: (_, __) => buildError(),
      );
    }

    return AnimatedCrossFade(
      duration: effectiveDuration,
      firstCurve: curve,
      secondCurve: curve,
      sizeCurve: curve,
      crossFadeState: value.maybeWhen(
        loading: () => CrossFadeState.showFirst,
        data: (_) => CrossFadeState.showSecond,
        error: (_, _) => CrossFadeState.showSecond,
        orElse: () => CrossFadeState.showFirst,
      ),
      firstChild: _reserveSpace(buildSkeleton()),
      secondChild: value.when(
        data: buildData,
        loading: () => const SizedBox.shrink(),
        error: (_, __) => _reserveSpace(buildError()),
      ),
    );
  }

  Widget _reserveSpace(Widget child) {
    if (reservedHeight == null) return child;
    return SizedBox(
      height: reservedHeight,
      child: child,
    );
  }
}