import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/catalog_view.dart';
import 'package:hevywork/ui/widgets/exercise_thumb.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PerformanceOverlay', () {
    testWidgets('activa todas las métricas de UI y raster', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          showPerformanceOverlay: true,
          home: Scaffold(body: SizedBox.expand()),
        ),
      );

      final overlay = tester.widget<PerformanceOverlay>(
        find.byType(PerformanceOverlay),
      );
      final expected = PerformanceOverlay.allEnabled();
      expect(overlay.optionsMask, expected.optionsMask);
    });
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('mantiene el estado y la caché del mapa entre actualizaciones', (
      tester,
    ) async {
      await pumpMap(tester);

      final mapper = find.byType(MuscleMapper);
      final initialState = tester.state(mapper);
      expect(tester.widget<MuscleMapper>(mapper).key, isNull);
      expect(
        find.ancestor(
          of: mapper,
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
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
    });
  });

  group('CatalogView', () {
    setUpAll(() async {
      localDb = AppDatabase(NativeDatabase.memory());
      catalogRepository = CatalogRepository(localDb);
      workoutRepository = WorkoutRepository(localDb);
      await localDb.batch((batch) {
        batch.insertAll(localDb.exercises, [
          for (var index = 0; index < 200; index++)
            ExercisesCompanion.insert(
              id: 'performance-$index',
              name: 'Performance Exercise $index',
              bodyPart: 'chest',
              equipment: 'barbell',
              target: 'pectorals',
              muscleGroup: 'chest',
            ),
        ]);
      });
    });

    tearDownAll(() => localDb.close());

    testWidgets('usa precaché, límites de repaint y carga perezosa', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: CatalogView()),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      final listFinder = find.byType(ListView);
      final list = tester.widget<ListView>(listFinder);
      expect(
        list.scrollCacheExtent,
        const ScrollCacheExtent.pixels(500),
      );
      expect(find.text('Performance Exercise 0'), findsOneWidget);
      expect(find.text('Performance Exercise 199'), findsNothing);
      expect(
        find.ancestor(
          of: find.byType(ExerciseThumb).first,
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );

      for (var attempt = 0; attempt < 20; attempt++) {
        if (find.text('Performance Exercise 199').evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(listFinder, const Offset(0, -1000));
        await tester.pumpAndSettle();
      }

      expect(find.text('Performance Exercise 199'), findsOneWidget);
      expect(find.text('200 resultados'), findsOneWidget);
    });
  });
}
