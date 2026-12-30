import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../domain/progress_photos.dart';
import '../local/database.dart';
import '../sync/sync_outbox.dart';
import 'workout_repository.dart' show MutationEnqueuer;

/// Sube los bytes de una foto al bucket privado (spec 009, RF-7). Se
/// inyecta en los tests para evitar la red.
typedef PhotoUploader = Future<void> Function(
  String storagePath,
  Uint8List bytes,
);

/// Descarga los bytes de una foto remota desde Storage. Se inyecta en los
/// tests/réplica para resolver rutas locales sin cliente Supabase real.
typedef PhotoDownloader = Future<Uint8List> Function(String remotePath);

class PhotoObjectNotFoundException implements Exception {
  const PhotoObjectNotFoundException([this.remotePath]);

  final String? remotePath;

  @override
  String toString() =>
      'Objeto remoto no encontrado'
      '${remotePath == null ? '' : ': $remotePath'}';
}

enum PhotoHydrationStatus { resolved, missing, failed }

class PhotoHydrationResult {
  const PhotoHydrationResult.resolved(this.path)
    : status = PhotoHydrationStatus.resolved;

  const PhotoHydrationResult.missing()
    : status = PhotoHydrationStatus.missing,
      path = null;

  const PhotoHydrationResult.failed()
    : status = PhotoHydrationStatus.failed,
      path = null;

  final PhotoHydrationStatus status;
  final String? path;
}

/// Resultado de la fase de fotos del ciclo. Un fallo real de Storage deja
/// `pendingRemaining > 0` y se propaga al motor, que no puede marcar
/// «Actualizado» ni limpiar la atención.
class PhotoCycleResult {
  const PhotoCycleResult({
    required this.uploaded,
    required this.failed,
    required this.pendingRemaining,
  });

  final int uploaded;
  final int failed;
  final int pendingRemaining;

  bool get fullyComplete => failed == 0 && pendingRemaining == 0;

  static const PhotoCycleResult clean = PhotoCycleResult(
    uploaded: 0,
    failed: 0,
    pendingRemaining: 0,
  );
}

/// Fotos de progreso (spec 009, RF-5 a RF-10): guarda el JPEG comprimido
/// en el directorio de documentos, mantiene la fila local con su estado de
/// subida y encola la metadata para Supabase. La UI nunca espera a la red.
class PhotoRepository {
  final AppDatabase _db;
  final SupabaseClient? _supabase;
  final MutationEnqueuer? enqueue;
  final PhotoUploader? uploader;
  final PhotoDownloader? downloader;
  final Future<Directory> Function() documentsDir;

  PhotoRepository(
    this._db, {
    this._supabase,
    this.enqueue,
    this.uploader,
    this.downloader,
    this.documentsDir = getApplicationDocumentsDirectory,
  });

  static const String bucket = 'progress-photos';

