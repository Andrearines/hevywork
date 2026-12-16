import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../data/repositories/custom_exercise_repository.dart'
    show CustomExerciseRepository;
import '../../data/repositories/workout_repository.dart';
import '../../data/repositories/fatigue_repository.dart'
    show FatigueRepository;
import '../../data/repositories/goal_repository.dart'
    show GoalRepository;
import '../../domain/exercise_stats.dart'
    show ExerciseSetRow, ExerciseKpis, ExerciseTopSet, ExerciseSessionSummary, exerciseKpis;
import '../../domain/goals.dart' show e1RM;
import '../../domain/media.dart';
import '../../domain/units.dart'
    show UnitSystemScope, weightUnitOf, displayWeightKg, formatWeightKg, formatDisplay;
import '../../domain/weight_progress.dart';
import '../../domain/providers/routine_providers.dart'
    show activeWorkoutProvider, workoutRepositoryProvider;
import '../../domain/providers/exercise_info_providers.dart'
    show exerciseDetailProvider, exerciseKpisProvider, exerciseHistoryProvider, exerciseRestSecondsProvider, exerciseMuscleOverrideProvider, catalogRepositoryProvider;
import '../../domain/providers/catalog_providers.dart'
    show customExerciseRepositoryProvider;
import '../../domain/providers/core_providers.dart'
    show appDatabaseProvider;
import '../../app/theme/palette.dart' as palette;
import '../unit_system_scope.dart';
import '../widgets/chart_enums.dart'
    show ProgressMetric, ProgressWindow;
import '../widgets/exercise_thumb.dart';
import '../widgets/muscle_map.dart';
import '../widgets/exercise_progress_chart.dart' as chart_widget;
import '../widgets/skeleton/error_placeholder.dart'
    show ErrorPlaceholder;
import '../widgets/skeleton/skeleton_card.dart'
    show SkeletonCard, SkeletonCardVariant;
import 'custom_exercise_editor_view.dart';
import 'exercise_muscle_editor_view.dart';
import 'live_workout_view.dart';

class ExerciseInfoView extends ConsumerWidget {
  final Exercise exercise;

  const ExerciseInfoView({
    super.key,
    required this.exercise,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch exercise detail for live updates (rest seconds, muscle override, etc.)
    final exerciseDetailAsync = ref.watch(exerciseDetailProvider(exercise.id));
    // Watch KPIs separately
    final kpisAsync = ref.watch(exerciseKpisProvider(exercise.id));
    // Watch history separately (first page)
    final historyAsync = ref.watch(exerciseHistoryProvider((
      exerciseId: exercise.id,
      offset: 0,
      limit: 10,
    )));
    // Watch rest seconds
    final restSecondsAsync = ref.watch(exerciseRestSecondsProvider(exercise.id));
    // Watch muscle override
    final muscleOverrideAsync = ref.watch(exerciseMuscleOverrideProvider(exercise.id));
    // Watch active workout for CTA
    final activeWorkoutAsync = ref.watch(activeWorkoutProvider);

    return exerciseDetailAsync.when(
      data: (exerciseDetail) {
        final exercise = exerciseDetail ?? this.exercise;
        return _ExerciseInfoContent(
          exercise: exercise,
          kpisAsync: kpisAsync,
          historyAsync: historyAsync,
          restSecondsAsync: restSecondsAsync,
          muscleOverrideAsync: muscleOverrideAsync,
          activeWorkoutAsync: activeWorkoutAsync,
        );
      },
      loading: () => const _ExerciseInfoSkeleton(),
      error: (error, stack) => _ExerciseInfoError(
        error: error,
        onRetry: () => ref.invalidate(exerciseDetailProvider(exercise.id)),
      ),
    );
  }
}

class _ExerciseInfoContent extends ConsumerStatefulWidget {
  final Exercise exercise;
  final AsyncValue<ExerciseKpis> kpisAsync;
  final AsyncValue<List<ExerciseSessionSummary>> historyAsync;
  final AsyncValue<int> restSecondsAsync;
  final AsyncValue<bool> muscleOverrideAsync;
  final AsyncValue<Workout?> activeWorkoutAsync;

  const _ExerciseInfoContent({
    required this.exercise,
    required this.kpisAsync,
    required this.historyAsync,
    required this.restSecondsAsync,
    required this.muscleOverrideAsync,
    required this.activeWorkoutAsync,
  });

  @override
  ConsumerState<_ExerciseInfoContent> createState() => _ExerciseInfoContentState();
}

class _ExerciseInfoContentState extends ConsumerState<_ExerciseInfoContent> {
  Map<String, List<String>> _steps = const {};
  String _language = 'es';
  late int _restSeconds;
  File? _gifFile;

  ProgressMetric _selectedMetric = ProgressMetric.e1rm;
  ProgressWindow _selectedWindow = ProgressWindow.threeMonths;

  static const int _historyPageSize = 10;
  final List<ExerciseSessionSummary> _history = [];
  List<ExerciseSessionSummary> _historyUpcoming = const [];
  List<ExerciseSessionSummary> _analyticsHistory = const [];
  bool _historyLoaded = false;
  bool _historyLoading = false;

