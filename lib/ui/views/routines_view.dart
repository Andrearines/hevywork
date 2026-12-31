import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/hevy_app_bar.dart';
import '../widgets/common/index.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../main.dart';
import '../../data/repositories/routine_repository.dart';
import '../../data/repositories/workout_repository.dart';
import '../../domain/routine_overview.dart';
import '../../domain/training_calendar.dart';
import '../../domain/providers/routine_providers.dart';
import '../../domain/providers/catalog_providers.dart'
    show catalogRepositoryProvider;
import '../layout/responsive_layout.dart';
import '../layout/screen_breakpoints.dart';
import '../theme/colors.dart';
import '../widgets/animated_list_item.dart';
import '../widgets/exercise_thumb.dart' show ExerciseThumb;
import '../widgets/skeleton/error_placeholder.dart';
import '../widgets/skeleton/skeleton_loader.dart';
import 'exercise_info_view.dart';
import 'live_workout_view.dart';
import 'routine_detail_view.dart';
import 'routine_editor_view.dart' show RoutineEditorView;
import 'templates_view.dart';

List<Routine> _orderRoutines(
  List<Routine> routines,
  String? activeRoutineId,
  Map<String, DateTime> lastUsed,
) {
  final ordered = [...routines];
  ordered.sort((a, b) {
    final aActive = a.id == activeRoutineId ? 0 : 1;
    final bActive = b.id == activeRoutineId ? 0 : 1;
    if (aActive != bActive) return aActive - bActive;
    final aLast = lastUsed[a.id] ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bLast = lastUsed[b.id] ?? DateTime.fromMillisecondsSinceEpoch(0);
    final byLast = bLast.compareTo(aLast);
    if (byLast != 0) return byLast;
    return b.createdAt.compareTo(a.createdAt);
  });
  return ordered;
}

List<Routine> _filterRoutines(List<Routine> ordered, String filter) {
  if (filter.isEmpty) return ordered;
  return [
    for (final routine in ordered)
      if (normalizeCategory(routine.category) == filter) routine,
  ];
}

bool _sameRoutineIds(List<Routine> a, List<Routine> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].id != b[i].id) return false;
  }
  return true;
}

/// Lista de rutinas (spec 004 + spec 008, RF-19 a RF-21): header con CTA,
/// indicador de ciclo semanal, chips de filtro, tarjeta destacada con
/// desglose de sesiones, tarjetas secundarias y tarjeta de exploración.
class RoutinesView extends ConsumerStatefulWidget {
  const RoutinesView({super.key});

  @override
  ConsumerState<RoutinesView> createState() => _RoutinesViewState();
}

class _RoutinesViewState extends ConsumerState<RoutinesView> {
  String _filter = '';

  final GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();

  /// Local list of filtered routines for animation synchronization.
  List<Routine> _displayedRoutines = const [];

  @override
  void initState() {
    super.initState();
  }

  void _applyDisplayedDiff(List<Routine> target) {
    final old = _displayedRoutines;
    if (_sameRoutineIds(old, target)) return;
    for (var i = old.length - 1; i >= 0; i--) {
      if (!target.any((r) => r.id == old[i].id)) {
        _removeRoutineAt(i, old[i]);
      }
    }
    _displayedRoutines = target;
    for (var i = 0; i < target.length; i++) {
      if (!old.any((r) => r.id == target[i].id)) {
        _insertRoutineAt(i, target[i]);
      }
    }
  }

  void _insertRoutineAt(int index, Routine routine) {
    if (!mounted) return;
    _listKey.currentState?.insertItem(index, duration: _motionDuration);
  }

  void _removeRoutineAt(int index, Routine routine) {
    final state = _listKey.currentState;
    if (!mounted || state == null) return;
    if (index < 0 || index >= _displayedRoutines.length) return;
    final activeRoutineId = ref.read(activeWorkoutProvider).value?.routineId;
    state.removeItem(
      index,
      (context, animation) => _buildRoutineCard(
        routine: routine,
        animation: animation,
        index: index,
        activeRoutineId: activeRoutineId,
        isRemoving: true,
      ),
      duration: _motionDuration,
    );
    final updated = [..._displayedRoutines]..removeAt(index);
    _displayedRoutines = updated;
  }

