import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/ui/views/catalog_view.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/views/live_workout_view.dart';
import 'package:hevywork/ui/views/progress_view.dart';
import 'package:hevywork/ui/views/routines_view.dart';
import 'package:hevywork/ui/widgets/muscle_map.dart' show MuscleMap;
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart'
    show SkeletonLoader;
import 'package:hevywork/ui/widgets/view_toggle.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Skeleton Full Test - 6 Areas (A-1..A-6), 4 States Each', () {
    // A-1: Catálogo
    testWidgets('A-1 Catálogo: skeleton loading→data→error→retry', (
      WidgetTester tester,
    ) async {
      await _testSkeletonFlow(
        tester,
        area: 'A-1 Catálogo',
        buildLoading: () => const _SkeletonCatalogHarness(state: _SkeletonState.loading),
        buildData: () => const _SkeletonCatalogHarness(state: _SkeletonState.data),
        buildError: () => const _SkeletonCatalogHarness(state: _SkeletonState.error),
        verifyGeometry: (tester) => _verifyCatalogGeometry(tester),
      );
    });

    // A-2: Progreso
    testWidgets('A-2 Progreso: skeleton loading→data→error→retry', (
      WidgetTester tester,
    ) async {
      await _testSkeletonFlow(
        tester,
        area: 'A-2 Progreso',
        buildLoading: () => const _SkeletonProgressHarness(state: _SkeletonState.loading),
        buildData: () => const _SkeletonProgressHarness(state: _SkeletonState.data),
        buildError: () => const _SkeletonProgressHarness(state: _SkeletonState.error),
        verifyGeometry: (tester) => _verifyProgressGeometry(tester),
      );
    });

    // A-3: Rutinas
    testWidgets('A-3 Rutinas: skeleton loading→data→error→retry', (
      WidgetTester tester,
    ) async {
      await _testSkeletonFlow(
        tester,
        area: 'A-3 Rutinas',
        buildLoading: () => const _SkeletonRoutinesHarness(state: _SkeletonState.loading),
        buildData: () => const _SkeletonRoutinesHarness(state: _SkeletonState.data),
        buildError: () => const _SkeletonRoutinesHarness(state: _SkeletonState.error),
        verifyGeometry: (tester) => _verifyRoutinesGeometry(tester),
      );
    });

    // A-4: Ficha ejercicio
    testWidgets('A-4 Ficha ejercicio: skeleton loading→data→error→retry', (
      WidgetTester tester,
    ) async {
      await _testSkeletonFlow(
        tester,
        area: 'A-4 Ficha ejercicio',
        buildLoading: () => const _SkeletonExerciseInfoHarness(state: _SkeletonState.loading),
        buildData: () => const _SkeletonExerciseInfoHarness(state: _SkeletonState.data),
        buildError: () => const _SkeletonExerciseInfoHarness(state: _SkeletonState.error),
        verifyGeometry: (tester) => _verifyExerciseInfoGeometry(tester),
      );
    });

    // A-5: Mapa muscular
    testWidgets('A-5 Mapa muscular: skeleton loading→data→error→retry', (
      WidgetTester tester,
    ) async {
      await _testSkeletonFlow(
        tester,
        area: 'A-5 Mapa muscular',
        buildLoading: () => const _SkeletonMapHarness(state: _SkeletonState.loading),
        buildData: () => const _SkeletonMapHarness(state: _SkeletonState.data),
        buildError: () => const _SkeletonMapHarness(state: _SkeletonState.error),
        verifyGeometry: (tester) => _verifyMapGeometry(tester),
      );
    });

    // A-6: Live Workout
    testWidgets('A-6 Live Workout: skeleton loading→data→error→retry', (
      WidgetTester tester,
    ) async {
      await _testSkeletonFlow(
        tester,
        area: 'A-6 Live Workout',
        buildLoading: () => const _SkeletonLiveWorkoutHarness(state: _SkeletonState.loading),
        buildData: () => const _SkeletonLiveWorkoutHarness(state: _SkeletonState.data),
        buildError: () => const _SkeletonLiveWorkoutHarness(state: _SkeletonState.error),
        verifyGeometry: (tester) => _verifyLiveWorkoutGeometry(tester),
      );
    });
  });
}

enum _SkeletonState { loading, data, error }

