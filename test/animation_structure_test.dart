import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/domain/providers/muscle_path_cache_provider.dart';
import 'package:hevywork/ui/widgets/exercise_thumb.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart';
import 'package:hevywork/ui/widgets/fatigue_trend_chart.dart';
import 'package:hevywork/ui/widgets/zone_volume_chart.dart';
import 'package:hevywork/ui/widgets/exercise_progress_chart.dart';
import 'package:hevywork/ui/widgets/chart_enums.dart';
import 'package:hevywork/domain/exercise_stats.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

/// Requires a `RepaintBoundary` owned by [widget] (a descendant of it, never
/// the ambient `ModalScope` boundary) that wraps [content]. Removing the
/// widget's own boundary leaves only boundaries outside its subtree, so this
/// assertion fails.
void expectOwnRepaintBoundary({
  required Finder widget,
  required Finder content,
  required String reason,
}) {
  final insideWidget = find.descendant(
    of: widget,
    matching: find.byType(RepaintBoundary),
  );
  final owned = insideWidget.evaluate().toSet();
  expect(owned, isNotEmpty, reason: '$reason: no RepaintBoundary in subtree');

  final wrapping = find
      .ancestor(of: content, matching: find.byType(RepaintBoundary))
      .evaluate()
      .where(owned.contains);
  expect(wrapping, isNotEmpty, reason: '$reason: nothing wraps the content');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    disposeMusclePathCache();
    clearMuscleColorsCache();
  });

  group('MuscleMap', () {
    Future<void> pumpMap(
      WidgetTester tester, {
      Map<String, double> fatigue = const {
        'pectoralis_major': 0.8,
        'deltoids': 0.6,
        'biceps': 0.4,
      },
      bool showBack = false,
      String? selected,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: MuscleMap(
              fatigue: fatigue,
              showBack: showBack,
              selected: selected,
              height: 300,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'mantiene el estado y la caché del mapa entre actualizaciones',
      (tester) async {
        await pumpMap(tester);

        final mapper = find.byType(MuscleMapper);
        final initialState = tester.state(mapper);
        expect(tester.widget<MuscleMapper>(mapper).key, isNull);
        expectOwnRepaintBoundary(
          widget: find.byType(MuscleMap),
          content: mapper,
          reason: 'MuscleMap',
        );

        await pumpMap(
          tester,
          fatigue: const {'pectoralis_major': 0.2, 'deltoids': 0.9},
          selected: 'deltoids',
        );
        expect(tester.state(mapper), same(initialState));

        await pumpMap(tester, showBack: true, selected: 'deltoids');
        expect(tester.state(mapper), same(initialState));
        expect(tester.widget<MuscleMapper>(mapper).view, AnatomyView.back);
        expect(
          tester.widget<MuscleMapper>(mapper).animationDuration,
          Duration.zero,
        );
      },
    );

    testWidgets('RepaintBoundary envuelve MuscleMapper', (tester) async {
      await pumpMap(tester);

      expectOwnRepaintBoundary(
        widget: find.byType(MuscleMap),
        content: find.byType(MuscleMapper),
        reason: 'MuscleMap',
      );
    });
  });

  group('ExerciseThumb', () {
    testWidgets('RepaintBoundary envuelve la miniatura', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ExerciseThumb(
              exercise: Exercise(
                id: 'test-1',
                name: 'Test Exercise',
                bodyPart: 'chest',
                equipment: 'barbell',
                target: 'pectorals',
                muscleGroup: 'chest',
                origin: 'catalog',
                restSeconds: 90,
              ),
            ),
          ),
        ),
      );

      expectOwnRepaintBoundary(
        widget: find.byType(ExerciseThumb),
        content: find.byType(ThumbFallback),
        reason: 'ExerciseThumb',
      );
    });
  });

  group('ZoneVolumeChart', () {
    testWidgets('RepaintBoundary envuelve CustomPaint', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ZoneVolumeChart(
              zones: const [
                (
                  muscle: 'pectoralis_major',
                  weeklyVolume: 1000.0,
                  sets: 10,
                  fatigue: 0.8,
                ),
              ],
              unitSystem: 'metric',
            ),
          ),
        ),
      );

      expectOwnRepaintBoundary(
        widget: find.byType(ZoneVolumeChart),
        content: find.byType(CustomPaint),
        reason: 'ZoneVolumeChart',
      );
    });
  });

  group('FatigueTrendChart', () {
    testWidgets('RepaintBoundary envuelve CustomPaint', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: FatigueTrendChart(
              points: [0.2, 0.5, 0.8],
              muscle: 'pectoralis_major',
            ),
          ),
        ),
      );

      expectOwnRepaintBoundary(
        widget: find.byType(FatigueTrendChart),
        content: find.byType(CustomPaint),
        reason: 'FatigueTrendChart',
      );
    });
  });

  group('ExerciseProgressChart', () {
    testWidgets('RepaintBoundary en el árbol de widgets', (tester) async {
      ExerciseSetRow workingSet() => ExerciseSetRow(
        orderIndex: 1,
        setType: 'normal',
        weightKg: 80,
        reps: 5,
        rir: 2,
        completed: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ExerciseProgressChart(
              sessions: <ExerciseSessionSummary>[
                ExerciseSessionSummary(
                  workoutId: 'w1',
                  name: 'Test Session 1',
                  endedAt: DateTime(2026, 1, 1),
                  sets: <ExerciseSetRow>[workingSet()],
                ),
                ExerciseSessionSummary(
                  workoutId: 'w2',
                  name: 'Test Session 2',
                  endedAt: DateTime(2026, 1, 15),
                  sets: <ExerciseSetRow>[workingSet()],
                ),
              ],
              metric: ProgressMetric.e1rm,
              now: () => DateTime(2026, 1, 20),
              onMetricChanged: (_) {},
              onWindowChanged: (_) {},
            ),
          ),
        ),
      );

      expectOwnRepaintBoundary(
        widget: find.byType(ExerciseProgressChart),
        content: find.byType(CustomPaint),
        reason: 'ExerciseProgressChart',
      );
    });
  });

  group('buildMuscleColors cache', () {
    test('memoiza resultados para misma fatiga y vista', () {
      const fatigue = {'pectoralis_major': 0.8, 'deltoids': 0.6};

      final result1 = buildMuscleColors(fatigue, view: AnatomyView.front);
      final result2 = buildMuscleColors(fatigue, view: AnatomyView.front);

      expect(identical(result1, result2), isTrue);
    });

    test('diferente vista produce cache separado', () {
      const fatigue = {'pectoralis_major': 0.8};

      final front = buildMuscleColors(fatigue, view: AnatomyView.front);
      final back = buildMuscleColors(fatigue, view: AnatomyView.back);

      expect(identical(front, back), isFalse);
    });

    test('diferente fatiga produce cache separado', () {
      const fatigue1 = {'pectoralis_major': 0.8};
      const fatigue2 = {'pectoralis_major': 0.5};

      final result1 = buildMuscleColors(fatigue1, view: AnatomyView.front);
      final result2 = buildMuscleColors(fatigue2, view: AnatomyView.front);

      expect(identical(result1, result2), isFalse);
    });

    test('clearMuscleColorsCache invalida la memoización', () {
      const fatigue = {'pectoralis_major': 0.8};

      final result1 = buildMuscleColors(fatigue, view: AnatomyView.front);
      clearMuscleColorsCache();
      final result2 = buildMuscleColors(fatigue, view: AnatomyView.front);

      expect(identical(result1, result2), isFalse);
    });
  });
}