  static const Duration _animationDuration = Duration(milliseconds: 300);

  Duration get _motionDuration => MediaQuery.of(context).disableAnimations
      ? Duration.zero
      : _animationDuration;

  Future<void> _openEditor([Routine? routine]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoutineEditorView(
          routine: routine,
          catalogRepository: ref.read(catalogRepositoryProvider),
        ),
      ),
    );
  }

  /// Detalle de solo lectura de la rutina (RF-38). Al volver de editar se
  /// recarga solo: el stream de rutinas ya refleja el cambio en la lista.
  Future<void> _openDetail(Routine routine) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoutineDetailView(
          routine: routine,
          onStart: () => _startRoutine(routine),
          onEdit: () => _openEditor(routine),
        ),
      ),
    );
  }

  Future<void> _exploreTemplates() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const TemplatesView()));
  }

  Future<void> _startRoutine(Routine routine) async {
    try {
      final result = await ref
          .read(routineRepositoryProvider)
          .startWorkoutFromRoutine(routine.id);
      if (!mounted) return;
      if (result.skippedExercises > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${result.skippedExercises} ejercicio(s) de la rutina no '
              'están disponibles',
            ),
          ),
        );
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LiveWorkoutView(workoutId: result.workout.id),
        ),
      );
    } on EmptyRoutineException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _deleteRoutine(Routine routine) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: kSurfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          side: BorderSide(color: kSurfaceContainerHighest),
        ),
        title: const Text('Borrar rutina'),
        content: Text('¿Borrar "${routine.name}"?'),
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

    // Find the index of the routine in the displayed list and animate removal
    final index = _displayedRoutines.indexWhere((r) => r.id == routine.id);
    if (index >= 0) {
      _removeRoutineAt(index, routine);
      // Wait for animation to complete before deleting from repository
      await Future.delayed(_motionDuration);
    }

    if (!mounted) return;
    await ref.read(routineRepositoryProvider).deleteRoutine(routine.id);
  }

  @override
  Widget build(BuildContext context) {
    // Select only the fields needed from each provider to minimize rebuilds
    final routinesAsync = ref.watch(routinesProvider);
    final countsAsync = ref.watch(exerciseCountsProvider);
    final setStatsAsync = ref.watch(routineSetsStatsProvider);
    final lastUsedAsync = ref.watch(routineLastUsedProvider);
    final catalogAsync = ref.watch(routineCatalogProvider);
    final activeWorkoutAsync = ref.watch(activeWorkoutProvider);
    final historyAsync = ref.watch(workoutHistoryProvider);

    final screenHeight = MediaQuery.sizeOf(context).height;

    final routines = routinesAsync.value;
    final lastUsed = lastUsedAsync.value ?? const <String, DateTime>{};
    final ordered = routines == null
        ? const <Routine>[]
        : _orderRoutines(
            routines,
            activeWorkoutAsync.value?.routineId,
            lastUsed,
          );
    final filtered = _filterRoutines(ordered, _filter);

    if (_displayedRoutines.isEmpty && filtered.isNotEmpty) {
      _displayedRoutines = filtered;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : screenHeight;
        return SizedBox(
          width: constraints.maxWidth,
          height: maxHeight,
          child: _RoutinesContent(
            routinesAsync: routinesAsync,
            countsAsync: countsAsync,
            setStatsAsync: setStatsAsync,
            lastUsedAsync: lastUsedAsync,
            catalogAsync: catalogAsync,
            activeWorkoutAsync: activeWorkoutAsync,
            historyAsync: historyAsync,
            orderedRoutines: ordered,
            filteredRoutines: filtered,
            filter: _filter,
            onFilterChanged: (key) => setState(() {
              _filter = key;
            }),
            readDisplayedRoutines: () => _displayedRoutines,
            requestSync: _applyDisplayedDiff,
            listKey: _listKey,
            motionDuration: _motionDuration,
            openEditor: _openEditor,
            openDetail: _openDetail,
            exploreTemplates: _exploreTemplates,
            startRoutine: _startRoutine,
            deleteRoutine: _deleteRoutine,
            buildRoutineCard: _buildRoutineCard,
          ),
        );
      },
    );
  }

  Widget _buildRoutineCard({
    required Routine routine,
    required Animation<double> animation,
    required int index,
    required String? activeRoutineId,
    bool isRemoving = false,
  }) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    Widget card;
    if (index == 0) {
      card = RepaintBoundary(
        key: ValueKey('routine-card-${routine.id}'),
        child: _FeaturedCard(
          routine: routine,
          active: routine.id == activeRoutineId,
          exerciseCount:
              ref.read(exerciseCountsProvider).value?[routine.id] ?? 0,
          stats: ref.read(routineSetsStatsProvider).value?[routine.id],
          breakdown: _breakdownOf(routine),
          exercises: _exercisesOf(routine),
          onDetail: () => _openDetail(routine),
          onEdit: () => _openEditor(routine),
          onDelete: () => _deleteRoutine(routine),
          onTrain: () => _startRoutine(routine),
        ),
      );
    } else {
      card = RepaintBoundary(
        key: ValueKey('routine-card-${routine.id}'),
        child: _SecondaryCard(
          routine: routine,
          exerciseCount:
              ref.read(exerciseCountsProvider).value?[routine.id] ?? 0,
          stats: ref.read(routineSetsStatsProvider).value?[routine.id],
          lastUsed: ref.read(routineLastUsedProvider).value?[routine.id],
          exercises: _exercisesOf(routine),
          onDetail: () => _openDetail(routine),
          onEdit: () => _openEditor(routine),
          onDelete: () => _deleteRoutine(routine),
        ),
      );
    }

    final itemKey = ValueKey('animated-routine-${routine.id}');

    if (reduceMotion || isRemoving) {
      return FadeTransition(
        key: itemKey,
        opacity: isRemoving
            ? ReverseAnimation(animation)
            : const AlwaysStoppedAnimation(1.0),
        child: SlideTransition(
          position: isRemoving
              ? Tween<Offset>(
                  begin: Offset.zero,
                  end: const Offset(0, -0.3),
                ).animate(animation)
              : const AlwaysStoppedAnimation(Offset.zero),
          child: card,
        ),
      );
    }

    return AnimatedListItem(
      key: itemKey,
      index: index,
      animation: animation,
      child: card,
    );
  }

  List<SessionRow> _breakdownOf(Routine routine) {
    final catalog = ref.read(routineCatalogProvider).value ?? const [];
    final exercises = [
      for (final row in catalog)
        if (row.item.routineId == routine.id)
          (muscleGroup: row.exercise.muscleGroup, target: row.exercise.target),
    ];
    return buildSessionBreakdown(
      exercises: exercises,
      targetDays: routine.targetDays,
    );
  }

  /// Ejercicios de la rutina en su orden, para la franja de miniaturas.
  List<Exercise> _exercisesOf(Routine routine) {
    final catalog = ref.read(routineCatalogProvider).value ?? const [];
    return [
      for (final row in catalog)
        if (row.item.routineId == routine.id) row.exercise,
    ];
  }
}

