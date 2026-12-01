import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../domain/custom_exercise_image.dart';
import '../local/database.dart';

enum SyncStatus { noAccount, pending, syncing, upToDate, needsAttention }

const Map<SyncStatus, String> syncStatusLabels = <SyncStatus, String>{
  SyncStatus.noAccount: 'Sin cuenta',
  SyncStatus.pending: 'Pendiente',
  SyncStatus.syncing: 'Sincronizando',
  SyncStatus.upToDate: 'Actualizado',
  SyncStatus.needsAttention: 'Necesita atención',
};

const Map<SyncStatus, String> syncStatusDescriptions = <SyncStatus, String>{
  SyncStatus.noAccount: 'La app funciona en local, sin cuenta',
  SyncStatus.pending: 'Hay cambios esperando para sincronizar',
  SyncStatus.syncing: 'Sincronizando tus cambios',
  SyncStatus.upToDate: 'Todos los cambios están al día',
  SyncStatus.needsAttention: 'Revisa la sincronización y vuelve a intentarlo',
};

class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    required this.status,
    required this.hasSession,
    required this.busy,
    required this.claimComplete,
    required this.pendingCount,
    required this.deadLetterCount,
    required this.mediaPendingCount,
    required this.lastPullComplete,
    required this.needsAttention,
    required this.lastSuccessfulSyncAt,
  });

  final SyncStatus status;
  final bool hasSession;
  final bool busy;
  final bool claimComplete;
  final int pendingCount;
  final int deadLetterCount;
  final int mediaPendingCount;
  final bool lastPullComplete;
  final bool needsAttention;
  final DateTime? lastSuccessfulSyncAt;

  String get label => syncStatusLabels[status]!;
  String get description => syncStatusDescriptions[status]!;

  bool get hasUnfinishedWork =>
      !claimComplete ||
      pendingCount > 0 ||
      mediaPendingCount > 0 ||
      !lastPullComplete;

  static const SyncStatusSnapshot initial = SyncStatusSnapshot(
    status: SyncStatus.noAccount,
    hasSession: false,
    busy: false,
    claimComplete: false,
    pendingCount: 0,
    deadLetterCount: 0,
    mediaPendingCount: 0,
    lastPullComplete: false,
    needsAttention: false,
    lastSuccessfulSyncAt: null,
  );

  /// El estado se deriva, nunca se persiste como texto. Un fallo posterior
  /// conserva la fecha del último ciclo correcto pero activa atención.
  static SyncStatusSnapshot derive({
    required bool hasSession,
    required bool busy,
    required bool claimComplete,
    required int pendingCount,
    required int deadLetterCount,
    required int mediaPendingCount,
    required bool lastPullComplete,
    required bool needsAttention,
    required DateTime? lastSuccessfulSyncAt,
  }) {
    final status = _deriveStatus(
      hasSession: hasSession,
      busy: busy,
      claimComplete: claimComplete,
      pendingCount: pendingCount,
      deadLetterCount: deadLetterCount,
      mediaPendingCount: mediaPendingCount,
      lastPullComplete: lastPullComplete,
      needsAttention: needsAttention,
    );
    return SyncStatusSnapshot(
      status: status,
      hasSession: hasSession,
      busy: busy,
      claimComplete: claimComplete,
      pendingCount: pendingCount,
      deadLetterCount: deadLetterCount,
      mediaPendingCount: mediaPendingCount,
      lastPullComplete: lastPullComplete,
      needsAttention: needsAttention,
      lastSuccessfulSyncAt: lastSuccessfulSyncAt,
    );
  }

  static SyncStatus _deriveStatus({
    required bool hasSession,
    required bool busy,
    required bool claimComplete,
    required int pendingCount,
    required int deadLetterCount,
    required int mediaPendingCount,
    required bool lastPullComplete,
    required bool needsAttention,
  }) {
    if (!hasSession) return SyncStatus.noAccount;
    if (deadLetterCount > 0 || needsAttention) {
      return SyncStatus.needsAttention;
    }
    // Un ciclo sano en curso se muestra como «Sincronizando» incluso cuando
    // ya no queda trabajo: nunca se adelanta «Actualizado» antes de terminar.
    if (busy) return SyncStatus.syncing;
    final unfinished =
        !claimComplete ||
        pendingCount > 0 ||
        mediaPendingCount > 0 ||
        !lastPullComplete;
    if (!unfinished) return SyncStatus.upToDate;
    return SyncStatus.pending;
  }

  SyncStatusSnapshot copyWith({
    bool? hasSession,
    bool? busy,
    bool? claimComplete,
    int? pendingCount,
    int? deadLetterCount,
    int? mediaPendingCount,
    bool? lastPullComplete,
    bool? needsAttention,
    DateTime? lastSuccessfulSyncAt,
  }) {
    return derive(
      hasSession: hasSession ?? this.hasSession,
      busy: busy ?? this.busy,
      claimComplete: claimComplete ?? this.claimComplete,
      pendingCount: pendingCount ?? this.pendingCount,
      deadLetterCount: deadLetterCount ?? this.deadLetterCount,
      mediaPendingCount: mediaPendingCount ?? this.mediaPendingCount,
      lastPullComplete: lastPullComplete ?? this.lastPullComplete,
      needsAttention: needsAttention ?? this.needsAttention,
      lastSuccessfulSyncAt: lastSuccessfulSyncAt ?? this.lastSuccessfulSyncAt,
    );
  }
}

