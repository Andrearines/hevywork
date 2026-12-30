import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/ui/views/exercise_muscle_editor_view.dart';

class ControlledCatalogRepository extends CatalogRepository {
  ControlledCatalogRepository(super.db);

  Future<Exercise?> Function(String id)? read;
  Future<void> Function(String id, String target, List<String> secondary)?
  update;
  int updateCalls = 0;
  int restoreCalls = 0;

  @override
  Future<Exercise?> exerciseById(String id) {
    final callback = read;
    return callback == null ? super.exerciseById(id) : callback(id);
  }

  @override
  Future<Exercise> updateMuscles(
    String exerciseId, {
    required String target,
    List<String> secondaryMuscles = const [],
  }) async {
    updateCalls++;
    final callback = update;
    if (callback != null) {
      await callback(exerciseId, target, secondaryMuscles);
    }
    return super.updateMuscles(
      exerciseId,
      target: target,
      secondaryMuscles: secondaryMuscles,
    );
  }

  @override
  Future<Exercise> restoreMuscles(String exerciseId) {
    restoreCalls++;
    return super.restoreMuscles(exerciseId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late ControlledCatalogRepository repo;
  late String owner;
  late Exercise catalogExercise;
  late Exercise customExercise;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = ControlledCatalogRepository(db);
    owner = (await db.select(db.localProfiles).getSingle()).localUserId;
    catalogExercise = await db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: 'catalog',
            name: 'Press',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'pectorals',
            secondaryMuscles: const Value('[]'),
          ),
        );
    customExercise = await db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: 'custom',
            name: 'Propio',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'pectorals',
            secondaryMuscles: const Value('[]'),
            origin: const Value('custom'),
            localUserId: Value(owner),
            imageUploadStatus: const Value('none'),
            updatedAt: Value(DateTime(2026, 1, 1)),
          ),
        );
  });

  tearDown(() => db.close());

  Future<void> pumpEditor(
    WidgetTester tester, {
    Exercise? exercise,
    Future<void> Function()? recalculateDerived,
    double width = 375,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child ?? const SizedBox.shrink(),
        ),
        home: ExerciseMuscleEditorView(
          exercise: exercise ?? catalogExercise,
          repository: repo,
          recalculateDerived: recalculateDerived,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseTarget(WidgetTester tester, String target) async {
    await tester.tap(find.byKey(const Key('muscle-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(target).last);
    await tester.pumpAndSettle();
  }

  testWidgets('muestra carga inicial y conserva borrador si falla la lectura', (
    tester,
  ) async {
    final gate = Completer<Exercise?>();
    repo.read = (_) => gate.future;
    tester.view.physicalSize = const Size(375, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ExerciseMuscleEditorView(
          exercise: catalogExercise,
          repository: repo,
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('muscle-loading')), findsOneWidget);

    gate.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudieron cargar los músculos. Inténtalo de nuevo'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('muscle-retry')), findsOneWidget);
  });

  testWidgets('guarda, espera derivados y bloquea el doble clic', (
    tester,
  ) async {
    final derived = Completer<void>();
    var derivedCalls = 0;
    await pumpEditor(
      tester,
      recalculateDerived: () {
        derivedCalls++;
        return derived.future;
      },
    );
    await chooseTarget(tester, 'biceps');
    await tester.ensureVisible(
      find.byKey(const Key('muscle-secondary-triceps')),
    );
    await tester.tap(find.byKey(const Key('muscle-secondary-triceps')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('muscle-save')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('muscle-save')), warnIfMissed: false);
    await tester.pump();

    expect(repo.updateCalls, 1);
    expect(derivedCalls, 1);
    expect(find.text('Editar músculos'), findsOneWidget);
    expect(
      tester
          .widget<ElevatedButton>(find.byKey(const Key('muscle-save')))
          .onPressed,
      isNull,
    );

    derived.complete();
    await tester.pumpAndSettle();
    final stored = await db.select(db.exercisePreferences).getSingle();
    expect(stored.target, 'biceps');
    expect(stored.secondaryMuscles, '["triceps"]');
    expect(find.text('Editar músculos'), findsNothing);
  });

  testWidgets('reintenta derivados sin repetir un guardado persistido', (
    tester,
  ) async {
    var derivedCalls = 0;
    await pumpEditor(
      tester,
      recalculateDerived: () async {
        derivedCalls++;
        if (derivedCalls == 1) throw StateError('fallo derivado');
      },
    );
    await chooseTarget(tester, 'biceps');
    await tester.tap(find.byKey(const Key('muscle-save')));
    await tester.pumpAndSettle();

    expect(
      (await db.select(db.exercisePreferences).getSingle()).target,
      'biceps',
    );
    expect(find.byType(ExerciseMuscleEditorView), findsOneWidget);
    expect(find.byKey(const Key('muscle-save-error')), findsOneWidget);
    expect(repo.updateCalls, 1);
    expect(derivedCalls, 1);

    await tester.ensureVisible(find.byKey(const Key('muscle-derived-retry')));
    await tester.tap(find.byKey(const Key('muscle-derived-retry')));
    await tester.pumpAndSettle();

    expect(find.byType(ExerciseMuscleEditorView), findsNothing);
    expect(repo.updateCalls, 1);
    expect(derivedCalls, 2);
    expect(
      (await db.select(db.exercisePreferences).getSingle()).target,
      'biceps',
    );
  });

  testWidgets('cancelar no escribe y secundario=objetivo muestra error', (
    tester,
  ) async {
    await pumpEditor(tester);
    await chooseTarget(tester, 'delts');
    await tester.ensureVisible(
      find.byKey(const Key('muscle-secondary-shoulders')),
    );
    await tester.tap(find.byKey(const Key('muscle-secondary-shoulders')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('muscle-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('muscle-secondary-error')), findsOneWidget);
    expect(
      find.text('El músculo secundario no puede ser el mismo que el objetivo'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const Key('muscle-secondary-shoulders')),
          )
          .selected,
      isTrue,
    );
    expect(await db.select(db.exercisePreferences).get(), isEmpty);

    await tester.tap(find.byKey(const Key('muscle-cancel')));
    await tester.pumpAndSettle();
    expect(await db.select(db.exercisePreferences).get(), isEmpty);
  });

  testWidgets('un error de guardado conserva la selección y el override', (
    tester,
  ) async {
    await repo.updateMuscles('catalog', target: 'quads');
    repo.update = (_, _, _) => throw StateError('fallo');
    await pumpEditor(tester);
    await chooseTarget(tester, 'biceps');

    await tester.tap(find.byKey(const Key('muscle-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('muscle-save-error')), findsOneWidget);
    expect(find.text('No se pudo guardar. Inténtalo de nuevo'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('muscle-target')),
        matching: find.text('biceps'),
      ),
      findsOneWidget,
    );
    expect(
      (await db.select(db.exercisePreferences).getSingle()).target,
      'quads',
    );
  });

  testWidgets('restaurar pide confirmación y solo revierte músculos', (
    tester,
  ) async {
    await repo.updateRestSeconds('catalog', 150);
    await repo.updateMuscles('catalog', target: 'biceps');
    await pumpEditor(tester);

    expect(find.text('Personalizado'), findsOneWidget);
    await tester.tap(find.byKey(const Key('muscle-restore')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('solo se revertirá la personalización muscular'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('muscle-restore-confirm')));
    await tester.pumpAndSettle();
    final stored = await db.select(db.exercisePreferences).getSingle();
    expect(stored.restSeconds, 150);
    expect(stored.target, isNull);
    expect(stored.muscleGroup, isNull);
    expect(stored.secondaryMuscles, isNull);
  });

  testWidgets('reintenta derivados sin repetir una restauración persistida', (
    tester,
  ) async {
    await repo.updateMuscles('catalog', target: 'biceps');
    var derivedCalls = 0;
    await pumpEditor(
      tester,
      recalculateDerived: () async {
        derivedCalls++;
        if (derivedCalls == 1) throw StateError('fallo derivado');
      },
    );

    await tester.tap(find.byKey(const Key('muscle-restore')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('muscle-restore-confirm')));
    await tester.pumpAndSettle();

    expect(await db.select(db.exercisePreferences).get(), isEmpty);
    expect(find.byType(ExerciseMuscleEditorView), findsOneWidget);
    expect(find.byKey(const Key('muscle-save-error')), findsOneWidget);
    expect(repo.restoreCalls, 1);
    expect(derivedCalls, 1);

    await tester.ensureVisible(find.byKey(const Key('muscle-derived-retry')));
    await tester.tap(find.byKey(const Key('muscle-derived-retry')));
    await tester.pumpAndSettle();

    expect(find.byType(ExerciseMuscleEditorView), findsNothing);
    expect(repo.restoreCalls, 1);
    expect(derivedCalls, 2);
    expect(await db.select(db.exercisePreferences).get(), isEmpty);
  });

  testWidgets('custom no ofrece restauración de catálogo', (tester) async {
    await pumpEditor(tester, exercise: customExercise);

    expect(find.byKey(const Key('muscle-restore')), findsNothing);
    expect(find.text('Personalizado'), findsNothing);
  });

  testWidgets('SCR-09 es usable en los cuatro anchos con texto 1.3', (
    tester,
  ) async {
    for (final width in [320.0, 375.0, 640.0, 1024.0]) {
      await pumpEditor(tester, width: width);
      for (final key in ['muscle-save', 'muscle-cancel']) {
        final size = tester.getSize(find.byKey(Key(key)));
        expect(size.height, greaterThanOrEqualTo(44), reason: '$key a $width');
      }
      expect(tester.takeException(), isNull, reason: 'viewport $width');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });
}