class _RoutinesContent extends ConsumerWidget {
  final AsyncValue<List<Routine>> routinesAsync;
  final AsyncValue<Map<String, int>> countsAsync;
  final AsyncValue<Map<String, RoutineSetsStats>> setStatsAsync;
  final AsyncValue<Map<String, DateTime>> lastUsedAsync;
  final AsyncValue<List<({RoutineExercise item, Exercise exercise})>>
  catalogAsync;
  final AsyncValue<Workout?> activeWorkoutAsync;
  final AsyncValue<List<WorkoutSummary>> historyAsync;
  final List<Routine> orderedRoutines;
  final List<Routine> filteredRoutines;
  final String filter;
  final ValueChanged<String> onFilterChanged;
  final List<Routine> Function() readDisplayedRoutines;
  final ValueChanged<List<Routine>> requestSync;
  final GlobalKey<AnimatedListState> listKey;
  final Duration motionDuration;
  final Future<void> Function([Routine?]) openEditor;
  final Future<void> Function(Routine) openDetail;
  final Future<void> Function() exploreTemplates;
  final Future<void> Function(Routine) startRoutine;
  final Future<void> Function(Routine) deleteRoutine;
  final Widget Function({
    required Routine routine,
    required Animation<double> animation,
    required int index,
    required String? activeRoutineId,
    bool isRemoving,
  })
  buildRoutineCard;

