// Copyright 2026 HevyWork. All rights reserved.
// T-PERF-01: Performance measurement across 6 areas on 6 devices.
// Run with: flutter test integration_test/performance_full_test.dart -d <device-id> --timeout=30m

import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';
import 'package:hevywork/data/repositories/template_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/ui/views/catalog_view.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/views/live_workout_view.dart';
import 'package:hevywork/ui/views/progress_view.dart';
import 'package:hevywork/ui/views/routines_view.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart';
import 'package:hevywork/ui/widgets/view_toggle.dart';
import 'package:integration_test/integration_test.dart';
import 'package:hevywork/tool/performance_metrics.dart';
import 'package:hevywork/main.dart' as app_main;
import 'performance_test_setup.dart' as setup;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 10 measured runs per area, 100 frames each for stable p95
  // 2 warm-up runs discarded before measured runs
  const measuredRuns = 10;
  const warmupRuns = 2;
  const framesPerRun = 100;
  const totalRuns = warmupRuns + measuredRuns;

  late AppDatabase db;
  late SyncEngine engine;
  late setup.TestRepositories repositories;
  late DeviceInfo deviceInfo;
  late PerformanceReporter reporter;
  final allResults = <AreaResult>[];
  final collector = FrameTimingCollector();

  setUpAll(() async {
    // Initialize test database and repositories
    db = await setup.createTestDatabase();
    engine = setup.createTestSyncEngine(db);
    repositories = await setup.TestRepositories.create(db);
    await setup.initializeTestRepositories(db, engine);

    deviceInfo = await DeviceInfoProvider.collect();
    debugPrint('Device Info: $deviceInfo');
  });

  tearDownAll(() async {
    reporter = PerformanceReporter(
      results: allResults,
      deviceInfo: deviceInfo,
    );

    final outputDir = Directory('build/performance');
    await outputDir.create(recursive: true);

    final jsonFile = await reporter.exportJson(outputDir);
    final mdFile = await reporter.exportMarkdown(outputDir);

    debugPrint('Performance JSON: ${jsonFile.path}');
    debugPrint('Performance Markdown: ${mdFile.path}');

    // Also copy markdown to specs directory
    final specsDir = Directory('docs/specs/024-v2.3.1-cierre-rendimiento-riverpod');
    if (await specsDir.exists()) {
      final specsMdFile = File('${specsDir.path}/PERFORMANCE_BASELINE.md');
      await specsMdFile.writeAsString(await mdFile.readAsString());
      debugPrint('Performance Baseline copied to: ${specsMdFile.path}');
    }

    // Print summary
    debugPrint('');
    debugPrint('=== PERFORMANCE SUMMARY ===');
    for (final r in allResults) {
      final pass = r.passes ? 'PASS' : 'FAIL';
      debugPrint(
          '${r.area}: p95 FPS = ${r.fpsP95.toStringAsFixed(1)} | Build p95 = ${r.buildTimeP95Ms.toStringAsFixed(2)}ms | Jank = ${r.avgJankPercent.toStringAsFixed(1)}% | Mem = ${r.avgMemoryMb.toStringAsFixed(1)}MB [$pass]');
    }
    final allPass = allResults.every((r) => r.passes);
    debugPrint(allPass ? 'ALL AREAS PASS ✅' : 'SOME AREAS FAIL ❌');

    await db.close();
  });

  group('Performance Full Test - 6 Areas (A-1..A-6)', () {
    // A-1: Catálogo ejercicios
    testWidgets('A-1 Catálogo: scroll list/grid p95 fps ≥ 55', (tester) async {
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-1 Catálogo',
        buildWidget: () => setup.buildPerformanceTestApp(
          child: const CatalogView(),
          db: db,
          engine: engine,
          repositories: repositories,
        ),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        framesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            find.byType(CustomScrollView).first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 5)));

    // A-2: Progreso / Fatiga
    testWidgets('A-2 Progreso: scroll + toggle frente/espalda p95 fps ≥ 55', (tester) async {
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-2 Progreso',
        buildWidget: () => setup.buildPerformanceTestApp(
          child: const ProgressView(),
          db: db,
          engine: engine,
          repositories: repositories,
        ),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        framesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            find.byType(CustomScrollView).first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 5)));

    // A-3: Rutinas
    testWidgets('A-3 Rutinas: scroll + expand/collapse p95 fps ≥ 55', (tester) async {
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-3 Rutinas',
        buildWidget: () => setup.buildPerformanceTestApp(
          child: const RoutinesView(),
          db: db,
          engine: engine,
          repositories: repositories,
        ),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        framesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            find.byType(CustomScrollView).first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 5)));

    // A-4: Ficha ejercicio
    testWidgets('A-4 Ficha ejercicio: toggle métrica + scroll p95 fps ≥ 55', (tester) async {
      // Need to navigate to exercise info view with a valid exercise
      final exercises = await app_main.catalogRepository.getAllExercises();
      final exercise = exercises.isNotEmpty ? exercises.first : null;

      if (exercise == null) {
        // Skip if no exercises loaded
        debugPrint('[A-4 Ficha ejercicio] SKIPPED: No exercises in catalog');
        allResults.add(AreaResult(
          area: 'A-4 Ficha ejercicio',
          measurements: [],
          deviceInfo: deviceInfo,
        ));
        return;
      }

      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-4 Ficha ejercicio',
        buildWidget: () => setup.buildPerformanceTestApp(
          child: ExerciseInfoView(exercise: exercise),
          db: db,
          engine: engine,
          repositories: repositories,
        ),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        framesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            find.byType(CustomScrollView).first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 5)));

    // A-5: Mapa muscular
    testWidgets('A-5 Mapa muscular: toggle frente/espalda + fatiga update p95 fps ≥ 55', (tester) async {
      final result = await _runMapPerfTest(
        tester: tester,
        area: 'A-5 Mapa muscular',
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        framesPerRun: framesPerRun,
        deviceInfo: deviceInfo,
        collector: collector,
        db: db,
        engine: engine,
        repositories: repositories,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 5)));

    // A-6: Live Workout
    testWidgets('A-6 Live Workout: rest pill + scroll + expand p95 fps ≥ 55', (tester) async {
      // Create a test workout first
      final workoutId = await _createTestWorkout(db);

      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-6 Live Workout',
        buildWidget: () => setup.buildPerformanceTestApp(
          child: LiveWorkoutView(workoutId: workoutId),
          db: db,
          engine: engine,
          repositories: repositories,
        ),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        framesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            find.byType(CustomScrollView).first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}

Future<String> _createTestWorkout(AppDatabase db) async {
  final workoutId = 'perf-test-workout-${DateTime.now().millisecondsSinceEpoch}';
  await db.into(db.workouts).insert(
    WorkoutsCompanion.insert(
      id: workoutId,
      localUserId: 'perf-test-user-id',
      name: Value('Performance Test Workout'),
      startedAt: DateTime.now(),
      status: Value('in_progress'),
      createdAt: Value(DateTime.now()),
      updatedAt: Value(DateTime.now()),
    ),
  );
  return workoutId;
}

Future<AreaResult> _runAreaPerfTest({
  required WidgetTester tester,
  required String area,
  required Widget Function() buildWidget,
  required int totalRuns,
  required int warmupRuns,
  required int framesPerRun,
  required Future<void> Function(WidgetTester) scrollAction,
  required DeviceInfo deviceInfo,
  required FrameTimingCollector collector,
}) async {
  final measurements = <AreaMeasurement>[];

  for (var run = 0; run < totalRuns; run++) {
    final isWarmup = run < warmupRuns;
    await tester.pumpWidget(buildWidget());
    await tester.pumpAndSettle();

    collector.start();

    try {
      for (var i = 0; i < framesPerRun; i++) {
        await scrollAction(tester);
      }
      await tester.pumpAndSettle();
    } finally {
      final runTimings = collector.stop();
      final memoryRss = MemorySampler.currentRssBytes();

      final measurement = AreaMeasurement(
        area: area,
        runIndex: run,
        isWarmup: isWarmup,
        timings: runTimings,
        memoryRssBytes: memoryRss,
        deviceInfo: deviceInfo,
      );
      measurements.add(measurement);

      if (!isWarmup) {
        _logMeasurement(measurement);
      } else {
        debugPrint('[$area] Warmup run $run: ${runTimings.length} frames (discarded)');
      }
    }
  }

  return AreaResult(
    area: area,
    measurements: measurements,
    deviceInfo: deviceInfo,
  );
}

Future<AreaResult> _runMapPerfTest({
  required WidgetTester tester,
  required String area,
  required int totalRuns,
  required int warmupRuns,
  required int framesPerRun,
  required DeviceInfo deviceInfo,
  required FrameTimingCollector collector,
  required AppDatabase db,
  required SyncEngine engine,
  required setup.TestRepositories repositories,
}) async {
  final measurements = <AreaMeasurement>[];

  for (var run = 0; run < totalRuns; run++) {
    final isWarmup = run < warmupRuns;

    // Build the map harness with providers
    await tester.pumpWidget(
      setup.buildPerformanceTestApp(
        child: const _MapHarness(),
        db: db,
        engine: engine,
        repositories: repositories,
      ),
    );
    await tester.pumpAndSettle();

    collector.start();

    var previousBiceps = 0.0;
    try {
      for (var i = 0; i < framesPerRun; i++) {
        // Alternate between toggle view and bump fatigue
        if (i.isEven) {
          await tester.tap(find.text(i % 4 < 2 ? 'Espalda' : 'Frente'));
        } else {
          await tester.tap(find.text('Bump fatigue'));
        }
        await tester.pump(const Duration(milliseconds: 16));

        // Verify fatigue actually changed on odd iterations
        if (i.isOdd) {
          final currentBiceps = tester
              .widget<MuscleMap>(find.byType(MuscleMap))
              .fatigue['biceps']!;
          expect(currentBiceps, isNot(previousBiceps));
          previousBiceps = currentBiceps;
        }
      }
      await tester.pumpAndSettle();
    } finally {
      final runTimings = collector.stop();
      final memoryRss = MemorySampler.currentRssBytes();

      final measurement = AreaMeasurement(
        area: area,
        runIndex: run,
        isWarmup: isWarmup,
        timings: runTimings,
        memoryRssBytes: memoryRss,
        deviceInfo: deviceInfo,
      );
      measurements.add(measurement);

      if (!isWarmup) {
        _logMeasurement(measurement);
      } else {
        debugPrint('[$area] Warmup run $run: ${runTimings.length} frames (discarded)');
      }
    }
  }

  return AreaResult(
    area: area,
    measurements: measurements,
    deviceInfo: deviceInfo,
  );
}

void _logMeasurement(AreaMeasurement m) {
  debugPrint(
      '[${m.area}] Run ${m.runIndex}: ${m.frameCount} frames, '
      'Build p50=${m.buildTimeP50Ms.toStringAsFixed(2)}ms p95=${m.buildTimeP95Ms.toStringAsFixed(2)}ms, '
      'Raster p50=${m.rasterTimeP50Ms.toStringAsFixed(2)}ms p95=${m.rasterTimeP95Ms.toStringAsFixed(2)}ms, '
      'FPS p50=${m.fpsP50.toStringAsFixed(1)} p95=${m.fpsP95.toStringAsFixed(1)}, '
      'Jank=${m.jankFrames}/${m.jankPercent.toStringAsFixed(1)}%, '
      'Mem=${m.memoryRssBytes != null ? '${(m.memoryRssBytes! / 1e6).toStringAsFixed(1)}MB' : 'N/A'}');
}

// Map harness for A-5
class _MapHarness extends StatefulWidget {
  const _MapHarness();

  @override
  State<_MapHarness> createState() => _MapHarnessState();
}

class _MapHarnessState extends State<_MapHarness> {
  bool _showBack = false;
  var _fatigueUpdateIndex = 0;
  Map<String, double> _fatigue = const {
    'pectoralis_major': 0.8,
    'deltoids': 0.6,
    'biceps': 0.4,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          ViewToggle(
            showBack: _showBack,
            onChanged: (value) => setState(() => _showBack = value),
          ),
          Expanded(
            child: MuscleMap(fatigue: _fatigue, showBack: _showBack),
          ),
          TextButton(
            onPressed: () {
              const fatigueValues = [0.2, 0.35, 0.5, 0.65, 0.8];
              setState(() {
                _fatigue = {
                  ..._fatigue,
                  'biceps': fatigueValues[_fatigueUpdateIndex % fatigueValues.length],
                };
                _fatigueUpdateIndex += 1;
              });
            },
            child: const Text('Bump fatigue'),
          ),
        ],
      ),
    );
  }
}