import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/onboarding_providers.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/onboarding/onboarding_flow_view.dart';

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

  Future<WidgetRef> pumpGate(WidgetTester tester) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    });
    late WidgetRef captured;
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return OnboardingGate(
                mainBuilder: (_) => const KeyedSubtree(
                  key: Key('main-navigator'),
                  child: SizedBox.shrink(),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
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
}
