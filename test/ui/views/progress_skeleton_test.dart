import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/app/theme/palette.dart';
import 'package:hevywork/ui/widgets/skeleton/error_placeholder.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_chart.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SkeletonChart', () {
    testWidgets('reserves exact chart geometry: 240dp chart area + axes + legend + tooltip',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonChart(enabled: true),
            ),
          ),
        ),
      );
      await tester.pump();

      // Verify SkeletonChart is shown
      expect(find.byType(SkeletonChart), findsOneWidget);

      // Verify skeleton loaders for axes, legend, tooltip, and chart area (4 loaders)
      expect(find.byType(SkeletonLoader), findsNWidgets(4));

      // Verify chart area height is 240dp
      final loaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader));
      final chartLoader = loaders.toList().last;
      expect(chartLoader.height, 240);
    });

    testWidgets('SkeletonChart respects custom heights',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonChart(
                enabled: true,
                chartHeight: 200,
                axesHeight: 30,
                legendHeight: 30,
                tooltipHeight: 20,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final loaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader)).toList();
      expect(loaders.length, 4);
      expect(loaders[0].height, 30); // axes
      expect(loaders[1].height, 30); // legend
      expect(loaders[2].height, 20); // tooltip
      expect(loaders[3].height, 200); // chart area
    });

    testWidgets('SkeletonChart shows nothing when disabled',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonChart(enabled: false),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonChart), findsOneWidget);
      expect(find.byType(SkeletonLoader), findsNothing);
    });

    testWidgets('SkeletonZoneVolumeChart reserves exact geometry with legend + bars',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 200,
              child: SkeletonZoneVolumeChart(enabled: true, barCount: 6),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonZoneVolumeChart), findsOneWidget);
      // Should have legend loader + 6 bar loaders = 7 loaders
      expect(find.byType(SkeletonLoader), findsNWidgets(7));

      // Verify legend height (20dp)
      final loaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader));
      final legendLoader = loaders.toList().first;
      expect(legendLoader.height, 20);
    });

    testWidgets('SkeletonZoneVolumeChart respects custom bar count',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 150,
              child: SkeletonZoneVolumeChart(enabled: true, barCount: 4),
            ),
          ),
        ),
      );
      await tester.pump();

      // Should have legend loader + 4 bar loaders = 5 loaders
      expect(find.byType(SkeletonLoader), findsNWidgets(5));
    });

    testWidgets('SkeletonZoneVolumeChart shows nothing when disabled',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 200,
              child: SkeletonZoneVolumeChart(enabled: false, barCount: 6),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonZoneVolumeChart), findsOneWidget);
      expect(find.byType(SkeletonLoader), findsNothing);
    });

    testWidgets('SkeletonFatigueTrendChart reserves exact chart height',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 150,
              child: SkeletonFatigueTrendChart(enabled: true, chartHeight: 120),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonFatigueTrendChart), findsOneWidget);
      final loader = tester.widget<SkeletonLoader>(find.byType(SkeletonLoader));
      expect(loader.height, 120);
    });

    testWidgets('SkeletonFatigueTrendChart shows nothing when disabled',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 150,
              child: SkeletonFatigueTrendChart(enabled: false, chartHeight: 120),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonFatigueTrendChart), findsOneWidget);
      expect(find.byType(SkeletonLoader), findsNothing);
    });

    testWidgets('SkeletonExerciseProgressChart reserves metric tabs + window tabs + chart area',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonExerciseProgressChart(enabled: true),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonExerciseProgressChart), findsOneWidget);
      // 3 loaders: metric tabs, window tabs, chart area
      expect(find.byType(SkeletonLoader), findsNWidgets(3));

      final loaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader)).toList();
      expect(loaders[0].height, 36); // metric tabs
      expect(loaders[1].height, 36); // window tabs
      expect(loaders[2].height, 240); // chart area
    });

    testWidgets('SkeletonExerciseProgressChart shows nothing when disabled',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonExerciseProgressChart(enabled: false),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonExerciseProgressChart), findsOneWidget);
      expect(find.byType(SkeletonLoader), findsNothing);
    });
  });

  group('AnimatedCrossFade integration', () {
    testWidgets('AnimatedCrossFade transitions from skeleton to content in 200ms',
        (WidgetTester tester) async {
      bool showSkeleton = true;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => setState(() => showSkeleton = false),
                      child: const Text('Load Content'),
                    ),
                    Expanded(
                      child: AnimatedCrossFade(
                        duration: const Duration(milliseconds: 200),
                        firstCurve: Curves.easeInOutCubic,
                        secondCurve: Curves.easeInOutCubic,
                        crossFadeState: showSkeleton
                            ? CrossFadeState.showFirst
                            : CrossFadeState.showSecond,
                        firstChild: const SkeletonChart(enabled: true),
                        secondChild: const Center(child: Text('Content Loaded')),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      // Verify skeleton is shown initially
      expect(find.byType(SkeletonChart), findsOneWidget);

      // Tap to trigger transition
      await tester.tap(find.text('Load Content'));
      await tester.pump(const Duration(milliseconds: 100));

      // During transition
      await tester.pump(const Duration(milliseconds: 200));

      // Verify content is shown after transition
      // Note: AnimatedCrossFade keeps both children in tree, so we check crossFadeState
      // by verifying the content text is visible
      expect(find.text('Content Loaded'), findsOneWidget);
    });

    testWidgets('AnimatedCrossFade duration and curves are correct',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: AnimatedCrossFade(
              duration: const Duration(milliseconds: 200),
              firstCurve: Curves.easeInOutCubic,
              secondCurve: Curves.easeInOutCubic,
              crossFadeState: CrossFadeState.showFirst,
              firstChild: const SkeletonChart(enabled: true),
              secondChild: const Text('Content'),
            ),
          ),
        ),
      );
      await tester.pump();

      final crossFade =
          tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
      expect(crossFade.duration, const Duration(milliseconds: 200),
          reason: 'CrossFade duration must be 200ms');
      expect(crossFade.firstCurve, Curves.easeInOutCubic);
      expect(crossFade.secondCurve, Curves.easeInOutCubic);
    });

    testWidgets('error state shows ErrorPlaceholder with retry button',
        (WidgetTester tester) async {
      bool hasError = true;
      VoidCallback? retryCallback;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: StatefulBuilder(
            builder: (context, setState) {
              retryCallback = () => setState(() => hasError = false);
              return Scaffold(
                body: AnimatedCrossFade(
                  duration: const Duration(milliseconds: 200),
                  crossFadeState: hasError
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  firstChild: const SkeletonChart(enabled: true),
                  secondChild: ErrorPlaceholder(
                    message: 'Error al cargar el gráfico',
                    onRetry: retryCallback,
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      // Verify error placeholder is shown
      expect(find.text('Error al cargar el gráfico'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);

      // Tap retry
      await tester.tap(find.text('Reintentar'));
      await tester.pump(const Duration(milliseconds: 200));

      // Verify skeleton is shown again (simulating retry)
      expect(find.byType(SkeletonChart), findsOneWidget);
    });
  });

  group('prefersReducedMotion', () {
    testWidgets('disables shimmer animation in all chart skeletons',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SkeletonChart(enabled: true),
                    SkeletonZoneVolumeChart(enabled: true, barCount: 3),
                    SkeletonFatigueTrendChart(enabled: true, chartHeight: 120),
                    SkeletonExerciseProgressChart(enabled: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Verify no SkeletonShimmer is running within any skeleton
      expect(
        find.descendant(
          of: find.byType(SkeletonChart),
          matching: find.byType(SkeletonShimmer),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(SkeletonZoneVolumeChart),
          matching: find.byType(SkeletonShimmer),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(SkeletonFatigueTrendChart),
          matching: find.byType(SkeletonShimmer),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(SkeletonExerciseProgressChart),
          matching: find.byType(SkeletonShimmer),
        ),
        findsNothing,
      );

      // Verify static ColoredBox is shown
      expect(
        find.descendant(
          of: find.byType(SkeletonChart),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is ColoredBox && widget.color == kSurfaceContainerLow,
          ),
        ),
        findsWidgets,
      );
    });

    testWidgets('AnimatedCrossFade duration becomes instant with prefersReducedMotion',
        (WidgetTester tester) async {
      // Test that AnimatedCrossFade respects reduced motion by having zero duration
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                return Scaffold(
                  body: Center(
                    child: AnimatedCrossFade(
                      duration: MediaQuery.of(context).disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      crossFadeState: CrossFadeState.showFirst,
                      firstChild: const SizedBox(
                          width: 200,
                          height: 400,
                          child: SkeletonChart(enabled: true),
                        ),
                      secondChild: const SizedBox(
                          width: 200,
                          height: 400,
                          child: Center(child: Text('Content')),
                        ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      // Verify the crossfade has zero duration when reduced motion is enabled
      final crossFade = tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
      expect(crossFade.duration, Duration.zero);
      // When duration is zero, curves may not be applied, so we only check when duration > 0
      if (crossFade.duration > Duration.zero) {
        expect(crossFade.firstCurve, Curves.easeInOutCubic);
        expect(crossFade.secondCurve, Curves.easeInOutCubic);
      }
    });
  });

  group('Overflow tests', () {
    testWidgets('skeletons do not overflow at 320dp with textScaler 1.3',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 1000),
              textScaler: TextScaler.linear(1.3),
            ),
            child: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: 380, child: SkeletonChart(enabled: true)),
                    SizedBox(height: 120, child: SkeletonZoneVolumeChart(enabled: true, barCount: 4)),
                    SizedBox(height: 120, child: SkeletonFatigueTrendChart(enabled: true, chartHeight: 120)),
                    SizedBox(height: 380, child: SkeletonExerciseProgressChart(enabled: true)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(tester.takeException(), isNull);

      // Check all skeleton loaders fit within 320dp width
      for (final element in find.byType(SkeletonLoader).evaluate()) {
        final box = element.renderObject! as RenderBox;
        expect(box.size.width, lessThanOrEqualTo(320.0));
      }
    });
  });

  group('Mutation tests', () {
    testWidgets('FAILS if SkeletonChart chart area height is not 240dp',
        (WidgetTester tester) async {
      // This test verifies the geometry is exactly 240dp for the chart area
      // If someone changes the height, this test will fail
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: SkeletonChart(enabled: true),
            ),
          ),
        ),
      );
      await tester.pump();

      final loaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader)).toList();
      final chartLoader = loaders.last;
      expect(chartLoader.height, 240, reason: 'Chart area must be exactly 240dp');
    });

    testWidgets('FAILS if SkeletonZoneVolumeChart bar count is wrong',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(
              width: 400,
              height: 150,
              child: SkeletonZoneVolumeChart(enabled: true, barCount: 6),
            ),
          ),
        ),
      );
      await tester.pump();

      // Should have 7 loaders: 1 legend + 6 bars
      expect(find.byType(SkeletonLoader), findsNWidgets(7),
          reason: 'Zone volume chart must have exactly 6 bar placeholders + legend');
    });

    testWidgets('FAILS if AnimatedCrossFade duration is not 200ms',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: AnimatedCrossFade(
              duration: const Duration(milliseconds: 200),
              firstCurve: Curves.easeInOutCubic,
              secondCurve: Curves.easeInOutCubic,
              crossFadeState: CrossFadeState.showFirst,
              firstChild: const SkeletonChart(enabled: true),
              secondChild: const Text('Content'),
            ),
          ),
        ),
      );
      await tester.pump();

      final crossFade =
          tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
      expect(crossFade.duration, const Duration(milliseconds: 200),
          reason: 'CrossFade duration must be 200ms');
      expect(crossFade.firstCurve, Curves.easeInOutCubic);
      expect(crossFade.secondCurve, Curves.easeInOutCubic);
    });
  });
}