  const _RoutinesContent({
    required this.routinesAsync,
    required this.countsAsync,
    required this.setStatsAsync,
    required this.lastUsedAsync,
    required this.catalogAsync,
    required this.activeWorkoutAsync,
    required this.historyAsync,
    required this.orderedRoutines,
    required this.filteredRoutines,
    required this.filter,
    required this.onFilterChanged,
    required this.readDisplayedRoutines,
    required this.requestSync,
    required this.listKey,
    required this.motionDuration,
    required this.openEditor,
    required this.openDetail,
    required this.exploreTemplates,
    required this.startRoutine,
    required this.deleteRoutine,
    required this.buildRoutineCard,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return routinesAsync.when(
      data: (routines) {
        final counts = countsAsync.value ?? const {};
        final setStats = setStatsAsync.value ?? const {};
        final lastUsed = lastUsedAsync.value ?? const {};
        final activeWorkout = activeWorkoutAsync.value;
        final history = historyAsync.value ?? const [];

        if (!_sameRoutineIds(readDisplayedRoutines(), filteredRoutines)) {
          requestSync(filteredRoutines);
        }

        if (routinesAsync.isLoading) {
          return const _SkeletonRoutinesView();
        }

        return _buildContentScrollView(
          context: context,
          routines: routines,
          orderedRoutines: orderedRoutines,
          counts: counts,
          setStats: setStats,
          lastUsed: lastUsed,
          activeWorkout: activeWorkout,
          history: history,
        );
      },
      loading: () => const _SkeletonRoutinesView(),
      error: (error, stack) => Center(
        child: ErrorPlaceholder(
          message: 'Error al cargar las rutinas',
          onRetry: () => ref.invalidate(routinesProvider),
        ),
      ),
    );
  }

  Widget _buildContentScrollView({
    required BuildContext context,
    required List<Routine> routines,
    required List<Routine> orderedRoutines,
    required Map<String, int> counts,
    required Map<String, RoutineSetsStats> setStats,
    required Map<String, DateTime> lastUsed,
    required Workout? activeWorkout,
    required List<WorkoutSummary> history,
  }) {
    if (routines.isEmpty) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(context: context, openEditor: openEditor),
          const _EmptyRoutines(),
        ],
      );
    }

    final now = DateTime.now();
    final activeRoutineId = activeWorkout?.routineId;
    final week = weekStart(now);
    final sessionsThisWeek = history
        .where((s) => !s.endedAt.isBefore(week))
        .length;
    final firstSession = history.isEmpty
        ? null
        : history.map((s) => s.endedAt).reduce((a, b) => a.isBefore(b) ? a : b);
    final cycleWeek = firstSession == null
        ? 1
        : now.difference(firstSession).inDays ~/ 7 + 1;

    final reserve = HevyScrollReserve.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final sizeClass = windowSizeClassOf(width);
    final margin = adaptiveMarginOf(sizeClass);
    final gutter = adaptiveGutterOf(sizeClass);
    final isWide = sizeClass != WindowSizeClass.compact;

    final headerWidget = _header(context: context, openEditor: openEditor);
    final cycleCard = _CycleCard(
      week: cycleWeek,
      done: sessionsThisWeek,
      goal: orderedRoutines.first.targetDays ?? 4,
    );

    return ListView(
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        margin,
        reserve.top + 8,
        margin,
        reserve.bottom + 32,
      ),
      children: [
        ResponsiveContainer(
          mode: ResponsiveWidthMode.workspace,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sizeClass == WindowSizeClass.expanded ||
                  sizeClass == WindowSizeClass.large)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 3, child: headerWidget),
                    SizedBox(width: gutter),
                    Expanded(flex: 2, child: cycleCard),
                  ],
                )
              else ...[
                headerWidget,
                SizedBox(height: gutter),
                cycleCard,
              ],
              SizedBox(height: gutter),
              _FilterChips(
                total: routines.length,
                selected: filter,
                onSelected: onFilterChanged,
              ),
              SizedBox(height: gutter),
              if (isWide)
                _buildWideRoutinesLayout(
                  sizeClass: sizeClass,
                  activeRoutineId: activeRoutineId,
                  gutter: gutter,
                )
              else
                _buildRoutinesAnimatedList(
                  activeRoutineId: activeRoutineId,
                  counts: counts,
                  setStats: setStats,
                  lastUsed: lastUsed,
                ),
              SizedBox(height: gutter),
              _ExploreCard(onTap: exploreTemplates),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWideRoutinesLayout({
    required WindowSizeClass sizeClass,
    required String? activeRoutineId,
    required double gutter,
  }) {
    final routines = filteredRoutines;
    if (routines.isEmpty) {
      return HevyEmptyState(
        icon: Icons.filter_list_off,
        title: 'No hay rutinas en esta categoría',
        message: 'Prueba con otro filtro o crea una nueva rutina.',
      );
    }

    final featured = buildRoutineCard(
      routine: routines.first,
      animation: const AlwaysStoppedAnimation(1.0),
      index: 0,
      activeRoutineId: activeRoutineId,
    );
    final rest = [
      for (var i = 1; i < routines.length; i++)
        buildRoutineCard(
          routine: routines[i],
          animation: const AlwaysStoppedAnimation(1.0),
          index: i,
          activeRoutineId: activeRoutineId,
        ),
    ];

    if (rest.isEmpty) return featured;

    if (sizeClass == WindowSizeClass.expanded ||
        sizeClass == WindowSizeClass.large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          featured,
          SizedBox(height: gutter),
          ResponsiveBentoGrid(
            compactColumns: 1,
            mediumColumns: 2,
            expandedColumns: 2,
            largeColumns: 3,
            gutter: gutter,
            runSpacing: gutter,
            children: rest,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        featured,
        SizedBox(height: gutter),
        ResponsiveBentoGrid(
          compactColumns: 1,
          mediumColumns: 2,
          expandedColumns: 2,
          largeColumns: 2,
          gutter: gutter,
          runSpacing: gutter,
          children: rest,
        ),
      ],
    );
  }

  Widget _buildRoutinesAnimatedList({
    required String? activeRoutineId,
    required Map<String, int> counts,
    required Map<String, RoutineSetsStats> setStats,
    required Map<String, DateTime> lastUsed,
  }) {
    if (filteredRoutines.isEmpty) {
      return HevyEmptyState(
        icon: Icons.filter_list_off,
        title: 'No hay rutinas en esta categoría',
        message: 'Prueba con otro filtro o crea una nueva rutina.',
      );
    }

    return AnimatedList(
      key: listKey,
      initialItemCount: readDisplayedRoutines().length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemBuilder: (context, index, animation) {
        final routine = readDisplayedRoutines()[index];
        return buildRoutineCard(
          routine: routine,
          animation: animation,
          index: index,
          activeRoutineId: activeRoutineId,
        );
      },
    );
  }

  Widget _header({
    required BuildContext context,
    required Future<void> Function([Routine?]) openEditor,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PLANIFICACIÓN',
                style: textTheme.labelSmall?.copyWith(
                  color: kOnSurfaceVariant,
                  letterSpacing: 0.9,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Mis Rutinas',
                style: textTheme.headlineMedium?.copyWith(
                  color: kOnSurface,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Organiza tus programas de entrenamiento',
                style: textTheme.bodyMedium?.copyWith(
                  color: kOnSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          height: 42,
          child: FilledButton.icon(
            onPressed: () => openEditor(),
            style: FilledButton.styleFrom(
              backgroundColor: kPrimary,
              foregroundColor: kOnPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Nueva'),
          ),
        ),
      ],
    );
  }
}

/// Invitación cuando no hay rutinas (RF-1 de la spec 004, intacta).
class _EmptyRoutines extends ConsumerWidget {
  const _EmptyRoutines();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return HevyEmptyState(
      icon: Icons.fitness_center,
      title: 'Aún no tienes rutinas',
      message: 'Crea una plantilla con tus ejercicios y entrena con ella.',
      actionLabel: 'Nueva rutina',
      onActionTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RoutineEditorView(
            catalogRepository: ref.read(catalogRepositoryProvider),
          ),
        ),
      ),
    );
  }
}

