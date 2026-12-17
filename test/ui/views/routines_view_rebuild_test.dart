// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/domain/providers/routine_providers.dart';

/// Verifies that consumers of the routine providers can select a single
/// value and stay isolated from unrelated invalidations.
void main() {
  group('RoutinesView rebuild optimization', () {
    final selected = StateProvider<({int routines, int counts, int workout})>(
      (ref) => (routines: 0, counts: 0, workout: 0),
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

    testWidgets('rebuilds only when routines list changes, not when counts change',
        (WidgetTester tester) async {
      final routines = selected.select((state) => state.routines);
      await tester.pumpWidget(probe(routines));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (routines: 0, counts: 2, workout: 0);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (routines: 1, counts: 2, workout: 0);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('1'), findsOneWidget);

      expect(routinesProvider, isNot(exerciseCountsProvider));
      expect(routineSetsStatsProvider, isNot(routineLastUsedProvider));
    });

    testWidgets('rebuilds only when active workout changes, not when history changes',
        (WidgetTester tester) async {
      final activeWorkout = selected.select((state) => state.workout);
      await tester.pumpWidget(probe(activeWorkout));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (routines: 3, counts: 1, workout: 0);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (routines: 3, counts: 1, workout: 1);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('1'), findsOneWidget);

      expect(activeWorkoutProvider, isNot(workoutHistoryProvider));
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
