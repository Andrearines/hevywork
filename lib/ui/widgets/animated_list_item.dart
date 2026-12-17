import 'package:flutter/widgets.dart';

typedef AnimatedListRemovedItemBuilder = Widget Function(
  BuildContext context,
  Animation<double> animation,
);

class AnimatedListItem extends StatelessWidget {
  const AnimatedListItem({
    super.key,
    required this.index,
    required this.animation,
    required this.child,
    this.axis = Axis.vertical,
    this.slideBegin = const Offset(0, 0.3),
  });

  final int index;
  final Animation<double> animation;
  final Widget child;
  final Axis axis;
  final Offset slideBegin;

  static const Duration staggerDelay = Duration(milliseconds: 50);
  static const Duration animationDuration = Duration(milliseconds: 300);
  static const Curve animationCurve = Curves.easeOutCubic;

  double get staggerStart {
    final raw =
        index * staggerDelay.inMilliseconds / animationDuration.inMilliseconds;
    return raw.clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) {
      return FadeTransition(
        opacity: const AlwaysStoppedAnimation(1.0),
        child: SlideTransition(
          position: const AlwaysStoppedAnimation(Offset.zero),
          child: child,
        ),
      );
    }

    final staggered = CurvedAnimation(
      parent: animation,
      curve: Interval(staggerStart, 1.0, curve: animationCurve),
    );
    final begin = axis == Axis.horizontal
        ? Offset(slideBegin.dx, 0)
        : Offset(0, slideBegin.dy);

    return SlideTransition(
      position: Tween<Offset>(
        begin: begin,
        end: Offset.zero,
      ).animate(staggered),
      child: FadeTransition(opacity: staggered, child: child),
    );
  }
}
