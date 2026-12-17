import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/app/theme/palette.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_loader.dart';
import 'package:hevywork/ui/widgets/skeleton/skeleton_theme.dart';

void main() {
  test('SkeletonTheme exposes the skeleton tokens from the app palette', () {
    const theme = SkeletonTheme.standard;

    expect(theme.shimmerDuration, const Duration(milliseconds: 1500));
    expect(theme.baseColor, kSurfaceContainerLow);
    expect(theme.highlightColor, kSurfaceContainer);
    expect(theme.borderRadius, 12.0);
    expect(theme.spacing, greaterThan(0.0));

    expect(theme.copyWith(borderRadius: 20).borderRadius, 20.0);
    expect(
      theme.lerp(theme.copyWith(baseColor: kSurfaceContainer), 1.0).baseColor,
      kSurfaceContainer,
    );
  });

  testWidgets(
    'SkeletonTheme.of resolves the extension registered in the app theme',
    (WidgetTester tester) async {
      late SkeletonTheme resolved;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) {
              resolved = SkeletonTheme.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(resolved.shimmerDuration, const Duration(milliseconds: 1500));
      expect(resolved.baseColor, kSurfaceContainerLow);
      expect(resolved.highlightColor, kSurfaceContainer);
    },
  );

  testWidgets(
    'enabled loader shimmers with three surface colors and a 1500ms easeInOut reverse loop',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SizedBox(
            width: 320,
            height: 200,
            child: SkeletonLoader(
              enabled: true,
              height: 100,
              width: double.infinity,
              borderRadius: 12,
            ),
          ),
        ),
      );

      final state = tester.state<SkeletonShimmerState>(
        find.byType(SkeletonShimmer),
      );
      expect(state.controller.duration, const Duration(milliseconds: 1500));
      expect(state.curve.curve, Curves.easeInOut);
      expect(state.curve.parent, same(state.controller));
      expect(state.controller.isAnimating, isTrue);

      expect(
        state.gradient.colors,
        equals(<Color>[
          kSurfaceContainerLow,
          kSurfaceContainer,
          kSurfaceContainerLow,
        ]),
      );

      final mask = tester.widget<ShaderMask>(find.byType(ShaderMask));
      expect(mask.blendMode, BlendMode.srcIn);
      expect(
        mask.shaderCallback(const Rect.fromLTWH(0, 0, 100, 100)),
        isNotNull,
      );
      expect(
        tester
            .widget<AnimatedBuilder>(
              find.descendant(
                of: find.byType(SkeletonShimmer),
                matching: find.byType(AnimatedBuilder),
              ),
            )
            .animation,
        same(state.curve),
      );

      await tester.pump(const Duration(milliseconds: 1600));
      final valueAtFullPeriod = state.controller.value;
      expect(valueAtFullPeriod, greaterThan(0.85));

      await tester.pump(const Duration(milliseconds: 100));
      expect(state.controller.value, lessThan(valueAtFullPeriod));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'prefersReducedMotion renders a static ColoredBox with no running controller',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: const SkeletonLoader(
              enabled: true,
              height: 100,
              width: double.infinity,
              borderRadius: 12,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(SkeletonShimmer), findsNothing);
      expect(find.byType(ShaderMask), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SkeletonLoader),
          matching: find.byType(AnimatedBuilder),
        ),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == kSurfaceContainerLow,
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<ClipRRect>(find.byType(ClipRRect)).borderRadius,
        BorderRadius.circular(12),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disabled loader shows its child', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SkeletonLoader(enabled: false, height: 100, child: Text('Listo')),
      ),
    );

    expect(find.text('Listo'), findsOneWidget);
    expect(find.byType(SkeletonShimmer), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('disabled loader without a child shows a sized SizedBox', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SkeletonLoader(enabled: false, height: 48, width: 120),
      ),
    );

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SizedBox && widget.width == 120 && widget.height == 48,
      ),
      findsOneWidget,
    );
    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('skeletons do not overflow at 320dp with a 1.3 text scaler', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: const Scaffold(
            body: Column(
              children: [
                Text('Cargando entrenamientos y medidas corporales'),
                SkeletonLoader(
                  enabled: true,
                  height: 88,
                  width: double.infinity,
                  borderRadius: 12,
                ),
                SkeletonLoader(
                  enabled: true,
                  height: 88,
                  width: double.infinity,
                  borderRadius: 12,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    expect(tester.takeException(), isNull);
    expect(find.byType(SkeletonLoader), findsNWidgets(2));
    for (final element in find.byType(SkeletonLoader).evaluate()) {
      final box = element.renderObject! as RenderBox;
      expect(box.size.width, lessThanOrEqualTo(320.0));
    }
  });
}
