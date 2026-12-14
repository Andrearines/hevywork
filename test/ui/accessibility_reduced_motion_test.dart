import 'package:drift/drift.dart' show InsertMode;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAnimatedSize;
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/app/theme/palette.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/fatigue_trend.dart';
import 'package:hevywork/domain/muscle_fatigue.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/domain/rest_timer.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/views/live_workout_view.dart';
import 'package:hevywork/ui/views/progress_view.dart';
import 'package:hevywork/ui/views/routines_view.dart';
import 'package:hevywork/ui/widgets/animated_list_item.dart';
import 'package:hevywork/ui/widgets/chart_enums.dart';
import 'package:hevywork/ui/widgets/exercise_progress_chart.dart'
    show ExerciseProgressChart;
import 'package:hevywork/ui/widgets/exercise_thumb.dart';
import 'package:hevywork/ui/widgets/live_fatigue_section.dart';
import 'package:hevywork/ui/widgets/metric_cluster.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart';
import 'package:hevywork/ui/widgets/rest_pill.dart';
import 'package:hevywork/ui/widgets/rest_timer_pill.dart' as legacy;
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart';
import 'package:hevywork/ui/widgets/view_toggle.dart';
import 'package:muscle_mapper/muscle_mapper.dart';

const _benchId = '11111111-1111-4111-8111-111111111111';

final _bench = Exercise(
  id: _benchId,
  name: 'Press de banca',
  bodyPart: 'chest',
  equipment: 'barbell',
  target: 'pectorals',
  muscleGroup: 'chest',
  origin: 'catalog',
  restSeconds: 90,
);

class _SilentNotifier implements RestNotificationService {
  @override
  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = RestNotificationService.legacyKey,
    String title = 'Descanso terminado',
    String body = 'Reanuda tu sesión',
  }) async {}

  @override
  Future<void> cancel({
    String timerKey = RestNotificationService.legacyKey,
  }) async {}

  @override
  Future<void> alertNow({
    String timerKey = RestNotificationService.legacyKey,
  }) async {}

  @override
  void resetAlertFlag({String timerKey = RestNotificationService.legacyKey}) {}
}

void _collectAnimation(
  Listenable? listenable,
  Set<AnimationController> controllers,
  Set<Animation<dynamic>> visited,
) {
  if (listenable is! Animation<dynamic>) return;
  if (!visited.add(listenable)) return;
  if (listenable is AnimationController) {
    controllers.add(listenable);
    return;
  }
  if (listenable is ReverseAnimation) {
    _collectAnimation(listenable.parent, controllers, visited);
    return;
  }
  if (listenable is ProxyAnimation) {
    _collectAnimation(listenable.parent, controllers, visited);
    return;
  }
  if (listenable is AnimationWithParentMixin<dynamic>) {
    final parent = (listenable as AnimationWithParentMixin<dynamic>).parent;
    _collectAnimation(parent, controllers, visited);
  }
}

Set<AnimationController> _controllers(
  WidgetTester tester, {
  Iterable<Animation<double>> additionalAnimations = const [],
}) {
  final controllers = <AnimationController>{};
  final visited = <Animation<dynamic>>{};
  for (final animation in additionalAnimations) {
    _collectAnimation(animation, controllers, visited);
  }
  for (final element in tester.allElements) {
    final widget = element.widget;
    if (widget is AnimatedWidget) {
      _collectAnimation(widget.listenable, controllers, visited);
    }
    if (widget is AnimatedListItem) {
      _collectAnimation(widget.animation, controllers, visited);
    }
    if (element is StatefulElement) {
      final state = element.state;
      if (state is ImplicitlyAnimatedWidgetState) {
        _collectAnimation(state.animation, controllers, visited);
      }
      if (state is SkeletonShimmerState) {
        controllers.add(state.controller);
      }
    }
    final renderObject = element.renderObject;
    if (renderObject is RenderAnimatedSize) {
      final controller = renderObject.debugController;
      if (controller != null) controllers.add(controller);
    }
  }
  return controllers;
}

