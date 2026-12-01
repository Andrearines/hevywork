import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../local/database.dart';
import '../repositories/photo_repository.dart' show PhotoCycleResult;
import 'media_service.dart';
import 'sync_outbox.dart';
import 'sync_payload.dart';
import 'sync_records.dart';
import 'sync_state.dart';

/// Sube una fila ya mapeada a Supabase. Se inyecta en los tests.
typedef SyncPusher = Future<void> Function(
  String table,
  String operation,
  Map<String, dynamic> row,
);

/// Devuelve una página de un snapshot remoto completo. `offset` avanza de
/// 50 en 50; una página con menos de 50 filas cierra el snapshot.
typedef RemotePageFetcher = Future<List<Map<String, dynamic>>> Function(
  String table,
  int offset,
  int limit,
);

/// Aplica un snapshot completo ya descargado. `remoteKeys` son las claves
/// presentes en el snapshot; las ausencias solo se reconcilian aquí, nunca
/// desde una página parcial.
typedef HydrationSink = Future<void> Function(
  String table,
  List<Map<String, dynamic>> rows,
  Set<String> remoteKeys,
);

/// Reconcilia ausencias solo cuando TODOS los snapshots están completos y
/// pertenecen a la identidad [userId] vigente: un snapshot de B nunca borra
/// datos de A.
typedef AbsenceReconciler = Future<void> Function(
  Map<String, Set<String>> remoteKeysByTable,
  String userId,
);

typedef ClaimInvoker = Future<void> Function(String localUserId);
typedef MediaCycleRunner = Future<MediaCycleResult> Function();
typedef PhotoCycleRunner = Future<PhotoCycleResult> Function();

const int syncPageSize = 50;

class PushPhaseResult {
  const PushPhaseResult({
    required this.pushed,
    required this.failed,
    required this.deadLetters,
  });

  final int pushed;
  final int failed;
  final int deadLetters;
}

class SyncEngine {
  final AppDatabase _db;
  final SupabaseClient? _supabase;
  final StreamController<String> _notices =
      StreamController<String>.broadcast();

  /// Inyectable en los tests para evitar la red.
  final SyncPusher? pusher;

  /// Proveedor de `user_id`. Por defecto sale de la sesión de Supabase.
  final String? Function()? userIdProvider;

  /// Se invoca tras un ciclo de sync que haya subido al menos un cambio
  /// (spec 007, RF-6): recálculo del cache de fatiga.
  final Future<void> Function()? onSyncCompleted;

  /// Se invoca al final de cada ciclo con sesión (spec 009, RF-7): subida
  /// de las fotos de progreso pendientes.
  final Future<void> Function()? onCycleCompleted;

  /// Seams del ciclo completo de T-006. Si no se inyectan, el motor conserva
  /// exactamente el comportamiento de push FIFO de las specs anteriores.
  final RemotePageFetcher? pageFetcher;
  final HydrationSink? hydrationSink;
  final AbsenceReconciler? absenceReconciler;
  final ClaimInvoker? claimInvoker;
  final MediaCycleRunner? mediaRunner;
  final PhotoCycleRunner? photoRunner;
  final List<String> pullTables;
  final DateTime Function() clock;

  final SyncStatusNotifier status;

  Timer? _syncTimer;
  bool _isSyncing = false;

  SyncEngine(
    this._db,
    this._supabase, {
    this.pusher,
    this.userIdProvider,
    this.onSyncCompleted,
    this.onCycleCompleted,
    this.pageFetcher,
    this.hydrationSink,
    this.absenceReconciler,
    this.claimInvoker,
    this.mediaRunner,
    this.photoRunner,
    List<String>? pullTables,
    DateTime Function()? clock,
    SyncStatusNotifier? status,
  }) : pullTables = pullTables ?? syncEntityOrder,
       clock = clock ?? DateTime.now,
       status = status ?? SyncStatusNotifier();

