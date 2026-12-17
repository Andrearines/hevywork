import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRecord;

/// Interfaz del repositorio de consentimientos.
/// Permite inyectar implementaciones (local, fake para tests, etc.).
abstract class ConsentRepository {
  /// Stream reactivo de todos los consentimientos del usuario local.
  Stream<List<UserConsentRecord>> watchConsents(String localUserId);

  /// Concede un consentimiento (upsert por clave única + encolado en outbox).
  Future<void> grant({
    required String localUserId,
    required String consentKey,
    required String version,
  });

  /// Revoca un consentimiento (granted=0 + revoked_at).
  Future<void> revoke({
    required String localUserId,
    required String consentKey,
  });

  /// Verifica si un consentimiento está concedido (con cache local).
  Future<bool> isGranted(String consentKey);

  /// Obtiene todos los consentimientos serializados para sync.
  Future<List<Map<String, dynamic>>> getConsentsForSync(String localUserId);

  /// Invalida el cache local.
  void invalidateCache();
}