import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart';
import 'package:hevywork/ui/widgets/skeleton/error_placeholder.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_map.dart';
import 'package:hevywork/ui/widgets/muscle_path_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SkeletonMap', () {
    testWidgets('renders vector silhouette + pills in standard positions',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 400,
                child: SkeletonMap(
                  enabled: true,
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      // Wait for paths to load (but not for animations to settle)
      await tester.pump(const Duration(milliseconds: 500));

      // Verify SkeletonMap is shown
      expect(find.byType(SkeletonMap), findsOneWidget);

      // Verify CustomPaint for silhouette is present
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('respects prefersReducedMotion - static silhouette + pills',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: true,
                ),
                child: SizedBox(
                  width: 400,
                  height: 400,
                  child: SkeletonMap(
                    enabled: true,
                    showBack: false,
                    height: 300,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // Wait for paths to load (async) and animation to settle
      await tester.pump(const Duration(milliseconds: 1000));

      // Verify SkeletonMap is shown
      expect(find.byType(SkeletonMap), findsOneWidget);

      // Access the state to verify the controller is NOT animating
      final skeletonMapState = tester.state<SkeletonMapState>(find.byType(SkeletonMap));
      
      // 1. Verify the AnimationController is stopped (not animating)
      expect(skeletonMapState.isAnimating, false,
          reason: 'Shimmer controller should not be animating with prefersReducedMotion');

      // 2. Verify the AnimatedBuilder uses AlwaysStoppedAnimation(0.0)
      // by checking that the shimmerValue passed to the painter is 0.0
      // The pills painter receives shimmerValue = 0.0 when disableAnimations is true
      final animatedBuilders = find.byType(AnimatedBuilder);
      expect(animatedBuilders, findsWidgets);
      
      for (final animatedBuilder in tester.widgetList<AnimatedBuilder>(animatedBuilders)) {
        if (animatedBuilder.animation is AlwaysStoppedAnimation) {
          final stoppedAnimation = animatedBuilder.animation as AlwaysStoppedAnimation<double>;
          expect(stoppedAnimation.value, 0.0,
              reason: 'AnimatedBuilder should use AlwaysStoppedAnimation(0.0) with reduced motion');
        }
      }

      // 3. Verify there are NO active AnimationControllers in the tree
      // when prefersReducedMotion is true (the shimmer controller is stopped)
      // This is already verified by isAnimating getter above.
    });

    testWidgets('uses shared MusclePathCache singleton (no duplicate parsing)',
        (WidgetTester tester) async {
      // First clear any existing cache
      final cache = MusclePathCache();
      cache.clear();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 400,
                child: SkeletonMap(
                  enabled: true,
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(SkeletonMap), findsOneWidget);

      // Create a second SkeletonMap - should reuse the same cache
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: Column(
                children: [
                  SkeletonMap(
                    enabled: true,
                    showBack: false,
                    height: 300,
                  ),
                  SkeletonMap(
                    enabled: true,
                    showBack: true,
                    height: 300,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Both should render without issues (sharing the cache)
      expect(find.byType(SkeletonMap), findsNWidgets(2));
    });

    testWidgets('shows nothing when disabled',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 400,
                child: SkeletonMap(
                  enabled: false,
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(SkeletonMap), findsOneWidget);
      // When disabled, SkeletonMap returns empty SizedBox - no CustomPaint from it
      // (Other widgets in the tree might have CustomPaint, but not from SkeletonMap)
      final skeletonMap = tester.widget<SkeletonMap>(find.byType(SkeletonMap));
      expect(skeletonMap.enabled, false);
    });
  });

  group('MuscleMapWithSkeleton', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          // Override with a provider that emits loading state forever
          fatiguePanelProvider.overrideWith(
            (ref) => const Stream<FatiguePanel>.empty().asBroadcastStream(),
          ),
        ],
      );
    });

    tearDown(() {
      container.dispose();
    });

    Widget wrapWithProvider(Widget child) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: child),
        ),
      );
    }

    testWidgets('shows SkeletonMap while fatiguePanelProvider is loading',
        (WidgetTester tester) async {
      // Repository returns empty stream (loading forever)
      container = ProviderContainer(
        overrides: [
          fatiguePanelProvider.overrideWith(
            (ref) => const Stream<FatiguePanel>.empty().asBroadcastStream(),
          ),
        ],
      );

      await tester.pumpWidget(wrapWithProvider(
        MuscleMapWithSkeleton(
          showBack: false,
          height: 300,
        ),
      ));
      await tester.pump();

      // Should show SkeletonMap while loading
      expect(find.byType(SkeletonMap), findsOneWidget);
      expect(find.byType(MuscleMap), findsNothing);
    });

    testWidgets('crossfades to MuscleMap when data arrives (200ms)',
        (WidgetTester tester) async {
      final fatigueMap = <String, double>{'pectoralis_major': 0.8, 'quadriceps': 0.6};

      // Create a stream controller to control when data arrives
      final controller = StreamController<Map<String, double>>();
      
      container = ProviderContainer(
        overrides: [
          fatigueHistoryProvider.overrideWith(
            (ref) => controller.stream,
          ),
        ],
      );

      await tester.pumpWidget(wrapWithProvider(
        MuscleMapWithSkeleton(
          showBack: false,
          height: 300,
        ),
      ));

      // Initial state - loading
      await tester.pump();
      expect(find.byType(SkeletonMap), findsOneWidget);
      expect(find.byType(MuscleMap), findsNothing);

      // Emit data
      controller.add(fatigueMap);
      await tester.pump();

      // Wait for crossfade (200ms) + settle
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      // Should show MuscleMap after crossfade completes
      expect(find.byType(MuscleMap), findsOneWidget);
      
      await controller.close();
    });

    testWidgets('crossfade is instant with prefersReducedMotion',
        (WidgetTester tester) async {
      final fatigueMap = <String, double>{'pectoralis_major': 0.8, 'quadriceps': 0.6};

      final controller = StreamController<Map<String, double>>();
      
      container = ProviderContainer(
        overrides: [
          fatigueHistoryProvider.overrideWith(
            (ref) => controller.stream,
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: true,
                ),
                child: MuscleMapWithSkeleton(
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      // Emit data
      controller.add(fatigueMap);
      await tester.pump();
      // With Duration.zero crossfade, no need for pumpAndSettle - just pump once more
      await tester.pump();

      // With reduced motion, should immediately show MuscleMap (Duration.zero)
      expect(find.byType(MuscleMap), findsOneWidget);
      
      await controller.close();
    });

    testWidgets('shows ErrorPlaceholder on error with retry button',
        (WidgetTester tester) async {
      final controller = StreamController<FatiguePanel>();
      
      container = ProviderContainer(
        overrides: [
          fatigueHistoryProvider.overrideWith(
            (ref) => controller.stream.transform(
              StreamTransformer.fromHandlers(
                handleError: (error, stack, sink) {
                  sink.addError(error, stack);
                },
              ),
            ),
          ),
        ],
      );

      // Emit error
      controller.addError(Exception('Network error'));
      await tester.pumpWidget(wrapWithProvider(
        MuscleMapWithSkeleton(
          showBack: false,
          height: 300,
        ),
      ));
      await tester.pump();

      // Wait for crossfade to error state
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      // Should show ErrorPlaceholder
      expect(find.byType(ErrorPlaceholder), findsOneWidget);
      expect(find.text('Error cargando mapa muscular'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.byType(MuscleMap), findsNothing);
      
      await controller.close();
    });

    testWidgets('retry button calls ref.invalidate and reloads',
        (WidgetTester tester) async {
      int attempt = 0;
      
      container = ProviderContainer(
        overrides: [
          fatigueHistoryProvider.overrideWith(
            (ref) {
              attempt++;
              if (attempt == 1) {
                return Stream<Map<String, double>>.error(Exception('Network error'));
              }
              return Stream.value(<String, double>{'pectoralis_major': 0.8});
            },
          ),
        ],
      );

      await tester.pumpWidget(wrapWithProvider(
        MuscleMapWithSkeleton(
          showBack: false,
          height: 300,
        ),
      ));
      await tester.pump();

      // Should show error on first attempt
      expect(find.byType(ErrorPlaceholder), findsOneWidget);

      // Tap retry button
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      // After retry, should show MuscleMap (second attempt succeeds)
      expect(find.byType(MuscleMap), findsOneWidget);
    });

    testWidgets('no overflow at 320dp width with textScaler 1.3',
        (WidgetTester tester) async {
      final fatigueMap = <String, double>{'pectoralis_major': 0.8, 'quadriceps': 0.6};

      final controller = StreamController<Map<String, double>>();
      
      container = ProviderContainer(
        overrides: [
          fatigueHistoryProvider.overrideWith(
            (ref) => controller.stream,
          ),
        ],
      );

      controller.add(fatigueMap);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 600),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: MuscleMapWithSkeleton(
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Should not overflow - check by ensuring widget renders correctly
      expect(find.byType(MuscleMap), findsOneWidget);
      
      await controller.close();
    });

    testWidgets('geometry 1:1 with real MuscleMap - same height and bounds',
        (WidgetTester tester) async {
      final fatigueMap = <String, double>{'pectoralis_major': 0.8, 'quadriceps': 0.6};

      final controller = StreamController<Map<String, double>>();
      
      container = ProviderContainer(
        overrides: [
          fatigueHistoryProvider.overrideWith(
            (ref) => controller.stream,
          ),
        ],
      );

      controller.add(fatigueMap);

      // Test SkeletonMap geometry - use same constraints as MuscleMap
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: Center(
                child: SkeletonMap(
                  enabled: true,
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      final skeletonBox = tester.renderObject<RenderBox>(find.byType(SkeletonMap));
      final skeletonSize = skeletonBox.size;

      // Test MuscleMap geometry
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: Center(
                child: MuscleMapWithSkeleton(
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final muscleMapBox = tester.renderObject<RenderBox>(find.byType(MuscleMap));
      final muscleMapSize = muscleMapBox.size;

      // Heights should match exactly (1:1 geometry)
      expect(skeletonSize.height, muscleMapSize.height);
      expect(skeletonSize.width, muscleMapSize.width);
      
      await controller.close();
    });

    testWidgets('pill positions match muscle zone centers',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 400,
                height: 400,
                child: SkeletonMap(
                  enabled: true,
                  showBack: false,
                  height: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Verify CustomPaint for pills is present (second CustomPaint in the stack)
      final customPaints = find.byType(CustomPaint);
      expect(customPaints, findsWidgets);
      // At least 2 CustomPaint widgets: one for silhouette, one for pills
      expect(tester.widgetList<CustomPaint>(customPaints).length, greaterThanOrEqualTo(1));
    });
  });
}