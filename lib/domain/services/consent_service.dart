import 'package:hevywork/data/repositories/consent_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRecord;

/// Enum de IDs de consentimiento (C-01..C-10).
/// Mapea 1:1 con la tabla `user_consents` y los textos legales en `docs/legal/consentimientos.md`.
enum ConsentId {
  terms('C-01'),
  privacy('C-02'),
  healthData('C-03'),
  notifications('C-04'),
  restNotifications('C-05'),
  restSound('C-06'),
  restVibration('C-07'),
  analytics('C-08'),
  cloudSync('C-09'),
  progressPhotos('C-10');

  const ConsentId(this.key);

  final String key;

  static ConsentId? fromKey(String key) {
    return ConsentId.values.firstWhere(
      (c) => c.key == key,
      orElse: () => throw ArgumentError('Invalid consent key: $key'),
    );
  }
}

/// Servicio de dominio para gestión de consentimientos.
/// Expone API síncrona/asíncrona para gates, escritura y observación reactiva.
class ConsentService {
  ConsentService(this._repository, {required this.localUserId});

  final ConsentRepository _repository;
  final String localUserId;

  /// Test-only access to the repository.
  ConsentRepository get repository => _repository;

  /// Verifica si un consentimiento está concedido (lectura inmediata desde cache local).
  Future<bool> has(ConsentId id) => _repository.isGranted(id.key);

  /// Concede un consentimiento con su versión de texto legal.
  /// Escribe en Drift y encola mutación en outbox para sync a Supabase.
  Future<void> grant(ConsentId id, String version) =>
      _repository.grant(
        localUserId: localUserId,
        consentKey: id.key,
        version: version,
      );

  /// Revoca un consentimiento (pone granted=0 y rellena revoked_at).
  Future<void> revoke(ConsentId id) =>
      _repository.revoke(localUserId: localUserId, consentKey: id.key);

  /// Stream reactivo de cambios en un consentimiento específico.
  /// Emite `true`/`false` cada vez que cambia el estado concedido.
  Stream<bool> watch(ConsentId id) {
    return _repository.watchConsents(localUserId).map(
          (records) => records
              .where((r) => r.consentKey == id.key)
              .map((r) => r.granted)
              .firstOrNull ??
              false,
        );
  }

  /// Stream reactivo de todos los consentimientos del usuario.
  Stream<List<UserConsentRecord>> watchAll() =>
      _repository.watchConsents(localUserId);

  /// Invalida el cache local (útil tras sync completa).
  void invalidateCache() => _repository.invalidateCache();
}