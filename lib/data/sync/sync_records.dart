import 'dart:convert';

import '../local/database.dart';

/// Orden referencial de entidades: customs y preferencias antes de cualquier
/// referencia, después rutinas/hijos, workouts/items y finalmente sets y
/// entidades restantes. Se usa tanto en la adopción como en la descarga.
const List<String> syncEntityOrder = <String>[
  'profiles',
  'custom_exercises',
  'exercise_preferences',
  'user_consents',
  'routines',
  'routine_exercises',
  'routine_sets',
  'workouts',
  'workout_exercises',
  'workout_sets',
  'goals',
  'body_metrics',
  'progress_photos',
];

int syncEntityRank(String table) {
  final index = syncEntityOrder.indexOf(table);
  return index < 0 ? syncEntityOrder.length : index;
}

/// Instante con hora/zona (`created_at`, `updated_at`, `started_at`…):
/// `DateTime.parse` respeta el offset/Z del ISO y se conserva como UTC.
int? instantSeconds(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  final parsed = DateTime.tryParse('$value');
  if (parsed == null) return null;
  return parsed.millisecondsSinceEpoch ~/ 1000;
}

/// Fecha civil `DATE` (`yyyy-MM-dd` de `body_metrics.date` /
/// `progress_photos.date`): se interpreta como medianoche **local**, sin
/// convertir desde UTC. `DateTime.parse('2026-11-30')` produciría medianoche
/// UTC y, fuera de UTC, cambiaría el día y la identidad de la fila.
int? civilDateSeconds(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  final text = '$value';
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (match == null) return instantSeconds(value);
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  return DateTime(year, month, day).millisecondsSinceEpoch ~/ 1000;
}

/// Clave de identidad de una mutación dentro de su entidad. Las preferencias
/// se identifican por `(user_id, exercise_id)`, no por su UUID local.
String syncEntityKey(String table, Map<String, dynamic> payload) {
  if (table == 'exercise_preferences') {
    return '${payload['exercise_id']}';
  }
  if (table == 'body_metrics') {
    final raw = payload['date'];
    final civil = civilDateSeconds(raw);
    return civil == null ? '$raw' : '$civil';
  }
  if (table == 'profiles') return 'profile';
  if (table == 'user_consents') return '${payload['consent_id']}';
  return '${payload['id']}';
}

List<String> secondaryMusclesList(String? raw) {
  if (raw == null) return const <String>[];
  final decoded = jsonDecode(raw);
  if (decoded is! List) return const <String>[];
  return decoded.whereType<String>().toList();
}

/// Payload de un personalizado. `image_path` solo viaja no nulo cuando la
/// imagen ya está `uploaded`: durante `pending_upload` los bytes aún no
/// existen en Storage y la metadata remota debe permanecer nula.
Map<String, dynamic> customExercisePayload(Exercise exercise) {
  final hasRemoteImage = exercise.imageUploadStatus == 'uploaded';
  return <String, dynamic>{
    'id': exercise.id,
    'name': exercise.name,
    'body_part': exercise.bodyPart,
    'equipment': exercise.equipment,
    'target': exercise.target,
    'muscle_group': exercise.muscleGroup,
    'secondary_muscles': secondaryMusclesList(exercise.secondaryMuscles),
    'rest_seconds': exercise.restSeconds,
    'image_path': hasRemoteImage
        ? (exercise.imagePath ?? exercise.imageStoragePath ?? 'remote')
        : null,
    'image_mime_type': hasRemoteImage ? exercise.imageMimeType : null,
    'client_updated_at': exercise.updatedAt?.toIso8601String(),
  };
}

Map<String, dynamic> exercisePreferencePayload(ExercisePreference preference) {
  return <String, dynamic>{
    'id': preference.id,
    'exercise_id': preference.exerciseId,
    'rest_seconds': preference.restSeconds,
    'target': preference.target,
    'muscle_group': preference.muscleGroup,
    'secondary_muscles': preference.secondaryMuscles == null
        ? null
        : secondaryMusclesList(preference.secondaryMuscles),
  };
}

/// Restauración parcial: la preferencia sobrevive con solo el descanso y el
/// triplete muscular vuelve a nulo. La identidad sigue siendo el ejercicio.
Map<String, dynamic> restoredPreferencePayload(
  String exerciseId, {
  String? id,
  int? restSeconds,
}) {
  return <String, dynamic>{
    'id': ?id,
    'exercise_id': exerciseId,
    'rest_seconds': restSeconds,
    'target': null,
    'muscle_group': null,
    'secondary_muscles': null,
  };
}

Map<String, dynamic> deletedPreferencePayload(String exerciseId) =>
    <String, dynamic>{'exercise_id': exerciseId};

/// Solo transiciones de countdown, nunca ticks. Ambos campos viajan siempre
/// juntos para que el nulo de la fase anterior se propague al remoto.
Map<String, dynamic> timerPayload(WorkoutExercise item) => <String, dynamic>{
  'id': item.id,
  'workout_id': item.workoutId,
  'exercise_id': item.exerciseId,
  'order_index': item.orderIndex,
  'rest_ends_at': item.restEndsAt?.toIso8601String(),
  'rest_paused_seconds': item.restPausedSeconds,
};
