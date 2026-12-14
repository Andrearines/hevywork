import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/ui/widgets/exercise_list.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final exercises = List<Exercise>.generate(
    220,
    (index) => Exercise(
      id: 'synthetic-$index',
      name: 'Synthetic Exercise ${index.toString().padLeft(3, '0')}',
      bodyPart: 'chest',
      equipment: 'barbell',
      target: 'pectorals',
      muscleGroup: 'chest',
      origin: 'catalog',
      restSeconds: 90,
    ),
  );

  Finder itemFinder(int index) => find.byWidgetPredicate(
    (widget) => widget is ExerciseListItem && widget.index == index,
    skipOffstage: false,
  );

  List<int> builtIndices(WidgetTester tester) {
    final indices = tester
        .widgetList<ExerciseListItem>(
          find.byType(ExerciseListItem, skipOffstage: false),
        )
        .map((item) => item.index)
        .toList();
    indices.sort();
    return indices;
  }

  List<int> visibleIndices(WidgetTester tester) {
    final viewportRect = tester.getRect(find.byType(ListView));
    final indices = <int>[];
    final elements = find
        .byType(ExerciseListItem, skipOffstage: false)
        .evaluate();
    for (final element in elements) {
      final render = element.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) {
        continue;
      }
      RenderObject? child = render;
      var keptAlive = false;
      while (child != null) {
        final parentData = child.parentData;
        if (parentData is KeepAliveParentDataMixin) {
          keptAlive = parentData.keptAlive;
          break;
        }
        child = child.parent;
      }
      if (keptAlive) continue;
      final rect = render.localToGlobal(Offset.zero) & render.size;
      if (rect.overlaps(viewportRect)) {
        indices.add((element.widget as ExerciseListItem).index);
      }
    }
    indices.sort();
    return indices;
  }

  bool readKeepAlive(int index) {
    final render = itemFinder(index).evaluate().single.findRenderObject();
    RenderObject? child = render;
    while (child != null) {
      final parentData = child.parentData;
      if (parentData is KeepAliveParentDataMixin) {
        return parentData.keepAlive;
      }
      child = child.parent;
    }
    fail('No se encontró parent data de keep-alive para el índice $index');
  }

  void expectKeepAliveWindow(WidgetTester tester) {
    final visible = visibleIndices(tester);
    final built = builtIndices(tester);
    expect(visible, isNotEmpty);
    expect(
      built.any(
        (index) => index < visible.first - 2 || index > visible.last + 2,
      ),
      isTrue,
      reason: 'La precarga debe construir elementos fuera de la ventana ±2',
    );
    for (final index in built) {
      final expected = index >= visible.first - 2 && index <= visible.last + 2;
      expect(
        readKeepAlive(index),
        expected,
        reason:
            'Índice $index; visibles ${visible.first}..${visible.last}; '
            'keep-alive esperado ${visible.first - 2}..${visible.last + 2}',
      );
    }
  }

  void expectOwnRepaintBoundary(WidgetTester tester, int index) {
    final item = itemFinder(index);
    final content = find.descendant(
      of: item,
      matching: find.byType(InkWell, skipOffstage: false),
      skipOffstage: false,
    );
    final owned = find
        .descendant(
          of: item,
          matching: find.byType(RepaintBoundary, skipOffstage: false),
          skipOffstage: false,
        )
        .evaluate()
        .toSet();
    expect(owned, isNotEmpty);
    final wrapping = find
        .ancestor(
          of: content,
          matching: find.byType(RepaintBoundary, skipOffstage: false),
        )
        .evaluate()
        .where(owned.contains);
    expect(wrapping, isNotEmpty);
  }

  Future<ScrollController> pumpList(
    WidgetTester tester, {
    ValueChanged<int>? onItemBuilt,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExerciseList(
            exercises: exercises,
            scrollController: controller,
            loadingMore: false,
            onExerciseTap: (_) {},
            onItemBuilt: onItemBuilt,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('220 ejercicios usan precarga 500 y boundary propio por fila', (
    tester,
  ) async {
    await pumpList(tester);

    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.scrollCacheExtent, const ScrollCacheExtent.pixels(500));
    final delegate = list.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.addAutomaticKeepAlives, isTrue);
    expect(delegate.addRepaintBoundaries, isFalse);

    final built = builtIndices(tester);
    final visible = visibleIndices(tester);
    expect(built.length, lessThan(exercises.length));
    expect(built.any((index) => index > visible.last), isTrue);
    for (final index in built) {
      expectOwnRepaintBoundary(tester, index);
    }
  });

  testWidgets('scroll lento conserva keep-alive solo en visibles ±2', (
    tester,
  ) async {
    final controller = await pumpList(tester);
    final rowHeight = tester.getSize(itemFinder(0)).height;

    final animation = controller.animateTo(
      rowHeight * 30,
      duration: const Duration(milliseconds: 500),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    await animation;

    expect(controller.offset, closeTo(rowHeight * 30, 0.01));
    expectKeepAliveWindow(tester);
  });

  testWidgets('fling mantiene la ventana ±2 y descarta estados lejanos', (
    tester,
  ) async {
    await pumpList(tester);
    expect(itemFinder(0), findsOneWidget);

    await tester.fling(find.byType(ListView), const Offset(0, -5000), 12000);
    await tester.pumpAndSettle();

    expectKeepAliveWindow(tester);
    expect(itemFinder(0), findsNothing);
  });

  testWidgets(
    'scroll sostenido no rebuilda una fila no visible al conservarla',
    (tester) async {
      final builds = <int, int>{};
      final controller = await pumpList(
        tester,
        onItemBuilt: (index) => builds[index] = (builds[index] ?? 0) + 1,
      );
      final initialVisible = visibleIndices(tester);
      final target = initialVisible.last + 3;
      final rowHeight = tester.getSize(itemFinder(0)).height;
      expect(builtIndices(tester), contains(target));
      expect(readKeepAlive(target), isFalse);
      builds.clear();

      for (var step = 1; step <= 8; step++) {
        final animation = controller.animateTo(
          rowHeight * step / 8,
          duration: const Duration(milliseconds: 20),
          curve: Curves.linear,
        );
        await tester.pumpAndSettle();
        await animation;
        expect(visibleIndices(tester), isNot(contains(target)));
      }

      expect(controller.offset, closeTo(rowHeight, 0.01));
      expect(readKeepAlive(target), isTrue);
      expect(builds[target] ?? 0, 0);
    },
  );
}
