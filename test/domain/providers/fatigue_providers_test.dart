import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/domain/muscle_fatigue.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';

class _PanelRepository extends FatigueRepository {
  _PanelRepository(this.controller, AppDatabase db) : super(db);

  final StreamController<FatiguePanel> controller;
  int panelCalls = 0;
  int weeklyCalls = 0;
  int fatigueCalls = 0;

  @override
  Stream<FatiguePanel> watchFatiguePanel({
    DateTime? now,
    DateTime Function()? clock,
  }) {
    panelCalls++;
    return controller.stream;
  }

  @override
  Future<List<MuscleZoneStats>> weeklyZoneStats({DateTime? now}) async {
    weeklyCalls++;
    return const [];
  }

  @override
  Stream<Map<String, double>> watchFatigue() {
    fatigueCalls++;
    return super.watchFatigue();
  }
}

Future<void> _flush() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

FatiguePanel _panel({required double fatigueValue, required double volume}) {
  return (
    fatigue: {'biceps': fatigueValue},
    zones: [
      (muscle: 'biceps', weeklyVolume: volume, sets: 1, fatigue: fatigueValue),
    ],
    trend: [(day: DateTime(2026, 10, 9), value: fatigueValue)],
  );
}

void main() {
  late AppDatabase db;
  late _PanelRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = _PanelRepository(StreamController<FatiguePanel>.broadcast(), db);
  });

  tearDown(() async {
    await repo.controller.close();
    await db.close();
  });

  ProviderContainer createContainer() => ProviderContainer(
    overrides: [fatigueRepositoryProvider.overrideWithValue(repo)],
  );

  test('fatigue, zones y trend proceden de un único panel vivo', () async {
    final container = createContainer();
    addTearDown(container.dispose);

    final fatigueSub = container.listen(fatigueHistoryProvider, (_, _) {});
    final zonesSub = container.listen(volumeChartProvider, (_, _) {});
    final trendSub = container.listen(fatigueTrendProvider, (_, _) {});

    final panel = _panel(fatigueValue: 0.5, volume: 100);
    repo.controller.add(panel);
    await _flush();

    expect(repo.panelCalls, 1);
    expect(repo.weeklyCalls, 0);
    expect(repo.fatigueCalls, 0);
    expect(container.read(fatigueHistoryProvider).value, panel.fatigue);
    expect(container.read(volumeChartProvider).value, panel.zones);
    expect(container.read(fatigueTrendProvider).value, panel.trend);

    fatigueSub.close();
    zonesSub.close();
    trendSub.close();
  });

  test('una segunda emisión renueva zonas sin recrear el container', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final sub = container.listen(volumeChartProvider, (_, _) {});

    final first = _panel(fatigueValue: 0.5, volume: 100);
    repo.controller.add(first);
    await _flush();
    expect(container.read(volumeChartProvider).value, first.zones);

    final second = _panel(fatigueValue: 0.8, volume: 250);
    repo.controller.add(second);
    await _flush();

    expect(container.read(volumeChartProvider).value, second.zones);
    expect(repo.panelCalls, 1);
    expect(repo.weeklyCalls, 0);
    sub.close();
  });

  test('loading y error se propagan a las tres proyecciones', () async {
    final loadingContainer = createContainer();
    final loadingSubs = [
      loadingContainer.listen(fatigueHistoryProvider, (_, _) {}),
      loadingContainer.listen(volumeChartProvider, (_, _) {}),
      loadingContainer.listen(fatigueTrendProvider, (_, _) {}),
    ];
    await _flush();
    expect(loadingContainer.read(fatigueHistoryProvider).isLoading, isTrue);
    expect(loadingContainer.read(volumeChartProvider).isLoading, isTrue);
    expect(loadingContainer.read(fatigueTrendProvider).isLoading, isTrue);
    for (final sub in loadingSubs) {
      sub.close();
    }
    loadingContainer.dispose();

    final errorRepo = _PanelRepository(
      StreamController<FatiguePanel>.broadcast(),
      db,
    );
    addTearDown(() => errorRepo.controller.close());
    final errorContainer = ProviderContainer(
      overrides: [fatigueRepositoryProvider.overrideWithValue(errorRepo)],
    );
    addTearDown(errorContainer.dispose);
    final errorSubs = [
      errorContainer.listen(fatigueHistoryProvider, (_, _) {}),
      errorContainer.listen(volumeChartProvider, (_, _) {}),
      errorContainer.listen(fatigueTrendProvider, (_, _) {}),
    ];
    final failure = StateError('panel caído');
    errorRepo.controller.addError(failure);
    await _flush();
    expect(errorContainer.read(fatigueHistoryProvider).hasError, isTrue);
    expect(errorContainer.read(volumeChartProvider).hasError, isTrue);
    expect(errorContainer.read(fatigueTrendProvider).hasError, isTrue);
    for (final sub in errorSubs) {
      sub.close();
    }
  });

  test('invalidar el panel re-suscribe la fuente única', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final sub = container.listen(volumeChartProvider, (_, _) {});
    await _flush();
    expect(repo.panelCalls, 1);

    container.invalidate(fatiguePanelProvider);
    await _flush();

    expect(repo.panelCalls, 2);
    expect(repo.weeklyCalls, 0);
    sub.close();
  });
}
