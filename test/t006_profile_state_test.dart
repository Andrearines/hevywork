import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/data/sync/sync_state.dart';
import 'package:hevywork/main.dart';
import 'package:hevywork/ui/views/profile_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('derivación pura de los cinco estados', () {
    SyncStatusSnapshot derive({
      bool hasSession = true,
      bool busy = false,
      bool claimComplete = true,
      int pendingCount = 0,
      int deadLetterCount = 0,
      int mediaPendingCount = 0,
      bool lastPullComplete = true,
      bool needsAttention = false,
    }) => SyncStatusSnapshot.derive(
      hasSession: hasSession,
      busy: busy,
      claimComplete: claimComplete,
      pendingCount: pendingCount,
      deadLetterCount: deadLetterCount,
      mediaPendingCount: mediaPendingCount,
      lastPullComplete: lastPullComplete,
      needsAttention: needsAttention,
      lastSuccessfulSyncAt: null,
    );

    test('sin sesión siempre es Sin cuenta', () {
      expect(
        derive(hasSession: false, needsAttention: true, busy: true).status,
        SyncStatus.noAccount,
      );
      expect(derive(hasSession: false).label, 'Sin cuenta');
    });

    test('ciclo completo y motor libre es Actualizado', () {
      final state = derive();
      expect(state.status, SyncStatus.upToDate);
      expect(state.label, 'Actualizado');
      expect(state.hasUnfinishedWork, isFalse);
    });

    test('trabajo pendiente sin motor ocupado es Pendiente', () {
      expect(derive(pendingCount: 2).status, SyncStatus.pending);
      expect(derive(claimComplete: false).status, SyncStatus.pending);
      expect(derive(mediaPendingCount: 1).status, SyncStatus.pending);
      expect(derive(lastPullComplete: false).status, SyncStatus.pending);
      expect(derive(pendingCount: 1).label, 'Pendiente');
    });

    test('el mismo trabajo con motor ocupado es Sincronizando', () {
      expect(derive(pendingCount: 2, busy: true).status, SyncStatus.syncing);
      expect(derive(pendingCount: 1, busy: true).label, 'Sincronizando');
    });

    test('dead-letter o atención ganan incluso con el motor ocupado', () {
      expect(
        derive(deadLetterCount: 1, busy: true).status,
        SyncStatus.needsAttention,
      );
      expect(derive(needsAttention: true).status, SyncStatus.needsAttention);
      expect(derive(needsAttention: true).label, 'Necesita atención');
    });

    test('la etiqueta nunca contiene SQL, tokens ni stack traces', () {
      for (final status in SyncStatus.values) {
        final label = syncStatusLabels[status]!;
        expect(label, isNot(contains('SELECT')));
        expect(label, isNot(contains('token')));
        expect(label, isNot(contains('Exception')));
      }
      for (final description in syncStatusDescriptions.values) {
        expect(description, isNot(contains('SELECT')));
        expect(description, isNot(contains('token')));
      }
    });
  });

  group('ProfileView muestra el estado derivado', () {
    setUpAll(() async {
      localDb = AppDatabase(NativeDatabase.memory());
      syncEngine = SyncEngine(localDb, null);
      catalogRepository = CatalogRepository(localDb);
      workoutRepository = WorkoutRepository(localDb);
      routineRepository = RoutineRepository(localDb, workoutRepository);
      goalRepository = GoalRepository(localDb);
      bodyMetricRepository = BodyMetricRepository(localDb);
      fatigueRepository = FatigueRepository(localDb);
      profileRepository = ProfileRepository(localDb);
    });

    tearDownAll(() => localDb.close());

    setUp(() async {
      await localDb.delete(localDb.syncQueue).go();
      await (localDb.update(
        localDb.localProfiles,
      )..where((t) => t.id.equals(1))).write(
        const LocalProfilesCompanion(
          syncNeedsAttention: Value(false),
          lastSuccessfulSyncAt: Value(null),
        ),
      );
      syncEngine.status.hasSession = false;
      syncEngine.status.busy = false;
      syncEngine.status.claimComplete = false;
      syncEngine.status.lastPullComplete = false;
      await syncEngine.status.refresh(localDb);
    });

    Future<void> pumpView(
      WidgetTester tester, {
      double width = 400,
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(body: ProfileView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }

    Future<void> setHealthy() async {
      syncEngine.status.hasSession = true;
      syncEngine.status.claimComplete = true;
      syncEngine.status.lastPullComplete = true;
      await syncEngine.status.refresh(localDb);
    }

    String? labelOf(WidgetTester tester) {
      final widget = tester.widget<Text>(
        find.byKey(const Key('sync-status-label')),
      );
      return widget.data;
    }

    testWidgets(
      'Sin cuenta, Pendiente, Sincronizando, Actualizado y atención',
      (tester) async {
        await pumpView(tester);
        expect(labelOf(tester), 'Sin cuenta');

        await setHealthy();
        await localDb
            .into(localDb.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                id: 'q-state',
                operation: 'upsert',
                targetTable: 'workouts',
                payload: '{"id":"w1"}',
                nextAttemptAt: DateTime.now(),
              ),
            );
        await syncEngine.status.refresh(localDb);
        await tester.pump();
        expect(labelOf(tester), 'Pendiente');

        syncEngine.status.busy = true;
        await tester.pump();
        expect(labelOf(tester), 'Sincronizando');

        syncEngine.status.busy = false;
        await localDb.delete(localDb.syncQueue).go();
        await syncEngine.status.refresh(localDb);
        await tester.pump();
        expect(labelOf(tester), 'Actualizado');

        await (localDb.update(
          localDb.localProfiles,
        )..where((t) => t.id.equals(1))).write(
          const LocalProfilesCompanion(syncNeedsAttention: Value(true)),
        );
        await syncEngine.status.refresh(localDb);
        await tester.pump();
        expect(labelOf(tester), 'Necesita atención');
        expect(find.text('Reintentar sincronización'), findsOneWidget);
        await unmount(tester);
      },
    );

    testWidgets('reintento no borra datos ni limpia la atención por sí solo', (
      tester,
    ) async {
      await pumpView(tester);
      await setHealthy();
      await (localDb.update(localDb.localProfiles)
            ..where((t) => t.id.equals(1)))
          .write(const LocalProfilesCompanion(syncNeedsAttention: Value(true)));
      await localDb
          .into(localDb.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              id: 'q-dead',
              operation: 'upsert',
              targetTable: 'workouts',
              payload: '{"id":"w1"}',
              status: const Value('dead_letter'),
              attempts: const Value(11),
              nextAttemptAt: DateTime.now(),
            ),
          );
      await syncEngine.status.refresh(localDb);
      await tester.pump();

      await tester.tap(find.byKey(const Key('sync-retry-button')));
      await tester.pump();

      expect(labelOf(tester), 'Necesita atención');
      final reactivated =
          (await localDb.select(localDb.syncQueue).get()).single;
      expect(reactivated.status, 'pending');
      expect(reactivated.attempts, 0);
      expect(reactivated.payload, '{"id":"w1"}');
      final profile = await localDb.select(localDb.localProfiles).getSingle();
      expect(profile.syncNeedsAttention, isTrue);
      await unmount(tester);
    });

    testWidgets('cambio de cuenta no hereda un Actualizado previo', (
      tester,
    ) async {
      await pumpView(tester);
      await setHealthy();
      await syncEngine.status.refresh(localDb);
      await tester.pump();
      expect(labelOf(tester), 'Actualizado');

      syncEngine.status.hasSession = false;
      await syncEngine.status.refresh(localDb);
      await tester.pump();
      expect(labelOf(tester), 'Sin cuenta');
      await unmount(tester);
    });

    testWidgets('no expone secretos y es usable a 320/375/640/1024 con 1.3x', (
      tester,
    ) async {
      await pumpView(tester, width: 320, textScale: 1.3);
      await setHealthy();
      await syncEngine.status.refresh(localDb);
      for (final width in const [320.0, 375.0, 640.0, 1024.0]) {
        tester.view.physicalSize = Size(width, 1400);
        await tester.pump();
        expect(find.byKey(const Key('sync-status-label')), findsOneWidget);
        expect(tester.takeException(), isNull);
        final label = labelOf(tester);
        expect(label, isNot(contains('SELECT')));
        expect(label, isNot(contains('token')));
        expect(label, isNot(contains('http')));
      }
      await unmount(tester);
    });
  });
}
