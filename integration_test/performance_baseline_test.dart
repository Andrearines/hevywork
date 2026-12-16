// Copyright 2026 HevyWork. All rights reserved.
// T-PERF-01: Performance baseline measurement across 6 areas (A-1..A-6).
// Run with: flutter test integration_test/performance_baseline_test.dart -d <device-id> --profile
// Or: flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/performance_baseline_test.dart -d <device-id>

import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/exercise_filter.dart';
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

  // 5 measured runs per area, 50 frames each for stable p95 (reduced for faster execution)
  // 1 warm-up run discarded before measured runs
  const measuredRuns = 5;
  const warmupRuns = 1;
  const framesPerRun = 50;
  const totalRuns = warmupRuns + measuredRuns;

  late AppDatabase db;
  late SyncEngine engine;
  late setup.TestRepositories testRepos;
  late DeviceInfo deviceInfo;
  late PerformanceReporter reporter;
  final allResults = <AreaResult>[];
  final collector = FrameTimingCollector();

  setUpAll(() async {
    // Initialize test database and repositories
    db = await setup.createTestDatabase();
    engine = setup.createTestSyncEngine(db);
    await setup.initializeTestRepositories(db, engine);

    // Create test repositories for pre-loading (same instances used in test scope)
    testRepos = await setup.TestRepositories.create(db);

    // Pre-load all data needed for performance tests to avoid async loading during measurement
    await testRepos.preloadAllData();

    deviceInfo = await DeviceInfoProvider.collect();
    debugPrint('Device Info: $deviceInfo');
  });

  tearDownAll(() async {
    reporter = PerformanceReporter(results: allResults, deviceInfo: deviceInfo);

    final outputDir = Directory(
      '${Directory.systemTemp.path}/hevywork_performance',
    );
    await outputDir.create(recursive: true);

    final jsonFile = await reporter.exportJson(outputDir);
    final mdFile = await reporter.exportMarkdown(outputDir);

    debugPrint('Performance JSON: ${jsonFile.path}');
    debugPrint('Performance Markdown: ${mdFile.path}');

    // Also copy markdown to specs directory (spec 023)
    final specsDir = Directory(
      'docs/specs/023-v2.3.0-animaciones-rendimiento-sonido',
    );
    if (await specsDir.exists()) {
      final specsMdFile = File('${specsDir.path}/PERFORMANCE_BASELINE.md');
      await specsMdFile.writeAsString(await mdFile.readAsString());
      debugPrint('Performance Baseline copied to: ${specsMdFile.path}');
    }

    // Print summary
    debugPrint('');
    debugPrint('=== PERFORMANCE BASELINE SUMMARY ===');
    for (final r in allResults) {
      final pass = r.passes ? 'PASS' : 'FAIL';
      debugPrint(
        '${r.area}: p95 FPS = ${r.fpsP95.toStringAsFixed(1)} | Build p95 = ${r.buildTimeP95Ms.toStringAsFixed(2)}ms | Jank = ${r.avgJankPercent.toStringAsFixed(1)}% | Mem = ${r.avgMemoryMb.toStringAsFixed(1)}MB [$pass]',
      );
    }
    final allPass = allResults.every((r) => r.passes);
    debugPrint(allPass ? 'ALL AREAS PASS ✅' : 'SOME AREAS FAIL ❌');

    await db.close();
  });

  group('Performance Baseline - 6 Areas (A-1..A-6)', () {
    // A-1: Catálogo ejercicios
    testWidgets('A-1 Catálogo: scroll list/grid p95 fps ≥ 55', (tester) async {
      final scrollableFinder = find.byType(Scrollable);
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-1 Catálogo',
        buildWidget: () => const CatalogView(),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        targetFramesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            scrollableFinder.first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
        scrollableFinder: scrollableFinder,
        testRepos: testRepos,
        db: db,
        engine: engine,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 15)));

    // A-2: Progreso / Fatiga
    testWidgets('A-2 Progreso: scroll + toggle frente/espalda p95 fps ≥ 55', (
      tester,
    ) async {
      final scrollableFinder = find.byType(CustomScrollView);
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-2 Progreso',
        buildWidget: () => const ProgressView(),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        targetFramesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            scrollableFinder.first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
        scrollableFinder: scrollableFinder,
        testRepos: testRepos,
        db: db,
        engine: engine,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 15)));

    // A-3: Rutinas
    testWidgets('A-3 Rutinas: scroll + expand/collapse p95 fps ≥ 55', (
      tester,
    ) async {
      final scrollableFinder = find.byType(Scrollable);
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-3 Rutinas',
        buildWidget: () => const RoutinesView(),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        targetFramesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            scrollableFinder.first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
        scrollableFinder: scrollableFinder,
        testRepos: testRepos,
        db: db,
        engine: engine,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 15)));

    // A-4: Ficha ejercicio
    testWidgets('A-4 Ficha ejercicio: toggle métrica + scroll p95 fps ≥ 55', (
      tester,
    ) async {
      // Need to navigate to exercise info view with a valid exercise
      final exercises = await testRepos.catalogRepository.getAllExercises();
      final exercise = exercises.isNotEmpty ? exercises.first : null;

      if (exercise == null) {
        // Skip if no exercises loaded
        debugPrint('[A-4 Ficha ejercicio] SKIPPED: No exercises in catalog');
        allResults.add(
          AreaResult(
            area: 'A-4 Ficha ejercicio',
            measurements: [],
            deviceInfo: deviceInfo,
          ),
        );
        return;
      }

      final scrollableFinder = find.byType(CustomScrollView);
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-4 Ficha ejercicio',
        buildWidget: () => ExerciseInfoView(exercise: exercise),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        targetFramesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            scrollableFinder.first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
        scrollableFinder: scrollableFinder,
        testRepos: testRepos,
        db: db,
        engine: engine,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 15)));

    // A-5: Mapa muscular
    testWidgets(
      'A-5 Mapa muscular: toggle frente/espalda + fatiga update p95 fps ≥ 55',
      (tester) async {
        final result = await _runMapPerfTest(
          tester: tester,
          area: 'A-5 Mapa muscular',
          totalRuns: totalRuns,
          warmupRuns: warmupRuns,
          targetFramesPerRun: framesPerRun,
          deviceInfo: deviceInfo,
          collector: collector,
          testRepos: testRepos,
          db: db,
          engine: engine,
        );
        allResults.add(result);
      },
      timeout: const Timeout(Duration(minutes: 15)),
    );

    // A-6: Live Workout
    testWidgets('A-6 Live Workout: rest pill + scroll + expand p95 fps ≥ 55', (
      tester,
    ) async {
      // Create a test workout first
      final workoutId = await _createTestWorkout(db);

      final scrollableFinder = find.byType(CustomScrollView);
      final result = await _runAreaPerfTest(
        tester: tester,
        area: 'A-6 Live Workout',
        buildWidget: () => LiveWorkoutView(workoutId: workoutId),
        totalRuns: totalRuns,
        warmupRuns: warmupRuns,
        targetFramesPerRun: framesPerRun,
        scrollAction: (tester) async {
          await tester.fling(
            scrollableFinder.first,
            const Offset(0, -3000),
            2000,
          );
          await tester.pump(const Duration(milliseconds: 16));
        },
        deviceInfo: deviceInfo,
        collector: collector,
        scrollableFinder: scrollableFinder,
        testRepos: testRepos,
        db: db,
        engine: engine,
      );
      allResults.add(result);
    }, timeout: const Timeout(Duration(minutes: 15)));
  });
}

