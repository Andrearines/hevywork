import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/onboarding_providers.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/onboarding/onboarding_flow_view.dart';

class _NavigatorProbe extends StatefulWidget {
  const _NavigatorProbe({
    super.key,
    required this.onInit,
    required this.onDispose,
  });

  final VoidCallback onInit;
  final VoidCallback onDispose;

  @override
  State<_NavigatorProbe> createState() => _NavigatorProbeState();
}

class _NavigatorProbeState extends State<_NavigatorProbe> {
  int _counter = 0;

  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          key: const Key('probe-counter'),
          onPressed: () => setState(() => _counter++),
          child: Text('contador $_counter'),
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late SyncEngine engine;
  late ProfileRepository profiles;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    engine = SyncEngine(db, null);
    profiles = ProfileRepository(db);
    await profiles.current();
  });

  tearDown(() async {
    engine.stop();
    await db.close();
  });

  List<Override> overrides() => [
    appDatabaseProvider.overrideWithValue(db),
    syncEngineProvider.overrideWithValue(engine),
    localUserIdProvider.overrideWith((ref) => Stream.value('test-user')),
  ];

  List<Override> realProviderOverrides() => [
    appDatabaseProvider.overrideWithValue(db),
    syncEngineProvider.overrideWithValue(engine),
    profileRepositoryProvider.overrideWithValue(profiles),
  ];

  Future<void> grantRequiredConsents(String localUserId) async {
    final repository = ConsentRepositoryImpl(UserConsentRepository(db));
    await repository.grant(
      localUserId: localUserId,
      consentKey: 'C-01',
      version: 'terminos-v1.0',
    );
    await repository.grant(
      localUserId: localUserId,
      consentKey: 'C-02',
      version: 'privacidad-v1.0',
    );
  }

  Future<void> flushStreams(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<WidgetRef> pumpGate(
    WidgetTester tester, {
    List<Override>? scopeOverrides,
    WidgetBuilder? mainBuilder,
    bool settle = true,
  }) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    });
    late WidgetRef captured;
    final builder =
        mainBuilder ??
        (_) => const KeyedSubtree(
          key: Key('main-navigator'),
          child: SizedBox.shrink(),
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: scopeOverrides ?? overrides(),
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return OnboardingGate(mainBuilder: builder);
            },
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    return captured;
  }

  testWidgets('al completar onboarding entra en la app sin reiniciar', (
    tester,
  ) async {
    final ref = await pumpGate(tester);

    expect(find.byType(OnboardingFlowView), findsOneWidget);
    expect(find.byKey(const Key('main-navigator')), findsNothing);

    ref.read(onboardingCompleteProvider.notifier).state = true;
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingFlowView), findsNothing);
    expect(find.byKey(const Key('main-navigator')), findsOneWidget);
  });

  testWidgets(
    'con terminos y privacidad persistidos abre la app directamente',
    (tester) async {
      final localUserId = (await profiles.current()).localUserId;
      final repository = ConsentRepositoryImpl(UserConsentRepository(db));
      await repository.grant(
        localUserId: localUserId,
        consentKey: 'C-01',
        version: 'terminos-v1.0',
      );
      await repository.grant(
        localUserId: localUserId,
        consentKey: 'C-02',
        version: 'privacidad-v1.0',
      );

      await pumpGate(tester);

      expect(find.byType(OnboardingFlowView), findsNothing);
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
    },
  );

  test('localUserIdProvider emite solo cuando cambia local_user_id', () async {
    final container = ProviderContainer(
      overrides: [profileRepositoryProvider.overrideWithValue(profiles)],
    );
    addTearDown(container.dispose);
    final initial = (await profiles.current()).localUserId;
    final emissions = <String>[];
    final subscription = container.listen<AsyncValue<String>>(
      localUserIdProvider,
      (previous, next) {
        final value = next.value;
        if (value != null) emissions.add(value);
      },
    );
    addTearDown(subscription.close);
    await pumpEventQueue();
    expect(emissions, [initial]);

    await profiles.setDisplayName('Ana');
    await profiles.setUnitSystem('imperial');
    await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
      LocalProfilesCompanion(
        lastActiveWorkoutId: const Value('w-1'),
        lastSuccessfulSyncAt: Value(DateTime(2026, 12, 30)),
        syncNeedsAttention: const Value(true),
        authUserId: const Value('auth-1'),
      ),
    );
    await pumpEventQueue();
    expect(emissions, [initial]);

    await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
      const LocalProfilesCompanion(localUserId: Value('user-nuevo')),
    );
    await pumpEventQueue();
    expect(emissions, [initial, 'user-nuevo']);
  });

  testWidgets(
    'CA-033 escribir local_profiles sin cambiar local_user_id no desmonta MainNavigator',
    (tester) async {
      final initial = (await profiles.current()).localUserId;
      await grantRequiredConsents(initial);
      var inits = 0;
      var disposes = 0;
      await pumpGate(
        tester,
        scopeOverrides: realProviderOverrides(),
        mainBuilder: (_) => _NavigatorProbe(
          key: const Key('main-navigator'),
          onInit: () => inits++,
          onDispose: () => disposes++,
        ),
      );

      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
      await tester.tap(find.byKey(const Key('probe-counter')));
      await tester.pump();
      expect(find.text('contador 1'), findsOneWidget);

      await profiles.setDisplayName('Ana');
      await profiles.setUnitSystem('imperial');
      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        LocalProfilesCompanion(
          lastActiveWorkoutId: const Value('w-1'),
          lastSuccessfulSyncAt: Value(DateTime(2026, 12, 30)),
          syncNeedsAttention: const Value(true),
          authUserId: const Value('auth-1'),
        ),
      );
      await flushStreams(tester);
      await tester.pumpAndSettle();

      expect(inits, 1);
      expect(disposes, 0);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
      expect(find.text('contador 1'), findsOneWidget);
      expect(find.byType(OnboardingFlowView), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );

  testWidgets(
    'CA-034 emisión idéntica y rebuild sin cambio de identidad reutilizan el Future',
    (tester) async {
      final localUserId = (await profiles.current()).localUserId;
      await grantRequiredConsents(localUserId);
      final controller = StreamController<String>();
      addTearDown(controller.close);
      var inits = 0;
      var disposes = 0;
      final ref = await pumpGate(
        tester,
        settle: false,
        scopeOverrides: [
          appDatabaseProvider.overrideWithValue(db),
          syncEngineProvider.overrideWithValue(engine),
          localUserIdProvider.overrideWith((ref) => controller.stream),
        ],
        mainBuilder: (_) => _NavigatorProbe(
          key: const Key('main-navigator'),
          onInit: () => inits++,
          onDispose: () => disposes++,
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      controller.add(localUserId);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
      expect(inits, 1);
      expect(disposes, 0);

      await tester.tap(find.byKey(const Key('probe-counter')));
      await tester.pump();
      expect(find.text('contador 1'), findsOneWidget);

      controller.add(localUserId);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(inits, 1);
      expect(disposes, 0);
      expect(find.text('contador 1'), findsOneWidget);

      ref.read(onboardingCompleteProvider.notifier).state = true;
      await tester.pumpAndSettle();
      expect(inits, 1);
      expect(disposes, 0);
      expect(find.text('contador 1'), findsOneWidget);
    },
  );

  testWidgets(
    'CA-034 cambio real de local_user_id recrea el Future y reevalúa C-01/C-02',
    (tester) async {
      final initial = (await profiles.current()).localUserId;
      await grantRequiredConsents(initial);
      var inits = 0;
      var disposes = 0;
      final ref = await pumpGate(
        tester,
        scopeOverrides: realProviderOverrides(),
        mainBuilder: (_) => _NavigatorProbe(
          key: const Key('main-navigator'),
          onInit: () => inits++,
          onDispose: () => disposes++,
        ),
      );
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
      expect(inits, 1);

      await db.delete(db.userConsents).go();
      ref.read(consentRepositoryProvider).invalidateCache();
      await flushStreams(tester);
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);

      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        const LocalProfilesCompanion(
          localUserId: Value('user-sin-consentimientos'),
        ),
      );
      await flushStreams(tester);
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingFlowView), findsOneWidget);
      expect(find.byKey(const Key('main-navigator')), findsNothing);
      expect(disposes, 1);

      await grantRequiredConsents('user-con-consentimientos');
      ref.read(consentRepositoryProvider).invalidateCache();
      await flushStreams(tester);
      expect(find.byType(OnboardingFlowView), findsOneWidget);

      await (db.update(db.localProfiles)..where((t) => t.id.equals(1))).write(
        const LocalProfilesCompanion(
          localUserId: Value('user-con-consentimientos'),
        ),
      );
      await flushStreams(tester);
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingFlowView), findsNothing);
      expect(find.byKey(const Key('main-navigator')), findsOneWidget);
      expect(inits, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
  );
}
