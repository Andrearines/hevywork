import 'dart:convert';

import 'package:drift/drift.dart';

import '../local/database.dart';
import 'workout_repository.dart' show MutationEnqueuer;

/// Repositorio local de consentimientos de usuario (spec 023, T-LEGAL-01).
/// Gestiona la tabla `user_consents` y encola cambios para sincronización.
class UserConsentRepository {
  UserConsentRepository(this._db, {this.enqueue});

  final AppDatabase _db;
  final MutationEnqueuer? enqueue;

  /// Cache local síncrono para `isGranted` (evita roundtrip a BD).
  final Map<String, bool> _grantedCache = {};

  /// Stream reactivo de todos los consentimientos del usuario local.
  Stream<List<UserConsentRecord>> watchConsents(String localUserId) {
    return (_db.select(_db.userConsents)..where((t) => t.localUserId.equals(localUserId)))
        .watch()
        .map((rows) => rows.map(_toDomain).toList());
  }

  /// Concede un consentimiento (upsert por clave única (local_user_id, consent_key)).
  Future<void> grant({
    required String localUserId,
    required String consentKey,
    required String version,
  }) async {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch ~/ 1000;

    // Usar transacción drift para que el stream .watch() reaccione al cambio.
    // Primero intentamos actualizar; si no existe, insertamos.
    await _db.transaction(() async {
      final existing = await (_db.select(_db.userConsents)..where(
            (t) =>
                t.localUserId.equals(localUserId) &
                t.consentKey.equals(consentKey),
          ))
          .getSingleOrNull();

      if (existing != null) {
        await (_db.update(_db.userConsents)..where(
              (t) =>
                  t.localUserId.equals(localUserId) &
                  t.consentKey.equals(consentKey),
            ))
            .write(
              UserConsentsCompanion(
                granted: const Value(1),
                grantedAt: Value(nowMs),
                revokedAt: const Value.absent(),
                version: Value(version),
                updatedAt: Value(now),
              ),
            );
      } else {
        await _db.into(_db.userConsents).insert(
              UserConsentsCompanion.insert(
                localUserId: localUserId,
                consentKey: consentKey,
                granted: Value(1),
                grantedAt: Value(nowMs),
                version: version,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }
    });

    _grantedCache[consentKey] = true;

    await _enqueue('upsert', {
      'consent_id': consentKey,
      'granted': true,
      'granted_at': nowMs,
      'revoked_at': null,
      'version': version,
    });
  }

  /// Revoca un consentimiento (pone granted=0 y rellena revoked_at).
  /// Usa la versión vigente del registro para mantener auditoría en sync.
  Future<void> revoke({
    required String localUserId,
    required String consentKey,
  }) async {
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch ~/ 1000;

    // Leer versión actual antes de revocar para mantenerla en el payload de sync.
    String currentVersion = '';
    final existing = await (_db.select(_db.userConsents)..where(
          (t) =>
              t.localUserId.equals(localUserId) &
              t.consentKey.equals(consentKey),
        ))
        .getSingleOrNull();
    if (existing != null) {
      currentVersion = existing.version;
    }

    await (_db.update(_db.userConsents)..where(
          (t) =>
              t.localUserId.equals(localUserId) &
              t.consentKey.equals(consentKey),
        ))
        .write(
          UserConsentsCompanion(
            granted: const Value(0),
            revokedAt: Value(nowMs),
            updatedAt: Value(now),
          ),
        );

    _grantedCache[consentKey] = false;

    await _enqueue('upsert', {
      'consent_id': consentKey,
      'granted': false,
      'granted_at': null,
      'revoked_at': nowMs,
      'version': currentVersion,
    });
  }

  /// Comprueba si un consentimiento está concedido (cache local).
  /// Si no está en cache, hace una lectura asíncrona y lo guarda.
  Future<bool> isGranted(String consentKey) async {
    if (_grantedCache.containsKey(consentKey)) {
      return _grantedCache[consentKey]!;
    }
    // Fallback asíncrono (solo primera vez): lee de la BD.
    // En producción se debe precalentar el cache con watchConsents().
    final row = _db
        .select(_db.userConsents)
        ..where(
          (t) => t.consentKey.equals(consentKey) & t.granted.equals(1),
        )
        ..limit(1);
    final result = await row.getSingleOrNull();
    final granted = result != null;
    _grantedCache[consentKey] = granted;
    return granted;
  }

  /// Invalida el cache local (útil tras sync o migración).
  void invalidateCache() => _grantedCache.clear();

  /// Obtiene todos los consentimientos para serializar en la cola de sync.
  Future<List<Map<String, dynamic>>> getConsentsForSync(
    String localUserId,
  ) async {
    final rows = await (_db.select(_db.userConsents)..where(
          (t) => t.localUserId.equals(localUserId),
        ))
        .get();

    return rows
        .map(
          (r) => {
            'consent_id': r.consentKey,
            'granted': r.granted == 1,
            'granted_at': r.grantedAt,
            'revoked_at': r.revokedAt,
            'version': r.version,
          },
        )
        .toList();
  }

  /// Marca consentimientos como sincronizados (limpia cola local si aplica).
  Future<void> markSynced(String localUserId, List<String> consentKeys) async {
    // En este diseño, la tabla user_consents no tiene columna `synced`.
    // El sync se gestiona vía sync_queue. Aquí no hay acción necesaria.
  }

  UserConsentRecord _toDomain(UserConsent row) => UserConsentRecord(
        id: row.id,
        localUserId: row.localUserId,
        consentKey: row.consentKey,
        granted: row.granted == 1,
        grantedAt: row.grantedAt != null
            ? DateTime.fromMillisecondsSinceEpoch(row.grantedAt! * 1000)
            : null,
        revokedAt: row.revokedAt != null
            ? DateTime.fromMillisecondsSinceEpoch(row.revokedAt! * 1000)
            : null,
        version: row.version,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  Future<void> _enqueue(String operation, Map<String, dynamic> payload) async {
    await enqueue?.call(operation, 'user_consents', jsonEncode(payload));
  }
}

/// Modelo de dominio para consentimiento de usuario.
class UserConsentRecord {
  const UserConsentRecord({
    required this.id,
    required this.localUserId,
    required this.consentKey,
    required this.granted,
    this.grantedAt,
    this.revokedAt,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String localUserId;
  final String consentKey;
  final bool granted;
  final DateTime? grantedAt;
  final DateTime? revokedAt;
  final String version;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'local_user_id': localUserId,
        'consent_key': consentKey,
        'granted': granted,
        'granted_at': grantedAt?.millisecondsSinceEpoch,
        'revoked_at': revokedAt?.millisecondsSinceEpoch,
        'version': version,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}