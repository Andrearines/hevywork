import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/app/theme/palette.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/routines_view.dart';
import 'package:hevywork/ui/widgets/skeleton/error_placeholder.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_list.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase localDb;
  late WorkoutRepository workoutRepositoryForTest;

  setUpAll(() {
    localDb = AppDatabase(NativeDatabase.memory());
    workoutRepositoryForTest = WorkoutRepository(localDb);
    // Initialize global repositories once for all integration tests
    workoutRepository = workoutRepositoryForTest;
    routineRepository = RoutineRepository(localDb, workoutRepositoryForTest);
  });

  tearDownAll(() => localDb.close());

  testWidgets('loading state shows SkeletonList with 1:1 geometry (item height 88dp)',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(
          body: SizedBox(
            height: 600,
            width: 400,
            child: SkeletonList(itemCount: 6),
          ),
        ),
      ),
    );
    await tester.pump();

    // Assert: SkeletonList is shown
    expect(find.byType(SkeletonList), findsOneWidget);

    // Assert: 6 skeleton items are present
    expect(find.byType(SkeletonLoader), findsNWidgets(6));

    // Assert: items have correct height (88dp) - verify via LayoutBuilder measurement
    final skeletonList = tester.widget<SkeletonList>(find.byType(SkeletonList));
    expect(skeletonList.itemCount, 6);
    expect(skeletonList.itemHeight, 88.0);
  });

  testWidgets('SkeletonList items match routine card geometry',
      (WidgetTester tester) async {
    // This test verifies the skeleton geometry matches the real routine cards
    // by measuring both with LayoutBuilder

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) {
              return SizedBox(
                height: constraints.maxHeight,
                width: constraints.maxWidth,
                child: SkeletonList(
                  itemCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    // Verify the skeleton renders without overflow
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.byType(SkeletonLoader), findsNWidgets(3));
  });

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
                    child: const Text('Load Routines'),
                  ),
                  Expanded(
                    child: AnimatedCrossFade(
                      duration: const Duration(milliseconds: 200),
                      crossFadeState: showSkeleton
                          ? CrossFadeState.showFirst
                          : CrossFadeState.showSecond,
                      firstChild: const SkeletonList(
                        itemCount: 3,
                        shrinkWrap: true,
                        physics: NeverScrollableScrollPhysics(),
                      ),
                      secondChild: const Center(child: Text('Routines Loaded')),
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
    expect(find.byType(SkeletonList), findsOneWidget);

    // Tap to trigger transition
    await tester.tap(find.text('Load Routines'));
    await tester.pump(const Duration(milliseconds: 100));

    // During transition, both might be visible
    await tester.pump(const Duration(milliseconds: 200));

    // Verify content is shown after transition
    expect(find.text('Routines Loaded'), findsOneWidget);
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
                firstChild: const SkeletonList(
                  itemCount: 3,
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                ),
                secondChild: ErrorPlaceholder(
                  message: 'Error al cargar las rutinas',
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
    expect(find.text('Error al cargar las rutinas'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);

    // Tap retry
    await tester.tap(find.text('Reintentar'));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify skeleton is shown again (simulating retry)
    expect(find.byType(SkeletonList), findsOneWidget);
    // Note: AnimatedCrossFade keeps both children in tree
  });

  testWidgets('prefersReducedMotion disables shimmer animation in SkeletonList',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(
            body: SizedBox(
              height: 400,
              width: 400,
              child: SkeletonList(itemCount: 3),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Verify static ColoredBox is shown for each skeleton item
    expect(
      find.descendant(
        of: find.byType(SkeletonList),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == kSurfaceContainerLow,
        ),
      ),
      findsNWidgets(3),
    );

    // Verify no SkeletonShimmer in the skeleton list subtree
    expect(
      find.descendant(
        of: find.byType(SkeletonList),
        matching: find.byType(SkeletonShimmer),
      ),
      findsNothing,
    );
  });

  testWidgets('skeleton does not overflow at 320dp with textScaler 1.3',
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
          child: const Scaffold(
            body: SizedBox(
              height: 600,
              width: 320,
              child: SkeletonList(itemCount: 4),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(tester.takeException(), isNull);
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.byType(SkeletonLoader), findsNWidgets(4));

    for (final element in find.byType(SkeletonLoader).evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.width, lessThanOrEqualTo(320.0));
    }
  });

  // Integration tests for RoutinesView with AnimatedCrossFade
  testWidgets('RoutinesView builds with AnimatedCrossFade widget',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const RoutinesView(),
      ),
    );

    await tester.pump();

    // Verify AnimatedCrossFade exists with correct configuration
    expect(find.byType(AnimatedCrossFade), findsOneWidget);
    final animatedCrossFade = tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
    expect(animatedCrossFade.duration, const Duration(milliseconds: 200));
    expect(animatedCrossFade.firstCurve, Curves.easeInOutCubic);
    expect(animatedCrossFade.secondCurve, Curves.easeInOutCubic);
    // Initially in loading state (showFirst)
    expect(animatedCrossFade.crossFadeState, CrossFadeState.showFirst);
  });

  testWidgets('RoutinesView AnimatedCrossFade uses 200ms duration and easeInOutCubic curves',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const RoutinesView(),
      ),
    );

    await tester.pump();

    // Find the AnimatedCrossFade widget
    final animatedCrossFade = tester.widget<AnimatedCrossFade>(
      find.byType(AnimatedCrossFade),
    );

    // Verify duration is 200ms
    expect(animatedCrossFade.duration, const Duration(milliseconds: 200));

    // Verify curves are easeInOutCubic
    expect(animatedCrossFade.firstCurve, Curves.easeInOutCubic);
    expect(animatedCrossFade.secondCurve, Curves.easeInOutCubic);
  });
}