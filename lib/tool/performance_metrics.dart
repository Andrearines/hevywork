// Copyright 2026 HevyWork. All rights reserved.
// Performance measurement helpers for T-PERF-01 (Spec 024).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:integration_test/integration_test.dart';

/// Collects frame timings from the Flutter engine.
///
/// Uses [WidgetsBinding.instance.platformDispatcher.onReportTimings] to receive
/// frame timing data during test execution.
class FrameTimingCollector {
  final List<ui.FrameTiming> _timings = [];
  final List<ui.FrameTiming> _currentRunTimings = [];
  bool _isCollecting = false;

  /// Whether the collector is currently active.
  bool get isCollecting => _isCollecting;

  /// All timings collected across all runs.
  List<ui.FrameTiming> get allTimings => List.unmodifiable(_timings);

  /// Timings for the current run only.
  List<ui.FrameTiming> get currentRunTimings =>
      List.unmodifiable(_currentRunTimings);

  /// Starts collecting frame timings.
  void start() {
    if (_isCollecting) return;
    _currentRunTimings.clear();
    _isCollecting = true;
    IntegrationTestWidgetsFlutterBinding.instance.addTimingsCallback(_collect);
  }

  /// Stops collecting and returns the timings for the current run.
  List<ui.FrameTiming> stop() {
    if (!_isCollecting) return [];
    _isCollecting = false;
    IntegrationTestWidgetsFlutterBinding.instance.removeTimingsCallback(
      _collect,
    );
    final runTimings = List<ui.FrameTiming>.from(_currentRunTimings);
    _timings.addAll(_currentRunTimings);
    _currentRunTimings.clear();
    return runTimings;
  }

  void _collect(List<ui.FrameTiming> batch) {
    if (!_isCollecting) return;
    _currentRunTimings.addAll(batch);
  }

  /// Clears all collected timings.
  void clear() {
    _timings.clear();
    _currentRunTimings.clear();
  }
}

/// Provides device information for performance reporting.
///
/// Uses `dart:io` Platform and `device_info_plus` (if available) to gather
/// device model, OS version, RAM, and API level.
class DeviceInfoProvider {
  static Future<DeviceInfo> collect() async {
    final platform = Platform.operatingSystem;
    String model = 'unknown';
    String osVersion = 'unknown';
    String apiLevel = 'unknown';
    int? totalRamBytes;

    if (platform == 'android') {
      // Try device_info_plus first
      try {
        // Use Process.run to get device info via ADB if available
        final result = await Process.run('adb', ['shell', 'getprop']);
        if (result.exitCode == 0) {
          final props = (result.stdout as String).split('\n');
          for (final prop in props) {
            if (prop.contains('ro.product.model')) {
              model = prop.split('[').last.split(']').first.trim();
            } else if (prop.contains('ro.build.version.release')) {
              osVersion = prop.split('[').last.split(']').first.trim();
            } else if (prop.contains('ro.build.version.sdk')) {
              apiLevel = prop.split('[').last.split(']').first.trim();
            }
          }
        }
      } catch (_) {
        // Fallback to basic Platform info
      }

      // Try to get RAM from /proc/meminfo
      try {
        final result = await Process.run('adb', [
          'shell',
          'cat',
          '/proc/meminfo',
        ]);
        if (result.exitCode == 0) {
          final lines = (result.stdout as String).split('\n');
          for (final line in lines) {
            if (line.startsWith('MemTotal:')) {
              final parts = line.split(RegExp(r'\s+'));
              if (parts.length >= 2) {
                totalRamBytes =
                    int.tryParse(parts[1])! * 1024; // Convert KB to bytes
              }
              break;
            }
          }
        }
      } catch (_) {}
    } else if (platform == 'ios') {
      // iOS device info via xcrun/ideviceinfo would require additional tools
      // For now, use basic info
      model = Platform.operatingSystemVersion;
      osVersion = Platform.operatingSystemVersion;
    }

    // Fallback if ADB not available or failed
    if (model == 'unknown') {
      model = Platform.operatingSystemVersion;
    }
    if (osVersion == 'unknown') {
      osVersion = Platform.operatingSystemVersion;
    }

    return DeviceInfo(
      platform: platform,
      model: model,
      osVersion: osVersion,
      apiLevel: apiLevel,
      totalRamBytes: totalRamBytes,
      flutterVersion: _getFlutterVersion(),
    );
  }

