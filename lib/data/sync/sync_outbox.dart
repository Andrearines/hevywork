import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../local/database.dart';
import 'sync_records.dart';

/// Outbox atómico inyectable: se invoca dentro de la transacción de la
/// mutación local para que fila e intención se confirmen juntas.
typedef LocalOutbox = Future<void> Function(
  String operation,
  String table,
  Map<String, dynamic> payload,
);

/// Inserta la intención de sincronización sin arrancar red. Se llama dentro
/// de la misma transacción que la mutación local: fila y outbox se confirman
/// juntas y el arranque de red ocurre después del commit.
Future<void> enqueueLocal(
  AppDatabase db,
  String operation,
  String table,
  Map<String, dynamic> payload, {
  DateTime? now,
  DateTime? createdAt,
}) async {
  final stamp = now ?? DateTime.now();
  await db
      .into(db.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          id: const Uuid().v4(),
          operation: operation,
          targetTable: table,
          payload: jsonEncode(payload),
          nextAttemptAt: stamp,
          createdAt: Value(createdAt ?? stamp),
        ),
      );
}

String adoptionId(String table, String key) =>
    'adopt_${syncEntityRank(table).toString().padLeft(2, '0')}_'
    '${table}_$key';

Future<Map<String, List<SyncQueueData>>> _pendingItemsByKey(
  AppDatabase db,
  String table,
) async {
  final items =
      await (db.select(db.syncQueue)..where(
            (t) =>
                t.targetTable.equals(table) &
                (t.status.equals('pending') | t.status.equals('dead_letter')),
          ))
          .get();
  final grouped = <String, List<SyncQueueData>>{};
  for (final item in items) {
    String key;
    try {
      final decoded = jsonDecode(item.payload);
      key = decoded is Map<String, dynamic>
          ? syncEntityKey(table, decoded)
          : item.id;
    } catch (_) {
      key = item.id;
    }
    grouped.putIfAbsent(key, () => <SyncQueueData>[]).add(item);
  }
  return grouped;
}

