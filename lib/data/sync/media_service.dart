import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/custom_exercise_image.dart';
import '../local/database.dart';
import 'sync_outbox.dart';
import 'sync_records.dart';

abstract class MediaGateway {
  Future<void> upload(String path, Uint8List bytes, String mimeType);
  Future<Uint8List?> download(String path);
  Future<void> remove(String path);
}

enum ImageHydrationResult { resolved, cancelled, failed }

class MediaNotFoundException implements Exception {
  const MediaNotFoundException();
}

class MediaCycleResult {
  const MediaCycleResult({
    required this.uploaded,
    required this.deleted,
    required this.failed,
    required this.pendingRemaining,
  });

  final int uploaded;
  final int deleted;
  final int failed;
  final int pendingRemaining;

  bool get fullyComplete => failed == 0 && pendingRemaining == 0;

  static const MediaCycleResult clean = MediaCycleResult(
    uploaded: 0,
    deleted: 0,
    failed: 0,
    pendingRemaining: 0,
  );
}

/// Máquina local de media aprobada en D-143. El estado de subida nunca se
/// serializa: los bytes válidos preceden a `uploaded`, `pending_delete`
/// sobrevive hasta confirmar el borrado y `none` solo llega cuando no queda
/// operación. El archivo local original no se borra al subir.
class CustomExerciseMediaService {
  CustomExerciseMediaService({
    required this.db,
    required this.gateway,
    required this.authUserIdProvider,
    required this.enqueueMetadata,
    this.validate = validateCustomImageBytes,
    this.documentsDir = getApplicationDocumentsDirectory,
  });

  final AppDatabase db;
  final MediaGateway gateway;
  final String Function() authUserIdProvider;
  final Future<void> Function(String table, Map<String, dynamic> payload)
  enqueueMetadata;
  final ImageBytesValidator validate;
  final Future<Directory> Function() documentsDir;

  String get authUserId => authUserIdProvider();

  String canonicalPath(String exerciseId) => '$authUserId/$exerciseId';

  bool isAllowedPath(String? path, String exerciseId) =>
      path != null && path == canonicalPath(exerciseId);

  Future<MediaCycleResult> processPending() async {
    final pending =
        await (db.select(db.exercises)..where(
              (t) =>
                  t.origin.equals('custom') &
                  (t.imageUploadStatus.equals('pending_upload') |
                      t.imageUploadStatus.equals('pending_delete')),
            ))
            .get();
    var uploaded = 0;
    var deleted = 0;
    var failed = 0;

    for (final exercise in pending) {
      if (exercise.imageUploadStatus == 'pending_upload') {
        final ok = await _upload(exercise);
        if (ok) {
          uploaded++;
        } else {
          failed++;
        }
      } else {
        final ok = await _delete(exercise);
        if (ok) {
          deleted++;
        } else {
          failed++;
        }
      }
    }

    final remaining =
        await (db.select(db.exercises)..where(
              (t) =>
                  t.origin.equals('custom') &
                  (t.imageUploadStatus.equals('pending_upload') |
                      t.imageUploadStatus.equals('pending_delete')),
            ))
            .get();
    return MediaCycleResult(
      uploaded: uploaded,
      deleted: deleted,
      failed: failed,
      pendingRemaining: remaining.length,
    );
  }

  bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<bool> _upload(Exercise exercise) async {
    final localPath = exercise.imagePath;
    if (localPath == null) return false;
    final file = File(localPath);
    if (!await file.exists()) return false;

    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
      await validate(bytes);
    } catch (_) {
      return false;
    }

    final mime = exercise.imageMimeType ?? 'image/jpeg';
    final path = canonicalPath(exercise.id);
    try {
      await gateway.upload(path, bytes, mime);
    } catch (_) {
      return false;
    }

    // Race A→B: tras el await, verificar la fila Y el contenido efectivo del
    // archivo contra los bytes que realmente se subieron. Si B reemplazó o
    // retiró la imagen (mismo path con otros bytes o path distinto), se
    // conserva `pending_upload` para B: no se marca `uploaded` ni se encola
    // metadata como confirmada. `image_has_remote` no se altera.
    final current = await (db.select(
      db.exercises,
    )..where((t) => t.id.equals(exercise.id))).getSingleOrNull();
    if (current == null || current.imageUploadStatus != 'pending_upload') {
      return false;
    }
    if (current.imagePath != localPath ||
        current.imageMimeType != exercise.imageMimeType) {
      return false;
    }
    final currentFile = File(localPath);
    if (!await currentFile.exists()) return false;
    final Uint8List after;
    try {
      after = await currentFile.readAsBytes();
    } catch (_) {
      return false;
    }
    if (!_sameBytes(after, bytes)) return false;

