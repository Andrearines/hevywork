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

// Provider for the fatigue history (normalized fatigue per muscle).
// Emits AsyncValue<Map<String, double>> with loading/error/data states.
// Lazy-loaded with autoDispose; disposed when no listeners.
final fatigueHistoryProvider = StreamProvider.autoDispose<Map<String, double>>((
  ref,
) {
  final repository = ref.watch(fatigueRepositoryProvider);
  return repository.watchFatigue();
});

// Provider for weekly zone stats (volume, sets, fatigue per muscle zone).
// Emits AsyncValue<List<MuscleZoneStats>> with loading/error/data states.
// Lazy-loaded with autoDispose; disposed when no listeners.
final volumeChartProvider = FutureProvider.autoDispose<List<MuscleZoneStats>>((
  ref,
) {
  final repository = ref.watch(fatigueRepositoryProvider);
  return repository.weeklyZoneStats();
});

// Provider for the combined fatigue panel (fatigue map + zones + trend).
// Emits AsyncValue<FatiguePanel> with loading/error/data states.
// Lazy-loaded with autoDispose; disposed when no listeners.
final fatiguePanelProvider = StreamProvider.autoDispose<FatiguePanel>((ref) {
  final repository = ref.watch(fatigueRepositoryProvider);
  return repository.watchFatiguePanel();
});

// Provider for fatigue trend (14-day daily fatigue points).
// Emits AsyncValue<List<FatigueTrendPoint>> with loading/error/data states.
// Lazy-loaded with autoDispose; disposed when no listeners.
final fatigueTrendProvider =
    StreamProvider.autoDispose<List<FatigueTrendPoint>>((ref) {
      final repository = ref.watch(fatigueRepositoryProvider);
      // We need to extract trend from the panel stream.
      return repository.watchFatiguePanel().map((panel) => panel.trend);
    });