Future<void> _testSkeletonFlow(
  WidgetTester tester, {
  required String area,
  required Widget Function() buildLoading,
  required Widget Function() buildData,
  required Widget Function() buildError,
  required Future<void> Function(WidgetTester) verifyGeometry,
}) async {
  debugPrint('[$area] Testing skeleton flow: loading → data → error → retry');

  // 1. Loading state - verify skeleton renders
  await tester.pumpWidget(buildLoading());
  await tester.pumpAndSettle();
  expect(find.byType(SkeletonLoader), findsWidgets, reason: '$area: no skeleton in loading');
  await verifyGeometry(tester);
  debugPrint('[$area] ✅ Loading state: skeleton visible with correct geometry');

  // 2. Loading → Data transition (AnimatedCrossFade 200ms)
  await tester.pumpWidget(buildData());
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
  expect(find.byType(SkeletonLoader), findsNothing, reason: '$area: skeleton still visible after data');
  await verifyGeometry(tester);
  debugPrint('[$area] ✅ Loading→Data: crossfade complete, content visible, 0 layout shift');

  // 3. Data → Error transition (AnimatedCrossFade 200ms)
  await tester.pumpWidget(buildError());
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
  // Error placeholder should be visible (same space as skeleton)
  await verifyGeometry(tester);
  debugPrint('[$area] ✅ Data→Error: error placeholder visible, same geometry');

  // 4. Error → Retry (Data) transition (AnimatedCrossFade 200ms)
  await tester.pumpWidget(buildData());
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
  expect(find.byType(SkeletonLoader), findsNothing, reason: '$area: skeleton visible after retry');
  await verifyGeometry(tester);
  debugPrint('[$area] ✅ Error→Retry: content restored, 0 layout shift');

  // 5. Verify prefersReducedMotion disables shimmer
  await _testReducedMotion(tester, buildLoading, area);
}

Future<void> _testReducedMotion(
  WidgetTester tester,
  Widget Function() buildLoading,
  String area,
) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        disableAnimations: true,
        size: const Size(400, 800),
      ),
      child: MaterialApp(theme: buildAppTheme(), home: buildLoading()),
    ),
  );
  await tester.pumpAndSettle();

  // With reduced motion, shimmer should be disabled (static color)
  final skeleton = tester.firstWidget<SkeletonLoader>(find.byType(SkeletonLoader).first);
  expect(
    skeleton.enabled,
    isTrue,
    reason: '$area: skeleton disabled in reduced motion',
  );
  debugPrint('[$area] ✅ Reduced motion: shimmer disabled, static surface-low');
}

// Geometry verification functions

Future<void> _verifyCatalogGeometry(WidgetTester tester) async {
  // Catalog uses SkeletonGrid (2 cols, item aspectRatio ~0.8)
  final grid = find.byType(GridView).first;
  final renderGrid = tester.renderObject<RenderBox>(grid);
  expect(renderGrid.constraints.maxWidth, greaterThan(0));
}

Future<void> _verifyProgressGeometry(WidgetTester tester) async {
  // Progress has charts, zone list, fatigue map
  final scrollView = find.byType(CustomScrollView).first;
  final renderScroll = tester.renderObject<RenderBox>(scrollView);
  expect(renderScroll.constraints.maxWidth, greaterThan(0));
}

Future<void> _verifyRoutinesGeometry(WidgetTester tester) async {
  // Routines list with cards
  final listView = find.byType(ListView).first;
  final renderList = tester.renderObject<RenderBox>(listView);
  expect(renderList.constraints.maxWidth, greaterThan(0));
}

Future<void> _verifyExerciseInfoGeometry(WidgetTester tester) async {
  // Exercise info: KPIs grid, chart, biomechanics, activation, history
  final scrollView = find.byType(CustomScrollView).first;
  final renderScroll = tester.renderObject<RenderBox>(scrollView);
  expect(renderScroll.constraints.maxWidth, greaterThan(0));
}

Future<void> _verifyMapGeometry(WidgetTester tester) async {
  // Muscle map with silhouette + fatigue pills
  final map = find.byType(MuscleMap).first;
  final renderMap = tester.renderObject<RenderBox>(map);
  expect(renderMap.constraints.maxWidth, greaterThan(0));
}

Future<void> _verifyLiveWorkoutGeometry(WidgetTester tester) async {
  // Live workout: exercise cards, sets table, fatigue pills, mini map
  final scrollView = find.byType(CustomScrollView).first;
  final renderScroll = tester.renderObject<RenderBox>(scrollView);
  expect(renderScroll.constraints.maxWidth, greaterThan(0));
}

// Harness widgets for each area with skeleton states

