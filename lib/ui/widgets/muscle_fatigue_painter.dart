import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

import 'muscle_path_cache.dart';

/// Paints the interactive highlight over the anatomy base using paths owned by
/// [MusclePathCache].
///
/// The package renderer below already fills each muscle with its fatigue color
/// from its own SVG layer, so this overlay never paints fatigue: it only draws
/// the selected region. That keeps it out of the repaint path when the fatigue
/// map changes and avoids a second copy of the color scale.
class MuscleFatiguePainter extends CustomPainter {
  MuscleFatiguePainter({
    required this.paths,
    required this.viewBox,
    required this.selectedMuscles,
    required this.highlightColor,
  });

  final Map<Muscle, Path> paths;
  final Rect viewBox;
  final Set<Muscle> selectedMuscles;
  final Color highlightColor;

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
      ..isAntiAlias = true;

    for (final entry in paths.entries) {
      if (!selectedMuscles.contains(entry.key)) continue;
      paint.color = highlightColor;
      canvas.drawPath(entry.value, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(MuscleFatiguePainter oldDelegate) {
    return !identical(paths, oldDelegate.paths) ||
        viewBox != oldDelegate.viewBox ||
        !setEquals(selectedMuscles, oldDelegate.selectedMuscles) ||
        highlightColor != oldDelegate.highlightColor;
  }
}
