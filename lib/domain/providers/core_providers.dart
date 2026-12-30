import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';
import 'package:uuid/uuid.dart';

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
  return Stream.value(const Uuid().v4()).asyncExpand(
    (_) =>
        profileRepository.watchProfile().map((p) => p.localUserId).distinct(),
  );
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

/// App settings derived from the local profile.
/// Includes unit system, sex, height, display name, etc.
class AppSettings {
  const AppSettings({
    required this.unitSystem,
    this.sex,
    this.heightCm,
    this.displayName,
    this.avatarUrl,
  });

  final String unitSystem;
  final String? sex;
  final double? heightCm;
  final String? displayName;
  final String? avatarUrl;

  AppSettings copyWith({
    String? unitSystem,
    String? sex,
    double? heightCm,
    String? displayName,
    String? avatarUrl,
  }) {
    return AppSettings(
      unitSystem: unitSystem ?? this.unitSystem,
      sex: sex ?? this.sex,
      heightCm: heightCm ?? this.heightCm,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }
}

/// Provider for user settings (unit system, sex, height, etc.).
/// Derived from profile; lazy-loaded with autoDispose.
final settingsProvider = FutureProvider.autoDispose<AppSettings>((ref) async {
  final profileRepository = ref.watch(profileRepositoryProvider);
  final profile = await profileRepository.current();
  return AppSettings(
    unitSystem: profile.unitSystem,
    sex: profile.sex,
    heightCm: profile.heightCm,
    displayName: profile.displayName,
    avatarUrl: profile.avatarUrl,
  );
});

/// Provider for just the unit system (metric/imperial).
/// Used by UnitSystemScope and other widgets.
final unitSystemProvider = Provider.autoDispose<String>((ref) {
  final settings = ref.watch(settingsProvider).value;
  return settings?.unitSystem ?? 'metric';
});

/// Provider for the goal repository instance.
final goalRepositoryProvider = Provider<GoalRepository>((ref) {
  throw UnimplementedError(
    'goalRepositoryProvider must be overridden in main.dart with the global goalRepository instance',
  );
});

/// Provider for the body metric repository instance.
final bodyMetricRepositoryProvider = Provider<BodyMetricRepository>((ref) {
  throw UnimplementedError(
    'bodyMetricRepositoryProvider must be overridden in main.dart with the global bodyMetricRepository instance',
  );
});

/// Provider for the photo repository instance.
final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  throw UnimplementedError(
    'photoRepositoryProvider must be overridden in main.dart with the global photoRepository instance',
  );
});
