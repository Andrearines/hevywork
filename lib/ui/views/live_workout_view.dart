import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../widgets/hevy_app_bar.dart';
import '../widgets/common/index.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../data/repositories/routine_repository.dart';
import '../../data/repositories/workout_repository.dart';
import '../../domain/previous_sets.dart';
import '../../domain/providers/notification_providers.dart';
import '../../domain/rest_timer.dart';
import '../../domain/services/notification_service.dart';
import '../../domain/services/rest_notifier.dart';
import '../../domain/units.dart';
import '../../domain/use_cases/fatigue_notifier.dart';
import '../../domain/use_cases/workout_manager.dart';
import '../../main.dart';
import '../layout/responsive_layout.dart';
import '../layout/screen_breakpoints.dart';
import '../theme/colors.dart';
import '../unit_system_scope.dart';
import '../widgets/exercise_picker.dart';
import '../widgets/exercise_reorder_sheet.dart';
import '../widgets/exercise_chips.dart';
import '../widgets/exercise_thumb.dart';
import '../views/exercise_info_view.dart';
import '../widgets/live_fatigue_section.dart';
import '../widgets/rest_pill.dart';
import '../widgets/skeleton/error_placeholder.dart';
import '../widgets/skeleton/skeleton_live_workout.dart';
import '../../domain/providers/consent_providers.dart';

typedef LogSetCallback = Future<void> Function(
  double weightKg,
  int reps,
  int rir,
  String setType,
);

typedef UpdateSetCallback = Future<void> Function(
  String setId, {
  required double weightKg,
  required int reps,
  required int rir,
  required String setType,
});

typedef SaveDraftCallback = Future<String?> Function(
  String? setId, {
  required double weightKg,
  required int reps,
  required int rir,
  required String setType,
});

typedef DeleteSetCallback = Future<void> Function(String setId);

typedef UnconfirmSetCallback = Future<void> Function(String setId);

const _setTypeLabels = {
  'warmup': 'CALENTAMIENTO',
  'normal': 'NORMAL',
  'failure': 'FALLO',
  'drop': 'DROP',
};

class LiveWorkoutView extends ConsumerStatefulWidget {
  final String workoutId;
  final RestNotificationService? restNotifier;
  final NotificationService? notificationService;
  final DateTime Function()? clock;
  final WorkoutRepository? repository;

  const LiveWorkoutView({
    super.key,
    required this.workoutId,
    this.restNotifier,
    this.notificationService,
    this.clock,
    this.repository,
  });

  @override
  ConsumerState<LiveWorkoutView> createState() => _LiveWorkoutViewState();
}