/// Indicador de ciclo semanal (RF-19): semana del ciclo, sesiones
/// completadas de la semana y un punto por sesión objetivo.
class _CycleCard extends StatelessWidget {
  final int week;
  final int done;
  final int goal;

  const _CycleCard({
    required this.week,
    required this.done,
    required this.goal,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dots = goal.clamp(1, 7);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kSurfaceContainerHighest),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: kSurfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: kSurfaceContainerHighest),
            ),
            child: const Icon(
              Icons.calendar_today,
              size: 18,
              color: kPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ciclo Activo: Semana $week',
                  style: textTheme.labelLarge?.copyWith(
                    color: kOnSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$done de $goal sesiones completadas esta semana',
                  style: textTheme.labelSmall?.copyWith(
                    color: kOnSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            children: [
              for (var i = 0; i < dots; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i < done ? kPrimary : kSurfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Chips de filtro por categoría (RF-19), desplazables en horizontal.
class _FilterChips extends StatelessWidget {
  final int total;
  final String selected;
  final ValueChanged<String> onSelected;

  const _FilterChips({
    required this.total,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _chip(context, label: 'Todas ($total)', value: ''),
          for (final filter in kRoutineCategoryFilters)
            _chip(context, label: filter.label, value: filter.key),
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final isSelected = selected == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        key: ValueKey('routine-filter-$value'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelected(value),
        child: Semantics(
          button: true,
          selected: isSelected,
          label: 'Filtro $label',
          child: Container(
            height: 40,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: isSelected
                  ? kSurfaceContainerHighest
                  : kSurfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: textTheme.labelMedium?.copyWith(
                color: isSelected ? kOnSurface : kOnSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta destacada de la rutina (RF-20): franja de acento, badge
/// «En curso», matriz de métricas, desglose de sesiones y acciones.
class _FeaturedCard extends ConsumerWidget {
  final Routine routine;
  final bool active;
  final int exerciseCount;
  final RoutineSetsStats? stats;
  final List<SessionRow> breakdown;
  final List<Exercise> exercises;
  final VoidCallback onDetail;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onTrain;

  const _FeaturedCard({
    required this.routine,
    required this.active,
    required this.exerciseCount,
    required this.stats,
    required this.breakdown,
    required this.exercises,
    required this.onDetail,
    required this.onEdit,
    required this.onDelete,
    required this.onTrain,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final avg = stats == null
        ? 0
        : avgSetsPerSession(
            totalSets: stats!.totalSets,
            exerciseCount: exerciseCount,
          );
    final cells = <(String, String)>[
      if (routine.targetDays != null)
        ('Frecuencia', '${routine.targetDays} d/sem'),
      if (avg > 0) ('Volumen Medio', avg == 1 ? '1 serie' : '$avg series'),
      if (routine.goal != null) ('Objetivo', routine.goal!),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kSurfaceContainerHighest),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (active || routine.targetDays != null)
                      Row(
                        children: [
                          if (active) ...[
                            const _ActiveBadge(),
                            if (routine.targetDays != null)
                              const SizedBox(width: 8),
                          ],
                          if (routine.targetDays != null)
                            Text(
                              'Frecuencia ${routine.targetDays}x',
                              style: textTheme.labelSmall?.copyWith(
                                color: kOnSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    if (active || routine.targetDays != null)
                      const SizedBox(height: 8),
                    Text(
                      routine.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineSmall?.copyWith(
                        color: kOnSurface,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _RoutineMenu(onEdit: onEdit, onDelete: onDelete),
            ],
          ),
          if (cells.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kSurfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kSurfaceContainerHighest),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < cells.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(
                      child: _MetricCell(
                        label: cells[i].$1,
                        value: cells[i].$2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (exercises.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExerciseThumbStrip(exercises: exercises),
          ],
          const SizedBox(height: 12),
          if (breakdown.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kSurfaceContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Sin ejercicios — ábrelos para empezar',
                style: textTheme.labelSmall?.copyWith(color: kOnSurfaceVariant),
              ),
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'DESGLOSE DE SESIONES',
                  style: textTheme.labelSmall?.copyWith(
                    color: kOnSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
                ),
                TextButton.icon(
                  key: const Key('featured-detail'),
                  onPressed: onDetail,
                  style: TextButton.styleFrom(
                    backgroundColor: kSurfaceContainer,
                    foregroundColor: kOnSurface,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Ver detalle'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < breakdown.length; i++)
              _SessionRowTile(row: breakdown[i], index: i),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: breakdown.isEmpty
                    ? Tooltip(
                        message: 'Añade ejercicios a la rutina',
                        child: const _StartButton(
                          label: 'Iniciar Hoy',
                          onPressed: null,
                        ),
                      )
                    : _StartButton(
                        label: 'Iniciar Hoy (${breakdown.first.title})',
                        onPressed: onTrain,
                      ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  tooltip: 'Editar rutina',
                  onPressed: onEdit,
                  style: IconButton.styleFrom(
                    backgroundColor: kSurfaceContainer,
                    foregroundColor: kOnSurface,
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.tune, size: 20),
                ),
              ),
            ],
          ),
        ],
      ), // Close Column (child of Container)
    ); // Close Container from line 885
  }
}

/// Badge «En curso»: solo si hay un workout activo con esa rutina (RF-20).
class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kPrimary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: kPrimary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'EN CURSO',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: kPrimary,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String label;
  final String value;

  const _MetricCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: kOnSurfaceVariant),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.titleMedium?.copyWith(
            color: kOnSurface,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

/// Fila del desglose: número, enfoque, músculos y día asignado.
class _SessionRowTile extends StatelessWidget {
  final SessionRow row;
  final int index;

  const _SessionRowTile({required this.row, required this.index});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: index == 0 ? kSurfaceBright : kSurfaceContainerHighest,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${index + 1}',
              style: textTheme.labelMedium?.copyWith(
                color: index == 0 ? kPrimary : kOnSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: kOnSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  row.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: kOnSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            row.dayLabel,
            style: textTheme.labelSmall?.copyWith(color: kOnSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _StartButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _StartButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: kPrimary,
          foregroundColor: kOnPrimary,
          disabledBackgroundColor: kSurfaceContainerHighest,
          disabledForegroundColor: kOnSurfaceVariant,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.play_arrow, size: 20),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta secundaria (RF-20): etiqueta de nivel, descripción, pills de
/// métricas y footer con el último uso y «Ver detalle».
class _SecondaryCard extends ConsumerWidget {
  final Routine routine;
  final int exerciseCount;
  final RoutineSetsStats? stats;
  final DateTime? lastUsed;
  final List<Exercise> exercises;
  final VoidCallback onDetail;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SecondaryCard({
    required this.routine,
    required this.exerciseCount,
    required this.stats,
    required this.lastUsed,
    required this.exercises,
    required this.onDetail,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final label = routine.level ?? routine.goal ?? routine.category;
    final avg = stats == null
        ? 0
        : avgSetsPerSession(
            totalSets: stats!.totalSets,
            exerciseCount: exerciseCount,
          );
    final rir = stats == null
        ? null
        : rirRangeLabel(stats!.minRir, stats!.maxRir);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label != null)
                      Text(
                        label.toUpperCase(),
                        style: textTheme.labelSmall?.copyWith(
                          color: kOnSurfaceVariant,
                          letterSpacing: 0.8,
                        ),
                      ),
                    if (label != null) const SizedBox(height: 3),
                    Text(
                      routine.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: kOnSurface,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _RoutineMenu(onEdit: onEdit, onDelete: onDelete),
            ],
          ),
          if (routine.description != null) ...[
            const SizedBox(height: 8),
            Text(
              routine.description!,
              style: textTheme.bodyMedium?.copyWith(color: kOnSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (routine.targetDays != null)
                _MetricPill(
                  icon: Icons.event_repeat,
                  label: routine.targetDays == 1
                      ? '1 día / semana'
                      : '${routine.targetDays} días / semana',
                ),
              if (avg > 0)
                _MetricPill(
                  icon: Icons.layers,
                  label: avg == 1 ? '1 serie / sesión' : '$avg series / sesión',
                ),
              if (routine.goal != null)
                _MetricPill(icon: Icons.bolt, label: routine.goal!)
              else if (rir != null)
                _MetricPill(icon: Icons.speed, label: rir),
            ],
          ),
          if (exercises.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExerciseThumbStrip(exercises: exercises),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: kSurfaceContainerHighest)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (lastUsed != null)
                  Text(
                    lastUsedFooter(lastUsed!)!,
                    style: textTheme.labelSmall?.copyWith(
                      color: kOnSurfaceVariant,
                    ),
                  )
                else
                  const SizedBox.shrink(),
                TextButton.icon(
                  key: const Key('secondary-detail'),
                  onPressed: onDetail,
                  style: TextButton.styleFrom(
                    backgroundColor: kSurfaceContainer,
                    foregroundColor: kOnSurface,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('Ver detalle'),
                ),
              ],
            ),
          ),
        ],
      ), // Close Column (child of Container)
    ); // Close Container from line 1272
  }
}

///  Franja de miniaturas de los ejercicios de una rutina (amenda 2026-10-22):
/// muestra los primeros [_visible] y, si quedan más, un contador «+N».
/// Usa `Wrap` en vez de `Row` para no desbordar en móvil estrecho ni con
/// texto escalado; es plana, sin sombras, con el radio del resto de thumbs.
class _ExerciseThumbStrip extends StatelessWidget {
  static const int _visible = 4;

  final List<Exercise> exercises;

  const _ExerciseThumbStrip({required this.exercises});

  @override
  Widget build(BuildContext context) {
    if (exercises.isEmpty) return const SizedBox.shrink();
    final visible = exercises.take(_visible).toList();
    final hidden = exercises.length - visible.length;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final exercise in visible)
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ExerciseInfoView(
                  exercise: exercise,
                  database: localDb,
                  workoutRepository: workoutRepository,
                ),
              ),
            ),
            child: ExerciseThumb(exercise: exercise, size: 44),
          ),
        if (hidden > 0) _MoreThumb(count: hidden),
      ],
    );
  }
}

class _MoreThumb extends StatelessWidget {
  final int count;

  const _MoreThumb({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '+$count',
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: kOnSurfaceVariant, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetricPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: kSurfaceContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: kOnSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: kOnSurface),
          ),
        ],
      ),
    );
  }
}

/// Menú «…» de la tarjeta: editar o borrar (comportamiento de la 004).
class _RoutineMenu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _RoutineMenu({required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: PopupMenuButton<String>(
        tooltip: 'Opciones de la rutina',
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_horiz, size: 20, color: kOnSurfaceVariant),
        onSelected: (value) {
          if (value == 'edit') {
            onEdit();
          } else if (value == 'delete') {
            onDelete();
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'edit', child: Text('Editar')),
          PopupMenuItem(value: 'delete', child: Text('Borrar')),
        ],
      ),
    );
  }
}

