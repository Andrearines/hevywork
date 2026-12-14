import 'package:flutter/material.dart';

import 'skeleton_loader.dart';
import 'skeleton_theme.dart';

/// A skeleton placeholder that matches the exact 1:1 geometry of chart widgets
/// (fatigue trend, zone volume, exercise progress charts).
///
/// The total reserved height is 240dp for the chart area (axes, legend, tooltip,
/// bars/lines area). Optional axis/legend placeholders can be shown above.
class SkeletonChart extends StatelessWidget {
  const SkeletonChart({
    super.key,
    this.enabled = true,
    this.showAxes = true,
    this.showLegend = true,
    this.showTooltipArea = true,
    this.chartHeight = 240.0,
    this.axesHeight = 36.0,
    this.legendHeight = 36.0,
    this.tooltipHeight = 24.0,
    this.borderRadius,
  });

  final bool enabled;
  final bool showAxes;
  final bool showLegend;
  final bool showTooltipArea;
  final double chartHeight;
  final double axesHeight;
  final double legendHeight;
  final double tooltipHeight;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final radius = borderRadius ?? theme.borderRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showAxes) ...[
          SkeletonLoader(
            enabled: true,
            height: axesHeight,
            width: double.infinity,
            borderRadius: 8,
          ),
          SizedBox(height: theme.spacing),
        ],
        if (showLegend) ...[
          SkeletonLoader(
            enabled: true,
            height: legendHeight,
            width: double.infinity,
            borderRadius: 8,
          ),
          SizedBox(height: theme.spacing),
        ],
        if (showTooltipArea) ...[
          SkeletonLoader(
            enabled: true,
            height: tooltipHeight,
            width: double.infinity,
            borderRadius: 8,
          ),
          SizedBox(height: theme.spacing),
        ],
        // Main chart area - shimmer in bars/lines region
        SkeletonLoader(
          enabled: true,
          height: chartHeight,
          width: double.infinity,
          borderRadius: radius,
        ),
      ],
    );
  }
}

/// Specialized skeleton for the ZoneVolumeChart (horizontal bars chart).
/// Reserves exact geometry matching ZoneVolumeChart (120dp total height).
class SkeletonZoneVolumeChart extends StatelessWidget {
  const SkeletonZoneVolumeChart({
    super.key,
    this.enabled = true,
    this.barCount = 6,
    this.barHeight = 16.0,
    this.gap = 6.0,
    this.legendHeight = 20.0,
    this.sidePadding = 40.0,
    this.borderRadius,
  });

  final bool enabled;
  final int barCount;
  final double barHeight;
  final double gap;
  final double legendHeight;
  final double sidePadding;
  final double? borderRadius;

  // Total height matches ZoneVolumeChart: 120dp
  static const double _chartHeight = 120.0;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final radius = borderRadius ?? theme.borderRadius;

    return SizedBox(
      height: _chartHeight,
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Legend placeholder
          SkeletonLoader(
            enabled: true,
            height: legendHeight,
            width: double.infinity,
            borderRadius: 8,
          ),
          SizedBox(height: theme.spacing),
          // Chart area with horizontal bar placeholders
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: theme.baseColor,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Stack(
                  children: [
                    // Background for the chart area
                    Positioned.fill(
                      child: ColoredBox(color: theme.baseColor),
                    ),
                    // Individual horizontal bar shimmers
                    ...List.generate(barCount, (index) {
                      final y = index * (barHeight + gap) + gap;
                      return Positioned(
                        left: sidePadding,
                        right: sidePadding,
                        top: y,
                        height: barHeight,
                        child: SkeletonLoader(
                          enabled: true,
                          height: barHeight,
                          width: double.infinity,
                          borderRadius: 4,
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Specialized skeleton for the ExerciseProgressChart (fatigue trend line chart).
/// Reserves exact geometry: metric tabs, window tabs, then chart area.
class SkeletonExerciseProgressChart extends StatelessWidget {
  const SkeletonExerciseProgressChart({
    super.key,
    this.enabled = true,
    this.metricTabsHeight = 36.0,
    this.windowTabsHeight = 36.0,
    this.chartHeight = 240.0,
    this.borderRadius,
  });

  final bool enabled;
  final double metricTabsHeight;
  final double windowTabsHeight;
  final double chartHeight;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final radius = borderRadius ?? theme.borderRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Metric selector tabs placeholder
        SkeletonLoader(
          enabled: true,
          height: metricTabsHeight,
          width: double.infinity,
          borderRadius: 8,
        ),
        SizedBox(height: theme.spacing),
        // Window selector tabs placeholder
        SkeletonLoader(
          enabled: true,
          height: windowTabsHeight,
          width: double.infinity,
          borderRadius: 8,
        ),
        SizedBox(height: 12),
        // Main chart area
        SkeletonLoader(
          enabled: true,
          height: chartHeight,
          width: double.infinity,
          borderRadius: radius,
        ),
      ],
    );
  }
}

/// Specialized skeleton for the FatigueTrendChart (line chart with area fill).
/// Reserves exact geometry: same as exercise progress chart.
class SkeletonFatigueTrendChart extends StatelessWidget {
  const SkeletonFatigueTrendChart({
    super.key,
    this.enabled = true,
    this.chartHeight = 240.0,
    this.borderRadius,
  });

  final bool enabled;
  final double chartHeight;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final radius = borderRadius ?? theme.borderRadius;

    return SkeletonLoader(
      enabled: true,
      height: chartHeight,
      width: double.infinity,
      borderRadius: radius,
    );
  }
}