  /// Loading states per section for skeleton crossfade
  bool _stepsLoading = true;
  bool _analyticsLoading = true;

  /// Error states per section
  Object? _stepsError;
  Object? _analyticsError;

  StreamSubscription<Workout?>? _activeWorkoutSubscription;
  CatalogRepository? _catalogRepository;
  bool _hasMuscleOverride = false;

  @override
  void initState() {
    super.initState();
    _restSeconds = widget.restSecondsAsync.value ?? widget.exercise.restSeconds;
    _hasMuscleOverride = widget.muscleOverrideAsync.value ?? false;
    _catalogRepository = ref.read(catalogRepositoryProvider);
    _loadSteps();
    _loadInitialHistory();
    _gifFile = null;
    _listenActiveWorkout();

    // If no database, mark loading as complete immediately
    if (_catalogRepository == null) {
      _stepsLoading = false;
      _analyticsLoading = false;
    }
  }

  Future<void> _loadSteps() async {
    final database = ref.read(appDatabaseProvider);
    try {
      final rows = await (database.select(
        database.exerciseInstructions,
      )..where((t) => t.exerciseId.equals(widget.exercise.id))).get();

      final grouped = <String, List>{};
      for (final row in rows) {
        grouped.putIfAbsent(row.language, () => []).add(row);
      }

      final steps = <String, List<String>>{};
      grouped.forEach((language, list) {
        list.sort((a, b) => a.stepNumber.compareTo(b.stepNumber));
        steps[language] = [for (final step in list) step.instruction];
      });

      if (!mounted) return;
      setState(() {
        _steps = steps;
        _stepsLoading = false;
        _stepsError = null;
        if (!steps.containsKey(_language) && steps.isNotEmpty) {
          _language = steps.keys.first;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stepsLoading = false;
        _stepsError = e;
      });
    }
  }

  void _listenRest() {
    final repository = _catalogRepository;
    if (repository == null) return;
    ref.listen<AsyncValue<int>>(exerciseRestSecondsProvider(widget.exercise.id), (_, next) {
      if (!mounted) return;
      next.whenData((value) => setState(() => _restSeconds = value));
    });
  }

  void _listenMuscleOverride() {
    ref.listen<AsyncValue<bool>>(exerciseMuscleOverrideProvider(widget.exercise.id), (_, next) {
      if (!mounted) return;
      next.whenData((value) => setState(() => _hasMuscleOverride = value));
    });
  }

  Future<void> _recalculateDerived() async {
    final database = ref.read(appDatabaseProvider);
    final fatigueRepository = FatigueRepository(database);
    final goalRepository = GoalRepository(database);
    await fatigueRepository.recalculate();
    await goalRepository.recalculate();
  }

  void _retrySteps() => _loadSteps();

  void _retryAnalytics() => _loadInitialHistory();

  Future<void> _editMuscles() async {
    final repository = _catalogRepository;
    if (repository == null) return;
    final updated = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        settings: RouteSettings(name: '/catalog/${widget.exercise.id}/muscles/edit'),
        builder: (_) => ExerciseMuscleEditorView(
          exercise: widget.exercise,
          repository: repository,
          recalculateDerived: _recalculateDerived,
        ),
      ),
    );
    if (updated == null || !mounted) return;
    // Invalidate exercise detail to refresh
    ref.invalidate(exerciseDetailProvider(widget.exercise.id));
  }

  void _listenActiveWorkout() {
    _activeWorkoutSubscription = ref.read(workoutRepositoryProvider)
        .watchActiveWorkout()
        .listen((Workout? workout) {
      if (!mounted) return;
      // Active workout is handled by the provider
    });
  }

  Future<void> _loadInitialHistory() async {
    setState(() {
      _analyticsLoading = true;
      _analyticsError = null;
    });
    try {
      final repository = ref.read(workoutRepositoryProvider);
      final history = await repository.exerciseHistory(
        exerciseId: widget.exercise.id,
        limit: 50,
      );
      if (!mounted) return;
      setState(() {
        _analyticsHistory = history;
        _history
          ..clear()
          ..addAll(history.take(_historyPageSize));
        _historyLoaded = true;
        _analyticsLoading = false;
        _analyticsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyticsLoading = false;
        _analyticsError = e;
      });
    }
  }