Future<Uint8List> _readImageBytes(String path) => File(path).readAsBytes();

/// Estado observable del ciclo: combina perfil, cola, media y resultado del
/// último pull. El motor actualiza cada fase; la vista solo escucha.
class SyncStatusNotifier extends ValueNotifier<SyncStatusSnapshot> {
  SyncStatusNotifier({
    this.imageBytesValidator = validateCustomImageBytes,
    Future<Uint8List> Function(String path)? readImageBytes,
  }) : readImageBytes = readImageBytes ?? _readImageBytes,
       super(SyncStatusSnapshot.initial);

  final ImageBytesValidator imageBytesValidator;
  final Future<Uint8List> Function(String path) readImageBytes;

  Future<void>? _refreshInFlight;

  final StreamController<SyncStatusSnapshot> _controller =
      StreamController<SyncStatusSnapshot>.broadcast();

  Stream<SyncStatusSnapshot> get stream => _controller.stream;

  bool _hasSession = false;
  bool _busy = false;
  bool _claimComplete = false;
  bool _lastPullComplete = false;
  String? _identity;

  /// Al cambiar de identidad Auth se descarta cualquier estado derivado de la
  /// cuenta anterior: claim, pull, fecha de éxito y atención no se heredan.
  void switchAccount(String? userId) {
    if (_identity == userId) return;
    _identity = userId;
    _hasSession = userId != null;
    _claimComplete = false;
    _lastPullComplete = false;
    value = SyncStatusSnapshot.derive(
      hasSession: _hasSession,
      busy: _busy,
      claimComplete: false,
      pendingCount: 0,
      deadLetterCount: 0,
      mediaPendingCount: 0,
      lastPullComplete: false,
      needsAttention: false,
      lastSuccessfulSyncAt: null,
    );
    _controller.add(value);
  }

  set hasSession(bool value) {
    _hasSession = value;
    _emit();
  }

  set busy(bool value) {
    _busy = value;
    _emit();
  }

  set claimComplete(bool value) {
    _claimComplete = value;
    _emit();
  }

  set lastPullComplete(bool value) {
    _lastPullComplete = value;
    _emit();
  }

  Future<void> refresh(AppDatabase db) async {
    final inFlight = _refreshInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final future = _refresh(db);
    _refreshInFlight = future;
    try {
      await future;
    } finally {
      if (identical(_refreshInFlight, future)) _refreshInFlight = null;
    }
  }

  Future<void> _refresh(AppDatabase db) async {
    final queue = await db.select(db.syncQueue).get();
    final profile = await (db.select(
      db.localProfiles,
    )..where((t) => t.id.equals(1))).getSingle();
    final media =
        await (db.select(db.exercises)..where(
              (t) =>
                  t.origin.equals('custom') &
                  (t.imageUploadStatus.equals('pending_upload') |
                      t.imageUploadStatus.equals('pending_delete')),
            ))
            .get();
    // Las fotos pendientes Y las ya `uploaded` con ruta local aún vacía
    // (descubiertas en un pull cuyos bytes fallaron) forman parte del ciclo:
    // «Actualizado» exige que ninguna quede sin archivo utilizable.
    final photos = await db.select(db.progressPhotos).get();
    final photoPending = photos
        .where(
          (photo) => photo.uploadStatus != 'uploaded' || photo.path.isEmpty,
        )
        .length;
    final uploadedCustoms =
        await (db.select(db.exercises)..where(
              (t) =>
                  t.origin.equals('custom') &
                  t.imageUploadStatus.equals('uploaded'),
            ))
            .get();
    var customMediaPending = 0;
    for (final custom in uploadedCustoms) {
      if (custom.imageStoragePath == null || custom.imageStoragePath!.isEmpty) {
        continue;
      }
      final path = custom.imagePath;
      if (path == null || path.isEmpty) {
        customMediaPending++;
        continue;
      }
      try {
        final bytes = await readImageBytes(path);
        await imageBytesValidator(bytes);
      } catch (_) {
        customMediaPending++;
      }
    }
    _emitFrom(
      db: db,
      queue: queue,
      profile: profile,
      mediaPending: media.length + photoPending + customMediaPending,
    );
  }

  void _emit() {
    value = value.copyWith(
      hasSession: _hasSession,
      busy: _busy,
      claimComplete: _claimComplete,
      lastPullComplete: _lastPullComplete,
    );
    _controller.add(value);
  }

  void _emitFrom({
    required AppDatabase db,
    required List<SyncQueueData> queue,
    required LocalProfile profile,
    required int mediaPending,
  }) {
    final pending = queue.where((item) => item.status == 'pending').length;
    final deadLetter = queue
        .where((item) => item.status == 'dead_letter')
        .length;
    value = SyncStatusSnapshot.derive(
      hasSession: _hasSession,
      busy: _busy,
      claimComplete: _claimComplete,
      pendingCount: pending,
      deadLetterCount: deadLetter,
      mediaPendingCount: mediaPending,
      lastPullComplete: _lastPullComplete,
      needsAttention: profile.syncNeedsAttention,
      lastSuccessfulSyncAt: profile.lastSuccessfulSyncAt,
    );
    _controller.add(value);
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }
}
