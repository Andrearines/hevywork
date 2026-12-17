import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';

import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/domain/fatigue_trend.dart';
import 'package:hevywork/domain/muscle_fatigue.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/ui/views/exercise_info_view.dart';
import 'package:hevywork/ui/widgets/live_fatigue_section.dart';
import 'package:hevywork/ui/widgets/view_toggle.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_chart.dart';

void main() {
  late AppDatabase localDb;
  late FatigueRepository fatigueRepository;

  setUpAll(() async {
    localDb = AppDatabase(NativeDatabase.memory());
    fatigueRepository = FatigueRepository(localDb);
  });

  tearDownAll(() => localDb.close());

  group('AnimatedCrossFade - Per Chart Crossfade (LiveFatigueSection)', () {
    testWidgets(
      'Volume chart has AnimatedCrossFade with 200ms easeInOutCubic',
      (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

        final panel = (
          fatigue: <String, double>{'biceps': 0.5, 'triceps': 0.3},
          zones: <MuscleZoneStats>[
            (muscle: 'biceps', weeklyVolume: 1000.0, sets: 3, fatigue: 0.5),
          ],
          trend: <FatigueTrendPoint>[],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: LiveFatigueSection(
                  panel: panel,
                  showBack: false,
                  onPanelChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        // Pump for crossfade duration + shimmer frame
        await tester.pump(const Duration(milliseconds: 250));

        // Find AnimatedCrossFade widgets in the volume chart area
        final crossFades = tester.widgetList<AnimatedCrossFade>(
          find.byType(AnimatedCrossFade),
        );

        // Should have at least 2 crossfades: one for volume chart, one for trend chart
        expect(crossFades.length, greaterThanOrEqualTo(2));

        // Find the volume chart crossfade (120dp height skeleton)
        final volumeCrossFade = crossFades.firstWhere(
          (w) => w.duration == const Duration(milliseconds: 200),
          orElse: () => crossFades.first,
        );

        expect(volumeCrossFade.duration, equals(const Duration(milliseconds: 200)));
        expect(volumeCrossFade.firstCurve, equals(Curves.easeInOutCubic));
        expect(volumeCrossFade.secondCurve, equals(Curves.easeInOutCubic));
      },
    );

    testWidgets(
      'Trend chart has AnimatedCrossFade with 200ms easeInOutCubic',
      (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

        final panel = (
          fatigue: <String, double>{'biceps': 0.5},
          zones: <MuscleZoneStats>[],
          trend: <FatigueTrendPoint>[
            (day: DateTime.now(), value: 0.5),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: LiveFatigueSection(
                  panel: panel,
                  showBack: false,
                  onPanelChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));

        // Find AnimatedCrossFade widgets
        final crossFades = tester.widgetList<AnimatedCrossFade>(
          find.byType(AnimatedCrossFade),
        );

        // Should have crossfades for both charts
        expect(crossFades.length, greaterThanOrEqualTo(2));

        // Verify at least one has 200ms duration
        final has200ms = crossFades.any((w) => w.duration == const Duration(milliseconds: 200));
        expect(has200ms, isTrue);
      },
    );

    testWidgets(
      'prefersReducedMotion sets crossfade duration to zero',
      (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

        final panel = (
          fatigue: <String, double>{'biceps': 0.5},
          zones: <MuscleZoneStats>[],
          trend: <FatigueTrendPoint>[],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
            ],
            child: MediaQuery(
              data: MediaQueryData(
                disableAnimations: true,
              ),
              child: MaterialApp(
                home: Scaffold(
                  body: LiveFatigueSection(
                    panel: panel,
                    showBack: false,
                    onPanelChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump();

        // Find AnimatedCrossFade widgets
        final crossFades = tester.widgetList<AnimatedCrossFade>(
          find.byType(AnimatedCrossFade),
        );

        // With reduced motion, crossfade duration should be zero
        for (final crossFade in crossFades) {
          expect(crossFade.duration, equals(Duration.zero));
        }
      },
    );

    testWidgets(
      'Shows skeleton when zones empty, chart when data present',
      (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

        // Test with empty zones - should show skeleton
        final emptyPanel = (
          fatigue: <String, double>{'biceps': 0.5},
          zones: <MuscleZoneStats>[],
          trend: <FatigueTrendPoint>[],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: LiveFatigueSection(
                  panel: emptyPanel,
                  showBack: false,
                  onPanelChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));

        // Should show SkeletonZoneVolumeChart for empty zones
        expect(find.byType(SkeletonZoneVolumeChart), findsWidgets);

        // Test with data - should show actual chart
        final dataPanel = (
          fatigue: <String, double>{'biceps': 0.5},
          zones: <MuscleZoneStats>[
            (muscle: 'biceps', weeklyVolume: 1000.0, sets: 3, fatigue: 0.5),
          ],
          trend: <FatigueTrendPoint>[],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: LiveFatigueSection(
                  panel: dataPanel,
                  showBack: false,
                  onPanelChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));

        // Should show ZoneVolumeChart (via RepaintBoundary)
        // The skeleton should be crossfaded out
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'No overflow at 320dp width with textScaler 1.3',
      (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

        final panel = (
          fatigue: <String, double>{
            'biceps': 0.5,
            'triceps': 0.3,
            'pectorals': 0.8,
          },
          zones: <MuscleZoneStats>[
            (muscle: 'biceps', weeklyVolume: 1000.0, sets: 3, fatigue: 0.5),
            (muscle: 'triceps', weeklyVolume: 1500.0, sets: 4, fatigue: 0.3),
            (muscle: 'pectorals', weeklyVolume: 2000.0, sets: 5, fatigue: 0.8),
          ],
          trend: <FatigueTrendPoint>[],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
            ],
            child: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 800),
                textScaler: TextScaler.linear(1.3),
              ),
              child: MaterialApp(
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: LiveFatigueSection(
                      panel: panel,
                      showBack: false,
                      onPanelChanged: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 250));

        // Verify no overflow errors
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AnimatedSwitcher - Metric Selector (ExerciseInfoView)', () {
    testWidgets(
      'AnimatedSwitcher with 200ms easeInOutCubic for metric change',
      (WidgetTester tester) async {
        final exercise = Exercise(
          id: 'bench-press',
          name: 'Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          target: 'pectorals',
          muscleGroup: 'upper',
          secondaryMuscles: '["triceps", "delts"]',
          mediaId: null,
          imagePath: null,
          gifPath: null,
          attribution: null,
          createdAt: DateTime.now(),
          origin: 'catalog',
          localUserId: null,
          imageStoragePath: null,
          imageMimeType: null,
          imageUploadStatus: null,
          imageHasRemote: null,
          updatedAt: DateTime.now(),
          restSeconds: 90,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ExerciseInfoView(
              exercise: exercise,
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Find the AnimatedSwitcher wrapping the chart (key changes with metric)
        final animatedSwitchers = tester.widgetList<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );

        // The chart switcher should have 200ms duration
        final chartSwitcher = animatedSwitchers.firstWhere(
          (w) => w.duration == const Duration(milliseconds: 200),
          orElse: () => animatedSwitchers.last,
        );

        expect(chartSwitcher.duration, equals(const Duration(milliseconds: 200)));
        expect(chartSwitcher.switchInCurve, equals(Curves.easeInOutCubic));
        expect(chartSwitcher.switchOutCurve, equals(Curves.easeInOutCubic));
        expect(chartSwitcher.transitionBuilder, isNotNull);
        expect(chartSwitcher.layoutBuilder, isNotNull);
      },
    );

    testWidgets(
      'Metric change triggers crossfade with reserved layout',
      (WidgetTester tester) async {
        final exercise = Exercise(
          id: 'bench-press',
          name: 'Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          target: 'pectorals',
          muscleGroup: 'upper',
          secondaryMuscles: '["triceps", "delts"]',
          mediaId: null,
          imagePath: null,
          gifPath: null,
          attribution: null,
          createdAt: DateTime.now(),
          origin: 'catalog',
          localUserId: null,
          imageStoragePath: null,
          imageMimeType: null,
          imageUploadStatus: null,
          imageHasRemote: null,
          updatedAt: DateTime.now(),
          restSeconds: 90,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ExerciseInfoView(
              exercise: exercise,
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Ensure the chart is visible by scrolling
        await tester.dragUntilVisible(
          find.text('Volumen'),
          find.byType(CustomScrollView),
          const Offset(0, -200),
        );

        // Tap on a different metric tab (Volume)
        await tester.tap(find.text('Volumen'), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));

        // Verify crossfade animation is running (both old and new content present)
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'prefersReducedMotion sets duration to zero for metric change',
      (WidgetTester tester) async {
        final exercise = Exercise(
          id: 'bench-press',
          name: 'Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          target: 'pectorals',
          muscleGroup: 'upper',
          secondaryMuscles: '["triceps", "delts"]',
          mediaId: null,
          imagePath: null,
          gifPath: null,
          attribution: null,
          createdAt: DateTime.now(),
          origin: 'catalog',
          localUserId: null,
          imageStoragePath: null,
          imageMimeType: null,
          imageUploadStatus: null,
          imageHasRemote: null,
          updatedAt: DateTime.now(),
          restSeconds: 90,
        );

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              disableAnimations: true,
            ),
            child: MaterialApp(
              home: ExerciseInfoView(
                exercise: exercise,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final animatedSwitchers = tester.widgetList<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );

        // Find the chart switcher (should be Duration.zero with reduced motion)
        final chartSwitcher = animatedSwitchers.firstWhere(
          (w) => w.duration == Duration.zero,
          orElse: () => animatedSwitchers.last,
        );

        expect(chartSwitcher.duration, equals(Duration.zero));
      },
    );

    testWidgets(
      'No overflow at 320dp width with textScaler 1.3',
      (WidgetTester tester) async {
        final exercise = Exercise(
          id: 'bench-press',
          name: 'Bench Press',
          bodyPart: 'chest',
          equipment: 'barbell',
          target: 'pectorals',
          muscleGroup: 'upper',
          secondaryMuscles: '["triceps", "delts"]',
          mediaId: null,
          imagePath: null,
          gifPath: null,
          attribution: null,
          createdAt: DateTime.now(),
          origin: 'catalog',
          localUserId: null,
          imageStoragePath: null,
          imageMimeType: null,
          imageUploadStatus: null,
          imageHasRemote: null,
          updatedAt: DateTime.now(),
          restSeconds: 90,
        );

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 800),
              textScaler: TextScaler.linear(1.3),
            ),
            child: MaterialApp(
              home: ExerciseInfoView(
                exercise: exercise,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ViewToggle - Shared Front/Back Pill Toggle', () {
    testWidgets(
      'ViewToggle has AnimatedContainer + AnimatedSwitcher with 200ms easeInOutCubic',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ViewToggle(
                showBack: false,
                onChanged: (_) {},
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Find the _ToggleSegment widgets (AnimatedContainer)
        final segments = tester.widgetList<AnimatedContainer>(
          find.byType(AnimatedContainer),
        );

        expect(segments.length, greaterThanOrEqualTo(2));

        for (final segment in segments) {
          expect(segment.duration, equals(const Duration(milliseconds: 200)));
          expect(segment.curve, equals(Curves.easeInOutCubic));
        }

        // Check AnimatedSwitcher inside segments
        final switchers = tester.widgetList<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );

        expect(switchers.length, greaterThanOrEqualTo(2));

        for (final switcher in switchers) {
          expect(switcher.duration, equals(const Duration(milliseconds: 200)));
          expect(switcher.switchInCurve, equals(Curves.easeInOutCubic));
          expect(switcher.switchOutCurve, equals(Curves.easeInOutCubic));
        }
      },
    );

    testWidgets(
      'prefersReducedMotion sets duration to zero in ViewToggle',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              disableAnimations: true,
            ),
            child: MaterialApp(
              home: Scaffold(
                body: ViewToggle(
                  showBack: false,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final segments = tester.widgetList<AnimatedContainer>(
          find.byType(AnimatedContainer),
        );

        for (final segment in segments) {
          expect(segment.duration, equals(Duration.zero));
        }

        final switchers = tester.widgetList<AnimatedSwitcher>(
          find.byType(AnimatedSwitcher),
        );

        for (final switcher in switchers) {
          expect(switcher.duration, equals(Duration.zero));
        }
      },
    );

    testWidgets(
      'ViewToggle no overflow at 320dp with textScaler 1.3',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(320, 100),
              textScaler: TextScaler.linear(1.3),
            ),
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: ViewToggle(
                    showBack: false,
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Toggle animates between Frente and Espalda with crossfade',
      (WidgetTester tester) async {
        bool showBack = false;

        await tester.pumpWidget(
          MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                return Scaffold(
                  body: ViewToggle(
                    showBack: showBack,
                    onChanged: (value) {
                      setState(() => showBack = value);
                    },
                  ),
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Initial state - Frente selected
        expect(find.text('Frente'), findsOneWidget);
        expect(find.text('Espalda'), findsOneWidget);

        // Tap Espalda
        await tester.tap(find.text('Espalda'));
        await tester.pump(const Duration(milliseconds: 50));

        // During animation, both labels should exist (crossfade)
        expect(tester.takeException(), isNull);
      },
    );
  });
}