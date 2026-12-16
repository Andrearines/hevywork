import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../domain/custom_exercise.dart';
import '../../domain/exercise_filter.dart';
import '../../domain/search_text.dart';
import '../local/database.dart';
import '../sync/sync_outbox.dart';
import '../sync/sync_records.dart';
import 'effective_exercise.dart';

/// Resultado paginado de [CatalogRepository.searchPage]: la página pedida y
/// el total de coincidencias para el contador (RF-4 de la 003).
typedef ExercisesPage = ({List<Exercise> exercises, int total});

/// Opciones por dimensión para los filtros (RF-3 de la 003), extraídas de
/// la base local, alfabéticas y sin traducir (§9).
typedef FilterOptions = ({
  List<String> bodyParts,
  List<String> equipments,
  List<String> targets,
  List<String> muscleGroups,
  List<String> secondaryMuscles,
});

class CatalogRepository {
  static const String assetPath = 'assets/exercises.json';

  final AppDatabase _db;
  final LocalOutbox? outbox;
  final void Function()? onCommitted;

  FilterOptions? _filterOptionsCache;
  String? _filterOptionsCacheOwner;

  CatalogRepository(this._db, {this.outbox, this.onCommitted});

  /// Inicializa el catálogo local si está vacío.
  /// Lee el asset de metadatos y lo inserta en la base de datos sin red.
  /// Nunca borra ni sobrescribe ejercicios existentes (RF-1 / RF-4).
  Future<void> initializeCatalogIfEmpty() async {
    final master =
        await (_db.select(_db.exercises)
              ..where((t) => t.origin.equals('catalog'))
              ..limit(1))
            .getSingleOrNull();
    if (master != null) return;

    final raw = await rootBundle.loadString(assetPath);
    final records = jsonDecode(raw) as List<dynamic>;

    final exercises = <ExercisesCompanion>[];
    final instructions = <ExerciseInstructionsCompanion>[];

    for (final item in records.cast<Map<String, dynamic>>()) {
      final id = item['id'] as String;
      final secondary = item['secondary_muscles'] as List<dynamic>?;

      exercises.add(
        ExercisesCompanion.insert(
          id: id,
          name: item['name'] as String,
          bodyPart: item['body_part'] as String,
          equipment: item['equipment'] as String,
          target: item['target'] as String,
          muscleGroup: item['muscle_group'] as String,
          secondaryMuscles: Value(
            secondary == null ? null : jsonEncode(secondary.cast<String>()),
          ),
          mediaId: Value(item['media_id'] as String?),
          imagePath: Value(item['image'] as String?),
          gifPath: Value(item['gif_url'] as String?),
          attribution: Value(item['attribution'] as String?),
          createdAt: Value(
            item['created_at'] == null
                ? null
                : DateTime.tryParse(item['created_at'] as String),
          ),
        ),
      );

      final steps =
          (item['instruction_steps'] as Map<String, dynamic>?) ?? const {};
      steps.forEach((language, rawSteps) {
        final list = (rawSteps as List<dynamic>).cast<String>();
        for (var i = 0; i < list.length; i++) {
          instructions.add(
            ExerciseInstructionsCompanion.insert(
              exerciseId: id,
              language: language,
              stepNumber: i + 1,
              instruction: list[i],
            ),
          );
        }
      });
    }

    await _db.transaction(() async {
      await _db.batch((batch) {
        batch.insertAll(_db.exercises, exercises);
        batch.insertAll(_db.exerciseInstructions, instructions);
      });
    });
    _filterOptionsCache = null;
  }

  /// Búsqueda simple de ejercicios
  Future<List<Exercise>> searchExercises(String query) async {
    return (await searchPage(query: query)).exercises;
  }

  /// Un ejercicio por su id, para resolver las referencias de las metas
  /// (spec 005).
  Future<Exercise?> exerciseById(String id) async {
    final localUserId = await _localUserId();
    final exercise = await (_db.select(
      _db.exercises,
    )..where((t) => t.id.equals(id) & _visible(localUserId))).getSingleOrNull();
    if (exercise == null) return null;
    final preferences = await _preferencesFor([id], localUserId);
    return _projectExercise(exercise, preferences[id]);
  }

  /// Ejercicios por lote de ids (RF-3 de la 014): devuelve solo los pedidos,
  /// tolera ids desconocidos/duplicados con una sola consulta `isIn`.
  Future<Map<String, Exercise>> exercisesByIds(List<String> ids) async {
    if (ids.isEmpty) return {};
    final localUserId = await _localUserId();
    final uniqueIds = ids.toSet().toList();
    final rows = await (_db.select(
      _db.exercises,
    )..where((t) => t.id.isIn(uniqueIds) & _visible(localUserId))).get();
    final preferences = await _preferencesFor(uniqueIds, localUserId);
    return {
      for (final row in rows)
        row.id: _projectExercise(row, preferences[row.id]),
    };
  }

