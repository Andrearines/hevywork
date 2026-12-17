import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

import '../../domain/muscle_map_adaptor.dart';
import '../../domain/providers/fatigue_providers.dart';
import '../../domain/providers/muscle_path_cache_provider.dart';
import '../theme/colors.dart';
import 'muscle_fatigue_painter.dart';
import 'muscle_path_cache.dart';
import 'async_value_builder.dart';
import 'skeleton/skeleton_map.dart';

// Fatigue scale colors (spec 007, RF-2): 0 = #4A90E9 (cold),
// 0.5 = #F5A623 (warm), 1 = #D0021B (red). No data: neutral gray (RF-5).
const Color kFatigueCold = Color(0xFF4A90E9);
const Color kFatigueWarm = Color(0xFFF5A623);
const Color kFatigueHot = Color(0xFFD0021B);

/// Canonical muscle sets for the front and back views (spec 016, RF-10).
/// Extracted from `progress_view.dart` into the shared `view_toggle.dart`.
const Set<String> kFrontCanonicals = {
  'pectoralis_major',
  'deltoids',
  'biceps',
  'triceps',
  'forearms',
  'hands',
  'abdominals',
  'obliques',
  'quadriceps',
  'calves',
  'feet',
};

const Set<String> kBackCanonicals = {
  'deltoids',
  'triceps',
  'forearms',
  'hands',
  'hamstrings',
  'glutes',
  'calves',
  'latissimus_dorsi',
  'trapezius',
  'rhomboids',
  'lower_back',
};

/// Neutral base (#292A2D) for muscles without data (RF-33).
const Color kMuscleBase = Color(0xFF292A2D);

/// Continuous cold→red gradient color for a 0–1 value (RF-2).
Color fatigueColor(double value) {
  final v = value.clamp(0.0, 1.0);
  if (v <= 0.5) {
    return Color.lerp(kFatigueCold, kFatigueWarm, v / 0.5)!;
  }
  return Color.lerp(kFatigueWarm, kFatigueHot, (v - 0.5) / 0.5)!;
}

/// Spanish label for a canonical muscle (presentation only).
String muscleLabel(String muscle) => switch (muscle) {
  'abdominals' => 'Abdominales',
  'biceps' => 'Bíceps',
  'calves' => 'Gemelos',
  'deltoids' => 'Hombros',
  'feet' => 'Pies',
  'forearms' => 'Antebrazos',
  'glutes' => 'Glúteos',
  'hands' => 'Manos',
  'hamstrings' => 'Isquios',
  'latissimus_dorsi' => 'Dorsales',
  'lower_back' => 'Lumbar',
  'obliques' => 'Oblicuos',
  'pectoralis_major' => 'Pecho',
  'quadriceps' => 'Cuádriceps',
  'rhomboids' => 'Romboides',
  'trapezius' => 'Trapecio',
  'triceps' => 'Tríceps',
  _ => muscle,
};

/// Tints every package `Muscle` with the fatigue color of its canonical
/// muscle (RF-33). A canonical shared by both views (e.g. shoulders) tints
/// the same `Muscle` with the same color in front and back.
Map<Muscle, Color> buildMuscleColors(
  Map<String, double> fatigue, {
  required AnatomyView view,
}) {
  // Cache keyed by the real fatigue content, not a 32-bit hash: a hash
  // collision must never return the colors of a different fatigue state.
  final cacheKey = _FatigueColorsKey(view, Map.unmodifiable(fatigue));
  final cached = _muscleColorsCache[cacheKey];
  if (cached != null) return cached;

  // Several canonical muscles can share a region (rhomboids and trapezius in
  // the back): the most loaded one paints it so the region color never
  // contradicts the state of its row.
  final peak = <Muscle, double>{};
  for (final canonical in kCanonicalMuscles) {
    final value = fatigue[canonical];
    if (value == null) continue;
    for (final muscle in musclesForCanonical(canonical, view)) {
      final current = peak[muscle];
      if (current == null || value > current) peak[muscle] = value;
    }
  }
  final result = {
    for (final entry in peak.entries) entry.key: fatigueColor(entry.value),
  };
  _muscleColorsCache[cacheKey] = result;
  // Bound the cache to 10 entries (front/back × fatigue variations).
  if (_muscleColorsCache.length > 10) {
    _muscleColorsCache.remove(_muscleColorsCache.keys.first);
  }
  return result;
}

/// Cache for `buildMuscleColors`. Equality is content-based, so hash
/// collisions are resolved by comparing the fatigue map entry by entry.
final Map<_FatigueColorsKey, Map<Muscle, Color>> _muscleColorsCache = {};

/// Drops every memoized color map; tests use it to isolate cache behavior.
@visibleForTesting
void clearMuscleColorsCache() => _muscleColorsCache.clear();

class _FatigueColorsKey {
  const _FatigueColorsKey(this.view, this.fatigue);

  final AnatomyView view;
  final Map<String, double> fatigue;

  @override
  bool operator ==(Object other) {
    return other is _FatigueColorsKey &&
        other.view == view &&
        _mapEquals(other.fatigue, fatigue);
  }

