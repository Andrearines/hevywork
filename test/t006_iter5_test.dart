import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'custom_image_fixtures.dart';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/photo_repository.dart'
    show PhotoCycleResult;
import 'package:hevywork/data/sync/media_service.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_hydration.dart';
import 'package:hevywork/data/sync/sync_records.dart';
import 'package:hevywork/data/sync/sync_state.dart';

const String userA = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
final DateTime fixedNow = DateTime(2026, 12, 1, 10);

Uint8List jpegSkeleton() =>
    Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xe0, 0xff, 0xd9]);

Uint8List pngWithoutIdat() => Uint8List.fromList([
  ...validPngImageBytes().take(33),
  ...validPngImageBytes().skip(validPngImageBytes().length - 12),
]);

Uint8List pngWithBadCrc() {
  final bytes = validPngImageBytes();
  bytes[29] ^= 0x01;
  return bytes;
}

Uint8List webpWithoutPayload() => Uint8List.fromList(const [
  0x52,
  0x49,
  0x46,
  0x46,
  0x04,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
  0x56,
  0x50,
  0x38,
  0x20,
]);

Uint8List arbitraryBytes() => Uint8List.fromList(const [1, 2, 3, 4, 5, 6]);

Map<String, Uint8List> invalidCases() => <String, Uint8List>{
  'JPEG 6B SOI/EOI': jpegSkeleton(),
  'PNG sin IDAT': pngWithoutIdat(),
  'PNG con CRC inválido': pngWithBadCrc(),
  'WebP sin payload': webpWithoutPayload(),
  'bytes arbitrarios': arbitraryBytes(),
};

Future<Directory> tempDocuments() =>
    Directory.systemTemp.createTemp('t006-iter5-');

Future<String> writeBytes(
  Directory documents,
  String name,
  Uint8List bytes,
) async {
  final file = File('${documents.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<void> seedUploadedCustom(
  AppDatabase db, {
  required String imagePath,
}) async {
  final owner = (await db.select(db.localProfiles).getSingle()).localUserId;
  await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
    LocalProfilesCompanion(adoptionAuthUserId: Value(userA)),
  );
  await db
      .into(db.exercises)
      .insert(
        ExercisesCompanion.insert(
          id: 'custom_bytes',
          name: 'Curl propio',
          bodyPart: 'upper arms',
          equipment: 'dumbbell',
          target: 'biceps',
          muscleGroup: 'biceps',
          imagePath: Value(imagePath),
          createdAt: Value(fixedNow),
          origin: const Value('custom'),
          localUserId: Value(owner),
          imageStoragePath: const Value('$userA/custom_bytes'),
          imageMimeType: const Value('image/jpeg'),
          imageUploadStatus: const Value('uploaded'),
          imageHasRemote: const Value(true),
          updatedAt: Value(fixedNow),
        ),
      );
}

Map<String, dynamic> remoteCustom({DateTime? revision}) => <String, dynamic>{
  'id': 'custom_bytes',
  'name': 'Curl propio',
  'body_part': 'upper arms',
  'equipment': 'dumbbell',
  'target': 'biceps',
  'muscle_group': 'biceps',
  'secondary_muscles': <String>[],
  'rest_seconds': 90,
  'image_path': '$userA/custom_bytes',
  'image_mime_type': 'image/jpeg',
  'updated_at': (revision ?? fixedNow.add(const Duration(hours: 1)))
      .toUtc()
      .toIso8601String(),
};

class CycleRemote {
  final Map<String, List<Map<String, dynamic>>> rows = {};
  final List<Map<String, dynamic>> pushes = [];

  Future<void> push(String table, String op, Map<String, dynamic> row) async {
    pushes.add(<String, dynamic>{'table': table, 'op': op, ...row});
    final list = rows.putIfAbsent(table, () => <Map<String, dynamic>>[]);
    if (op == 'delete') {
      list.removeWhere((r) => r['id'] == row['id']);
      return;
    }
    list.removeWhere(
      (r) => r['user_id'] == row['user_id'] && r['id'] == row['id'],
    );
    list.add(Map<String, dynamic>.from(row));
  }

  Future<List<Map<String, dynamic>>> fetch(
    String table,
    int offset,
    int limit,
  ) async {
    final visible = (rows[table] ?? const <Map<String, dynamic>>[])
        .where((r) => r['user_id'] == userA || r['id'] == userA)
        .toList();
    return visible.skip(offset).take(limit).toList();
  }

