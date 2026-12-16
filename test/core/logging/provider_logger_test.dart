// Tests for ProviderLogger and StartupMetrics (T-RIVER-04, T-PERF-02)

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/core/logging/provider_logger.dart';

void main() {
  group('ProviderLogger', () {
    late ProviderLogger logger;
    late ProviderContainer container;

    setUp(() {
      logger = ProviderLogger();
      container = ProviderContainer(observers: [logger]);
    });

    tearDown(() {
      container.dispose();
    });

    test('logs CREATE when provider is added', () {
      // Provider must have a name for the logger to track it
      final testProvider = Provider<String>((ref) => 'test', name: 'testProvider');
      
      container.read(testProvider);
      
      expect(logger.logs.any((log) => log.contains('[ProviderLogger] CREATE')), isTrue);
      expect(logger.logs.any((log) => log.contains('testProvider')), isTrue);
    });

    test('logs DISPOSE when provider is disposed', () {
      final testProvider = Provider<String>((ref) => 'test', name: 'testProvider');
      
      container.read(testProvider);
      container.dispose();
      
      expect(logger.logs.any((log) => log.contains('[ProviderLogger] DISPOSE')), isTrue);
      expect(logger.logs.any((log) => log.contains('testProvider')), isTrue);
    });

    test('logs ERROR when provider fails', () {
      final failingProvider = Provider<String>((ref) => throw StateError('fail'), name: 'failingProvider');
      
      expect(() => container.read(failingProvider), throwsStateError);
      
      expect(logger.logs.any((log) => log.contains('[ProviderLogger] ERROR')), isTrue);
      expect(logger.logs.any((log) => log.contains('failingProvider')), isTrue);
    });

    test('clearLogs clears the log history', () {
      final testProvider = Provider<String>((ref) => 'test', name: 'testProvider');
      container.read(testProvider);
      
      expect(logger.logs.isNotEmpty, isTrue);
      
      logger.clearLogs();
      
      expect(logger.logs.isEmpty, isTrue);
    });
  });

  group('StartupMetrics', () {
    test('tracks provider initialization times', () {
      final metrics = StartupMetrics();
      
      metrics.markProviderInit('provider1');
      metrics.markProviderInit('provider2');
      
      // Simulate some work
      Future.delayed(Duration.zero, () {});
      
      metrics.markProviderReady('provider1');
      metrics.markProviderReady('provider2');
      
      final json = metrics.toJson();
      
      expect(json['providerInitMs'], isA<Map>());
      expect(json['providerInitMs']['provider1'], greaterThanOrEqualTo(0));
      expect(json['providerInitMs']['provider2'], greaterThanOrEqualTo(0));
    });

    test('tracks first frame and interactive times', () {
      final metrics = StartupMetrics();
      
      metrics.markFirstFrame();
      metrics.markInteractive();
      
      final json = metrics.toJson();
      
      expect(json['firstFrameMs'], greaterThanOrEqualTo(0));
      expect(json['timeToInteractiveMs'], greaterThanOrEqualTo(0));
    });

    test('printSummary does not throw', () {
      final metrics = StartupMetrics();
      metrics.markProviderInit('test');
      metrics.markProviderReady('test');
      metrics.markFirstFrame();
      metrics.markInteractive();
      
      // Just verify it doesn't throw
      metrics.printSummary();
    });
  });

  group('ProviderLogger with autoDispose providers', () {
    test('autoDispose provider is disposed when no longer listened', () {
      final logger = ProviderLogger();
      final container = ProviderContainer(observers: [logger]);
      
      final autoDisposeProvider = FutureProvider.autoDispose<String>((ref) async => 'value', name: 'autoDisposeProvider');
      
      // Read the provider to initialize it
      final future = container.read(autoDisposeProvider.future);
      
      // Wait for it to complete
      container.pump();
      
      // Dispose the container (which should dispose the provider)
      container.dispose();
      
      expect(logger.logs.any((log) => log.contains('[ProviderLogger] CREATE')), isTrue);
      expect(logger.logs.any((log) => log.contains('[ProviderLogger] DISPOSE')), isTrue);
    });
  });
}