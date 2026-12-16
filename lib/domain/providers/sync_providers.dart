import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/sync/sync_state.dart';
import 'package:hevywork/domain/providers/core_providers.dart';

/// Provider for the sync status stream (SyncStatusSnapshot).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final syncStatusProvider = StreamProvider.autoDispose<SyncStatusSnapshot>((
  ref,
) {
  final syncEngine = ref.watch(syncEngineProvider);
  return syncEngine.status.stream;
});

/// Provider for the sync engine state (enum SyncStatus).
/// Derived from syncStatusProvider.
final syncStateProvider = Provider.autoDispose<SyncStatus>((ref) {
  final snapshot = ref.watch(syncStatusProvider).value;
  return snapshot?.status ?? SyncStatus.noAccount;
});
