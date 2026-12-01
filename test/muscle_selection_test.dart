import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/domain/custom_exercise.dart';
import 'package:hevywork/domain/muscle_fatigue.dart';

void main() {
  group('MuscleSelection', () {
    test(
      'comparte aliases, recorte, orden e idempotencia con el editor custom',
      () {
        const selection = MuscleSelection(
          target: '  PECTORALIS_major ',
          secondaryMuscles: [' triceps ', 'latissimus_dorsi'],
        );

        final valid = selection.validate();
        final repeated = MuscleSelection(
          target: valid.target,
          secondaryMuscles: valid.secondaryMuscles,
        ).validate();
        final custom = const CustomExerciseDraft(
          name: 'Propio',
          bodyPart: 'chest',
          equipment: 'barbell',
          target: '  PECTORALIS_major ',
          secondaryMuscles: [' triceps ', 'latissimus_dorsi'],
        ).validate();

        expect(valid.target, 'pectorals');
        expect(valid.secondaryMuscles, ['triceps', 'latissimus_dorsi']);
        expect(valid.muscleGroup, 'triceps');
        expect(repeated.target, valid.target);
        expect(repeated.secondaryMuscles, valid.secondaryMuscles);
        expect(repeated.muscleGroup, valid.muscleGroup);
        expect(custom.target, valid.target);
        expect(custom.secondaryMuscles, valid.secondaryMuscles);
        expect(custom.muscleGroup, valid.muscleGroup);
      },
    );

    test(
      'sin secundarios deriva del objetivo canónico y cardio no inventa zona',
      () {
        final cardio = const MuscleSelection(target: ' cardiovascular system ')
            .validate();
        final back = const MuscleSelection(target: 'latissimus dorsi')
            .validate();
        final now = DateTime(2026, 11, 28, 12);
        final sets = <FatigueSet>[
          (
            endedAt: now,
            volume: 100,
            setType: 'normal',
            target: cardio.target,
            secondaryMuscles: cardio.secondaryMuscles,
          ),
        ];

        expect(cardio.secondaryMuscles, isEmpty);
        expect(cardio.muscleGroup, 'cardiovascular system');
        expect(rawMuscleFatigue(sets: sets, now: now), isEmpty);
        expect(back.muscleGroup, 'latissimus_dorsi');
      },
    );

    test('el primer secundario canónico define muscle_group', () {
      final valid = const MuscleSelection(
        target: 'chest',
        secondaryMuscles: ['shoulders', 'triceps'],
      ).validate();

      expect(valid.secondaryMuscles, ['deltoids', 'triceps']);
      expect(valid.muscleGroup, 'deltoids');
    });

    for (final invalid in <MuscleSelection>[
      const MuscleSelection(target: ''),
      const MuscleSelection(target: 'inventado'),
      const MuscleSelection(target: 'biceps', secondaryMuscles: ['inventado']),
      const MuscleSelection(
        target: 'biceps',
        secondaryMuscles: ['triceps', 'TRICEPS'],
      ),
      const MuscleSelection(target: 'delts', secondaryMuscles: ['shoulders']),
      const MuscleSelection(target: 'chest', secondaryMuscles: ['pectorals']),
      const MuscleSelection(target: 'abs', secondaryMuscles: ['abdominals']),
    ]) {
      test('rechaza ${invalid.target} / ${invalid.secondaryMuscles}', () {
        expect(
          invalid.validate,
          throwsA(isA<CustomExerciseValidationException>()),
        );
      });
    }
  });
}