  bool get hasFullCycle =>
      pageFetcher != null ||
      hydrationSink != null ||
      claimInvoker != null ||
      mediaRunner != null;

  /// Avisos para el usuario (toast): RF-15, dead_letter.
  Stream<String> get notices => _notices.stream;

  /// Inicia el motor de sincronización (se llama al arrancar la app)
  void start() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _kick();
    });
    _kick();
  }

  void stop() {
    _syncTimer?.cancel();
  }

  void _kick() {
    if (hasFullCycle) {
      runCycle();
    } else {
      processQueue();
    }
  }

  /// Procesa la cola local FIFO (RF-12). Se conserva como entry point de
  /// solo-push para las regresiones de las specs anteriores.
  Future<void> processQueue() async {
    if (_isSyncing) return;

    final pusher = this.pusher;
    if (pusher == null && _supabase == null) return;

    final session = _supabase?.auth.currentSession;
    if (pusher == null && session == null) return;

    final userId = session?.user.id ?? userIdProvider?.call();
    if (userId == null) return;

    final doPush = pusher ?? _pushToSupabase;
    _isSyncing = true;
    var pushed = 0;
    try {
      final result = await _pushPhase(userId, doPush);
      pushed = result.pushed;
      if (pushed > 0) {
        try {
          await onSyncCompleted?.call();
        } catch (error) {
          debugPrint('Fallo al recalcular la fatiga: $error');
        }
      }
    } finally {
      _isSyncing = false;
    }
    try {
      await onCycleCompleted?.call();
    } catch (error) {
      debugPrint('Fallo en la tarea de fin de ciclo: $error');
    }
  }

  /// Ciclo serializado D-141: claim/adopción → push ordenado → media →
  /// descarga completa e hidratación → derivados/estado.
  /// `last_successful_sync_at` es presentación del último ciclo completo,
  /// nunca un cursor incremental.
  Future<void> runCycle() async {
    if (_isSyncing) return;
    final session = _supabase?.auth.currentSession;
    final userId = session?.user.id ?? userIdProvider?.call();
    if (userId == null) return;

    final doPush = pusher ?? _pushToSupabase;
    _isSyncing = true;
    status.switchAccount(userId);
    status.hasSession = true;
    status.busy = true;
    var claimOk = true;
    var mediaOk = true;
    var photoOk = true;
    var pullOk = true;
    var pushed = 0;
    var deadLetters = 0;

    try {
      var profile = await _profile();

      // Cambio de cuenta A→B detectado de forma PERSISTENTE: `AuthService`
      // escribe `auth_user_id = B` en el login, ANTES de que el motor corra,
      // así que `authUserId != userId` ya no sirve. La identidad del último
      // ciclo completado queda en `adoption_auth_user_id`; si difiere del
      // usuario actual se resetean fecha, atención y adopción sin destruir
      // los datos locales de A.
      final previousIdentity = profile.adoptionAuthUserId ?? profile.authUserId;
      if (previousIdentity != null && previousIdentity != userId) {
        await (_db.update(
          _db.localProfiles,
        )..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(
            lastSuccessfulSyncAt: Value(null),
            syncNeedsAttention: Value(false),
            adoptionAuthUserId: Value(null),
          ),
        );
        profile = await _profile();
      }

      // 1. Claim pendiente. El motor persiste el Auth UID tras el RPC
      // exitoso, de forma transaccional: ni el gateway real ni el fake
      // hacen trabajo oculto. Un fallo conserva sesión, datos y cola.
      if (claimInvoker != null) {
        if (profile.authUserId != userId) {
          try {
            await claimInvoker!(profile.localUserId);
            await (_db.update(_db.localProfiles)..where((t) => t.id.equals(1)))
                .write(LocalProfilesCompanion(authUserId: Value(userId)));
            status.claimComplete = true;
          } catch (error) {
            debugPrint('Fallo en claim_local_data: $error');
            claimOk = false;
            status.claimComplete = false;
            await _markAttention();
          }
        } else {
          status.claimComplete = true;
        }
      } else {
        status.claimComplete = profile.authUserId == userId;
      }
      if (!claimOk) return;

      // 2. Adopción única por identidad, con marca durable transaccional.
      // El prefetch de adopción SÓLO LEE los snapshots remotos necesarios
      // para que una identidad ya existente en el servidor prevalezca sin
      // comparar relojes: no hidrata, no reconcilia, no toca pendientes ni
      // autoriza ninguna fase posterior. Si falla o queda incompleto, el
      // ciclo aborta ANTES del push y de la marca, sin pérdida de datos.
      AdoptionPrefetch? adoptionPrefetch;
      if (pageFetcher != null) {
        adoptionPrefetch = (tables) async {
          final result = <String, Map<String, Map<String, dynamic>>>{};
          for (final table in tables) {
            final rows = <Map<String, dynamic>>[];
            var offset = 0;
            while (true) {
              final page = await pageFetcher!(table, offset, syncPageSize);
              rows.addAll(page);
              if (page.length < syncPageSize) break;
              offset += syncPageSize;
            }
            result[table] = <String, Map<String, dynamic>>{
              for (final row in rows) syncEntityKey(table, row): row,
            };
          }
          return result;
        };
      }
      try {
        await adoptPreSyncData(
          _db,
          userId: userId,
          now: clock(),
          prefetch: adoptionPrefetch,
        );
      } catch (error) {
        debugPrint('Fallo en prefetch de adopción: $error');
        await _markAttention();
        return;
      }

      // 3. Push FIFO global con orden por entidad.
      final pushResult = await _pushPhase(userId, doPush);
      pushed = pushResult.pushed;
      deadLetters = pushResult.deadLetters;

      // 4. Media custom y fotos de progreso, ANTES de fijar la fecha.
      // Un fallo de bytes/foto no impide los datos, pero impide
      // «Actualizado» y deja una intención reintentable.
      if (mediaRunner != null) {
        try {
          final media = await mediaRunner!();
          mediaOk = media.fullyComplete;
        } catch (error) {
          debugPrint('Fallo en media: $error');
          mediaOk = false;
        }
      }
      if (photoRunner != null) {
        try {
          final photos = await photoRunner!();
          photoOk = photos.fullyComplete;
        } catch (error) {
          debugPrint('Fallo en fotos de progreso: $error');
          photoOk = false;
        }
      }

      // 5. Descarga completa paginada y atómica.
      if (pageFetcher != null && hydrationSink != null) {
        pullOk = await _pullPhase(userId);
      } else {
        pullOk = true;
      }
      status.lastPullComplete = pullOk;

      if (pushed > 0) {
        try {
          await onSyncCompleted?.call();
        } catch (error) {
          debugPrint('Fallo al recalcular la fatiga: $error');
        }
      }

      await status.refresh(_db);
      final snapshot = status.value;
      final cycleComplete =
          claimOk &&
          mediaOk &&
          photoOk &&
          pullOk &&
          snapshot.pendingCount == 0 &&
          snapshot.deadLetterCount == 0 &&
          snapshot.mediaPendingCount == 0 &&
          status.value.claimComplete &&
          status.value.lastPullComplete;

      if (cycleComplete) {
        await (_db.update(
          _db.localProfiles,
        )..where((t) => t.id.equals(1))).write(
          LocalProfilesCompanion(
            lastSuccessfulSyncAt: Value(clock()),
            syncNeedsAttention: const Value(false),
          ),
        );
      } else {
        final hardFailure =
            !mediaOk || !photoOk || !pullOk || deadLetters > 0 || !claimOk;
        if (hardFailure) {
          await _markAttention();
        }
      }
      await status.refresh(_db);
    } finally {
      _isSyncing = false;
      status.busy = false;
      await status.refresh(_db);
      // `onCycleCompleted` queda reservado a `processQueue` (spec 009).
      // En el ciclo completo las fotos ya se procesaron en la fase 4:
      // marcar éxito aquí ocultaría un fallo de Storage.
    }
  }

  Future<LocalProfile> _profile() =>
      (_db.select(_db.localProfiles)..where((t) => t.id.equals(1))).getSingle();

  Future<bool> _pullPhase(String userId) async {
    final snapshots = <String, List<Map<String, dynamic>>>{};
    final keysByTable = <String, Set<String>>{};

    // 1. Descargar TODOS los snapshots. Un solo fallo o una clave duplicada
    // (paginación sin orden) invalida el conjunto: no se hidrata ni se borra
    // nada y no se declara «Actualizado».
    for (final table in pullTables) {
      final rows = <Map<String, dynamic>>[];
      final seen = <String>{};
      var offset = 0;
      try {
        while (true) {
          final page = await pageFetcher!(table, offset, syncPageSize);
          for (final row in page) {
            final identity =
                '${row['id'] ?? row['exercise_id'] ?? row['date'] ?? syncEntityKey(table, row)}';
            if (table != 'profiles' && !seen.add(identity)) {
              debugPrint('Snapshot $table con clave duplicada: $identity');
              return false;
            }
          }
          rows.addAll(page);
          if (page.length < syncPageSize) break;
          offset += syncPageSize;
        }
      } catch (error) {
        debugPrint('Fallo al descargar $table: $error');
        return false;
      }
      snapshots[table] = rows;
      keysByTable[table] = <String>{
        for (final row in rows) syncEntityKey(table, row),
      };
    }

    // 2. Hidratar en orden referencial (padres antes que hijos).
    for (final table in pullTables) {
      try {
        await hydrationSink!(table, snapshots[table]!, keysByTable[table]!);
      } catch (error) {
        debugPrint('Fallo al hidratar $table: $error');
        return false;
      }
    }

    // 3. Solo con TODOS los snapshots completos: reconciliar ausencias.
    try {
      await absenceReconciler?.call(keysByTable, userId);
    } catch (error) {
      debugPrint('Fallo al reconciliar ausencias: $error');
      return false;
    }
    return true;
  }

  Future<PushPhaseResult> _pushPhase(String userId, SyncPusher doPush) async {
    final query = _db.select(_db.syncQueue)
      ..where((t) => t.status.equals('pending'))
      ..where((t) => t.nextAttemptAt.isSmallerOrEqualValue(clock()))
      ..orderBy([
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.asc),
        (t) => OrderingTerm(expression: t.id, mode: OrderingMode.asc),
      ])
      ..limit(50);

    final blockedEntities = <String>{};
    var pushed = 0;
    var failed = 0;
    var deadLetters = 0;
    for (final item in await query.get()) {
      final entity = _entityOf(item);
      // Un fallo bloquea operaciones posteriores de esa misma entidad para
      // que un retry antiguo no revierta una escritura más nueva.
      if (blockedEntities.contains(entity)) continue;
      try {
        final row = buildRemoteRow(
          table: item.targetTable,
          payloadJson: item.payload,
          userId: userId,
        );
        await doPush(item.targetTable, item.operation, row);
        // Solo se borra el item confirmado, nunca uno nuevo creado en vuelo.
        await (_db.delete(
          _db.syncQueue,
        )..where((t) => t.id.equals(item.id))).go();
        pushed++;
      } catch (error) {
        debugPrint('Fallo al sincronizar ${item.id}: $error');
        await _scheduleRetry(item);
        blockedEntities.add(entity);
        failed++;
        if (item.attempts + 1 > 10) deadLetters++;
      }
    }
    return PushPhaseResult(
      pushed: pushed,
      failed: failed,
      deadLetters: deadLetters,
    );
  }

  String _entityOf(SyncQueueData item) {
    try {
      final decoded = jsonDecode(item.payload);
      if (decoded is Map<String, dynamic>) {
        return '${item.targetTable}:${syncEntityKey(item.targetTable, decoded)}';
      }
    } catch (_) {}
    return '${item.targetTable}:${item.id}';
  }

  Future<void> _markAttention() async {
    await (_db.update(_db.localProfiles)..where((t) => t.id.equals(1))).write(
      const LocalProfilesCompanion(syncNeedsAttention: Value(true)),
    );
  }

  Future<void> _scheduleRetry(SyncQueueData item) async {
    final attempts = item.attempts + 1;
    final backoffSeconds = min(1 << (attempts - 1), 60);
    final isDeadLetter = attempts > 10;

    await (_db.update(_db.syncQueue)..where((t) => t.id.equals(item.id))).write(
      SyncQueueCompanion(
        attempts: Value(attempts),
        status: Value(isDeadLetter ? 'dead_letter' : item.status),
        nextAttemptAt: Value(clock().add(Duration(seconds: backoffSeconds))),
      ),
    );

    if (isDeadLetter) {
      _notices.add('No se pudo sincronizar un cambio de ${item.targetTable}.');
    }
  }

  /// Reactiva dead-letter sin borrar payloads ni ficheros. No limpia la
  /// atención por sí sola: solo un ciclo posterior completamente correcto.
  Future<void> retryDeadLetters() async {
    final now = clock();
    await (_db.update(
      _db.syncQueue,
    )..where((t) => t.status.equals('dead_letter'))).write(
      SyncQueueCompanion(
        status: const Value('pending'),
        attempts: const Value(0),
        nextAttemptAt: Value(now),
      ),
    );
    await runCycle();
  }

  Future<void> _pushToSupabase(
    String table,
    String operation,
    Map<String, dynamic> row,
  ) async {
    final supabase = _supabase;
    if (supabase == null) {
      throw StateError('Supabase no está configurado');
    }

    if (operation == 'delete') {
      if (table == 'body_metrics') {
        await supabase
            .from(table)
            .delete()
            .eq('user_id', row['user_id'])
            .eq('date', row['date']);
      } else if (table == 'profiles') {
        await supabase.from(table).delete().eq('id', row['id']);
      } else if (table == 'exercise_preferences') {
        await supabase
            .from(table)
            .delete()
            .eq('user_id', row['user_id'])
            .eq('exercise_id', row['exercise_id']);
      } else {
        if (table == 'progress_photos' && row['path'] != null) {
          try {
            await supabase.storage.from('progress-photos').remove([
              row['path'] as String,
            ]);
          } catch (error) {
            debugPrint('Fallo al borrar la foto de Storage: $error');
          }
        }
        await supabase.from(table).delete().eq('id', row['id']);
      }
      return;
    }

    if (table == 'body_metrics') {
      await supabase.from(table).upsert(row, onConflict: 'user_id,date');
      return;
    }
    if (table == 'profiles') {
      await supabase.from(table).upsert(row, onConflict: 'id');
      return;
    }
    if (table == 'exercise_preferences') {
      await supabase.from(table).upsert(row, onConflict: 'user_id,exercise_id');
      return;
    }
    await supabase.from(table).upsert(row, onConflict: 'id');
  }

  /// Encola una operación de mutación local para ser enviada a Supabase.
  /// La fila local y el outbox se confirman juntos y la red arranca después.
  Future<void> enqueueMutation(
    String operation,
    String targetTable,
    String payloadJson,
  ) async {
    await enqueueLocal(
      _db,
      operation,
      targetTable,
      jsonDecode(payloadJson) as Map<String, dynamic>,
    );
    _kick();
  }

  /// Inserción atómica de outbox para usar dentro de la transacción de la
  /// mutación local, sin arrancar red hasta después del commit.
  Future<void> enqueueLocalMutation(
    String operation,
    String targetTable,
    Map<String, dynamic> payload,
  ) => enqueueLocal(_db, operation, targetTable, payload, now: clock());

  /// Arranca la red tras el commit de una escritura atómica.
  void kickAfterCommit() => _kick();

  Future<void> dispose() async {
    stop();
    await _notices.close();
    status.dispose();
  }
}
