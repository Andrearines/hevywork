import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/ui/widgets/muscle_fatigue_painter.dart';
import 'package:hevywork/ui/widgets/muscle_path_cache.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parseSvgPathData', () {
    test('builds a closed path from absolute commands', () {
      final path = parseSvgPathData('M0,0 L10,0 L10,10 Z');
      expect(path.getBounds(), const Rect.fromLTRB(0, 0, 10, 10));
      expect(path.contains(const Offset(5, 5)), isTrue);
    });

    test('handles relative curves without throwing', () {
      final path = parseSvgPathData(
        'M0,0 c1,1 2,2 3,3 s1,1 2,2 q1,0 2,0 t1,0 z',
      );
      expect(path.getBounds().isEmpty, isFalse);
    });

    test('rejects unsupported arc commands instead of looping', () {
      expect(
        () => parseSvgPathData('M0,0 A10,10 0 0 1 5,5'),
        throwsFormatException,
      );
    });

    test('rejects a number that trails a close command', () {
      expect(() => parseSvgPathData('M0,0 L1,1 Z 2,2'), throwsFormatException);
    });
  });

  group('MusclePathCache', () {
    test('caches the front anatomy with muscle geometry', () async {
      final cache = MusclePathCache();
      final front = await cache.forView(AnatomyView.front);

      expect(front.isEmpty, isFalse);
      expect(front.viewBox.width, greaterThan(0));
      expect(front.viewBox.height, greaterThan(0));
      expect(front.paths.containsKey(Muscle.upperPectoralis), isTrue);
      expect(front.paths.containsKey(Muscle.lats), isFalse);
      expect(front.paths[Muscle.upperPectoralis]!.getBounds().isEmpty, isFalse);
    });

    test('caches the back anatomy with muscle geometry', () async {
      final cache = MusclePathCache();
      final back = await cache.forView(AnatomyView.back);

      expect(back.isEmpty, isFalse);
      expect(back.paths.containsKey(Muscle.lats), isTrue);
      expect(back.paths.containsKey(Muscle.upperPectoralis), isFalse);
    });

    test('returns the same parsed set for repeated lookups', () async {
      final cache = MusclePathCache();
      final first = await cache.forView(AnatomyView.front);
      final second = await cache.forView(AnatomyView.front);

      expect(identical(first, second), isTrue);
    });
  });

  group('MuscleFatiguePainter.shouldRepaint', () {
    late Map<Muscle, Path> paths;
    late Rect viewBox;

    setUp(() async {
      final set = await MusclePathCache().forView(AnatomyView.front);
      paths = set.paths;
      viewBox = set.viewBox;
    });

    MuscleFatiguePainter painter({
      Set<Muscle> selected = const {},
      Map<Muscle, Path>? customPaths,
    }) {
      return MuscleFatiguePainter(
        paths: customPaths ?? paths,
        viewBox: viewBox,
        selectedMuscles: selected,
        highlightColor: Colors.white,
      );
    }

    test('does not repaint when paths and selection are unchanged', () {
      final a = painter(selected: const {Muscle.upperPectoralis});
      final b = painter(selected: const {Muscle.upperPectoralis});

      expect(a.shouldRepaint(b), isFalse);
    });

    test('repaints when the selection changes', () {
      final a = painter(selected: const {});
      final b = painter(selected: const {Muscle.upperPectoralis});

      expect(a.shouldRepaint(b), isTrue);
    });

    test('repaints when the cached path set is replaced', () {
      final a = painter();
      final b = painter(customPaths: {Muscle.lats: Path()});

      expect(a.shouldRepaint(b), isTrue);
    });
  });
}
