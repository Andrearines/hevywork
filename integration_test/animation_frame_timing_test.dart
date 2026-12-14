import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart';
import 'package:hevywork/ui/widgets/view_toggle.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Enough samples (>= 100 per scenario) for a stable p95; the 16 ms budget is
  // only meaningful in profile mode, so debug runs just log the numbers.
  const samples = 120;

  testWidgets('muscle map view toggle repaints under 16ms p95', (tester) async {
    await tester.pumpWidget(const _MapHarness());
    await tester.pumpAndSettle();

    final timings = <ui.FrameTiming>[];
    void collect(List<ui.FrameTiming> batch) => timings.addAll(batch);
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    binding.addTimingsCallback(collect);
    try {
      for (var i = 0; i < samples; i++) {
        await tester.tap(find.text(i.isEven ? 'Espalda' : 'Frente'));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
    } finally {
      binding.removeTimingsCallback(collect);
    }

    _expectFrameBudget(timings, label: 'toggle');
  });

  testWidgets('muscle map fatigue update repaints under 16ms p95', (
    tester,
  ) async {
    await tester.pumpWidget(const _MapHarness());
    await tester.pumpAndSettle();

    final timings = <ui.FrameTiming>[];
    void collect(List<ui.FrameTiming> batch) => timings.addAll(batch);
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    binding.addTimingsCallback(collect);
    var previousBiceps = tester
        .widget<MuscleMap>(find.byType(MuscleMap))
        .fatigue['biceps'];
    try {
      for (var i = 0; i < samples; i++) {
        await tester.tap(find.text('Bump fatigue'));
        await tester.pump(const Duration(milliseconds: 16));
        final currentBiceps = tester
            .widget<MuscleMap>(find.byType(MuscleMap))
            .fatigue['biceps'];
        expect(
          currentBiceps,
          isNot(previousBiceps),
          reason: 'fatigue iteration $i did not change biceps',
        );
        previousBiceps = currentBiceps;
      }
      await tester.pumpAndSettle();
    } finally {
      binding.removeTimingsCallback(collect);
    }

    _expectFrameBudget(timings, label: 'fatigue');
  });
}

void _expectFrameBudget(List<ui.FrameTiming> timings, {required String label}) {
  expect(timings, isNotEmpty, reason: '$label produced no frame timings');

  final summary = FrameTimingSummarizer(timings);
  debugPrint(
    '[$label] ${timings.length} frames, '
    'build p99=${summary.p99FrameBuildTime.inMicroseconds / 1000}ms '
    'raster p99=${summary.p99FrameRasterizerTime.inMicroseconds / 1000}ms',
  );

  final totals =
      timings
          .map(
            (timing) =>
                timing.buildDuration.inMicroseconds +
                timing.rasterDuration.inMicroseconds,
          )
          .toList()
        ..sort();
  final index = ((totals.length - 1) * 0.95).round();
  final p95Ms = totals[index] / 1000.0;

  if (!kProfileMode) {
    debugPrint(
      '[$label] debug mode: p95=${p95Ms.toStringAsFixed(2)}ms is informational '
      'only; run with --profile to enforce the 16ms budget',
    );
    return;
  }

  expect(
    p95Ms,
    lessThanOrEqualTo(16.0),
    reason: '$label p95 frame time ${p95Ms.toStringAsFixed(2)}ms > 16ms',
  );
}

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
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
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
                        fatigueValues[_fatigueUpdateIndex %
                            fatigueValues.length],
                  };
                  _fatigueUpdateIndex += 1;
                });
              },
              child: const Text('Bump fatigue'),
            ),
          ],
        ),
      ),
    );
  }
}
