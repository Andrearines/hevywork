import 'package:flutter/material.dart';

import 'error_placeholder.dart';
import 'skeleton_card.dart';
import 'skeleton_list.dart';
import 'skeleton_loader.dart';
import 'skeleton_map.dart';
import 'skeleton_table.dart';
import 'skeleton_theme.dart';

/// A composite skeleton placeholder that matches the exact 1:1 geometry of
/// [LiveWorkoutView] content during loading.
///
/// Composes:
/// - [SkeletonCard] per exercise (name + sets table)
/// - [SkeletonTable] with workoutSets preset for sets
/// - [SkeletonMap] miniature (150dp height)
/// - [SkeletonList] for fatigue pills (horizontal, item height 28dp)
///
/// All parts use shimmer animation from [SkeletonTheme] and respect
/// [MediaQueryData.disableAnimations] (prefersReducedMotion).
class SkeletonLiveWorkout extends StatelessWidget {
  const SkeletonLiveWorkout({
    super.key,
    this.enabled = true,
    this.exerciseCount = 3,
    this.setCountPerExercise = 4,
    this.showMap = true,
    this.showFatiguePills = true,
    this.mapHeight = 150,
  });

  final bool enabled;
  final int exerciseCount;
  final int setCountPerExercise;
  final bool showMap;
  final bool showFatiguePills;
  final double mapHeight;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final spacing = theme.spacing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Summary strip skeleton (session header)
        _buildSummaryStripSkeleton(context, theme),
        const SizedBox(height: 16),

        // Progression strip skeleton
        _buildProgressionStripSkeleton(context, theme),
        const SizedBox(height: 16),

        // Fatigue section skeleton (includes map + pills + table)
        if (showMap || showFatiguePills) ...[
          _buildFatigueSectionSkeleton(context, theme),
          const SizedBox(height: 16),
        ],

