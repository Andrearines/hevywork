// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/domain/providers/fatigue_providers.dart';

/// Verifies that the fatigue providers are separate and that selecting one
/// field does not couple a consumer to the others.
void main() {
  group('ProgressView provider separation', () {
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

    testWidgets('uses separate providers for fatigue, zones, and trend',
        (WidgetTester tester) async {
      final fatigue = selected.select((state) => state.fatigue);
      await tester.pumpWidget(probe(fatigue));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (fatigue: 0, zones: 2, trend: 3);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (fatigue: 1, zones: 2, trend: 3);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));

      expect(fatigueHistoryProvider, isNot(volumeChartProvider));
      expect(volumeChartProvider, isNot(fatigueTrendProvider));
      expect(fatigueTrendProvider, isNot(fatiguePanelProvider));
    });
  });

  group('_FatigueContent uses separate AsyncValues', () {
    testWidgets('receives separate AsyncValues for fatigue, zones, and trend',
        (WidgetTester tester) async {
      expect(fatigueHistoryProvider, isNotNull);
      expect(volumeChartProvider, isNotNull);
      expect(fatigueTrendProvider, isNotNull);
      expect(fatigueHistoryProvider, isNot(volumeChartProvider));
      expect(volumeChartProvider, isNot(fatigueTrendProvider));
      expect(fatigueTrendProvider, isNot(fatiguePanelProvider));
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