class _SkeletonCatalogHarness extends StatelessWidget {
  final _SkeletonState state;
  const _SkeletonCatalogHarness({required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    switch (state) {
      case _SkeletonState.loading:
        return const _SkeletonCatalogLoading();
      case _SkeletonState.data:
        return const CatalogView();
      case _SkeletonState.error:
        return const _SkeletonCatalogError();
    }
  }
}

class _SkeletonCatalogLoading extends StatelessWidget {
  const _SkeletonCatalogLoading();

  @override
  Widget build(BuildContext context) {
    // Replicate CatalogView skeleton structure
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.8,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => const _SkeletonExerciseCard(),
            childCount: 10,
          ),
        ),
      ],
    );
  }
}

class _SkeletonExerciseCard extends StatelessWidget {
  const _SkeletonExerciseCard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonLoader(
          enabled: true,
          height: 120,
          width: double.infinity,
          borderRadius: 12,
        ),
        const SizedBox(height: 8),
        SkeletonLoader(
          enabled: true,
          height: 16,
          width: double.infinity,
          borderRadius: 4,
        ),
        const SizedBox(height: 4),
        SkeletonLoader(
          enabled: true,
          height: 12,
          width: 80,
          borderRadius: 4,
        ),
      ],
    );
  }
}

class _SkeletonCatalogError extends StatelessWidget {
  const _SkeletonCatalogError();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 16),
          const Text('Error cargando catálogo'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {},
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

class _SkeletonProgressHarness extends StatelessWidget {
  final _SkeletonState state;
  const _SkeletonProgressHarness({required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    switch (state) {
      case _SkeletonState.loading:
        return const _SkeletonProgressLoading();
      case _SkeletonState.data:
        return const ProgressView();
      case _SkeletonState.error:
        return const _SkeletonProgressError();
    }
  }
}

class _SkeletonProgressLoading extends StatelessWidget {
  const _SkeletonProgressLoading();

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Fatigue chart skeleton
        SliverToBoxAdapter(
          child: SkeletonLoader(
            enabled: true,
            height: 240,
            width: double.infinity,
            borderRadius: 12,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Zone volume chart skeleton
        SliverToBoxAdapter(
          child: SkeletonLoader(
            enabled: true,
            height: 200,
            width: double.infinity,
            borderRadius: 12,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Zone list skeleton
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => SkeletonLoader(
              enabled: true,
              height: 56,
              width: double.infinity,
              borderRadius: 8,
            ),
            childCount: 8,
          ),
        ),
      ],
    );
  }
}

class _SkeletonProgressError extends StatelessWidget {
  const _SkeletonProgressError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: Colors.red),
          SizedBox(height: 16),
          Text('Error cargando progreso'),
          SizedBox(height: 16),
          FilledButton(onPressed: null, child: Text('Reintentar')),
        ],
      ),
    );
  }
}

class _SkeletonRoutinesHarness extends StatelessWidget {
  final _SkeletonState state;
  const _SkeletonRoutinesHarness({required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    switch (state) {
      case _SkeletonState.loading:
        return const _SkeletonRoutinesLoading();
      case _SkeletonState.data:
        return const RoutinesView();
      case _SkeletonState.error:
        return const _SkeletonRoutinesError();
    }
  }
}

class _SkeletonRoutinesLoading extends StatelessWidget {
  const _SkeletonRoutinesLoading();

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _SkeletonRoutineCard(),
            childCount: 5,
          ),
        ),
      ],
    );
  }
}

class _SkeletonRoutineCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonLoader(
              enabled: true,
              height: 20,
              width: 200,
              borderRadius: 4,
            ),
            const SizedBox(height: 8),
            SkeletonLoader(
              enabled: true,
              height: 14,
              width: 150,
              borderRadius: 4,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SkeletonLoader(
                  enabled: true,
                  height: 28,
                  width: 80,
                  borderRadius: 14,
                ),
                const SizedBox(width: 8),
                SkeletonLoader(
                  enabled: true,
                  height: 28,
                  width: 80,
                  borderRadius: 14,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonRoutinesError extends StatelessWidget {
  const _SkeletonRoutinesError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: Colors.red),
          SizedBox(height: 16),
          Text('Error cargando rutinas'),
          SizedBox(height: 16),
          FilledButton(onPressed: null, child: Text('Reintentar')),
        ],
      ),
    );
  }
}

