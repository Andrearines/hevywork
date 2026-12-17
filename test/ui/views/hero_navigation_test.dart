import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/services/rest_notifier.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/catalog_view.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/views/live_workout_view.dart';
import 'package:hevywork/ui/views/routine_editor_view.dart';
import 'package:hevywork/ui/widgets/exercise_thumb.dart';

const benchId = '11111111-1111-4111-8111-111111111111';
const squatId = '22222222-2222-4222-8222-222222222222';
const benchImageTag = 'hero-exercise-$benchId';
const benchNameTag = 'hero-exercise-name-$benchId';
const squatImageTag = 'hero-exercise-$squatId';
const squatNameTag = 'hero-exercise-name-$squatId';

final bench = Exercise(
  id: benchId,
  name: 'Press de banca con barra',
  bodyPart: 'chest',
  equipment: 'barbell',
  target: 'pectorals',
  muscleGroup: 'chest',
  origin: 'catalog',
  restSeconds: 120,
);

final squat = Exercise(
  id: squatId,
  name: 'Sentadilla trasera',
  bodyPart: 'legs',
  equipment: 'barbell',
  target: 'quads',
  muscleGroup: 'legs',
  origin: 'catalog',
  restSeconds: 120,
);

Finder heroFinder(String tag, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) => widget is Hero && widget.tag == tag,
      skipOffstage: skipOffstage,
    );

Finder thumbnailFinder(String exerciseId) => find.byWidgetPredicate(
  (widget) => widget is ExerciseThumb && widget.exercise.id == exerciseId,
);

Finder detailHeroFinder(String tag) => find.descendant(
  of: find.byType(ExerciseInfoView),
  matching: heroFinder(tag),
);

bool heroModeEnabled(WidgetTester tester, String tag) => tester
    .widget<HeroMode>(
      find.ancestor(of: heroFinder(tag), matching: find.byType(HeroMode)),
    )
    .enabled;

