import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/app/theme/palette.dart';
import 'package:hevywork/ui/unit_system_scope.dart';
import 'package:hevywork/ui/widgets/live_fatigue_section.dart';
import 'package:hevywork/ui/widgets/skeleton/error_placeholder.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_table.dart';

int _probeBuilds = 0;
final Provider<int> _probeProvider = Provider<int>((ref) => ++_probeBuilds);

double _opacityOf(WidgetTester tester, Finder descendant) {
  return tester.widget<FadeTransition>(
    find.ancestor(
      of: descendant,
      matching: find.byType(FadeTransition),
    ).first,
  ).opacity.value;
}

class _RetryConsumer extends ConsumerWidget {
  const _RetryConsumer({required this.provider});

  final Provider<int> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(provider);
    return Column(
      children: [
        Text('value:$value'),
        ErrorPlaceholder(
          message: 'Error',
          onRetry: () => ref.invalidate(provider),
        ),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => _probeBuilds = 0);

  group('SkeletonTable', () {
    testWidgets('shows fixed header + 48dp rows with correct columns (fatigue zones)',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonTable(
                columns: SkeletonTablePresets.fatigueZones,
                columnWidths: SkeletonTablePresets.fatigueZonesWidths,
                rowCount: 6,
                rowHeight: 48,
                headerHeight: 28,
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonTable), findsOneWidget);

      final allLoaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader));
      final headerLoaders = allLoaders.where((l) => l.height == 28).toList();
      expect(headerLoaders.length, 4, reason: 'Should have 4 header cells');

      final cellLoaders = allLoaders.where((l) => l.height != 28).toList();
      expect(cellLoaders.length, 24, reason: 'Should have 6 rows × 4 columns');

      for (final loader in cellLoaders) {
        expect(loader.height, closeTo(28.8, 0.1));
      }
    });

    testWidgets('shows fixed header + 48dp rows with correct columns (workout sets)',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 400,
              child: SkeletonTable(
                columns: SkeletonTablePresets.workoutSets,
                columnWidths: SkeletonTablePresets.workoutSetsWidths,
                rowCount: 6,
                rowHeight: 48,
                headerHeight: 28,
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonTable), findsOneWidget);

      final allLoaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader));
      final headerLoaders = allLoaders.where((l) => l.height == 28).toList();
      expect(headerLoaders.length, 6, reason: 'Should have 6 header cells');

      final cellLoaders = allLoaders.where((l) => l.height != 28).toList();
      expect(cellLoaders.length, 36, reason: 'Should have 6 rows × 6 columns');
    });

    testWidgets('uses animated shimmer in every cell', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonTable(
                columns: SkeletonTablePresets.fatigueZones,
                columnWidths: SkeletonTablePresets.fatigueZonesWidths,
                rowCount: 2,
                rowHeight: 48,
                headerHeight: 28,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final shimmers = find.descendant(
        of: find.byType(SkeletonTable),
        matching: find.byType(SkeletonShimmer),
      );
      expect(shimmers, findsNWidgets(12));
      expect(
        find.descendant(
          of: find.byType(SkeletonTable),
          matching: find.byType(ShaderMask),
        ),
        findsNWidgets(12),
      );

      final state = tester.state<SkeletonShimmerState>(shimmers.first);
      expect(state.controller.duration, const Duration(milliseconds: 1500));
      expect(state.controller.isAnimating, isTrue);
      expect(state.curve.curve, Curves.easeInOut);

      final before = state.gradient.begin;
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.gradient.begin, isNot(before));
    });

    testWidgets('shows nothing when disabled', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonTable(
                columns: SkeletonTablePresets.fatigueZones,
                enabled: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonTable), findsOneWidget);
      expect(find.byType(SkeletonLoader), findsNothing);
    });

    testWidgets('respects prefersReducedMotion - static cells, no animation',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: SizedBox(
                width: 400,
                height: 400,
                child: SkeletonTable(
                  columns: SkeletonTablePresets.fatigueZones,
                  columnWidths: SkeletonTablePresets.fatigueZonesWidths,
                  rowCount: 3,
                  rowHeight: 48,
                  headerHeight: 28,
                  enabled: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(SkeletonShimmer), findsNothing);
      expect(find.byType(ShaderMask), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SkeletonTable),
          matching: find.byType(AnimatedBuilder),
        ),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == kSurfaceContainerLow,
        ),
        findsWidgets,
      );
      expect(find.byType(SkeletonLoader), findsWidgets);
    });

    testWidgets('does not overflow at 320dp with 1.3 text scaler',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: SkeletonTable(
                columns: SkeletonTablePresets.fatigueZones,
                rowCount: 6,
                rowHeight: 48,
                headerHeight: 28,
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.takeException(), isNull);
      expect(find.byType(SkeletonTable), findsOneWidget);
      for (final element in find.byType(SkeletonTable).evaluate()) {
        final box = element.renderObject! as RenderBox;
        expect(box.size.width, lessThanOrEqualTo(320.0));
      }
    });

    testWidgets('workout sets table does not overflow at 600dp with 1.3 text scaler',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(600, 640),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: SkeletonTable(
                columns: SkeletonTablePresets.workoutSets,
                columnWidths: SkeletonTablePresets.workoutSetsWidths,
                rowCount: 6,
                rowHeight: 48,
                headerHeight: 28,
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.takeException(), isNull);
      expect(find.byType(SkeletonTable), findsOneWidget);
      for (final element in find.byType(SkeletonTable).evaluate()) {
        final box = element.renderObject! as RenderBox;
        expect(box.size.width, lessThanOrEqualTo(600.0));
      }
    });
  });

  group('SkeletonTableCrossFade', () {
    testWidgets('shows skeleton while loading, crossfades to content on data',
        (WidgetTester tester) async {
      final loadingNotifier = ValueNotifier<bool>(true);
      addTearDown(loadingNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: loadingNotifier,
              builder: (context, isLoading, _) {
                return SkeletonTableCrossFade(
                  columns: SkeletonTablePresets.fatigueZones,
                  columnWidths: SkeletonTablePresets.fatigueZonesWidths,
                  rowCount: 4,
                  isLoading: isLoading,
                  content: const _FakeContent(),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(_opacityOf(tester, find.byType(SkeletonTable)), 1.0);
      expect(_opacityOf(tester, find.byType(_FakeContent)), 0.0);

      loadingNotifier.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final skeletonOpacity = _opacityOf(tester, find.byType(SkeletonTable));
      final contentOpacity = _opacityOf(tester, find.byType(_FakeContent));
      expect(skeletonOpacity, greaterThan(0.0));
      expect(skeletonOpacity, lessThan(1.0));
      expect(contentOpacity, greaterThan(0.0));
      expect(contentOpacity, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(_opacityOf(tester, find.byType(SkeletonTable)), 0.0);
      expect(_opacityOf(tester, find.byType(_FakeContent)), 1.0);
    });

    testWidgets('crossfade duration is 200ms with easeInOutCubic',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SkeletonTableCrossFade(
              columns: SkeletonTablePresets.fatigueZones,
              columnWidths: SkeletonTablePresets.fatigueZonesWidths,
              rowCount: 4,
              isLoading: true,
              content: const _FakeContent(),
            ),
          ),
        ),
      );
      await tester.pump();

      final crossFade = tester.widget<AnimatedCrossFade>(
        find.byType(AnimatedCrossFade),
      );
      expect(crossFade.duration, const Duration(milliseconds: 200));
      expect(crossFade.firstCurve, Curves.easeInOutCubic);
      expect(crossFade.secondCurve, Curves.easeInOutCubic);
    });

    testWidgets('prefersReducedMotion makes crossfade instant',
        (WidgetTester tester) async {
      final loadingNotifier = ValueNotifier<bool>(true);
      addTearDown(loadingNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: ValueListenableBuilder<bool>(
                valueListenable: loadingNotifier,
                builder: (context, isLoading, _) {
                  return SkeletonTableCrossFade(
                    columns: SkeletonTablePresets.fatigueZones,
                    columnWidths: SkeletonTablePresets.fatigueZonesWidths,
                    rowCount: 4,
                    isLoading: isLoading,
                    content: const _FakeContent(),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AnimatedCrossFade), findsNothing);
      expect(find.byType(SkeletonTable), findsOneWidget);
      expect(find.byType(SkeletonShimmer), findsNothing);
      expect(find.byType(_FakeContent), findsNothing);

      loadingNotifier.value = false;
      await tester.pump();

      expect(find.byType(SkeletonTable), findsNothing);
      expect(find.byType(_FakeContent), findsOneWidget);
      expect(find.byType(AnimatedCrossFade), findsNothing);
    });

    testWidgets('error replaces content in the reserved space and retries',
        (WidgetTester tester) async {
      bool retried = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SkeletonTableCrossFade(
              columns: SkeletonTablePresets.workoutSets,
              columnWidths: SkeletonTablePresets.workoutSetsWidths,
              rowCount: 4,
              error: Object(),
              onRetry: () => retried = true,
              errorMessage: 'Error cargando series',
              content: const _FakeContent(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ErrorPlaceholder), findsOneWidget);
      expect(find.text('Error cargando series'), findsOneWidget);
      final reserved = tester.widget<SizedBox>(
        find.ancestor(
          of: find.byType(ErrorPlaceholder),
          matching: find.byType(SizedBox),
        ).first,
      );
      expect(reserved.height, 48 * 4 + 28);

      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      expect(retried, isTrue);
    });
  });

  group('ErrorPlaceholder integration', () {
    testWidgets('retry invalidates the Riverpod provider',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: _RetryConsumer(provider: _probeProvider),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('value:1'), findsOneWidget);
      expect(_probeBuilds, 1);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.text('value:2'), findsOneWidget);
      expect(_probeBuilds, 2);
    });

    testWidgets('LiveFatigueSection shows ErrorPlaceholder and retries',
        (WidgetTester tester) async {
      bool retried = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: UnitSystemScope(
              unitSystem: 'metric',
              child: LiveFatigueSection(
                error: Object(),
                onRetry: () => retried = true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ErrorPlaceholder), findsOneWidget);
      expect(find.text('Error cargando fatiga'), findsOneWidget);

      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      expect(retried, isTrue);
    });
  });
}

class _FakeContent extends StatelessWidget {
  const _FakeContent();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 200,
      width: 400,
      child: Center(child: Text('Real Content')),
    );
  }
}
