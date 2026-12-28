import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/ui/widgets/hevy_app_bar.dart';

void main() {
  Widget shell(
    PreferredSizeWidget Function(BuildContext context) appBar, {
    double topInset = 0,
    double textScale = 1.0,
    Size size = const Size(400, 800),
  }) {
    return MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: EdgeInsets.only(top: topInset),
          textScaler: TextScaler.linear(textScale),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (context) =>
            Scaffold(appBar: appBar(context), body: const SizedBox.expand()),
      ),
    );
  }

  double preferredHeight(WidgetTester tester) {
    final element = find
        .ancestor(
          of: find.byType(HevyAppBar),
          matching: find.byType(PreferredSize),
        )
        .evaluate()
        .single;
    return (element.widget as PreferredSize).preferredSize.height;
  }

  testWidgets('altura preferida es 64 + inset en modo principal y secundario', (
    tester,
  ) async {
    await tester.pumpWidget(
      shell(
        (context) => hevyAppBar(context, onProfileTap: () {}),
        topInset: 24,
      ),
    );
    expect(preferredHeight(tester), 24 + 64);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    await tester.pumpWidget(
      shell(
        (context) => hevySecondaryAppBar(context, title: 'Detalle'),
        topInset: 24,
      ),
    );
    expect(preferredHeight(tester), 24 + 64);
  });

  testWidgets(
    'blur sigma 24, superficie translúcida y sin sombras ni elevación',
    (tester) async {
      await tester.pumpWidget(
        shell((context) => hevyAppBar(context, onProfileTap: () {})),
      );

      final backdrop = tester.widget<BackdropFilter>(
        find.byType(BackdropFilter),
      );
      expect(
        backdrop.filter.toString(),
        ui.ImageFilter.blur(
          sigmaX: kHevyAppBarBlurSigma,
          sigmaY: kHevyAppBarBlurSigma,
        ).toString(),
      );

      final surface =
          find
                  .descendant(
                    of: find.byType(BackdropFilter),
                    matching: find.byType(Container),
                  )
                  .evaluate()
                  .first
                  .widget
              as Container;
      expect(surface.color, isNotNull);
      expect(surface.color!.toARGB32() >> 24, 204);
      expect(surface.decoration, isNull);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).boxShadow != null,
        ),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Material && widget.elevation > 0,
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'modo principal: sin logo/divisor/título, avatar y lupa condicional',
    (tester) async {
      var profileCalls = 0;
      await tester.pumpWidget(
        shell(
          (context) => hevyAppBar(context, onProfileTap: () => profileCalls++),
        ),
      );

      expect(find.byKey(const Key('app-bar-logo')), findsNothing);
      expect(find.byType(Divider), findsNothing);
      expect(find.text('Entrenar'), findsNothing);
      expect(find.byKey(const Key('app-bar-profile')), findsOneWidget);
      expect(find.byKey(const Key('app-bar-catalog')), findsNothing);

      await tester.tap(find.byKey(const Key('app-bar-profile')));
      await tester.pump();
      expect(profileCalls, 1);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      var catalogCalls = 0;
      await tester.pumpWidget(
        shell(
          (context) => hevyAppBar(
            context,
            onProfileTap: () {},
            onCatalogTap: () => catalogCalls++,
          ),
        ),
      );

      expect(find.byKey(const Key('app-bar-catalog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('app-bar-catalog')));
      await tester.pump();
      expect(catalogCalls, 1);
    },
  );

  testWidgets('targets táctiles y semántica de las acciones principales', (
    tester,
  ) async {
    await tester.pumpWidget(
      shell(
        (context) =>
            hevyAppBar(context, onProfileTap: () {}, onCatalogTap: () {}),
      ),
    );

    for (final key in const [Key('app-bar-catalog'), Key('app-bar-profile')]) {
      final rect = tester.getRect(find.byKey(key));
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
    }
    expect(find.bySemanticsLabel('Catálogo de ejercicios'), findsOneWidget);
    expect(find.bySemanticsLabel('Perfil'), findsOneWidget);
  });

  testWidgets(
    'modo secundario: back, título, subtitle y acciones funcionales',
    (tester) async {
      var backCalls = 0;
      var saveCalls = 0;
      await tester.pumpWidget(
        shell(
          (context) => hevySecondaryAppBar(
            context,
            subtitle: 'BASE DE DATOS',
            title: 'Detalle de Ejercicio',
            leading: IconButton(
              tooltip: 'Volver',
              onPressed: () => backCalls++,
              icon: const Icon(Icons.arrow_back_ios_new),
            ),
            actions: [
              IconButton(
                key: const Key('test-save'),
                tooltip: 'Guardar',
                onPressed: () => saveCalls++,
                icon: const Icon(Icons.save),
              ),
            ],
          ),
        ),
      );

      expect(find.text('BASE DE DATOS'), findsOneWidget);
      expect(find.text('Detalle de Ejercicio'), findsOneWidget);
      expect(find.byTooltip('Volver'), findsOneWidget);
      expect(find.byTooltip('Guardar'), findsOneWidget);
      expect(find.byKey(const Key('app-bar-profile')), findsNothing);
      expect(find.byKey(const Key('app-bar-catalog')), findsNothing);

      await tester.tap(find.byTooltip('Volver'));
      await tester.tap(find.byKey(const Key('test-save')));
      await tester.pump();
      expect(backCalls, 1);
      expect(saveCalls, 1);
    },
  );

  testWidgets('modo secundario añade back automático en ruta pushed', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => TextButton(
                key: const Key('push'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (pushedContext) => Scaffold(
                      appBar: hevySecondaryAppBar(
                        pushedContext,
                        title: 'Pushed',
                      ),
                      body: const SizedBox.expand(),
                    ),
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('push')));
    await tester.pumpAndSettle();
    expect(find.text('Pushed'), findsOneWidget);
    expect(find.byTooltip('Volver'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('push')), findsOneWidget);
  });

  testWidgets('320 dp, escala 1.3 e inset superior sin overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      shell(
        (context) => hevySecondaryAppBar(
          context,
          title: 'Retirar consentimiento de datos de salud',
          subtitle: 'CONFIGURACIÓN DE PRIVACIDAD Y DATOS',
          leading: IconButton(
            tooltip: 'Volver',
            onPressed: () {},
            icon: const Icon(Icons.arrow_back_ios_new),
          ),
          actions: [
            IconButton(
              key: const Key('test-action'),
              tooltip: 'Más opciones',
              onPressed: () {},
              icon: const Icon(Icons.more_vert),
            ),
          ],
        ),
        topInset: 24,
        textScale: 1.3,
      ),
    );

    expect(tester.takeException(), isNull);
    expect(preferredHeight(tester), 24 + 64);
    final action = tester.getRect(find.byKey(const Key('test-action')));
    expect(action.width, greaterThanOrEqualTo(48));
    expect(action.height, greaterThanOrEqualTo(48));
    expect(
      find.text('Retirar consentimiento de datos de salud'),
      findsOneWidget,
    );
  });
}
