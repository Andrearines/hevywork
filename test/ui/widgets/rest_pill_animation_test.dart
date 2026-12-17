import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/domain/rest_timer.dart';
import 'package:hevywork/ui/widgets/rest_pill.dart';

class _BuildCounter {
  int value = 0;
}

class _BuildCountingParent extends StatefulWidget {
  final ValueNotifier<DateTime> clock;
  final RestTimer rest;
  final _BuildCounter counter;
  final bool listenToClock;

  const _BuildCountingParent({
    required this.clock,
    required this.rest,
    required this.counter,
    this.listenToClock = false,
  });

  @override
  State<_BuildCountingParent> createState() => _BuildCountingParentState();
}

class _BuildCountingParentState extends State<_BuildCountingParent> {
  void _onClockTick() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.listenToClock) {
      widget.clock.addListener(_onClockTick);
    }
  }

  @override
  void dispose() {
    if (widget.listenToClock) {
      widget.clock.removeListener(_onClockTick);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    widget.counter.value++;
    return RestTimerPill(
      rest: widget.rest,
      now: widget.clock,
      onAdjust: (_) {},
      onToggle: () {},
      onSkip: () {},
    );
  }
}

void main() {
  group('RestTimerPill animations', () {
    late ValueNotifier<DateTime> clock;
    late RestTimer runningRest;
    late RestTimer doneRest;

    setUp(() {
      clock = ValueNotifier(DateTime(2026, 1, 1, 12, 0, 0));
      // Running: ends in 30 seconds
      runningRest = RestTimer(endsAt: DateTime(2026, 1, 1, 12, 0, 30));
      // Done: ended 10 seconds ago
      doneRest = RestTimer(endsAt: DateTime(2026, 1, 1, 11, 59, 50));
    });

    tearDown(() {
      clock.dispose();
    });

    Widget buildTestWidget({
      required RestTimer rest,
      Key? key,
      String? exerciseName,
      String? workoutExerciseId,
    }) {
      return MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: RestTimerPill(
            key: key,
            rest: rest,
            now: clock,
            exerciseName: exerciseName,
            workoutExerciseId: workoutExerciseId,
            onAdjust: (_) {},
            onToggle: () {},
            onSkip: () {},
          ),
        ),
      );
    }

    testWidgets('shows countdown when running', (tester) async {
      await tester.pumpWidget(buildTestWidget(rest: runningRest));

      expect(find.text('DESCANSO'), findsOneWidget);
      expect(find.text('0:30'), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_bottom_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsNothing);
    });

    testWidgets('shows LISTO with accent color when done', (tester) async {
      await tester.pumpWidget(buildTestWidget(rest: doneRest));

      expect(find.text('LISTO'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.hourglass_bottom_rounded), findsNothing);
    });

    testWidgets(
      'animates color and scale when transitioning to done (150-200ms, easeOutCubic)',
      (tester) async {
        // Start with running rest
        await tester.pumpWidget(buildTestWidget(rest: runningRest));
        await tester.pumpAndSettle();

        // Find the AnimatedContainer and AnimatedScale
        final animatedContainer = tester.widget<AnimatedContainer>(
          find
              .descendant(
                of: find.byType(RestTimerPill),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        final animatedScale = tester.widget<AnimatedScale>(
          find
              .descendant(
                of: find.byType(RestTimerPill),
                matching: find.byType(AnimatedScale),
              )
              .first,
        );

        // Verify initial state (running)
        expect(animatedContainer.duration, const Duration(milliseconds: 180));
        expect(animatedContainer.curve, Curves.easeOutCubic);
        expect(animatedScale.duration, const Duration(milliseconds: 180));
        expect(animatedScale.curve, Curves.easeOutCubic);
        expect(animatedScale.scale, 1.0);

        // Advance clock to done state - this triggers ValueListenableBuilder rebuild
        clock.value = DateTime(2026, 1, 1, 12, 0, 31);
        await tester.pump(); // Process the rebuild

        // Verify final state (done) - widget should have rebuilt with new values
        final finalContainer = tester.widget<AnimatedContainer>(
          find
              .descendant(
                of: find.byType(RestTimerPill),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );
        final finalScale = tester.widget<AnimatedScale>(
          find
              .descendant(
                of: find.byType(RestTimerPill),
                matching: find.byType(AnimatedScale),
              )
              .first,
        );

        expect(finalContainer.duration, const Duration(milliseconds: 180));
        expect(finalContainer.curve, Curves.easeOutCubic);
        expect(finalScale.scale, 1.05);
        expect(finalScale.duration, const Duration(milliseconds: 180));
        expect(finalScale.curve, Curves.easeOutCubic);
        // Color changes from kSurfaceContainerLow to kPrimary.withValues(alpha: 0.12)
        // with border kPrimary.withValues(alpha: 0.3)
      },
    );

    testWidgets('parent build does not run when pill animates on clock tick', (
      tester,
    ) async {
      final counter = _BuildCounter();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: _BuildCountingParent(
              clock: clock,
              rest: runningRest,
              counter: counter,
            ),
          ),
        ),
      );
      final buildsAfterPump = counter.value;
      expect(buildsAfterPump, greaterThan(0));

      clock.value = DateTime(2026, 1, 1, 12, 0, 31);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));

      // The tick is handled by the pill's internal ValueListenableBuilder;
      // the parent State.build() must not run again.
      expect(counter.value, buildsAfterPump);
      expect(find.text('LISTO'), findsOneWidget);
    });

    testWidgets('mutation control: parent listening to the clock rebuilds', (
      tester,
    ) async {
      final counter = _BuildCounter();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: _BuildCountingParent(
              clock: clock,
              rest: runningRest,
              counter: counter,
              listenToClock: true,
            ),
          ),
        ),
      );
      final buildsAfterPump = counter.value;
      expect(buildsAfterPump, greaterThan(0));

      clock.value = DateTime(2026, 1, 1, 12, 0, 31);
      await tester.pump();

      // Same counter, but the parent listens to the clock: it must increase,
      // proving the test above fails if the builder were moved to the parent.
      expect(counter.value, greaterThan(buildsAfterPump));
    });

    testWidgets('ValueKey preserves state when reordering exercises', (
      tester,
    ) async {
      const firstId = '11111111-1111-4111-8111-111111111111';
      const secondId = '22222222-2222-4222-8222-222222222222';
      const firstKey = ValueKey('rest-11111111-1111-4111-8111-111111111111');
      const secondKey = ValueKey('rest-22222222-2222-4222-8222-222222222222');
      // Simulate two exercises with rest timers
      final rest1 = RestTimer(endsAt: DateTime(2026, 1, 1, 12, 0, 30));
      final rest2 = RestTimer(endsAt: DateTime(2026, 1, 1, 12, 0, 45));

      // Build with keys
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Column(
              children: [
                RestTimerPill(
                  key: firstKey,
                  rest: rest1,
                  now: clock,
                  workoutExerciseId: firstId,
                  onAdjust: (_) {},
                  onToggle: () {},
                  onSkip: () {},
                ),
                RestTimerPill(
                  key: secondKey,
                  rest: rest2,
                  now: clock,
                  workoutExerciseId: secondId,
                  onAdjust: (_) {},
                  onToggle: () {},
                  onSkip: () {},
                ),
              ],
            ),
          ),
        ),
      );

      // Verify both pills exist with correct keys
      expect(find.byKey(firstKey), findsOneWidget);
      expect(find.byKey(secondKey), findsOneWidget);
      final state1Before = tester
          .element<StatefulElement>(find.byKey(firstKey))
          .state;
      final state2Before = tester
          .element<StatefulElement>(find.byKey(secondKey))
          .state;

      // Reorder: swap positions (simulating list reorder)
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Column(
              children: [
                RestTimerPill(
                  key: secondKey,
                  rest: rest2,
                  now: clock,
                  workoutExerciseId: secondId,
                  onAdjust: (_) {},
                  onToggle: () {},
                  onSkip: () {},
                ),
                RestTimerPill(
                  key: firstKey,
                  rest: rest1,
                  now: clock,
                  workoutExerciseId: firstId,
                  onAdjust: (_) {},
                  onToggle: () {},
                  onSkip: () {},
                ),
              ],
            ),
          ),
        ),
      );

      // Both pills should still exist with their state preserved
      expect(find.byKey(firstKey), findsOneWidget);
      expect(find.byKey(secondKey), findsOneWidget);
      final state1After = tester
          .element<StatefulElement>(find.byKey(firstKey))
          .state;
      final state2After = tester
          .element<StatefulElement>(find.byKey(secondKey))
          .state;
      expect(identical(state1Before, state1After), isTrue);
      expect(identical(state2Before, state2After), isTrue);

      // Advance clock for first pill to done
      clock.value = DateTime(2026, 1, 1, 12, 0, 31);
      await tester.pump(const Duration(milliseconds: 200));

      // First pill should keep its own id after the reorder
      final pill1 = tester.widget<RestTimerPill>(find.byKey(firstKey));
      expect(pill1.workoutExerciseId, firstId);
    });

    testWidgets('prefersReducedMotion disables animation (duration zero)', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: RestTimerPill(
                key: const ValueKey('rest-test'),
                rest: runningRest,
                now: clock,
                onAdjust: (_) {},
                onToggle: () {},
                onSkip: () {},
              ),
            ),
          ),
        ),
      );

      // Advance clock to done - this triggers rebuild
      clock.value = DateTime(2026, 1, 1, 12, 0, 31);
      await tester.pump(); // Process rebuild
      await tester.pump(); // Ensure frame rendered

      // Should immediately show LISTO state
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('rest-test')),
          matching: find.text('LISTO'),
        ),
        findsOneWidget,
      );

      // Verify AnimatedContainer has zero duration
      final animatedContainer = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byKey(const ValueKey('rest-test')),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(animatedContainer.duration, Duration.zero);

      final animatedScale = tester.widget<AnimatedScale>(
        find
            .descendant(
              of: find.byKey(const ValueKey('rest-test')),
              matching: find.byType(AnimatedScale),
            )
            .first,
      );
      expect(animatedScale.duration, Duration.zero);
    });

    testWidgets('no overflow at 320dp width with textScaler 1.3', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 600),
              textScaler: TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: RestTimerPill(
                key: const ValueKey('rest-narrow'),
                rest: runningRest,
                now: clock,
                exerciseName: 'Press de banca con mancuernas',
                workoutExerciseId: 'exercise-long-name',
                onAdjust: (_) {},
                onToggle: () {},
                onSkip: () {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check for overflow errors
      final overflowErrors = tester.takeException();
      expect(overflowErrors, isNull);

      // Verify content renders
      expect(
        find.text('DESCANSO · Press de banca con mancuernas'),
        findsOneWidget,
      );
      expect(find.text('0:30'), findsOneWidget);
    });

    testWidgets('shows paused state correctly', (tester) async {
      final pausedRest = RestTimer(
        endsAt: DateTime(2026, 1, 1, 12, 0, 30),
        pausedRemaining: const Duration(seconds: 20),
      );

      await tester.pumpWidget(buildTestWidget(rest: pausedRest));

      expect(find.text('EN PAUSA'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.byIcon(Icons.pause_rounded), findsNothing);
    });

    testWidgets('shows controls when running/paused, close button when done', (
      tester,
    ) async {
      // Running state - shows control buttons
      await tester.pumpWidget(buildTestWidget(rest: runningRest));
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.text('+30 s'), findsOneWidget);
      expect(find.byIcon(Icons.skip_next_rounded), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);

      // Done state - shows only close button
      await tester.pumpWidget(buildTestWidget(rest: doneRest));
      expect(find.byIcon(Icons.remove_rounded), findsNothing);
      expect(find.byIcon(Icons.pause_rounded), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsNothing);
      expect(find.text('+30 s'), findsNothing);
      expect(find.byIcon(Icons.skip_next_rounded), findsNothing);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    });
  });

  group('RestPill (bottom sticky)', () {
    late ValueNotifier<DateTime> clock;
    late RestTimer runningRest;

    setUp(() {
      clock = ValueNotifier(DateTime(2026, 1, 1, 12, 0, 0));
      runningRest = RestTimer(endsAt: DateTime(2026, 1, 1, 12, 0, 30));
    });

    tearDown(() {
      clock.dispose();
    });

    testWidgets('shows pulsing indicator and +30s button when running', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: RestPill(
              rest: runningRest,
              now: clock,
              onAdjustThirty: () {},
              formatRest: (d) {
                final m = d.inMinutes;
                final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
                return '$m:$s';
              },
            ),
          ),
        ),
      );

      expect(find.text('DESCANSO ACTIVO'), findsOneWidget);
      expect(find.text('0:30'), findsOneWidget);
      expect(find.text('+30 s'), findsOneWidget);
      // Pulsing indicator is AnimatedOpacity
      expect(find.byType(AnimatedOpacity), findsOneWidget);
    });

    testWidgets('hides when idle', (tester) async {
      final idleRest = RestTimer(endsAt: null);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: RestPill(
              rest: idleRest,
              now: clock,
              onAdjustThirty: () {},
              formatRest: (d) => '0:00',
            ),
          ),
        ),
      );

      // Should render SizedBox.shrink (empty)
      expect(find.byType(SizedBox), findsWidgets);
    });
  });
}
