import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/ui/widgets/animated_list_item.dart';

class _Probe extends StatefulWidget {
  const _Probe({super.key, required this.id});

  final String id;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Text(
        'Serie ${widget.id}: peso y repeticiones registradas',
        maxLines: 2,
      ),
    );
  }
}

class _ControlledItems extends StatefulWidget {
  const _ControlledItems({required this.controller});

  final Animation<double> controller;

  @override
  State<_ControlledItems> createState() => _ControlledItemsState();
}

class _ControlledItemsState extends State<_ControlledItems> {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < 5; i++)
          AnimatedListItem(
            key: ValueKey('animated-item-$i'),
            index: i,
            animation: widget.controller,
            child: _Probe(key: ValueKey('probe-$i'), id: '$i'),
          ),
      ],
    );
  }
}

List<FadeTransition> _fades(WidgetTester tester) => tester
    .widgetList<FadeTransition>(
      find.descendant(
        of: find.byType(_ControlledItems),
        matching: find.byType(FadeTransition),
      ),
    )
    .toList();

List<SlideTransition> _slides(WidgetTester tester) => tester
    .widgetList<SlideTransition>(
      find.descendant(
        of: find.byType(_ControlledItems),
        matching: find.byType(SlideTransition),
      ),
    )
    .toList();