  /// Nombre por id de ejercicio, para las tarjetas del dashboard de metas.
  Future<Map<String, String>> exerciseNames() async {
    final localUserId = await _localUserId();
    final rows =
        await (_db.selectOnly(_db.exercises)
              ..addColumns([_db.exercises.id, _db.exercises.name])
              ..where(_visible(localUserId)))
            .get();
    return {
      for (final row in rows)
        row.read(_db.exercises.id)!: row.read(_db.exercises.name)!,
    };
  }

  void invalidateFilterOptions() {
    _filterOptionsCache = null;
    _filterOptionsCacheOwner = null;
  }

  Stream<Exercise?> watchExerciseById(String id) async* {
    final localUserId = await _localUserId();
    final query = _db.select(_db.exercises).join([
      leftOuterJoin(
        _db.exercisePreferences,
        _db.exercisePreferences.exerciseId.equalsExp(_db.exercises.id) &
            _db.exercisePreferences.localUserId.equals(localUserId) &
            _db.exercises.origin.equals('catalog'),
      ),
    ])..where(_db.exercises.id.equals(id) & _visible(localUserId));
    yield* query.watchSingleOrNull().map((row) {
      if (row == null) return null;
      return projectEffectiveExercise(
        row.readTable(_db.exercises),
        row.readTableOrNull(_db.exercisePreferences),
      );
    });
  }

  Stream<bool> watchHasMuscleOverride(String exerciseId) async* {
    final localUserId = await _localUserId();
    final exercise =
        await (_db.select(_db.exercises)
              ..where((t) => t.id.equals(exerciseId) & _visible(localUserId)))
            .getSingleOrNull();
    if (exercise == null || exercise.origin == 'custom') {
      yield false;
      return;
    }
    yield* (_db.select(_db.exercisePreferences)..where(
          (t) =>
              t.localUserId.equals(localUserId) &
              t.exerciseId.equals(exerciseId),
        ))
        .watchSingleOrNull()
        .map(hasEffectiveMuscleOverride);
  }

  Stream<List<Exercise>> watchVisibleExercises() async* {
    final localUserId = await _localUserId();
    final query =
        _db.select(_db.exercises).join([
            leftOuterJoin(
              _db.exercisePreferences,
              _db.exercisePreferences.exerciseId.equalsExp(_db.exercises.id) &
                  _db.exercisePreferences.localUserId.equals(localUserId) &
                  _db.exercises.origin.equals('catalog'),
            ),
          ])
          ..where(_visible(localUserId))
          ..orderBy([
            OrderingTerm.asc(_db.exercises.name),
            OrderingTerm.asc(_db.exercises.id),
          ]);
    yield* query.watch().map((rows) {
      invalidateFilterOptions();
      return [
        for (final row in rows)
          projectEffectiveExercise(
            row.readTable(_db.exercises),
            row.readTableOrNull(_db.exercisePreferences),
          ),
      ];
    });
  }

  /// Búsqueda por nombre (RF-1) y filtros combinados (RF-3): los valores de
  /// cada dimensión suman (OR) y las dimensiones entre sí, y con la
  /// búsqueda, se multiplican (AND). Devuelve la página [offset,
  /// offset+pageSize) y el total de coincidencias.
  Future<ExercisesPage> searchPage({
    String query = '',
    ExerciseFilter filter = const ExerciseFilter(),
    int offset = 0,
    int pageSize = 50,
  }) async {
    final normalizedQuery = normalizeSearchText(query);
    final all = await _effectiveExercises();
    bool matches(String value, Set<String> selected) =>
        selected.isEmpty || selected.contains(value);
    final matching = all.where((exercise) {
      if (normalizedQuery.isNotEmpty &&
          !normalizeSearchText(exercise.name).contains(normalizedQuery)) {
        return false;
      }
      if (!matches(exercise.bodyPart, filter.bodyParts) ||
          !matches(exercise.equipment, filter.equipment) ||
          !matches(exercise.target, filter.targets) ||
          !matches(exercise.muscleGroup, filter.muscleGroups)) {
        return false;
      }
      if (filter.secondaryMuscles.isNotEmpty) {
        final secondary = decodeSecondaryMuscles(exercise.secondaryMuscles)
            .toSet();
        if (!filter.secondaryMuscles.any(secondary.contains)) return false;
      }
      return true;
    }).toList();
    return (
      exercises: matching.skip(offset).take(pageSize).toList(),
      total: matching.length,
    );
  }