  static String _getFlutterVersion() {
    try {
      final result = Process.runSync('flutter', ['--version']);
      if (result.exitCode == 0) {
        final lines = (result.stdout as String).split('\n');
        return lines.first.trim();
      }
    } catch (_) {}
    return 'unknown';
  }
}

/// Device information collected for performance reports.
class DeviceInfo {
  final String platform;
  final String model;
  final String osVersion;
  final String apiLevel;
  final int? totalRamBytes;
  final String flutterVersion;
  final DateTime timestamp;

  DeviceInfo({
    required this.platform,
    required this.model,
    required this.osVersion,
    required this.apiLevel,
    this.totalRamBytes,
    required this.flutterVersion,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now().toUtc();

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'model': model,
    'osVersion': osVersion,
    'apiLevel': apiLevel,
    'totalRamBytes': totalRamBytes,
    'flutterVersion': flutterVersion,
    'timestamp': timestamp.toIso8601String(),
  };

  @override
  String toString() =>
      'DeviceInfo(platform: $platform, model: $model, os: $osVersion, api: $apiLevel, ram: ${totalRamBytes != null ? '${(totalRamBytes! / 1e9).toStringAsFixed(1)} GB' : 'unknown'})';
}

/// Statistical utility for percentile calculations.
class PercentileCalculator {
  /// Calculates the percentile value from a sorted list of numbers.
  ///
  /// [values] must be sorted in ascending order.
  /// [percentile] should be between 0.0 and 1.0 (e.g., 0.5 for p50, 0.95 for p95).
  static double percentile(List<num> values, double percentile) {
    if (values.isEmpty) return 0.0;
    if (percentile <= 0) return values.first.toDouble();
    if (percentile >= 1) return values.last.toDouble();

    final index = (values.length - 1) * percentile;
    final lower = index.floor();
    final upper = index.ceil();

    if (lower == upper) {
      return values[lower].toDouble();
    }

    final weight = index - lower;
    return values[lower] * (1 - weight) + values[upper] * weight;
  }

  /// Calculates p50 (median) from a list of values.
  static double p50(List<num> values) {
    final sorted = List<num>.from(values)..sort();
    return percentile(sorted, 0.5);
  }

  /// Calculates p95 from a list of values.
  static double p95(List<num> values) {
    final sorted = List<num>.from(values)..sort();
    return percentile(sorted, 0.95);
  }

  /// Calculates p99 from a list of values.
  static double p99(List<num> values) {
    final sorted = List<num>.from(values)..sort();
    return percentile(sorted, 0.99);
  }

  /// Calculates mean (average) from a list of values.
  static double mean(List<num> values) {
    if (values.isEmpty) return 0.0;
    num sum = 0;
    for (final v in values) {
      sum += v;
    }
    return sum / values.length;
  }

  /// Calculates standard deviation from a list of values.
  static double stdDev(List<num> values) {
    if (values.length < 2) return 0.0;
    final m = mean(values);
    num sumSq = 0;
    for (final v in values) {
      sumSq += math.pow(v - m, 2) as num;
    }
    return math.sqrt(sumSq / values.length);
  }
}

/// Performance measurement for a single area/run.
class AreaMeasurement {
  final String area;
  final int runIndex;
  final bool isWarmup;
  final List<ui.FrameTiming> timings;
  final int? memoryRssBytes;
  final DeviceInfo deviceInfo;

  AreaMeasurement({
    required this.area,
    required this.runIndex,
    required this.isWarmup,
    required this.timings,
    this.memoryRssBytes,
    required this.deviceInfo,
  });

  /// Frame build time in milliseconds (p50).
  double get buildTimeP50Ms => _percentileMs(_buildTimes, 0.5);

  /// Frame build time in milliseconds (p95).
  double get buildTimeP95Ms => _percentileMs(_buildTimes, 0.95);

  /// Frame raster time in milliseconds (p50).
  double get rasterTimeP50Ms => _percentileMs(_rasterTimes, 0.5);