void main() {
  group('AnimatedListItem stagger', () {
    testWidgets('50ms per item, fade and slide share the same stagger', (
      tester,
    ) async {
      final controller = AnimationController(
        vsync: tester,
        duration: AnimatedListItem.animationDuration,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: _ControlledItems(controller: controller)),
        ),
      );

      expect(AnimatedListItem.staggerDelay, const Duration(milliseconds: 50));
      expect(
        AnimatedListItem.animationDuration,
        const Duration(milliseconds: 300),
      );
      for (var i = 0; i < 5; i++) {
        expect(
          AnimatedListItem(
            index: i,
            animation: controller,
            child: const SizedBox(),
          ).staggerStart,
          closeTo(i * 50 / 300, 1e-9),
        );
      }

      controller.value = 0.25;
      await tester.pump();

      final fades = _fades(tester);
      final slides = _slides(tester);
      expect(fades, hasLength(5));
      expect(slides, hasLength(5));
      expect(fades[0].opacity.value, greaterThan(0));
      expect(fades[1].opacity.value, greaterThan(0));
      expect(fades[2].opacity.value, 0);
      expect(fades[3].opacity.value, 0);
      expect(fades[4].opacity.value, 0);
      expect(slides[0].position.value.dy, lessThan(0.3));
      expect(slides[2].position.value, const Offset(0, 0.3));
      expect(slides[4].position.value, const Offset(0, 0.3));
    });

    testWidgets('five items finish within 300ms', (tester) async {
      final controller = AnimationController(
        vsync: tester,
        duration: AnimatedListItem.animationDuration,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: _ControlledItems(controller: controller)),
        ),
      );

      controller.value = 250 / 300;
      await tester.pump();
      expect(_fades(tester).last.opacity.value, lessThan(1.0));

      controller.value = 1.0;
      await tester.pump();
      for (final fade in _fades(tester)) {
        expect(fade.opacity.value, 1.0);
      }
      for (final slide in _slides(tester)) {
        expect(slide.position.value, Offset.zero);
      }
    });

    testWidgets('transform animations do not change layout size', (
      tester,
    ) async {
      final controller = AnimationController(
        vsync: tester,
        duration: AnimatedListItem.animationDuration,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: _ControlledItems(controller: controller)),
        ),
      );
      final target = find.byKey(const Key('probe-2'));

      controller.value = 0.0;
      await tester.pump();
      final startSize = tester.getSize(target);

      controller.value = 0.5;
      await tester.pump();
      expect(tester.getSize(target), startSize);

      controller.value = 1.0;
      await tester.pump();
      expect(tester.getSize(target), startSize);
      expect(tester.takeException(), isNull);
    });

    testWidgets('prefersReducedMotion shows items instantly', (tester) async {
      final controller = AnimationController(
        vsync: tester,
        duration: AnimatedListItem.animationDuration,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(body: _ControlledItems(controller: controller)),
          ),
        ),
      );
      controller.value = 0.0;
      await tester.pump();

      final fades = _fades(tester);
      expect(fades, hasLength(5));
      for (final fade in fades) {
        expect(fade.opacity, isA<AlwaysStoppedAnimation<double>>());
        expect(fade.opacity.value, 1.0);
      }
      for (final slide in _slides(tester)) {
        expect(slide.position, isA<AlwaysStoppedAnimation<Offset>>());
        expect(slide.position.value, Offset.zero);
      }
    });

    testWidgets('no overflow at 320dp with textScaler 1.3', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = AnimationController(
        vsync: tester,
        duration: AnimatedListItem.animationDuration,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(320, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: _ControlledItems(controller: controller),
              ),
            ),
          ),
        ),
      );

      for (final value in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        controller.value = value;
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('AnimatedList insert and delete', () {
    testWidgets('AnimatedList animates insert and removal', (tester) async {
      final listKey = GlobalKey<AnimatedListState>();
      final ids = ['a', 'b'];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedList(
              key: listKey,
              initialItemCount: ids.length,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemBuilder: (context, index, animation) => AnimatedListItem(
                key: ValueKey('animated-set-${ids[index]}'),
                index: index,
                animation: animation,
                child: _Probe(
                  key: ValueKey('set-${ids[index]}'),
                  id: ids[index],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ids.add('c');
      listKey.currentState!.insertItem(
        2,
        duration: AnimatedListItem.animationDuration,
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('set-c')), findsOneWidget);
      expect(
        tester
            .widget<AnimatedListItem>(find.byKey(const Key('animated-set-c')))
            .index,
        2,
      );
      await tester.pumpAndSettle();

      listKey.currentState!.removeItem(
        0,
        (context, animation) => FadeTransition(
          opacity: ReverseAnimation(animation),
          child: AnimatedListItem(
            key: const Key('animated-set-a'),
            index: 0,
            animation: animation,
            child: const _Probe(key: Key('set-a'), id: 'a'),
          ),
        ),
        duration: AnimatedListItem.animationDuration,
      );
      ids.removeAt(0);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('set-a')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('set-a')), findsNothing);
      expect(find.byKey(const Key('set-b')), findsOneWidget);
    });

    testWidgets('keys by id preserve state across removal', (tester) async {
      final listKey = GlobalKey<SliverAnimatedListState>();
      final ids = ['a', 'b'];

      Widget item(int index, Animation<double> animation, {String? id}) {
        final value = id ?? ids[index];
        return AnimatedListItem(
          key: ValueKey('animated-set-$value'),
          index: index,
          animation: animation,
          child: _Probe(key: ValueKey('set-$value'), id: value),
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                SliverAnimatedList(
                  key: listKey,
                  initialItemCount: ids.length,
                  findChildIndexCallback: (key) {
                    final value = (key as ValueKey<String>).value;
                    if (!value.startsWith('animated-set-')) return null;
                    final index = ids.indexOf(
                      value.substring('animated-set-'.length),
                    );
                    return index == -1 ? null : index;
                  },
                  itemBuilder: (context, index, animation) =>
                      item(index, animation),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final before = tester.state<_ProbeState>(find.byKey(const Key('set-b')));

      ids.add('c');
      listKey.currentState!.insertItem(
        2,
        duration: AnimatedListItem.animationDuration,
      );
      await tester.pumpAndSettle();

      listKey.currentState!.removeItem(
        0,
        (context, animation) => FadeTransition(
          opacity: ReverseAnimation(animation),
          child: item(0, animation, id: 'a'),
        ),
        duration: AnimatedListItem.animationDuration,
      );
      ids.removeAt(0);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('set-a')), findsNothing);
      final after = tester.state<_ProbeState>(find.byKey(const Key('set-b')));
      expect(identical(after, before), isTrue);
      expect(find.byKey(const Key('animated-set-b')), findsOneWidget);
    });

    testWidgets('SliverAnimatedList animates insertions and removals', (
      tester,
    ) async {
      final listKey = GlobalKey<SliverAnimatedListState>();
      final ids = ['x', 'y'];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                SliverAnimatedList(
                  key: listKey,
                  initialItemCount: ids.length,
                  itemBuilder: (context, index, animation) => AnimatedListItem(
                    key: ValueKey('animated-measure-${ids[index]}'),
                    index: index,
                    animation: animation,
                    child: _Probe(
                      key: ValueKey('measure-${ids[index]}'),
                      id: ids[index],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ids.add('z');
      listKey.currentState!.insertItem(
        2,
        duration: AnimatedListItem.animationDuration,
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('measure-z')), findsOneWidget);
      await tester.pumpAndSettle();

      listKey.currentState!.removeItem(
        0,
        (context, animation) => FadeTransition(
          opacity: ReverseAnimation(animation),
          child: AnimatedListItem(
            key: const Key('animated-measure-x'),
            index: 0,
            animation: animation,
            child: const _Probe(key: Key('measure-x'), id: 'x'),
          ),
        ),
        duration: AnimatedListItem.animationDuration,
      );
      ids.removeAt(0);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('measure-x')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('measure-x')), findsNothing);
      expect(find.byKey(const Key('measure-y')), findsOneWidget);
      expect(find.byKey(const Key('measure-z')), findsOneWidget);
    });
  });
}