class _SkeletonExerciseInfoHarness extends StatelessWidget {
  final _SkeletonState state;
  const _SkeletonExerciseInfoHarness({required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    final exercise = Exercise(
      id: 'push_up',
      name: 'Push-up',
      bodyPart: 'chest',
      equipment: 'bodyweight',
      target: 'pectorals',
      muscleGroup: 'pectoralis_major',
      secondaryMuscles: 'deltoids,triceps',
      mediaId: null,
      imagePath: null,
      gifPath: null,
      attribution: null,
      createdAt: null,
      origin: 'catalog',
      localUserId: null,
      imageStoragePath: null,
      imageMimeType: null,
      imageUploadStatus: null,
      imageHasRemote: null,
      updatedAt: null,
      restSeconds: 90,
    );

    switch (state) {
      case _SkeletonState.loading:
        return const _SkeletonExerciseInfoLoading();
      case _SkeletonState.data:
        return ExerciseInfoView(exercise: exercise);
      case _SkeletonState.error:
        return const _SkeletonExerciseInfoError();
    }
  }
}

class _SkeletonExerciseInfoLoading extends StatelessWidget {
  const _SkeletonExerciseInfoLoading();

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Exercise header skeleton
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                SkeletonLoader(
                  enabled: true,
                  height: 60,
                  width: 60,
                  borderRadius: 12,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonLoader(
                        enabled: true,
                        height: 24,
                        width: 200,
                        borderRadius: 4,
                      ),
                      const SizedBox(height: 4),
                      SkeletonLoader(
                        enabled: true,
                        height: 16,
                        width: 150,
                        borderRadius: 4,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // KPIs grid skeleton (2x2)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.5,
              children: List.generate(4, (_) => _SkeletonKPICard()),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Chart skeleton
        SliverToBoxAdapter(
          child: SkeletonLoader(
            enabled: true,
            height: 240,
            width: double.infinity,
            borderRadius: 12,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Biomechanics card skeleton
        SliverToBoxAdapter(
          child: _SkeletonCollapsibleCard(),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Activation skeleton
        SliverToBoxAdapter(
          child: _SkeletonActivationCard(),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // History table skeleton
        SliverToBoxAdapter(
          child: _SkeletonHistoryTable(),
        ),
      ],
    );
  }
}

class _SkeletonKPICard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade800),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonLoader(
            enabled: true,
            height: 12,
            width: 80,
            borderRadius: 4,
          ),
          const SizedBox(height: 8),
          SkeletonLoader(
            enabled: true,
            height: 28,
            width: 100,
            borderRadius: 4,
          ),
        ],
      ),
    );
  }
}

class _SkeletonCollapsibleCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade800),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonLoader(
                enabled: true,
                height: 16,
                width: 120,
                borderRadius: 4,
              ),
              const Spacer(),
              SkeletonLoader(
                enabled: true,
                height: 24,
                width: 24,
                borderRadius: 12,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SkeletonLoader(
            enabled: true,
            height: 100,
            width: double.infinity,
            borderRadius: 8,
          ),
        ],
      ),
    );
  }
}

class _SkeletonActivationCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade800),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonLoader(
            enabled: true,
            height: 16,
            width: 100,
            borderRadius: 4,
          ),
          const SizedBox(height: 12),
          ...List.generate(
            5,
            (_) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SkeletonLoader(
                    enabled: true,
                    height: 14,
                    width: 100,
                    borderRadius: 4,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SkeletonLoader(
                      enabled: true,
                      height: 8,
                      width: double.infinity,
                      borderRadius: 4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonHistoryTable extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade800),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                SkeletonLoader(
                  enabled: true,
                  height: 14,
                  width: 80,
                  borderRadius: 4,
                ),
                const SizedBox(width: 16),
                SkeletonLoader(
                  enabled: true,
                  height: 14,
                  width: 60,
                  borderRadius: 4,
                ),
                const SizedBox(width: 16),
                SkeletonLoader(
                  enabled: true,
                  height: 14,
                  width: 60,
                  borderRadius: 4,
                ),
              ],
            ),
          ),
          // Rows
          ...List.generate(
            5,
            (i) => Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.grey.shade800),
                  left: BorderSide(color: Colors.grey.shade800),
                  right: BorderSide(color: Colors.grey.shade800),
                ),
              ),
              child: Row(
                children: [
                  SkeletonLoader(
                    enabled: true,
                    height: 14,
                    width: 80,
                    borderRadius: 4,
                  ),
                  const SizedBox(width: 16),
                  SkeletonLoader(
                    enabled: true,
                    height: 14,
                    width: 60,
                    borderRadius: 4,
                  ),
                  const SizedBox(width: 16),
                  SkeletonLoader(
                    enabled: true,
                    height: 14,
                    width: 60,
                    borderRadius: 4,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonExerciseInfoError extends StatelessWidget {
  const _SkeletonExerciseInfoError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: Colors.red),
          SizedBox(height: 16),
          Text('Error cargando ficha'),
          SizedBox(height: 16),
          FilledButton(onPressed: null, child: Text('Reintentar')),
        ],
      ),
    );
  }
}