  void seed(String table, Map<String, dynamic> row) {
    rows.putIfAbsent(table, () => <Map<String, dynamic>>[]).add(
      <String, dynamic>{...row, 'user_id': row['user_id'] ?? userA},
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bloqueante: refresh usa el validador real completo (T004/D131)', () {
    for (final entry in invalidCases().entries) {
      test('refresh: ${entry.key} cuenta como media pendiente', () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await tempDocuments();
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final path = await writeBytes(documents, 'broken.img', entry.value);
        await seedUploadedCustom(db, imagePath: path);

        final notifier = SyncStatusNotifier()..hasSession = true;
        addTearDown(notifier.dispose);
        await notifier.refresh(db);

        expect(
          notifier.value.mediaPendingCount,
          greaterThan(0),
          reason: entry.key,
        );
        expect(
          notifier.value.status,
          isNot(SyncStatus.upToDate),
          reason: entry.key,
        );
      });
    }

    test('refresh: JPEG real pasa el validador completo', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final documents = await tempDocuments();
      addTearDown(() {
        if (documents.existsSync()) documents.deleteSync(recursive: true);
      });
      final path = await writeBytes(
        documents,
        'valid.jpg',
        validJpegImageBytes(),
      );
      await seedUploadedCustom(db, imagePath: path);

      final notifier = SyncStatusNotifier()..hasSession = true;
      addTearDown(notifier.dispose);
      await notifier.refresh(db);

      expect(notifier.value.mediaPendingCount, 0);
    });

