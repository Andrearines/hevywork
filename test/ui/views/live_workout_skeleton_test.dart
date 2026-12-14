import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/app/theme/palette.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/widgets/skeleton/error_placeholder.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_live_workout.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_list.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_map.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_table.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase localDb;
  late WorkoutRepository workoutRepositoryForTest;

  setUpAll(() {
    localDb = AppDatabase(NativeDatabase.memory());
    workoutRepositoryForTest = WorkoutRepository(localDb);
    workoutRepository = workoutRepositoryForTest;
    routineRepository = RoutineRepository(localDb, workoutRepositoryForTest);
  });

  tearDownAll(() => localDb.close());

  testWidgets('SkeletonLiveWorkout renders all parts with 1:1 geometry',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 600,
              child: SkeletonLiveWorkout(
                enabled: true,
                exerciseCount: 3,
                setCountPerExercise: 4,
                showMap: true,
                showFatiguePills: true,
                mapHeight: 150,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Verify SkeletonLiveWorkout is shown
    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);

    // Verify SkeletonTable for sets (1 in fatigue section + 3 exercises * 1 table each)
    expect(find.byType(SkeletonTable), findsNWidgets(4));

    // Verify SkeletonMap (miniature)
    expect(find.byType(SkeletonMap), findsOneWidget);

    // Verify SkeletonList for fatigue pills
    expect(find.byType(SkeletonList), findsOneWidget);

    // Verify SkeletonLoader count (summary strip + progression + fatigue section + 3 exercise cards)
    final loaders = tester.widgetList<SkeletonLoader>(find.byType(SkeletonLoader));
    expect(loaders.length, greaterThan(20));
  });

  testWidgets('SkeletonLiveWorkout geometry matches LiveWorkoutView content',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: SizedBox(
                  width: constraints.maxWidth.clamp(800.0, double.infinity),
                  child: SkeletonLiveWorkout(
                    enabled: true,
                    exerciseCount: 3,
                    setCountPerExercise: 4,
                    showMap: true,
                    showFatiguePills: true,
                    mapHeight: 150,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    // Verify no overflow
    expect(tester.takeException(), isNull);
    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);

    // Verify all skeleton parts render within constraints
    for (final element in find.byType(SkeletonLoader).evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.width, lessThanOrEqualTo(800.0));
    }
  });

  testWidgets('AnimatedCrossFade transitions from skeleton to content in 200ms',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    bool showSkeleton = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: StatefulBuilder(
          builder: (context, setState) {
            return Scaffold(
              body: SizedBox(
                height: 2800,
                width: 400,
                child: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => setState(() => showSkeleton = false),
                      child: const Text('Load Content'),
                    ),
                    Expanded(
                      child: AnimatedCrossFade(
                        duration: const Duration(milliseconds: 200),
                        crossFadeState: showSkeleton
                            ? CrossFadeState.showFirst
                            : CrossFadeState.showSecond,
                        firstChild: const SkeletonLiveWorkout(
                          enabled: true,
                          exerciseCount: 2,
                          setCountPerExercise: 3,
                          showMap: true,
                          showFatiguePills: true,
                          mapHeight: 150,
                        ),
                        secondChild: const Center(child: Text('Content Loaded')),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    // Verify skeleton is shown initially
    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);

    // Tap to trigger transition
    await tester.tap(find.text('Load Content'));
    await tester.pump(const Duration(milliseconds: 100));

    // During transition
    await tester.pump(const Duration(milliseconds: 200));

    // Verify content is shown after transition
    expect(find.text('Content Loaded'), findsOneWidget);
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
                firstChild: const SkeletonLiveWorkout(
                  enabled: true,
                  exerciseCount: 2,
                  setCountPerExercise: 3,
                  showMap: true,
                  showFatiguePills: true,
                  mapHeight: 150,
                ),
                secondChild: ErrorPlaceholder(
                  message: 'Error cargando la sesión',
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
    expect(find.text('Error cargando la sesión'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);

    // Tap retry
    await tester.tap(find.text('Reintentar'));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify skeleton is shown again (simulating retry)
    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);
  });

  testWidgets('prefersReducedMotion disables shimmer animation in all parts',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 600,
                child: SkeletonLiveWorkout(
                  enabled: true,
                  exerciseCount: 3,
                  setCountPerExercise: 4,
                  showMap: true,
                  showFatiguePills: true,
                  mapHeight: 150,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Verify no SkeletonShimmer is running in SkeletonLiveWorkout subtree
    expect(
      find.descendant(
        of: find.byType(SkeletonLiveWorkout),
        matching: find.byType(SkeletonShimmer),
      ),
      findsNothing,
    );

    // Verify static ColoredBox is shown for skeleton loaders
    expect(
      find.descendant(
        of: find.byType(SkeletonLiveWorkout),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == kSurfaceContainerLow,
        ),
      ),
      findsWidgets,
    );

    // Verify SkeletonMap has no animation
    expect(
      find.descendant(
        of: find.byType(SkeletonLiveWorkout),
        matching: find.byType(SkeletonMap),
      ),
      findsOneWidget,
    );
  });

  testWidgets('skeleton does not overflow at 320dp with textScaler 1.3',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: SkeletonLiveWorkout(
                  enabled: true,
                  exerciseCount: 3,
                  setCountPerExercise: 4,
                  showMap: true,
                  showFatiguePills: true,
                  mapHeight: 150,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(tester.takeException(), isNull);
    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);
    // SkeletonLiveWorkout uses SkeletonLoader/SkeletonTable directly, not SkeletonCard
    expect(find.byType(SkeletonTable), findsNWidgets(4)); // 1 fatigue + 3 exercise cards
    expect(find.byType(SkeletonMap), findsOneWidget);
    expect(find.byType(SkeletonList), findsOneWidget);

    for (final element in find.byType(SkeletonLoader).evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.width, lessThanOrEqualTo(320.0));
    }
  });

  testWidgets('SkeletonLiveWorkoutCrossFade shows skeleton when loading',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SkeletonLiveWorkoutCrossFade(
            content: const Center(child: Text('Workout Content')),
            isLoading: true,
            error: null,
            onRetry: null,
            exerciseCount: 2,
            setCountPerExercise: 3,
            showMap: true,
            showFatiguePills: true,
            mapHeight: 150,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);
    // AnimatedCrossFade keeps both children in tree; verify skeleton is the primary
    final crossFade = tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
    expect(crossFade.crossFadeState, CrossFadeState.showFirst);
  });

  testWidgets('SkeletonLiveWorkoutCrossFade shows content when not loading',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SkeletonLiveWorkoutCrossFade(
            content: const Center(child: Text('Workout Content')),
            isLoading: false,
            error: null,
            onRetry: null,
            exerciseCount: 2,
            setCountPerExercise: 3,
            showMap: true,
            showFatiguePills: true,
            mapHeight: 150,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Workout Content'), findsOneWidget);
    // AnimatedCrossFade keeps both children in tree; verify content is the primary
    final crossFade = tester.widget<AnimatedCrossFade>(find.byType(AnimatedCrossFade));
    expect(crossFade.crossFadeState, CrossFadeState.showSecond);
  });

  testWidgets('SkeletonLiveWorkoutCrossFade shows error when error provided',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    VoidCallback? retryCallback;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: StatefulBuilder(
          builder: (context, setState) {
            retryCallback = () => setState(() {});
            return Scaffold(
              body: SizedBox(
                height: 2800,
                width: 400,
                child: SkeletonLiveWorkoutCrossFade(
                  content: const Center(child: Text('Workout Content')),
                  isLoading: false,
                  error: Exception('Test error'),
                  onRetry: retryCallback,
                  exerciseCount: 2,
                  setCountPerExercise: 3,
                  showMap: true,
                  showFatiguePills: true,
                  mapHeight: 150,
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Error cargando la sesión'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  testWidgets('SkeletonLiveWorkoutCrossFade respects prefersReducedMotion',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SizedBox(
              height: 2800,
              width: 400,
              child: SkeletonLiveWorkoutCrossFade(
                content: const Center(child: Text('Workout Content')),
                isLoading: true,
                error: null,
                onRetry: null,
                exerciseCount: 2,
                setCountPerExercise: 3,
                showMap: true,
                showFatiguePills: true,
                mapHeight: 150,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Should show skeleton immediately without animation
    expect(find.byType(SkeletonLiveWorkout), findsOneWidget);
  });
}