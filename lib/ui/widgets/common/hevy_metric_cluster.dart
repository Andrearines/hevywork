import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';

/// Unified metric cluster for displaying KPIs in a responsive grid
class HevyMetricCluster extends StatelessWidget {
  const HevyMetricCluster({
    super.key,
    required this.metrics,
    this.columns,
    this.progresses,
    this.spacing,
    this.runSpacing,
  });

  final List<HevyMetric> metrics;
  final int? columns;
  final List<double?>? progresses;
  final double? spacing;
  final double? runSpacing;

  @override
  Widget build(BuildContext context) {
    final perRow = columns ?? (metrics.length > 3 ? 2 : metrics.length);
    final effectiveSpacing = spacing ?? DesignTokens.spaceMd;
    final effectiveRunSpacing = runSpacing ?? DesignTokens.spaceMd;

    final rows = <List<HevyMetric>>[];
    for (var i = 0; i < metrics.length; i += perRow) {
      rows.add(
        metrics.sublist(
          i,
          i + perRow > metrics.length ? metrics.length : i + perRow,
        ),
      );
    }

    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) SizedBox(height: effectiveRunSpacing),
          Row(
            children: [
              for (var i = 0; i < rows[r].length; i++) ...[
                if (i > 0) SizedBox(width: effectiveSpacing),
                Expanded(
                  child: _MetricTile(
                    metric: rows[r][i],
                    progress: progresses == null
                        ? null
                        : progresses![r * perRow + i],
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.metric,
    this.progress,
  });

  final HevyMetric metric;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: DesignTokens.cardPaddingSm,
        horizontal: DesignTokens.spaceMd,
      ),
      decoration: BoxDecoration(
        color: DesignTokens.surfaceContainerLow,
        borderRadius: BorderRadius.circular(DesignTokens.roundedLg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            metric.value,
            style: textTheme.headlineSmall?.copyWith(
              color: DesignTokens.onSurface,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: DesignTokens.spaceXs),
          Text(
            metric.label,
            style: textTheme.labelMedium?.copyWith(
              color: DesignTokens.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (progress != null) ...[
            const SizedBox(height: DesignTokens.spaceSm),
            _ProgressBar(value: progress!),
          ],
        ],
      ),
    );
  }
}

/// Progress bar for metrics
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final target = value.clamp(0.0, 1.0).toDouble();

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? target : 0.0, end: target),
      duration: reduceMotion ? Duration.zero : DesignTokens.durationProgress,
      curve: DesignTokens.curveStandard,
      builder: (context, fraction, _) => ClipRRect(
        borderRadius: BorderRadius.circular(DesignTokens.roundedFull),
        child: Container(
          height: 4,
          color: DesignTokens.surfaceContainerHighest,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fraction,
            heightFactor: 1,
            child: Container(color: DesignTokens.primary),
          ),
        ),
      ),
    );
  }
}

/// Individual metric data class
class HevyMetric {
  const HevyMetric({
    required this.label,
    required this.value,
    this.unit,
    this.subtitle,
    this.chip,
    this.isPrimary = false,
  });

  final String label;
  final String value;
  final String? unit;
  final String? subtitle;
  final String? chip;
  final bool isPrimary;
}