/// Tarjeta «Explorar Biblioteca de Plantillas» (RF-21), enlaza a la spec
/// 010 que aún no existe.
class _ExploreCard extends StatelessWidget {
  final VoidCallback onTap;

  const _ExploreCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kSurfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kSurfaceContainerHighest),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: kSurfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: kSurfaceContainerHighest),
              ),
              child: const Icon(Icons.explore, size: 20, color: kPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Explorar Biblioteca de Plantillas',
                    style: textTheme.titleSmall?.copyWith(
                      color: kOnSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Programas verificados de hipertrofia y fuerza',
                    style: textTheme.labelSmall?.copyWith(
                      color: kOnSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward,
              size: 20,
              color: kOnSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton that mimics the exact structure of the routines view using slivers
/// for 1:1 geometry matching. Uses shrinkWrap + NeverScrollableScrollPhysics
/// to work correctly inside AnimatedCrossFade with bounded constraints.
class _SkeletonRoutinesView extends StatelessWidget {
  const _SkeletonRoutinesView();

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SkeletonLoader(
              enabled: true,
              height: 72,
              width: double.infinity,
              borderRadius: 12,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: SkeletonLoader(
              enabled: true,
              height: 88,
              width: double.infinity,
              borderRadius: 12,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SkeletonLoader(
              enabled: true,
              height: 44,
              width: double.infinity,
              borderRadius: 20,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 4)),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SkeletonLoader(
                enabled: true,
                height: 200,
                width: double.infinity,
                borderRadius: 12,
              ),
            ),
            childCount: 3,
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SkeletonLoader(
              enabled: true,
              height: 88,
              width: double.infinity,
              borderRadius: 12,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}
