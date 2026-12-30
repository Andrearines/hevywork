import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';

void main() {
  late AppDatabase db;
  late Directory tempDir;
  late List<({String operation, String table, String payload})> enqueued;
  late List<({String path, List<int> bytes})> uploaded;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    tempDir = await Directory.systemTemp.createTemp('hevywork_photos');
    enqueued = [];
    uploaded = [];
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  PhotoRepository buildRepo({
    PhotoUploader? uploader,
    PhotoDownloader? downloader,
  }) => PhotoRepository(
    db,
    enqueue: (operation, table, payload) async {
      enqueued.add((operation: operation, table: table, payload: payload));
    },
    uploader: uploader,
    downloader: downloader,
    documentsDir: () async => tempDir,
  );

  Future<void> seedUploaded(String id, {String path = ''}) async {
    final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
    await db
        .into(db.progressPhotos)
        .insert(
          ProgressPhotosCompanion.insert(
            id: id,
            localUserId: owner,
            date: DateTime(2026, 12, 1),
            view: 'front',
            path: path,
            storagePath: '$owner/$id.jpg',
            uploadStatus: const Value('uploaded'),
          ),
        );
  }

  group('addPhoto (RF-5/RF-7)', () {
    test(
      'guarda el JPEG local, la fila pendiente y encola la metadata',
      () async {
        final repo = buildRepo();

        final photo = await repo.addPhoto(
          date: DateTime(2026, 10, 18, 9, 30),
          view: 'front',
          bytes: Uint8List.fromList(const [1, 2, 3]),
        );

        expect(File(photo.path).readAsBytesSync(), const [1, 2, 3]);
        expect(photo.date, DateTime(2026, 10, 18));
        expect(photo.uploadStatus, 'pending');
        expect(photo.storagePath, endsWith('/${photo.id}.jpg'));

        final rows = await db.select(db.progressPhotos).get();
        expect(rows, hasLength(1));

        final mutation = enqueued.single;
        expect(mutation.operation, 'upsert');
        expect(mutation.table, 'progress_photos');
        final payload = jsonDecode(mutation.payload) as Map<String, dynamic>;
        expect(payload['id'], photo.id);
        expect(payload['view'], 'front');
        expect(payload['path'], photo.storagePath);
      },
    );

    test('rechaza vistas desconocidas y bytes vacíos', () async {
      final repo = buildRepo();

      expect(
        () => repo.addPhoto(
          date: DateTime(2026, 10, 18),
          view: 'top',
          bytes: Uint8List.fromList(const [1]),
        ),
        throwsArgumentError,
      );
      expect(
        () => repo.addPhoto(
          date: DateTime(2026, 10, 18),
          view: 'front',
          bytes: Uint8List(0),
        ),
        throwsArgumentError,
      );
    });
  });

  group('uploadPending (RF-7)', () {
    test(
      'sube las pendientes, marca el estado y reintenta las que fallan',
      () async {
        final repo = buildRepo(
          uploader: (path, bytes) async {
            if (bytes.first == 2) throw Exception('sin red');
            uploaded.add((path: path, bytes: bytes));
          },
        );
        final ok = await repo.addPhoto(
          date: DateTime(2026, 10, 17),
          view: 'front',
          bytes: Uint8List.fromList(const [1]),
        );
        final failed = await repo.addPhoto(
          date: DateTime(2026, 10, 18),
          view: 'side',
          bytes: Uint8List.fromList(const [2]),
        );

        await repo.uploadPending();

        // Sin sesión, la clave del objeto usa el id local.
        expect(uploaded.single.path, '${ok.localUserId}/${ok.id}.jpg');
        final statuses = {
          for (final row in await db.select(db.progressPhotos).get())
            row.id: row.uploadStatus,
        };
        expect(statuses[ok.id], 'uploaded');
        expect(statuses[failed.id], 'pending');

        // El siguiente ciclo reintenta la que falló.
        final retry = buildRepo(
          uploader: (path, bytes) async {
            uploaded.add((path: path, bytes: bytes));
          },
        );
        await retry.uploadPending();

        expect(uploaded, hasLength(2));
        final after = {
          for (final row in await db.select(db.progressPhotos).get())
            row.id: row.uploadStatus,
        };
        expect(after[failed.id], 'uploaded');
      },
    );
  });

  group('deletePhoto (RF-10)', () {
    test('borra el fichero, la fila y encola el delete', () async {
      final repo = buildRepo();
      final photo = await repo.addPhoto(
        date: DateTime(2026, 10, 18),
        view: 'back',
        bytes: Uint8List.fromList(const [9]),
      );

      await repo.deletePhoto(photo.id);

      expect(File(photo.path).existsSync(), isFalse);
      expect(await db.select(db.progressPhotos).get(), isEmpty);
      final mutation = enqueued.last;
      expect(mutation.operation, 'delete');
      final payload = jsonDecode(mutation.payload) as Map<String, dynamic>;
      expect(payload['id'], photo.id);
      expect(payload['path'], photo.storagePath);
    });
  });

  group('watchPhotos / watchDates / ensureLocal (RF-8/RF-9)', () {
    test('filtra por vista y devuelve los días en orden descendente', () async {
      final repo = buildRepo();
      await repo.addPhoto(
        date: DateTime(2026, 10, 1),
        view: 'front',
        bytes: Uint8List.fromList(const [1]),
      );
      await repo.addPhoto(
        date: DateTime(2026, 10, 1),
        view: 'side',
        bytes: Uint8List.fromList(const [2]),
      );
      await repo.addPhoto(
        date: DateTime(2026, 10, 15),
        view: 'back',
        bytes: Uint8List.fromList(const [3]),
      );

      final fronts = await repo.watchPhotos(view: 'front').first;
      expect(fronts, hasLength(1));
      expect(fronts.single.view, 'front');

      final dates = await repo.watchDates().first;
      expect(dates, [DateTime(2026, 10, 15), DateTime(2026, 10, 1)]);
    });

    test('ensureLocal devuelve la ruta local si el fichero existe', () async {
      final repo = buildRepo();
      final photo = await repo.addPhoto(
        date: DateTime(2026, 10, 18),
        view: 'front',
        bytes: Uint8List.fromList(const [4]),
      );

      expect(await repo.ensureLocal(photo), photo.path);
    });
  });

  group('US-004 — objeto ausente vs fallo real', () {
    test('hydrateRemotePhoto devuelve resolved con path y bytes', () async {
      await seedUploaded('p-resolved');
      final bytes = Uint8List.fromList(const [5, 6, 7]);
      final repo = buildRepo(downloader: (_) async => bytes);

      final result = await repo.hydrateRemotePhoto(
        id: 'p-resolved',
        remotePath: 'owner/p-resolved.jpg',
      );

      expect(result.status, PhotoHydrationStatus.resolved);
      expect(result.path, isNotNull);
      expect(File(result.path!).readAsBytesSync(), const [5, 6, 7]);
      final row = await (db.select(
        db.progressPhotos,
      )..where((t) => t.id.equals('p-resolved'))).getSingle();
      expect(row.path, result.path);
    });

    test(
      'hydrateRemotePhoto devuelve missing si el objeto no existe',
      () async {
        await seedUploaded('p-missing');
        final repo = buildRepo(
          downloader: (_) async => throw const PhotoObjectNotFoundException(),
        );

        final result = await repo.hydrateRemotePhoto(
          id: 'p-missing',
          remotePath: 'owner/p-missing.jpg',
        );

        expect(result.status, PhotoHydrationStatus.missing);
        expect(result.path, isNull);
        final row = await (db.select(
          db.progressPhotos,
        )..where((t) => t.id.equals('p-missing'))).getSingle();
        expect(row.path, isEmpty);
      },
    );

    test('hydrateRemotePhoto devuelve failed ante un error real', () async {
      await seedUploaded('p-failed');
      final repo = buildRepo(
        downloader: (_) async => throw StateError('Storage caído'),
      );

      final result = await repo.hydrateRemotePhoto(
        id: 'p-failed',
        remotePath: 'owner/p-failed.jpg',
      );

      expect(result.status, PhotoHydrationStatus.failed);
      expect(result.path, isNull);
    });

    test(
      'ensureLocal y ensureLocalPhoto devuelven null si no se resuelve',
      () async {
        await seedUploaded('p-ensure');
        final row = await (db.select(
          db.progressPhotos,
        )..where((t) => t.id.equals('p-ensure'))).getSingle();
        final missing = buildRepo(
          downloader: (_) async => throw const PhotoObjectNotFoundException(),
        );
        expect(await missing.ensureLocal(row), isNull);
        expect(await missing.ensureLocalPhoto(row), isNull);

        final failed = buildRepo(
          downloader: (_) async => throw StateError('sin red'),
        );
        expect(await failed.ensureLocal(row), isNull);
        expect(await failed.ensureLocalPhoto(row), isNull);

        final resolved = buildRepo(
          downloader: (_) async => Uint8List.fromList(const [8, 9]),
        );
        final path = await resolved.ensureLocal(row);
        expect(path, isNotNull);
        expect(File(path!).readAsBytesSync(), const [8, 9]);
        final photo = await resolved.ensureLocalPhoto(row);
        expect(photo?.path, path);
      },
    );

    test(
      'uploadPending elimina solo la fila huérfana si el objeto falta',
      () async {
        final healthyFile = File('${tempDir.path}/healthy.jpg');
        await healthyFile.writeAsBytes(const [1, 2, 3], flush: true);
        await seedUploaded('p-orphan');
        await seedUploaded('p-healthy', path: healthyFile.path);
        final repo = buildRepo(
          downloader: (_) async => throw const PhotoObjectNotFoundException(),
        );

        final result = await repo.uploadPending();

        final rows = await db.select(db.progressPhotos).get();
        expect(rows.map((row) => row.id), ['p-healthy']);
        expect(result.failed, 0);
        expect(result.pendingRemaining, 0);
        expect(result.fullyComplete, isTrue);
        expect(enqueued, isEmpty);
      },
    );

    test('uploadPending protege la fila con mutación sin confirmar', () async {
      await seedUploaded('p-protected');
      await db
          .into(db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: 'q-photo-protected',
              operation: 'upsert',
              targetTable: 'progress_photos',
              payload: jsonEncode({'id': 'p-protected'}),
              nextAttemptAt: DateTime(2026, 12, 1),
            ),
          );
      final repo = buildRepo(
        downloader: (_) async => throw const PhotoObjectNotFoundException(),
      );

      final result = await repo.uploadPending();

      final rows = await db.select(db.progressPhotos).get();
      expect(rows.map((row) => row.id), ['p-protected']);
      expect(result.failed, 0);
      expect(enqueued, isEmpty);
    });

    test(
      'uploadPending conserva fila con path vacío ante fallo real',
      () async {
        await seedUploaded('p-real-fail');
        final repo = buildRepo(
          downloader: (_) async => throw StateError('sin permisos'),
        );

        final result = await repo.uploadPending();

        final row = await db.select(db.progressPhotos).getSingle();
        expect(row.id, 'p-real-fail');
        expect(row.uploadStatus, 'uploaded');
        expect(row.path, isEmpty);
        expect(result.failed, greaterThan(0));
        expect(result.pendingRemaining, greaterThan(0));
        expect(result.fullyComplete, isFalse);
      },
    );
  });
}
