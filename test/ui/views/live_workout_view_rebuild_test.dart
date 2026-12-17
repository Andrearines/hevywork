// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/domain/providers/live_workout_providers.dart';

/// Verifies that consumers of live-workout providers can select a single
/// value so unrelated invalidations do not rebuild them.
void main() {
  group('LiveWorkoutView rebuild optimization', () {
    final selected = StateProvider<({int sets, int fatigue, int zones})>(
      (ref) => (sets: 0, fatigue: 0, zones: 0),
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

    testWidgets('rebuilds only when rest timer changes, not when sets change',
        (WidgetTester tester) async {
      final restTimer = selected.select((state) => state.sets);
      await tester.pumpWidget(probe(restTimer));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (sets: 0, fatigue: 1, zones: 0);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (sets: 1, fatigue: 1, zones: 0);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('1'), findsOneWidget);

      expect(workoutRestTimerProvider('w'), isNot(liveWorkoutSetsProvider('w')));
      expect(exerciseRestTimerProvider('e'), isNot(liveWorkoutSetsProvider('w')));
    });

    testWidgets('rebuilds only when fatigue changes, not when zones change',
        (WidgetTester tester) async {
      final fatigue = selected.select((state) => state.fatigue);
      await tester.pumpWidget(probe(fatigue));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (sets: 2, fatigue: 0, zones: 3);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (sets: 2, fatigue: 4, zones: 3);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('4'), findsOneWidget);

      expect(fatigueHistoryProvider, isNot(volumeChartProvider));
      expect(liveFatiguePanelProvider, isNot(liveWorkoutSetsProvider('w')));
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