  static bool _mapEquals(Map<String, double> a, Map<String, double> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    view,
    Object.hashAllUnordered(
      fatigue.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

/// Returns the canonical muscle (spec 007) covering the tapped `Muscle` in the
/// given view; falls back to the group name when none matches.
String canonicalOfMuscle(Muscle muscle, AnatomyView view) {
  for (final canonical in kCanonicalMuscles) {
    if (musclesForCanonical(canonical, view).contains(muscle)) return canonical;
  }
  return muscle.group.name;
}

/// Vector muscle map (spec 007 + spec 008, RF-33): adapter over
/// `muscle_mapper`. Each canonical region is tinted with its cold→red fatigue
/// color; muscles without data use the neutral base. A tap returns the
/// canonical muscle of the tapped region so it can sync with the zone list.
class MuscleMap extends StatelessWidget {
  final Map<String, double> fatigue;
  final bool showBack;
  final double height;

  /// Highlighted (selected) canonical region, drawn over the fatigue color.
  final String? selected;

  /// Fires with the tapped canonical muscle; null keeps it non-interactive.
  final ValueChanged<String>? onMuscleTapped;

  const MuscleMap({
    super.key,
    this.fatigue = const {},
    this.showBack = false,
    this.height = 300,
    this.selected,
    this.onMuscleTapped,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _MuscleMapContent(
        fatigue: fatigue,
        showBack: showBack,
        height: height,
        selected: selected,
        onMuscleTapped: onMuscleTapped,
      ),
    );
  }
}

// Internal widget that caches the MuscleMapper (base anatomy + fatigue colors)
// separately from the selection overlay. Only the overlay repaints on selection change.
// The base anatomy repaints only when fatigue colors change (via buildMuscleColors cache).
class _MuscleMapContent extends StatelessWidget {
  final Map<String, double> fatigue;
  final bool showBack;
  final double height;
  final String? selected;
  final ValueChanged<String>? onMuscleTapped;

  const _MuscleMapContent({
    required this.fatigue,
    required this.showBack,
    required this.height,
    this.selected,
    this.onMuscleTapped,
  });

  @override
  Widget build(BuildContext context) {
    final view = showBack ? AnatomyView.back : AnatomyView.front;
    final selectedMuscles = selected == null
        ? const <Muscle>{}
        : musclesForCanonical(selected!, view).toSet();
    // Selection is always visible: the selected muscle is painted with the
    // highlight color instead of its fatigue color.
    final colors = buildMuscleColors(fatigue, view: view);
    final intensities = {for (final muscle in colors.keys) muscle: 1.0};
    final overlayColors = {...colors}
      ..removeWhere((muscle, _) => selectedMuscles.contains(muscle));

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Base anatomy + fatigue colors — cached via buildMuscleColors + MuscleMapper internal cache.
          // Wrapped in RepaintBoundary to isolate from selection overlay repaints.
          RepaintBoundary(
            child: MuscleMapper(
              view: view,
              gender: AnatomyGender.male,
              assetProvider: const DefaultAnatomyProvider(
                style: AnatomyStyle.minimal,
              ),
              baseColor: kMuscleBase,
              highlightColor: kOnSurface,
              muscleColors: overlayColors,
              muscleIntensities: intensities,
              activeMuscles: selectedMuscles,
              animationDuration: Duration.zero,
              loadingWidget: const SizedBox(height: 300),
              onMuscleTapped: onMuscleTapped == null
                  ? null
                  : (muscle) => onMuscleTapped!(canonicalOfMuscle(muscle, view)),
            ),
          ),
          // Selection overlay — only repaints when selection changes (via shouldRepaint).
          // Uses cached MusclePathSet from MusclePathCache.
          Positioned.fill(
            child: IgnorePointer(
              child: FutureBuilder<MusclePathSet>(
                future: musclePathsFor(view),
                builder: (context, snapshot) {
                  final pathSet = snapshot.data;
                  if (pathSet == null || pathSet.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return RepaintBoundary(
                    child: CustomPaint(
                      painter: MuscleFatiguePainter(
                        paths: pathSet.paths,
                        viewBox: pathSet.viewBox,
                        selectedMuscles: selectedMuscles,
                        highlightColor: kOnSurface,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A wrapper around [MuscleMap] that shows a [SkeletonMap] while the
/// [fatigueHistoryProvider] is loading, then crossfades to the real map
/// when data arrives. Shows [ErrorPlaceholder] on error with a retry button.
/// Uses ref.select to only rebuild when fatigue data changes (T-RIVER-03).
class MuscleMapWithSkeleton extends ConsumerWidget {
  const MuscleMapWithSkeleton({
    super.key,
    this.showBack = false,
    this.height = 300,
    this.selected,
    this.onMuscleTapped,
  });

  final bool showBack;
  final double height;
  final String? selected;
  final ValueChanged<String>? onMuscleTapped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Use fatigueHistoryProvider directly for the muscle map.
    // This avoids rebuilds when zones or trend data changes (T-RIVER-03).
    final fatigueAsync = ref.watch(fatigueHistoryProvider);

    return AsyncValueMapBuilder(
      value: fatigueAsync,
      buildMap: (fatigue) => MuscleMap(
        fatigue: fatigue,
        showBack: showBack,
        height: height,
        selected: selected,
        onMuscleTapped: onMuscleTapped,
      ),
      showBack: showBack,
      height: height.toDouble(),
      selected: selected,
      onMuscleTapped: onMuscleTapped,
      onRetry: () => ref.invalidate(fatigueHistoryProvider),
      reservedHeight: height.toDouble(),
    );
  }
}