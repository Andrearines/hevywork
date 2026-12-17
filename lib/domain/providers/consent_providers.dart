import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/repositories/consent_repository.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';

/// Provider del repositorio de consentimientos (implementación local Drift + outbox).
final consentRepositoryProvider = Provider<ConsentRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final syncEngine = ref.watch(syncEngineProvider);
  return ConsentRepositoryImpl(
    UserConsentRepository(
      db,
      enqueue: (op, table, json) async {
        final payload = jsonDecode(json) as Map<String, dynamic>;
        await syncEngine.enqueueLocalMutation(op, table, payload);
      },
    ),
  );
});

/// Provider del servicio de dominio [ConsentService] (reactivo al localUserId).
/// Se reconstruye cuando cambia el localUserId (ej. cambio de cuenta).
final consentServiceProvider = Provider.autoDispose<ConsentService>((ref) {
  final repository = ref.watch(consentRepositoryProvider);
  final localUserIdAsync = ref.watch(localUserIdProvider);
  return localUserIdAsync.when(
    data: (localUserId) => ConsentService(repository, localUserId: localUserId),
    loading: () => throw StateError('localUserId not loaded yet'),
    error: (e, st) => throw StateError('Error loading localUserId: $e'),
  );
});

/// Provider reactivo del estado de un consentimiento específico.
/// Útil en widgets que necesitan reaccionar a cambios de un gate (C-05, C-06, C-07, etc.).
final consentStateProvider = StreamProvider.family.autoDispose<bool, ConsentId>(
  (ref, consentId) {
    final service = ref.watch(consentServiceProvider);
    return service.watch(consentId);
  },
);

/// Provider reactivo de todos los consentimientos del usuario.
final allConsentsProvider = StreamProvider.autoDispose<List<UserConsentRecord>>(
  (ref) {
    final service = ref.watch(consentServiceProvider);
    return service.watchAll();
  },
);

/// Provider para leer un consentimiento de forma asíncrona desde servicios/no-UI.
/// Uso: `final granted = await ref.read(consentServiceProvider).has(ConsentId.restNotifications);`
/// No es un provider reactivo; evita rebuilds innecesarios.