        // Exercise cards list
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: exerciseCount,
          separatorBuilder: (_, __) => SizedBox(height: spacing),
          itemBuilder: (context, index) {
            return _buildExerciseCardSkeleton(context, theme, index);
          },
        ),

        // Bottom padding for FAB/rest pill
        const SizedBox(height: 100),
      ],
    );
  }

  Widget _buildSummaryStripSkeleton(BuildContext context, SkeletonTheme theme) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: theme.baseColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.baseColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonLoader(
                      enabled: true,
                      height: 14,
                      width: 120,
                      borderRadius: 4,
                    ),
                    const SizedBox(height: 4),
                    SkeletonLoader(
                      enabled: true,
                      height: 20,
                      width: 200,
                      borderRadius: 4,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SkeletonLoader(
                enabled: true,
                height: 32,
                width: 80,
                borderRadius: 16,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _metricSkeleton(context, theme),
              ),
              Expanded(
                child: _metricSkeleton(context, theme),
              ),
              Expanded(
                child: _metricSkeleton(context, theme),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SkeletonLoader(
            enabled: true,
            height: 44,
            width: 150,
            borderRadius: 8,
          ),
        ],
      ),
    );
  }

  Widget _metricSkeleton(BuildContext context, SkeletonTheme theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonLoader(
          enabled: true,
          height: 12,
          width: 60,
          borderRadius: 4,
        ),
        const SizedBox(height: 2),
        SkeletonLoader(
          enabled: true,
          height: 20,
          width: 80,
          borderRadius: 4,
        ),
      ],
    );
  }

  Widget _buildProgressionStripSkeleton(BuildContext context, SkeletonTheme theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: theme.baseColor,
        border: Border(
          bottom: BorderSide(color: theme.baseColor),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SkeletonLoader(
            enabled: true,
            height: 18,
            width: 18,
            borderRadius: 9,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SkeletonLoader(
              enabled: true,
              height: 14,
              width: double.infinity,
              borderRadius: 4,
            ),
          ),
          SkeletonLoader(
            enabled: true,
            height: 32,
            width: 70,
            borderRadius: 8,
          ),
        ],
      ),
    );
  }

  Widget _buildFatigueSectionSkeleton(BuildContext context, SkeletonTheme theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        SizedBox(
          height: 48,
          child: Row(
            children: [
              Expanded(
                child: SkeletonLoader(
                  enabled: true,
                  height: 20,
                  width: 160,
                  borderRadius: 4,
                ),
              ),
              const SizedBox(width: 8),
              SkeletonLoader(
                enabled: true,
                height: 32,
                width: 60,
                borderRadius: 16,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Miniature map
        if (showMap)
          SkeletonMap(
            enabled: true,
            height: mapHeight,
            borderRadius: theme.borderRadius,
          ),
        if (showMap && showFatiguePills) const SizedBox(height: 8),
        // Fatigue pills (horizontal list)
        if (showFatiguePills)
          SizedBox(
            height: 36,
            child: SkeletonList(
              itemCount: 6,
              itemHeight: 28,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              spacing: 8,
              itemBuilder: (context, index) {
                return SkeletonLoader(
                  enabled: true,
                  height: 28,
                  width: 100,
                  borderRadius: 14,
                );
              },
            ),
          ),
        if (showFatiguePills) const SizedBox(height: 16),
        // Zone table skeleton
        SkeletonTable(
          columns: SkeletonTablePresets.fatigueZones,
          rowCount: 4,
          rowHeight: 48,
          headerHeight: 28,
          enabled: true,
        ),
        const SizedBox(height: 16),
        // Volume + Trend charts skeleton
        Row(
          children: [
            Expanded(
              child: SkeletonLoader(
                enabled: true,
                height: 120,
                width: double.infinity,
                borderRadius: theme.borderRadius,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SkeletonLoader(
                enabled: true,
                height: 120,
                width: double.infinity,
                borderRadius: theme.borderRadius,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExerciseCardSkeleton(
    BuildContext context,
    SkeletonTheme theme,
    int index,
  ) {
    final isFirst = index == 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.baseColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.baseColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Exercise header: thumb + name + chips + 1RM
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonLoader(
                enabled: true,
                height: 44,
                width: 44,
                borderRadius: 8,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Exercise chips
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: List.generate(3, (i) {
                        return SkeletonLoader(
                          enabled: true,
                          height: 20,
                          width: 60,
                          borderRadius: 10,
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    // Exercise name
                    SkeletonLoader(
                      enabled: true,
                      height: 24,
                      width: 200,
                      borderRadius: 4,
                    ),
                    const SizedBox(height: 4),
                    // 1RM estimated
                    SkeletonLoader(
                      enabled: true,
                      height: 14,
                      width: 180,
                      borderRadius: 4,
                    ),
                  ],
                ),
              ),
              if (!isFirst)
                SkeletonLoader(
                  enabled: true,
                  height: 36,
                  width: 36,
                  borderRadius: 18,
                ),
              SkeletonLoader(
                enabled: true,
                height: 36,
                width: 36,
                borderRadius: 18,
              ),
            ],
          ),
          // Rest pill skeleton (only for first/expanded)
          if (isFirst) ...[
            const SizedBox(height: 8),
            SkeletonLoader(
              enabled: true,
              height: 48,
              width: double.infinity,
              borderRadius: 8,
            ),
          ],
          // Previous session pill
          const SizedBox(height: 8),
          SkeletonLoader(
            enabled: true,
            height: 48,
            width: double.infinity,
            borderRadius: 8,
          ),
          const SizedBox(height: 10),
          // Set type chips
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(4, (i) {
              return SkeletonLoader(
                enabled: true,
                height: 28,
                width: 80,
                borderRadius: 14,
              );
            }),
          ),
          const SizedBox(height: 12),
          // Sets table skeleton
          SkeletonTable(
            columns: SkeletonTablePresets.workoutSets,
            rowCount: setCountPerExercise + 1, // +1 for new row
            rowHeight: 48,
            headerHeight: 28,
            columnWidths: SkeletonTablePresets.workoutSetsWidths,
            columnSpacing: 6,
            trailingWidth: 32,
            enabled: true,
          ),
        ],
      ),
    );
  }
}

/// Cross-fade wrapper for LiveWorkoutView that handles loading, data, and error
/// states with a single 200ms AnimatedCrossFade.
class SkeletonLiveWorkoutCrossFade extends StatelessWidget {
  const SkeletonLiveWorkoutCrossFade({
    super.key,
    required this.content,
    this.isLoading = false,
    this.error,
    this.onRetry,
    this.errorMessage = 'Error cargando la sesión',
    this.exerciseCount = 3,
    this.setCountPerExercise = 4,
    this.showMap = true,
    this.showFatiguePills = true,
    this.mapHeight = 150,
  });

  final Widget content;
  final bool isLoading;
  final Object? error;
  final VoidCallback? onRetry;
  final String errorMessage;
  final int exerciseCount;
  final int setCountPerExercise;
  final bool showMap;
  final bool showFatiguePills;
  final double mapHeight;

  double get _reservedHeight {
    // Approximate reserved height to prevent layout shift - generous to avoid overflow
    // Summary strip: ~300
    // Progression strip: ~100
    // Fatigue section: ~600 (map 150 + pills 36 + table ~300 + charts 120 + spacing)
    // Exercise cards: ~700 each * exerciseCount
    // Bottom padding: 200
    return 300.0 +
        100.0 +
        (showMap || showFatiguePills ? 600.0 : 0.0) +
        (exerciseCount * 700.0) +
        200.0;
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.of(context).disableAnimations;

    final skeleton = SizedBox(
      height: _reservedHeight,
      child: SkeletonLiveWorkout(
        enabled: true,
        exerciseCount: exerciseCount,
        setCountPerExercise: setCountPerExercise,
        showMap: showMap,
        showFatiguePills: showFatiguePills,
        mapHeight: mapHeight,
      ),
    );

    Widget secondChild;
    if (error != null) {
      secondChild = SizedBox(
        height: _reservedHeight,
        child: ErrorPlaceholder(
          message: errorMessage,
          onRetry: onRetry,
        ),
      );
    } else {
      secondChild = SizedBox(
        height: _reservedHeight,
        child: content,
      );
    }

    if (disableAnimations) {
      return isLoading ? skeleton : secondChild;
    }

    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 200),
      firstCurve: Curves.easeInOutCubic,
      secondCurve: Curves.easeInOutCubic,
      sizeCurve: Curves.easeInOutCubic,
      crossFadeState: isLoading
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      firstChild: skeleton,
      secondChild: secondChild,
    );
  }
}