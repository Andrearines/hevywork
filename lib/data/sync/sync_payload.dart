import 'dart:convert';

/// Columnas que existen en Postgres para cada tabla sincronizable (RF-13).
///
/// El payload encolado puede traer columnas locales que no existen en el
/// remoto (`name`, `rest_ends_at`…): se descartan aquí para que el upsert
/// no falle con una columna desconocida.
const Map<String, Set<String>> remoteColumns = {
  'profiles': {'display_name', 'unit_system', 'sex', 'height_cm', 'avatar_url'},
  'workouts': {
    'id',
    'user_id',
    'routine_id',
    'name',
    'status',
    'started_at',
    'ended_at',
    'notes',
    'client_updated_at',
  },
  'workout_exercises': {
    'id',
    'user_id',
    'workout_id',
    'exercise_id',
    'order_index',
    'target_sets',
    'target_reps',
    'target_rir',
    'suggested_weight_kg',
    'notes',
    'rest_ends_at',
    'rest_paused_seconds',
  },
  'workout_sets': {
    'id',
    'user_id',
    'workout_exercise_id',
    'routine_set_id',
    'order_index',
    'set_type',
    'reps',
    'weight_kg',
    'rir',
    'rest_seconds',
    'completed',
  },
  'routines': {
    'id',
    'user_id',
    'name',
    'description',
    'category',
    'level',
    'goal',
    'target_days',
  },
  'routine_exercises': {
    'id',
    'user_id',
    'routine_id',
    'exercise_id',
    'order_index',
    'target_sets',
    'target_reps',
    'target_rir',
    'suggested_weight_kg',
    'auto_progress',
  },
  'routine_sets': {
    'id',
    'user_id',
    'routine_exercise_id',
    'order_index',
    'set_type',
    'weight_kg',
    'reps',
    'rir',
    'rest_seconds',
  },
  'goals': {
    'id',
    'user_id',
    'type',
    'target_value',
    'deadline',
    'period',
    'metric_ref',
    'status',
    'current_value',
  },
  'body_metrics': {
    'user_id',
    'date',
    'weight_kg',
    'body_fat_pct',
    'lean_mass_kg',
    'measures_json',
    'notes',
  },
  'progress_photos': {'id', 'user_id', 'date', 'view', 'path'},
  'custom_exercises': {
    'id',
    'user_id',
    'name',
    'body_part',
    'equipment',
    'target',
    'muscle_group',
    'secondary_muscles',
    'rest_seconds',
    'image_path',
    'image_mime_type',
    'client_updated_at',
  },
  'exercise_preferences': {
    'id',
    'user_id',
    'exercise_id',
    'rest_seconds',
    'target',
    'muscle_group',
    'secondary_muscles',
  },
  'user_consents': {
    'user_id',
    'consent_id',
    'granted',
    'granted_at',
    'revoked_at',
    'version',
  },
};

/// Columnas cuyo `null` es un valor de dominio y debe viajar al remoto:
/// borrado de imagen, restauración muscular, ausencia de preferencia y
/// transiciones de countdown. El resto conserva el filtro general de nulos.
const Map<String, Set<String>> nullableRemoteColumns = {
  'custom_exercises': {'image_path', 'image_mime_type', 'client_updated_at'},
  'exercise_preferences': {
    'rest_seconds',
    'target',
    'muscle_group',
    'secondary_muscles',
  },
  'workout_exercises': {'rest_ends_at', 'rest_paused_seconds'},
  'user_consents': {'granted_at', 'revoked_at'},
};

/// Convierte el payload encolado en la fila que Postgres espera (RF-13).
///
/// - Añade `user_id` (o `id = auth.uid()` en `profiles`) exigido por RLS.
/// - `created_at`/`updated_at` son del servidor: no se mandan.
/// - Las fechas deben ir como ISO-8601 en el payload.
Map<String, dynamic> buildRemoteRow({
  required String table,
  required String payloadJson,
  required String userId,
}) {
  final columns = remoteColumns[table];
  if (columns == null) {
    throw StateError('Tabla sincronizable desconocida: $table');
  }

  final payload = jsonDecode(payloadJson);
  if (payload is! Map<String, dynamic>) {
    throw StateError('El payload de $table no es un objeto JSON');
  }

  final nullable = nullableRemoteColumns[table] ?? const <String>{};
  final row = <String, dynamic>{
    for (final entry in payload.entries)
      if (columns.contains(entry.key) &&
          (entry.value != null ||
              table == 'profiles' ||
              nullable.contains(entry.key)))
        entry.key: entry.value,
  };

  if (table == 'body_metrics') {
    if (row['date'] == null) {
      throw StateError('El payload de $table no trae date');
    }
  } else if (table == 'exercise_preferences') {
    // La identidad remota es (user_id, exercise_id), no el UUID local.
    if (row['exercise_id'] == null) {
      throw StateError('El payload de $table no trae exercise_id');
    }
  } else if (table == 'user_consents') {
    // La identidad remota es (user_id, consent_id).
    if (row['consent_id'] == null) {
      throw StateError('El payload de $table no trae consent_id');
    }
    // Convertir timestamps Unix (segundos) a ISO 8601 para Supabase TIMESTAMPTZ.
    for (final key in ['granted_at', 'revoked_at']) {
      final value = row[key];
      if (value is int) {
        row[key] = DateTime.fromMillisecondsSinceEpoch(value * 1000)
            .toUtc()
            .toIso8601String();
      }
    }
  } else if (table != 'profiles' && row['id'] == null) {
    throw StateError('El payload de $table no trae id');
  }

  if (table == 'profiles') {
    row['id'] = userId;
  } else {
    row['user_id'] = userId;
  }

  if (table == 'progress_photos') {
    row['path'] = '${row['user_id']}/${row['id']}.jpg';
  }

  if (table == 'custom_exercises') {
    // La clave de Storage se deriva siempre del Auth UID real. La ruta
    // absoluta local del payload solo indica si existe imagen.
    row['image_path'] = payload['image_path'] == null
        ? null
        : '$userId/${row['id']}';
  }

  for (final key in const ['secondary_muscles']) {
    final value = row[key];
    if (value is String) {
      final decoded = jsonDecode(value);
      row[key] = decoded;
    }
  }

  if (table == 'workouts') {
    final clientTimestamp =
        payload['client_updated_at'] ?? payload['updated_at'];
    if (clientTimestamp != null) {
      row['client_updated_at'] = clientTimestamp;
    }
  }

  if (table == 'workout_sets') {
    row['rir'] = payload['rir'] ?? 0;
    row['weight_kg'] = payload['weight_kg'] ?? 0;
  }

  return row;
}