Future<void> _retireAdoptionIntent(AppDatabase db, String id) async {
  final item = await (db.select(
    db.syncQueue,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
  if (item == null || item.status != 'pending' || item.operation != 'upsert') {
    return;
  }
  await (db.delete(db.syncQueue)..where((t) => t.id.equals(id))).go();
}

/// Lee, sin hidratar ni reconciliar, los snapshots remotos de [tables] y los
/// indexa por `tabla -> identidad -> fila`. Se usa ANTES de encolar/empujar la
/// adopción para que una identidad ya presente en el servidor prevalezca
/// siempre, sin comparar relojes. Cualquier fallo o snapshot incompleto debe
/// propagarse: la adopción aborta antes del push y de la marca durable. No es
/// un cursor ni un tombstone: es una lectura puntual de la fase de adopción.
typedef AdoptionPrefetch =
    Future<Map<String, Map<String, Map<String, dynamic>>>> Function(
      List<String> tables,
    );

/// Columnas del payload remoto que se leen de cada tabla local legacy.
/// `user_id` lo inyecta `buildRemoteRow` desde el Auth UID; `created_at`/
/// `updated_at` los asigna el servidor y no se envían.
const Map<String, List<String>> legacyAdoptionColumns = <String, List<String>>{
  'routines': [
    'id',
    'name',
    'description',
    'category',
    'level',
    'goal',
    'target_days',
  ],
  'routine_exercises': [
    'id',
    'routine_id',
    'exercise_id',
    'order_index',
    'target_sets',
    'target_reps',
    'target_rir',
    'suggested_weight_kg',
    'auto_progress',
  ],
  'routine_sets': [
    'id',
    'routine_exercise_id',
    'order_index',
    'set_type',
    'weight_kg',
    'reps',
    'rir',
    'rest_seconds',
  ],
  'workouts': [
    'id',
    'routine_id',
    'name',
    'status',
    'started_at',
    'ended_at',
    'notes',
    'client_updated_at',
  ],
  'workout_exercises': [
    'id',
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
  ],
  'workout_sets': [
    'id',
    'workout_exercise_id',
    'routine_set_id',
    'order_index',
    'set_type',
    'reps',
    'weight_kg',
    'rir',
    'rest_seconds',
    'completed',
  ],
  'goals': [
    'id',
    'type',
    'target_value',
    'deadline',
    'period',
    'metric_ref',
    'status',
    'current_value',
  ],
  'body_metrics': [
    'date',
    'weight_kg',
    'body_fat_pct',
    'lean_mass_kg',
    'measures_json',
    'notes',
  ],
  'progress_photos': ['id', 'date', 'view', 'path'],
  'user_consents': [
    'local_user_id',
    'consent_key',
    'granted',
    'granted_at',
    'revoked_at',
    'version',
    'created_at',
    'updated_at',
  ],
};

const Set<String> _instantColumns = <String>{
  'started_at',
  'ended_at',
  'deadline',
  'rest_ends_at',
  'client_updated_at',
  'created_at',
  'updated_at',
  'granted_at',
  'revoked_at',
};
const Set<String> _civilColumns = <String>{'date'};
const Set<String> _boolColumns = <String>{'auto_progress', 'completed'};
const Set<String> _jsonColumns = <String>{'measures_json', 'secondary_muscles'};

/// Convierte una fila local (columnas drift en snake_case, `DateTime` en
/// segundos) al payload remoto del contrato: fechas ISO, `DATE` civil sin
/// conversión UTC, booleanos y JSON reales.
Map<String, dynamic> legacyAdoptionPayload(
  String table,
  Map<String, dynamic> local,
) {
  final payload = <String, dynamic>{};
  for (final column in legacyAdoptionColumns[table]!) {
    dynamic value = local[column];
    if (column == 'client_updated_at') {
      value = local['updated_at'];
    }
    if (value == null) {
      payload[column] = null;
      continue;
    }
    if (_instantColumns.contains(column) && value is int) {
      payload[column] = DateTime.fromMillisecondsSinceEpoch(value * 1000)
          .toUtc()
          .toIso8601String();
    } else if (_civilColumns.contains(column) && value is int) {
      final date = DateTime.fromMillisecondsSinceEpoch(value * 1000);
      payload[column] =
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';
    } else if (_boolColumns.contains(column) && value is int) {
      payload[column] = value == 1;
    } else if (_jsonColumns.contains(column) && value is String) {
      try {
        payload[column] = jsonDecode(value);
      } catch (_) {
        payload[column] = value;
      }
    } else {
      payload[column] = value;
    }
  }
  return payload;
}

/// Adopta una sola vez por identidad/réplica TODAS las filas creadas antes de
/// T-006 que no tenían outbox: perfil, personalizados, preferencias y cada
/// entidad legacy (rutinas+hijos, workouts+items+sets, metas, medidas y
/// fotos) en orden referencial. Una fila con mutación pending/dead-letter no
/// se adopta: su propia cola manda.
///
/// Con [prefetch] la adopción es **remote-aware sin relojes**: se leen los
/// snapshots remotos necesarios ANTES de encolar/empujar. Una identidad ya
/// presente en el servidor prevalece SIEMPRE (0 upsert de adopción, la
/// descarga la hidrata); una identidad ausente se adopta. No se comparan
/// `updated_at`/`client_updated_at`. El prefetch sólo LEE: no hidrata, no
/// reconcilia, no toca pendientes y no autoriza ninguna fase posterior del
/// ciclo. Si falla o queda incompleto, se propaga antes de abrir la
/// transacción: 0 push, sin marca durable y sin pérdida de datos.
///
/// La marca durable `local_profiles.adoption_auth_user_id` se fija en la
/// MISMA transacción que los items de outbox: aunque el push confirme y borre
/// la cola, la adopción no se repite en el ciclo de 30 s. Cambiar de cuenta
/// (userId distinto) la re-deriva.
Future<int> adoptPreSyncData(
  AppDatabase db, {
  required String userId,
  DateTime? now,
  AdoptionPrefetch? prefetch,
}) async {
  final stamp = now ?? DateTime.now();
  var adopted = 0;

  // Decisión y lectura previa FUERA de la transacción: un fallo aquí no deja
  // ni items encolados ni marca fijada ni datos tocados.
  final initial = await (db.select(
    db.localProfiles,
  )..where((t) => t.id.equals(1))).getSingle();
  if (initial.adoptionAuthUserId == userId) return 0;

  var remote = const <String, Map<String, Map<String, dynamic>>>{};
  if (prefetch != null) {
    remote = await prefetch(legacyAdoptionColumns.keys.toList());
    for (final table in legacyAdoptionColumns.keys) {
      if (remote[table] == null) {
        throw StateError('Prefetch de adopción incompleto: falta $table');
      }
    }
  }

  await db.transaction(() async {
    final profile = await (db.select(
      db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingle();
    if (profile.adoptionAuthUserId == userId) return;

    Future<void> insertAdoption(
      String table,
      String key,
      Map<String, dynamic> payload,
    ) async {
      final id = adoptionId(table, key);
      final existing = await (db.select(
        db.syncQueue,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (existing != null) return;
      // Fase de carga inicial: precede a las mutaciones nuevas del ciclo y
      // respeta el orden referencial por rango de entidad.
      final createdAt = stamp.subtract(
        Duration(milliseconds: 1000 - syncEntityRank(table)),
      );
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: id,
              operation: 'upsert',
              targetTable: table,
              payload: jsonEncode(payload),
              nextAttemptAt: stamp,
              createdAt: Value(createdAt),
            ),
          );
      adopted++;
    }

    await insertAdoption('profiles', 'profile', <String, dynamic>{
      'display_name': profile.displayName,
      'unit_system': profile.unitSystem,
      'sex': profile.sex,
      'height_cm': profile.heightCm,
      'avatar_url': profile.avatarUrl,
    });

    final customs = await (db.select(
      db.exercises,
    )..where((t) => t.origin.equals('custom'))).get();
    for (final exercise in customs) {
      await insertAdoption(
        'custom_exercises',
        exercise.id,
        customExercisePayload(exercise),
      );
    }

    final preferences = await db.select(db.exercisePreferences).get();
    for (final preference in preferences) {
      await insertAdoption(
        'exercise_preferences',
        preference.exerciseId,
        exercisePreferencePayload(preference),
      );
    }

    // Todas las entidades legacy pre-T-006 sin outbox se adoptan en orden
    // referencial. Sin esto, `reconcileAbsences` borraría datos legítimos
    // (rutinas/workouts/sets/metas/medidas/fotos) por no tener intención de
    // subida. Una mutación pending/dead-letter del usuario manda: no se
    // adopta, no se borra/reemplaza su outbox y el pull no hidrata encima.
    // Con prefetch, una identidad ya presente en el remoto prevalece SIEMPRE
    // sin comparar relojes: 0 upsert de adopción y la descarga la hidrata.
    for (final table in syncEntityOrder) {
      final columns = legacyAdoptionColumns[table];
      if (columns == null) continue;
      final rows = await db.customSelect('SELECT * FROM $table').get();
      final pending = await _pendingItemsByKey(db, table);
      final remoteRows = remote[table];
      for (final row in rows) {
        final payload = legacyAdoptionPayload(table, row.data);
        final key = syncEntityKey(table, payload);
        final adoptKey = adoptionId(table, key);
        final items = pending[key] ?? const <SyncQueueData>[];
        final userMutation = items.any((item) => item.id != adoptKey);
        final remoteExists =
            prefetch != null && remoteRows != null && remoteRows[key] != null;
        if (remoteExists) {
          if (!userMutation) await _retireAdoptionIntent(db, adoptKey);
          continue;
        }
        if (userMutation) continue;
        await insertAdoption(table, key, payload);
      }
    }

    await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
      LocalProfilesCompanion(adoptionAuthUserId: Value(userId)),
    );
  });

  return adopted;
}

/// Claves con mutación local sin confirmar, agrupadas por entidad. Se vuelve
/// a consultar dentro de cada transacción de hidratación para que un cambio
/// local hecho durante el vuelo no sea sobrescrito por la descarga.
Future<Set<String>> unconfirmedKeys(AppDatabase db, String table) async {
  final items =
      await (db.select(db.syncQueue)..where(
            (t) =>
                t.targetTable.equals(table) &
                (t.status.equals('pending') | t.status.equals('dead_letter')),
          ))
          .get();
  final keys = <String>{};
  for (final item in items) {
    try {
      final decoded = jsonDecode(item.payload);
      if (decoded is Map<String, dynamic>) {
        keys.add(syncEntityKey(table, decoded));
      }
    } catch (_) {
      keys.add(item.id);
    }
  }
  return keys;
}
