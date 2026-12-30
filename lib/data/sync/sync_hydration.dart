import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../../domain/custom_exercise_image.dart';
import '../local/database.dart';
import '../repositories/photo_repository.dart';
import 'media_service.dart';
import 'sync_outbox.dart';
import 'sync_records.dart';

/// Instante UTC con hora/zona: se delega en [instantSeconds] para que
/// `created_at`/`updated_at`/`started_at` conserven su offset ISO.
int? _seconds(dynamic value) => instantSeconds(value);

/// Las columnas de auditoría locales son NOT NULL: un snapshot que no trae
/// `created_at`/`updated_at` (p. ej. un payload mínimo de timer) recibe el
/// instante actual en el INSERT, sin inventar un valor histórico.
int _secondsOrNow(dynamic value) =>
    instantSeconds(value) ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// `DATE` civil: medianoche local, nunca `DateTime.parse` UTC.
int _civilOrNow(dynamic value) =>
    civilDateSeconds(value) ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;

int _bool(dynamic value) =>
    (value == true || value == 1 || value == '1') ? 1 : 0;

String? _json(dynamic value) {
  if (value == null) return null;
  return jsonEncode(value is String ? jsonDecode(value) : value);
}

double? _real(dynamic value) =>
    value == null ? null : (value as num).toDouble();

int? _int(dynamic value) => value == null ? null : (value as num).toInt();

typedef RowValues = List<dynamic> Function(Map<String, dynamic> row);

class _LegacySpec {
  const _LegacySpec({
    required this.columns,
    required this.values,
    required this.conflict,
    required this.keyOf,
  });

  final List<String> columns;
  final RowValues values;
  final List<String> conflict;
  final String Function(Map<String, dynamic> row) keyOf;
}

/// Una foto remota descubierta en el pull cuyos bytes no se pudieron resolver
/// invalida el pull: el ciclo no puede fijar fecha ni «Actualizado». La fila
/// queda con `path` vacío como intención reintentable para el siguiente ciclo.
class PhotoHydrationException implements Exception {
  const PhotoHydrationException(this.photoIds);

  final List<String> photoIds;

  @override
  String toString() =>
      'No se pudieron resolver ${photoIds.length} fotos remotas: '
      '${photoIds.join(', ')}';
}

/// Una imagen remota esperada de un personalizado sin bytes locales válidos
/// invalida el pull de forma equivalente a [PhotoHydrationException]: el
/// ciclo no fija fecha ni muestra «Actualizado». La fila conserva la clave de
/// Storage y `imagePath` vacío como intención reintentable para el siguiente
/// pull; la UI sigue mostrando el fallback offline.
class CustomImageHydrationException implements Exception {
  const CustomImageHydrationException(this.exerciseIds);

  final List<String> exerciseIds;

  @override
  String toString() =>
      'No se pudieron resolver ${exerciseIds.length} imágenes remotas de '
      'personalizados: ${exerciseIds.join(', ')}';
}

/// Aplica snapshots completos ya descargados a TODAS las entidades de la
/// réplica local. Cada escritura vuelve a comprobar, dentro de la transacción,
/// que no existe una mutación pending/dead-letter para esa entidad; el
/// `user_id` remoto se convierte al `local_user_id` del perfil vigente y las
/// FK, timestamps, flags y claves de Storage se preservan. Las ausencias solo
/// se reconcilian cuando el motor confirma que todos los snapshots están
/// completos, en orden hijo→padre.
class DefaultHydrationSink {
  DefaultHydrationSink({
    required this.db,
    this.onChanged,
    this.imageHydrator,
    this.photoHydrator,
    this.imageBytesValidator = validateCustomImageBytes,
  });

  final AppDatabase db;
  final Future<void> Function()? onChanged;
  final Future<ImageHydrationResult> Function(
    String exerciseId,
    String remotePath,
    String? mimeType,
  )?
  imageHydrator;

  /// Resuelve y persiste la ruta local de una foto remota. `missing` elimina
  /// la fila local huérfana y `failed` conserva `path` vacío para reintentar.
  final Future<PhotoHydrationResult> Function(
    String photoId,
    String remotePath,
  )?
  photoHydrator;