  Future<List<Exercise>> _effectiveExercises() async {
    final localUserId = await _localUserId();
    final rows =
        await (_db.select(_db.exercises).join([
                leftOuterJoin(
                  _db.exercisePreferences,
                  _db.exercisePreferences.exerciseId.equalsExp(
                        _db.exercises.id,
                      ) &
                      _db.exercisePreferences.localUserId.equals(localUserId) &
                      _db.exercises.origin.equals('catalog'),
                ),
              ])
              ..where(_visible(localUserId))
              ..orderBy([
                OrderingTerm.asc(_db.exercises.name),
                OrderingTerm.asc(_db.exercises.id),
              ]))
            .get();
    return [
      for (final row in rows)
        projectEffectiveExercise(
          row.readTable(_db.exercises),
          row.readTableOrNull(_db.exercisePreferences),
        ),
    ];
  }

  /// Valores disponibles por dimensión (RF-3 de la 003), leídos de la base
  /// local; `secondary_muscles` se extrae del JSON de cada fila porque es
  /// una lista por ejercicio.
  Future<FilterOptions> filterOptions() async {
    final localUserId = await _localUserId();
    final cached = _filterOptionsCache;
    if (cached != null && _filterOptionsCacheOwner == localUserId) {
      return cached;
    }
    final exercises = await _effectiveExercises();
    final secondary = <String>{};
    for (final exercise in exercises) {
      secondary.addAll(decodeSecondaryMuscles(exercise.secondaryMuscles));
    }
    List<String> sorted(Iterable<String> values) =>
        values.toSet().toList()..sort();
    final options = (
      bodyParts: sorted(exercises.map((exercise) => exercise.bodyPart)),
      equipments: sorted(exercises.map((exercise) => exercise.equipment)),
      targets: sorted(exercises.map((exercise) => exercise.target)),
      muscleGroups: sorted(exercises.map((exercise) => exercise.muscleGroup)),
      secondaryMuscles: sorted(secondary),
    );
    _filterOptionsCache = options;
    _filterOptionsCacheOwner = localUserId;
    return options;
  }

  /// Grupos musculares disponibles, para las metas de volumen por músculo
  /// (spec 005, RF-1).
  Future<List<String>> muscleGroups() async {
    final exercises = await _effectiveExercises();
    return exercises.map((exercise) => exercise.muscleGroup).toSet().toList()
      ..sort();
  }

  Expression<bool> _visible(String localUserId) {
    return _db.exercises.origin.equals('catalog') |
        _db.exercises.localUserId.equals(localUserId);
  }

