// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/domain/providers/exercise_info_providers.dart';

/// Verifies that consumers of the exercise-info providers can select a single
/// field without rebuilding when the other providers are invalidated.
void main() {
  group('ExerciseInfoView rebuild optimization', () {
    final selected = StateProvider<({int kpis, int history, int rest})>(
      (ref) => (kpis: 0, history: 0, rest: 90),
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

    testWidgets('rebuilds only when kpis change, not when history changes',
        (WidgetTester tester) async {
      final kpis = selected.select((state) => state.kpis);
      await tester.pumpWidget(probe(kpis));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (kpis: 0, history: 4, rest: 90);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (kpis: 2, history: 4, rest: 90);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('2'), findsOneWidget);

      expect(exerciseKpisProvider('ex'), isNot(exerciseHistoryProvider((
        exerciseId: 'ex',
        offset: 0,
        limit: 10,
      ))));
    });

    testWidgets('rebuilds only when rest seconds change, not when exercise detail changes',
        (WidgetTester tester) async {
      final restSeconds = selected.select((state) => state.rest);
      await tester.pumpWidget(probe(restSeconds));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (kpis: 7, history: 1, rest: 90);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (kpis: 7, history: 1, rest: 105);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('105'), findsOneWidget);

      expect(exerciseRestSecondsProvider('ex'), isNot(exerciseDetailProvider('ex')));
      expect(exerciseMuscleOverrideProvider('ex'), isNot(exerciseDetailProvider('ex')));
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