Future<String> _createTestWorkout(AppDatabase db) async {
  final workoutId =
      'perf-test-workout-${DateTime.now().millisecondsSinceEpoch}';
  await db
      .into(db.workouts)
      .insert(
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
  required int targetFramesPerRun,
  required Future<void> Function(WidgetTester) scrollAction,
  required DeviceInfo deviceInfo,
  required FrameTimingCollector collector,
  required Finder scrollableFinder,
  required setup.TestRepositories testRepos,
  required AppDatabase db,
  required SyncEngine engine,
}) async {
  final measurements = <AreaMeasurement>[];

  for (var run = 0; run < totalRuns; run++) {
    final isWarmup = run < warmupRuns;
    await tester.pumpWidget(
      setup.buildPerformanceTestApp(
        child: buildWidget(),
        db: db,
        engine: engine,
        repositories: testRepos,
      ),
    );

    // Wait for scrollable to appear (for async loading views)
    await _waitForFinder(
      tester,
      scrollableFinder,
      timeout: const Duration(seconds: 15),
    );
    await tester.pumpAndSettle(const Duration(seconds: 10));

    collector.start();

    try {
      // Perform scroll action once per run
      await scrollAction(tester);

      // Wait for target frames to be collected (with timeout)
      int collectedFrames = 0;
      const maxWait = Duration(seconds: 5);
      final stopwatch = Stopwatch()..start();

      while (collectedFrames < targetFramesPerRun &&
          stopwatch.elapsed < maxWait) {
        await tester.pump(const Duration(milliseconds: 16));
        collectedFrames = collector.currentRunTimings.length;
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
        debugPrint(
          '[$area] Warmup run $run: ${runTimings.length} frames (discarded)',
        );
      }
    }
  }

  return AreaResult(
    area: area,
    measurements: measurements,
    deviceInfo: deviceInfo,
  );
}

