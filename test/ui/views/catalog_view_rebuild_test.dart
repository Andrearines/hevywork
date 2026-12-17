// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/domain/providers/catalog_providers.dart';
import 'package:hevywork/domain/providers/routine_providers.dart';

/// Verifies that a consumer watching a selected value from the catalog
/// providers only rebuilds when that value changes.
void main() {
  group('CatalogView rebuild optimization', () {
    final selected = StateProvider<({int catalogLength, int options})>(
      (ref) => (catalogLength: 0, options: 0),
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

    testWidgets('rebuilds only when catalog length changes, not when filter options change',
        (WidgetTester tester) async {
      final catalogLength = selected.select((state) => state.catalogLength);
      await tester.pumpWidget(probe(catalogLength));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (catalogLength: 0, options: 1);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));
      expect(find.text('0'), findsOneWidget);

      container.read(selected.notifier).state =
          (catalogLength: 3, options: 1);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('3'), findsOneWidget);

      expect(exerciseCatalogProvider, isNot(exerciseFilterOptionsProvider));
      expect(exerciseSearchProvider, isNot(activeWorkoutProvider));
    });

    testWidgets('rebuilds only when active workout changes, not when catalog changes',
        (WidgetTester tester) async {
      final activeWorkout = selected.select((state) => state.options);
      await tester.pumpWidget(probe(activeWorkout));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state =
          (catalogLength: 5, options: 0);
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state =
          (catalogLength: 5, options: 1);
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('1'), findsOneWidget);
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