  /// Frame raster time in milliseconds (p95).
  double get rasterTimeP95Ms => _percentileMs(_rasterTimes, 0.95);

  /// Total frame time in milliseconds (p50).
  double get totalTimeP50Ms => _percentileMs(_totalTimes, 0.5);

  /// Total frame time in milliseconds (p95).
  double get totalTimeP95Ms => _percentileMs(_totalTimes, 0.95);

  /// FPS at p50.
  double get fpsP50 => totalTimeP50Ms > 0 ? 1000.0 / totalTimeP50Ms : 0.0;

  /// FPS at p95.
  double get fpsP95 => totalTimeP95Ms > 0 ? 1000.0 / totalTimeP95Ms : 0.0;

  /// Number of jank frames (>16ms total).
  int get jankFrames => _totalTimes.where((t) => t > 16.0).length;

  /// Percentage of jank frames.
  double get jankPercent =>
      _totalTimes.isEmpty ? 0.0 : (jankFrames / _totalTimes.length * 100);

  /// Total frames measured.
  int get frameCount => timings.length;

  List<double> get _buildTimes =>
      timings.map((t) => t.buildDuration.inMicroseconds / 1000.0).toList();
  List<double> get _rasterTimes =>
      timings.map((t) => t.rasterDuration.inMicroseconds / 1000.0).toList();
  List<double> get _totalTimes => timings
      .map(
        (t) =>
            (t.buildDuration.inMicroseconds + t.rasterDuration.inMicroseconds) /
            1000.0,
      )
      .toList();

  double _percentileMs(List<double> values, double percentile) {
    if (values.isEmpty) return 0.0;
    final sorted = List<double>.from(values)..sort();
    return PercentileCalculator.percentile(sorted, percentile);
  }

  Map<String, dynamic> toJson() => {
    'area': area,
    'runIndex': runIndex,
    'isWarmup': isWarmup,
    'frameCount': frameCount,
    'buildTimeP50Ms': buildTimeP50Ms,
    'buildTimeP95Ms': buildTimeP95Ms,
    'rasterTimeP50Ms': rasterTimeP50Ms,
    'rasterTimeP95Ms': rasterTimeP95Ms,
    'totalTimeP50Ms': totalTimeP50Ms,
    'totalTimeP95Ms': totalTimeP95Ms,
    'fpsP50': fpsP50,
    'fpsP95': fpsP95,
    'jankFrames': jankFrames,
    'jankPercent': jankPercent,
    'memoryRssBytes': memoryRssBytes,
    'deviceInfo': deviceInfo.toJson(),
  };
}

/// Aggregated results for a single area across all measured runs.
class AreaResult {
  final String area;
  final List<AreaMeasurement> measurements;
  final DeviceInfo deviceInfo;

  AreaResult({
    required this.area,
    required this.measurements,
    required this.deviceInfo,
  });

  /// Only measured (non-warmup) runs.
  List<AreaMeasurement> get measuredRuns =>
      measurements.where((m) => !m.isWarmup).toList();

  /// Aggregated p50 FPS across measured runs.
  double get fpsP50 {
    final values = measuredRuns.map((m) => m.fpsP50).toList();
    return PercentileCalculator.p50(values);
  }

  /// Aggregated p95 FPS across measured runs.
  double get fpsP95 {
    final values = measuredRuns.map((m) => m.fpsP95).toList();
    return PercentileCalculator.p50(values); // Median of run p95s
  }

  /// Aggregated p95 frame build time (ms).
  double get buildTimeP95Ms {
    final values = measuredRuns.map((m) => m.buildTimeP95Ms).toList();
    return PercentileCalculator.p50(values);
  }

  /// Aggregated p95 raster time (ms).
  double get rasterTimeP95Ms {
    final values = measuredRuns.map((m) => m.rasterTimeP95Ms).toList();
    return PercentileCalculator.p50(values);
  }

  /// Average jank percentage.
  double get avgJankPercent {
    final values = measuredRuns.map((m) => m.jankPercent).toList();
    return PercentileCalculator.mean(values);
  }

  /// Average memory RSS (MB).
  double get avgMemoryMb {
    final values = measuredRuns
        .where((m) => m.memoryRssBytes != null)
        .map((m) => m.memoryRssBytes! / 1e6)
        .toList();
    return values.isEmpty ? 0.0 : PercentileCalculator.mean(values);
  }