    try {
      await (db.update(
        db.exercises,
      )..where((t) => t.id.equals(exercise.id))).write(
        ExercisesCompanion(
          imageUploadStatus: const Value('uploaded'),
          imageHasRemote: const Value(true),
          imageStoragePath: Value(path),
          updatedAt: Value(DateTime.now()),
        ),
      );
      final updated = await (db.select(
        db.exercises,
      )..where((t) => t.id.equals(exercise.id))).getSingle();
      await enqueueMetadata('custom_exercises', customExercisePayload(updated));
    } catch (_) {
      // Los bytes ya están remotos, pero la metadata no viajó: se conserva
      // una intención reintentable y la atención, sin fingir un ciclo
      // completo. El reintento de subida es idempotente (upsert).
      await (db.update(
        db.exercises,
      )..where((t) => t.id.equals(exercise.id))).write(
        const ExercisesCompanion(
          imageUploadStatus: Value('pending_upload'),
          imageHasRemote: Value(true),
        ),
      );
      return false;
    }
    return true;
  }

  Future<bool> _delete(Exercise exercise) async {
    final path = exercise.imageStoragePath ?? canonicalPath(exercise.id);
    if (!isAllowedPath(path, exercise.id)) return false;
    try {
      await gateway.remove(path);
    } on MediaNotFoundException {
      // Solo NotFound cuenta como ya ausente; red/permiso conservan la
      // intención de borrado.
    } catch (_) {
      return false;
    }

    final current = await (db.select(
      db.exercises,
    )..where((t) => t.id.equals(exercise.id))).getSingleOrNull();
    if (current == null || current.imageUploadStatus != 'pending_delete') {
      return false;
    }

    try {
      await (db.update(
        db.exercises,
      )..where((t) => t.id.equals(exercise.id))).write(
        ExercisesCompanion(
          imageUploadStatus: const Value('none'),
          imageHasRemote: const Value(null),
          imageStoragePath: const Value(null),
          imageMimeType: const Value(null),
          imagePath: const Value(null),
        ),
      );
      final updated = await (db.select(
        db.exercises,
      )..where((t) => t.id.equals(exercise.id))).getSingle();
      await enqueueMetadata('custom_exercises', customExercisePayload(updated));
    } catch (_) {
      await (db.update(
        db.exercises,
      )..where((t) => t.id.equals(exercise.id))).write(
        const ExercisesCompanion(imageUploadStatus: Value('pending_delete')),
      );
      return false;
    }
    return true;
  }

  /// Huella barata del contenido para detectar una edición concurrente que
  /// reescribió el MISMO archivo durante el vuelo de la descarga.
  int _fingerprint(Uint8List bytes) {
    var hash = 0x811c9dc5;
    for (final byte in bytes) {
      hash = (hash ^ byte) * 0x01000193 & 0xffffffff;
    }
    return hash;
  }

  Future<int?> _localFingerprint(String? path) async {
    if (path == null || path.isEmpty || !await File(path).exists()) return null;
    try {
      return _fingerprint(await File(path).readAsBytes());
    } catch (_) {
      return null;
    }
  }

  /// Hidrata la imagen de un personalizado descargado. Rechaza claves fuera
  /// de `<auth.uid()>/<exerciseId>` y valida los bytes recibidos. Un fallo
  /// de bytes devuelve [ImageHydrationResult.failed] y deja el estado
  /// `uploaded` sin archivo como intención reintentable (ThumbFallback).
  ///
  /// Race A→B: se captura la identidad de la fila Y del archivo local ANTES
  /// del `await` de descarga y se vuelve a comprobar, dentro de una
  /// transacción, tras descargar. Si el usuario reemplazó o retiró la imagen
  /// mientras A estaba en vuelo, NO se marca `uploaded` con A, NO se
  /// desvincula B y se conserva su `pending_upload`/outbox; se devuelve
  /// [ImageHydrationResult.cancelled], que no acredita los bytes de A.
  Future<ImageHydrationResult> hydrateImage({
    required String exerciseId,
    required String remotePath,
    String? mimeType,
  }) async {
    if (!isAllowedPath(remotePath, exerciseId)) {
      throw const FormatException('Clave de imagen no permitida');
    }
    final before = await (db.select(
      db.exercises,
    )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
    if (before == null) return ImageHydrationResult.failed;

    final identity = _HydrationIdentity(
      imagePath: before.imagePath,
      imageUploadStatus: before.imageUploadStatus,
      imageStoragePath: before.imageStoragePath,
      imageMimeType: before.imageMimeType,
      updatedAt: before.updatedAt,
      localFingerprint: await _localFingerprint(before.imagePath),
    );

    var validLocal = false;
    if (before.imagePath != null &&
        before.imagePath!.isNotEmpty &&
        await File(before.imagePath!).exists()) {
      try {
        await validate(await File(before.imagePath!).readAsBytes());
        validLocal = true;
      } catch (_) {
        validLocal = false;
      }
    }

    Uint8List? downloaded;
    if (!validLocal) {
      try {
        final bytes = await gateway.download(remotePath);
        if (bytes != null) {
          await validate(bytes);
          downloaded = bytes;
        }
      } catch (_) {
        downloaded = null;
      }
    }

    // Recheck transaccional: identidad de fila, contenido del archivo local y
    // ausencia de mutación pending/dead_letter para la entidad.
    final stillValid = await db.transaction(() async {
      final current = await (db.select(
        db.exercises,
      )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
      if (current == null) return false;
      if (!identity.matchesRow(current)) return false;
      if (identity.localFingerprint !=
          await _localFingerprint(current.imagePath)) {
        return false;
      }
      final protected = await unconfirmedKeys(db, 'custom_exercises');
      return !protected.contains(exerciseId);
    });
    if (!stillValid) return ImageHydrationResult.cancelled;

    var byteFailure = !validLocal && downloaded == null;
    String? resolvedPath = validLocal ? before.imagePath : null;
    if (downloaded != null) {
      try {
        resolvedPath = await _writeImage(exerciseId, downloaded, mimeType);
      } catch (_) {
        byteFailure = true;
        resolvedPath = null;
      }
    }

    // Segunda comprobación justo antes de confirmar la fila: la escritura
    // atómica del archivo pudo coincidir con otra edición local.
    final confirmed = await db.transaction(() async {
      final current = await (db.select(
        db.exercises,
      )..where((t) => t.id.equals(exerciseId))).getSingleOrNull();
      if (current == null || !identity.matchesRow(current)) return false;
      final protected = await unconfirmedKeys(db, 'custom_exercises');
      return !protected.contains(exerciseId);
    });
    if (!confirmed) {
      if (downloaded != null) await _removeWrittenImage(resolvedPath);
      return ImageHydrationResult.cancelled;
    }

    await (db.update(
      db.exercises,
    )..where((t) => t.id.equals(exerciseId))).write(
      ExercisesCompanion(
        imageUploadStatus: const Value('uploaded'),
        imageHasRemote: const Value(true),
        imageStoragePath: Value(remotePath),
        imageMimeType: Value(mimeType),
        imagePath: Value(resolvedPath),
      ),
    );
    return byteFailure
        ? ImageHydrationResult.failed
        : ImageHydrationResult.resolved;
  }

  Future<void> _removeWrittenImage(String? path) async {
    if (path == null) return;
    final written = File(path);
    if (await written.exists()) await written.delete();
  }

  Future<String> _writeImage(
    String exerciseId,
    Uint8List bytes,
    String? mimeType,
  ) async {
    final profile = await (db.select(
      db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingle();
    final directory = Directory(
      '${(await documentsDir()).path}${Platform.pathSeparator}'
      'custom_exercise_images${Platform.pathSeparator}${profile.localUserId}',
    );
    await directory.create(recursive: true);
    final extension = switch (mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'jpg',
    };
    // Destino único por contenido: una descarga nunca sobrescribe los bytes
    // que B pudo haber dejado en otro (o el mismo) archivo.
    final path =
        '${directory.path}${Platform.pathSeparator}'
        '$exerciseId-sync-${_fingerprint(bytes)}.$extension';
    final temporary = File('$path.tmp');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(path);
      return path;
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }
}

class _HydrationIdentity {
  const _HydrationIdentity({
    required this.imagePath,
    required this.imageUploadStatus,
    required this.imageStoragePath,
    required this.imageMimeType,
    required this.updatedAt,
    required this.localFingerprint,
  });

  final String? imagePath;
  final String? imageUploadStatus;
  final String? imageStoragePath;
  final String? imageMimeType;
  final DateTime? updatedAt;
  final int? localFingerprint;

  bool matchesRow(Exercise row) =>
      row.imagePath == imagePath &&
      row.imageUploadStatus == imageUploadStatus &&
      row.imageStoragePath == imageStoragePath &&
      row.imageMimeType == imageMimeType &&
      row.updatedAt == updatedAt;
}
