import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/views/exercise_muscle_editor_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late CatalogRepository repo;
  late Exercise exercise;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = CatalogRepository(db);
    exercise = await db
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
    await db
        .into(db.exerciseInstructions)
        .insert(
          ExerciseInstructionsCompanion.insert(
            exerciseId: 'catalog',
            language: 'en',
            stepNumber: 1,
            instruction: 'English instruction',
          ),
        );
    await db
        .into(db.exerciseInstructions)
        .insert(
          ExerciseInstructionsCompanion.insert(
            exerciseId: 'catalog',
            language: 'es',
            stepNumber: 1,
            instruction: 'Instrucción española',
          ),
        );
    await repo.updateRestSeconds('catalog', 120);
  });

  tearDown(() => db.close());

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> pumpInfo(WidgetTester tester) async {
    tester.view.physicalSize = const Size(640, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ExerciseInfoView(
          exercise: exercise,
          database: db,
          workoutRepository: WorkoutRepository(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();
  }

  testWidgets('la ficha abre SCR-09 y el badge exige override real', (
    tester,
  ) async {
    await pumpInfo(tester);

    expect(find.byKey(const Key('edit-muscles')), findsOneWidget);
    expect(find.text('Personalizado'), findsNothing);
    await repo.updateMuscles('catalog', target: 'biceps');
    await tester.pumpAndSettle();
    expect(find.text('Personalizado'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit-muscles')));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseMuscleEditorView), findsOneWidget);
    expect(find.text('Editar músculos'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('una emisión de metadatos conserva idioma, chart y descanso', (
    tester,
  ) async {
    await pumpInfo(tester);
    await tester.ensureVisible(find.text('EN', skipOffstage: false));
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Volumen', skipOffstage: false));
    await tester.tap(find.text('Volumen'));
    await tester.ensureVisible(find.text('Todo', skipOffstage: false));
    await tester.tap(find.text('Todo'));
    await tester.pumpAndSettle();

    await repo.updateMuscles(
      'catalog',
      target: 'biceps',
      secondaryMuscles: const ['triceps'],
    );
    await tester.pumpAndSettle();

    expect(
      find.text('English instruction', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Bíceps', skipOffstage: false), findsOneWidget);
    expect(find.text('120 s', skipOffstage: false), findsOneWidget);
    final chips = tester.widgetList<ChoiceChip>(
      find.byType(ChoiceChip, skipOffstage: false),
    );
    expect(
      chips.singleWhere((chip) => (chip.label as Text).data == 'EN').selected,
      isTrue,
    );
    expect(
      chips
          .singleWhere((chip) => (chip.label as Text).data == 'Volumen')
          .selected,
      isTrue,
    );
    expect(
      chips.singleWhere((chip) => (chip.label as Text).data == 'Todo').selected,
      isTrue,
    );
    await unmount(tester);
  });
}