void _expectNoActiveControllers(
  WidgetTester tester, {
  Iterable<Animation<double>> additionalAnimations = const [],
}) {
  final active = _controllers(
    tester,
    additionalAnimations: additionalAnimations,
  ).where((controller) => controller.isAnimating).toList();
  expect(
    active,
    isEmpty,
    reason:
        'Active controllers: ${active.map((controller) => controller.debugLabel ?? controller.runtimeType).toList()}',
  );
  expect(SchedulerBinding.instance.transientCallbackCount, 0);
}

void _enableReducedMotion(WidgetTester tester) {
  tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(
    tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
  );
}

Widget _reducedMotionApp(Widget home) {
  return ProviderScope(
    overrides: [
      fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => AppMediaQuery(child: child ?? const SizedBox.shrink()),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: home,
      ),
    ),
  );
}

Widget _reducedMotionProgressApp() {
  return ProviderScope(
    overrides: [
      fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => AppMediaQuery(
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            size: const Size(900, 2000),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const Scaffold(body: ProgressView()),
    ),
  );
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    localDb = AppDatabase(NativeDatabase.memory());
    syncEngine = SyncEngine(localDb, null);
    catalogRepository = CatalogRepository(localDb);
    workoutRepository = WorkoutRepository(localDb);
    routineRepository = RoutineRepository(localDb, workoutRepository);
    goalRepository = GoalRepository(localDb);
    bodyMetricRepository = BodyMetricRepository(localDb);
    fatigueRepository = FatigueRepository(localDb);
    profileRepository = ProfileRepository(localDb);
    photoRepository = PhotoRepository(localDb);
    await localDb
        .into(localDb.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: _bench.id,
            name: _bench.name,
            bodyPart: _bench.bodyPart,
            equipment: _bench.equipment,
            target: _bench.target,
            muscleGroup: _bench.muscleGroup,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  });

  setUp(() async {
    await localDb.delete(localDb.workoutSets).go();
    await localDb.delete(localDb.workoutExercises).go();
    await localDb.delete(localDb.workouts).go();
    await localDb.delete(localDb.routineSets).go();
    await localDb.delete(localDb.routineExercises).go();
    await localDb.delete(localDb.routines).go();
    await localDb.delete(localDb.bodyMetrics).go();
    await localDb.delete(localDb.goals).go();
    await localDb.delete(localDb.muscleFatigue).go();
    await localDb.delete(localDb.progressPhotos).go();
  });

  tearDownAll(() => localDb.close());

  testWidgets(
    'root MediaQuery preserves reduced motion from platform and app',
    (tester) async {
      _enableReducedMotion(tester);
      late MediaQueryData resolved;
      await tester.pumpWidget(
        _reducedMotionApp(
          Builder(
            builder: (context) {
              resolved = MediaQuery.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved.disableAnimations, isTrue);
      expect(resolved.textScaler.scale(12), 12);
      _expectNoActiveControllers(tester);
      await _unmount(tester);
    },
  );

  testWidgets('reduced motion skeleton is solid and has no active controller', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    await tester.pumpWidget(
      _reducedMotionApp(
        const Scaffold(
          body: SkeletonLoader(enabled: true, width: 240, height: 80),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SkeletonShimmer), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == kSurfaceContainerLow,
      ),
      findsOneWidget,
    );
    _expectNoActiveControllers(tester);
    await _unmount(tester);
  });

  testWidgets('controller audit detects a running production shimmer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(
          body: SkeletonLoader(enabled: true, width: 240, height: 80),
        ),
      ),
    );

    final state = tester.state<SkeletonShimmerState>(
      find.byType(SkeletonShimmer),
    );
    expect(state.controller.isAnimating, isTrue);
    expect(_controllers(tester), contains(state.controller));
    expect(
      _controllers(tester).where((controller) => controller.isAnimating),
      contains(state.controller),
    );
    await _unmount(tester);
  });

  testWidgets('rest and pulse widgets settle immediately without controllers', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    var now = DateTime(2026, 1, 1, 12);
    final clock = ValueNotifier<DateTime>(now);
    final rest = RestTimer(endsAt: now.add(const Duration(seconds: 30)));
    const pillKey = ValueKey('reduced-rest');
    await tester.pumpWidget(
      _reducedMotionApp(
        Scaffold(
          body: Column(
            children: [
              RestTimerPill(
                key: pillKey,
                rest: rest,
                now: clock,
                onAdjust: (_) {},
                onToggle: () {},
                onSkip: () {},
              ),
              RestPill(
                rest: rest,
                now: clock,
                onAdjustThirty: () {},
                formatRest: (remaining) => '${remaining.inSeconds}',
              ),
              const legacy.RestTimerPill(label: 'Pulso', time: '0:30'),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final pulse = tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
    expect(pulse.duration, Duration.zero);
    expect(pulse.opacity, 1);
    _expectNoActiveControllers(tester);

    now = now.add(const Duration(seconds: 1));
    clock.value = now;
    await tester.pump();
    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
      1,
    );
    _expectNoActiveControllers(tester);

    clock.value = now.add(const Duration(seconds: 31));
    await tester.pump();
    final pill = find.byKey(pillKey);
    expect(
      find.descendant(of: pill, matching: find.text('LISTO')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<AnimatedContainer>(
            find.descendant(of: pill, matching: find.byType(AnimatedContainer)),
          )
          .duration,
      Duration.zero,
    );
    expect(
      tester
          .widget<AnimatedScale>(
            find.descendant(of: pill, matching: find.byType(AnimatedScale)),
          )
          .duration,
      Duration.zero,
    );
    expect(
      tester
          .widget<ScaleTransition>(
            find.descendant(of: pill, matching: find.byType(ScaleTransition)),
          )
          .scale
          .value,
      1.05,
    );
    _expectNoActiveControllers(tester);
    await _unmount(tester);
    clock.dispose();
  });

  testWidgets('metric progress renders its final value immediately', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    var progress = 0.25;
    await tester.pumpWidget(
      _reducedMotionApp(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Column(
                children: [
                  MetricCluster(
                    metrics: const [(label: 'Carga', value: '100 kg')],
                    progresses: [progress],
                  ),
                  TextButton(
                    onPressed: () => setState(() => progress = 0.8),
                    child: const Text('Cambiar progreso'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    final progressBar = find.descendant(
      of: find.byType(MetricCluster),
      matching: find.byType(FractionallySizedBox),
    );
    expect(tester.widget<FractionallySizedBox>(progressBar).widthFactor, 0.25);
    await tester.tap(find.text('Cambiar progreso'));
    await tester.pump();

    expect(tester.widget<FractionallySizedBox>(progressBar).widthFactor, 0.8);
    expect(
      tester
          .widget<TweenAnimationBuilder<double>>(
            find.byType(TweenAnimationBuilder<double>),
          )
          .duration,
      Duration.zero,
    );
    _expectNoActiveControllers(tester);
    await _unmount(tester);
  });

  testWidgets('view toggle changes once with zero-duration transitions', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    var showBack = false;
    await tester.pumpWidget(
      _reducedMotionApp(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: ViewToggle(
                  showBack: showBack,
                  onChanged: (value) => setState(() => showBack = value),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Espalda'));
    await tester.pump();

    expect(showBack, isTrue);
    expect(find.text('Frente'), findsOneWidget);
    expect(find.text('Espalda'), findsOneWidget);
    for (final container in tester.widgetList<AnimatedContainer>(
      find.byType(AnimatedContainer),
    )) {
      expect(container.duration, Duration.zero);
    }
    for (final switcher in tester.widgetList<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    )) {
      expect(switcher.duration, Duration.zero);
    }
    _expectNoActiveControllers(tester);
    await _unmount(tester);
  });

  testWidgets('fatigue toggle, expansion and muscle map stay immediate', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final panel = (
      fatigue: const <String, double>{'biceps': 0.5},
      zones: const <MuscleZoneStats>[],
      trend: const <FatigueTrendPoint>[],
    );
    await tester.pumpWidget(
      _reducedMotionApp(
        Scaffold(
          body: SingleChildScrollView(
            child: LiveFatigueSection(panel: panel, onPanelChanged: (_) {}),
          ),
        ),
      ),
    );
    // Use pump instead of pumpAndSettle due to shimmer animations
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(AnimatedSize), findsNothing);
    await tester.tap(find.text('Espalda'));
    await tester.pump();

    final mapper = tester.widget<MuscleMapper>(find.byType(MuscleMapper));
    expect(mapper.view, AnatomyView.back);
    expect(mapper.animationDuration, Duration.zero);
    _expectNoActiveControllers(tester);

    await tester.tap(find.text('Fatiga muscular'));
    await tester.pump();
    expect(find.byType(MuscleMap), findsNothing);
    _expectNoActiveControllers(tester);

    await tester.tap(find.textContaining('Fatiga:'));
    await tester.pump();
    expect(find.byType(MuscleMap), findsOneWidget);
    _expectNoActiveControllers(tester);
    await _unmount(tester);
  });

  testWidgets('exercise metric switch has no crossfade or active controller', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _reducedMotionApp(ExerciseInfoView(exercise: _bench)),
    );
    // Use pump instead of pumpAndSettle due to shimmer animations
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.text('Volumen').first, warnIfMissed: false);
    await tester.pump();

    final charts = find.byType(ExerciseProgressChart);
    expect(charts, findsOneWidget);
    expect(
      tester.widget<ExerciseProgressChart>(charts).metric,
      ProgressMetric.volume,
    );
    final switcher = tester.widget<AnimatedSwitcher>(
      find.ancestor(of: charts, matching: find.byType(AnimatedSwitcher)).first,
    );
    expect(switcher.duration, Duration.zero);
    await tester.pump(const Duration(milliseconds: 20));
    _expectNoActiveControllers(tester);
    await _unmount(tester);
  });

  testWidgets(
    'Hero navigation completes in one frame without fade or controllers',
    (tester) async {
      _enableReducedMotion(tester);
      const tag = 'reduced-motion-hero';
      await tester.pumpWidget(
        _reducedMotionApp(
          Scaffold(
            body: Builder(
              builder: (context) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Detalle')),
                        body: const ExerciseHero(
                          tag: tag,
                          child: SizedBox(width: 120, height: 120),
                        ),
                      ),
                    ),
                  ),
                  child: const ExerciseHero(
                    tag: tag,
                    child: SizedBox(width: 48, height: 48),
                  ),
                );
              },
            ),
          ),
        ),
      );

      HeroMode sourceMode() => tester.widget<HeroMode>(
        find
            .ancestor(of: find.byType(Hero), matching: find.byType(HeroMode))
            .first,
      );
      expect(sourceMode().enabled, isFalse);
      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.text('Detalle'), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.text('Detalle')))!;
      expect(route.animation!.status, AnimationStatus.completed);
      expect(route.animation!.value, 1);
      expect(
        find.ancestor(
          of: find.text('Detalle'),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      expect(sourceMode().enabled, isFalse);
      _expectNoActiveControllers(
        tester,
        additionalAnimations: [route.animation!],
      );

      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Detalle'), findsNothing);
      _expectNoActiveControllers(tester);
      await _unmount(tester);
    },
  );

  testWidgets(
    'routine insert and removal are synchronous and controller-free',
    (tester) async {
      _enableReducedMotion(tester);
      await tester.binding.setSurfaceSize(const Size(900, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await routineRepository.createRoutine(
        name: 'Rutina inicial',
        exercises: const [],
      );
      await tester.pumpWidget(
        _reducedMotionApp(const Scaffold(body: RoutinesView())),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Rutina inicial'), findsOneWidget);

      final inserted = await routineRepository.createRoutine(
        name: 'Rutina instantánea',
        exercises: const [],
      );
      await tester.pump();
      await tester.pump();

      final insertedItem = find.byKey(
        ValueKey('animated-routine-${inserted.id}'),
      );
      expect(find.text('Rutina instantánea'), findsOneWidget);
      expect(
        tester.widget<FadeTransition>(insertedItem).opacity,
        isA<AlwaysStoppedAnimation<double>>(),
      );
      expect(tester.widget<FadeTransition>(insertedItem).opacity.value, 1);
      _expectNoActiveControllers(tester);

      await routineRepository.deleteRoutine(inserted.id);
      await tester.pump();
      await tester.pump();
      expect(find.text('Rutina instantánea'), findsNothing);
      _expectNoActiveControllers(tester);
      await _unmount(tester);
    },
  );

  testWidgets('live timer and set list remain static and synchronous', (
    tester,
  ) async {
    _enableReducedMotion(tester);
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final workout = await workoutRepository.startWorkout();
    final item = await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: _benchId,
    );
    var now = DateTime(2026, 1, 1, 12);
    await tester.pumpWidget(
      _reducedMotionApp(
        LiveWorkoutView(
          workoutId: workout.id,
          restNotifier: _SilentNotifier(),
          clock: () => now,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    final timerPulseFinder = find.byWidgetPredicate(
      (widget) =>
          widget is AnimatedOpacity &&
          widget.child is Icon &&
          (widget.child as Icon).icon == Icons.timer_outlined,
    );
    final timerPulse = tester.widget<AnimatedOpacity>(timerPulseFinder);
    expect(timerPulse.duration, Duration.zero);
    expect(timerPulse.opacity, 1);

    final set = await workoutRepository.logSet(
      workoutExerciseId: item.id,
      weightKg: 60,
      reps: 8,
      rir: 2,
      completed: false,
    );
    await tester.pump();
    await tester.pump();

    final setItem = find.byKey(ValueKey('animated-set-${set.id}'));
    expect(setItem, findsOneWidget);
    expect(tester.widget<FadeTransition>(setItem).opacity.value, 1);
    _expectNoActiveControllers(tester);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<AnimatedOpacity>(timerPulseFinder).opacity, 1);
    _expectNoActiveControllers(tester);

    await workoutRepository.deleteSet(set.id);
    await tester.pump();
    await tester.pump();
    expect(setItem, findsNothing);
    _expectNoActiveControllers(tester);
    await _unmount(tester);
  });

  testWidgets(
    'progress zone selection is immediate with no active controller',
    (tester) async {
      _enableReducedMotion(tester);
      await tester.binding.setSurfaceSize(const Size(900, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final profile = await (localDb.select(
        localDb.localProfiles,
      )..where((table) => table.id.equals(1))).getSingle();
      await localDb
          .into(localDb.muscleFatigue)
          .insert(
            MuscleFatigueRow(
              localUserId: profile.localUserId,
              muscle: 'pectoralis_major',
              fatigue: 0.8,
              raw: 16,
              computedAt: DateTime.now(),
            ),
          );
      await tester.pumpWidget(_reducedMotionProgressApp());
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final muscle = find.text('Pecho');
      expect(muscle, findsOneWidget);
      await tester.tap(muscle);
      await tester.pump();

      final row = tester.widget<AnimatedContainer>(
        find
            .ancestor(of: muscle, matching: find.byType(AnimatedContainer))
            .first,
      );
      expect(row.duration, Duration.zero);
      _expectNoActiveControllers(tester);
      await _unmount(tester);
    },
  );
}