  /// Whether the area passes the p95 ≥ 55fps criterion.
  bool get passes => fpsP95 >= 55.0;

  Map<String, dynamic> toJson() => {
    'area': area,
    'deviceInfo': deviceInfo.toJson(),
    'fpsP50': fpsP50,
    'fpsP95': fpsP95,
    'buildTimeP95Ms': buildTimeP95Ms,
    'rasterTimeP95Ms': rasterTimeP95Ms,
    'avgJankPercent': avgJankPercent,
    'avgMemoryMb': avgMemoryMb,
    'passes': passes,
    'runs': measurements.map((m) => m.toJson()).toList(),
  };
}

/// Exports performance results to JSON and Markdown formats.
class PerformanceReporter {
  final List<AreaResult> results;
  final DeviceInfo deviceInfo;
  final String testSessionId;

  PerformanceReporter({
    required this.results,
    required this.deviceInfo,
    String? testSessionId,
  }) : testSessionId =
           testSessionId ??
           DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');

  /// Exports all results to a JSON file.
  Future<File> exportJson(Directory outputDir) async {
    final file = File('${outputDir.path}/performance_raw_$testSessionId.json');
    final data = {
      'sessionId': testSessionId,
      'deviceInfo': deviceInfo.toJson(),
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'areas': results.map((r) => r.toJson()).toList(),
    };
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    return file;
  }

  /// Exports a human-readable Markdown baseline report.
  Future<File> exportMarkdown(Directory outputDir) async {
    final file = File('${outputDir.path}/PERFORMANCE_BASELINE.md');
    final buffer = StringBuffer();

    buffer.writeln('# Performance Baseline Report');
    buffer.writeln('');
    buffer.writeln('**Session ID:** $testSessionId');
    buffer.writeln('**Device:** ${deviceInfo.model} (${deviceInfo.platform})');
    buffer.writeln(
      '**OS:** ${deviceInfo.osVersion} (API ${deviceInfo.apiLevel})',
    );
    buffer.writeln(
      '**RAM:** ${deviceInfo.totalRamBytes != null ? '${(deviceInfo.totalRamBytes! / 1e9).toStringAsFixed(1)} GB' : 'unknown'}',
    );
    buffer.writeln('**Flutter:** ${deviceInfo.flutterVersion}');
    buffer.writeln('**Date:** ${deviceInfo.timestamp.toIso8601String()}');
    buffer.writeln('');
    buffer.writeln('---');
    buffer.writeln('');

    // Summary table
    buffer.writeln('## Summary (p95 FPS per Area)');
    buffer.writeln('');
    buffer.writeln(
      '| Area | p50 FPS | p95 FPS | Build p95 (ms) | Raster p95 (ms) | Jank % | Memory (MB) | Pass |',
    );
    buffer.writeln(
      '|------|---------|---------|----------------|-----------------|--------|-------------|------|',
    );
    for (final r in results) {
      final pass = r.passes ? '✅' : '❌';
      buffer.writeln(
        '| ${r.area} | ${r.fpsP50.toStringAsFixed(1)} | ${r.fpsP95.toStringAsFixed(1)} | ${r.buildTimeP95Ms.toStringAsFixed(2)} | ${r.rasterTimeP95Ms.toStringAsFixed(2)} | ${r.avgJankPercent.toStringAsFixed(1)}% | ${r.avgMemoryMb.toStringAsFixed(1)} | $pass |',
      );
    }
    buffer.writeln('');

    // Detailed per-area breakdown
    buffer.writeln('## Detailed Results');
    buffer.writeln('');
    for (final r in results) {
      buffer.writeln('### ${r.area}');
      buffer.writeln('');
      buffer.writeln('| Metric | Value |');
      buffer.writeln('|--------|-------|');
      buffer.writeln('| p50 FPS | ${r.fpsP50.toStringAsFixed(1)} |');
      buffer.writeln('| p95 FPS | ${r.fpsP95.toStringAsFixed(1)} |');
      buffer.writeln(
        '| Frame Build Time p95 (ms) | ${r.buildTimeP95Ms.toStringAsFixed(2)} |',
      );
      buffer.writeln(
        '| Frame Raster Time p95 (ms) | ${r.rasterTimeP95Ms.toStringAsFixed(2)} |',
      );
      buffer.writeln(
        '| Avg Jank Frames % | ${r.avgJankPercent.toStringAsFixed(1)}% |',
      );
      buffer.writeln(
        '| Avg Memory RSS (MB) | ${r.avgMemoryMb.toStringAsFixed(1)} |',
      );
      buffer.writeln(
        '| **Passes (≥55fps p95)** | **${r.passes ? 'YES' : 'NO'}** |',
      );
      buffer.writeln('');

      buffer.writeln('#### Per-Run Breakdown');
      buffer.writeln('');
      buffer.writeln(
        '| Run | Warmup | Frames | Build p50 | Build p95 | Raster p50 | Raster p95 | FPS p50 | FPS p95 | Jank % | Memory (MB) |',
      );
      buffer.writeln(
        '|-----|--------|--------|-----------|-----------|------------|------------|---------|---------|--------|-------------|',
      );
      for (final m in r.measurements) {
        final mem = m.memoryRssBytes != null
            ? (m.memoryRssBytes! / 1e6).toStringAsFixed(1)
            : 'N/A';
        buffer.writeln(
          '| ${m.runIndex} | ${m.isWarmup ? 'Yes' : 'No'} | ${m.frameCount} | ${m.buildTimeP50Ms.toStringAsFixed(2)} | ${m.buildTimeP95Ms.toStringAsFixed(2)} | ${m.rasterTimeP50Ms.toStringAsFixed(2)} | ${m.rasterTimeP95Ms.toStringAsFixed(2)} | ${m.fpsP50.toStringAsFixed(1)} | ${m.fpsP95.toStringAsFixed(1)} | ${m.jankPercent.toStringAsFixed(1)}% | $mem |',
        );
      }
      buffer.writeln('');
    }

    // Overall verdict
    buffer.writeln('## Overall Verdict');
    buffer.writeln('');
    final allPass = results.every((r) => r.passes);
    buffer.writeln(
      allPass
          ? '✅ **ALL AREAS PASS** (p95 ≥ 55fps in all 6 areas)'
          : '❌ **SOME AREAS FAIL** (p95 < 55fps in at least one area)',
    );
    buffer.writeln('');

    await file.writeAsString(buffer.toString());
    return file;
  }
}

/// Helper to get current process memory (RSS).
class MemorySampler {
  static int? currentRssBytes() {
    try {
      // Use ProcessInfo from dart:developer if available
      // For now, return null as fallback - actual implementation
      // would use platform-specific APIs or dart:developer
      return _getRssFromProc();
    } catch (_) {
      return null;
    }
  }

