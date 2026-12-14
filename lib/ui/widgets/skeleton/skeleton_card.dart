import 'package:flutter/material.dart';

import 'skeleton_loader.dart';
import 'skeleton_theme.dart';

/// Variant types for [SkeletonCard].
enum SkeletonCardVariant {
  /// 2×2 grid for KPIs (label + metric + subtitle).
  kpis,

  /// Chart area with exact height (240dp) for axes, legend, tooltip.
  chart,

  /// Collapsible biomechanics card: collapsed header + expanded numbered rows.
  biomechanics,

  /// Activation legend + horizontal bars.
  activation,

  /// History table: fixed header + rows with shimmer in cells.
  history,
}

/// A configurable skeleton card that matches the 1:1 geometry of real content
/// sections in ExerciseInfoView.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({
    super.key,
    required this.variant,
    this.enabled = true,
    this.isExpanded = false,
    this.rowCount,
  });

  final SkeletonCardVariant variant;
  final bool enabled;
  final bool isExpanded;
  final int? rowCount;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final radius = theme.borderRadius;

    switch (variant) {
      case SkeletonCardVariant.kpis:
        return _buildKpisSkeleton(context, theme, radius);
      case SkeletonCardVariant.chart:
        return _buildChartSkeleton(context, theme, radius);
      case SkeletonCardVariant.biomechanics:
        return _buildBiomechanicsSkeleton(context, theme, radius);
      case SkeletonCardVariant.activation:
        return _buildActivationSkeleton(context, theme, radius);
      case SkeletonCardVariant.history:
        return _buildHistorySkeleton(context, theme, radius);
    }
  }

  Widget _buildKpisSkeleton(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _kpiCell(context, theme, radius)),
            const SizedBox(width: 12),
            Expanded(child: _kpiCell(context, theme, radius)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _kpiCell(context, theme, radius)),
            const SizedBox(width: 12),
            Expanded(child: _kpiCell(context, theme, radius)),
          ],
        ),
      ],
    );
  }

  Widget _kpiCell(BuildContext context, SkeletonTheme theme, double radius) {
    return SkeletonLoader(
      enabled: true,
      height: 104,
      width: double.infinity,
      borderRadius: radius,
    );
  }

  Widget _buildChartSkeleton(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonLoader(
          enabled: true,
          height: 36,
          width: double.infinity,
          borderRadius: 8,
        ),
        const SizedBox(height: 8),
        SkeletonLoader(
          enabled: true,
          height: 36,
          width: double.infinity,
          borderRadius: 8,
        ),
        const SizedBox(height: 12),
        SkeletonLoader(
          enabled: true,
          height: 240,
          width: double.infinity,
          borderRadius: radius,
        ),
      ],
    );
  }

  Widget _buildBiomechanicsSkeleton(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    final collapsedHeight = 56.0;
    final stepCount = rowCount ?? 4;

    if (!isExpanded) {
      return SkeletonLoader(
        enabled: true,
        height: collapsedHeight,
        width: double.infinity,
        borderRadius: radius,
      );
    }

    final rows = <Widget>[
      SkeletonLoader(
        enabled: true,
        height: collapsedHeight,
        width: double.infinity,
        borderRadius: radius,
      ),
      const SizedBox(height: 8),
    ];

    for (var i = 0; i < stepCount; i++) {
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonLoader(
                enabled: true,
                height: 20,
                width: 28,
                borderRadius: 4,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SkeletonLoader(
                  enabled: true,
                  height: 20,
                  width: double.infinity,
                  borderRadius: 4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (stepCount > 1) {
      rows.addAll([
        const SizedBox(height: 8),
        SkeletonLoader(
          enabled: true,
          height: 36,
          width: double.infinity,
          borderRadius: 8,
        ),
        const SizedBox(height: 8),
      ]);
    } else {
      rows.add(const SizedBox(height: 8));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }

  Widget _buildActivationSkeleton(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SkeletonLoader(
              enabled: true,
              height: 16,
              width: 120,
              borderRadius: 4,
            ),
            SkeletonLoader(
              enabled: true,
              height: 16,
              width: 80,
              borderRadius: 4,
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(4)),
          child: SizedBox(
            height: 6,
            child: SkeletonLoader(
              enabled: true,
              height: 6,
              width: double.infinity,
              borderRadius: 4,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 16,
          children: List.generate(3, (index) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SkeletonLoader(
                  enabled: true,
                  height: 7,
                  width: 7,
                  borderRadius: 3.5,
                ),
                const SizedBox(width: 5),
                SkeletonLoader(
                  enabled: true,
                  height: 14,
                  width: 80,
                  borderRadius: 4,
                ),
              ],
            );
          }),
        ),
      ],
    );
  }

  Widget _buildHistorySkeleton(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    final rows = rowCount ?? 4;

    final children = <Widget>[
      Row(
        children: [
          Expanded(
            child: SkeletonLoader(
              enabled: true,
              height: 20,
              width: double.infinity,
              borderRadius: 4,
            ),
          ),
          const SizedBox(width: 8),
          SkeletonLoader(
            enabled: true,
            height: 14,
            width: 70,
            borderRadius: 4,
          ),
        ],
      ),
      const SizedBox(height: 10),
      _historyExpandedRow(context, theme, radius),
    ];

    for (var i = 1; i < rows; i++) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _historyCondensedRow(context, theme, radius),
        ),
      );
    }

    children.addAll([
      const SizedBox(height: 10),
      SkeletonLoader(
        enabled: true,
        height: 44,
        width: double.infinity,
        borderRadius: 8,
      ),
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _historyExpandedRow(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: theme.baseColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonLoader(
                enabled: true,
                height: 4,
                width: 4,
                borderRadius: 2,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: SkeletonLoader(
                  enabled: true,
                  height: 12,
                  width: double.infinity,
                  borderRadius: 4,
                ),
              ),
              const SizedBox(width: 8),
              SkeletonLoader(
                enabled: true,
                height: 14,
                width: 50,
                borderRadius: 4,
              ),
            ],
          ),
          const SizedBox(height: 1),
          SkeletonLoader(
            enabled: true,
            height: 10,
            width: 100,
            borderRadius: 4,
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
            decoration: BoxDecoration(
              color: kSurfaceContainerLowPlaceholder,
              borderRadius: const BorderRadius.all(Radius.circular(8)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSkeletonSetHeaderRow(),
                ...List.generate(1, (index) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: _buildSkeletonSetRow(isLast: true),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 3),
          SkeletonLoader(
            enabled: true,
            height: 10,
            width: 80,
            borderRadius: 4,
          ),
        ],
      ),
    );
  }

  Widget _historyCondensedRow(
    BuildContext context,
    SkeletonTheme theme,
    double radius,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: theme.baseColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonLoader(
                enabled: true,
                height: 4,
                width: 4,
                borderRadius: 2,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: SkeletonLoader(
                  enabled: true,
                  height: 12,
                  width: double.infinity,
                  borderRadius: 4,
                ),
              ),
              const SizedBox(width: 8),
              SkeletonLoader(
                enabled: true,
                height: 14,
                width: 50,
                borderRadius: 4,
              ),
            ],
          ),
          const SizedBox(height: 1),
          SkeletonLoader(
            enabled: true,
            height: 10,
            width: 100,
            borderRadius: 4,
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            decoration: BoxDecoration(
              color: kSurfaceContainerLowPlaceholder,
              borderRadius: const BorderRadius.all(Radius.circular(8)),
            ),
            child: Row(
              children: [
                SkeletonLoader(
                  enabled: true,
                  height: 10,
                  width: 10,
                  borderRadius: 5,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: SkeletonLoader(
                    enabled: true,
                    height: 10,
                    width: double.infinity,
                    borderRadius: 4,
                  ),
                ),
                SkeletonLoader(
                  enabled: true,
                  height: 10,
                  width: 70,
                  borderRadius: 4,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkeletonSetHeaderRow() {
    const headerStyle = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
      color: kOnSurfaceVariantPlaceholder,
    );
    return Container(
      padding: const EdgeInsets.only(bottom: 6),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: kSurfaceContainerHighestPlaceholder),
        ),
      ),
      child: const Row(
        children: [
          SizedBox(width: 56, child: Text('SET', style: headerStyle)),
          Expanded(
            child: Text(
              'PESO × REPS',
              textAlign: TextAlign.center,
              style: headerStyle,
            ),
          ),
          SizedBox(
            width: 44,
            child: Text('RIR', textAlign: TextAlign.center, style: headerStyle),
          ),
          SizedBox(
            width: 60,
            child: Text(
              'EST. 1RM',
              textAlign: TextAlign.right,
              style: headerStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkeletonSetRow({required bool isLast}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: isLast
          ? null
          : const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: kSurfaceContainerHighestPlaceholder),
              ),
            ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: SkeletonLoader(
              enabled: true,
              height: 14,
              width: 40,
              borderRadius: 4,
            ),
          ),
          Expanded(
            child: Center(
              child: SkeletonLoader(
                enabled: true,
                height: 14,
                width: 80,
                borderRadius: 4,
              ),
            ),
          ),
          const SizedBox(
            width: 44,
            child: Center(
              child: SkeletonLoader(
                enabled: true,
                height: 14,
                width: 30,
                borderRadius: 4,
              ),
            ),
          ),
          const SizedBox(
            width: 60,
            child: Align(
              alignment: Alignment.centerRight,
              child: SkeletonLoader(
                enabled: true,
                height: 14,
                width: 50,
                borderRadius: 4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const Color kSurfaceContainerLowPlaceholder = Color(0xFF1B1B1F);
const Color kSurfaceContainerHighestPlaceholder = Color(0xFF343538);
const Color kOnSurfaceVariantPlaceholder = Color(0xFF9E9EA7);