import 'package:flutter/material.dart';

import 'skeleton_theme.dart';

class SkeletonLoader extends StatelessWidget {
  const SkeletonLoader({
    super.key,
    required this.enabled,
    this.child,
    this.height,
    this.width,
    this.borderRadius,
  });

  final bool enabled;
  final Widget? child;
  final double? height;
  final double? width;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return child ?? SizedBox(width: width, height: height);
    }

    final theme = SkeletonTheme.of(context);
    final radius = BorderRadius.circular(borderRadius ?? theme.borderRadius);
    final shape = _SkeletonShape(
      width: width,
      height: height,
      borderRadius: radius,
      color: theme.baseColor,
    );

    // Safely check for reduced motion without throwing if no MediaQuery ancestor
    final mediaQuery = MediaQuery.maybeOf(context);
    final disableAnimations = mediaQuery?.disableAnimations ?? false;
    // Debug print
    // print('SkeletonLoader: mediaQuery=$mediaQuery, disableAnimations=$disableAnimations');
    if (disableAnimations) return shape;

    return SkeletonShimmer(
      duration: theme.shimmerDuration,
      baseColor: theme.baseColor,
      highlightColor: theme.highlightColor,
      borderRadius: radius,
      width: width,
      height: height,
    );
  }
}

class _SkeletonShape extends StatelessWidget {
  const _SkeletonShape({
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.color,
  });

  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: ColoredBox(color: color),
      ),
    );
  }
}

class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({
    super.key,
    required this.duration,
    required this.baseColor,
    required this.highlightColor,
    required this.borderRadius,
    this.width,
    this.height,
  });

  final Duration duration;
  final Color baseColor;
  final Color highlightColor;
  final BorderRadius borderRadius;
  final double? width;
  final double? height;

  @override
  SkeletonShimmerState createState() => SkeletonShimmerState();
}

class SkeletonShimmerState extends State<SkeletonShimmer>
    with TickerProviderStateMixin {
  late final AnimationController controller;
  late final CurvedAnimation curve;
  bool _initialized = false;

  LinearGradient get gradient => LinearGradient(
    colors: [widget.baseColor, widget.highlightColor, widget.baseColor],
    begin: Alignment(curve.value * 2 - 1, 0),
    end: Alignment(curve.value * 2, 0),
  );

  @override
  void initState() {
    super.initState();
    controller = AnimationController(vsync: this, duration: widget.duration);
    curve = CurvedAnimation(parent: controller, curve: Curves.easeInOut);
    // Don't check MediaQuery here - do it in didChangeDependencies
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final mediaQuery = MediaQuery.maybeOf(context);
      if (mediaQuery?.disableAnimations != true) {
        controller.repeat(reverse: true);
      }
    }
  }

  @override
  void didUpdateWidget(covariant SkeletonShimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      controller.duration = widget.duration;
    }
    // Re-check reduced motion on update
    final mediaQuery = MediaQuery.maybeOf(context);
    if (mediaQuery?.disableAnimations == true) {
      controller.stop(canceled: true);
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    // Cancel the ticker immediately to avoid notifying listeners after dispose
    controller.stop(canceled: true);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: curve,
      builder: (context, _) {
        return ShaderMask(
          shaderCallback: (bounds) => gradient.createShader(bounds),
          blendMode: BlendMode.srcIn,
          child: ClipRRect(
            borderRadius: widget.borderRadius,
            child: SizedBox(
              width: widget.width,
              height: widget.height,
              child: const ColoredBox(color: Colors.white),
            ),
          ),
        );
      },
    );
  }
}
