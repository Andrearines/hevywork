import 'package:hevywork/data/repositories/consent_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository, UserConsentRecord;

/// Implementación del repositorio de consentimientos que delega en [UserConsentRepository].
/// Añade la interfaz [ConsentRepository] para inyección de dependencias y tests.
class ConsentRepositoryImpl implements ConsentRepository {
  ConsentRepositoryImpl(this._repository);

  final UserConsentRepository _repository;

  @override
  Stream<List<UserConsentRecord>> watchConsents(String localUserId) =>
      _repository.watchConsents(localUserId);

  @override
  Future<void> grant({
    required String localUserId,
    required String consentKey,
    required String version,
  }) =>
      _repository.grant(
        localUserId: localUserId,
        consentKey: consentKey,
        version: version,
      );

  @override
  Future<void> revoke({
    required String localUserId,
    required String consentKey,
  }) =>
      _repository.revoke(
        localUserId: localUserId,
        consentKey: consentKey,
      );

  @override
  Future<bool> isGranted(String consentKey) =>
      _repository.isGranted(consentKey);

  @override
  Future<List<Map<String, dynamic>>> getConsentsForSync(String localUserId) =>
      _repository.getConsentsForSync(localUserId);

  @override
  void invalidateCache() => _repository.invalidateCache();
}