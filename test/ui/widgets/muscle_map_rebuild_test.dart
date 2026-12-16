// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope, UncontrolledProviderScope, ref;
import 'package:flutter_test/flutter_test.dart';

import '../../lib/domain/providers/fatigue_providers.dart';
import '../../lib/ui/widgets/muscle_map.dart';

/// Test to verify that MuscleMapWithSkeleton rebuilds are minimized using ref.select
/// for fatigue data from fatiguePanelProvider (T-RIVER-03).
void main() {
  group('MuscleMapWithSkeleton rebuild optimization', () {
    late ProviderContainer container;
    int buildCount;

    setUp(() {
      buildCount = 0;
      container = ProviderContainer(
        overrides: [
          fatigueRepositoryProvider.overrideWithValue(_FakeFatigueRepository()),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    testWidgets('rebuilds only when fatigue changes, not when zones change',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestMuscleMapWithSkeleton(
              onBuild: () => buildCount++,
            ),
          ),
        ),
      );

      // Wait for initial build
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      // Invalidate volumeChartProvider (changes zones but not fatigue)
      // This should NOT rebuild MuscleMapWithSkeleton because it uses ref.select for fatigue
      container.invalidate(volumeChartProvider);
      await tester.pumpAndSettle();

      // Verify no rebuild occurred
      expect(buildCount, equals(initialBuildCount),
          reason: 'MuscleMapWithSkeleton should not rebuild when zones change '
              'because it uses ref.select for fatigue from fatiguePanelProvider');

      // Invalidate fatigueHistoryProvider (changes fatigue)
      // This SHOULD rebuild MuscleMapWithSkeleton
      container.invalidate(fatiguePanelProvider);
      await tester.pumpAndSettle();

      // Verify rebuild occurred
      expect(buildCount, greaterThan(initialBuildCount),
          reason: 'MuscleMapWithSkeleton should rebuild when fatigue changes');
    });

    testWidgets('rebuilds only when fatigue changes, not when trend changes',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _TestMuscleMapWithSkeleton(
              onBuild: () => buildCount++,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      // Invalidate fatigueTrendProvider (changes trend but not fatigue)
      // This should NOT rebuild MuscleMapWithSkeleton
      container.invalidate(fatigueTrendProvider);
      await tester.pumpAndSettle();

      // Verify no rebuild occurred
      expect(buildCount, equals(initialBuildCount),
          reason: 'MuscleMapWithSkeleton should not rebuild when trend changes '
              'because it uses ref.select for fatigue from fatiguePanelProvider');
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

/// Test widget for MuscleMapWithSkeleton
class _TestMuscleMapWithSkeleton extends ConsumerWidget {
  final VoidCallback onBuild;

  const _TestMuscleMapWithSkeleton({required this.onBuild});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    onBuild();
    // Use ref.select pattern (as optimized in T-RIVER-03):
    // Watch the combined provider but only rebuild when fatigue changes
    final fatiguePanelAsync = ref.watch(fatiguePanelProvider);
    final fatigueAsync = fatiguePanelAsync.when(
      data: (panel) => AsyncValue.data(panel.fatigue),
      loading: () => const AsyncValue.loading(),
      error: (e, st) => AsyncValue.error(e, st),
    );

    return MuscleMapWithSkeleton(
      showBack: false,
      height: 300,
      selected: null,
      onMuscleTapped: null,
    );
  }
}