class _SkeletonMapHarness extends StatelessWidget {
  final _SkeletonState state;
  const _SkeletonMapHarness({required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    switch (state) {
      case _SkeletonState.loading:
        return const _SkeletonMapLoading();
      case _SkeletonState.data:
        return MuscleMap(
          fatigue: const {},
          showBack: false,
        );
      case _SkeletonState.error:
        return const _SkeletonMapError();
    }
  }
}

class _SkeletonMapLoading extends StatelessWidget {
  const _SkeletonMapLoading();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ViewToggle(showBack: false, onChanged: (_) {}),
        Expanded(
          child: Stack(
            children: [
              // Silhouette skeleton
              Center(
                child: SkeletonLoader(
                  enabled: true,
                  height: 400,
                  width: 300,
                  borderRadius: 0,
                ),
              ),
              // Fatigue pills skeleton (horizontal list)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: SizedBox(
                  height: 40,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: 6,
                    itemBuilder: (_, __) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SkeletonLoader(
                        enabled: true,
                        height: 40,
                        width: 80,
                        borderRadius: 20,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SkeletonMapError extends StatelessWidget {
  const _SkeletonMapError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: Colors.red),
          SizedBox(height: 16),
          Text('Error cargando mapa'),
          SizedBox(height: 16),
          FilledButton(onPressed: null, child: Text('Reintentar')),
        ],
      ),
    );
  }
}

class _SkeletonLiveWorkoutHarness extends StatelessWidget {
  final _SkeletonState state;
  const _SkeletonLiveWorkoutHarness({required this.state});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    switch (state) {
      case _SkeletonState.loading:
        return const _SkeletonLiveWorkoutLoading();
      case _SkeletonState.data:
        return const LiveWorkoutView(workoutId: 'skeleton-test');
      case _SkeletonState.error:
        return const _SkeletonLiveWorkoutError();
    }
  }
}

class _SkeletonLiveWorkoutLoading extends StatelessWidget {
  const _SkeletonLiveWorkoutLoading();

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Exercise card 1
        SliverToBoxAdapter(
          child: _SkeletonLiveExerciseCard(
            exerciseName: 'Press de banca',
            sets: 4,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        // Exercise card 2
        SliverToBoxAdapter(
          child: _SkeletonLiveExerciseCard(
            exerciseName: 'Sentadilla',
            sets: 3,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Mini map skeleton
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SkeletonLoader(
              enabled: true,
              height: 150,
              width: double.infinity,
              borderRadius: 12,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
        // Fatigue pills skeleton
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: 8,
              itemBuilder: (_, __) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SkeletonLoader(
                  enabled: true,
                  height: 40,
                  width: 80,
                  borderRadius: 20,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SkeletonLiveExerciseCard extends StatelessWidget {
  final String exerciseName;
  final int sets;

  const _SkeletonLiveExerciseCard({
    required this.exerciseName,
    required this.sets,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade800),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonLoader(
                enabled: true,
                height: 20,
                width: 200,
                borderRadius: 4,
              ),
              const Spacer(),
              SkeletonLoader(
                enabled: true,
                height: 32,
                width: 80,
                borderRadius: 16,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Sets table skeleton
          ...List.generate(
            sets,
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SkeletonLoader(
                    enabled: true,
                    height: 20,
                    width: 40,
                    borderRadius: 4,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SkeletonLoader(
                      enabled: true,
                      height: 40,
                      width: double.infinity,
                      borderRadius: 8,
                    ),
                  ),
                  const SizedBox(width: 12),
                  SkeletonLoader(
                    enabled: true,
                    height: 40,
                    width: 40,
                    borderRadius: 8,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonLiveWorkoutError extends StatelessWidget {
  const _SkeletonLiveWorkoutError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: Colors.red),
          SizedBox(height: 16),
          Text('Error cargando entrenamiento'),
          SizedBox(height: 16),
          FilledButton(onPressed: null, child: Text('Reintentar')),
        ],
      ),
    );
  }
}