import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database.dart';
import '../../main.dart';
import '../../data/repositories/catalog_repository.dart'
    show CatalogRepository, ExercisesPage;
import '../../data/repositories/workout_repository.dart'
    show WorkoutRepository, Workout;
import '../../domain/exercise_filter.dart';
import '../../domain/providers/catalog_providers.dart';
import '../../domain/providers/routine_providers.dart'
    show activeWorkoutProvider, workoutRepositoryProvider;
import '../layout/responsive_layout.dart';
import '../layout/screen_breakpoints.dart';
import '../theme/colors.dart';
import '../widgets/common/index.dart';
import '../widgets/exercise_filter_bar.dart';
import '../widgets/exercise_list.dart' show ExerciseList;
import '../widgets/exercise_thumb.dart';
import '../widgets/skeleton/error_placeholder.dart';
import '../widgets/skeleton/skeleton_grid.dart';
import 'custom_exercise_editor_view.dart';
import 'exercise_info_view.dart';
import 'live_workout_view.dart';

class CatalogView extends ConsumerStatefulWidget {
  const CatalogView({super.key});

  @override
  ConsumerState<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends ConsumerState<CatalogView> {
  static const _pageSize = 50;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  Timer? _searchDebounce;

  ExerciseFilter _filter = const ExerciseFilter();
  int _generation = 0;

  /// RF-1: solo busca con ≥ 2 caracteres; con menos no filtra por texto.
  String get _effectiveQuery =>
      _searchCtrl.text.trim().length >= 2 ? _searchCtrl.text : '';

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final position = _scrollCtrl.position;
    if (position.extentAfter <= position.maxScrollExtent * 0.2) {
      _loadMore();
    }
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      ref.invalidate(
        exerciseSearchProvider((
          query: _effectiveQuery,
          filter: _filter,
          offset: 0,
          pageSize: _pageSize,
        )),
      );
    });
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    setState(() => _filter = const ExerciseFilter());
    ref.invalidate(
      exerciseSearchProvider((
        query: _effectiveQuery,
        filter: _filter,
        offset: 0,
        pageSize: _pageSize,
      )),
    );
  }

  Future<void> _createCustom() async {
    await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/catalog/custom/new'),
        builder: (_) => CustomExerciseEditorView(
          repository: ref.read(customExerciseRepositoryProvider),
        ),
      ),
    );
  }

  Future<void> _startOrResume(Workout? active) async {
    final workout =
        active ?? await ref.read(workoutRepositoryProvider).startWorkout();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LiveWorkoutView(workoutId: workout.id)),
    );
  }

  void _openExercise(Exercise exercise) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExerciseInfoView(
          exercise: exercise,
          database: localDb,
          workoutRepository: workoutRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Select only the catalog length to avoid rebuilds when the full list changes
    final catalogLength = ref.watch(
      exerciseCatalogProvider.select(
        (AsyncValue<List<Exercise>> value) => value.value?.length ?? 0,
      ),
    );
    // Select only the filter options
    final optionsAsync = ref.watch(exerciseFilterOptionsProvider);
    // Select only the active workout
    final activeWorkoutAsync = ref.watch(activeWorkoutProvider);
    // Watch the search results for current query/filter
    final searchAsync = ref.watch(
      exerciseSearchProvider((
        query: _effectiveQuery,
        filter: _filter,
        offset: 0,
        pageSize: _pageSize,
      )),
    );

    final sizeClass = windowSizeClassOf(MediaQuery.sizeOf(context).width);
    final margin = adaptiveMarginOf(sizeClass);
    final isWide = sizeClass != WindowSizeClass.compact;

    final startButton = activeWorkoutAsync.when(
      data: (active) => SizedBox(
        height: 44,
        child: FilledButton.icon(
          onPressed: () => _startOrResume(active),
          style: FilledButton.styleFrom(
            backgroundColor: kPrimary,
            foregroundColor: kOnPrimary,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          icon: Icon(
            active == null ? Icons.play_arrow : Icons.fitness_center,
            size: 18,
          ),
          label: Text(
            active == null
                ? 'Iniciar Entreno Libre'
                : 'Continuar sesión en curso',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      loading: () => SizedBox(
        height: 44,
        child: FilledButton(
          onPressed: null,
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('Cargando...'),
        ),
      ),
      error: (_, __) => const SizedBox.shrink(),
    );

    final createButton = SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        key: const Key('catalog-create-custom'),
        onPressed: _createCustom,
        style: OutlinedButton.styleFrom(
          backgroundColor: kSurfaceContainer,
          foregroundColor: kOnSurface,
          side: const BorderSide(color: kSurfaceContainerHighest),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Crear ejercicio'),
      ),
    );

    final searchField = TextField(
      controller: _searchCtrl,
      decoration: const InputDecoration(
        hintText: 'Buscar ejercicio...',
        prefixIcon: Icon(Icons.search),
      ),
    );

    return ResponsiveContainer(
      mode: ResponsiveWidthMode.workspace,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(margin, 12, margin, 8),
            child: isWide
                ? Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 10),
                      createButton,
                      const SizedBox(width: 10),
                      startButton,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      startButton,
                      const SizedBox(height: 8),
                      createButton,
                      const SizedBox(height: 10),
                      searchField,
                    ],
                  ),
          ),
          optionsAsync.when(
            data: (options) => Padding(
              padding: EdgeInsets.symmetric(horizontal: isWide ? margin - 16 : 0),
              child: ExerciseFilterBar(
                filter: _filter,
                options: options,
                onChanged: (filter) {
                  _searchDebounce?.cancel();
                  setState(() => _filter = filter);
                  ref.invalidate(
                    exerciseSearchProvider((
                      query: _effectiveQuery,
                      filter: filter,
                      offset: 0,
                      pageSize: _pageSize,
                    )),
                  );
                },
              ),
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isWide ? margin - 16 : 0),
            child: _ResultBar(
              total: catalogLength,
              filter: _filter,
              onClear: _clearFilters,
            ),
          ),
          Expanded(
            child: _CatalogBody(
              searchAsync: searchAsync,
              scrollCtrl: _scrollCtrl,
              filter: _filter,
              query: _effectiveQuery,
              pageSize: _pageSize,
              onExerciseTap: _openExercise,
              loadMore: _loadMore,
            ),
          ),
        ],
      ),
    );
  }

  void _loadMore() {
    // The load more is handled by _CatalogBody via the search provider family
    // We just need to trigger a new search with the next offset
    // This is handled internally by the _CatalogBody widget
  }
}

