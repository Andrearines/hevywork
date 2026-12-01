import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/domain/exercise_filter.dart';

void main() {
  late AppDatabase db;
  late CatalogRepository repo;
  late String owner;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = CatalogRepository(db);
    owner = (await db.select(db.localProfiles).getSingle()).localUserId;
  });

  tearDown(() => db.close());

  Future<Exercise> insertCatalog(
    String id, {
    String? name,
    String target = 'abs',
    String muscleGroup = 'hip flexors',
    String? secondaryMuscles = '["hip flexors","lower back"]',
  }) {
    return db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: id,
            name: name ?? 'Ejercicio $id',
            bodyPart: 'waist',
            equipment: 'body weight',
            target: target,
            muscleGroup: muscleGroup,
            secondaryMuscles: Value(secondaryMuscles),
            imagePath: const Value('images/original.jpg'),
            gifPath: const Value('videos/original.gif'),
          ),
        );
  }

  Future<Exercise> insertCustom(String id, {String localUserId = ''}) {
    return db
        .into(db.exercises)
        .insertReturning(
          ExercisesCompanion.insert(
            id: id,
            name: 'Custom $id',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'triceps',
            secondaryMuscles: const Value('["triceps"]'),
            restSeconds: const Value(135),
            origin: const Value('custom'),
            localUserId: Value(localUserId.isEmpty ? owner : localUserId),
            imagePath: const Value('/private/original.webp'),
            imageStoragePath: const Value('owner/custom-image'),
            imageMimeType: const Value('image/webp'),
            imageUploadStatus: const Value('uploaded'),
            imageHasRemote: const Value(true),
            createdAt: Value(DateTime(2026, 1, 2)),
            updatedAt: Value(DateTime(2026, 1, 3)),
          ),
        );
  }

  Future<ExercisePreference?> preference(String exerciseId) {
    return (db.select(
      db.exercisePreferences,
    )..where((row) => row.exerciseId.equals(exerciseId))).getSingleOrNull();
  }

  group('persistencia muscular por origen', () {
    test('catálogo crea override sin tocar maestro ni cola', () async {
      await insertCatalog('0001');
      final before = await db.select(db.exercises).getSingle();

      final saved = await repo.updateMuscles(
        '0001',
        target: ' biceps ',
        secondaryMuscles: const ['triceps'],
      );

      final stored = await preference('0001');
      expect(saved.target, 'biceps');
      expect(saved.muscleGroup, 'triceps');
      expect(jsonDecode(saved.secondaryMuscles!), ['triceps']);
      expect(saved.restSeconds, 90);
      expect(stored!.target, 'biceps');
      expect(stored.muscleGroup, 'triceps');
      expect(stored.secondaryMuscles, '["triceps"]');
      expect(stored.restSeconds, isNull);
      expect(stored.localUserId, owner);
      expect(stored.createdAt, isNotNull);
      expect(
        (await db.select(db.exercises).getSingle()).toJson(),
        before.toJson(),
      );
      expect(await db.select(db.syncQueue).get(), isEmpty);
      expect(await repo.hasMuscleOverride('0001'), isTrue);
    });

    test('upsert conserva id, created_at y descanso y es repetible', () async {
      await insertCatalog('0001');
      await repo.updateRestSeconds('0001', 120);
      await (db.update(
        db.exercisePreferences,
      )..where((row) => row.exerciseId.equals('0001'))).write(
        ExercisePreferencesCompanion(updatedAt: Value(DateTime(2020))),
      );
      final existing = (await preference('0001'))!;

      await repo.updateMuscles('0001', target: 'biceps');
      await repo.updateMuscles('0001', target: 'biceps');

      final stored = (await preference('0001'))!;
      expect(await db.select(db.exercisePreferences).get(), hasLength(1));
      expect(stored.id, existing.id);
      expect(stored.createdAt, existing.createdAt);
      expect(stored.restSeconds, 120);
      expect(stored.target, 'biceps');
      expect(stored.muscleGroup, 'biceps');
      expect(stored.secondaryMuscles, '[]');
      expect(stored.updatedAt.isAfter(existing.updatedAt), isTrue);
      expect((await repo.exerciseById('0001'))!.restSeconds, 120);
    });

    test(
      'custom actualiza solo músculos y conserva media, descanso e identidad',
      () async {
        final before = await insertCustom('custom_owned');

        final saved = await repo.updateMuscles(
          before.id,
          target: 'biceps',
          secondaryMuscles: const ['triceps', 'forearms'],
        );
        final after = await db.select(db.exercises).getSingle();

        expect(saved.target, 'biceps');
        expect(saved.muscleGroup, 'triceps');
        expect(jsonDecode(saved.secondaryMuscles!), ['triceps', 'forearms']);
        for (final field in [
          'id',
          'name',
          'body_part',
          'equipment',
          'media_id',
          'image_path',
          'gif_path',
          'attribution',
          'created_at',
          'origin',
          'local_user_id',
          'image_storage_path',
          'image_mime_type',
          'image_upload_status',
          'image_has_remote',
          'rest_seconds',
        ]) {
          expect(after.toJson()[field], before.toJson()[field], reason: field);
        }
        expect(after.updatedAt!.isAfter(before.updatedAt!), isTrue);
        expect(await db.select(db.exercisePreferences).get(), isEmpty);
        expect(await repo.hasMuscleOverride(before.id), isFalse);
        await expectLater(repo.restoreMuscles(before.id), throwsStateError);
      },
    );

    test('un custom de otro propietario no se lee ni se modifica', () async {
      await insertCustom('custom_other', localUserId: 'other-owner');

      expect(await repo.exerciseById('custom_other'), isNull);
      await expectLater(
        repo.updateMuscles('custom_other', target: 'biceps'),
        throwsStateError,
      );
      expect((await db.select(db.exercises).getSingle()).target, 'pectorals');
    });
  });

  group('restauración exacta', () {
    for (final entry in {
      '0002': ['obliques', 'lower back'],
      '0001': ['hip flexors', 'lower back'],
    }.entries) {
      test('${entry.key} vuelve al baseline y admite otro override', () async {
        await insertCatalog(
          entry.key,
          secondaryMuscles: jsonEncode(entry.value),
          muscleGroup: entry.value.first,
        );
        final baseline = (await repo.exerciseById(entry.key))!;
        await repo.updateMuscles(
          entry.key,
          target: 'biceps',
          secondaryMuscles: const ['triceps'],
        );

        final restored = await repo.restoreMuscles(entry.key);

        expect(restored.target, baseline.target);
        expect(restored.muscleGroup, baseline.muscleGroup);
        expect(restored.secondaryMuscles, baseline.secondaryMuscles);
        expect(restored.secondaryMuscles, jsonEncode(entry.value));
        expect(restored.imagePath, baseline.imagePath);
        expect(restored.gifPath, baseline.gifPath);
        expect(await preference(entry.key), isNull);
        expect(await repo.hasMuscleOverride(entry.key), isFalse);
        await repo.updateMuscles(entry.key, target: 'quads');
        expect((await repo.exerciseById(entry.key))!.target, 'quads');
        await repo.restoreMuscles(entry.key);
        expect((await repo.exerciseById(entry.key))!.target, baseline.target);
      });
    }

    test('conserva descanso e identidad al anular solo el triplete', () async {
      await insertCatalog('0001');
      await repo.updateRestSeconds('0001', 150);
      await repo.updateMuscles('0001', target: 'biceps');
      await (db.update(
        db.exercisePreferences,
      )..where((row) => row.exerciseId.equals('0001'))).write(
        ExercisePreferencesCompanion(updatedAt: Value(DateTime(2020))),
      );
      final existing = (await preference('0001'))!;

      await repo.restoreMuscles('0001');

      final stored = (await preference('0001'))!;
      expect(stored.id, existing.id);
      expect(stored.createdAt, existing.createdAt);
      expect(stored.restSeconds, 150);
      expect(stored.target, isNull);
      expect(stored.muscleGroup, isNull);
      expect(stored.secondaryMuscles, isNull);
      expect(stored.updatedAt.isAfter(existing.updatedAt), isTrue);
      expect((await repo.exerciseById('0001'))!.restSeconds, 150);
    });

    test('una preferencia de solo descanso no cuenta como override', () async {
      await insertCatalog('0001');
      await repo.updateRestSeconds('0001', 120);

      expect(await repo.hasMuscleOverride('0001'), isFalse);
      expect((await preference('0001'))!.restSeconds, 120);
    });

    test('el baseline conserva null y aliases sin canonicalizarlos', () async {
      await insertCatalog(
        'legacy',
        target: 'abs',
        muscleGroup: 'obliques',
        secondaryMuscles: null,
      );
      await insertCatalog(
        'aliases',
        target: 'abs',
        muscleGroup: 'obliques',
        secondaryMuscles: '["obliques","lower back"]',
      );
      await repo.updateMuscles('legacy', target: 'biceps');
      await repo.updateMuscles('aliases', target: 'biceps');

      expect((await repo.restoreMuscles('legacy')).secondaryMuscles, isNull);
      expect(
        (await repo.restoreMuscles('aliases')).secondaryMuscles,
        '["obliques","lower back"]',
      );
    });
  });

  group('proyección, búsqueda y opciones efectivas', () {
    test(
      'por ID, lote y watch usan solo la preferencia del propietario',
      () async {
        await insertCatalog('0001');
        final now = DateTime(2026, 1, 1);
        await db
            .into(db.exercisePreferences)
            .insert(
              ExercisePreferencesCompanion.insert(
                id: 'other-preference',
                localUserId: 'other-owner',
                exerciseId: '0001',
                target: const Value('quads'),
                muscleGroup: const Value('calves'),
                secondaryMuscles: const Value('["calves"]'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await repo.updateMuscles(
          '0001',
          target: 'biceps',
          secondaryMuscles: const ['triceps'],
        );

        expect((await repo.exerciseById('0001'))!.target, 'biceps');
        expect((await repo.exercisesByIds(['0001']))['0001']!.target, 'biceps');
        expect((await repo.watchExerciseById('0001').first)!.target, 'biceps');
        expect(
          (await repo.watchVisibleExercises().first).single.target,
          'biceps',
        );
      },
    );

    test('watchVisibleExercises emite al cambiar solo preferencias', () async {
      await insertCatalog('0001');
      final expectation = expectLater(
        repo.watchVisibleExercises(),
        emitsInOrder([
          isA<List<Exercise>>().having(
            (rows) => rows.single.target,
            'base',
            'abs',
          ),
          isA<List<Exercise>>().having(
            (rows) => rows.single.target,
            'override',
            'biceps',
          ),
        ]),
      );
      await Future<void>.delayed(Duration.zero);

      await repo.updateMuscles('0001', target: 'biceps');

      await expectation;
    });

    test(
      'filtros, total, página y opciones retiran valores antiguos',
      () async {
        await insertCatalog(
          '0001',
          secondaryMuscles: '["biceps"]',
          muscleGroup: 'biceps',
        );
        await insertCatalog(
          'substring',
          name: 'Otro',
          target: 'biceps',
          secondaryMuscles: '["biceps long"]',
          muscleGroup: 'biceps long',
        );
        await repo.updateMuscles(
          '0001',
          target: 'biceps',
          secondaryMuscles: const ['triceps'],
        );

        final oldTarget = await repo.searchPage(
          filter: const ExerciseFilter(targets: {'abs'}),
        );
        final newTarget = await repo.searchPage(
          filter: const ExerciseFilter(targets: {'biceps'}),
          pageSize: 1,
        );
        final exact = await repo.searchPage(
          filter: const ExerciseFilter(secondaryMuscles: {'biceps'}),
        );
        final substring = await repo.searchPage(
          filter: const ExerciseFilter(secondaryMuscles: {'biceps long'}),
        );
        final options = await repo.filterOptions();

        expect(oldTarget.total, 0);
        expect(oldTarget.exercises, isEmpty);
        expect(newTarget.total, 2);
        expect(newTarget.exercises, hasLength(1));
        expect(exact.total, 0);
        expect(substring.total, 1);
        expect(substring.exercises.single.id, 'substring');
        expect(options.targets, isNot(contains('abs')));
        expect(options.muscleGroups, isNot(contains('hip flexors')));
        expect(options.secondaryMuscles, isNot(contains('biceps')));
        expect(
          options.secondaryMuscles,
          containsAll(['biceps long', 'triceps']),
        );
        expect(await repo.muscleGroups(), isNot(contains('hip flexors')));

        await repo.restoreMuscles('0001');
        final restoredOptions = await repo.filterOptions();
        expect(restoredOptions.targets, contains('abs'));
        expect(restoredOptions.secondaryMuscles, contains('biceps'));
      },
    );
  });
}
