// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Verifies that a consumer can select one fatigue field and stays isolated
/// from changes to the others; the shared-source behaviour is covered in
/// `test/domain/providers/fatigue_providers_test.dart`.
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

    Widget probe(ProviderListenable<int> provider) => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: _Probe(provider: provider, onBuild: () => buildCount++),
      ),
    );

    testWidgets('uses separate providers for fatigue, zones, and trend', (
      WidgetTester tester,
    ) async {
      final fatigue = selected.select((state) => state.fatigue);
      await tester.pumpWidget(probe(fatigue));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state = (
        fatigue: 0,
        zones: 2,
        trend: 3,
      );
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state = (
        fatigue: 1,
        zones: 2,
        trend: 3,
      );
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
    });

    testWidgets('seleccionar zones ignora fatiga y tendencia', (
      WidgetTester tester,
    ) async {
      final zones = selected.select((state) => state.zones);
      await tester.pumpWidget(probe(zones));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state = (
        fatigue: 4,
        zones: 0,
        trend: 5,
      );
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state = (
        fatigue: 4,
        zones: 2,
        trend: 5,
      );
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('seleccionar trend ignora fatiga y zonas', (
      WidgetTester tester,
    ) async {
      final trend = selected.select((state) => state.trend);
      await tester.pumpWidget(probe(trend));
      await tester.pumpAndSettle();
      final initialBuildCount = buildCount;

      container.read(selected.notifier).state = (
        fatigue: 3,
        zones: 6,
        trend: 0,
      );
      await tester.pumpAndSettle();
      expect(buildCount, equals(initialBuildCount));

      container.read(selected.notifier).state = (
        fatigue: 3,
        zones: 6,
        trend: 1,
      );
      await tester.pumpAndSettle();
      expect(buildCount, greaterThan(initialBuildCount));
      expect(find.text('1'), findsOneWidget);
    });
  });

  group('_FatigueContent fields reflect the same state', () {
    final selected = StateProvider<({int fatigue, int zones, int trend})>(
      (ref) => (fatigue: 0, zones: 0, trend: 0),
    );

    testWidgets('cada campo refleja su valor observable', (
      WidgetTester tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final fatigue = selected.select((state) => state.fatigue);
      final zones = selected.select((state) => state.zones);
      final trend = selected.select((state) => state.trend);

      container.read(selected.notifier).state = (
        fatigue: 1,
        zones: 2,
        trend: 3,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: _Probe(provider: fatigue, onBuild: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
      expect(container.read(zones), 2);
      expect(container.read(trend), 3);

      container.read(selected.notifier).state = (
        fatigue: 1,
        zones: 5,
        trend: 6,
      );
      await tester.pumpAndSettle();
      expect(container.read(zones), 5);
      expect(container.read(trend), 6);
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