  Future<void> _loadMoreHistory() async {
    if (_historyLoading || _historyUpcoming.isEmpty) return;
    setState(() => _historyLoading = true);
    try {
      final repository = ref.read(workoutRepositoryProvider);
      final more = await repository.exerciseHistory(
        exerciseId: widget.exercise.id,
        offset: _history.length,
        limit: _historyPageSize,
      );
      if (!mounted) return;
      setState(() {
        _historyUpcoming = more;
        _history.addAll(more);
        _historyLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _historyLoading = false);
    }
  }

  @override
  void dispose() {
    _activeWorkoutSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final kpis = widget.kpisAsync.value ?? ExerciseKpis.empty;

    return Scaffold(
      backgroundColor: palette.kSurface,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // SCR-1: Context bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                          tooltip: 'Volver',
                          onPressed: () => Navigator.pop(context),
                          color: palette.kOnSurfaceVariant,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: const [
                              Text(
                                'BASE DE DATOS',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.8,
                                  color: palette.kOnSurfaceVariant,
                                ),
                              ),
                              Text(
                                'Detalle de Ejercicio',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: palette.kOnSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.star_border_rounded, size: 22),
                          tooltip: 'Favorito',
                          onPressed: () {},
                          color: palette.kOnSurfaceVariant,
                        ),
                        if (exercise.origin == 'custom')
                          IconButton(
                            key: const Key('custom-edit'),
                            icon: const Icon(Icons.edit_outlined, size: 22),
                            tooltip: 'Editar ejercicio',
                            onPressed: _editCustom,
                            color: palette.kOnSurfaceVariant,
                          )
                        else
                          IconButton(
                            icon: const Icon(Icons.more_vert, size: 22),
                            tooltip: 'Más opciones',
                            onPressed: () {},
                            color: palette.kOnSurfaceVariant,
                          ),
                      ],
                    ),
                  ),
                  const Divider(
                    height: 1,
                    color: palette.kSurfaceContainerHighest,
                  ),
                  // SCR-2: Identidad
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _buildIdentityBadgesWithTitle(exercise),
                  ),
                  // SCR-3: Media / GIF
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: ExerciseHero(
                      tag: exerciseHeroTag(exercise.id),
                      child: _buildMedia(exercise),
                    ),
                  ),
                  // SCR-4: KPI 2×2 with skeleton
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: _buildKpiSection(kpis),
                  ),
                  // SCR-5: Gráfico de progresión with skeleton
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: _buildChartSection(),
                  ),
                  // SCR-6: Biomecánica & Cues with skeleton
                  const Padding(
                    padding: EdgeInsets.fromLTRB(0, 24, 0, 0),
                    child: Divider(
                      height: 1,
                      color: palette.kSurfaceContainerHighest,
                    ),
                  ),
                  _buildBiomechanicsSection(exercise),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _buildActivationSection(exercise),
                  ),
                  // SCR-7: Historial de sesiones with skeleton
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: _buildHistorySection(),
                  ),
                  // SCR-9: Descanso
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: _buildRestSetting(),
                  ),
                  if (exercise.attribution != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(
                        exercise.attribution!,
                        style: const TextStyle(
                          fontSize: 10,
                          color: palette.kOutline,
                        ),
                      ),
                    ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildCTABar(),
    );
  }

  Widget _buildMedia(Exercise exercise) {
    final local = _localMedia(exercise);

    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: palette.kSurfaceContainer,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.fromBorderSide(
          BorderSide(color: palette.kSurfaceContainerHighest),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: _gifFile != null
          ? FutureBuilder<File?>(
              future: Future.value(_gifFile),
              builder: (context, snapshot) {
                final file = snapshot.data;
                if (file != null) {
                  final dpi = (MediaQuery.of(context).devicePixelRatio * 220)
                      .round();
                  return Image.file(
                    file,
                    fit: BoxFit.contain,
                    scale: 1.0,
                    cacheWidth: dpi,
                    cacheHeight: dpi,
                  );
                }
                return local;
              },
            )
          : local,
    );
  }

  Widget _localMedia(Exercise exercise) {
    final imagePath = exercise.imagePath;
    if (imagePath == null) return const ThumbFallback(radius: 16);
    if (exercise.origin == 'custom') {
      return Image.file(
        File(imagePath),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const ThumbFallback(radius: 16),
      );
    }
    return Image.asset(
      thumbAsset(imagePath),
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const ThumbFallback(radius: 16),
    );
  }

  Future<void> _editCustom() async {
    final updated = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        settings: RouteSettings(name: '/catalog/custom/${widget.exercise.id}/edit'),
        builder: (_) => CustomExerciseEditorView(
          repository: ref.read(customExerciseRepositoryProvider),
          exercise: widget.exercise,
        ),
      ),
    );
    if (updated == null || !mounted) return;
    // The exercise detail provider will update automatically
    ref.invalidate(exerciseDetailProvider(widget.exercise.id));
  }

  Widget _buildIdentityBadgesWithTitle(Exercise exercise) {
    final muscleLabelText = muscleLabel(exercise.target);
    final exerciseName = Flexible(
      child: ExerciseHero(
        tag: exerciseHeroNameTag(exercise.id),
        child: Text(
          exercise.name,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: palette.kOnSurface,
            height: 1.2,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );

    // TIER S · 1RM chip alongside the title (conserved from spec 015/019 convention)
    final tierChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: palette.kSurfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        'TIER S · 1RM',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: palette.kPrimary,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [exerciseName, const Spacer(), tierChip],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _badge(exercise.equipment),
            _badge(exercise.bodyPart),
            _badgeHighlight(muscleLabelText),
            if (exercise.secondaryMuscles != null &&
                exercise.secondaryMuscles!.isNotEmpty)
              ..._secondaryMuscleBadges(exercise.secondaryMuscles!),
            if (_hasMuscleOverride && exercise.origin == 'catalog')
              _badge('Personalizado'),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            key: const Key('edit-muscles'),
            onPressed: _catalogRepository == null ? null : _editMuscles,
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('Editar músculos'),
          ),
        ),
      ],
    );
  }

  List<Widget> _secondaryMuscleBadges(String secondaries) {
    final muscles = _parseSecondaryMuscles(secondaries);
    return muscles.map((m) => _badge(muscleLabel(m))).toList();
  }

  Widget _badge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: const BoxDecoration(
        color: palette.kSurfaceContainerHighest,
        borderRadius: BorderRadius.all(Radius.circular(4)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: palette.kOnSurfaceVariant,
        ),
      ),
    );
  }

  Widget _badgeHighlight(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.kSurfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        border: Border.all(color: palette.kOnSurface.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: palette.kOnSurface,
        ),
      ),
    );
  }

  Widget _buildLanguageSwitch() {
    final languages = _steps.keys.toList()..sort();
    return Wrap(
      spacing: 8,
      children: [
        for (final language in languages)
          ChoiceChip(
            label: Text(language.toUpperCase()),
            selected: language == _language,
            onSelected: (_) => setState(() => _language = language),
            showCheckmark: false,
            selectedColor: palette.kSurfaceContainerHighest,
            backgroundColor: palette.kSurfaceContainerLow,
            side: const BorderSide(color: palette.kSurfaceContainerHighest),
            labelStyle: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: language == _language
                  ? palette.kPrimary
                  : palette.kOnSurfaceVariant,
            ),
          ),
      ],
    );
  }

  Widget _buildStep(int index, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              index.toString().padLeft(2, '0'),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: palette.kOutline,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: palette.kOnSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRestSetting() {
    final theme = Theme.of(context);
    final label = Text(
      'Descanso por defecto',
      style: theme.textTheme.bodyLarge?.copyWith(color: palette.kOnSurface),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$_restSeconds s',
          style: theme.textTheme.titleMedium?.copyWith(
            color: palette.kPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        IconButton(
          key: const Key('rest-detail-minus'),
          tooltip: 'Reducir 15 s',
          onPressed: _restSeconds > 15 ? () => _changeRest(-15) : null,
          icon: const Icon(
            Icons.remove_rounded,
            color: palette.kOnSurfaceVariant,
          ),
          visualDensity: VisualDensity.standard,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          style: IconButton.styleFrom(
            backgroundColor: palette.kSurfaceContainerHighest,
            shape: const StadiumBorder(),
          ),
        ),
        IconButton(
          key: const Key('rest-detail-plus'),
          tooltip: 'Aumentar 15 s',
          onPressed: _restSeconds < 300 ? () => _changeRest(15) : null,
          icon: const Icon(Icons.add_rounded, color: palette.kOnSurfaceVariant),
          visualDensity: VisualDensity.standard,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          style: IconButton.styleFrom(
            backgroundColor: palette.kSurfaceContainerHighest,
            shape: const StadiumBorder(),
          ),
        ),
      ],
    );
    const icon = Icon(
      Icons.timer_outlined,
      size: 18,
      color: palette.kOnSurfaceVariant,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(
        color: palette.kSurfaceContainer,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 280) {
            return Column(
              children: [
                Row(
                  children: [
                    icon,
                    const SizedBox(width: 10),
                    Expanded(child: label),
                  ],
                ),
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: controls),
              ],
            );
          }
          return Row(
            children: [
              icon,
              const SizedBox(width: 10),
              Expanded(child: label),
              controls,
            ],
          );
        },
      ),
    );
  }

  Future<void> _changeRest(int deltaSeconds) async {
    final next = (_restSeconds + deltaSeconds).clamp(15, 300);
    setState(() => _restSeconds = next);
    await _catalogRepository?.updateRestSeconds(widget.exercise.id, next);
  }

  Duration _animationDuration(BuildContext context) {
    return MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
  }

  CrossFadeState _crossFadeState(bool loading, Object? error) {
    if (error != null) return CrossFadeState.showSecond;
    return loading ? CrossFadeState.showFirst : CrossFadeState.showSecond;
  }

  Widget _sectionCrossFade({
    required CrossFadeState state,
    required Widget first,
    required Widget second,
  }) {
    if (MediaQuery.of(context).disableAnimations) {
      return state == CrossFadeState.showFirst ? first : second;
    }
    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 200),
      firstCurve: Curves.easeInOutCubic,
      secondCurve: Curves.easeInOutCubic,
      crossFadeState: state,
      firstChild: first,
      secondChild: second,
    );
  }

  Widget _buildKpiSection(ExerciseKpis kpis) {
    return _sectionCrossFade(
      state: _crossFadeState(_analyticsLoading, _analyticsError),
      first: const SkeletonCard(
        variant: SkeletonCardVariant.kpis,
        enabled: true,
      ),
      second: _analyticsError != null
          ? ErrorPlaceholder(
              message: 'Error al cargar los KPIs',
              onRetry: _retryAnalytics,
            )
          : _buildKpiGrid(kpis),
    );
  }

  Widget _buildChartSection() {
    return _sectionCrossFade(
      state: _crossFadeState(_analyticsLoading, _analyticsError),
      first: const SkeletonCard(
        variant: SkeletonCardVariant.chart,
        enabled: true,
      ),
      second: _analyticsError != null
          ? ErrorPlaceholder(
              message: 'Error al cargar el gráfico',
              onRetry: _retryAnalytics,
            )
          : _buildProgressChartSection(),
    );
  }

  Widget _buildBiomechanicsSection(Exercise exercise) {
    final isExpanded = true; // ExpansionTile starts expanded
    final stepCount = _steps[_language]?.length ?? 0;
    return _sectionCrossFade(
      state: _crossFadeState(_stepsLoading, _stepsError),
      first: SkeletonCard(
        variant: SkeletonCardVariant.biomechanics,
        enabled: true,
        isExpanded: isExpanded,
        rowCount: stepCount > 0 ? stepCount : 4,
      ),
      second: _stepsError != null
          ? ErrorPlaceholder(
              message: 'Error al cargar la biomecánica',
              onRetry: _retrySteps,
            )
          : _buildCuesSection(exercise),
    );
  }

  Widget _buildActivationSection(Exercise exercise) {
    // Use ref.select for rest seconds to avoid rebuild when other exercise data changes
    ref.watch(exerciseRestSecondsProvider(widget.exercise.id).select((AsyncValue<int> value) => value.value ?? exercise.restSeconds));
    return _sectionCrossFade(
      state: _crossFadeState(false, null), // No loading for activation since it uses exercise data directly
      first: const SizedBox.shrink(),
      second: _buildActivationBar(exercise),
    );
  }

  Widget _buildHistorySection() {
    return _sectionCrossFade(
      state: _crossFadeState(_analyticsLoading || !_historyLoaded, _analyticsError),
      first: const SkeletonCard(
        variant: SkeletonCardVariant.history,
        enabled: true,
        rowCount: 4,
      ),
      second: _analyticsError != null
          ? ErrorPlaceholder(
              message: 'Error al cargar el historial',
              onRetry: _retryAnalytics,
            )
          : _buildSessionHistory(),
    );
  }

  Widget _buildProgressChartSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Chart metric tabs (1RM Estimado / Carga Máx (kg) / Volumen)
        _buildChartMetricTabs(),
        const SizedBox(height: 8),
        // Timeframe filters (1M / 3M / 6M / 1A / Todo)
        _buildChartWindowTabs(),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: _animationDuration(context),
          switchInCurve: Curves.easeInOutCubic,
          switchOutCurve: Curves.easeInOutCubic,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: child,
            );
          },
          layoutBuilder: (currentChild, previousChildren) {
            final children = <Widget>[
              ...previousChildren,
            ];
            if (currentChild != null) {
              children.add(currentChild);
            }
            return Stack(
              fit: StackFit.passthrough,
              children: children,
            );
          },
          child: chart_widget.ExerciseProgressChart(
            key: ValueKey<ProgressMetric>(_selectedMetric),
            sessions: _analyticsHistory,
            metric: _selectedMetric,
            window: _selectedWindow,
            onMetricChanged: (metric) => setState(() => _selectedMetric = metric),
            onWindowChanged: (window) => setState(() => _selectedWindow = window),
          ),
        ),
      ],
    );
  }

  Widget _buildChartMetricTabs() {
    final List<String> metricLabels = [
      '1RM Estimado',
      'Carga Máx (kg)',
      'Volumen',
    ];
    final List<ProgressMetric> metrics = [
      ProgressMetric.e1rm,
      ProgressMetric.load,
      ProgressMetric.volume,
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(metricLabels.length, (index) {
        final isSelected = _selectedMetric == metrics[index];
        return ChoiceChip(
          label: Text(
            metricLabels[index],
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isSelected ? palette.kPrimary : palette.kOnSurfaceVariant,
              letterSpacing: 0.6,
            ),
          ),
          selected: isSelected,
          onSelected: (_) => setState(() => _selectedMetric = metrics[index]),
          showCheckmark: false,
          selectedColor: palette.kSurfaceContainerHighest,
          backgroundColor: palette.kSurfaceContainerLow,
          side: BorderSide(color: palette.kSurfaceContainerHighest),
          labelStyle: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.kPrimary,
          ),
        );
      }),
    );
  }

  Widget _buildChartWindowTabs() {
    final List<String> windowLabels = ['1M', '3M', '6M', '1A', 'Todo'];
    final List<ProgressWindow> windows = [
      ProgressWindow.oneMonth,
      ProgressWindow.threeMonths,
      ProgressWindow.sixMonths,
      ProgressWindow.oneYear,
      ProgressWindow.all,
    ];

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List.generate(windowLabels.length, (index) {
        final isSelected = _selectedWindow == windows[index];
        return ChoiceChip(
          label: Text(
            windowLabels[index],
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isSelected ? palette.kPrimary : palette.kOnSurfaceVariant,
              letterSpacing: 0.6,
            ),
          ),
          selected: isSelected,
          onSelected: (_) => setState(() => _selectedWindow = windows[index]),
          showCheckmark: false,
          selectedColor: palette.kSurfaceContainerHighest,
          backgroundColor: palette.kSurfaceContainerLow,
          side: BorderSide(color: palette.kSurfaceContainerHighest),
          labelStyle: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: palette.kPrimary,
          ),
        );
      }),
    );
  }

  Widget _buildKpiGrid(ExerciseKpis kpis) {
    final units = UnitSystemScope.of(context);
    final weightUnit = weightUnitOf(units);

    final bestE1rmText = kpis.bestE1rm != null
        ? '${formatWeightKg(kpis.bestE1rm!, units)} $weightUnit'
        : '--';

    final prDelta = kpis.secondBestE1rm != null && kpis.bestE1rm != null
        ? '${formatDisplay(kpis.bestE1rm! - kpis.secondBestE1rm!)} PR'
        : '';

    final bestE1rmDate = kpis.bestE1rmAt != null
        ? 'Basado en Epley · ${_sessionDateLabel(kpis.bestE1rmAt!)}'
        : 'Sin series completadas';

    final maxLoadText = kpis.topSet != null
        ? '${formatWeightKg(kpis.topSet!.weightKg, units)} $weightUnit'
        : '--';

    final maxLoadSub = kpis.topSet != null
        ? 'Top Set · ${kpis.topSet!.reps} reps @ RIR ${kpis.topSet!.rir ?? 0}'
        : 'Sin series completadas';

    final maxVolumeText = kpis.maxSessionVolume != null
        ? '${formatWeightKg(kpis.maxSessionVolume!, units)} $weightUnit'
        : '--';

    final maxVolumeSub = kpis.maxSessionVolume != null
        ? 'Récord en 1 sesión (${kpis.maxSessionVolumeSets} sets)'
        : 'Sin series completadas';

    final totalSetsText = kpis.sessionCount > 0
        ? '${kpis.totalSets} series'
        : '--';

    final totalSetsSub = kpis.sessionCount > 0
        ? '${kpis.sessionCount} entrenamientos reg.'
        : 'Sin series completadas';

    Widget kpiCard({
      required String label,
      required String value,
      String? subtitle,
      String? chip,
      IconData? actionIcon,
    }) {
      return Container(
        decoration: BoxDecoration(
          color: palette.kSurfaceContainer,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          border: Border.fromBorderSide(
            BorderSide(color: palette.kSurfaceContainerHighest),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: palette.kOnSurfaceVariant,
                      ),
                    ),
                  ),
                  if (chip != null && chip.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: palette.kSurfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        chip,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: palette.kOnSurface,
                        ),
                      ),
                    ),
                  if (actionIcon != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      actionIcon,
                      size: 16,
                      color: palette.kOnSurfaceVariant,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: palette.kOnSurface,
                  height: 1.1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: palette.kOnSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: kpiCard(
                label: '1RM Estimado',
                value: bestE1rmText,
                subtitle: bestE1rmDate,
                chip: prDelta.isNotEmpty ? prDelta : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: kpiCard(
                label: 'Carga Máxima',
                value: maxLoadText,
                subtitle: maxLoadSub,
                actionIcon: Icons.open_in_new_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: kpiCard(
                label: 'Volumen Máx.',
                value: maxVolumeText,
                subtitle: maxVolumeSub,
                actionIcon: Icons.trending_up_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: kpiCard(
                label: 'Total Series',
                value: totalSetsText,
                subtitle: totalSetsSub,
                actionIcon: Icons.history_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCuesSection(Exercise exercise) {
    final steps = _steps[_language] ?? const <String>[];

    return ExpansionTile(
      initiallyExpanded: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
      title: Row(
        children: [
          const Icon(
            Icons.tune_rounded,
            size: 18,
            color: palette.kOnSurfaceVariant,
          ),
          const SizedBox(width: 10),
          const Flexible(
            child: Text(
              'Biomecánica & Cues Técnicos',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: palette.kOnSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      children: [
        const SizedBox(height: 8),
        if (steps.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Sin instrucciones disponibles',
              style: TextStyle(fontSize: 14, color: palette.kOnSurfaceVariant),
            ),
          )
        else
          for (var i = 0; i < steps.length; i++) _buildStep(i + 1, steps[i]),
        if (_steps.length > 1) ...[
          const SizedBox(height: 8),
          _buildLanguageSwitch(),
          const SizedBox(height: 8),
        ] else
          const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildActivationBar(Exercise exercise) {
    final primaryTarget = exercise.target;
    final secondaryMuscles = exercise.secondaryMuscles;
    final secondaryList = _parseSecondaryMuscles(secondaryMuscles);

    final primaryFlex = 7;
    final secondaryFlex = secondaryList.isEmpty ? 0 : 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 4,
          children: [
            const Text(
              'Distribución de activación',
              style: TextStyle(fontSize: 12, color: palette.kOnSurfaceVariant),
            ),
            Text(
              'Foco Principal: ${muscleLabel(primaryTarget)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: palette.kOnSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(4)),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(
                  flex: primaryFlex,
                  child: Container(color: palette.kOnSurface),
                ),
                if (secondaryList.isNotEmpty)
                  Expanded(
                    flex: secondaryFlex,
                    child: Container(color: palette.kSurfaceContainerHighest),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 16,
          children: [
            _muscleChip(
              muscleLabel(primaryTarget),
              '${(primaryFlex * 100 / (primaryFlex + secondaryFlex)).round()}%',
              palette.kOnSurface,
            ),
            if (secondaryList.isNotEmpty)
              for (var i = 0; i < secondaryList.length; i++)
                _muscleChip(
                  muscleLabel(secondaryList[i]),
                  '${(secondaryFlex * 100 / (primaryFlex + secondaryFlex) / secondaryList.length).round()}%',
                  palette.kOnSurfaceVariant,
                ),
          ],
        ),
      ],
    );
  }

  List<String> _parseSecondaryMuscles(String? secondaryMuscles) {
    if (secondaryMuscles == null || secondaryMuscles.isEmpty) return [];
    try {
      final decoded = jsonDecode(secondaryMuscles);
      if (decoded is! List) return [];
      return decoded
          .whereType<String>()
          .map((item) => item.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Widget _muscleChip(String label, String percent, Color dotColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label $percent',
          style: const TextStyle(
            fontSize: 11,
            color: palette.kOnSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildSessionHistory() {
    if (!_historyLoaded) return const SizedBox.shrink();
    if (_history.isEmpty) return _buildHistoryEmpty();

    final bestE1rm = exerciseKpis(_history).bestE1rm;
    final units = UnitSystemScope.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                'Historial de Sesiones',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.kOnSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${_history.length + _historyUpcoming.length} registros',
                style: const TextStyle(
                  fontSize: 12,
                  color: palette.kOnSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildExpandedSessionCard(
          _history.first,
          bestE1rm: bestE1rm,
          units: units,
        ),
        for (final session in _history.skip(1))
          _buildCondensedSessionCard(session, units: units),
        if (_historyUpcoming.isNotEmpty || _historyLoading) ...[
          const SizedBox(height: 12),
          _buildLoadMoreButton(),
        ],
      ],
    );
  }

  Widget _buildHistoryEmpty() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'Sin sesiones con este ejercicio',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: palette.kOnSurfaceVariant),
      ),
    );
  }

  Widget _buildExpandedSessionCard(
    ExerciseSessionSummary session, {
    required double? bestE1rm,
    required String units,
  }) {
    final rirMean = session.rirMean;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 0),
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: palette.kSurfaceContainer,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSessionHeader(session, units: units),
          const SizedBox(height: 10),
          _buildSetTable(session, bestE1rm: bestE1rm, units: units),
          const SizedBox(height: 8),
          Text(
            rirMean != null
                ? 'RPE Promedio: ${formatDisplay(10 - rirMean)}'
                : 'RIR medio: —',
            style: const TextStyle(
              fontSize: 11,
              color: palette.kOnSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCondensedSessionCard(
    ExerciseSessionSummary session, {
    required String units,
  }) {
    final top = exerciseKpis([session]).topSet;
    final weight = weightUnitOf(units);
    final topText = top != null
        ? 'Top: ${formatWeightKg(top.weightKg, units)} $weight × ${top.reps} reps'
        : '';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: palette.kSurfaceContainer,
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSessionHeader(session, units: units),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: const BoxDecoration(
              color: palette.kSurfaceContainerLow,
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.autorenew_rounded,
                  size: 14,
                  color: palette.kOnSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${session.completedSetCount} sets completados',
                    style: const TextStyle(
                      fontSize: 12,
                      color: palette.kOnSurface,
                    ),
                  ),
                ),
                if (topText.isNotEmpty)
                  Text(
                    topText,
                    style: const TextStyle(
                      fontSize: 11,
                      color: palette.kOnSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionHeader(
    ExerciseSessionSummary session, {
    required String units,
  }) {
    final name = session.name;
    final title = (name == null || name.isEmpty) ? 'Sesión' : name;
    final weight = weightUnitOf(units);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: palette.kPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.kOnSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '${_sessionDateLabel(session.endedAt)} · '
                '${_relativeLabel(session.endedAt)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: palette.kOnSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${formatWeightKg(session.volumeKg, units)} $weight',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: palette.kOnSurface,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Volumen total',
              style: TextStyle(fontSize: 10, color: palette.kOnSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSetTable(
    ExerciseSessionSummary session, {
    required double? bestE1rm,
    required String units,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      decoration: const BoxDecoration(
        color: palette.kSurfaceContainerLow,
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      child: Column(
        children: [
          _buildSetHeaderRow(),
          for (var i = 0; i < session.sets.length; i++)
            _buildSetRow(
              session.sets[i],
              index: i,
              isLast: i == session.sets.length - 1,
              bestE1rm: bestE1rm,
              units: units,
            ),
        ],
      ),
    );
  }

  Widget _buildSetHeaderRow() {
    const headerStyle = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
      color: palette.kOnSurfaceVariant,
    );
    return Container(
      padding: const EdgeInsets.only(bottom: 6),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: palette.kSurfaceContainerHighest),
        ),
      ),
      child: const Row(
        children: [
          SizedBox(width: 56, child: Text('SET', style: headerStyle)),
          Expanded(
            child: Text(
              'PESO × REPS',
              textAlign: TextAlign.center,
              style: headerStyle,
            ),
          ),
          SizedBox(
            width: 44,
            child: Text('RIR', textAlign: TextAlign.center, style: headerStyle),
          ),
          SizedBox(
            width: 52,
            child: Text('E1RM', textAlign: TextAlign.center, style: headerStyle),
          ),
        ],
      ),
    );
  }

  Widget _buildSetRow(
    ExerciseSetRow set,
    {required int index, required bool isLast, required double? bestE1rm, required String units}
  ) {
    final weight = weightUnitOf(units);
    final e1rm = set.completed ? e1RM(weightKg: set.weightKg, reps: set.reps, rir: set.rir ?? 0) : null;
    final isPR = e1rm != null && bestE1rm != null && e1rm >= bestE1rm;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: palette.kSurfaceContainerHighest),
              ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              '${index + 1}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: set.completed ? palette.kOnSurface : palette.kOnSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              set.completed
                  ? '${formatWeightKg(set.weightKg, units)} $weight × ${set.reps}'
                  : 'Pendiente',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: set.completed ? palette.kOnSurface : palette.kOnSurfaceVariant,
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              set.completed ? '${set.rir ?? 0}' : '—',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: set.completed ? palette.kOnSurface : palette.kOnSurfaceVariant,
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              e1rm != null
                  ? '${formatWeightKg(e1rm, units)} $weight${isPR ? ' ★' : ''}'
                  : '—',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isPR ? FontWeight.w700 : FontWeight.w400,
                color: isPR ? palette.kPrimary : palette.kOnSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadMoreButton() {
    return Center(
      child: TextButton(
        onPressed: _historyLoading ? null : _loadMoreHistory,
        child: _historyLoading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Cargar más'),
      ),
    );
  }

  Widget _buildCTABar() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        decoration: const BoxDecoration(
          color: palette.kSurface,
          border: Border(top: BorderSide(color: palette.kSurfaceContainerHighest)),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => LiveWorkoutView(
                      workoutId: widget.activeWorkoutAsync.value?.id ??
                          (widget.activeWorkoutAsync.value == null
                              ? ''
                              : ''),
                    ),
                  ),
                ).then((_) {
                  if (!mounted) return;
                  // The active workout provider will handle the state
                }),
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Nuevo ejercicio'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: widget.activeWorkoutAsync.value == null
                    ? () async {
                        final workout = await ref.read(workoutRepositoryProvider).startWorkout();
                        if (!mounted) return;
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => LiveWorkoutView(workoutId: workout.id),
                          ),
                        );
                      }
                    : () {
                        if (widget.activeWorkoutAsync.value != null) {
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => LiveWorkoutView(
                                workoutId: widget.activeWorkoutAsync.value!.id,
                              ),
                            ),
                          );
                        }
                      },
                icon: const Icon(Icons.fitness_center, size: 20),
                label: Text(
                  widget.activeWorkoutAsync.value == null
                      ? 'Iniciar entreno'
                      : 'Continuar sesión',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _sessionDateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  String _relativeLabel(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date).inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Ayer';
    if (diff < 7) return 'Hace $diff días';
    return _sessionDateLabel(date);
  }
}

class _ExerciseInfoSkeleton extends StatelessWidget {
  const _ExerciseInfoSkeleton();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: palette.kSurface,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SkeletonCard(
                  variant: SkeletonCardVariant.kpis,
                  enabled: true,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SkeletonCard(
                  variant: SkeletonCardVariant.chart,
                  enabled: true,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SkeletonCard(
                  variant: SkeletonCardVariant.biomechanics,
                  enabled: true,
                  isExpanded: true,
                  rowCount: 4,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SkeletonCard(
                  variant: SkeletonCardVariant.activation,
                  enabled: true,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SkeletonCard(
                  variant: SkeletonCardVariant.history,
                  enabled: true,
                  rowCount: 4,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }
}

class _ExerciseInfoError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const _ExerciseInfoError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: palette.kSurface,
      body: SafeArea(
        child: Center(
          child: ErrorPlaceholder(
            message: 'Error al cargar el ejercicio',
            onRetry: onRetry,
          ),
        ),
      ),
    );
  }
}