  static int? _getRssFromProc() {
    if (Platform.isLinux || Platform.isAndroid) {
      try {
        final pid = Platform.isAndroid
            ? _getAndroidPid()
            : ProcessInfo.currentRss;
        if (pid != null && Platform.isAndroid) {
          final result = Process.runSync('cat', ['/proc/$pid/status']);
          if (result.exitCode == 0) {
            final lines = (result.stdout as String).split('\n');
            for (final line in lines) {
              if (line.startsWith('VmRSS:')) {
                final parts = line.split(RegExp(r'\s+'));
                if (parts.length >= 2) {
                  return int.tryParse(parts[1])! * 1024; // KB to bytes
                }
              }
            }
          }
        }
      } catch (_) {}
    }
    return null;
  }

  static int? _getAndroidPid() {
    try {
      final result = Process.runSync('adb', [
        'shell',
        'pidof',
        'com.example.hevywork',
      ]);
      if (result.exitCode == 0) {
        final output = (result.stdout as String).trim();
        if (output.isNotEmpty) {
          return int.tryParse(output.split(' ').first);
        }
      }
    } catch (_) {}
    return null;
  }
}

/// Extension to get current RSS from ProcessInfo (Flutter 3.16+).
extension ProcessInfo on Object {
  static int? get currentRss {
    try {
      // This would use dart:developer's ProcessInfo in newer Flutter versions
      // For compatibility, we return null and rely on platform-specific sampling
      return null;
    } catch (_) {
      return null;
    }
  }
}