void expectProductionHeroMotion(
  WidgetTester tester,
  String tag, {
  Finder? within,
}) {
  final finder = within == null
      ? heroFinder(tag)
      : find.descendant(of: within, matching: heroFinder(tag));
  final hero = tester.widget<Hero>(finder);
  expect(hero.curve, Curves.easeInOutCubic);
  expect(hero.reverseCurve, Curves.easeInOutCubic);
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    localDb = AppDatabase(NativeDatabase.memory());
    syncEngine = SyncEngine(localDb, null);
    catalogRepository = CatalogRepository(localDb);
    workoutRepository = WorkoutRepository(localDb);
    routineRepository = RoutineRepository(localDb, workoutRepository);
    fatigueRepository = FatigueRepository(localDb);
    goalRepository = GoalRepository(localDb);
  });

  setUp(() async {
    catalogReady = null;
    await localDb.delete(localDb.workoutSets).go();
    await localDb.delete(localDb.workoutExercises).go();
    await localDb.delete(localDb.workouts).go();
    await localDb.delete(localDb.routineSets).go();
    await localDb.delete(localDb.routineExercises).go();
    await localDb.delete(localDb.routines).go();
    for (final exercise in [bench, squat]) {
      await localDb
          .into(localDb.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: exercise.id,
              name: exercise.name,
              bodyPart: exercise.bodyPart,
              equipment: exercise.equipment,
              target: exercise.target,
              muscleGroup: exercise.muscleGroup,
              restSeconds: Value(exercise.restSeconds),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  });

  tearDownAll(() => localDb.close());

  Widget harness(Widget child, {double textScale = 1.0}) {
    return MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child ?? const SizedBox.shrink(),
      ),
      home: child,
    );
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
  }

  Future<void> settleNavigation(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> pumpCatalog(
    WidgetTester tester, {
    double textScale = 1.0,
  }) async {
    await tester.pumpWidget(
      harness(const Scaffold(body: CatalogView()), textScale: textScale),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2 resultados'), findsOneWidget);
  }

  Future<void> pumpEditor(WidgetTester tester, Routine routine) async {
    await tester.pumpWidget(
      harness(
        RoutineEditorView(
          routine: routine,
          catalogRepository: catalogRepository,
        ),
      ),
    );
    await settleNavigation(tester);
  }

  Future<void> pumpLive(WidgetTester tester, String workoutId) async {
    await tester.pumpWidget(
      harness(
        LiveWorkoutView(workoutId: workoutId, restNotifier: _SilentNotifier()),
      ),
    );
    await settleNavigation(tester);
  }

  Future<Routine> createBenchRoutine() {
    return routineRepository.createRoutine(
      name: 'Rutina hero',
      exercises: const [
        RoutineExerciseDraft(
          exerciseId: benchId,
          sets: [
            RoutineSetDraft(reps: 8, rir: 2, weightKg: 50, restSeconds: 120),
          ],
        ),
      ],
    );
  }

  test('production tags are unique per exercise id', () {
    expect(exerciseHeroTag(benchId), benchImageTag);
    expect(exerciseHeroNameTag(benchId), benchNameTag);
    expect(exerciseHeroTag(squatId), squatImageTag);
    expect(exerciseHeroNameTag(squatId), squatNameTag);
    expect({
      benchImageTag,
      benchNameTag,
      squatImageTag,
      squatNameTag,
    }, hasLength(4));
  });

  testWidgets('catalog source wraps the real thumbnail and name in Heroes', (
    tester,
  ) async {
    await pumpCatalog(tester);

    final thumbnail = thumbnailFinder(benchId);
    expect(tester.widget<ExerciseThumb>(thumbnail).hero, isTrue);
    expect(
      find.descendant(of: thumbnail, matching: heroFinder(benchImageTag)),
      findsOneWidget,
    );
    expect(heroFinder(benchNameTag), findsOneWidget);
    final nameHero = tester.widget<Hero>(heroFinder(benchNameTag));
    expect(nameHero.child, isA<Text>());
    expect((nameHero.child as Text).data, bench.name);
    expectProductionHeroMotion(tester, benchImageTag);
    expectProductionHeroMotion(tester, benchNameTag);
    expect(heroModeEnabled(tester, benchImageTag), isTrue);
    expect(heroModeEnabled(tester, benchNameTag), isTrue);
    await unmount(tester);
  });

  testWidgets(
    'catalog push and pop use matching Heroes and the 200ms custom route',
    (tester) async {
      await pumpCatalog(tester);
      final thumbnail = thumbnailFinder(benchId);
      await tester.ensureVisible(thumbnail);
      await tester.pump();
      final sourceRect = tester.getRect(thumbnail);

      await tester.tap(thumbnail);
      await tester.pump();
      await tester.pump();

      expect(find.byType(ExerciseInfoView), findsOneWidget);
      expect(detailHeroFinder(benchImageTag), findsOneWidget);
      expect(detailHeroFinder(benchNameTag), findsOneWidget);
      expectProductionHeroMotion(
        tester,
        benchImageTag,
        within: find.byType(ExerciseInfoView),
      );
      expectProductionHeroMotion(
        tester,
        benchNameTag,
        within: find.byType(ExerciseInfoView),
      );
      final detailName = tester
          .widget<Hero>(detailHeroFinder(benchNameTag))
          .child;
      expect(detailName, isA<Text>());
      expect((detailName as Text).data, bench.name);

      final route = ModalRoute.of(
        tester.element(find.byType(ExerciseInfoView)),
      )!;
      expect(route, isA<MaterialPageRoute<void>>());
      expect(route.transitionDuration, const Duration(milliseconds: 200));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 200),
      );
      final animation = route.animation!;
      expect(animation.status, AnimationStatus.forward);

      await tester.pump(const Duration(milliseconds: 50));
      expect(animation.value, greaterThan(0));
      expect(animation.value, lessThan(1));
      expect(heroFinder(benchImageTag, skipOffstage: false), findsNWidgets(2));
      expect(heroFinder(benchNameTag, skipOffstage: false), findsNWidgets(2));

      final fadeFinder = find.ancestor(
        of: find.byType(ExerciseInfoView),
        matching: find.byType(FadeTransition),
      );
      final fade = tester.widget<FadeTransition>(fadeFinder);
      final curved = fade.opacity as CurvedAnimation;
      expect(curved.curve, Curves.easeInOutCubic);
      expect(curved.reverseCurve, Curves.easeInOutCubic);
      expect(
        curved.value,
        closeTo(Curves.easeInOutCubic.transform(animation.value), 0.0001),
      );

      await tester.pump(const Duration(milliseconds: 200));
      expect(animation.status, AnimationStatus.completed);
      expect(heroFinder(benchImageTag), findsOneWidget);
      expect(heroFinder(benchNameTag), findsOneWidget);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pump();
      expect(animation.status, AnimationStatus.reverse);
      await tester.pump(const Duration(milliseconds: 50));
      expect(animation.value, greaterThan(0));
      expect(animation.value, lessThan(1));
      expect(heroFinder(benchImageTag, skipOffstage: false), findsNWidgets(2));
      expect(heroFinder(benchNameTag, skipOffstage: false), findsNWidgets(2));
      final reverseFade = tester.widget<FadeTransition>(fadeFinder);
      final reverseCurve = reverseFade.opacity as CurvedAnimation;
      expect(reverseCurve.reverseCurve, Curves.easeInOutCubic);

      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(ExerciseInfoView), findsNothing);
      expect(heroFinder(benchImageTag), findsOneWidget);
      expect(heroFinder(benchNameTag), findsOneWidget);
      expect(tester.getRect(thumbnailFinder(benchId)), sourceRect);
      await unmount(tester);
    },
  );

  testWidgets('reduced motion completes in one frame without Hero or fade', (
    tester,
  ) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await pumpCatalog(tester);

    expect(heroModeEnabled(tester, benchImageTag), isFalse);
    expect(heroModeEnabled(tester, benchNameTag), isFalse);
    await tester.ensureVisible(thumbnailFinder(benchId));
    await tester.pump();
    await tester.tap(thumbnailFinder(benchId));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    final route = ModalRoute.of(tester.element(find.byType(ExerciseInfoView)))!;
    await tester.pump(const Duration(milliseconds: 20));

    expect(route.animation!.status, AnimationStatus.completed);
    expect(route.animation!.value, 1);
    expect(heroModeEnabled(tester, benchImageTag), isFalse);
    expect(heroModeEnabled(tester, benchNameTag), isFalse);
    expect(
      find.ancestor(
        of: find.byType(ExerciseInfoView),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );

    await tester.tap(find.byTooltip('Volver'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(ExerciseInfoView), findsNothing);
    expect(heroModeEnabled(tester, benchImageTag), isFalse);
    await unmount(tester);
  });

  testWidgets('catalog and detail do not overflow at 320dp and scale 1.3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpCatalog(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(thumbnailFinder(benchId));
    await tester.pump();
    final thumbSize = tester.getSize(thumbnailFinder(benchId));
    expect(thumbSize.width, greaterThanOrEqualTo(48));
    expect(thumbSize.height, greaterThanOrEqualTo(48));
    await tester.tap(thumbnailFinder(benchId));
    await settleNavigation(tester);
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.byKey(const Key('rest-detail-plus')),
      300,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final key in ['rest-detail-minus', 'rest-detail-plus']) {
      final size = tester.getSize(find.byKey(Key(key)));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    await unmount(tester);
  });

  testWidgets('editor draft thumbnail opens matching detail Heroes and pops', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final routine = await createBenchRoutine();
    await pumpEditor(tester, routine);
    await tester.ensureVisible(thumbnailFinder(benchId));
    await tester.pump();

    final touchTarget = find.ancestor(
      of: thumbnailFinder(benchId),
      matching: find.byType(GestureDetector),
    );
    final thumbSize = tester.getSize(touchTarget);
    expect(thumbSize.width, greaterThanOrEqualTo(48));
    expect(thumbSize.height, greaterThanOrEqualTo(48));

    expect(
      find.descendant(
        of: thumbnailFinder(benchId),
        matching: heroFinder(benchImageTag),
      ),
      findsOneWidget,
    );
    expect(heroFinder(benchNameTag), findsOneWidget);
    expectProductionHeroMotion(tester, benchImageTag);
    expectProductionHeroMotion(tester, benchNameTag);

    await tester.tap(thumbnailFinder(benchId));
    await settleNavigation(tester);
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(benchNameTag), findsOneWidget);

    await tester.tap(find.byTooltip('Volver'));
    await settleNavigation(tester);
    expect(find.byType(RoutineEditorView), findsOneWidget);
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(benchNameTag), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('collapsed live thumbnail opens detail without expanding', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final workout = await workoutRepository.startWorkout();
    await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: benchId,
    );
    final second = await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: squatId,
    );
    await pumpLive(tester, workout.id);

    final collapsed = find.byKey(Key('expand-${second.id}'));
    expect(collapsed, findsOneWidget);
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(squatImageTag), findsOneWidget);
    expect(heroFinder(squatNameTag), findsOneWidget);
    expectProductionHeroMotion(tester, squatImageTag);
    expectProductionHeroMotion(tester, squatNameTag);

    await tester.ensureVisible(thumbnailFinder(squatId));
    await tester.pump();
    final touchTarget = find.byKey(Key('open-exercise-${second.id}'));
    final thumbSize = tester.getSize(touchTarget);
    expect(thumbSize.width, greaterThanOrEqualTo(48));
    expect(thumbSize.height, greaterThanOrEqualTo(48));
    await tester.tap(thumbnailFinder(squatId));
    await settleNavigation(tester);
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    expect(heroFinder(squatImageTag), findsOneWidget);
    expect(heroFinder(squatNameTag), findsOneWidget);

    await tester.tap(find.byTooltip('Volver'));
    await settleNavigation(tester);
    expect(collapsed, findsOneWidget);
    expect(find.byType(ExerciseInfoView), findsNothing);
    await unmount(tester);
  });

  testWidgets('expanded live thumbnail opens detail after body expands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final workout = await workoutRepository.startWorkout();
    await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: benchId,
    );
    final second = await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: squatId,
    );
    await pumpLive(tester, workout.id);

    final collapsed = find.byKey(Key('expand-${second.id}'));
    await tester.tap(collapsed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(collapsed, findsNothing);
    expect(find.byType(ExerciseInfoView), findsNothing);
    expectProductionHeroMotion(tester, squatImageTag);
    expectProductionHeroMotion(tester, squatNameTag);

    await tester.ensureVisible(thumbnailFinder(squatId));
    await tester.pump();
    final touchTarget = find.byKey(Key('open-exercise-${second.id}'));
    final thumbSize = tester.getSize(touchTarget);
    expect(thumbSize.width, greaterThanOrEqualTo(48));
    expect(thumbSize.height, greaterThanOrEqualTo(48));
    await tester.tap(thumbnailFinder(squatId));
    await settleNavigation(tester);
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    expect(heroFinder(squatImageTag), findsOneWidget);
    expect(heroFinder(squatNameTag), findsOneWidget);
    expect(heroFinder(benchImageTag), findsNothing);
    await unmount(tester);
  });

  testWidgets('editor moves the unique Hero to a duplicated draft on tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final routine = await routineRepository.createRoutine(
      name: 'Rutina duplicada',
      exercises: const [
        RoutineExerciseDraft(
          exerciseId: benchId,
          sets: [RoutineSetDraft(reps: 8, rir: 2, weightKg: 50)],
        ),
        RoutineExerciseDraft(
          exerciseId: benchId,
          sets: [RoutineSetDraft(reps: 10, rir: 3, weightKg: 40)],
        ),
      ],
    );
    await pumpEditor(tester, routine);

    final thumbnails = thumbnailFinder(benchId);
    expect(thumbnails, findsNWidgets(2));
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(benchNameTag), findsOneWidget);
    expect(
      find.descendant(
        of: thumbnails.at(0),
        matching: heroFinder(benchImageTag),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: thumbnails.at(1),
        matching: heroFinder(benchImageTag),
      ),
      findsNothing,
    );

    await tester.ensureVisible(thumbnails.at(1));
    await tester.pump();
    final touchTarget1 = find.ancestor(
      of: thumbnails.at(0),
      matching: find.byType(GestureDetector),
    );
    final touchTarget2 = find.ancestor(
      of: thumbnails.at(1),
      matching: find.byType(GestureDetector),
    );
    final thumbSize1 = tester.getSize(touchTarget1);
    expect(thumbSize1.width, greaterThanOrEqualTo(48));
    expect(thumbSize1.height, greaterThanOrEqualTo(48));
    final thumbSize2 = tester.getSize(touchTarget2);
    expect(thumbSize2.width, greaterThanOrEqualTo(48));
    expect(thumbSize2.height, greaterThanOrEqualTo(48));
    await tester.tap(thumbnails.at(1));
    await settleNavigation(tester);
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Volver'));
    await settleNavigation(tester);
    expect(tester.takeException(), isNull);
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(benchNameTag), findsOneWidget);
    expect(
      find.descendant(
        of: thumbnails.at(0),
        matching: heroFinder(benchImageTag),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: thumbnails.at(1),
        matching: heroFinder(benchImageTag),
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('live moves the unique Hero to a duplicated collapsed card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final workout = await workoutRepository.startWorkout();
    final first = await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: benchId,
    );
    final second = await workoutRepository.addExercise(
      workoutId: workout.id,
      exerciseId: benchId,
    );
    await pumpLive(tester, workout.id);

    final thumbnails = thumbnailFinder(benchId);
    expect(thumbnails, findsNWidgets(2));
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(benchNameTag), findsOneWidget);
    expect(
      find.descendant(
        of: thumbnails.at(0),
        matching: heroFinder(benchImageTag),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: thumbnails.at(1),
        matching: heroFinder(benchImageTag),
      ),
      findsNothing,
    );

    await tester.ensureVisible(thumbnails.at(1));
    await tester.pump();
    final touchTarget1 = find.byKey(Key('open-exercise-${first.id}'));
    final touchTarget2 = find.byKey(Key('open-exercise-${second.id}'));
    final thumbSize1 = tester.getSize(touchTarget1);
    expect(thumbSize1.width, greaterThanOrEqualTo(48));
    expect(thumbSize1.height, greaterThanOrEqualTo(48));
    final thumbSize2 = tester.getSize(touchTarget2);
    expect(thumbSize2.width, greaterThanOrEqualTo(48));
    expect(thumbSize2.height, greaterThanOrEqualTo(48));
    await tester.tap(thumbnails.at(1));
    await settleNavigation(tester);
    expect(find.byType(ExerciseInfoView), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Volver'));
    await settleNavigation(tester);
    expect(tester.takeException(), isNull);
    expect(heroFinder(benchImageTag), findsOneWidget);
    expect(heroFinder(benchNameTag), findsOneWidget);
    expect(
      find.descendant(
        of: thumbnails.at(0),
        matching: heroFinder(benchImageTag),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: thumbnails.at(1),
        matching: heroFinder(benchImageTag),
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });
}
