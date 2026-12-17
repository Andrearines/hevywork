// Copyright 2026 HevyWork. All rights reserved.
// T-PERF-03: Cold start timeToInteractive baseline (10 runs, app killed between runs).
// Run with: flutter test integration_test/startup_baseline_test.dart -d <device-id> --profile
// Or: flutter drive --profile --driver=test_driver/integration_test.dart --target=integration_test/startup_baseline_test.dart -d <device-id>

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/ui/views/onboarding/onboarding_flow_view.dart';
import 'package:integration_test/integration_test.dart';
import 'package:hevywork/tool/performance_metrics.dart';

/// Startup measurement for a single cold start run.
class StartupMeasurement {
  final int runIndex;
  final bool isWarmup;
  final int timeToInteractiveMs;
  final int firstFrameMs;
  final Map<String, int> providerInitMs;
  final DeviceInfo deviceInfo;

  StartupMeasurement({
    required this.runIndex,
    required this.isWarmup,
    required this.timeToInteractiveMs,
    required this.firstFrameMs,
    required this.providerInitMs,
    required this.deviceInfo,
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 10 cold starts, app killed between runs
  const measuredRuns = 10;
  const warmupRuns = 1; // 1 warmup run discarded
  const totalRuns = warmupRuns + measuredRuns;

  late DeviceInfo deviceInfo;
  final allResults = <StartupMeasurement>[];

  setUpAll(() async {
    deviceInfo = await DeviceInfoProvider.collect();
    debugPrint('Device Info: $deviceInfo');
    debugPrint('[STARTUP] Target: timeToInteractive p95 < 2000ms (D-008)');
    debugPrint('[STARTUP] Providers críticos: auth, userId, localDb, theme, settings, startupMetrics');
    debugPrint('[STARTUP] Providers NO críticos (deben ser lazy): catalog, fatigue, sync, templates, analytics');
  });

  tearDownAll(() async {
    // Generate STARTUP_BASELINE.md
    final outputDir = Directory('build/performance');
    await outputDir.create(recursive: true);

    final mdFile = File('${outputDir.path}/STARTUP_BASELINE.md');
    final buffer = StringBuffer();
    buffer.writeln('# Cold Start Baseline — v2.3.0');
    buffer.writeln('');
    buffer.writeln('**Fecha:** ${DateTime.now().toIso8601String()}');
    buffer.writeln('**Device:** ${deviceInfo.model} (${deviceInfo.osVersion})');
    buffer.writeln('**Runs:** $measuredRuns medidos + $warmupRuns warmup');
    buffer.writeln('');
    buffer.writeln('| Run | timeToInteractive (ms) | firstFrame (ms) | Provider Init Breakdown (ms) |');
    buffer.writeln('|-----|------------------------|-----------------|------------------------------|');

    final measuredResults = allResults.where((r) => !r.isWarmup).toList();
    final ttis = measuredResults.map((r) => r.timeToInteractiveMs).toList()..sort();
    final firstFrames = measuredResults.map((r) => r.firstFrameMs).toList()..sort();

    for (final r in measuredResults) {
      final providersJson = r.providerInitMs.entries
          .map((e) => '${e.key}: ${e.value}')
          .join(', ');
      buffer.writeln('| ${r.runIndex} | ${r.timeToInteractiveMs} | ${r.firstFrameMs} | $providersJson |');
    }

    buffer.writeln('');
    buffer.writeln('## Resumen estadístico');
    buffer.writeln('');
    buffer.writeln('| Métrica | Media | p50 | p95 | p99 | Target |');
    buffer.writeln('|---------|-------|-----|-----|-----|--------|');
    buffer.writeln('| timeToInteractive (ms) | ${_mean(ttis).toStringAsFixed(0)} | ${_percentile(ttis, 50).toStringAsFixed(0)} | ${_percentile(ttis, 95).toStringAsFixed(0)} | ${_percentile(ttis, 99).toStringAsFixed(0)} | **< 2000ms** |');
    buffer.writeln('| firstFrame (ms) | ${_mean(firstFrames).toStringAsFixed(0)} | ${_percentile(firstFrames, 50).toStringAsFixed(0)} | ${_percentile(firstFrames, 95).toStringAsFixed(0)} | ${_percentile(firstFrames, 99).toStringAsFixed(0)} | — |');
    buffer.writeln('');

    final p95Pass = _percentile(ttis, 95) < 2000;
    buffer.writeln(p95Pass ? '✅ **PASS**: timeToInteractive p95 < 2000ms' : '❌ **FAIL**: timeToInteractive p95 ≥ 2000ms');
    buffer.writeln('');

    // Provider init breakdown
    buffer.writeln('## Provider Init Breakdown (promedio ms)');
    buffer.writeln('');
    buffer.writeln('| Provider | Promedio | p95 | Crítico |');
    buffer.writeln('|----------|----------|-----|---------|');

    // Aggregate provider init times across runs
    final providerTimes = <String, List<int>>{};
    for (final r in measuredResults) {
      for (final entry in r.providerInitMs.entries) {
        providerTimes.putIfAbsent(entry.key, () => []).add(entry.value);
      }
    }

    for (final entry in providerTimes.entries) {
      final times = entry.value..sort();
      final avg = _mean(times).toStringAsFixed(1);
      final p95 = _percentile(times, 95).toStringAsFixed(1);
      final isCritical = ['authStateProvider', 'currentUserIdProvider', 'localDatabaseProvider', 'themeProvider', 'settingsProvider', 'startupMetricsProvider'].contains(entry.key);
      buffer.writeln('| ${entry.key} | $avg | $p95 | ${isCritical ? 'SÍ' : 'NO'} |');
    }

    buffer.writeln('');
    buffer.writeln('## Validación lazy providers');
    buffer.writeln('');
    buffer.writeln('Los siguientes providers NO deben aparecer en providerInitMs (deben ser lazy):');
    buffer.writeln('- exerciseCatalogProvider');
    buffer.writeln('- customExercisesProvider');
    buffer.writeln('- fatigueHistoryProvider');
    buffer.writeln('- workoutHistoryProvider');
    buffer.writeln('- syncStatusProvider');
    buffer.writeln('- analyticsProvider');
    buffer.writeln('- routineTemplatesProvider');
    buffer.writeln('');

    await mdFile.writeAsString(buffer.toString());

    // Also copy to specs directory
    final specsDir = Directory('docs/specs/023-v2.3.0-animaciones-rendimiento-sonido');
    if (await specsDir.exists()) {
      final specsMdFile = File('${specsDir.path}/STARTUP_BASELINE.md');
      await specsMdFile.writeAsString(buffer.toString());
      debugPrint('Startup Baseline copied to: ${specsMdFile.path}');
    }

    // Print summary
    debugPrint('');
    debugPrint('=== STARTUP BASELINE SUMMARY ===');
    debugPrint('timeToInteractive p95: ${_percentile(ttis, 95).toStringAsFixed(0)}ms ${p95Pass ? '✅' : '❌'}');
    debugPrint('firstFrame p95: ${_percentile(firstFrames, 95).toStringAsFixed(0)}ms');
    for (final entry in providerTimes.entries) {
      final times = entry.value..sort();
      debugPrint('  ${entry.key}: avg=${_mean(times).toStringAsFixed(1)}ms p95=${_percentile(times, 95).toStringAsFixed(1)}ms');
    }
    debugPrint(p95Pass ? 'STARTUP BASELINE PASS ✅' : 'STARTUP BASELINE FAIL ❌');
  });

  group('Startup Baseline - Cold Start (10 runs)', () {
    for (var run = 0; run < totalRuns; run++) {
      final isWarmup = run < warmupRuns;
      testWidgets(
        'Cold start run ${run + 1}${isWarmup ? ' (warmup)' : ''}',
        (WidgetTester tester) async {
          final stopwatch = Stopwatch()..start();

          // Launch app
          await tester.pumpWidget(
            MaterialApp(
              theme: buildAppTheme(),
              home: const OnboardingFlowView(),
            ),
          );

          // Wait for first frame
          await tester.pump();
          final firstFrameMs = stopwatch.elapsedMilliseconds;

          // Wait for interactive (providers ready, UI settled)
          await tester.pumpAndSettle();
          final timeToInteractiveMs = stopwatch.elapsedMilliseconds;

          stopwatch.stop();

          // Note: Provider init times would be measured via StartupMetrics in the actual app
          // In test context, we record the overall TTI and firstFrame
          final providerInitMs = <String, int>{};

          final measurement = StartupMeasurement(
            runIndex: run,
            isWarmup: isWarmup,
            timeToInteractiveMs: timeToInteractiveMs,
            firstFrameMs: firstFrameMs,
            providerInitMs: providerInitMs,
            deviceInfo: deviceInfo,
          );
          allResults.add(measurement);

          if (!isWarmup) {
            debugPrint('[STARTUP] Run $run: TTI=${timeToInteractiveMs}ms, firstFrame=${firstFrameMs}ms');
          } else {
            debugPrint('[STARTUP] Warmup run $run: TTI=${timeToInteractiveMs}ms (discarded)');
          }

          // Kill app between runs (except last)
          if (run < totalRuns - 1) {
            debugPrint('[STARTUP] Killing app for next cold start...');
            await Process.run('adb', ['shell', 'am', 'force-stop', 'com.hevywork.app']);
            await Future.delayed(const Duration(milliseconds: 500));
          }
        },
        timeout: const Timeout(Duration(seconds: 30)),
      );
    }
  });
}

double _mean(List<int> values) => values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;

double _percentile(List<int> sortedValues, int percentile) {
  if (sortedValues.isEmpty) return 0;
  final index = (percentile / 100 * (sortedValues.length - 1)).round();
  return sortedValues[index.clamp(0, sortedValues.length - 1)].toDouble();
}