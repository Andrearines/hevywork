import 'dart:convert';

import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository, UserConsentRecord;
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Serializa consentimientos locales para el payload remoto (Supabase user_consents).
/// Convierte formato Drift (snake_case, timestamps en ms) a contrato Supabase.
Map<String, dynamic> consentToRemotePayload(UserConsentRecord record) {
  return {
    'consent_id': record.consentKey,
    'granted': record.granted,
    'granted_at': record.grantedAt?.toUtc().toIso8601String(),
    'revoked_at': record.revokedAt?.toUtc().toIso8601String(),
    'version': record.version,
  };
}

/// Lee todos los consentimientos del usuario local y los prepara para sync.
Future<List<Map<String, dynamic>>> getConsentsForRemoteSync(
  AppDatabase db,
  String localUserId,
) async {
  final repo = UserConsentRepository(db);
  final records = await repo.getConsentsForSync(localUserId);
  return records.map((r) => consentToRemotePayload(UserConsentRecord(
        id: 0,
        localUserId: localUserId,
        consentKey: r['consent_id'] as String,
        granted: r['granted'] as bool,
        grantedAt: r['granted_at'] != null
            ? DateTime.parse(r['granted_at'] as String)
            : null,
        revokedAt: r['revoked_at'] != null
            ? DateTime.parse(r['revoked_at'] as String)
            : null,
        version: r['version'] as String,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ))).toList();
}

/// Inicializa el repositorio de consentimientos con el outbox del SyncEngine.
/// Se llama desde main.dart al crear el UserConsentRepository.
UserConsentRepository createConsentRepositoryWithSync(
  AppDatabase db,
  SyncEngine syncEngine,
) {
  return UserConsentRepository(
    db,
    enqueue: (op, table, json) async {
      final payload = jsonDecode(json) as Map<String, dynamic>;
      await syncEngine.enqueueLocalMutation(op, table, payload);
    },
  );
}

/// Procesa un item de la cola de sync para user_consents.
/// Upsert en Supabase `user_consents` con RLS (user_id = auth.uid()).
/// Se inyecta como [SyncPusher] en SyncEngine para tests.
Future<void> pushUserConsentToSupabase(
  SupabaseClient client,
  String userId,
  Map<String, dynamic> payload,
) async {
  await client.from('user_consents').upsert(
        {
          'user_id': userId,
          'consent_id': payload['consent_id'] as String,
          'granted': payload['granted'] as bool,
          'granted_at': payload['granted_at'],
          'revoked_at': payload['revoked_at'],
          'version': payload['version'] as String,
        },
        onConflict: 'user_id,consent_id',
      );
}

/// Convierte un item de sync_queue a payload remoto para user_consents.
/// Maneja tanto operaciones 'upsert' (grant/revoke) como 'delete'.
Map<String, dynamic> buildRemoteConsentRow({
  required String operation,
  required Map<String, dynamic> payloadJson,
  required String userId,
}) {
  final payload = payloadJson;

  if (operation == 'delete') {
    return {
      'user_id': userId,
      'consent_id': payload['consent_id'] as String,
    };
  }

  return {
    'user_id': userId,
    'consent_id': payload['consent_id'] as String,
    'granted': payload['granted'] as bool,
    'granted_at': payload['granted_at'],
    'revoked_at': payload['revoked_at'],
    'version': payload['version'] as String,
  };
}