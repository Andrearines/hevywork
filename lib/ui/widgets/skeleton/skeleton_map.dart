import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

import 'skeleton_theme.dart';
import '../../widgets/muscle_map.dart';
import '../../widgets/muscle_path_cache.dart';
import '../../../domain/providers/muscle_path_cache_provider.dart';

/// A skeleton placeholder that matches the exact 1:1 geometry of [MuscleMap].
///
/// Draws a gray vector silhouette using the shared [musclePathCache] paths
/// without fatigue (raw paths, no tint), plus gray fatigue pills at standard
/// positions (center of each muscle zone) with animated shimmer. When
/// [prefersReducedMotion] is true, renders the silhouette and pills statically
/// without animation.
class SkeletonMap extends ConsumerStatefulWidget {
  const SkeletonMap({
    super.key,
    this.enabled = true,
    this.showBack = false,
    this.height = 300,
    this.borderRadius,
  });

  final bool enabled;
  final bool showBack;
  final double height;
  final double? borderRadius;

  @override
  ConsumerState<SkeletonMap> createState() => SkeletonMapState();
}

/// State for [SkeletonMap], exposed for testing.
class SkeletonMapState extends ConsumerState<SkeletonMap> with TickerProviderStateMixin {
  MusclePathSet? _pathSet;
  bool _loadingPaths = true;

  // Standard pill positions for each canonical muscle (center of zone).
  // These are computed from the path bounds at runtime.
  Map<Muscle, Offset>? _pillPositions;

  // Animation controller for shimmer
  late final AnimationController _shimmerController;
  late final CurvedAnimation _shimmerCurve;

  // Cached prefersReducedMotion value to avoid MediaQuery in initState
  bool _disableAnimations = false;

  /// Whether the shimmer animation is currently running.
  /// Exposed for testing to verify reduced motion behavior.
  @visibleForTesting
  bool get isAnimating => _shimmerController.isAnimating;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    _shimmerCurve = CurvedAnimation(parent: _shimmerController, curve: Curves.easeInOut);
    _loadPaths();
  }

  Future<void> _loadPaths() async {
    final view = widget.showBack ? AnatomyView.back : AnatomyView.front;
    final pathSet = await musclePathCache.forView(view);
    if (!mounted) return;
    setState(() {
      _pathSet = pathSet;
      _loadingPaths = false;
      _computePillPositions();
    });
    // Start shimmer animation if not disabled
    if (!_disableAnimations && !_shimmerController.isAnimating) {
      _shimmerController.repeat(reverse: true);
    }
  }

  void _computePillPositions() {
    if (_pathSet == null) return;
    final positions = <Muscle, Offset>{};
    for (final entry in _pathSet!.paths.entries) {
      final bounds = entry.value.getBounds();
      if (!bounds.isEmpty) {
        // Center of the muscle path bounds
        positions[entry.key] = Offset(
          bounds.center.dx,
          bounds.center.dy,
        );
      }
    }
    _pillPositions = positions;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Use maybeOf to avoid asserting when MediaQuery is not available
    final mediaQuery = MediaQuery.maybeOf(context);
    final disableAnimations = mediaQuery?.disableAnimations ?? false;

    if (disableAnimations != _disableAnimations) {
      _disableAnimations = disableAnimations;
      if (_disableAnimations) {
        _shimmerController.stop();
      } else if (!_shimmerController.isAnimating && !_loadingPaths && _pathSet != null) {
        _shimmerController.repeat(reverse: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || _loadingPaths || _pathSet == null || _pillPositions == null) {
      return SizedBox(
        height: widget.height,
        width: double.infinity,
        child: const Center(child: SizedBox.shrink()),
      );
    }

    final theme = SkeletonTheme.of(context);
    final disableAnimations = _disableAnimations;

    final view = widget.showBack ? AnatomyView.back : AnatomyView.front;

    // Silhouette color: base surface-low gray
    final silhouetteColor = theme.baseColor;
    // Pill color: same base color
    final pillColor = theme.baseColor;

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Vector silhouette - draws raw paths without fatigue tint
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _SkeletonSilhouettePainter(
                  paths: _pathSet!.paths,
                  viewBox: _pathSet!.viewBox,
                  color: silhouetteColor,
                ),
              ),
            ),
          ),
          // Fatigue pills at standard positions (center of each muscle zone)
          // Using a single CustomPainter for all pills to avoid LayoutBuilder issues
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: disableAnimations ? const AlwaysStoppedAnimation(0.0) : _shimmerCurve,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _SkeletonPillsPainter(
                      pillPositions: _pillPositions!,
                      viewBox: _pathSet!.viewBox,
                      view: view,
                      color: pillColor,
                      highlightColor: theme.highlightColor,
                      shimmerValue: disableAnimations ? 0.0 : _shimmerCurve.value,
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

  @override
  void dispose() {
    _shimmerController.stop();
    _shimmerController.dispose();
    super.dispose();
  }
}

