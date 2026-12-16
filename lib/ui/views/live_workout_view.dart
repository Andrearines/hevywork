import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../data/repositories/routine_repository.dart';
import '../../data/repositories/workout_repository.dart'
    show
        WorkoutRepository,
        Workout,
        WorkoutExercise,
        WorkoutSet,
        MutationEnqueuer,
        SessionNotEditableException;
import '../../domain/previous_sets.dart';
import '../../domain/rest_timer.dart';
import '../../domain/services/rest_notifier.dart';
import '../../domain/units.dart';
import '../../domain/use_cases/fatigue_notifier.dart';
import '../../domain/use_cases/workout_manager.dart';
import '../../domain/providers/consent_providers.dart';
import '../../domain/providers/live_workout_providers.dart';
import '../../domain/providers/routine_providers.dart'
    show routineRepositoryProvider, workoutRepositoryProvider;
import '../../domain/providers/fatigue_providers.dart'
    show fatigueRepositoryProvider;
import '../../data/repositories/fatigue_repository.dart' show FatiguePanel;
import '../../domain/progression.dart' show ProgressionSuggestion;
import '../theme/colors.dart';
import '../unit_system_scope.dart';
import '../widgets/exercise_picker.dart';
import '../widgets/exercise_chips.dart' show ExerciseChips;
import '../widgets/exercise_thumb.dart' show ExerciseThumb;
import '../views/exercise_info_view.dart';
import '../widgets/live_fatigue_section.dart' show LiveFatigueSection;
import '../widgets/rest_pill.dart' show RestPill, RestTimerPill;
import '../widgets/skeleton/skeleton_live_workout.dart'
    show SkeletonLiveWorkout, SkeletonLiveWorkoutCrossFade;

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

typedef DeleteSetCallback = Future<void> Function(String setId);

typedef UnconfirmSetCallback = Future<void> Function(String setId);
typedef ConfirmSetCallback = Future<void> Function(String setId);

const _setTypeLabels = {
  'warmup': 'CALENTAMIENTO',
  'normal': 'NORMAL',
  'failure': 'FALLO',
  'drop': 'DROP',
};

class LiveWorkoutView extends ConsumerStatefulWidget {
  final String workoutId;
  final RestNotificationService? restNotifier;
  final DateTime Function()? clock;

  const LiveWorkoutView({
    super.key,
    required this.workoutId,
    this.restNotifier,
    this.clock,
  });

  @override
  ConsumerState<LiveWorkoutView> createState() => _LiveWorkoutViewState();
}