  Stream<List<ProgressPhoto>> watchPhotos({String? view}) {
    final query = _db.select(_db.progressPhotos)
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.createdAt),
      ]);
    if (view != null) {
      query.where((t) => t.view.equals(view));
    }
    return query.watch();
  }

  /// Días (civil) que tienen al menos una foto, para el comparador (RF-8).
  Stream<List<DateTime>> watchDates() =>
      (_db.select(
        _db.progressPhotos,
      )..orderBy([(t) => OrderingTerm.desc(t.date)])).watch().map((rows) {
        final seen = <DateTime>{};
        return [
          for (final row in rows)
            if (seen.add(row.date)) row.date,
        ];
      });

  /// La clave del objeto en Storage para una foto suya (RF-6).
  static String storagePathFor(String userId, String id) => '$userId/$id.jpg';

  /// Guarda una foto comprimida localmente (RF-7): crea la fila pendiente,
  /// escribe el fichero y encola la metadata. El `image_picker` ya comprime
  /// por debajo; se espera un JPEG por debajo de 500 KB.
  Future<ProgressPhoto> addPhoto({
    required DateTime date,
    required String view,
    required Uint8List bytes,
  }) async {
    if (!isPhotoView(view)) {
      throw ArgumentError.value(view, 'view');
    }
    if (bytes.isEmpty) {
      throw ArgumentError('La foto está vacía');
    }
    final now = DateTime.now();
    final profile = await _profile();
    final id = const Uuid().v4();
    final storagePath = storagePathFor(profile.localUserId, id);
    final file = await _writeFile(id, bytes);
    final day = DateTime(date.year, date.month, date.day);

    await _db
        .into(_db.progressPhotos)
        .insert(
          ProgressPhotosCompanion.insert(
            id: id,
            localUserId: profile.localUserId,
            date: day,
            view: view,
            path: file.path,
            storagePath: storagePath,
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    await _enqueueRow('upsert', 'progress_photos', {
      'id': id,
      'date': day.toIso8601String(),
      'view': view,
      'path': storagePath,
    });
    return ProgressPhoto(
      id: id,
      localUserId: profile.localUserId,
      date: day,
      view: view,
      path: file.path,
      storagePath: storagePath,
      uploadStatus: 'pending',
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Sube a Storage las fotos aún pendientes (RF-7). Se llama en cada ciclo
  /// de sync con sesión; un fallo deja la foto pendiente y se informa en el
  /// resultado para que el ciclo no se declare completo.
  Future<PhotoCycleResult> uploadPending() async {
    final uploader = this.uploader;
    var uploaded = 0;
    var failed = 0;
    final pending = await (_db.select(
      _db.progressPhotos,
    )..where((t) => t.uploadStatus.isNotValue('uploaded'))).get();
    if (uploader == null) {
      failed += pending.length;
    } else {
      for (final photo in pending) {
        final file = File(photo.path);
        if (!file.existsSync()) {
          failed++;
          continue;
        }
        try {
          await uploader(await _remotePath(photo), await file.readAsBytes());
          await (_db.update(
            _db.progressPhotos,
          )..where((t) => t.id.equals(photo.id))).write(
            ProgressPhotosCompanion(
              uploadStatus: const Value('uploaded'),
              updatedAt: Value(DateTime.now()),
            ),
          );
          uploaded++;
        } catch (_) {
          // Sin red o fallo transitorio: queda pendiente y se propaga.
          failed++;
        }
      }
    }
    // Fotos ya `uploaded` pero sin archivo local utilizable (réplica recién
    // hidratada): se resuelven aquí. Un fallo de descarga se propaga para que
    // el ciclo NO marque «Actualizado» con media pendiente.
    final hydrated = await (_db.select(
      _db.progressPhotos,
    )..where((t) => t.uploadStatus.equals('uploaded'))).get();
    var downloadFailures = 0;
    for (final photo in hydrated) {
      if (photo.path.isNotEmpty && File(photo.path).existsSync()) continue;
      final result = await hydrateRemotePhoto(
        id: photo.id,
        remotePath: await _remotePath(photo),
      );
      switch (result.status) {
        case PhotoHydrationStatus.resolved:
          break;
        case PhotoHydrationStatus.missing:
          await _removeLocalOrphan(photo.id);
          break;
        case PhotoHydrationStatus.failed:
          downloadFailures++;
          break;
      }
    }
    final remaining = await (_db.select(
      _db.progressPhotos,
    )..where((t) => t.uploadStatus.isNotValue('uploaded'))).get();
    return PhotoCycleResult(
      uploaded: uploaded,
      failed: failed + downloadFailures,
      pendingRemaining: remaining.length + downloadFailures,
    );
  }

  Future<Uint8List?> _download(String remotePath) async {
    final downloader = this.downloader;
    if (downloader != null) {
      return downloader(remotePath);
    }
    final supabase = _supabase;
    if (supabase == null) return null;
    try {
      return await supabase.storage.from(bucket).download(remotePath);
    } catch (error) {
      if (_isNotFound(error)) {
        throw PhotoObjectNotFoundException(remotePath);
      }
      rethrow;
    }
  }

  bool _isNotFound(Object error) {
    if (error is! StorageException) return false;
    if (error.statusCode == '404') return true;
    final text = error.toString().toLowerCase();
    return text.contains('404') || text.contains('not found');
  }

  /// Resuelve la ruta local de una foto remota hidratada: descarga los bytes,
  /// los persiste en documentos y ACTUALIZA la fila con la ruta real. Devuelve
  /// `missing` si el objeto no existe y `failed` ante cualquier otro fallo.
  Future<PhotoHydrationResult> hydrateRemotePhoto({
    required String id,
    required String remotePath,
  }) async {
    // Idempotente: si el ciclo anterior ya resolvió un archivo válido, no
    // se vuelve a descargar ni se reescribe la fila.
    final stored = await (_db.select(
      _db.progressPhotos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (stored != null &&
        stored.path.isNotEmpty &&
        File(stored.path).existsSync()) {
      return PhotoHydrationResult.resolved(stored.path);
    }
    Uint8List? bytes;
    try {
      bytes = await _download(remotePath);
    } on PhotoObjectNotFoundException {
      return const PhotoHydrationResult.missing();
    } catch (_) {
      return const PhotoHydrationResult.failed();
    }
    if (bytes == null || bytes.isEmpty) {
      return const PhotoHydrationResult.failed();
    }
    try {
      final file = await _writeFile(id, bytes);
      await (_db.update(_db.progressPhotos)..where((t) => t.id.equals(id)))
          .write(ProgressPhotosCompanion(path: Value(file.path)));
      return PhotoHydrationResult.resolved(file.path);
    } catch (_) {
      return const PhotoHydrationResult.failed();
    }
  }

  /// Devuelve la ruta local de la foto, descargándola desde Storage si no
  /// está en el dispositivo (RF-9: caché en disco para uso sin conexión).
  /// Una fila hidratada con `path` vacío NUNCA devuelve esa cadena vacía:
  /// se resuelve y se persiste la ruta real antes de devolverla.
  Future<String?> ensureLocal(ProgressPhoto photo) async {
    if (photo.path.isNotEmpty && File(photo.path).existsSync()) {
      return photo.path;
    }
    final result = await hydrateRemotePhoto(
      id: photo.id,
      remotePath: await _remotePath(photo),
    );
    return result.status == PhotoHydrationStatus.resolved ? result.path : null;
  }

  /// Igual que [ensureLocal] pero devuelve la foto con su `path` ya resuelto,
  /// para que la UI no reconstruya un `Image.file` con una ruta obsoleta.
  Future<ProgressPhoto?> ensureLocalPhoto(ProgressPhoto photo) async {
    final resolved = await ensureLocal(photo);
    if (resolved == null) return null;
    return photo.copyWith(path: resolved);
  }

  /// Borra la foto local, de Storage y en la tabla remota (RF-10). El
  /// objeto remoto se elimina al consumir la cola de sync; si no hay red,
  /// la cola lo reintenta sin perder la intención de borrado.
  Future<void> deletePhoto(String id) async {
    final photo = await (_db.select(
      _db.progressPhotos,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (photo == null) return;
    await _deleteFile(photo.path);
    await (_db.delete(_db.progressPhotos)..where((t) => t.id.equals(id))).go();
    await _enqueueRow('delete', 'progress_photos', {
      'id': id,
      'path': photo.storagePath,
    });
  }

  Future<void> deleteAllPhotos() async {
    final photos = await _db.select(_db.progressPhotos).get();
    if (photos.isEmpty) return;
    for (final photo in photos) {
      await _deleteFile(photo.path);
      await _enqueueRow('delete', 'progress_photos', {
        'id': photo.id,
        'path': photo.storagePath,
      });
    }
    await _db.delete(_db.progressPhotos).go();
  }

  /// Clave real del objeto en Storage: la carpeta es el `auth.uid()` de la
  /// sesión activa (política del bucket); sin sesión se usa el id local
  /// con el que se creó la fila.
  Future<String> _remotePath(ProgressPhoto photo) async {
    final uid = _supabase?.auth.currentUser?.id;
    return uid == null ? photo.storagePath : storagePathFor(uid, photo.id);
  }

  Future<File> _writeFile(String id, Uint8List bytes) async {
    final dir = Directory(
      '${(await documentsDir()).path}${Platform.pathSeparator}'
      'progress_photos',
    );
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$id.jpg');
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<void> _deleteFile(String path) async {
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  Future<void> _removeLocalOrphan(String id) async {
    final protected = await unconfirmedKeys(_db, 'progress_photos');
    if (protected.contains(id)) return;
    await (_db.delete(_db.progressPhotos)..where((t) => t.id.equals(id))).go();
  }

  Future<LocalProfile> _profile() async =>
      (_db.select(_db.localProfiles)..where((t) => t.id.equals(1))).getSingle();

  Future<void> _enqueueRow(
    String operation,
    String table,
    Map<String, dynamic> payload,
  ) async {
    await enqueue?.call(operation, table, jsonEncode(payload));
  }
}