class _ResultBar extends StatelessWidget {
  final int total;
  final ExerciseFilter filter;
  final VoidCallback onClear;

  const _ResultBar({
    required this.total,
    required this.filter,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 8, top: 4),
      child: Row(
        children: [
          Text(
            '$total resultados',
            style: const TextStyle(color: kOnSurfaceVariant, fontSize: 12),
          ),
          const Spacer(),
          if (filter.activeCount > 0)
            TextButton(
              onPressed: onClear,
              child: const Text('Limpiar filtros'),
            ),
        ],
      ),
    );
  }
}

class _CatalogBody extends ConsumerStatefulWidget {
  final AsyncValue<ExercisesPage> searchAsync;
  final ScrollController scrollCtrl;
  final ExerciseFilter filter;
  final String query;
  final int pageSize;
  final ValueChanged<Exercise> onExerciseTap;
  final VoidCallback loadMore;

  const _CatalogBody({
    required this.searchAsync,
    required this.scrollCtrl,
    required this.filter,
    required this.query,
    required this.pageSize,
    required this.onExerciseTap,
    required this.loadMore,
  });

  @override
  ConsumerState<_CatalogBody> createState() => _CatalogBodyState();
}

class _CatalogBodyState extends ConsumerState<_CatalogBody> {
  List<Exercise> _exercises = const [];
  int _total = 0;
  bool _hasMore = false;
  bool _loadingMore = false;
  int _generation = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    widget.scrollCtrl.addListener(_onScroll);
    _updateFromSearch(widget.searchAsync);
  }

  @override
  void didUpdateWidget(covariant _CatalogBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchAsync != oldWidget.searchAsync) {
      _updateFromSearch(widget.searchAsync);
    }
  }

  void _updateFromSearch(AsyncValue<ExercisesPage> searchAsync) {
    searchAsync.when(
      data: (page) {
        if (!mounted) return;
        setState(() {
          _exercises = page.exercises;
          _total = page.total;
          _hasMore = page.total > page.exercises.length;
          _loadingMore = false;
          _error = null;
        });
      },
      error: (error, stack) {
        if (!mounted) return;
        setState(() {
          _loadingMore = false;
          _error = error;
        });
      },
      loading: () {},
    );
  }

  @override
  void dispose() {
    widget.scrollCtrl.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!widget.scrollCtrl.hasClients) return;
    final position = widget.scrollCtrl.position;
    if (position.extentAfter <= position.maxScrollExtent * 0.2) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final generation = ++_generation;
    setState(() => _loadingMore = true);

    try {
      final page = await ref.read(
        exerciseSearchProvider((
          query: widget.query,
          filter: widget.filter,
          offset: _exercises.length,
          pageSize: widget.pageSize,
        )).future,
      );

      if (!mounted || generation != _generation) {
        if (mounted) setState(() => _loadingMore = false);
        return;
      }

      setState(() {
        _exercises = [..._exercises, ...page.exercises];
        _total = page.total;
        _hasMore = page.total > _exercises.length;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (generation != _generation) {
        setState(() => _loadingMore = false);
        return;
      }
      setState(() {
        _loadingMore = false;
        _error = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return AnimatedCrossFade(
          duration: const Duration(milliseconds: 200),
          crossFadeState: _error != null
              ? CrossFadeState.showSecond
              : (_exercises.isEmpty && !_loadingMore
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond),
          firstChild: SkeletonGrid(
            itemCount: 6,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
          ),
          secondChild: _buildContent(),
        );
      },
    );
  }

  Widget _buildContent() {
    if (_error != null) {
      return ErrorPlaceholder(
        message: 'Error al cargar el catálogo',
        onRetry: () => ref.invalidate(
          exerciseSearchProvider((
            query: widget.query,
            filter: widget.filter,
            offset: 0,
            pageSize: widget.pageSize,
          )),
        ),
      );
    }
    if (_exercises.isEmpty) {
      final isFiltered =
          widget.query.isNotEmpty || widget.filter.activeCount > 0;
      return Center(
        child: Text(
          isFiltered ? 'Prueba otros filtros' : 'No hay ejercicios',
          style: const TextStyle(color: kOnSurfaceVariant),
        ),
      );
    }
    final sizeClass = windowSizeClassOf(MediaQuery.sizeOf(context).width);
    final cols = gridColumnsOf(sizeClass);
    if (cols == 1) {
      return ExerciseList(
        exercises: _exercises,
        scrollController: widget.scrollCtrl,
        loadingMore: _loadingMore,
        onExerciseTap: widget.onExerciseTap,
      );
    }

    final margin = adaptiveMarginOf(sizeClass);
    final gutter = adaptiveGutterOf(sizeClass);
    return GridView.builder(
      controller: widget.scrollCtrl,
      padding: EdgeInsets.fromLTRB(margin, 8, margin, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        mainAxisSpacing: gutter,
        crossAxisSpacing: gutter,
        mainAxisExtent: 86,
      ),
      itemCount: _exercises.length + (_loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _exercises.length) {
          return const Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final exercise = _exercises[index];
        return _CatalogGridCard(
          exercise: exercise,
          onTap: () => widget.onExerciseTap(exercise),
        );
      },
    );
  }
}

class _CatalogGridCard extends StatelessWidget {
  const _CatalogGridCard({required this.exercise, required this.onTap});

  final Exercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: kSurfaceContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kSurfaceContainerHighest),
        ),
        child: Row(
          children: [
            ExerciseThumb(exercise: exercise, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    exercise.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: kOnSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${exercise.bodyPart} · ${exercise.equipment}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: kOnSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: kOnSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