class _LiveWorkoutViewState extends ConsumerState<LiveWorkoutView>
    with WidgetsBindingObserver {
  final WorkoutManager _manager = WorkoutManager();
  late final RestNotificationService _restNotifier;
  late final Stream<Workout?> _workout;
  late final Stream<List<({WorkoutExercise item, Exercise exercise})>>
  _exercises;
  late final Stream<List<WorkoutSet>> _sets;
  late final Stream<FatiguePanel> _fatiguePanel;
  late final ValueNotifier<DateTime> _now;
  Timer? _clockTimer;
  DateTime? _startedAt;
  bool _busy = false;
  Workout? _currentWorkout;
  List<ProgressionSuggestion> _liveSuggestions = const [];
  final Set<String> _dismissedProgression = {};
  bool _suggestionsScheduled = false;
  Map<String, List<PreviousSet>> _previousByExercise =
      const <String, List<PreviousSet>>{};
  bool _previousLoaded = false;
  bool _disposed = false;
  final bool _showBack = false;
  final Set<String> _expandedExerciseIds = {};
  final Map<String, String> _heroEntryByExercise = {};
  FatigueNotifier? _fatigueNotifier;
  List<({WorkoutExercise item, Exercise exercise})> _currentEntries = const [];
  final Map<String, RestTimerPhase> _lastRestPhases = {};
  final Set<String> _managedRestKeys = {};

  // Skeleton loading state
  late final ValueNotifier<bool> _exercisesLoading = ValueNotifier(true);
  late final ValueNotifier<bool> _setsLoading = ValueNotifier(true);
  late final ValueNotifier<bool> _fatigueLoading = ValueNotifier(true);
  late final ValueNotifier<Object?> _setsError = ValueNotifier(null);
  late final ValueNotifier<Object?> _fatigueError = ValueNotifier(null);

  DateTime _timeNow() => widget.clock?.call() ?? DateTime.now();

  WorkoutRepository get _repo => widget.repository ?? workoutRepository;

  @override
  void initState() {
    super.initState();
    final notifier = widget.restNotifier;
    if (notifier != null) {
      _restNotifier = notifier;
    } else {
      _restNotifier = RestNotifier(
        consent: ref.read(consentServiceProvider),
        notificationService:
            widget.notificationService ?? ref.read(notificationServiceProvider),
      );
    }
    _now = ValueNotifier(_timeNow());
    WidgetsBinding.instance.addObserver(this);
    _workout = _repo.watchWorkout(widget.workoutId);
    _exercises = _repo.watchExercises(widget.workoutId);
    _sets = _repo.watchSets(widget.workoutId);
    _fatiguePanel = fatigueRepository.watchFatiguePanel();
    // Use FatigueNotifier con debounce para actualizar fatiga en tiempo real
    // cuando cambian las series durante el entrenamiento en vivo.
    _fatigueNotifier = FatigueNotifier(
      sources: [_sets.map((_) {})],
      recalculate: fatigueRepository.recalculate,
    );
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _now.value = _timeNow();
      _checkRestDone();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_scheduleRestNotifications());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_cancelManagedRestNotifications());
      _now.value = _timeNow();
      _checkRestDone();
    }
  }

  Future<void> _scheduleRestNotifications() async {
    final now = _timeNow();
    final hasAssociatedRest = _currentEntries.any(
      (entry) =>
          _restOfExercise(entry.item).phaseAt(now) != RestTimerPhase.idle,
    );
    for (final entry in _currentEntries) {
      final rest = _restOfExercise(entry.item);
      if (rest.phaseAt(now) != RestTimerPhase.running) continue;
      final key = entry.item.id;
      _managedRestKeys.add(key);
      await _restNotifier.scheduleAt(
        rest.endsAt!,
        timerKey: key,
        body: 'Reanuda tu sesión · ${entry.exercise.name}',
      );
    }
    if (hasAssociatedRest) return;
    final workout = _currentWorkout;
    if (workout == null) return;
    final legacy = _restOf(workout);
    if (legacy.phaseAt(now) != RestTimerPhase.running) return;
    _managedRestKeys.add(RestNotificationService.legacyKey);
    await _restNotifier.scheduleAt(legacy.endsAt!);
  }

  Future<void> _cancelManagedRestNotifications() async {
    for (final key in _managedRestKeys) {
      await _restNotifier.cancel(timerKey: key);
    }
  }

  RestTimer _restOf(Workout workout) => RestTimer(
    endsAt: workout.restEndsAt,
    pausedRemaining: workout.restPausedSeconds == null
        ? null
        : Duration(seconds: workout.restPausedSeconds!),
  );

  RestTimer _restOfExercise(WorkoutExercise item) => RestTimer(
    endsAt: item.restEndsAt,
    pausedRemaining: item.restPausedSeconds == null
        ? null
        : Duration(seconds: item.restPausedSeconds!),
  );

  /// Arranca el descanso tras una serie normal/failure/drop (RF-5 de la 002).
  /// Con [restSeconds] usa el descanso planificado de esa serie (RF-1 de la
  /// 004); si no, el del ejercicio.
  Future<void> _startRest(WorkoutExercise item, {int? restSeconds}) async {
    _restNotifier.resetAlertFlag(timerKey: item.id);
    _managedRestKeys.add(item.id);
    _managedRestKeys.add(RestNotificationService.legacyKey);
    _lastRestPhases[item.id] = RestTimerPhase.running;
    await _restNotifier.cancel(timerKey: item.id);
    await _restNotifier.cancel();
    await _repo.startRestTimer(
      workoutExerciseId: item.id,
      plannedRestSeconds: restSeconds,
      now: _timeNow(),
    );
  }

  /// Series de la última sesión terminada, por ejercicio (RF-13/RF-14 de la
  /// 008). No cambian mientras la sesión está activa: se cargan una vez.
  Future<void> _loadPrevious() async {
    final map = await _repo.previousSets(before: _startedAt!);
    if (!mounted) return;
    setState(() => _previousByExercise = map);
  }

  Future<void> _applyRest(
    DateTime now,
    RestTimer Function(RestTimer rest, DateTime now) transform,
  ) async {
    final workout = _currentWorkout;
    if (workout == null) return;
    final timer = transform(_restOf(workout), now);
    await _repo.saveRestTimer(
      widget.workoutId,
      endsAt: timer.endsAt,
      pausedRemaining: timer.pausedRemaining,
    );
  }

  void _toggleRest() {
    unawaited(_restNotifier.cancel());
    unawaited(
      _applyRest(
        _timeNow(),
        (rest, now) => rest.phaseAt(now) == RestTimerPhase.paused
            ? rest.resume(now)
            : rest.pause(now),
      ),
    );
  }

  void _adjustRest(int deltaSeconds) {
    unawaited(
      _applyRest(
        _timeNow(),
        (rest, now) => rest.adjust(Duration(seconds: deltaSeconds), now),
      ),
    );
  }

  void _skipRest() {
    _managedRestKeys.add(RestNotificationService.legacyKey);
    _lastRestPhases[RestNotificationService.legacyKey] = RestTimerPhase.idle;
    unawaited(_restNotifier.cancel());
    unawaited(_repo.saveRestTimer(widget.workoutId));
  }

  Future<void> _toggleExerciseRest(WorkoutExercise item) async {
    final now = _timeNow();
    final phase = _restOfExercise(item).phaseAt(now);
    if (phase != RestTimerPhase.running && phase != RestTimerPhase.paused) {
      return;
    }
    _managedRestKeys.add(item.id);
    await _restNotifier.cancel(timerKey: item.id);
    if (phase == RestTimerPhase.paused) {
      await _repo.resumeRestTimer(item.id, now);
    } else {
      await _repo.pauseRestTimer(item.id, now);
    }
  }

  Future<void> _adjustExerciseRest(
    WorkoutExercise item,
    int deltaSeconds,
  ) async {
    _managedRestKeys.add(item.id);
    await _repo.adjustRestTimer(
      workoutExerciseId: item.id,
      requestedDeltaSeconds: deltaSeconds,
      now: _timeNow(),
    );
    await _restNotifier.cancel(timerKey: item.id);
  }

  Future<void> _skipExerciseRest(String workoutExerciseId) async {
    _managedRestKeys.add(workoutExerciseId);
    _lastRestPhases[workoutExerciseId] = RestTimerPhase.idle;
    await _repo.skipRestTimer(workoutExerciseId);
    await _restNotifier.cancel(timerKey: workoutExerciseId);
  }

  /// Recalcula las sugerencias de progresión para el aviso en vivo (RF-3 de
  /// la 004): solo en sesiones nacidas de una rutina. Descarta las que el
  /// usuario ya ocultó en esta sesión.
  Future<void> _refreshSuggestions() async {
    final workout = _currentWorkout;
    if (workout == null || workout.routineId == null) {
      if (_liveSuggestions.isNotEmpty && mounted) {
        setState(() => _liveSuggestions = const []);
      }
      return;
    }
    final suggestions = await routineRepository.progressionSuggestions(
      widget.workoutId,
    );
    if (!mounted) return;
    setState(() {
      _liveSuggestions = [
        for (final suggestion in suggestions)
          if (!_dismissedProgression.contains(suggestion.routineExerciseId))
            suggestion,
      ];
    });
  }

  void _checkRestDone() {
    final now = _now.value;
    final itemIds = <String>{};
    for (final entry in _currentEntries) {
      final key = entry.item.id;
      itemIds.add(key);
      final phase = _restOfExercise(entry.item).phaseAt(now);
      final previouslyDone = _lastRestPhases[key] == RestTimerPhase.done;
      final isDone = phase == RestTimerPhase.done;
      if (isDone && !previouslyDone) {
        _managedRestKeys.add(key);
        unawaited(_restNotifier.cancel(timerKey: key));
        unawaited(_restNotifier.alertNow(timerKey: key));
      }
      _lastRestPhases[key] = phase;
    }
    _lastRestPhases.removeWhere(
      (key, _) =>
          key != RestNotificationService.legacyKey && !itemIds.contains(key),
    );

    final workout = _currentWorkout;
    if (workout == null) return;
    const legacyKey = RestNotificationService.legacyKey;
    final legacyPhase = _restOf(workout).phaseAt(now);
    final legacyPreviouslyDone =
        _lastRestPhases[legacyKey] == RestTimerPhase.done;
    if (legacyPhase == RestTimerPhase.done && !legacyPreviouslyDone) {
      _managedRestKeys.add(legacyKey);
      unawaited(_restNotifier.cancel());
      unawaited(_restNotifier.alertNow());
      unawaited(_repo.saveRestTimer(workout.id));
    }
    _lastRestPhases[legacyKey] = legacyPhase;
  }

  void _retrySets() {
    if (_disposed) return;
    setState(() {
      _sets = _repo.watchSets(widget.workoutId);
      _setsLoading.value = true;
      _setsError.value = null;
    });
  }

  void _retryFatigue() {
    if (_disposed) return;
    setState(() {
      _fatiguePanel = fatigueRepository.watchFatiguePanel();
      _fatigueLoading.value = true;
      _fatigueError.value = null;
    });
  }

  String _formatTime(Duration elapsed) {
    final hours = elapsed.inHours;
    final minutes = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  String _formatRest(Duration remaining) {
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// Builds the skeleton content used during loading state.
  /// This matches the 1:1 geometry of the real content.
  Widget _buildSkeletonContent() {
    return const SingleChildScrollView(
      child: SkeletonLiveWorkout(
        enabled: true,
        exerciseCount: 3,
        setCountPerExercise: 4,
        showMap: true,
        showFatiguePills: true,
        mapHeight: 150,
      ),
    );
  }

  /// Builds the actual workout content with all data loaded.
  Widget _buildWorkoutContent({
    required Workout workout,
    required List<({WorkoutExercise item, Exercise exercise})> entries,
    required AsyncSnapshot<List<WorkoutSet>> setsSnapshot,
    required AsyncSnapshot<FatiguePanel> fatigueSnap,
  }) {
    if (!setsSnapshot.hasData) {
      return _buildEmptySetsContent(workout, entries);
    }

    final sets = setsSnapshot.data!;

    // Pre-group sets by workoutExerciseId to avoid filtering in builder
    final setsByExercise = <String, List<WorkoutSet>>{};
    for (final set in sets) {
      setsByExercise.putIfAbsent(set.workoutExerciseId, () => []).add(set);
    }

    final width = MediaQuery.sizeOf(context).width;
    final isExpanded = width >= kExpandedBreakpoint;

    if (isExpanded) {
      return Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 7,
                child: CustomScrollView(
                  slivers: [
                    if (entries.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'Añade tu primer ejercicio para empezar',
                            style: TextStyle(
                              color: kOnSurfaceVariant,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(0, 12, 0, 96),
                        sliver: SliverList.builder(
                          itemCount: entries.length,
                          itemBuilder: (context, index) => _exerciseCard(
                            entry: entries[index],
                            sets:
                                setsByExercise[entries[index].item.id] ??
                                const <WorkoutSet>[],
                            isFirst: index == 0,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1, color: kSurfaceContainerHighest),
              Expanded(
                flex: 5,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _summaryStrip(workout, sets)),
                    SliverToBoxAdapter(child: _progressionStrip()),
                    _buildFatigueSectionSliver(fatigueSnap),
                    const SliverToBoxAdapter(child: SizedBox(height: 96)),
                  ],
                ),
              ),
            ],
          ),
          _restIsland(),
        ],
      );
    }

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _summaryStrip(workout, sets)),
            SliverToBoxAdapter(child: _progressionStrip()),
            _buildFatigueSectionSliver(fatigueSnap),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    'Añade tu primer ejercicio para empezar',
                    style: TextStyle(color: kOnSurfaceVariant, fontSize: 14),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 80),
                sliver: SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) => _exerciseCard(
                    entry: entries[index],
                    sets:
                        setsByExercise[entries[index].item.id] ??
                        const <WorkoutSet>[],
                    isFirst: index == 0,
                  ),
                ),
              ),
          ],
        ),
        _restIsland(),
      ],
    );
  }

  /// Builds content when sets are still loading but exercises are loaded.
  Widget _buildEmptySetsContent(
    Workout workout,
    List<({WorkoutExercise item, Exercise exercise})> entries,
  ) {
    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _summaryStrip(workout, const [])),
            SliverToBoxAdapter(child: _progressionStrip()),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text(
                    'Añade tu primer ejercicio para empezar',
                    style: TextStyle(color: kOnSurfaceVariant, fontSize: 14),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 160),
                sliver: SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) => _exerciseCard(
                    entry: entries[index],
                    sets: const <WorkoutSet>[],
                    isFirst: index == 0,
                  ),
                ),
              ),
          ],
        ),
        _restIsland(),
      ],
    );
  }

  Future<void> _openReorderSheet(Workout workout) async {
    if (_currentEntries.length < 2) return;
    final orderedIds = await showExerciseReorderSheet(
      context,
      items: [
        for (final entry in _currentEntries)
          ExerciseReorderItem(
            id: entry.item.id,
            name: entry.exercise.name,
            subtitle:
                '${entry.exercise.bodyPart} · ${entry.exercise.equipment}',
            exercise: entry.exercise,
          ),
      ],
    );
    if (orderedIds == null || !mounted) return;
    await workoutRepository.reorderExercises(workout.id, orderedIds);
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Orden guardado')));
  }

  /// Solo una tarjeta por ejercicio posee el Hero: la primera aparición, o la
  /// última miniatura pulsada. Evita tags duplicados al navegar con ejercicios
  /// repetidos en la misma sesión.
  bool _ownsHero({required String exerciseId, required String entryId}) {
    final ids = <String>[];
    for (final entry in _currentEntries) {
      if (entry.exercise.id == exerciseId) ids.add(entry.item.id);
    }
    if (ids.isEmpty) return true;
    final designated = _heroEntryByExercise[exerciseId];
    return designated != null && ids.contains(designated)
        ? designated == entryId
        : ids.first == entryId;
  }

  VoidCallback _heroSelected({
    required String exerciseId,
    required String entryId,
  }) =>
      () => setState(() => _heroEntryByExercise[exerciseId] = entryId);

  Widget _exerciseCard({
    required ({WorkoutExercise item, Exercise exercise}) entry,
    required List<WorkoutSet> sets,
    required bool isFirst,
  }) {
    final isExpanded = isFirst || _expandedExerciseIds.contains(entry.item.id);
    final hero = _ownsHero(
      exerciseId: entry.exercise.id,
      entryId: entry.item.id,
    );
    final onHeroSelected = _heroSelected(
      exerciseId: entry.exercise.id,
      entryId: entry.item.id,
    );
    if (!isExpanded) {
      return RepaintBoundary(
        child: _CollapsedExerciseCard(
          key: ValueKey('collapsed-${entry.item.id}'),
          item: entry.item,
          exercise: entry.exercise,
          sets: sets,
          hero: hero,
          onHeroSelected: onHeroSelected,
          onTap: () => setState(() => _expandedExerciseIds.add(entry.item.id)),
        ),
      );
    }
    return RepaintBoundary(
      child: _ExerciseCard(
        key: ValueKey(entry.item.id),
        item: entry.item,
        exercise: entry.exercise,
        sets: sets,
        hero: hero,
        onHeroSelected: onHeroSelected,
        manager: _manager,
        restModule: ValueListenableBuilder<DateTime>(
          valueListenable: _now,
          builder: (context, now, _) {
            final rest = _restOfExercise(entry.item);
            if (rest.phaseAt(now) == RestTimerPhase.idle) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: RestTimerPill(
                key: ValueKey('rest-${entry.item.id}'),
                rest: rest,
                now: _now,
                exerciseName: entry.exercise.name,
                workoutExerciseId: entry.item.id,
                onAdjust: (delta) => _adjustExerciseRest(entry.item, delta),
                onToggle: () => _toggleExerciseRest(entry.item),
                onSkip: () => _skipExerciseRest(entry.item.id),
              ),
            );
          },
        ),
        onLogSet: (weightKg, reps, rir, setType) async {
          await _repo.logSet(
            workoutExerciseId: entry.item.id,
            weightKg: weightKg,
            reps: reps,
            rir: rir,
            setType: setType,
          );
          if (setType != 'warmup') {
            await _startRest(entry.item);
          }
          await _refreshSuggestions();
        },
        onUpdateSet:
            (
              setId, {
              required weightKg,
              required reps,
              required rir,
              required setType,
            }) async {
              final updated = await _repo.updateSet(
                setId: setId,
                weightKg: weightKg,
                reps: reps,
                rir: rir,
                setType: setType,
                completed: true,
              );
              if (setType != 'warmup') {
                await _startRest(entry.item, restSeconds: updated.restSeconds);
              }
              await _refreshSuggestions();
            },
        onSaveDraftSet:
            (
              setId, {
              required weightKg,
              required reps,
              required rir,
              required setType,
            }) async {
              if (setId != null) {
                await _repo.updateSet(
                  setId: setId,
                  weightKg: weightKg,
                  reps: reps,
                  rir: rir,
                  setType: setType,
                );
                return null;
              }
              final created = await _repo.logSet(
                workoutExerciseId: entry.item.id,
                weightKg: weightKg,
                reps: reps,
                rir: rir,
                setType: setType,
                completed: false,
              );
              return created.id;
            },
        onUnconfirmSet: (setId) async {
          await _repo.setSetCompleted(setId, false);
          await _refreshSuggestions();
        },
        onDeleteSet: (setId) async {
          final confirmed = await _confirmDeleteSet();
          if (!confirmed) return;
          try {
            await _repo.deleteSet(setId);
          } on SessionNotEditableException catch (error) {
            if (!mounted) return;
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(SnackBar(content: Text(error.message)));
            return;
          }
          await _refreshSuggestions();
        },
        onReplaceExercise: () => _replaceExercise(entry.item.id),
        onDeleteExercise: () => _removeExercise(entry.item.id),
        previous:
            _previousByExercise[entry.item.exerciseId] ?? const <PreviousSet>[],
        onCollapse: isFirst
            ? null
            : () => setState(() => _expandedExerciseIds.remove(entry.item.id)),
      ),
    );
  }

  ({RestTimer rest, String name, String? itemId})? _earliestRest(DateTime now) {
    ({RestTimer rest, String name, String? itemId})? best;
    Duration? bestRemaining;
    void consider(RestTimer rest, String name, String? itemId) {
      final phase = rest.phaseAt(now);
      if (phase == RestTimerPhase.idle) return;
      final remaining = rest.remainingAt(now);
      final currentBest = bestRemaining;
      if (currentBest == null || remaining < currentBest) {
        bestRemaining = remaining;
        best = (rest: rest, name: name, itemId: itemId);
      }
    }

    for (final entry in _currentEntries) {
      consider(_restOfExercise(entry.item), entry.exercise.name, entry.item.id);
    }
    final workout = _currentWorkout;
    if (workout != null) {
      consider(_restOf(workout), 'Sesión', null);
    }
    return best;
  }

  Widget _restIsland() {
    return ValueListenableBuilder<DateTime>(
      valueListenable: _now,
      builder: (context, now, _) {
        final active = _earliestRest(now);
        if (active == null) return const SizedBox.shrink();
        final itemId = active.itemId;
        WorkoutExercise? item;
        if (itemId != null) {
          for (final entry in _currentEntries) {
            if (entry.item.id == itemId) {
              item = entry.item;
              break;
            }
          }
        }
        return Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _RestIsland(
                    rest: active.rest,
                    now: _now,
                    exerciseName: active.name,
                    onAdjust: (delta) => item == null
                        ? _adjustRest(delta)
                        : _adjustExerciseRest(item, delta),
                    onToggle: () => item == null
                        ? _toggleRest()
                        : _toggleExerciseRest(item),
                    onSkip: () => itemId == null
                        ? _skipRest()
                        : _skipExerciseRest(itemId),
                  ),
                  const SizedBox(height: 8),
                  RestPill(
                    rest: _currentWorkout == null
                        ? const RestTimer()
                        : _restOf(_currentWorkout!),
                    now: _now,
                    onAdjustThirty: () => _adjustRest(30),
                    formatRest: _formatRest,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Builds the fatigue section as a sliver.
  Widget _buildFatigueSectionSliver(AsyncSnapshot<FatiguePanel> fatigueSnap) {
    if (fatigueSnap.hasError) {
      return SliverToBoxAdapter(
        child: LiveFatigueSection(
          error: fatigueSnap.error,
          onRetry: _retryFatigue,
        ),
      );
    }
    if (!fatigueSnap.hasData) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return SliverToBoxAdapter(
      child: LiveFatigueSection(
        panel: fatigueSnap.data,
        onPanelChanged: (panel) {},
        showBack: _showBack,
      ),
    );
  }

  @override
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Workout?>(
      stream: _workout,

      builder: (context, workoutSnapshot) {
        if (workoutSnapshot.connectionState == ConnectionState.waiting ||
            workoutSnapshot.connectionState == ConnectionState.none) {
          return Scaffold(
            backgroundColor: kSurface,
            body: _buildSkeletonContent(),
          );
        }

        final workout = workoutSnapshot.data;

        if (workout == null) {
          return Scaffold(
            backgroundColor: kSurface,

            body: Center(
              child: Text(
                'Sesión no encontrada',

                style: TextStyle(color: kOnSurfaceVariant, fontSize: 14),
              ),
            ),
          );
        }

        _startedAt = workout.startedAt;

        _currentWorkout = workout;

        if (!_previousLoaded) {
          _previousLoaded = true;

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_disposed) return;

            _loadPrevious();
          });
        }

        if (!_suggestionsScheduled) {
          _suggestionsScheduled = true;

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_disposed) return;

            _refreshSuggestions();
          });
        }

        return Scaffold(
          backgroundColor: kSurface,
          extendBodyBehindAppBar: true,
          appBar: hevySecondaryAppBar(
            context,
            title: 'Entrenar',
            actions: [
              if (_currentEntries.length >= 2)
                IconButton(
                  key: const Key('live-reorder-exercises'),
                  tooltip: 'Ordenar ejercicios',
                  onPressed: () => _openReorderSheet(workout),
                  icon: const Icon(
                    Icons.swap_vert,
                    size: 22,
                    color: kOnSurface,
                  ),
                ),
            ],
          ),
          body: Padding(
            padding: hevyAppBarTopPadding(context),
            child: ResponsiveContainer(
              mode: ResponsiveWidthMode.workspace,
              child: StreamBuilder<
                  List<({WorkoutExercise item, Exercise exercise})>
                >(
                  stream: _exercises,

                  builder: (context, exercisesSnapshot) {
                    // Update exercises loading state

                    final exercisesLoading =
                        exercisesSnapshot.connectionState ==
                            ConnectionState.waiting ||
                        exercisesSnapshot.connectionState ==
                            ConnectionState.none;

                    if (_exercisesLoading.value != exercisesLoading) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!_disposed) {
                          _exercisesLoading.value = exercisesLoading;
                        }
                      });
                    }

                    if (!exercisesSnapshot.hasData) {
                      // Build skeleton content for cross-fade

                      return _buildSkeletonContent();
                    }

                    final entries = exercisesSnapshot.data!;

                    _currentEntries = entries;

                    return StreamBuilder<List<WorkoutSet>>(
                      stream: _sets,

                      builder: (context, setsSnapshot) {
                        // Update sets loading state

                        final setsLoading =
                            setsSnapshot.connectionState ==
                                ConnectionState.waiting ||
                            setsSnapshot.connectionState ==
                                ConnectionState.none;

                        if (_setsLoading.value != setsLoading) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!_disposed) _setsLoading.value = setsLoading;
                          });
                        }

                        if (setsSnapshot.hasError) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!_disposed)
                              _setsError.value = setsSnapshot.error;
                          });
                        }

                        return StreamBuilder<FatiguePanel>(
                          stream: _fatiguePanel,

                          builder: (context, fatigueSnap) {
                            // Update fatigue loading state

                            final fatigueLoading =
                                fatigueSnap.connectionState ==
                                    ConnectionState.waiting ||
                                fatigueSnap.connectionState ==
                                    ConnectionState.none;

                            if (_fatigueLoading.value != fatigueLoading) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!_disposed) {
                                  _fatigueLoading.value = fatigueLoading;
                                }
                              });
                            }

                            if (fatigueSnap.hasError) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!_disposed) {
                                  _fatigueError.value = fatigueSnap.error;
                                }
                              });
                            }

                            if (setsLoading || fatigueLoading) {
                              return _buildSkeletonContent();
                            }

                            if (setsSnapshot.hasError || fatigueSnap.hasError) {
                              return ErrorPlaceholder(
                                message: 'Error cargando la sesión',

                                onRetry: setsSnapshot.hasError
                                    ? _retrySets
                                    : _retryFatigue,
                              );
                            }

                            return _buildWorkoutContent(
                              workout: workout,

                              entries: entries,

                              setsSnapshot: setsSnapshot,

                              fatigueSnap: fatigueSnap,
                            );
                          },
                        );
                      },
                    );
                  },
                ),
            ),
          ),
        );
      },
    );
  }

  /// Tarjeta de sesión (RF-12/RF-16 de la 008): label, título, cronómetro en
  /// píldora, métricas, módulo de descanso cuando está activo y acciones.
  Widget _summaryStrip(Workout workout, List<WorkoutSet> sets) {
    final theme = Theme.of(context);
    final unitSystem = UnitSystemScope.of(context);
    final weightUnit = weightUnitOf(unitSystem);
    final volume = _manager.computeVolume(sets);
    final completed = sets.where((set) => set.completed).length;

    double? topE1RM;
    for (final set in sets.where((set) => set.completed)) {
      final e1RM = _manager.calculateE1RM(set.weightKg, set.reps, set.rir ?? 0);
      if (e1RM != null && (topE1RM == null || e1RM > topE1RM)) {
        topE1RM = e1RM;
      }
    }

    final rest = _restOf(workout);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kSurfaceContainerHighest),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SESIÓN EN CURSO',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: kOnSurfaceVariant,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      workout.name ?? 'Sesión libre',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: kOnSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ValueListenableBuilder<DateTime>(
                valueListenable: _now,
                builder: (context, now, _) => _timerPill(theme, now),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _metric(
                theme,
                'VOLUMEN',
                formatWeightKg(volume, unitSystem),
                weightUnit,
              ),
              _metric(theme, 'SERIES', '$completed', null),
              _metric(
                theme,
                '1RM MAX',
                topE1RM == null ? '—' : formatWeightKg(topE1RM, unitSystem),
                topE1RM == null ? null : weightUnit,
              ),
            ],
          ),
          ValueListenableBuilder<DateTime>(
            valueListenable: _now,
            builder: (context, now, _) {
              final restPhase = rest.phaseAt(now);
              final showRestModule =
                  restPhase == RestTimerPhase.running ||
                  restPhase == RestTimerPhase.paused;
              if (!showRestModule) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  _restModule(rest, theme, now),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          _sessionActions(sets),
        ],
      ),
    );
  }

  /// Cronómetro de la sesión en píldora con icono pulsante (mockup de
  /// registro en vivo).
  Widget _timerPill(ThemeData theme, DateTime now) {
    final pingOn = now.millisecondsSinceEpoch ~/ 1000 % 2 == 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: kSurfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedOpacity(
            duration: const Duration(milliseconds: 450),
            opacity: pingOn ? 1 : 0.35,
            child: const Icon(
              Icons.timer_outlined,
              size: 16,
              color: kOnSurface,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _formatTime(_elapsedAt(now)),
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 16,
              color: kOnSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Duration _elapsedAt(DateTime now) =>
      _startedAt == null ? Duration.zero : now.difference(_startedAt!);

  /// Módulo de descanso dentro de la tarjeta de sesión (RF-16 de la 008):
  /// contador con ajuste ±15 s, +30 s, pausa y salto.
  Widget _restModule(
    RestTimer rest,
    ThemeData theme,
    DateTime now, {
    String? exerciseName,
    String? workoutExerciseId,
    void Function(int deltaSeconds)? onAdjust,
    VoidCallback? onToggle,
    VoidCallback? onSkip,
  }) {
    final phase = rest.phaseAt(now);
    final paused = phase == RestTimerPhase.paused;
    final done = phase == RestTimerPhase.done;
    final suffix = workoutExerciseId == null ? '' : '-$workoutExerciseId';
    final adjust = onAdjust ?? _adjustRest;
    final toggle = onToggle ?? _toggleRest;
    final skip = onSkip ?? _skipRest;
    final title = done ? 'LISTO' : 'DESCANSO';
    final label = exerciseName == null ? title : '$title · $exerciseName';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSurfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                done
                    ? Icons.check_circle_outline_rounded
                    : Icons.hourglass_bottom_rounded,
                size: 20,
                color: kSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 10,
                        color: kOnSurfaceVariant,
                        letterSpacing: 0.6,
                      ),
                    ),
                    if (paused)
                      Text(
                        'EN PAUSA',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: kSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _formatRest(rest.remainingAt(now)),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 16,
                  color: done ? kPrimary : kOnSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (done)
            Align(
              alignment: Alignment.centerRight,
              child: _restAction(
                icon: Icons.close_rounded,
                tooltip: 'Quitar aviso',
                key: Key('rest-clear$suffix'),
                onTap: skip,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _restAction(
                  icon: Icons.remove_rounded,
                  tooltip: 'Ajustar −15 s',
                  key: Key('rest-minus$suffix'),
                  onTap: () => adjust(-15),
                ),
                _restAction(
                  icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  tooltip: paused ? 'Reanudar descanso' : 'Pausar descanso',
                  key: Key('rest-pause$suffix'),
                  onTap: toggle,
                ),
                _restAction(
                  icon: Icons.add_rounded,
                  tooltip: 'Ajustar +15 s',
                  key: Key('rest-plus$suffix'),
                  onTap: () => adjust(15),
                ),
                Tooltip(
                  message: 'Ajustar +30 s',
                  child: Material(
                    color: kSurfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: Key('rest-card-add30$suffix'),
                      onTap: () => adjust(30),
                      child: SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Center(
                            child: Text(
                              '+30 s',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 12,
                                color: kOnSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _restAction(
                  icon: Icons.skip_next_rounded,
                  tooltip: 'Saltar descanso',
                  key: Key('rest-skip$suffix'),
                  onTap: skip,
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Aviso en vivo de progresión (RF-3 de la 004): aparece al cumplirse las
  /// series objetivo de un ejercicio de la rutina en la sesión en curso.
  /// Muestra un único banner resumen con contador; «Entendido» descarta todos.
  Widget _progressionStrip() {
    final unitSystem = UnitSystemScope.of(context);
    if (_liveSuggestions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final count = _liveSuggestions.length;
    final first = _liveSuggestions.first;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: const BoxDecoration(
        color: kSurfaceContainer,
        border: Border(bottom: BorderSide(color: kSurfaceContainerHighest)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.trending_up, size: 18, color: kPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              count == 1
                  ? '${first.exerciseName}: objetivo cumplido, '
                        'podrás subir a '
                        '${formatWeightKg(first.sets.last.suggestedWeightKg, unitSystem)} '
                        '${weightUnitOf(unitSystem)} '
                        'al terminar la sesión'
                  : '$count ejercicios cumplieron el objetivo. '
                        'Podrás subir el peso al terminar.',
              style: theme.textTheme.bodySmall?.copyWith(color: kOnSurface),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: _dismissAllLiveProgression,
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  void _dismissAllLiveProgression() {
    setState(() {
      for (final suggestion in _liveSuggestions) {
        _dismissedProgression.add(suggestion.routineExerciseId);
      }
      _liveSuggestions = const [];
    });
  }

  Widget _restAction({
    required IconData icon,
    required String tooltip,
    required Key key,
    required VoidCallback onTap,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: kOnSurfaceVariant),
      visualDensity: VisualDensity.standard,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      style: IconButton.styleFrom(
        backgroundColor: kSurfaceContainerHighest,
        shape: const StadiumBorder(),
      ),
    );
  }

  Widget _metric(ThemeData theme, String label, String value, String? unit) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: kOnSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: kPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: theme.textTheme.bodySmall?.copyWith(color: kSecondary),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Lista de ejercicios: el primero va expandido (ejercicio activo) y los
  /// siguientes colapsados con su objetivo, expansibles al tocar (mockup de
  /// registro en vivo).

  /// Acciones de la sesión dentro de la tarjeta (mockup de registro en vivo):
  /// deshacer, añadir ejercicio y terminar.
  Widget _sessionActions(List<WorkoutSet> sets) {
    final canUndo = sets.any((set) => set.completed);
    final outlinedStyle = OutlinedButton.styleFrom(
      backgroundColor: kSurfaceContainerHigh,
      foregroundColor: kOnSurface,
      disabledBackgroundColor: kSurfaceContainerHigh,
      disabledForegroundColor: kOnSurfaceVariant,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      textStyle: const TextStyle(
        fontFamily: 'Geist',
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );

    final undoButton = SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: canUndo ? _undoLastSet : null,
        style: outlinedStyle,
        icon: const Icon(Icons.undo, size: 20),
        label: const Text('Deshacer'),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: canUndo
                  ? undoButton
                  : Tooltip(message: 'Nada que deshacer', child: undoButton),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: _openPicker,
                  style: outlinedStyle,
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Añadir ejercicio'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _busy ? null : () => _finish(sets),
            icon: const Icon(Icons.check_circle_outline, size: 20),
            label: const Text('Terminar'),
          ),
        ),
      ],
    );
  }

  Future<void> _undoLastSet() async {
    try {
      await _repo.undoLastSet(widget.workoutId);
      await _refreshSuggestions();
    } on SessionNotEditableException catch (error) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<Exercise?> _pickExercise() {
    return showModalBottomSheet<Exercise>(
      context: context,
      backgroundColor: kSurfaceContainer,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: kSurfaceContainerHighest),
      ),
      builder: (context) => const ExercisePicker(),
    );
  }

  Future<void> _openPicker() async {
    final selected = await _pickExercise();
    if (selected == null || !mounted) return;
    await _repo.addExercise(
      workoutId: widget.workoutId,
      exerciseId: selected.id,
    );
  }

  /// Reemplaza un ejercicio en curso: se descartan sus series y se empieza de
  /// cero con el nuevo (RF-3 de la 002).
  Future<void> _replaceExercise(String workoutExerciseId) async {
    final selected = await _pickExercise();
    if (selected == null || !mounted) return;
    await _repo.replaceExercise(
      workoutExerciseId: workoutExerciseId,
      exerciseId: selected.id,
    );
    _lastRestPhases[workoutExerciseId] = RestTimerPhase.idle;
    await _restNotifier.cancel(timerKey: workoutExerciseId);
    if (!mounted) return;
    await _refreshSuggestions();
  }

  /// Quita un ejercicio en curso con sus series (RF-2 de la 002).
  Future<void> _removeExercise(String workoutExerciseId) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: kSurfaceContainer,
            surfaceTintColor: Colors.transparent,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
              side: BorderSide(color: kSurfaceContainerHighest),
            ),
            title: const Text(
              'Quitar ejercicio',
              style: TextStyle(
                fontFamily: 'SpaceGrotesk',
                fontSize: 20,
                fontWeight: FontWeight.w500,
                color: kOnSurface,
              ),
            ),
            content: const Text(
              'Se borrarán sus series de esta sesión.',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 14,
                height: 1.4,
                color: kOnSurfaceVariant,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: TextButton.styleFrom(foregroundColor: kError),
                child: const Text('Quitar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    await _repo.removeExercise(workoutExerciseId);
    _lastRestPhases.remove(workoutExerciseId);
    await _restNotifier.cancel(timerKey: workoutExerciseId);
    if (!mounted) return;
    await _refreshSuggestions();
  }

  /// Confirma el borrado de una serie en vivo (RF-1 de la 002).
  Future<bool> _confirmDeleteSet() async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: kSurfaceContainer,
            surfaceTintColor: Colors.transparent,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
              side: BorderSide(color: kSurfaceContainerHighest),
            ),
            title: const Text(
              'Eliminar serie',
              style: TextStyle(
                fontFamily: 'SpaceGrotesk',
                fontSize: 20,
                fontWeight: FontWeight.w500,
                color: kOnSurface,
              ),
            ),
            content: const Text(
              'Se quitará esta serie de la sesión.',
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 14,
                height: 1.4,
                color: kOnSurfaceVariant,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: TextButton.styleFrom(foregroundColor: kError),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _finish(List<WorkoutSet> sets) async {
    final completed = sets.where((set) => set.completed).length;
    if (completed == 0) {
      final discard =
          await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: kSurfaceContainer,
              surfaceTintColor: Colors.transparent,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(16)),
                side: BorderSide(color: kSurfaceContainerHighest),
              ),
              title: const Text(
                'Sesión sin series',
                style: TextStyle(
                  fontFamily: 'SpaceGrotesk',
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  color: kOnSurface,
                ),
              ),
              content: const Text(
                'No has completado ninguna serie. La sesión se eliminará.',
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  height: 1.4,
                  color: kOnSurfaceVariant,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancelar'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  style: TextButton.styleFrom(foregroundColor: kError),
                  child: const Text('Descartar'),
                ),
              ],
            ),
          ) ??
          false;
      if (!discard || !mounted) return;
    }

    setState(() => _busy = true);
    final saved = await _repo.finishWorkout(widget.workoutId);
    if (!mounted) return;

    final discarded = completed == 0;
    var achievedCount = 0;
    if (saved) {
      // RF-6 de la 007: al cerrar la sesión el mapa de fatiga se recalcula.
      if (mounted) await fatigueRepository.recalculate();
      if (mounted) achievedCount = (await goalRepository.recalculate()).length;
      if (!mounted) return;
      // RF-3/RF-4 de la 004: al cerrar una sesión nacida de una rutina se
      // evalúan los objetivos y se sugieren los pesos de la próxima instancia.
      final suggestions = await routineRepository.progressionSuggestions(
        widget.workoutId,
      );
      // La rutina adopta lo que de verdad se registró, serie a serie.
      await routineRepository.persistSessionValues(widget.workoutId);
      if (suggestions.isNotEmpty && mounted) {
        await showModalBottomSheet<void>(
          context: context,
          backgroundColor: kSurfaceContainer,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            side: BorderSide(color: kSurfaceContainerHighest),
          ),
          builder: (context) => _ProgressionSheet(
            suggestions: suggestions,
            onApply: (routineSetId, weightKg) =>
                routineRepository.applyProgressedWeight(routineSetId, weightKg),
          ),
        );
      }
      if (!mounted) return;
    }

    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    String finishMessage;
    if (discarded) {
      finishMessage = 'Sesión vacía descartada';
    } else if (achievedCount == 0) {
      finishMessage = 'Sesión terminada';
    } else if (achievedCount == 1) {
      finishMessage = 'Sesión terminada · ¡Meta lograda!';
    } else {
      finishMessage = 'Sesión terminada · ¡$achievedCount metas logradas!';
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(finishMessage)));
  }

  @override
  void dispose() {
    _disposed = true;
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _fatigueNotifier?.cancel();
    _fatigueNotifier = null;
    _now.dispose();
    _exercisesLoading.dispose();
    _setsLoading.dispose();
    _fatigueLoading.dispose();
    _setsError.dispose();
    _fatigueError.dispose();
    super.dispose();
  }
}

Widget _nameHero({
  required String tag,
  required bool enabled,
  required Widget child,
}) => enabled ? ExerciseHero(tag: tag, child: child) : child;

class _ExerciseCard extends StatefulWidget {
  final WorkoutExercise item;
  final Exercise exercise;
  final List<WorkoutSet> sets;
  final WorkoutManager manager;
  final Widget restModule;
  final LogSetCallback onLogSet;
  final UpdateSetCallback onUpdateSet;
  final SaveDraftCallback onSaveDraftSet;
  final UnconfirmSetCallback onUnconfirmSet;
  final DeleteSetCallback onDeleteSet;
  final Future<void> Function() onReplaceExercise;
  final Future<void> Function() onDeleteExercise;
  final List<PreviousSet> previous;
  final VoidCallback? onCollapse;
  final bool hero;
  final VoidCallback onHeroSelected;

  const _ExerciseCard({
    super.key,
    required this.item,
    required this.exercise,
    required this.sets,
    required this.hero,
    required this.onHeroSelected,
    required this.manager,
    required this.restModule,
    required this.onLogSet,
    required this.onUpdateSet,
    required this.onSaveDraftSet,
    required this.onUnconfirmSet,
    required this.onDeleteSet,
    required this.onReplaceExercise,
    required this.onDeleteExercise,
    required this.previous,
    this.onCollapse,
  });

  @override
  State<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<_ExerciseCard>
    with AutomaticKeepAliveClientMixin {
  String _setType = 'normal';
  final Set<String> _newRowDraftIds = {};

  @override
  bool get wantKeepAlive => true;

  double? get _bestE1RM {
    double? best;
    for (final set in widget.sets.where((set) => set.completed)) {
      final e1RM = widget.manager.calculateE1RM(
        set.weightKg,
        set.reps,
        set.rir ?? 0,
      );
      if (e1RM != null && (best == null || e1RM > best)) {
        best = e1RM;
      }
    }
    return best;
  }

  /// Última serie de la sesión anterior para el número de serie dado: la
  /// fila 1 se compara con la serie 1, la 2 con la 2 y el resto con la
  /// última disponible (RF-14 de la 008).
  PreviousSet? _prevAt(int index) {
    final previous = widget.previous;
    if (previous.isEmpty) return null;
    if (index <= previous.length) return previous[index - 1];
    return previous.last;
  }

  Widget _previousPill(PreviousSet prev) {
    final theme = Theme.of(context);
    final unitSystem = UnitSystemScope.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: kSurfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.history, size: 16, color: kSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Sesión previa: ',
                    style: TextStyle(color: kOnSurfaceVariant),
                  ),
                  TextSpan(
                    text:
                        '${formatWeightKg(prev.weightKg, unitSystem)} '
                        '${weightUnitOf(unitSystem)} × ${prev.reps} reps',
                    style: const TextStyle(
                      color: kPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  TextSpan(
                    text: ' (@ RIR ${prev.rir})',
                    style: const TextStyle(color: kSecondary, fontSize: 12),
                  ),
                ],
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: kOnSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final unitSystem = UnitSystemScope.of(context);
    final bestE1RM = _bestE1RM;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kSurfaceContainerHighest),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                key: Key('open-exercise-${widget.item.id}'),
                onTap: () {
                  widget.onHeroSelected();
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ExerciseInfoView(
                        exercise: widget.exercise,
                        database: localDb,
                        workoutRepository: workoutRepository,
                      ),
                    ),
                  );
                },
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: ExerciseThumb(
                      exercise: widget.exercise,
                      size: 44,
                      hero: widget.hero,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExerciseChips(exercise: widget.exercise),
                    const SizedBox(height: 8),
                    _nameHero(
                      tag: exerciseHeroNameTag(widget.exercise.id),
                      enabled: widget.hero,
                      child: Text(
                        widget.exercise.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: kOnSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '1RM ESTIMADO ${bestE1RM == null ? '—' : '${formatWeightKg(bestE1RM, unitSystem)} ${weightUnitOf(unitSystem)}'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: kOnSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (widget.onCollapse != null)
                IconButton(
                  key: Key('collapse-${widget.item.id}'),
                  tooltip: 'Colapsar ejercicio',
                  onPressed: widget.onCollapse,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: const Icon(
                    Icons.expand_less,
                    size: 22,
                    color: kOnSurfaceVariant,
                  ),
                ),
              PopupMenuButton<String>(
                key: Key('exercise-menu-${widget.item.id}'),
                tooltip: 'Opciones del ejercicio',
                icon: const Icon(
                  Icons.more_vert,
                  size: 20,
                  color: kOnSurfaceVariant,
                ),
                onSelected: (value) {
                  if (value == 'replace') {
                    widget.onReplaceExercise();
                  } else if (value == 'delete') {
                    widget.onDeleteExercise();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'replace', child: Text('Reemplazar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                ],
              ),
            ],
          ),
          widget.restModule,
          if (widget.previous.isNotEmpty) ...[
            const SizedBox(height: 8),
            _previousPill(widget.previous.last),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final type in _setTypeLabels.keys)
                ChoiceChip(
                  label: Text(_setTypeLabels[type]!),
                  selected: _setType == type,
                  onSelected: (_) => setState(() => _setType = type),
                  showCheckmark: false,
                  selectedColor: kSurfaceContainerHighest,
                  backgroundColor: kSurfaceContainerLow,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: _setType == type ? kPrimary : kOnSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _setTable(),
        ],
      ),
    );
  }

  Widget _setTable() {
    final theme = Theme.of(context);
    final headerStyle = theme.textTheme.labelMedium?.copyWith(
      color: kOnSurfaceVariant,
      letterSpacing: 0.66,
    );
    final visibleSets = widget.sets
        .where((set) => set.completed || !_newRowDraftIds.contains(set.id))
        .toList();

    return Column(
      children: [
        SizedBox(
          height: 28,
          child: Row(
            children: [
              SizedBox(width: 24, child: Text('SET', style: headerStyle)),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: Text(
                  'PREVIO',
                  style: headerStyle,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: Text(
                  weightUnitOf(UnitSystemScope.of(context)).toUpperCase(),
                  style: headerStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: Text(
                  'REPS',
                  style: headerStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: Text(
                  'RIR',
                  style: headerStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 32,
                child: Text(
                  'OK',
                  style: headerStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 32),
            ],
          ),
        ),
        for (final set in visibleSets)
          _EditableSetRow(
            key: ValueKey('set-${set.id}'),
            rowId: set.id,
            set: set,
            number: set.orderIndex,
            previous: _prevAt(set.orderIndex),
            onConfirm: (weightKg, reps, rir) async {
              await widget.onUpdateSet(
                set.id,
                weightKg: weightKg,
                reps: reps,
                rir: rir,
                setType: set.setType,
              );
            },
            onSaveDraft: (setId, weightKg, reps, rir) => widget.onSaveDraftSet(
              setId,
              weightKg: weightKg,
              reps: reps,
              rir: rir,
              setType: set.setType,
            ),
            onUnconfirm: () => widget.onUnconfirmSet(set.id),
            onDelete: () => widget.onDeleteSet(set.id),
          ),
        _EditableSetRow(
          key: ValueKey('new-${widget.item.id}'),
          rowId: widget.item.id,
          set: null,
          number: visibleSets.length + 1,
          previous: _prevAt(visibleSets.length + 1),
          onConfirm: (weightKg, reps, rir) =>
              widget.onLogSet(weightKg, reps, rir, _setType),
          onConfirmDraft: (setId, weightKg, reps, rir) => widget.onUpdateSet(
            setId,
            weightKg: weightKg,
            reps: reps,
            rir: rir,
            setType: _setType,
          ),
          onSaveDraft: (setId, weightKg, reps, rir) => widget.onSaveDraftSet(
            setId,
            weightKg: weightKg,
            reps: reps,
            rir: rir,
            setType: _setType,
          ),
          onDraftCreated: (id) {
            if (!mounted) return;
            setState(() => _newRowDraftIds.add(id));
          },
          onDraftFinalized: (id) {
            if (!mounted) return;
            setState(() => _newRowDraftIds.remove(id));
          },
          onUnconfirm: () async {},
        ),
      ],
    );
  }
}

/// Ejercicio colapsado (mockup de registro en vivo): chips, título y píldora
/// con las series programadas y el objetivo RIR; al tocar se expande.
class _CollapsedExerciseCard extends StatelessWidget {
  final WorkoutExercise item;
  final Exercise exercise;
  final List<WorkoutSet> sets;
  final bool hero;
  final VoidCallback onHeroSelected;
  final VoidCallback onTap;

  const _CollapsedExerciseCard({
    super.key,
    required this.item,
    required this.exercise,
    required this.sets,
    required this.hero,
    required this.onHeroSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Wrap in RepaintBoundary to isolate repaints
    return RepaintBoundary(
      child: _CollapsedExerciseCardContent(
        item: item,
        exercise: exercise,
        sets: sets,
        hero: hero,
        onHeroSelected: onHeroSelected,
        onTap: onTap,
      ),
    );
  }
}

class _CollapsedExerciseCardContent extends StatelessWidget {
  final WorkoutExercise item;
  final Exercise exercise;
  final List<WorkoutSet> sets;
  final bool hero;
  final VoidCallback onHeroSelected;
  final VoidCallback onTap;

  const _CollapsedExerciseCardContent({
    required this.item,
    required this.exercise,
    required this.sets,
    required this.hero,
    required this.onHeroSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final planned = item.targetSets ?? sets.length;

    // Objetivo RIR: el planificado del ejercicio o, si no lo trae, el rango
    // de las series pendientes.
    int? minRir;
    int? maxRir;
    if (item.targetRir != null) {
      minRir = item.targetRir;
      maxRir = item.targetRir;
    } else {
      for (final set in sets) {
        if (set.completed || set.rir == null) continue;
        minRir = (minRir == null || set.rir! < minRir) ? set.rir : minRir;
        maxRir = (maxRir == null || set.rir! > maxRir) ? set.rir : maxRir;
      }
    }
    final objetivo = minRir == null
        ? null
        : minRir == maxRir
        ? 'RIR $minRir'
        : 'RIR $minRir-$maxRir';

    return GestureDetector(
      key: Key('expand-${item.id}'),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kSurfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kSurfaceContainerHighest),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  key: Key('open-exercise-${item.id}'),
                  onTap: () {
                    onHeroSelected();
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ExerciseInfoView(
                          exercise: exercise,
                          database: localDb,
                          workoutRepository: workoutRepository,
                        ),
                      ),
                    );
                  },
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: ExerciseThumb(
                        exercise: exercise,
                        size: 44,
                        hero: hero,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExerciseChips(exercise: exercise),
                      const SizedBox(height: 8),
                      _nameHero(
                        tag: exerciseHeroNameTag(exercise.id),
                        enabled: hero,
                        child: Text(
                          exercise.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: kOnSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.expand_more,
                  size: 22,
                  color: kOnSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: kSurfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.checklist_rounded,
                    size: 16,
                    color: kOnSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      planned == 0
                          ? 'Sin series todavía'
                          : planned == 1
                          ? '1 serie programada'
                          : '$planned series programadas',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: kOnSurfaceVariant,
                      ),
                    ),
                  ),
                  if (objetivo != null) ...[
                    Text(
                      'OBJETIVO',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 10,
                        color: kOnSurfaceVariant,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      objetivo,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: kPrimary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila editable de la tabla de series en vivo (RF-1 de la 002): KG, REPS y
/// RIR se editan en línea y un checklist confirma la serie. Desmarcarla la
/// deja pendiente; la fila nueva añade una serie al marcar el check.
class _EditableSetRow extends StatefulWidget {
  final String rowId;
  final WorkoutSet? set;
  final int number;
  final PreviousSet? previous;
  final Future<void> Function(double weightKg, int reps, int rir) onConfirm;
  final Future<void> Function(String setId, double weightKg, int reps, int rir)?
  onConfirmDraft;
  final Future<String?> Function(
    String? setId,
    double weightKg,
    int reps,
    int rir,
  )?
  onSaveDraft;
  final ValueChanged<String>? onDraftCreated;
  final ValueChanged<String>? onDraftFinalized;
  final Future<void> Function() onUnconfirm;
  final Future<void> Function()? onDelete;

  const _EditableSetRow({
    super.key,
    required this.rowId,
    required this.set,
    required this.number,
    required this.previous,
    required this.onConfirm,
    this.onConfirmDraft,
    this.onSaveDraft,
    this.onDraftCreated,
    this.onDraftFinalized,
    required this.onUnconfirm,
    this.onDelete,
  });

  @override
  State<_EditableSetRow> createState() => _EditableSetRowState();
}

class _EditableSetRowState extends State<_EditableSetRow>
    with AutomaticKeepAliveClientMixin {
  late final TextEditingController _kgCtrl;
  late final TextEditingController _repsCtrl;
  late final TextEditingController _rirCtrl;
  bool _busy = false;
  String _unitSystem = 'metric';
  double? _rawKg;
  bool _textEdited = false;
  Timer? _debounce;
  ({double weightKg, int reps, int rir})? _lastSaved;
  bool _saving = false;
  String? _saveError;
  Future<void> _pendingSave = Future.value();
  int _saveGeneration = 0;
  bool _confirming = false;
  bool _confirmedLocally = false;
  String? _draftSetId;

  @override
  bool get wantKeepAlive => true;

  bool get _done => widget.set?.completed ?? false;

  @override
  void initState() {
    super.initState();
    final set = widget.set;
    _draftSetId = set?.id;
    _rawKg = set?.weightKg;
    _kgCtrl = TextEditingController(
      text: set == null ? '' : formatWeightKg(set.weightKg, 'metric'),
    );
    _repsCtrl = TextEditingController(text: set == null ? '' : '${set.reps}');
    _rirCtrl = TextEditingController(
      text: set == null ? '' : '${set.rir ?? 0}',
    );
    _lastSaved = set == null
        ? null
        : (weightKg: set.weightKg, reps: set.reps, rir: set.rir ?? 0);
    _rirCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void deactivate() {
    _debounce?.cancel();
    unawaited(_saveDraft(notify: false));
    super.deactivate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _kgCtrl.dispose();
    _repsCtrl.dispose();
    _rirCtrl.dispose();
    super.dispose();
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(_saveDraft()),
    );
  }

  ({double weightKg, int reps, int rir})? _draftValues() {
    final isNewRow = widget.set == null;
    final weightText = _kgCtrl.text.trim().replaceAll(',', '.');
    final repsText = _repsCtrl.text.trim();
    final rirText = _rirCtrl.text.trim();
    if (isNewRow && weightText.isEmpty && repsText.isEmpty && rirText.isEmpty) {
      return null;
    }
    final displayKg = isNewRow && weightText.isEmpty
        ? 0.0
        : double.tryParse(weightText);
    if (displayKg == null || displayKg < 0) return null;
    final parsedReps = int.tryParse(repsText);
    final reps = isNewRow && parsedReps == null ? 1 : parsedReps;
    if (reps == null || reps < 1 || reps > 999) return null;
    final parsedRir = int.tryParse(rirText);
    final rir = isNewRow && parsedRir == null ? 0 : parsedRir;
    if (rir == null || rir < 0 || rir > 10) return null;
    return (weightKg: toKg(displayKg, _unitSystem), reps: reps, rir: rir);
  }

  String? _validationMessage() {
    final displayKg = double.tryParse(_kgCtrl.text.trim().replaceAll(',', '.'));
    if (displayKg == null || displayKg < 0) return 'Peso ≥ 0';
    final reps = int.tryParse(_repsCtrl.text.trim());
    if (reps == null || reps < 1 || reps > 999) return 'Reps 1–999';
    final rir = int.tryParse(_rirCtrl.text.trim());
    if (rir == null || rir < 0 || rir > 10) return 'RIR 0–10';
    return null;
  }

  Future<void> _saveDraft({bool notify = true}) async {
    _debounce?.cancel();
    final save = widget.onSaveDraft;
    if (save == null || _done || _confirmedLocally || _busy || _confirming) {
      return;
    }
    final values = _draftValues();
    if (values == null) return;
    final generation = _saveGeneration;
    final previous = _pendingSave;
    final completer = Completer<void>();
    _pendingSave = completer.future;
    try {
      await previous;
      if (generation != _saveGeneration ||
          _done ||
          _confirmedLocally ||
          _busy ||
          _confirming) {
        return;
      }
      final draftId = _draftSetId;
      final last = _lastSaved;
      if (last != null &&
          last.weightKg == values.weightKg &&
          last.reps == values.reps &&
          last.rir == values.rir) {
        return;
      }
      if (notify && mounted) {
        setState(() {
          _saving = true;
          _saveError = null;
        });
      }
      try {
        final createdId = await save(
          draftId,
          values.weightKg,
          values.reps,
          values.rir,
        );
        if (createdId != null) {
          _draftSetId = createdId;
          widget.onDraftCreated?.call(createdId);
        }
        if (generation == _saveGeneration) _lastSaved = values;
        if (notify && mounted) setState(() => _saving = false);
      } on Object catch (_) {
        if (notify && mounted) {
          setState(() {
            _saving = false;
            _saveError = 'No se pudo guardar la serie';
          });
        }
      }
    } finally {
      if (!completer.isCompleted) completer.complete();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final units = UnitSystemScope.of(context);
    if (_unitSystem == units) return;
    final previous = _unitSystem;
    _unitSystem = units;
    if (_textEdited) {
      final value = double.tryParse(_kgCtrl.text.trim().replaceAll(',', '.'));
      if (value != null) {
        final baseKg = toKg(value, previous);
        _rawKg = baseKg;
        _kgCtrl.text = formatDisplay(displayWeightKg(baseKg, units));
      }
      _textEdited = false;
      return;
    }
    final set = widget.set;
    if (_rawKg != null) {
      _kgCtrl.text = formatWeightKg(_rawKg!, units);
    } else if (set != null) {
      _rawKg = set.weightKg;
      _kgCtrl.text = formatWeightKg(set.weightKg, units);
    }
  }

  /// Marca o desmarca la serie desde el checklist: desmarcar la deja
  /// pendiente; marcar exige peso, repeticiones y RIR y la confirma.
  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    _debounce?.cancel();
    _confirming = true;
    _saveGeneration++;
    try {
      await _pendingSave;
      if (!mounted) return;
      if (_done) {
        try {
          await widget.onUnconfirm();
          _confirmedLocally = false;
        } on SessionNotEditableException catch (error) {
          _showError(error.message);
        }
        return;
      }

      final weight = _rawKg != null && !_textEdited
          ? _rawKg!
          : toKg(
              double.tryParse(_kgCtrl.text.trim().replaceAll(',', '.')) ?? 0,
              _unitSystem,
            );
      final reps = int.tryParse(_repsCtrl.text.trim());
      if (reps == null) {
        _showError('Indica las repeticiones');
        return;
      }
      final rir = int.tryParse(_rirCtrl.text.trim());
      if (rir == null) {
        _showError('Indica el RIR');
        return;
      }

      try {
        final draftId = widget.set == null ? _draftSetId : null;
        if (draftId != null && widget.onConfirmDraft != null) {
          await widget.onConfirmDraft!(draftId, weight, reps, rir);
        } else {
          await widget.onConfirm(weight, reps, rir);
        }
        _confirmedLocally = true;
        _lastSaved = (weightKg: weight, reps: reps, rir: rir);
        if (widget.set == null) {
          _draftSetId = null;
          _kgCtrl.clear();
          _repsCtrl.clear();
          _rirCtrl.clear();
          _rawKg = null;
          if (draftId != null) widget.onDraftFinalized?.call(draftId);
        } else {
          _rawKg = weight;
          _kgCtrl.text = formatWeightKg(weight, _unitSystem);
        }
        _textEdited = false;
      } on SetValidationException catch (error) {
        _showError(error.message);
      } on SessionNotEditableException catch (error) {
        _showError(error.message);
      }
    } finally {
      _confirming = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: _done ? null : kSurfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '${widget.number}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: _done ? kOnSurfaceVariant : kPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: Text(
                  widget.previous == null
                      ? '—'
                      : '${formatWeightKg(widget.previous!.weightKg, _unitSystem)} × '
                            '${widget.previous!.reps}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: kOnSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 3,
                child: _draftField(
                  key: Key('set-weight-${widget.rowId}'),
                  controller: _kgCtrl,
                  onChanged: (_) => setState(() {
                    _rawKg = null;
                    _textEdited = true;
                  }),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _draftField(
                  key: Key('set-reps-${widget.rowId}'),
                  controller: _repsCtrl,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _draftField(
                  key: Key('set-rir-${widget.rowId}'),
                  controller: _rirCtrl,
                ),
              ),
              const SizedBox(width: 6),
              _checkButton(),
              if (widget.onDelete != null)
                _deleteButton()
              else
                const SizedBox(width: 32),
            ],
          ),
          if (_statusVisible) _statusRow(),
          if (widget.set == null) _quickAdjust(),
        ],
      ),
    );
  }

  bool get _statusVisible =>
      _validationMessage() != null || _saving || _saveError != null;

  Widget _statusRow() {
    final validation = _validationMessage();
    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 30),
      child: Wrap(
        spacing: 8,
        children: [
          if (validation != null)
            Text(
              validation,
              key: Key('set-validation-${widget.rowId}'),
              style: const TextStyle(fontSize: 10, color: kError),
            ),
          if (_saving)
            const Text(
              'Guardando…',
              key: ValueKey('set-saving'),
              style: TextStyle(fontSize: 10, color: kOnSurfaceVariant),
            ),
          if (_saveError != null)
            Text(
              _saveError!,
              key: Key('set-save-error-${widget.rowId}'),
              style: const TextStyle(fontSize: 10, color: kError),
            ),
        ],
      ),
    );
  }

  /// Ajuste rápido del peso y RIR cíclico para la fila nueva (RF-15 de la
  /// 008): steppers de ±1,25 kg y ±2,5 kg (±2,5 lb y ±5 lb en imperial); el
  /// chip RIR sube al tocar y baja con una pulsación larga; «Añadir serie»
  /// confirma la fila.
  Widget _quickAdjust() {
    final weightUnit = weightUnitOf(_unitSystem);
    final step = weightStepOf(_unitSystem);
    final doubleStep = step * 2;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Ajuste Rápido:',
                  style: TextStyle(
                    fontSize: 10,
                    color: kOnSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                _stepChip(
                  '−${formatDisplay(doubleStep)} $weightUnit',
                  () => _adjustKg(-doubleStep),
                ),
                _stepChip(
                  '−${formatDisplay(step)} $weightUnit',
                  () => _adjustKg(-step),
                ),
                _stepChip(
                  '+${formatDisplay(step)} $weightUnit',
                  () => _adjustKg(step),
                ),
                _stepChip(
                  '+${formatDisplay(doubleStep)} $weightUnit',
                  () => _adjustKg(doubleStep),
                ),
                _rirChip(),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 36,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _toggle,
              style: OutlinedButton.styleFrom(
                backgroundColor: kSurfaceContainerHighest,
                foregroundColor: kOnSurface,
                disabledForegroundColor: kOnSurfaceVariant,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Añadir serie'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepChip(String label, VoidCallback onTap) {
    return Material(
      color: kSurfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: kOnSurface,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rirChip() {
    return GestureDetector(
      key: Key('rir-cycle-${widget.rowId}'),
      onTap: _cycleRir,
      onLongPress: _unCycleRir,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: kSurfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'RIR ${_rirCtrl.text}',
          style: const TextStyle(
            fontSize: 12,
            color: kPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  void _adjustKg(double delta) {
    final currentDisplay = _rawKg != null
        ? displayWeightKg(_rawKg!, _unitSystem)
        : double.tryParse(_kgCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    final nextDisplay = (currentDisplay + delta).clamp(0.0, 9999.0);
    final nextRaw = toKg(nextDisplay, _unitSystem);
    setState(() {
      _rawKg = nextRaw;
      _textEdited = false;
      _kgCtrl.text = formatDisplay(nextDisplay);
    });
    _scheduleSave();
  }

  void _cycleRir() {
    final current = int.tryParse(_rirCtrl.text.trim()) ?? 0;
    setState(() => _rirCtrl.text = '${(current + 1) % 11}');
    _scheduleSave();
  }

  void _unCycleRir() {
    final current = int.tryParse(_rirCtrl.text.trim()) ?? 0;
    setState(() => _rirCtrl.text = '${(current + 10) % 11}');
    _scheduleSave();
  }

  Widget _checkButton() {
    return Semantics(
      button: true,
      label: _done ? 'Desmarcar serie' : 'Confirmar serie',
      child: GestureDetector(
        key: Key('set-check-${widget.rowId}'),
        onTap: _busy ? null : _toggle,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: _done ? kSecondary : kSurfaceContainerHighest,
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            border: _done ? null : Border.all(color: kOnSurfaceVariant),
          ),
          child: Icon(
            _done ? Icons.check : Icons.check_outlined,
            size: 18,
            color: _done ? kSurface : kOnSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _deleteButton() {
    return IconButton(
      key: Key('set-delete-${widget.rowId}'),
      onPressed: _busy ? null : widget.onDelete,
      tooltip: 'Eliminar serie',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: const Icon(Icons.close, size: 16, color: kOnSurfaceVariant),
    );
  }

  Widget _draftField({
    required Key key,
    required TextEditingController controller,
    void Function(String)? onChanged,
  }) {
    return Focus(
      onFocusChange: (focused) {
        if (!focused) unawaited(_saveDraft());
      },
      child: _field(
        key: key,
        controller: controller,
        onChanged: (value) {
          onChanged?.call(value);
          _scheduleSave();
        },
        onEditingComplete: () {
          unawaited(_saveDraft());
          FocusScope.of(context).unfocus();
        },
        onSubmitted: (_) => unawaited(_saveDraft()),
      ),
    );
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    void Function(String)? onChanged,
    VoidCallback? onEditingComplete,
    void Function(String)? onSubmitted,
  }) {
    return TextField(
      key: key,
      controller: controller,
      enabled: !_done,
      textAlign: TextAlign.center,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: onChanged,
      onEditingComplete: onEditingComplete,
      onSubmitted: onSubmitted,
      style: TextStyle(
        fontFamily: 'Geist',
        fontSize: 14,
        color: _done ? kOnSurfaceVariant : kPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
        filled: true,
        fillColor: kSurfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: kOnSurface),
        ),
      ),
    );
  }
}

class _RestIsland extends StatelessWidget {
  final RestTimer rest;
  final ValueListenable<DateTime> now;
  final String exerciseName;
  final void Function(int deltaSeconds) onAdjust;
  final VoidCallback onToggle;
  final VoidCallback onSkip;

  const _RestIsland({
    required this.rest,
    required this.now,
    required this.exerciseName,
    required this.onAdjust,
    required this.onToggle,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<DateTime>(
        valueListenable: now,
        builder: (context, current, _) {
          final phase = rest.phaseAt(current);
          final status = switch (phase) {
            RestTimerPhase.done => 'Listo',
            RestTimerPhase.paused => 'En pausa',
            _ => 'Descanso',
          };
          return Semantics(
            key: const Key('rest-island'),
            container: true,
            label: '$status · $exerciseName',
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              decoration: BoxDecoration(
                color: kSurfaceContainerHighest,
                borderRadius: const BorderRadius.all(Radius.circular(16)),
                border: Border.all(color: kOutlineVariant),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        phase == RestTimerPhase.done
                            ? Icons.check_circle_outline_rounded
                            : Icons.hourglass_bottom_rounded,
                        size: 18,
                        color: phase == RestTimerPhase.done
                            ? kPrimary
                            : kSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              status,
                              key: const Key('rest-island-status'),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: kOnSurfaceVariant,
                              ),
                            ),
                            Text(
                              exerciseName,
                              key: const Key('rest-island-exercise'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: kOnSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _formatCountdown(rest.remainingAt(current)),
                        key: const Key('rest-island-countdown'),
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: kOnSurface,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (phase != RestTimerPhase.done) ...[
                        _control(
                          key: const Key('rest-island-minus'),
                          icon: Icons.remove_rounded,
                          tooltip: 'Ajustar descanso −15 s',
                          onTap: () => onAdjust(-15),
                        ),
                        _control(
                          key: const Key('rest-island-plus'),
                          icon: Icons.add_rounded,
                          tooltip: 'Ajustar descanso +15 s',
                          onTap: () => onAdjust(15),
                        ),
                        _control(
                          key: const Key('rest-island-toggle'),
                          icon: phase == RestTimerPhase.paused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          tooltip: phase == RestTimerPhase.paused
                              ? 'Reanudar el descanso'
                              : 'Pausar el descanso',
                          onTap: onToggle,
                        ),
                      ],
                      _control(
                        key: const Key('rest-island-skip'),
                        icon: Icons.skip_next_rounded,
                        tooltip: phase == RestTimerPhase.done
                            ? 'Cerrar el aviso'
                            : 'Saltar el descanso',
                        onTap: onSkip,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static String _formatCountdown(Duration remaining) {
    final minutes = remaining.inMinutes.toString().padLeft(2, '0');
    final seconds = remaining.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _control({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: kOnSurfaceVariant),
      visualDensity: VisualDensity.standard,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      style: IconButton.styleFrom(
        backgroundColor: kSurfaceContainer,
        shape: const StadiumBorder(),
      ),
    );
  }
}

enum _SuggestionOutcome { none, applied, ignored }

/// Hoja de sugerencias de progresión al cerrar una sesión nacida de una
/// rutina (RF-3 y RF-4 de la 004): por ejercicio, Aceptar, Ignorar o
/// Sobrescribir el peso **serie a serie** de la próxima instancia.
class _ProgressionSheet extends StatefulWidget {
  final List<ProgressionSuggestion> suggestions;
  final Future<void> Function(String routineSetId, double weightKg) onApply;

  const _ProgressionSheet({required this.suggestions, required this.onApply});

  @override
  State<_ProgressionSheet> createState() => _ProgressionSheetState();
}

class _ProgressionSheetState extends State<_ProgressionSheet> {
  final Map<String, _SuggestionOutcome> _outcome = {};
  final Map<String, double> _weight = {};

  Future<void> _apply(ProgressionSuggestion suggestion) async {
    for (final set in suggestion.sets) {
      await widget.onApply(set.routineSetId, set.suggestedWeightKg);
      _weight[set.routineSetId] = set.suggestedWeightKg;
    }
    _mark(suggestion, _SuggestionOutcome.applied);
  }

  Future<void> _ignore(ProgressionSuggestion suggestion) async {
    _mark(suggestion, _SuggestionOutcome.ignored);
  }

  void _mark(ProgressionSuggestion suggestion, _SuggestionOutcome outcome) {
    if (!mounted) return;
    setState(() => _outcome[suggestion.routineExerciseId] = outcome);
  }

  Future<void> _overrideSet(
    ProgressionSuggestion suggestion,
    SetProgressionSuggestion set,
  ) async {
    final unitSystem = UnitSystemScope.of(context);
    final controller = TextEditingController(
      text: formatDisplay(
        displayWeightKg(
          _weight[set.routineSetId] ?? set.suggestedWeightKg,
          unitSystem,
        ),
      ),
    );
    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: kSurfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          side: BorderSide(color: kSurfaceContainerHighest),
        ),
        title: Text('Serie ${set.orderIndex} · nuevo peso'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: weightUnitOf(unitSystem).toUpperCase(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final weight = double.tryParse(controller.text.trim());
              if (weight != null) {
                Navigator.pop(dialogContext, toKg(weight, unitSystem));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;
    await widget.onApply(set.routineSetId, value);
    if (!mounted) return;
    setState(() => _weight[set.routineSetId] = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: const BoxDecoration(
                  color: kSurfaceContainerHighest,
                  borderRadius: BorderRadius.all(Radius.circular(2)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Progresión sugerida',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: kOnSurface,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Cumpliste tus series objetivo. ¿Subimos el peso?',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: kOnSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            for (final suggestion in widget.suggestions) _row(suggestion),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Listo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(ProgressionSuggestion suggestion) {
    final theme = Theme.of(context);
    final unitSystem = UnitSystemScope.of(context);
    final outcome =
        _outcome[suggestion.routineExerciseId] ?? _SuggestionOutcome.none;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kSurfaceContainerHighest),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            suggestion.exerciseName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: kOnSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          for (final set in suggestion.sets)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${set.orderIndex}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: kOnSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${formatWeightKg(set.currentWeightKg, unitSystem)} → '
                      '${formatWeightKg(_weight[set.routineSetId] ?? set.suggestedWeightKg, unitSystem)} '
                      '${weightUnitOf(unitSystem)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: kPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (outcome == _SuggestionOutcome.none)
                    IconButton(
                      onPressed: () => _overrideSet(suggestion, set),
                      tooltip: 'Sobrescribir la serie',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: kOnSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          if (outcome == _SuggestionOutcome.none)
            Row(
              children: [
                TextButton(
                  onPressed: () => _ignore(suggestion),
                  child: const Text('Ignorar'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => _apply(suggestion),
                  child: const Text('Aceptar'),
                ),
              ],
            )
          else
            Text(
              outcome == _SuggestionOutcome.applied
                  ? 'Pesos guardados'
                  : 'Sin cambios',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: outcome == _SuggestionOutcome.applied
                    ? kPrimary
                    : kOnSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
