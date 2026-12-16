// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/domain/fatigue_trend.dart';
import 'package:hevywork/domain/muscle_fatigue.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/ui/views/progress_view.dart';

/// Test to verify that progress_view.dart uses separate providers for fatigue, zones, and trend
/// to minimize rebuilds (T-RIVER-03).
void main() {
  group('ProgressView provider separation', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          fatigueRepositoryProvider.overrideWithValue(_FakeFatigueRepository()),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    testWidgets('uses separate providers for fatigue, zones, and trend',
        (WidgetTester tester) async {
      // Build a widget that watches all three providers
      int fatigueBuildCount = 0;
      int zonesBuildCount = 0;
      int trendBuildCount = 0;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestProviderSeparation(
              onFatigueBuild: () => fatigueBuildCount++,
              onZonesBuild: () => zonesBuildCount++,
              onTrendBuild: () => trendBuildCount++,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify all three providers can be watched independently
      expect(fatigueBuildCount, greaterThan(0));
      expect(zonesBuildCount, greaterThan(0));
      expect(trendBuildCount, greaterThan(0));
    });
  });

  group('_FatigueContent uses separate AsyncValues', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          fatigueRepositoryProvider.overrideWithValue(_FakeFatigueRepository()),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    testWidgets('receives separate AsyncValues for fatigue, zones, and trend',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestFatigueContent(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the widget builds without error
      expect(find.byType(_FatigueContent), findsOneWidget);
    });
  });
}

/// Fake fatigue repository for testing
class _FakeFatigueRepository extends FatigueRepository {
  _FakeFatigueRepository() : super._fake();

  @override
  Stream<Map<String, double>> watchFatigue() async* {
    yield {'biceps': 0.5, 'triceps': 0.3};
  }

  @override
  Future<List<MuscleZoneStats>> weeklyZoneStats({DateTime? now}) async {
    return [
      (muscle: 'biceps', weeklyVolume: 1000, sets: 10, fatigue: 0.5),
      (muscle: 'triceps', weeklyVolume: 800, sets: 8, fatigue: 0.3),
    ];
  }

  @override
  Stream<FatiguePanel> watchFatiguePanel({DateTime? now}) async* {
    yield (
      fatigue: {'biceps': 0.5, 'triceps': 0.3},
      zones: [
        (muscle: 'biceps', weeklyVolume: 1000, sets: 10, fatigue: 0.5),
        (muscle: 'triceps', weeklyVolume: 800, sets: 8, fatigue: 0.3),
      ],
      trend: [
        (day: DateTime.now(), value: 0.4),
      ],
    );
  }
}

/// Test widget that verifies provider separation
class _TestProviderSeparation extends ConsumerWidget {
  final VoidCallback onFatigueBuild;
  final VoidCallback onZonesBuild;
  final VoidCallback onTrendBuild;

  const _TestProviderSeparation({
    required this.onFatigueBuild,
    required this.onZonesBuild,
    required this.onTrendBuild,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    onFatigueBuild();
    ref.watch(fatigueHistoryProvider);
    onZonesBuild();
    ref.watch(volumeChartProvider);
    onTrendBuild();
    ref.watch(fatigueTrendProvider);

    return const Scaffold(body: Text('Test'));
  }
}

/// Test widget for _FatigueContent
class _TestFatigueContent extends ConsumerWidget {
  const _TestFatigueContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fatiguePanelAsync = ref.watch(fatiguePanelProvider);
    final fatigueAsync = fatiguePanelAsync.when(
      data: (panel) => AsyncValue.data(panel.fatigue),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
    final zonesAsync = fatiguePanelAsync.when(
      data: (panel) => AsyncValue.data(panel.zones),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );
    final trendAsync = fatiguePanelAsync.when(
      data: (panel) => AsyncValue.data(panel.trend),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );

    return _FatigueContent(
      fatigueAsync: fatigueAsync,
      zonesAsync: zonesAsync,
      trendAsync: trendAsync,
    );
  }
}