  final ImageBytesValidator imageBytesValidator;

  late final Map<String, _LegacySpec> _legacy = _buildLegacySpecs();

  Map<String, _LegacySpec> _buildLegacySpecs() {
    String idOf(Map<String, dynamic> row) => '${row['id']}';
    return <String, _LegacySpec>{
      'routines': _LegacySpec(
        columns: const [
          'id',
          'local_user_id',
          'name',
          'description',
          'category',
          'level',
          'goal',
          'target_days',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          _owner,
          '${row['name']}',
          row['description'],
          row['category'],
          row['level'],
          row['goal'],
          _int(row['target_days']),
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'routine_exercises': _LegacySpec(
        columns: const [
          'id',
          'routine_id',
          'exercise_id',
          'order_index',
          'target_sets',
          'target_reps',
          'target_rir',
          'suggested_weight_kg',
          'auto_progress',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          '${row['routine_id']}',
          '${row['exercise_id']}',
          _int(row['order_index']) ?? 0,
          _int(row['target_sets']),
          _int(row['target_reps']),
          _int(row['target_rir']),
          _real(row['suggested_weight_kg']),
          _bool(row['auto_progress'] ?? true),
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'routine_sets': _LegacySpec(
        columns: const [
          'id',
          'routine_exercise_id',
          'order_index',
          'set_type',
          'weight_kg',
          'reps',
          'rir',
          'rest_seconds',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          '${row['routine_exercise_id']}',
          _int(row['order_index']) ?? 0,
          '${row['set_type'] ?? 'normal'}',
          _real(row['weight_kg']) ?? 0,
          _int(row['reps']) ?? 0,
          _int(row['rir']) ?? 0,
          _int(row['rest_seconds']),
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'workouts': _LegacySpec(
        columns: const [
          'id',
          'local_user_id',
          'routine_id',
          'name',
          'notes',
          'started_at',
          'ended_at',
          'status',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          _owner,
          row['routine_id'],
          row['name'],
          row['notes'],
          _secondsOrNow(row['started_at']),
          _seconds(row['ended_at']),
          '${row['status'] ?? 'active'}',
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'workout_exercises': _LegacySpec(
        columns: const [
          'id',
          'workout_id',
          'exercise_id',
          'order_index',
          'target_sets',
          'target_reps',
          'target_rir',
          'suggested_weight_kg',
          'rest_ends_at',
          'rest_paused_seconds',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          '${row['workout_id']}',
          '${row['exercise_id']}',
          _int(row['order_index']) ?? 0,
          _int(row['target_sets']),
          _int(row['target_reps']),
          _int(row['target_rir']),
          _real(row['suggested_weight_kg']),
          _seconds(row['rest_ends_at']),
          _int(row['rest_paused_seconds']),
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'workout_sets': _LegacySpec(
        columns: const [
          'id',
          'workout_exercise_id',
          'routine_set_id',
          'order_index',
          'set_type',
          'weight_kg',
          'reps',
          'rir',
          'rest_seconds',
          'completed',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          '${row['workout_exercise_id']}',
          row['routine_set_id'],
          _int(row['order_index']) ?? 0,
          '${row['set_type'] ?? 'normal'}',
          _real(row['weight_kg']) ?? 0,
          _int(row['reps']) ?? 0,
          _int(row['rir']),
          _int(row['rest_seconds']),
          _bool(row['completed'] ?? false),
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'goals': _LegacySpec(
        columns: const [
          'id',
          'local_user_id',
          'type',
          'target_value',
          'deadline',
          'period',
          'metric_ref',
          'status',
          'current_value',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          _owner,
          '${row['type']}',
          _real(row['target_value']) ?? 0,
          _seconds(row['deadline']),
          row['period'],
          row['metric_ref'],
          '${row['status'] ?? 'active'}',
          _real(row['current_value']),
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'body_metrics': _LegacySpec(
        columns: const [
          'local_user_id',
          'date',
          'weight_kg',
          'body_fat_pct',
          'lean_mass_kg',
          'measures_json',
          'notes',
          'created_at',
          'updated_at',
        ],
        conflict: const ['local_user_id', 'date'],
        keyOf: (row) => '${_civilOrNow(row['date'])}',
        values: (row) => [
          _owner,
          _civilOrNow(row['date']),
          _real(row['weight_kg']),
          _real(row['body_fat_pct']),
          _real(row['lean_mass_kg']),
          _json(row['measures_json']),
          row['notes'],
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
      'progress_photos': _LegacySpec(
        columns: const [
          'id',
          'local_user_id',
          'date',
          'view',
          'path',
          'storage_path',
          'upload_status',
          'created_at',
          'updated_at',
        ],
        conflict: const ['id'],
        keyOf: idOf,
        values: (row) => [
          '${row['id']}',
          _owner,
          _civilOrNow(row['date']),
          '${row['view']}',
          '',
          '${row['path']}',
          'uploaded',
          _secondsOrNow(row['created_at']),
          _secondsOrNow(row['updated_at']),
        ],
      ),
    };
  }

  String _owner = '';

  Future<void> call(
    String table,
    List<Map<String, dynamic>> rows,
    Set<String> remoteKeys,
  ) async {
    _owner = await _localUserId();
    switch (table) {
      case 'profiles':
        await _hydrateProfile(rows);
        break;
      case 'custom_exercises':
        final images = await _hydrateCustoms(rows);
        final failures = <String>[];
        for (final image in images) {
          final id = image.$1;
          final remotePath = image.$2;
          final mime = image.$3;
          ImageHydrationResult outcome;
          try {
            outcome = imageHydrator == null
                ? ImageHydrationResult.failed
                : await imageHydrator!(id, remotePath, mime);
          } catch (_) {
            outcome = ImageHydrationResult.failed;
          }
          if (outcome == ImageHydrationResult.cancelled) continue;
          if (outcome != ImageHydrationResult.resolved) {
            failures.add(id);
            continue;
          }
          final stored = await (db.select(
            db.exercises,
          )..where((t) => t.id.equals(id))).getSingleOrNull();
          if (stored == null) {
            failures.add(id);
            continue;
          }
          if (stored.imageStoragePath != remotePath ||
              stored.imageUploadStatus != 'uploaded') {
            if (stored.imageUploadStatus == 'pending_upload' ||
                stored.imageUploadStatus == 'pending_delete' ||
                (await unconfirmedKeys(db, 'custom_exercises')).contains(id)) {
              continue;
            }
            failures.add(id);
            continue;
          }
          final path = stored.imagePath;
          if (path == null || path.isEmpty) {
            failures.add(id);
            continue;
          }
          try {
            final bytes = File(path).readAsBytesSync();
            await imageBytesValidator(bytes);
          } catch (_) {
            failures.add(id);
          }
        }
        if (failures.isNotEmpty) {
          throw CustomImageHydrationException(failures);
        }
        break;
      case 'exercise_preferences':
        await _hydratePreferences(rows);
        break;
      case 'progress_photos':
        final spec = _legacy[table];
        final preservedPaths = <String, String>{};
        for (final row in rows) {
          final id = '${row['id']}';
          final stored = await (db.select(
            db.progressPhotos,
          )..where((t) => t.id.equals(id))).getSingleOrNull();
          final path = stored?.path;
          if (path != null && path.isNotEmpty && File(path).existsSync()) {
            preservedPaths[id] = path;
          }
        }
        if (spec != null) await _hydrateLegacy(table, spec, rows);
        for (final entry in preservedPaths.entries) {
          await (db.update(db.progressPhotos)
                ..where((t) => t.id.equals(entry.key)))
              .write(ProgressPhotosCompanion(path: Value(entry.value)));
        }
        if (photoHydrator == null) break;
        final failures = <String>[];
        final protectedPhotos = await unconfirmedKeys(db, 'progress_photos');
        for (final row in rows) {
          final id = '${row['id']}';
          final remotePath = '${row['path']}';
          if (remotePath.isEmpty) continue;
          PhotoHydrationResult result;
          try {
            result = await photoHydrator!(id, remotePath);
          } catch (_) {
            result = const PhotoHydrationResult.failed();
          }
          switch (result.status) {
            case PhotoHydrationStatus.resolved:
              final path = result.path;
              if (path == null || path.isEmpty) {
                failures.add(id);
                break;
              }
              await (db.update(db.progressPhotos)
                    ..where((t) => t.id.equals(id)))
                  .write(ProgressPhotosCompanion(path: Value(path)));
            case PhotoHydrationStatus.missing:
              if (protectedPhotos.contains(id)) break;
              await (db.delete(
                db.progressPhotos,
              )..where((t) => t.id.equals(id))).go();
            case PhotoHydrationStatus.failed:
              failures.add(id);
          }
        }
        // El photoRunner ya pasó (fase anterior al pull): sin esta excepción
        // una foto `uploaded` con `path` vacío contaría como ciclo completo.
        if (failures.isNotEmpty) throw PhotoHydrationException(failures);
        break;
      default:
        final spec = _legacy[table];
        if (spec != null) await _hydrateLegacy(table, spec, rows);
    }
    await onChanged?.call();
  }

  Future<void> _hydrateProfile(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    final row = rows.first;
    await db.transaction(() async {
      // Igual que el resto de entidades: una mutación local sin confirmar
      // (incluido backoff futuro o dead_letter) impide que un snapshot viejo
      // pise nombre, unidades, sexo, altura o avatar_url (T-001).
      final protected = await unconfirmedKeys(db, 'profiles');
      if (protected.contains(syncEntityKey('profiles', const {}))) return;
      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        LocalProfilesCompanion(
          displayName: Value(row['display_name'] as String?),
          unitSystem: Value((row['unit_system'] as String?) ?? 'metric'),
          sex: Value(row['sex'] as String?),
          heightCm: Value(_real(row['height_cm'])),
          avatarUrl: Value(row['avatar_url'] as String?),
        ),
      );
    });
  }

  Future<String> _localUserId() async {
    final profile = await (db.select(
      db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingle();
    return profile.localUserId;
  }

  DateTime _serverTime(Map<String, dynamic> row) {
    final raw = row['updated_at'] ?? row['client_updated_at'];
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.now();
    }
    return DateTime.now();
  }

  /// Devuelve las imágenes remotas que deben descargarse/verificarse.
  Future<List<(String, String, String?)>> _hydrateCustoms(
    List<Map<String, dynamic>> rows,
  ) async {
    final images = <(String, String, String?)>[];
    await db.transaction(() async {
      final protected = await unconfirmedKeys(db, 'custom_exercises');
      for (final row in rows) {
        final id = '${row['id']}';
        if (protected.contains(id)) continue;
        final secondary = row['secondary_muscles'];
        final secondaryJson = secondary == null
            ? '[]'
            : jsonEncode(
                secondary is String ? jsonDecode(secondary) : secondary,
              );
        final remoteImage = row['image_path'];
        final hasImage = remoteImage != null && '$remoteImage'.isNotEmpty;
        final remotePath = hasImage ? '$remoteImage' : null;
        final mime = hasImage ? row['image_mime_type'] as String? : null;
        final now = _serverTime(row);
        final existing = await (db.select(
          db.exercises,
        )..where((t) => t.id.equals(id))).getSingleOrNull();

        // Replace/remove remoto: la clave de Storage puede ser la MISMA y
        // sin embargo haber cambiado el contenido (upsert en la misma key).
        // Se compara la revisión remota (`updated_at`/`client_updated_at`)
        // con la última revisión hidratada local: si el remoto es más nuevo,
        // se invalida `image_path` para forzar la descarga de los bytes de B.
        // El archivo en disco no se borra aqui (puede seguir en uso por una
        // subida pendiente); solo se desvincula de forma segura.
        final existingUpdatedAt = existing?.updatedAt;
        final remoteNewer =
            existingUpdatedAt == null || now.isAfter(existingUpdatedAt);
        final sameRemote =
            existing?.imageStoragePath == remotePath && !remoteNewer;
        final existingPath = existing?.imagePath;
        final keepLocal =
            hasImage &&
            sameRemote &&
            existingPath != null &&
            existingPath.isNotEmpty;
        final localPath = keepLocal ? existingPath : null;

        final companion = ExercisesCompanion.insert(
          id: id,
          name: '${row['name']}',
          bodyPart: '${row['body_part']}',
          equipment: '${row['equipment']}',
          target: '${row['target']}',
          muscleGroup: '${row['muscle_group']}',
          secondaryMuscles: Value(secondaryJson),
          imagePath: Value(localPath),
          createdAt: Value(existing?.createdAt ?? now),
          origin: const Value('custom'),
          localUserId: Value(_owner),
          imageStoragePath: Value(remotePath),
          imageMimeType: Value(mime),
          imageUploadStatus: Value(hasImage ? 'uploaded' : 'none'),
          imageHasRemote: Value(hasImage ? true : null),
          updatedAt: Value(now),
          restSeconds: Value(_int(row['rest_seconds']) ?? 90),
        );
        if (existing == null) {
          await db.into(db.exercises).insert(companion);
        } else {
          await (db.update(
            db.exercises,
          )..where((t) => t.id.equals(id))).write(companion);
        }
        if (remotePath != null) images.add((id, remotePath, mime));
      }
    });
    return images;
  }

  Future<void> _hydratePreferences(List<Map<String, dynamic>> rows) async {
    await db.transaction(() async {
      final protected = await unconfirmedKeys(db, 'exercise_preferences');
      for (final row in rows) {
        final exerciseId = '${row['exercise_id']}';
        if (protected.contains(exerciseId)) continue;
        final secondary = row['secondary_muscles'];
        final secondaryJson = secondary == null
            ? null
            : jsonEncode(
                secondary is String ? jsonDecode(secondary) : secondary,
              );
        final rest = _int(row['rest_seconds']);
        final target = row['target'] as String?;
        final now = _serverTime(row);
        final existing =
            await (db.select(db.exercisePreferences)..where(
                  (t) =>
                      t.localUserId.equals(_owner) &
                      t.exerciseId.equals(exerciseId),
                ))
                .getSingleOrNull();

        if (rest == null && target == null) {
          if (existing != null) {
            await (db.delete(
              db.exercisePreferences,
            )..where((t) => t.id.equals(existing.id))).go();
          }
          continue;
        }

        final companion = ExercisePreferencesCompanion.insert(
          id: existing?.id ?? '${row['id']}',
          localUserId: _owner,
          exerciseId: exerciseId,
          restSeconds: Value(rest),
          target: Value(target),
          muscleGroup: Value(row['muscle_group'] as String?),
          secondaryMuscles: Value(secondaryJson),
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        );
        if (existing == null) {
          await db.into(db.exercisePreferences).insert(companion);
        } else {
          await (db.update(
            db.exercisePreferences,
          )..where((t) => t.id.equals(existing.id))).write(companion);
        }
      }
    });
  }

  Future<void> _hydrateLegacy(
    String table,
    _LegacySpec spec,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    final columns = spec.columns;
    final placeholders = List.filled(columns.length, '?').join(', ');
    // La auditoría local no se reescribe con relojes del dispositivo: solo
    // se usa en el INSERT inicial.
    final updates = columns
        .where(
          (column) =>
              !spec.conflict.contains(column) &&
              column != 'created_at' &&
              column != 'updated_at',
        )
        .map((column) => '$column = excluded.$column')
        .join(', ');
    final statement = updates.isEmpty
        ? 'INSERT OR IGNORE INTO $table (${columns.join(', ')}) '
              'VALUES ($placeholders)'
        : 'INSERT INTO $table (${columns.join(', ')}) VALUES ($placeholders) '
              'ON CONFLICT (${spec.conflict.join(', ')}) DO UPDATE SET $updates';

    await db.transaction(() async {
      final protected = await unconfirmedKeys(db, table);
      for (final row in rows) {
        if (protected.contains(spec.keyOf(row))) continue;
        await db.customStatement(statement, spec.values(row));
      }
    });
  }

  /// Solo se invoca cuando TODOS los snapshots están completos y pertenecen a
  /// [userId]. Un snapshot de otra cuenta (A→B) NUNCA borra datos de la
  /// cuenta anterior: la adopción ya re-encoló esas filas para la identidad
  /// vigente. Borra en orden hijo→padre, solo filas del propietario local y
  /// nunca una entidad con mutación local sin confirmar.
  Future<void> reconcileAbsences(
    Map<String, Set<String>> remoteKeysByTable,
    String userId,
  ) async {
    _owner = await _localUserId();
    final profile = await (db.select(
      db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingle();
    final identityMatches =
        profile.adoptionAuthUserId == userId || profile.authUserId == userId;
    if (!identityMatches) return;

    const ownerScoped = <String, String>{
      'routines': 'SELECT id FROM routines WHERE local_user_id = ?',
      'workouts': 'SELECT id FROM workouts WHERE local_user_id = ?',
      'goals': 'SELECT id FROM goals WHERE local_user_id = ?',
      'progress_photos':
          'SELECT id FROM progress_photos WHERE local_user_id = ?',
      'routine_exercises':
          'SELECT re.id FROM routine_exercises re '
          'JOIN routines r ON r.id = re.routine_id '
          'WHERE r.local_user_id = ?',
      'routine_sets':
          'SELECT rs.id FROM routine_sets rs '
          'JOIN routine_exercises re ON re.id = rs.routine_exercise_id '
          'JOIN routines r ON r.id = re.routine_id '
          'WHERE r.local_user_id = ?',
      'workout_exercises':
          'SELECT we.id FROM workout_exercises we '
          'JOIN workouts w ON w.id = we.workout_id '
          'WHERE w.local_user_id = ?',
      'workout_sets':
          'SELECT ws.id FROM workout_sets ws '
          'JOIN workout_exercises we ON we.id = ws.workout_exercise_id '
          'JOIN workouts w ON w.id = we.workout_id '
          'WHERE w.local_user_id = ?',
    };

    final reverseOrder = syncEntityOrder.reversed.toList();
    await db.transaction(() async {
      for (final table in reverseOrder) {
        final remoteKeys = remoteKeysByTable[table];
        if (remoteKeys == null) continue;
        final protected = await unconfirmedKeys(db, table);
        if (table == 'exercise_preferences') {
          final local = await (db.select(
            db.exercisePreferences,
          )..where((t) => t.localUserId.equals(_owner))).get();
          for (final preference in local) {
            if (remoteKeys.contains(preference.exerciseId)) continue;
            if (protected.contains(preference.exerciseId)) continue;
            await (db.delete(
              db.exercisePreferences,
            )..where((t) => t.id.equals(preference.id))).go();
          }
          continue;
        }
        if (table == 'body_metrics') {
          final local = await (db.select(
            db.bodyMetrics,
          )..where((t) => t.localUserId.equals(_owner))).get();
          for (final metric in local) {
            final key = '${metric.date.millisecondsSinceEpoch ~/ 1000}';
            if (remoteKeys.contains(key)) continue;
            if (protected.contains(key)) continue;
            await (db.delete(db.bodyMetrics)..where(
                  (t) =>
                      t.localUserId.equals(_owner) & t.date.equals(metric.date),
                ))
                .go();
          }
          continue;
        }
        if (table == 'profiles' || table == 'custom_exercises') continue;
        final spec = _legacy[table];
        if (spec == null) continue;
        final scoped = ownerScoped[table];
        final localIds = scoped == null
            ? await db.customSelect('SELECT id FROM $table').get()
            : await db
                  .customSelect(scoped, variables: [Variable<String>(_owner)])
                  .get();
        for (final row in localIds) {
          final id = row.read<String>('id');
          if (remoteKeys.contains(id)) continue;
          if (protected.contains(id)) continue;
          await db.customStatement('DELETE FROM $table WHERE id = ?', [id]);
        }
      }
    });
    await onChanged?.call();
  }
}