/// Paints the gray vector silhouette using raw paths from MusclePathCache.
class _SkeletonSilhouettePainter extends CustomPainter {
  _SkeletonSilhouettePainter({
    required this.paths,
    required this.viewBox,
    required this.color,
  });

  final Map<Muscle, Path> paths;
  final Rect viewBox;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (paths.isEmpty || size.isEmpty) return;

    final scale = containScale(size, viewBox);
    final offset = containOffset(size, viewBox);

    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..color = color
      ..isAntiAlias = true;

    for (final path in paths.values) {
      canvas.drawPath(path, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkeletonSilhouettePainter oldDelegate) {
    return !identical(paths, oldDelegate.paths) ||
        viewBox != oldDelegate.viewBox ||
        color != oldDelegate.color;
  }
}

/// Paints the fatigue pills with shimmer animation.
class _SkeletonPillsPainter extends CustomPainter {
  _SkeletonPillsPainter({
    required this.pillPositions,
    required this.viewBox,
    required this.view,
    required this.color,
    required this.highlightColor,
    required this.shimmerValue,
  });

  final Map<Muscle, Offset> pillPositions;
  final Rect viewBox;
  final AnatomyView view;
  final Color color;
  final Color highlightColor;
  final double shimmerValue;

  @override
  void paint(Canvas canvas, Size size) {
    if (pillPositions.isEmpty || size.isEmpty) return;

    final scale = containScale(size, viewBox);
    final offset = containOffset(size, viewBox);

    final canonicals = view == AnatomyView.front ? kFrontCanonicals : kBackCanonicals;

    for (final entry in pillPositions.entries) {
      final muscle = entry.key;
      if (!canonicals.contains(canonicalOfMuscle(muscle, view))) continue;

      final localPos = entry.value;
      final screenPos = Offset(
        offset.dx + localPos.dx * scale,
        offset.dy + localPos.dy * scale,
      );

      final pillRect = Rect.fromCenter(
        center: screenPos,
        width: 40,
        height: 24,
      );

      // Draw pill with shimmer gradient
      final gradient = LinearGradient(
        colors: [color, highlightColor, color],
        begin: Alignment(shimmerValue * 2 - 1, 0),
        end: Alignment(shimmerValue * 2, 0),
      );

      final paint = Paint()
        ..style = PaintingStyle.fill
        ..shader = gradient.createShader(pillRect)
        ..isAntiAlias = true;

      final radius = Radius.circular(12);
      final rrect = RRect.fromRectAndCorners(
        pillRect,
        topLeft: radius,
        topRight: radius,
        bottomLeft: radius,
        bottomRight: radius,
      );

      canvas.drawRRect(rrect, paint);
    }
  }

  @override
  bool shouldRepaint(_SkeletonPillsPainter oldDelegate) {
    return !identical(pillPositions, oldDelegate.pillPositions) ||
        viewBox != oldDelegate.viewBox ||
        view != oldDelegate.view ||
        color != oldDelegate.color ||
        highlightColor != oldDelegate.highlightColor ||
        shimmerValue != oldDelegate.shimmerValue;
  }
}