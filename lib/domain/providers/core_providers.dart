import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';

/// Provider de la base de datos local Drift (AppDatabase).
/// Se sobrescribe en main.dart con la instancia global `localDb`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'appDatabaseProvider must be overridden in main.dart with the global localDb instance',
  );
});

/// Provider del motor de sincronización (SyncEngine).
/// Se sobrescribe en main.dart con la instancia global `syncEngine`.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  throw UnimplementedError(
    'syncEngineProvider must be overridden in main.dart with the global syncEngine instance',
  );
});

/// Provider del repositorio de perfil.
/// Se sobrescribe en main.dart con la instancia global `profileRepository`.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  throw UnimplementedError(
    'profileRepositoryProvider must be overridden in main.dart with the global profileRepository instance',
  );
});

/// Provider reactivo del `localUserId` del perfil local (UUID v4 generado al crear el perfil).
/// Se usa como clave foránea en todas las tablas locales (user_consents, workouts, etc.).
final localUserIdProvider = StreamProvider.autoDispose<String>((ref) {
  final profileRepository = ref.watch(profileRepositoryProvider);
  return profileRepository.watchProfile().map((p) => p.localUserId);
});

/// Provider síncrono del `localUserId` actual (para uso en servicios no-UI).
/// Lee el valor actual sin suscribirse al stream.
final currentLocalUserIdProvider = Provider<String>((ref) {
  // En producción, este provider se usa solo tras onboarding/login cuando
  // el perfil ya existe. El valor se lee del stream via `ref.read` puntual.
  ref.read(profileRepositoryProvider);
  // Nota: current() es Future, pero aquí necesitamos sincrónico.
  // El patrón real es: `final localUserId = await ref.read(profileRepositoryProvider).current();`
  // Este provider existe para tipado; el uso real es vía `localUserIdProvider` stream.
  throw UnimplementedError(
    'Use localUserIdProvider stream or await profileRepository.current() for localUserId',
  );
});