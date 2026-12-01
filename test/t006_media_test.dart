import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/media_service.dart';

import 'custom_image_fixtures.dart';

const String authUid = 'auth-media';

class FakeGateway implements MediaGateway {
  final Map<String, Uint8List> objects = {};
  final List<String> uploads = [];
  final List<String> removes = [];
  bool uploadFails = false;
  bool removeFails = false;
  bool removeNotFound = false;
  bool downloadFails = false;

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    if (uploadFails) throw Exception('sin red');
    uploads.add(path);
    objects[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> download(String path) async {
    if (downloadFails) throw Exception('sin red');
    return objects[path];
  }

  @override
  Future<void> remove(String path) async {
    if (removeNotFound) throw const MediaNotFoundException();
    if (removeFails) throw Exception('sin red');
    removes.add(path);
    objects.remove(path);
  }
}

/// Simula una edición concurrente (dispositivo B) que ocurre mientras el
/// `await` de subida de A está en vuelo.
class RacingGateway extends FakeGateway {
  Future<void> Function()? duringUpload;

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    await super.upload(path, bytes, mimeType);
    final hook = duringUpload;
    if (hook != null) await hook();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Directory documents;
  late FakeGateway gateway;
  late List<Map<String, dynamic>> metadata;
  bool metadataFails = false;
  late CustomExerciseMediaService service;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    documents = await Directory.systemTemp.createTemp('hevywork-t006-media-');
    gateway = FakeGateway();
    metadata = [];
    metadataFails = false;
    service = CustomExerciseMediaService(
      db: db,
      gateway: gateway,
      authUserIdProvider: () => authUid,
      documentsDir: () async => documents,
      enqueueMetadata: (table, payload) async {
        if (metadataFails) throw StateError('metadata');
        metadata.add({'table': table, ...payload});
      },
    );
  });

  tearDown(() async {
    await db.close();
    if (documents.existsSync()) documents.deleteSync(recursive: true);
  });

  Future<String> writeImage(String name, Uint8List bytes) async {
    final file = File('${documents.path}/$name.jpg');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> seedCustom({
    required String status,
    String? imagePath,
    String? storagePath,
    bool? hasRemote,
    String mime = 'image/jpeg',
  }) async {
    final profile = await db.select(db.localProfiles).getSingle();
    await db
        .into(db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: 'custom_media',
            name: 'Curl con imagen',
            bodyPart: 'upper arms',
            equipment: 'dumbbell',
            target: 'biceps',
            muscleGroup: 'biceps',
            imagePath: Value(imagePath),
            createdAt: Value(DateTime(2026, 11, 30)),
            origin: const Value('custom'),
            localUserId: Value(profile.localUserId),
            imageStoragePath: Value(storagePath),
            imageMimeType: Value(mime),
            imageUploadStatus: Value(status),
            imageHasRemote: Value(hasRemote),
            updatedAt: Value(DateTime(2026, 11, 30)),
          ),
        );
  }

  Future<Exercise> current() => (db.select(
    db.exercises,
  )..where((t) => t.id.equals('custom_media'))).getSingle();

  test('primera subida valida bytes y conserva el archivo local', () async {
    final jpeg = validJpegImageBytes();
    final path = await writeImage('primera', jpeg);
    await seedCustom(status: 'pending_upload', imagePath: path);

    final result = await service.processPending();

    expect(result.uploaded, 1);
    expect(result.failed, 0);
    expect(result.pendingRemaining, 0);
    expect(gateway.uploads, ['$authUid/custom_media']);
    expect(gateway.objects['$authUid/custom_media'], isNotNull);
    expect(File(path).existsSync(), isTrue);

    final exercise = await current();
    expect(exercise.imageUploadStatus, 'uploaded');
    expect(exercise.imageHasRemote, isTrue);
    expect(exercise.imageStoragePath, '$authUid/custom_media');
    expect(exercise.imagePath, path);
    expect(metadata.single['image_path'], isNotNull);
    expect(metadata.single['image_mime_type'], 'image/jpeg');
  });

  test('reemplazo usa la misma clave Auth sin borrar el original', () async {
    final jpeg = validJpegImageBytes();
    final png = validPngImageBytes();
    final first = await writeImage('primera', jpeg);
    await seedCustom(status: 'pending_upload', imagePath: first);
    await service.processPending();

    final replacement = await writeImage('reemplazo', png);
    await (db.update(
      db.exercises,
    )..where((t) => t.id.equals('custom_media'))).write(
      ExercisesCompanion(
        imagePath: Value(replacement),
        imageMimeType: const Value('image/png'),
        imageUploadStatus: const Value('pending_upload'),
      ),
    );

    final result = await service.processPending();

    expect(result.uploaded, 1);
    expect(gateway.uploads, ['$authUid/custom_media', '$authUid/custom_media']);
    expect(File(first).existsSync(), isTrue);
    expect((await current()).imageUploadStatus, 'uploaded');
  });

  test(
    'remove tras replace conserva la clave y pending_delete hasta borrar',
    () async {
      final jpeg = validJpegImageBytes();
      final path = await writeImage('primera', jpeg);
      await seedCustom(status: 'pending_upload', imagePath: path);
      await service.processPending();
      gateway.objects['$authUid/custom_media'] = validPngImageBytes();

      // replace→remove deja el estado aprobado por T-004/D-129.
      await (db.update(
        db.exercises,
      )..where((t) => t.id.equals('custom_media'))).write(
        const ExercisesCompanion(
          imageUploadStatus: Value('pending_delete'),
          imagePath: Value(null),
          imageMimeType: Value(null),
        ),
      );
      final before = await current();
      expect(before.imageStoragePath, '$authUid/custom_media');
      expect(before.imageHasRemote, isTrue);

      gateway.removeFails = true;
      final failed = await service.processPending();
      expect(failed.failed, 1);
      expect((await current()).imageUploadStatus, 'pending_delete');
      expect((await current()).imageStoragePath, '$authUid/custom_media');

      gateway.removeFails = false;
      final ok = await service.processPending();
      expect(ok.deleted, 1);
      expect(gateway.removes, ['$authUid/custom_media']);
      final after = await current();
      expect(after.imageUploadStatus, 'none');
      expect(after.imageStoragePath, isNull);
      expect(after.imageMimeType, isNull);
      expect(after.imageHasRemote, isNull);
      expect(metadata.last['image_path'], isNull);
    },
  );

  test('NotFound cuenta como ya ausente; un error de red no', () async {
    await seedCustom(
      status: 'pending_delete',
      storagePath: '$authUid/custom_media',
      hasRemote: true,
    );
    gateway.removeNotFound = true;
    final notFound = await service.processPending();
    expect(notFound.deleted, 1);
    expect((await current()).imageUploadStatus, 'none');

    await (db.update(
      db.exercises,
    )..where((t) => t.id.equals('custom_media'))).write(
      const ExercisesCompanion(
        imageUploadStatus: Value('pending_delete'),
        imageStoragePath: Value('$authUid/custom_media'),
      ),
    );
    gateway.removeNotFound = false;
    gateway.removeFails = true;
    final network = await service.processPending();
    expect(network.failed, 1);
    expect((await current()).imageUploadStatus, 'pending_delete');
  });

  test(
    'archivo ausente o corrupto conserva la intención sin fingir éxito',
    () async {
      await seedCustom(
        status: 'pending_upload',
        imagePath: '${documents.path}/inexistente.jpg',
      );
      final missing = await service.processPending();
      expect(missing.failed, 1);
      expect(gateway.uploads, isEmpty);
      expect((await current()).imageUploadStatus, 'pending_upload');

      final corrupt = await writeImage(
        'corrupto',
        Uint8List.fromList([1, 2, 3]),
      );
      await (db.update(db.exercises)..where((t) => t.id.equals('custom_media')))
          .write(ExercisesCompanion(imagePath: Value(corrupt)));
      final invalid = await service.processPending();
      expect(invalid.failed, 1);
      expect(gateway.uploads, isEmpty);
      expect((await current()).imageUploadStatus, 'pending_upload');
    },
  );

  test('fallo de subida conserva pending_upload', () async {
    final path = await writeImage('primera', validJpegImageBytes());
    await seedCustom(status: 'pending_upload', imagePath: path);
    gateway.uploadFails = true;

    final result = await service.processPending();

    expect(result.failed, 1);
    expect((await current()).imageUploadStatus, 'pending_upload');
    expect(gateway.objects, isEmpty);
  });

  test(
    'fallo de metadata tras bytes subidos deja intención reintentable',
    () async {
      final path = await writeImage('primera', validJpegImageBytes());
      await seedCustom(status: 'pending_upload', imagePath: path);
      metadataFails = true;

      final result = await service.processPending();

      expect(result.failed, 1);
      expect(gateway.objects.containsKey('$authUid/custom_media'), isTrue);
      final exercise = await current();
      expect(exercise.imageUploadStatus, 'pending_upload');
      expect(exercise.imageHasRemote, isTrue);
    },
  );

  test('descarga bajo demanda valida bytes y escribe archivo local', () async {
    await seedCustom(status: 'none');
    gateway.objects['$authUid/custom_media'] = validPngImageBytes();

    await service.hydrateImage(
      exerciseId: 'custom_media',
      remotePath: '$authUid/custom_media',
      mimeType: 'image/png',
    );

    final exercise = await current();
    expect(exercise.imageUploadStatus, 'uploaded');
    expect(exercise.imageHasRemote, isTrue);
    expect(exercise.imagePath, isNotNull);
    expect(File(exercise.imagePath!).existsSync(), isTrue);
  });

  test(
    'descarga fallida deja uploaded sin archivo para ThumbFallback',
    () async {
      await seedCustom(status: 'none');
      gateway.downloadFails = true;

      await service.hydrateImage(
        exerciseId: 'custom_media',
        remotePath: '$authUid/custom_media',
        mimeType: 'image/jpeg',
      );

      final exercise = await current();
      expect(exercise.imageUploadStatus, 'uploaded');
      expect(exercise.imagePath, isNull);
      expect(exercise.imageHasRemote, isTrue);
    },
  );

  test('rechaza claves fuera de <auth.uid()>/<exerciseId>', () async {
    await seedCustom(status: 'none');
    await expectLater(
      service.hydrateImage(
        exerciseId: 'custom_media',
        remotePath: 'otro-usuario/custom_media',
      ),
      throwsA(isA<FormatException>()),
    );
    expect((await current()).imageUploadStatus, 'none');
  });

  test('el ciclo es idempotente cuando no queda operación', () async {
    await seedCustom(status: 'uploaded', hasRemote: true);
    final result = await service.processPending();
    expect(result.fullyComplete, isTrue);
    expect(gateway.uploads, isEmpty);
    expect(metadata, isEmpty);
  });

  CustomExerciseMediaService serviceWith(MediaGateway gateway) =>
      CustomExerciseMediaService(
        db: db,
        gateway: gateway,
        authUserIdProvider: () => authUid,
        documentsDir: () async => documents,
        enqueueMetadata: (table, payload) async {
          if (metadataFails) throw StateError('metadata');
          metadata.add({'table': table, ...payload});
        },
      );

  test(
    'race A→B con path distinto conserva pending para B y corrige después',
    () async {
      final jpeg = validJpegImageBytes();
      final png = validPngImageBytes();
      final first = await writeImage('primera', jpeg);
      final replacement = await writeImage('reemplazo', png);
      await seedCustom(status: 'pending_upload', imagePath: first);
      final racing = RacingGateway()
        ..duringUpload = () async {
          await (db.update(
            db.exercises,
          )..where((t) => t.id.equals('custom_media'))).write(
            ExercisesCompanion(
              imagePath: Value(replacement),
              imageMimeType: const Value('image/png'),
              imageUploadStatus: const Value('pending_upload'),
              updatedAt: Value(DateTime(2026, 11, 30, 11)),
            ),
          );
        };

      final result = await serviceWith(racing).processPending();

      expect(result.failed, 1);
      expect(result.uploaded, 0);
      expect(
        metadata,
        isEmpty,
        reason: 'no se encola metadata confirmada de A',
      );
      final after = await current();
      expect(after.imageUploadStatus, 'pending_upload');
      expect(after.imagePath, replacement);
      expect(after.imageMimeType, 'image/png');
      expect(racing.uploads, hasLength(1));

      // Siguiente ciclo: sube el contenido de B y confirma su metadata.
      final corrected = await serviceWith(racing).processPending();
      expect(corrected.uploaded, 1);
      expect((await current()).imageUploadStatus, 'uploaded');
      expect((await current()).imageHasRemote, isTrue);
      expect(metadata.single['image_mime_type'], 'image/png');
      expect(racing.objects['$authUid/custom_media'], png);
    },
  );

  test(
    'race A→B con el mismo path pero contenido distinto no confirma A',
    () async {
      final jpeg = validJpegImageBytes();
      final png = validPngImageBytes();
      final path = await writeImage('primera', jpeg);
      await seedCustom(status: 'pending_upload', imagePath: path);
      final racing = RacingGateway()
        ..duringUpload = () async {
          await File(path).writeAsBytes(png, flush: true);
          await (db.update(
            db.exercises,
          )..where((t) => t.id.equals('custom_media'))).write(
            const ExercisesCompanion(
              imageMimeType: Value('image/png'),
              imageHasRemote: Value(true),
            ),
          );
        };

      final result = await serviceWith(racing).processPending();

      expect(result.failed, 1);
      expect(metadata, isEmpty);
      final after = await current();
      expect(after.imageUploadStatus, 'pending_upload');
      expect(
        after.imageHasRemote,
        isTrue,
        reason: 'el bit de objeto remoto conocido se conserva',
      );
      expect(await File(path).readAsBytes(), png);
    },
  );

  test(
    'fallo de descarga es reintentable y la segunda pasada recupera bytes',
    () async {
      await seedCustom(status: 'none');
      gateway.objects['$authUid/custom_media'] = validPngImageBytes();
      gateway.downloadFails = true;

      await service.hydrateImage(
        exerciseId: 'custom_media',
        remotePath: '$authUid/custom_media',
        mimeType: 'image/png',
      );
      var after = await current();
      expect(after.imageUploadStatus, 'uploaded');
      expect(after.imagePath, isNull);
      expect(after.imageHasRemote, isTrue);

      // Reintento: ahora hay red y se escriben los bytes reales.
      gateway.downloadFails = false;
      await service.hydrateImage(
        exerciseId: 'custom_media',
        remotePath: '$authUid/custom_media',
        mimeType: 'image/png',
      );
      after = await current();
      expect(after.imagePath, isNotNull);
      expect(await File(after.imagePath!).readAsBytes(), validPngImageBytes());

      // Idempotencia: otra pasada no reescribe ni duplica archivos.
      final before = await File(after.imagePath!).readAsBytes();
      await service.hydrateImage(
        exerciseId: 'custom_media',
        remotePath: '$authUid/custom_media',
        mimeType: 'image/png',
      );
      expect(await File((await current()).imagePath!).readAsBytes(), before);
    },
  );
}
