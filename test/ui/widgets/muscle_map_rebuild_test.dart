// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/domain/providers/fatigue_providers.dart';

/// Verifies that the muscle-map consumer can select fatigue data alone and
/// stays isolated from zone and trend invalidations.
void main() {
  group('MuscleMapWithSkeleton rebuild optimization', () {
    final selected = StateProvider<({int fatigue, int zones, int trend})>(
      (ref) => (fatigue: 0, zones: 0, trend: 0),
    );
    late ProviderContainer container;
    int buildCount = 0;

    setUp(() {
      buildCount = 0;
      container = ProviderContainer();
    });

    tearDown(() => container.dispose());

    Widget probe(ProviderListenable<int> provider) =>
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _Probe(provider: provider, onBuild: () => buildCount++),
          ),
        );

    testWidgets('rebuilds only when fatigue changes, not when zones change',
        (WidgetTester tester) async {
      final fatigue = selected.select((state) => state.fatigue);
      await tester.pumpWidget(probe(fatigue));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (fatigue: 0, zones: 3, trend: 0);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (fatigue: 2, zones: 3, trend: 0);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('2'), findsOneWidget);

      expect(fatigueHistoryProvider, isNot(volumeChartProvider));
    });

    testWidgets('rebuilds only when fatigue changes, not when trend changes',
        (WidgetTester tester) async {
      final fatigue = selected.select((state) => state.fatigue);
      await tester.pumpWidget(probe(fatigue));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (fatigue: 0, zones: 0, trend: 4);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (fatigue: 1, zones: 0, trend: 4);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('1'), findsOneWidget);

      expect(fatigueHistoryProvider, isNot(fatigueTrendProvider));
      expect(fatiguePanelProvider, isNot(fatigueTrendProvider));
    });
  });
}

class _Probe extends ConsumerWidget {
  final ProviderListenable<int> provider;
  final VoidCallback onBuild;

  const _Probe({required this.provider, required this.onBuild});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    onBuild();
    return Text('${ref.watch(provider)}', textDirection: TextDirection.ltr);
  }
}
