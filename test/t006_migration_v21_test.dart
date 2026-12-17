import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_t006_v21_'
      '${DateTime.now().microsecondsSinceEpoch}_$pid.sqlite',
    );
  });

  tearDown(() {
    if (file.existsSync()) file.deleteSync();
  });

  Future<AppDatabase> seedV20() async {
    final db = AppDatabase(NativeDatabase(file));
    final profile = await db.select(db.localProfiles).getSingle();
    final now = DateTime(2026, 11, 30, 10);
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: '0001',
            name: 'Press de banca',
            bodyPart: 'chest',
            equipment: 'barbell',
            target: 'pectorals',
            muscleGroup: 'chest',
          ),
        );
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'custom_seed',
            name: 'Curl propio',
            bodyPart: 'upper arms',
            equipment: 'dumbbell',
            target: 'biceps',
            muscleGroup: 'biceps',
            secondaryMuscles: const Value('["brachialis"]'),
            imagePath: const Value('/tmp/custom_seed.jpg'),
            createdAt: Value(now),
            origin: const Value('custom'),
            localUserId: Value(profile.localUserId),
            imageStoragePath: Value('${profile.localUserId}/custom_seed'),
            imageMimeType: const Value('image/jpeg'),
            imageUploadStatus: const Value('uploaded'),
            imageHasRemote: const Value(true),
            updatedAt: Value(now),
            restSeconds: const Value(120),
          ),
        );
    await db
        .into(db.exercisePreferences)
        .insert(
          ExercisePreferencesCompanion.insert(
            id: 'pref-seed',
            localUserId: profile.localUserId,
            exerciseId: '0001',
            restSeconds: const Value(105),
            target: const Value('pectorals'),
            muscleGroup: const Value('chest'),
            secondaryMuscles: const Value('["triceps"]'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.workouts)
        .insert(
          WorkoutsCompanion.insert(
            id: 'workout-seed',
            localUserId: profile.localUserId,
            startedAt: now,
          ),
        );
    await db
        .into(db.workoutExercises)
        .insert(
          WorkoutExercisesCompanion.insert(
            id: 'item-seed',
            workoutId: 'workout-seed',
            exerciseId: '0001',
            orderIndex: 1,
            restEndsAt: Value(now.add(const Duration(seconds: 90))),
          ),
        );
    await db
        .into(db.workoutSets)
        .insert(
          WorkoutSetsCompanion.insert(
            id: 'set-seed',
            workoutExerciseId: 'item-seed',
            orderIndex: 1,
            restSeconds: const Value(150),
          ),
        );
    await db
        .into(db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            id: 'queue-seed',
            operation: 'upsert',
            targetTable: 'workouts',
            payload: '{"id":"workout-seed"}',
            nextAttemptAt: now,
          ),
        );
    await db.customStatement(
      'ALTER TABLE local_profiles DROP COLUMN last_successful_sync_at',
    );
    await db.customStatement(
      'ALTER TABLE local_profiles DROP COLUMN sync_needs_attention',
    );
    await db.customStatement(
      'ALTER TABLE local_profiles DROP COLUMN adoption_auth_user_id',
    );
    await db.customStatement('PRAGMA user_version = 20');
    await db.close();
    return AppDatabase(NativeDatabase(file));
  }

  test(
    '20→21 añade metadatos y conserva datos, cola, media y checks',
    () async {
      final db = await seedV20();
      addTearDown(db.close);

      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), 22);

      final columns = await db
          .customSelect("PRAGMA table_info('local_profiles')")
          .get();
      final byName = <String, Map<String, dynamic>>{};
      for (final row in columns) {
        final map = <String, dynamic>{};
        for (final key in const ['name', 'notnull', 'dflt_value']) {
          map[key] = row.data.containsKey(key) ? row.data[key] : null;
        }
        byName[row.read<String>('name')] = map;
      }
      expect(byName.containsKey('last_successful_sync_at'), isTrue);
      expect(byName.containsKey('sync_needs_attention'), isTrue);
      expect(byName.containsKey('adoption_auth_user_id'), isTrue);
      expect(byName['sync_needs_attention']!['notnull'], 1);
      expect(byName['sync_needs_attention']!['dflt_value'], '0');

      final profile = await db.select(db.localProfiles).getSingle();
      expect(profile.lastSuccessfulSyncAt, isNull);
      expect(profile.syncNeedsAttention, isFalse);

      final exercises = await db.select(db.exercises).get();
      expect(exercises, hasLength(2));
      final custom = exercises.firstWhere((e) => e.id == 'custom_seed');
      expect(custom.imageUploadStatus, 'uploaded');
      expect(custom.imageHasRemote, isTrue);
      expect(custom.imageStoragePath, isNotNull);
      expect(custom.restSeconds, 120);

      final preferences = await db.select(db.exercisePreferences).get();
      expect(preferences.single.restSeconds, 105);
      expect(preferences.single.target, 'pectorals');

      final item = await db.select(db.workoutExercises).getSingle();
      expect(item.restEndsAt, isNotNull);
      expect(item.restPausedSeconds, isNull);
      final set = await db.select(db.workoutSets).getSingle();
      expect(set.restSeconds, 150);

      final queue = await db.select(db.syncQueue).get();
      expect(queue.single.id, 'queue-seed');
      expect(queue.single.payload, '{"id":"workout-seed"}');

      // El CHECK de v20 sigue vivo tras elevar la versión.
      await expectLater(
        db.customStatement(
          'INSERT INTO exercises '
          '(id, name, body_part, equipment, target, muscle_group, origin, '
          'local_user_id, image_upload_status, updated_at) VALUES '
          "('custom_sin_status', 'Inválido', 'chest', 'barbell', 'pectorals', "
          "'pectorals', 'custom', '${profile.localUserId}', NULL, 1)",
        ),
        throwsA(isA<SqliteException>()),
      );
    },
  );

  test('una reapertura v21 no reescribe DDL y es idempotente', () async {
    final db = await seedV20();
    final before = await db
        .customSelect(
          "SELECT rootpage, sql FROM sqlite_master "
          "WHERE type = 'table' AND name = 'local_profiles'",
        )
        .getSingle();
    await db.close();

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final after = await reopened
        .customSelect(
          "SELECT rootpage, sql FROM sqlite_master "
          "WHERE type = 'table' AND name = 'local_profiles'",
        )
        .getSingle();
    expect(after.read<int>('rootpage'), before.read<int>('rootpage'));
    expect(after.read<String>('sql'), before.read<String>('sql'));

    final profile = await reopened.select(reopened.localProfiles).getSingle();
    expect(profile.syncNeedsAttention, isFalse);
    expect(profile.lastSuccessfulSyncAt, isNull);
    final queue = await reopened.select(reopened.syncQueue).get();
    expect(queue, hasLength(1));
  });

  test('19→20→21 conserva el backfill y aplica las columnas de sync', () async {
    final db = AppDatabase(NativeDatabase(file));
    final profile = await db.select(db.localProfiles).getSingle();
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: '0002',
            name: 'Sentadilla',
            bodyPart: 'legs',
            equipment: 'barbell',
            target: 'quadriceps',
            muscleGroup: 'legs',
            restSeconds: const Value(135),
          ),
        );
    await db.customStatement('DROP TABLE exercise_preferences');
    await db.customStatement(
      'ALTER TABLE workout_exercises DROP COLUMN rest_ends_at',
    );
    await db.customStatement(
      'ALTER TABLE workout_exercises DROP COLUMN rest_paused_seconds',
    );
    await db.customStatement(
      'ALTER TABLE local_profiles DROP COLUMN last_successful_sync_at',
    );
    await db.customStatement(
      'ALTER TABLE local_profiles DROP COLUMN sync_needs_attention',
    );
    await db.customStatement(
      'ALTER TABLE local_profiles DROP COLUMN adoption_auth_user_id',
    );
    await db.customStatement('PRAGMA user_version = 18');
    await db.close();

    final reopened = AppDatabase(NativeDatabase(file));
    addTearDown(reopened.close);
    final version = await reopened
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.read<int>('user_version'), 22);

    final preferences = await reopened
        .select(reopened.exercisePreferences)
        .get();
    expect(preferences, hasLength(1));
    expect(preferences.single.exerciseId, '0002');
    expect(preferences.single.restSeconds, 135);
    expect(preferences.single.localUserId, profile.localUserId);

    final exercise = (await reopened.select(reopened.exercises).get()).single;
    expect(exercise.origin, 'catalog');
    expect(exercise.imageHasRemote, isNull);
    expect(exercise.restSeconds, 135);

    final syncProfile = await reopened
        .select(reopened.localProfiles)
        .getSingle();
    expect(syncProfile.lastSuccessfulSyncAt, isNull);
    expect(syncProfile.syncNeedsAttention, isFalse);
    expect(syncProfile.adoptionAuthUserId, isNull);
  });
}