    test(
      'refresh: ruta nula, ausente o ilegible cuenta como pendiente',
      () async {
        for (final kind in <String>['null', 'missing', 'directory']) {
          final db = AppDatabase(NativeDatabase.memory());
          addTearDown(db.close);
          final documents = await tempDocuments();
          addTearDown(() {
            if (documents.existsSync()) documents.deleteSync(recursive: true);
          });
          final path = switch (kind) {
            'null' => null,
            'missing' => '${documents.path}/no-existe.jpg',
            _ => documents.path,
          };
          if (path == null) {
            await seedUploadedCustom(db, imagePath: '');
          } else {
            await seedUploadedCustom(db, imagePath: path);
          }

          final notifier = SyncStatusNotifier()..hasSession = true;
          addTearDown(notifier.dispose);
          await notifier.refresh(db);

          expect(
            notifier.value.mediaPendingCount,
            greaterThan(0),
            reason: kind,
          );
        }
      },
    );
  });

  group('Bloqueante: sink usa el validador real completo', () {
    for (final entry in invalidCases().entries) {
      test('sink: ${entry.key} invalida la hidratación', () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await tempDocuments();
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final path = await writeBytes(documents, 'broken.img', entry.value);
        await seedUploadedCustom(db, imagePath: '');

        final sink = DefaultHydrationSink(
          db: db,
          imageHydrator: (exerciseId, remotePath, mimeType) async {
            await (db.update(db.exercises)
                  ..where((t) => t.id.equals(exerciseId)))
                .write(ExercisesCompanion(imagePath: Value(path)));
            return ImageHydrationResult.resolved;
          },
        );

        await expectLater(
          sink.call('custom_exercises', [remoteCustom()], {'custom_bytes'}),
          throwsA(isA<CustomImageHydrationException>()),
          reason: entry.key,
        );
      });
    }

    test('sink: JPEG real completa la hidratación', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final documents = await tempDocuments();
      addTearDown(() {
        if (documents.existsSync()) documents.deleteSync(recursive: true);
      });
      final path = await writeBytes(
        documents,
        'valid.jpg',
        validJpegImageBytes(),
      );
      await seedUploadedCustom(db, imagePath: '');

      final sink = DefaultHydrationSink(
        db: db,
        imageHydrator: (exerciseId, remotePath, mimeType) async {
          await (db.update(db.exercises)..where((t) => t.id.equals(exerciseId)))
              .write(ExercisesCompanion(imagePath: Value(path)));
          return ImageHydrationResult.resolved;
        },
      );

      await expectLater(
        sink.call('custom_exercises', [remoteCustom()], {'custom_bytes'}),
        completes,
      );
    });
  });

  group('Bloqueante: el ciclo no fija fecha con bytes no decodificables', () {
    test('firma válida pero imagen corrupta: sin fecha/atención; reintento converge', () async {
      for (final entry in <String, Uint8List>{
        'JPEG 6B SOI/EOI': jpegSkeleton(),
        'PNG sin IDAT': pngWithoutIdat(),
        'PNG con CRC inválido': pngWithBadCrc(),
      }.entries) {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await tempDocuments();
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        await seedUploadedCustom(db, imagePath: '');
        final remote = CycleRemote()..seed('custom_exercises', remoteCustom());
        Uint8List currentBytes = entry.value;

        final sink = DefaultHydrationSink(
          db: db,
          imageHydrator: (exerciseId, remotePath, mimeType) async {
            final path = await writeBytes(
              documents,
              '$exerciseId.img',
              currentBytes,
            );
            await (db.update(db.exercises)
                  ..where((t) => t.id.equals(exerciseId)))
                .write(ExercisesCompanion(imagePath: Value(path)));
            return ImageHydrationResult.resolved;
          },
        );
        final engine = SyncEngine(
          db,
          null,
          pusher: remote.push,
          userIdProvider: () => userA,
          pageFetcher: remote.fetch,
          hydrationSink: sink.call,
          absenceReconciler: sink.reconcileAbsences,
          claimInvoker: (localUserId) async {},
          mediaRunner: () async => MediaCycleResult.clean,
          photoRunner: () async => PhotoCycleResult.clean,
          pullTables: syncEntityOrder,
          status: SyncStatusNotifier(),
          clock: () => fixedNow,
        );

        await engine.runCycle();
        var profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, isNull, reason: entry.key);
        expect(profile.syncNeedsAttention, isTrue, reason: entry.key);
        expect(
          engine.status.value.mediaPendingCount,
          greaterThan(0),
          reason: entry.key,
        );

        currentBytes = validJpegImageBytes();
        await engine.runCycle();
        profile = await db.select(db.localProfiles).getSingle();
        expect(profile.lastSuccessfulSyncAt, fixedNow, reason: entry.key);
        expect(profile.syncNeedsAttention, isFalse, reason: entry.key);
        expect(engine.status.value.mediaPendingCount, 0, reason: entry.key);
        expect(await db.select(db.exercises).get(), hasLength(1));
        expect(remote.pushes, isEmpty, reason: entry.key);
      }
    });
  });

  group('Menor: refresh asíncrono y sin trabajo duplicado', () {
    test('dos refresh concurrentes comparten un único cálculo', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final documents = await tempDocuments();
      addTearDown(() {
        if (documents.existsSync()) documents.deleteSync(recursive: true);
      });
      final path = await writeBytes(
        documents,
        'valid.jpg',
        validJpegImageBytes(),
      );
      await seedUploadedCustom(db, imagePath: path);

      final notifier = SyncStatusNotifier()..hasSession = true;
      addTearDown(notifier.dispose);
      var emissions = 0;
      void listener() {
        emissions++;
      }

      notifier.addListener(listener);
      addTearDown(() => notifier.removeListener(listener));

      await Future.wait<void>([notifier.refresh(db), notifier.refresh(db)]);

      expect(emissions, 1);
      expect(notifier.value.mediaPendingCount, 0);
    });

    test(
      'refresh espera el validador async y comparte la validación en vuelo',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final documents = await tempDocuments();
        addTearDown(() {
          if (documents.existsSync()) documents.deleteSync(recursive: true);
        });
        final path = await writeBytes(
          documents,
          'valid.jpg',
          validJpegImageBytes(),
        );
        await seedUploadedCustom(db, imagePath: path);

        final started = Completer<void>();
        final gate = Completer<void>();
        var validations = 0;
        final notifier = SyncStatusNotifier(
          imageBytesValidator: (bytes) async {
            validations++;
            if (!started.isCompleted) started.complete();
            await gate.future;
            return (bytes: bytes, extension: 'jpg', mimeType: 'image/jpeg');
          },
        )..hasSession = true;
        addTearDown(notifier.dispose);

        var firstCompleted = false;
        final first = notifier.refresh(db);
        final second = notifier.refresh(db);
        first.then((_) => firstCompleted = true);
        await started.future;
        await Future<void>.delayed(Duration.zero);

        expect(validations, 1);
        expect(firstCompleted, isFalse);

        gate.complete();
        await Future.wait<void>([first, second]);
        expect(firstCompleted, isTrue);
        expect(validations, 1);

        await notifier.refresh(db);
        expect(validations, 2);
      },
    );

    test('refresh trata un error async del validador como pendiente', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final documents = await tempDocuments();
      addTearDown(() {
        if (documents.existsSync()) documents.deleteSync(recursive: true);
      });
      final path = await writeBytes(
        documents,
        'valid.jpg',
        validJpegImageBytes(),
      );
      await seedUploadedCustom(db, imagePath: path);

      final notifier = SyncStatusNotifier(
        imageBytesValidator: (_) async {
          throw StateError('validación asíncrona fallida');
        },
      )..hasSession = true;
      addTearDown(notifier.dispose);

      await notifier.refresh(db);

      expect(notifier.value.mediaPendingCount, greaterThan(0));
      expect(notifier.value.status, isNot(SyncStatus.upToDate));
    });
  });
}
