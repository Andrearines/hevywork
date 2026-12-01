import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/sync_payload.dart';

void main() {
  group('T-006 contrato de payload remoto', () {
    test(
      'custom_exercises tiene whitelist y deriva image_path del Auth UID',
      () {
        final row = buildRemoteRow(
          table: 'custom_exercises',
          payloadJson: jsonEncode({
            'id': 'custom_abc',
            'name': 'Curl predicador',
            'body_part': 'upper arms',
            'equipment': 'dumbbell',
            'target': 'biceps',
            'muscle_group': 'biceps',
            'secondary_muscles': ['brachialis'],
            'rest_seconds': 90,
            'image_mime_type': 'image/jpeg',
            'client_updated_at': '2026-11-30T10:00:00.000',
            'origin': 'custom',
            'local_user_id': 'local-uuid',
            'image_path': '/data/user/0/app/photo.jpg',
            'image_upload_status': 'pending_upload',
            'image_has_remote': true,
            'image_storage_path': 'local-uuid/custom_abc',
          }),
          userId: '11111111-1111-1111-1111-111111111111',
        );

        expect(row['id'], 'custom_abc');
        expect(row['user_id'], '11111111-1111-1111-1111-111111111111');
        expect(
          row['image_path'],
          '11111111-1111-1111-1111-111111111111/custom_abc',
        );
        expect(row['secondary_muscles'], ['brachialis']);
        expect(row.containsKey('origin'), isFalse);
        expect(row.containsKey('local_user_id'), isFalse);
        expect(row.containsKey('image_upload_status'), isFalse);
        expect(row.containsKey('image_has_remote'), isFalse);
        expect(row.containsKey('image_storage_path'), isFalse);
        expect(row.containsKey('created_at'), isFalse);
        expect(row.containsKey('updated_at'), isFalse);
      },
    );

    test(
      'exercise_preferences conserva nulos de restauración y array jsonb',
      () {
        final row = buildRemoteRow(
          table: 'exercise_preferences',
          payloadJson: jsonEncode({
            'id': 'pref-1',
            'exercise_id': '0001',
            'rest_seconds': 120,
            'target': null,
            'muscle_group': null,
            'secondary_muscles': null,
            'client_updated_at': '2026-11-30T10:00:00.000',
          }),
          userId: 'auth-uid',
        );

        expect(row['user_id'], 'auth-uid');
        expect(row['rest_seconds'], 120);
        expect(row.containsKey('target'), isTrue);
        expect(row['target'], isNull);
        expect(row.containsKey('muscle_group'), isTrue);
        expect(row['muscle_group'], isNull);
        expect(row.containsKey('secondary_muscles'), isTrue);
        expect(row['secondary_muscles'], isNull);
        expect(row.containsKey('local_user_id'), isFalse);
      },
    );

    test(
      'workout_exercises replica los dos timers con nulos de transición',
      () {
        final running = buildRemoteRow(
          table: 'workout_exercises',
          payloadJson: jsonEncode({
            'id': 'we1',
            'workout_id': 'w1',
            'exercise_id': '0001',
            'order_index': 0,
            'rest_ends_at': '2026-11-30T10:01:30.000',
            'rest_paused_seconds': null,
          }),
          userId: 'auth-uid',
        );
        expect(running['rest_ends_at'], '2026-11-30T10:01:30.000');
        expect(running.containsKey('rest_paused_seconds'), isTrue);
        expect(running['rest_paused_seconds'], isNull);

        final paused = buildRemoteRow(
          table: 'workout_exercises',
          payloadJson: jsonEncode({
            'id': 'we1',
            'rest_ends_at': null,
            'rest_paused_seconds': 45,
          }),
          userId: 'auth-uid',
        );
        expect(paused['rest_ends_at'], isNull);
        expect(paused['rest_paused_seconds'], 45);
      },
    );

    test('workout_sets.rest_seconds sigue separado del countdown', () {
      final row = buildRemoteRow(
        table: 'workout_sets',
        payloadJson: jsonEncode({'id': 's1', 'rest_seconds': 150}),
        userId: 'auth-uid',
      );
      expect(row['rest_seconds'], 150);
      expect(row.containsKey('rest_ends_at'), isFalse);
    });
  });

  group('T-006 drift 20→21', () {
    test(
      'una base nueva abre en user_version 21 con los metadatos de sync',
      () async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final version = await db
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), 21);
        final columns = await db
            .customSelect("PRAGMA table_info('local_profiles')")
            .get();
        final names = columns.map((r) => r.read<String>('name')).toSet();
        expect(names.contains('last_successful_sync_at'), isTrue);
        expect(names.contains('sync_needs_attention'), isTrue);
      },
    );
  });
}