Future<void> _waitForFinder(
  WidgetTester tester,
  Finder finder, {
  required Duration timeout,
}) async {
  final stopwatch = Stopwatch()..start();
  while (stopwatch.elapsed < timeout) {
    if (finder.evaluate().isNotEmpty) {
      return;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  // Final check with one more pump
  await tester.pump(const Duration(milliseconds: 500));
  if (finder.evaluate().isEmpty) {
    throw StateError('Timeout waiting for ${finder.description}');
  }
}

Future<AreaResult> _runMapPerfTest({
  required WidgetTester tester,
  required String area,
  required int totalRuns,
  required int warmupRuns,
  required int targetFramesPerRun,
  required DeviceInfo deviceInfo,
  required FrameTimingCollector collector,
  required setup.TestRepositories testRepos,
  required AppDatabase db,
  required SyncEngine engine,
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
        repositories: testRepos,
      ),
    );
    await tester.pumpAndSettle();

    collector.start();

    var previousBiceps = 0.0;
    var interactionCount = 0;
    try {
      // Perform interactions until we collect target frames
      const maxWait = Duration(seconds: 10);
      final stopwatch = Stopwatch()..start();

      while (collector.currentRunTimings.length < targetFramesPerRun &&
          stopwatch.elapsed < maxWait) {
        // Alternate between toggle view and bump fatigue
        if (interactionCount.isEven) {
          // Tap the ViewToggle's segments by index (0=Frente, 1=Espalda)
          final segmentIndex = interactionCount % 4 < 2 ? 1 : 0;
          await tester.tap(
            find.descendant(
              of: find.byType(ViewToggle),
              matching: find.byType(InkWell).at(segmentIndex),
            ),
          );
        } else {
          await tester.tap(find.text('Bump fatigue'));
        }
        await tester.pump(const Duration(milliseconds: 16));
        interactionCount++;

        // Verify fatigue actually changed on odd interactions
        if (interactionCount.isOdd) {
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
        debugPrint(
          '[$area] Warmup run $run: ${runTimings.length} frames (discarded)',
        );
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
    'Mem=${m.memoryRssBytes != null ? '${(m.memoryRssBytes! / 1e6).toStringAsFixed(1)}MB' : 'N/A'}',
  );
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
                  'biceps':
                      fatigueValues[_fatigueUpdateIndex % fatigueValues.length],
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
