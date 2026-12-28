import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/catalog_providers.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/domain/providers/routine_providers.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/theme/colors.dart';
import 'package:hevywork/ui/views/goal_editor_view.dart';
import 'package:hevywork/ui/views/live_workout_view.dart';
import 'package:hevywork/ui/views/progress_view.dart';
import 'package:hevywork/ui/views/train_view.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';
import 'package:hevywork/ui/widgets/hevy_bottom_nav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    localDb = AppDatabase(NativeDatabase.memory());
    syncEngine = SyncEngine(localDb, null);
    catalogRepository = CatalogRepository(localDb);
    workoutRepository = WorkoutRepository(localDb);
    routineRepository = RoutineRepository(localDb, workoutRepository);
    goalRepository = GoalRepository(localDb);
    bodyMetricRepository = BodyMetricRepository(localDb);
    fatigueRepository = FatigueRepository(localDb);
    profileRepository = ProfileRepository(localDb);
  });

  setUp(() async {
    await localDb.delete(localDb.workoutSets).go();
    await localDb.delete(localDb.workoutExercises).go();
    await localDb.delete(localDb.workouts).go();
    await (localDb.update(localDb.localProfiles)..where((t) => t.id.equals(1)))
        .write(const LocalProfilesCompanion(lastActiveWorkoutId: Value(null)));
  });

  tearDownAll(() => localDb.close());

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(localDb),
          syncEngineProvider.overrideWithValue(syncEngine),
          profileRepositoryProvider.overrideWithValue(profileRepository),
          catalogRepositoryProvider.overrideWithValue(catalogRepository),
          workoutRepositoryProvider.overrideWithValue(workoutRepository),
          routineRepositoryProvider.overrideWithValue(routineRepository),
          goalRepositoryProvider.overrideWithValue(goalRepository),
          bodyMetricRepositoryProvider.overrideWithValue(bodyMetricRepository),
          fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
          localUserIdProvider.overrideWith((ref) => Stream.value('shell-user')),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const MainNavigator()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  group('Tema Obsidian Kinetic', () {
    test('colores, tipografía y jerarquía sin elevación', () {
      final theme = buildAppTheme();

      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, kSurface);
      expect(theme.colorScheme.surface, kSurface);
      expect(
        theme.colorScheme.surfaceContainerHighest,
        kSurfaceContainerHighest,
      );
      expect(theme.colorScheme.primary, kPrimary);
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.appBarTheme.elevation, 0);
      expect(theme.appBarTheme.toolbarHeight, 64);

      expect(theme.textTheme.headlineSmall?.fontFamily, 'SpaceGrotesk');
      expect(theme.textTheme.headlineSmall?.fontWeight, FontWeight.w500);
      expect(theme.textTheme.titleMedium?.fontFamily, 'SpaceGrotesk');
      expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w700);
      expect(theme.textTheme.bodyLarge?.fontFamily, 'Geist');
      expect(theme.textTheme.labelMedium?.fontFamily, 'Geist');
      expect(theme.textTheme.labelMedium?.fontWeight, FontWeight.w600);

      final hevyColors = theme.extension<HevyColors>();
      expect(hevyColors, isNotNull);
      expect(hevyColors!.oliveAccent, kOliveAccent);
      expect(hevyColors.surfaceBright, kSurfaceBright);
    });

    test('las dos familias están empaquetadas en pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();

      expect(pubspec, contains('family: SpaceGrotesk'));
      expect(pubspec, contains('family: Geist'));
      for (final font in const [
        'SpaceGrotesk-Regular.ttf',
        'SpaceGrotesk-Medium.ttf',
        'SpaceGrotesk-SemiBold.ttf',
        'SpaceGrotesk-Bold.ttf',
        'Geist-Regular.ttf',
        'Geist-Medium.ttf',
        'Geist-SemiBold.ttf',
      ]) {
        expect(pubspec, contains('assets/fonts/$font'));
      }
    });
  });

  group('Navegación de 4 destinos', () {
    testWidgets('la barra inferior trae los cuatro destinos del designer', (
      tester,
    ) async {
      await tester.pumpWidget(const HevyWorkApp());
      await tester.pumpAndSettle();

      expect(find.byType(HevyBottomNav), findsOneWidget);
      for (final label in const ['ENTRENAR', 'RUTINAS', 'PROGRESO', 'PERFIL']) {
        expect(find.text(label), findsOneWidget);
      }

      expect(find.text('HevyWork'), findsNothing);
      expect(find.text('Entrenar'), findsOneWidget);
      expect(find.text('Historial & Calendario'), findsOneWidget);
      expect(find.text('Sin sesiones todavía'), findsOneWidget);

      await unmount(tester);
    });

    testWidgets('las cuatro tabs comparten una barra sin logo ni título', (
      tester,
    ) async {
      await pumpShell(tester);

      for (final label in const ['ENTRENAR', 'RUTINAS', 'PROGRESO', 'PERFIL']) {
        await tester.tap(find.text(label));
        await settle(tester);

        final bar = find.byType(HevyAppBar);
        expect(
          find.descendant(
            of: bar,
            matching: find.byKey(const Key('app-bar-logo')),
          ),
          findsNothing,
          reason: label,
        );
        expect(
          find.descendant(of: bar, matching: find.byType(Divider)),
          findsNothing,
          reason: label,
        );
        expect(
          find.descendant(of: bar, matching: find.text('HevyWork')),
          findsNothing,
          reason: label,
        );
        expect(
          find.descendant(
            of: bar,
            matching: find.byKey(const Key('app-bar-profile')),
          ),
          findsOneWidget,
          reason: label,
        );
      }

      await unmount(tester);
    });

    testWidgets('lupa solo en Entrenar, catálogo con back y avatar a Perfil', (
      tester,
    ) async {
      await pumpShell(tester);
      expect(find.byKey(const Key('app-bar-catalog')), findsOneWidget);

      await tester.tap(find.text('RUTINAS'));
      await settle(tester);
      expect(find.byKey(const Key('app-bar-catalog')), findsNothing);

      await tester.tap(find.text('ENTRENAR'));
      await settle(tester);
      await tester.tap(find.byKey(const Key('app-bar-catalog')));
      await settle(tester);

      expect(find.text('Ejercicios'), findsOneWidget);
      expect(find.byTooltip('Volver'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await settle(tester);
      expect(find.byKey(const Key('app-bar-catalog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('app-bar-profile')));
      await settle(tester);
      expect(find.text('Configuración de Atleta'), findsOneWidget);

      await unmount(tester);
    });

    testWidgets(
      'el shell deja el cuerpo detrás de la AppBar y reserva su altura',
      (tester) async {
        await pumpShell(tester);

        final scaffold =
            find
                    .ancestor(
                      of: find.byType(HevyAppBar),
                      matching: find.byType(Scaffold),
                    )
                    .evaluate()
                    .first
                    .widget
                as Scaffold;
        expect(scaffold.extendBodyBehindAppBar, isTrue);

        final insets = HevyScrollReserve.of(
          tester.element(find.byType(IndexedStack)),
        );
        expect(
          insets.top,
          hevyAppBarHeight(tester.element(find.byType(HevyAppBar))),
        );
        expect(
          insets.bottom,
          MediaQuery.paddingOf(tester.element(find.byType(HevyAppBar))).bottom +
              HevyBottomNav.bottomOffset +
              HevyBottomNav.height +
              12,
        );

        await unmount(tester);
      },
    );

    testWidgets(
      'el scroll real de una tab pasa bajo AppBar y navbar y deja el final accesible',
      (tester) async {
        final profile = await localDb.select(localDb.localProfiles).getSingle();
        await localDb
            .into(localDb.exercises)
            .insert(
              ExercisesCompanion.insert(
                id: 'scroll-ex',
                name: 'Press de banca',
                bodyPart: 'chest',
                equipment: 'barbell',
                target: 'pectorals',
                muscleGroup: 'chest',
              ),
            );
        for (var i = 0; i < 10; i++) {
          final ended = DateTime.now().subtract(Duration(days: i + 1));
          final id = 'scroll-w-$i';
          await localDb
              .into(localDb.workouts)
              .insert(
                WorkoutsCompanion.insert(
                  id: id,
                  localUserId: profile.localUserId,
                  name: Value('Sesión scroll $i'),
                  startedAt: ended.subtract(const Duration(hours: 1)),
                  endedAt: Value(ended),
                  status: const Value('finished'),
                ),
              );
          await localDb
              .into(localDb.workoutExercises)
              .insert(
                WorkoutExercisesCompanion.insert(
                  id: '$id-we',
                  workoutId: id,
                  exerciseId: 'scroll-ex',
                  orderIndex: 0,
                ),
              );
          await localDb
              .into(localDb.workoutSets)
              .insert(
                WorkoutSetsCompanion.insert(
                  id: '$id-set',
                  workoutExerciseId: '$id-we',
                  orderIndex: 0,
                  weightKg: const Value(60),
                  reps: const Value(8),
                  completed: const Value(true),
                ),
              );
        }

        tester.view.physicalSize = const Size(800, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await pumpShell(tester);
        await tester.tap(find.text('Historial & Calendario'));
        await settle(tester);

        final barBottom = tester.getBottomRight(find.byType(HevyAppBar)).dy;
        final navTop = tester.getTopLeft(find.byType(HevyBottomNav)).dy;
        Rect rectOf(Element element) {
          final box = element.renderObject! as RenderBox;
          return box.localToGlobal(Offset.zero) & box.size;
        }

        final list = find
            .descendant(
              of: find.byType(TrainView),
              matching: find.byType(ListView),
            )
            .first;
        final cards = find.textContaining('Sesión scroll');
        expect(cards, findsWidgets);
        expect(
          rectOf(cards.evaluate().first).top,
          greaterThanOrEqualTo(barBottom),
        );

        expect(
          cards.evaluate().any((e) => rectOf(e).bottom > navTop),
          isTrue,
          reason: 'el contenido debe pasar bajo la navbar con blur',
        );

        await tester.drag(list, const Offset(0, -1100));
        await settle(tester);
        final midCards = find.textContaining('Sesión scroll');
        expect(
          midCards.evaluate().any((e) => rectOf(e).top < barBottom),
          isTrue,
          reason: 'una tarjeta debe pasar bajo la AppBar translúcida',
        );

        await tester.drag(list, const Offset(0, -100000));
        await settle(tester);
        final last = find.text('Sesión scroll 9');
        expect(last, findsOneWidget);
        expect(tester.getBottomRight(last).dy, lessThan(navTop));
        expect(tester.getTopLeft(last).dy, greaterThanOrEqualTo(barBottom));

        await unmount(tester);
      },
    );

    testWidgets(
      'Progreso: scroll bajo las barras y CTA «Nueva meta» accesible',
      (tester) async {
        tester.view.physicalSize = const Size(800, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await pumpShell(tester);
        await tester.tap(find.text('PROGRESO'));
        await settle(tester);

        final barBottom = tester.getBottomRight(find.byType(HevyAppBar)).dy;
        final navTop = tester.getTopLeft(find.byType(HevyBottomNav)).dy;
        final cta = find.text('Nueva meta');
        expect(cta, findsOneWidget);
        expect(tester.getBottomRight(cta).dy, lessThan(navTop));

        final header = find.text('Mis metas');
        expect(tester.getTopLeft(header).dy, greaterThanOrEqualTo(barBottom));

        final scroll = find
            .descendant(
              of: find.byType(ProgressView),
              matching: find.byType(CustomScrollView),
            )
            .first;
        expect(
          tester.getBottomRight(scroll).dy,
          greaterThanOrEqualTo(900),
          reason: 'el viewport debe extenderse bajo la navbar',
        );
        await tester.drag(scroll, const Offset(0, -80));
        await settle(tester);
        expect(tester.getTopLeft(header).dy, lessThan(barBottom));

        await tester.tap(cta);
        await settle(tester);
        expect(find.byType(GoalEditorView), findsOneWidget);

        await unmount(tester);
      },
    );

    testWidgets('al cambiar de destino cambian vista y título', (tester) async {
      await tester.pumpWidget(const HevyWorkApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('PROGRESO'));
      await tester.pumpAndSettle();

      expect(find.text('Progreso'), findsWidgets);
      expect(find.text('Mis metas'), findsOneWidget);
      expect(find.text('Nueva meta'), findsOneWidget);
      expect(find.text('Sin sesiones todavía'), findsNothing);

      await tester.tap(find.text('ENTRENAR'));
      await tester.pumpAndSettle();

      expect(find.text('Sin sesiones todavía'), findsOneWidget);
      expect(find.text('Historial & Calendario'), findsOneWidget);
      expect(find.text('Progreso'), findsNothing);

      await unmount(tester);
    });

    testWidgets('el icono de búsqueda abre el catálogo desde Entrenar', (
      tester,
    ) async {
      await tester.pumpWidget(const HevyWorkApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();

      expect(find.text('Ejercicios'), findsOneWidget);
      expect(find.text('Buscar ejercicio...'), findsOneWidget);
      expect(find.text('No hay ejercicios'), findsOneWidget);
      expect(find.text('Sin sesiones todavía'), findsNothing);

      await unmount(tester);
    });

    testWidgets('el avatar del app bar lleva al perfil', (tester) async {
      await tester.pumpWidget(const HevyWorkApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.person).first);
      await tester.pumpAndSettle();

      expect(
        find.text('Próximamente podrás editar tu perfil y tus medidas.'),
        findsNothing,
      );
      expect(find.text('Configuración de Atleta'), findsOneWidget);
      expect(find.text('Perfil'), findsWidgets);

      await unmount(tester);
    });
  });

  group('Reanudar sesión al arrancar (RF-10/RF-11 de la 002)', () {
    late String workoutId;

    Future<void> seedSession(Duration age) async {
      final workout = await workoutRepository.startWorkout();
      workoutId = workout.id;
      if (age > Duration.zero) {
        await (localDb.update(
          localDb.workouts,
        )..where((t) => t.id.equals(workout.id))).write(
          WorkoutsCompanion(startedAt: Value(DateTime.now().subtract(age))),
        );
      }
    }

    setUp(() async {
      await localDb.delete(localDb.workoutSets).go();
      await localDb.delete(localDb.workoutExercises).go();
      await localDb.delete(localDb.workouts).go();
    });

    group('reciente', () {
      setUp(() => seedSession(Duration.zero));

      testWidgets('una sesión activa reciente se reabre sola', (tester) async {
        await tester.pumpWidget(const HevyWorkApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(LiveWorkoutView), findsOneWidget);

        await unmount(tester);
      });
    });

    group('antigua', () {
      setUp(() => seedSession(const Duration(days: 8)));

      testWidgets('una sesión de más de 7 días pregunta y Abandonar la cierra '
          '(RF-11/RF-19)', (tester) async {
        await tester.pumpWidget(const HevyWorkApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Sesión sin terminar'), findsOneWidget);
        expect(find.byType(LiveWorkoutView), findsNothing);

        await tester.tap(find.text('Abandonar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final stored = await tester.runAsync(
          () => (localDb.select(
            localDb.workouts,
          )..where((t) => t.id.equals(workoutId))).getSingle(),
        );
        expect(stored?.status, 'abandoned');
        expect(find.byType(LiveWorkoutView), findsNothing);

        await unmount(tester);
      });
    });

    group('antigua reanudada', () {
      setUp(() => seedSession(const Duration(days: 9)));

      testWidgets('una sesión antigua se reanuda desde el aviso', (
        tester,
      ) async {
        await tester.pumpWidget(const HevyWorkApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 100));

        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Reanudar'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(LiveWorkoutView), findsOneWidget);

        await unmount(tester);
      });
    });
  });
}