  /// Escapa los comodines de `LIKE` (la barra, `%` y `_`) para que la
  /// búsqueda sea literal (RF-1).
  static String escapeLike(String text) =>
      text.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}');

  Future<String> _localUserId() async {
    final profile = await (_db.select(
      _db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingleOrNull();
    if (profile != null) return profile.localUserId;
    // Crear perfil por defecto si no existe
    await (_db.into(_db.localProfiles))
        .insert(LocalProfilesCompanion.insert(localUserId: const Uuid().v4()));
    final newProfile = await (_db.select(
      _db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingle();
    return newProfile.localUserId;
  }

  Future<Map<String, ExercisePreference>> _preferencesFor(
    List<String> exerciseIds,
    String localUserId,
  ) async {
    if (exerciseIds.isEmpty) return {};
    final rows =
        await (_db.select(_db.exercisePreferences)..where(
              (t) =>
                  t.localUserId.equals(localUserId) &
                  t.exerciseId.isIn(exerciseIds),
            ))
            .get();
    return {for (final row in rows) row.exerciseId: row};
  }

  Exercise _projectExercise(Exercise exercise, ExercisePreference? preference) {
    return projectEffectiveExercise(exercise, preference);
  }

  Future<void> _outboxPreference(
    String exerciseId, {
    bool delete = false,
  }) async {
    final sink = outbox;
    if (sink == null) return;
    if (delete) {
      await sink(
        'delete',
        'exercise_preferences',
        deletedPreferencePayload(exerciseId),
      );
      return;
    }
    final localUserId = await _localUserId();
    final preference =
        await (_db.select(_db.exercisePreferences)..where(
              (t) =>
                  t.localUserId.equals(localUserId) &
                  t.exerciseId.equals(exerciseId),
            ))
            .getSingleOrNull();
    if (preference != null) {
      await sink(
        'upsert',
        'exercise_preferences',
        exercisePreferencePayload(preference),
      );
    }
  }

  Future<void> _outboxCustom(String exerciseId) async {
    final sink = outbox;
    if (sink == null) return;
    final exercise = await (_db.select(
      _db.exercises,
    )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
    if (exercise != null) {
      await sink('upsert', 'custom_exercises', customExercisePayload(exercise));
    }
  }

  Future<Exercise> updateMuscles(
    String exerciseId, {
    required String target,
    List<String> secondaryMuscles = const [],
  }) async {
    final valid = MuscleSelection(
      target: target,
      secondaryMuscles: secondaryMuscles,
    ).validate();
    await _db.transaction(() async {
      final localUserId = await _localUserId();
      final exercise =
          await (_db.select(_db.exercises)
                ..where((t) => t.id.equals(exerciseId) & _visible(localUserId)))
              .getSingle();
      final now = DateTime.now();
      if (exercise.origin == 'custom') {
        final updated =
            await (_db.update(_db.exercises)..where(
                  (t) =>
                      t.id.equals(exerciseId) &
                      t.origin.equals('custom') &
                      t.localUserId.equals(localUserId),
                ))
                .write(
                  ExercisesCompanion(
                    target: Value(valid.target),
                    muscleGroup: Value(valid.muscleGroup),
                    secondaryMuscles: Value(jsonEncode(valid.secondaryMuscles)),
                    updatedAt: Value(now),
                  ),
                );
        if (updated == 0) {
          throw StateError('El ejercicio personalizado ya no existe');
        }
        await _outboxCustom(exerciseId);
        return;
      }
      final existing =
          await (_db.select(_db.exercisePreferences)..where(
                (t) =>
                    t.localUserId.equals(localUserId) &
                    t.exerciseId.equals(exerciseId),
              ))
              .getSingleOrNull();
      if (existing == null) {
        await _db
            .into(_db.exercisePreferences)
            .insert(
              ExercisePreferencesCompanion.insert(
                id: const Uuid().v4(),
                localUserId: localUserId,
                exerciseId: exerciseId,
                target: Value(valid.target),
                muscleGroup: Value(valid.muscleGroup),
                secondaryMuscles: Value(jsonEncode(valid.secondaryMuscles)),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (_db.update(
          _db.exercisePreferences,
        )..where((t) => t.id.equals(existing.id))).write(
          ExercisePreferencesCompanion(
            target: Value(valid.target),
            muscleGroup: Value(valid.muscleGroup),
            secondaryMuscles: Value(jsonEncode(valid.secondaryMuscles)),
            updatedAt: Value(now),
          ),
        );
      }
      await _outboxPreference(exerciseId);
    });
    invalidateFilterOptions();
    onCommitted?.call();
    return (await exerciseById(exerciseId))!;
  }

  Future<Exercise> restoreMuscles(String exerciseId) async {
    await _db.transaction(() async {
      final localUserId = await _localUserId();
      final exercise =
          await (_db.select(_db.exercises)
                ..where((t) => t.id.equals(exerciseId) & _visible(localUserId)))
              .getSingle();
      if (exercise.origin != 'catalog') {
        throw StateError('Solo el catálogo tiene músculos originales');
      }
      final existing =
          await (_db.select(_db.exercisePreferences)..where(
                (t) =>
                    t.localUserId.equals(localUserId) &
                    t.exerciseId.equals(exerciseId),
              ))
              .getSingleOrNull();
      if (!hasEffectiveMuscleOverride(existing)) {
        throw StateError('El ejercicio no tiene un override muscular');
      }
      if (existing!.restSeconds == null) {
        await (_db.delete(
          _db.exercisePreferences,
        )..where((t) => t.id.equals(existing.id))).go();
        await _outboxPreference(exerciseId, delete: true);
      } else {
        await (_db.update(
          _db.exercisePreferences,
        )..where((t) => t.id.equals(existing.id))).write(
          ExercisePreferencesCompanion(
            target: const Value(null),
            muscleGroup: const Value(null),
            secondaryMuscles: const Value(null),
            updatedAt: Value(DateTime.now()),
          ),
        );
        await _outboxPreference(exerciseId);
      }
    });
    invalidateFilterOptions();
    onCommitted?.call();
    return (await exerciseById(exerciseId))!;
  }

  Future<bool> hasMuscleOverride(String exerciseId) async {
    final localUserId = await _localUserId();
    final exercise =
        await (_db.select(_db.exercises)
              ..where((t) => t.id.equals(exerciseId) & _visible(localUserId)))
            .getSingleOrNull();
    if (exercise == null || exercise.origin == 'custom') return false;
    final preference =
        await (_db.select(_db.exercisePreferences)..where(
              (t) =>
                  t.localUserId.equals(localUserId) &
                  t.exerciseId.equals(exerciseId),
            ))
            .getSingleOrNull();
    return hasEffectiveMuscleOverride(preference);
  }

  Future<int> effectiveRestSeconds(String exerciseId) async {
    final localUserId = await _localUserId();
    final exercise =
        await (_db.select(_db.exercises)
              ..where((t) => t.id.equals(exerciseId) & _visible(localUserId)))
            .getSingleOrNull();
    if (exercise == null) return 90;
    if (exercise.origin == 'custom') return exercise.restSeconds;
    final preference =
        await (_db.select(_db.exercisePreferences)..where(
              (t) =>
                  t.localUserId.equals(localUserId) &
                  t.exerciseId.equals(exerciseId),
            ))
            .getSingleOrNull();
    return preference?.restSeconds ?? 90;
  }

  Stream<int> watchEffectiveRestSeconds(String exerciseId) async* {
    final localUserId = await _localUserId();
    final query = _db.select(_db.exercises).join([
      leftOuterJoin(
        _db.exercisePreferences,
        _db.exercisePreferences.exerciseId.equalsExp(_db.exercises.id) &
            _db.exercisePreferences.localUserId.equals(localUserId),
      ),
    ])..where(_db.exercises.id.equals(exerciseId) & _visible(localUserId));
    yield* query.watchSingleOrNull().map((row) {
      if (row == null) return 90;
      final exercise = row.readTable(_db.exercises);
      if (exercise.origin == 'custom') return exercise.restSeconds;
      return row.readTableOrNull(_db.exercisePreferences)?.restSeconds ?? 90;
    });
  }

  Future<void> updateRestSeconds(String exerciseId, int seconds) async {
    if (seconds < 15 || seconds > 300) {
      throw ArgumentError.value(
        seconds,
        'seconds',
        'El descanso debe estar entre 15 y 300 segundos',
      );
    }
    await _db.transaction(() async {
      final localUserId = await _localUserId();
      final exercise =
          await (_db.select(_db.exercises)
                ..where((t) => t.id.equals(exerciseId) & _visible(localUserId)))
              .getSingle();
      if (exercise.origin == 'custom') {
        await (_db.update(_db.exercises)..where(
              (t) =>
                  t.id.equals(exerciseId) &
                  t.origin.equals('custom') &
                  t.localUserId.equals(localUserId),
            ))
            .write(
              ExercisesCompanion(
                restSeconds: Value(seconds),
                updatedAt: Value(DateTime.now()),
              ),
            );
        await _outboxCustom(exerciseId);
        return;
      }
      final existing =
          await (_db.select(_db.exercisePreferences)..where(
                (t) =>
                    t.localUserId.equals(localUserId) &
                    t.exerciseId.equals(exerciseId),
              ))
              .getSingleOrNull();
      final now = DateTime.now();
      if (existing == null) {
        await _db
            .into(_db.exercisePreferences)
            .insert(
              ExercisePreferencesCompanion.insert(
                id: const Uuid().v4(),
                localUserId: localUserId,
                exerciseId: exerciseId,
                restSeconds: Value(seconds),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (_db.update(
          _db.exercisePreferences,
        )..where((t) => t.id.equals(existing.id))).write(
          ExercisePreferencesCompanion(
            restSeconds: Value(seconds),
            updatedAt: Value(now),
          ),
        );
      }
      await _outboxPreference(exerciseId);
    });
    onCommitted?.call();
  }

  /// Returns all exercises (catalog + custom) for the current user.
  /// Used by exerciseCatalogProvider for lazy loading.
  Future<List<Exercise>> getAllExercises() async {
    final localUserId = await _localUserId();
    final rows =
        await (_db.select(_db.exercises).join([
                leftOuterJoin(
                  _db.exercisePreferences,
                  _db.exercisePreferences.exerciseId.equalsExp(
                        _db.exercises.id,
                      ) &
                      _db.exercisePreferences.localUserId.equals(localUserId) &
                      _db.exercises.origin.equals('catalog'),
                ),
              ])
              ..where(_visible(localUserId))
              ..orderBy([
                OrderingTerm.asc(_db.exercises.name),
                OrderingTerm.asc(_db.exercises.id),
              ]))
            .get();
    return [
      for (final row in rows)
        projectEffectiveExercise(
          row.readTable(_db.exercises),
          row.readTableOrNull(_db.exercisePreferences),
        ),
    ];
  }
}
