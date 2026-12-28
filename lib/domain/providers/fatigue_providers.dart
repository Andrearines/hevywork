// Riverpod providers for fatigue and volume data.
// Exposes AsyncValue for loading/error/data states to drive AnimatedCrossFade in UI.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/domain/fatigue_trend.dart';
import 'package:hevywork/domain/muscle_fatigue.dart';

// Provider for the fatigue repository instance.
final fatigueRepositoryProvider = Provider<FatigueRepository>((ref) {
  throw UnimplementedError(
    'fatigueRepositoryProvider must be overridden with a concrete FatigueRepository instance',
  );
});

// Unique live source: one watchFatiguePanel subscription shared by every
// consumer of fatigue, zones and trend.
final fatiguePanelProvider = StreamProvider.autoDispose<FatiguePanel>((ref) {
  final repository = ref.watch(fatigueRepositoryProvider);
  return repository.watchFatiguePanel();
});

// Projects one field of the panel without opening a second stream. Loading,
// error and data states are preserved while updates keep flowing to mounted
// consumers (IndexedStack included).
Stream<T> _panelField<T>(
  AsyncValue<FatiguePanel> panel,
  T Function(FatiguePanel panel) select,
) {
  if (panel.isLoading) return Stream<T>.empty();
  final error = panel.error;
  if (error != null) return Stream<T>.error(error, panel.stackTrace);
  final value = panel.value;
  if (value == null) return Stream<T>.empty();
  return Stream<T>.value(select(value));
}

final fatigueHistoryProvider = StreamProvider.autoDispose<Map<String, double>>((
  ref,
) {
  return _panelField(ref.watch(fatiguePanelProvider), (panel) => panel.fatigue);
});

final volumeChartProvider = StreamProvider.autoDispose<List<MuscleZoneStats>>((
  ref,
) {
  return _panelField(ref.watch(fatiguePanelProvider), (panel) => panel.zones);
});

final fatigueTrendProvider =
    StreamProvider.autoDispose<List<FatigueTrendPoint>>((ref) {
      return _panelField(
        ref.watch(fatiguePanelProvider),
        (panel) => panel.trend,
      );
    });