class _LiveWorkoutViewState extends ConsumerState<LiveWorkoutView>
    with WidgetsBindingObserver {
  final WorkoutManager _manager = WorkoutManager();
  late final RestNotificationService _restNotifier;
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
  FatigueNotifier? _fatigueNotifier;
  List<({WorkoutExercise item, Exercise exercise})> _currentEntries = const [];
  final Map<String, RestTimerPhase> _lastRestPhases = {};
  final Set<String> _managedRestKeys = {};

  DateTime _timeNow() => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _restNotifier =
        widget.restNotifier ??
        RestNotifier(consent: ref.read(consentServiceProvider));
    _now = ValueNotifier(_timeNow());
    WidgetsBinding.instance.addObserver(this);
    // Use FatigueNotifier con debounce para actualizar fatiga en tiempo real
    // cuando cambian las series durante el entrenamiento en vivo.
    _fatigueNotifier = FatigueNotifier(
      sources: [
        ref.read(liveWorkoutSetsProvider(widget.workoutId).stream).map((_) {}),
      ],
      recalculate: ref.read(fatigueRepositoryProvider).recalculate,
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
    await ref
        .read(workoutRepositoryProvider)
        .startRestTimer(
          workoutExerciseId: item.id,
          plannedRestSeconds: restSeconds,
          now: _timeNow(),
        );
  }

  /// Series de la última sesión terminada, por ejercicio (RF-13/RF-14 de la
  /// 008). No cambian mientras la sesión está activa: se cargan una vez.
  Future<void> _loadPrevious() async {
    final map = await ref
        .read(workoutRepositoryProvider)
        .previousSets(before: _startedAt!);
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
    await ref
        .read(workoutRepositoryProvider)
        .saveRestTimer(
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
    unawaited(
      ref.read(workoutRepositoryProvider).saveRestTimer(widget.workoutId),
    );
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
      await ref.read(workoutRepositoryProvider).resumeRestTimer(item.id, now);
    } else {
      await ref.read(workoutRepositoryProvider).pauseRestTimer(item.id, now);
    }
  }

  Future<void> _adjustExerciseRest(
    WorkoutExercise item,
    int deltaSeconds,
  ) async {
    _managedRestKeys.add(item.id);
    await ref
        .read(workoutRepositoryProvider)
        .adjustRestTimer(
          workoutExerciseId: item.id,
          requestedDeltaSeconds: deltaSeconds,
          now: _timeNow(),
        );
    await _restNotifier.cancel(timerKey: item.id);
  }

  Future<void> _skipExerciseRest(String workoutExerciseId) async {
    _managedRestKeys.add(workoutExerciseId);
    _lastRestPhases[workoutExerciseId] = RestTimerPhase.idle;
    await ref.read(workoutRepositoryProvider).skipRestTimer(workoutExerciseId);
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
    final suggestions = await ref
        .read(routineRepositoryProvider)
        .progressionSuggestions(widget.workoutId);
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
      if (phase == RestTimerPhase.done &&
          _lastRestPhases[key] != RestTimerPhase.done) {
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
    if (legacyPhase == RestTimerPhase.done) {
      _managedRestKeys.add(legacyKey);
      unawaited(_restNotifier.cancel());
      if (_lastRestPhases[legacyKey] != RestTimerPhase.done) {
        unawaited(_restNotifier.alertNow());
        unawaited(
          ref.read(workoutRepositoryProvider).saveRestTimer(workout.id),
        );
      }
    }
    _lastRestPhases[legacyKey] = legacyPhase;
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
    return const SkeletonLiveWorkout(
      enabled: true,
      exerciseCount: 3,
      setCountPerExercise: 4,
      showMap: true,
      showFatiguePills: true,
      mapHeight: 150,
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

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _summaryStrip(workout, sets)),
            SliverToBoxAdapter(child: _progressionStrip()),
            // Fatigue section after progression strip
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
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isFirst = index == 0;
                    final isExpanded =
                        isFirst || _expandedExerciseIds.contains(entry.item.id);
                    final exerciseSets =
                        setsByExercise[entry.item.id] ?? const <WorkoutSet>[];
                    if (isExpanded) {
                      return RepaintBoundary(
                        child: _ExerciseCard(
                          key: ValueKey(entry.item.id),
                          item: entry.item,
                          exercise: entry.exercise,
                          sets: exerciseSets,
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
                                  onAdjust: (delta) =>
                                      _adjustExerciseRest(entry.item, delta),
                                  onToggle: () =>
                                      _toggleExerciseRest(entry.item),
                                  onSkip: () =>
                                      _skipExerciseRest(entry.item.id),
                                ),
                              );
                            },
                          ),
                          onLogSet: (weightKg, reps, rir, setType) async {
                            await ref
                                .read(workoutRepositoryProvider)
                                .logSet(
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
                                final updated = await ref
                                    .read(workoutRepositoryProvider)
                                    .updateSet(
                                      setId: setId,
                                      weightKg: weightKg,
                                      reps: reps,
                                      rir: rir,
                                      setType: setType,
                                    );
                                if (setType != 'warmup') {
                                  await _startRest(
                                    entry.item,
                                    restSeconds: updated.restSeconds,
                                  );
                                }
                                await _refreshSuggestions();
                              },
                          onUnconfirmSet: (setId) async {
                            await ref
                                .read(workoutRepositoryProvider)
                                .setSetCompleted(setId, false);
                            await _refreshSuggestions();
                          },
                          onConfirmSet: (setId) async {
                            await ref
                                .read(workoutRepositoryProvider)
                                .setSetCompleted(setId, true);
                            await _refreshSuggestions();
                          },
                          onDeleteSet: (setId) async {
                            final confirmed = await _confirmDeleteSet();
                            if (!confirmed) return;
                            try {
                              await ref
                                  .read(workoutRepositoryProvider)
                                  .deleteSet(setId);
                            } on SessionNotEditableException catch (error) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  SnackBar(content: Text(error.message)),
                                );
                              return;
                            }
                            await _refreshSuggestions();
                          },
                          onReplaceExercise: () =>
                              _replaceExercise(entry.item.id),
                          onDeleteExercise: () =>
                              _removeExercise(entry.item.id),
                          previous:
                              _previousByExercise[entry.item.exerciseId] ??
                              const <PreviousSet>[],
                          onCollapse: isFirst
                              ? null
                              : () => setState(
                                  () => _expandedExerciseIds.remove(
                                    entry.item.id,
                                  ),
                                ),
                        ),
                      );
                    } else {
                      return RepaintBoundary(
                        child: _CollapsedExerciseCard(
                          key: ValueKey('collapsed-${entry.item.id}'),
                          item: entry.item,
                          exercise: entry.exercise,
                          sets: exerciseSets,
                          onTap: () => setState(
                            () => _expandedExerciseIds.add(entry.item.id),
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
          ],
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: RestPill(
              rest: _restOf(_currentWorkout!),
              now: _now,
              onAdjustThirty: () => _adjustRest(30),
              formatRest: _formatRest,
            ),
          ),
        ),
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
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 80),
                sliver: SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return RepaintBoundary(
                      child: _ExerciseCard(
                        key: ValueKey(entry.item.id),
                        item: entry.item,
                        exercise: entry.exercise,
                        sets: const <WorkoutSet>[],
                        manager: _manager,
                        restModule: const SizedBox.shrink(),
                        onLogSet: (weightKg, reps, rir, setType) async {},
                        onUpdateSet: (
                          _, {
                          required weightKg,
                          required reps,
                          required rir,
                          required setType,
                        }) async {},
                        onUnconfirmSet: (_) async {},
                        onConfirmSet: (_) async {},
                        onDeleteSet: (_) async {},
                        onReplaceExercise: () async {},
                        onDeleteExercise: () async {},
                        previous: const <PreviousSet>[],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Builds the fatigue section as a sliver.
  Widget _buildFatigueSectionSliver(AsyncSnapshot<FatiguePanel> fatigueSnap) {
    if (fatigueSnap.hasError) {
      return SliverToBoxAdapter(
        child: LiveFatigueSection(
          error: fatigueSnap.error,
          onRetry: () => ref.invalidate(liveFatiguePanelProvider),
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
  Widget build(BuildContext context) {
    // Watch the providers using ref.watch
    final workoutAsync = ref.watch(liveWorkoutProvider(widget.workoutId));
    final exercisesAsync = ref.watch(
      liveWorkoutExercisesProvider(widget.workoutId),
    );
    final setsAsync = ref.watch(liveWorkoutSetsProvider(widget.workoutId));
    final fatiguePanelAsync = ref.watch(liveFatiguePanelProvider);

    return workoutAsync.when(
      data: (workout) {
        if (workout == null) {
          return Scaffold(
            backgroundColor: kSurface,
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.fitness_center,
                    size: 64,
                    color: kOnSurfaceVariant,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Sesión no encontrada',
                    style: TextStyle(
                      color: kOnSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'El entrenamiento no se pudo cargar. '
                    'Intenta iniciarlo de nuevo desde Entrenar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kOnSurfaceVariant, fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Volver'),
                  ),
                ],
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
          appBar: AppBar(
            backgroundColor: kSurface,
            title: const Text('Entrenar'),
          ),
          body: exercisesAsync.when(
            data: (entries) {
              _currentEntries = entries;
              return setsAsync.when(
                data: (setsSnapshot) {
                  return fatiguePanelAsync.when(
                    data: (fatigueSnap) {
                      final content = _buildWorkoutContent(
                        workout: workout,
                        entries: entries,
                        setsSnapshot: AsyncSnapshot<List<WorkoutSet>>.withData(
                          ConnectionState.done,
                          setsSnapshot,
                        ),
                        fatigueSnap: AsyncSnapshot<FatiguePanel>.withData(
                          ConnectionState.done,
                          fatigueSnap,
                        ),
                      );

                      return SkeletonLiveWorkoutCrossFade(
                        content: content,
                        isLoading: false,
                        error: null,
                        onRetry: null,
                        errorMessage: 'Error cargando la sesión',
                        exerciseCount: entries.length.clamp(1, 5),
                        setCountPerExercise: 4,
                        showMap: true,
                        showFatiguePills: true,
                        mapHeight: 150,
                      );
                    },
                    loading: () {
                      return _buildSkeletonContent();
                    },
                    error: (error, stack) {
                      return _buildWorkoutContent(
                        workout: workout,
                        entries: entries,
                        setsSnapshot: AsyncSnapshot<List<WorkoutSet>>.withData(
                          ConnectionState.done,
                          setsSnapshot,
                        ),
                        fatigueSnap: AsyncSnapshot<FatiguePanel>.withError(
                          ConnectionState.done,
                          error,
                          stack,
                        ),
                      );
                    },
                  );
                },
                loading: () {
                  return _buildSkeletonContent();
                },
                error: (error, stack) {
                  return _buildSkeletonContent();
                },
              );
            },
            loading: () {
              return _buildSkeletonContent();
            },
            error: (error, stack) {
              return Scaffold(
                backgroundColor: kSurface,
                body: Center(
                  child: Text(
                    'Error cargando ejercicios: $error',
                    style: TextStyle(color: kOnSurfaceVariant, fontSize: 14),
                  ),
                ),
              );
            },
          ),
        );
      },
      loading: () {
        return Scaffold(
          backgroundColor: kSurface,
          body: _buildSkeletonContent(),
        );
      },
      error: (error, stack) {
        return Scaffold(
          backgroundColor: kSurface,
          body: Center(
            child: Text(
              'Error cargando la sesión: $error',
              style: TextStyle(color: kOnSurfaceVariant, fontSize: 14),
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
              if (!showRestModule) {
                return const SizedBox.shrink();
              }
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
      await ref.read(workoutRepositoryProvider).undoLastSet(widget.workoutId);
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
    await ref
        .read(workoutRepositoryProvider)
        .addExercise(workoutId: widget.workoutId, exerciseId: selected.id);
  }

  /// Reemplaza un ejercicio en curso: se descartan sus series y se empieza de
  /// cero con el nuevo (RF-3 de la 002).
  Future<void> _replaceExercise(String workoutExerciseId) async {
    final selected = await _pickExercise();
    if (selected == null || !mounted) return;
    await ref
        .read(workoutRepositoryProvider)
        .replaceExercise(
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
    final confirmed = await showDialog<bool>(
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
            color: kOnSurface,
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
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(workoutRepositoryProvider).removeExercise(workoutExerciseId);
    _lastRestPhases[workoutExerciseId] = RestTimerPhase.idle;
    await _restNotifier.cancel(timerKey: workoutExerciseId);
    _expandedExerciseIds.remove(workoutExerciseId);
  }

  Future<bool> _confirmDeleteSet() async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: kSurfaceContainer,
            surfaceTintColor: Colors.transparent,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
              side: BorderSide(color: kSurfaceContainerHighest),
            ),
            title: const Text('Borrar serie'),
            content: const Text('¿Borrar esta serie?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: TextButton.styleFrom(foregroundColor: kError),
                child: const Text('Borrar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _finish(List<WorkoutSet> sets) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Terminar entrenamiento?'),
        content: const Text('Se guardará esta sesión y volverás al resumen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Seguir entrenando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Terminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(workoutRepositoryProvider).finishWorkout(widget.workoutId);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _clockTimer?.cancel();
    _fatigueNotifier?.dispose();
    _now.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Exercise card for live workout view (top-level class to avoid nested class issue)
class _ExerciseCard extends StatelessWidget {
  final WorkoutExercise item;
  final Exercise exercise;
  final List<WorkoutSet> sets;
  final WorkoutManager manager;
  final Widget restModule;
  final LogSetCallback onLogSet;
  final UpdateSetCallback onUpdateSet;
  final UnconfirmSetCallback onUnconfirmSet;
  final ConfirmSetCallback onConfirmSet;
  final DeleteSetCallback onDeleteSet;
  final VoidCallback onReplaceExercise;
  final VoidCallback onDeleteExercise;
  final List<PreviousSet> previous;
  final VoidCallback? onCollapse;

  const _ExerciseCard({
    super.key,
    required this.item,
    required this.exercise,
    required this.sets,
    required this.manager,
    required this.restModule,
    required this.onLogSet,
    required this.onUpdateSet,
    required this.onUnconfirmSet,
    required this.onConfirmSet,
    required this.onDeleteSet,
    required this.onReplaceExercise,
    required this.onDeleteExercise,
    required this.previous,
    this.onCollapse,
  });

  @override
  Widget build(BuildContext context) {
    final unitSystem = UnitSystemScope.of(context);
    final unit = weightUnitOf(unitSystem);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExerciseThumb(exercise: exercise, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  exercise.name,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: kOnSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ExerciseChips(exercise: exercise),
            ],
          ),
          restModule,
          const SizedBox(height: 12),
          for (var index = 0; index < sets.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${index + 1}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kOnSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: ValueKey('set-weight-${sets[index].id}'),
                      controller: TextEditingController(
                        text: displayWeightKg(
                          sets[index].weightKg,
                          unitSystem,
                        ).toStringAsFixed(1),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        suffixText: unit,
                      ),
                      onSubmitted: (value) {
                        final weight = double.tryParse(
                          value.replaceAll(',', '.'),
                        );
                        if (weight != null)
                          onUpdateSet(
                            sets[index].id,
                            weightKg: toKg(weight, unitSystem),
                            reps: sets[index].reps,
                            rir: sets[index].rir ?? 0,
                            setType: sets[index].setType,
                          );
                      },
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      key: ValueKey('set-reps-${sets[index].id}'),
                      controller: TextEditingController(
                        text: '${sets[index].reps}',
                      ),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        isDense: true,
                        suffixText: 'reps',
                      ),
                      onSubmitted: (value) {
                        final reps = int.tryParse(value);
                        if (reps != null)
                          onUpdateSet(
                            sets[index].id,
                            weightKg: sets[index].weightKg,
                            reps: reps,
                            rir: sets[index].rir ?? 0,
                            setType: sets[index].setType,
                          );
                      },
                    ),
                  ),
                  Checkbox(
                    value: sets[index].completed,
                    onChanged: (checked) => checked == true
                        ? onConfirmSet(sets[index].id)
                        : onUnconfirmSet(sets[index].id),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                final last = sets.isEmpty ? null : sets.last;
                onLogSet(
                  last?.weightKg ?? 0,
                  last?.reps ?? 8,
                  last?.rir ?? 0,
                  last?.setType ?? 'normal',
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('Añadir serie'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Collapsed exercise card for live workout view (top-level class to avoid nested class issue)
class _CollapsedExerciseCard extends StatelessWidget {
  final WorkoutExercise item;
  final Exercise exercise;
  final List<WorkoutSet> sets;
  final VoidCallback onTap;

  const _CollapsedExerciseCard({
    super.key,
    required this.item,
    required this.exercise,
    required this.sets,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                exercise.name,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: kOnSurface, fontWeight: FontWeight.w600),
              ),
            ),
            ExerciseChips(exercise: exercise),
            const Icon(Icons.expand_more, color: kOnSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
