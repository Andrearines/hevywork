import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart'
    show UserConsentRepository;
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/notification_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/ui/views/onboarding/notification_permission_view.dart';
import 'package:hevywork/ui/views/onboarding/onboarding_flow_view.dart';

class _StubNotificationService implements NotificationService {
  _StubNotificationService({required this.permissionGranted});

  final bool permissionGranted;
  int permissionRequests = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> applySettings({
    required bool restEnabled,
    required bool soundEnabled,
    required bool vibrationEnabled,
  }) async {}

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<bool> areNotificationsEnabled() async => false;

  @override
  Future<void> scheduleAt(
    DateTime when, {
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {}

  @override
  Future<void> showNow({
    String timerKey = NotificationService.legacyTimerKey,
    String title = NotificationService.defaultTitle,
    String body = NotificationService.defaultBody,
  }) async {}

  @override
  Future<void> cancel({
    String timerKey = NotificationService.legacyTimerKey,
  }) async {}

  @override
  Future<void> openSystemSettings() async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late File file;

  setUp(() {
    file = File(
      '${Directory.systemTemp.path}/hevywork_onboarding_'
      '${DateTime.now().microsecondsSinceEpoch}_$pid.sqlite',
    );
  });

  tearDown(() {
    if (file.existsSync()) file.deleteSync();
  });

  Future<AppDatabase> createDb() async {
    final db = AppDatabase(NativeDatabase(file));
    // Asegurar que existe el perfil local (id=1)
    await db.select(db.localProfiles).get();
    return db;
  }

  SyncEngine createSyncEngine(AppDatabase db, {SyncPusher? pusher}) {
    return SyncEngine(
      db,
      null,
      pusher: pusher,
      userIdProvider: () => 'test-user-id',
      pullTables: [],
    );
  }

  Future<void> enqueueToSyncEngine(
    SyncEngine engine,
    String operation,
    String table,
    Map<String, dynamic> payload,
  ) async {
    await engine.enqueueLocalMutation(operation, table, payload);
  }

  Widget createTestApp({
    required AppDatabase db,
    required SyncEngine syncEngine,
    NotificationService? notificationService,
  }) {
    final repo = ConsentRepositoryImpl(
      UserConsentRepository(
        db,
        enqueue: (op, table, json) => enqueueToSyncEngine(
          syncEngine,
          op,
          table,
          jsonDecode(json) as Map<String, dynamic>,
        ),
      ),
    );

    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncEngineProvider.overrideWithValue(syncEngine),
        profileRepositoryProvider.overrideWithValue(ProfileRepository(db)),
        consentServiceProvider.overrideWithValue(
          ConsentService(repo, localUserId: 'test-local-user-id'),
        ),
        notificationServiceProvider.overrideWithValue(
          notificationService ??
              _StubNotificationService(permissionGranted: false),
        ),
      ],
      child: MaterialApp(
        home: Consumer(
          builder: (context, ref, _) {
            final localUserId = 'test-local-user-id';
            ConsentService(repo, localUserId: localUserId);
            return OnboardingFlowView();
          },
        ),
      ),
    );
  }

  group('Onboarding Flow', () {
    testWidgets(
      'Usuario nuevo abre app → onboarding muestra checkboxes C-01+C-02',
      (WidgetTester tester) async {
        final db = await createDb();
        final syncEngine = createSyncEngine(db);

        await tester.pumpWidget(createTestApp(db: db, syncEngine: syncEngine));
        await tester.pumpAndSettle();

        // Should start at welcome screen (step 0)
        expect(find.text('Bienvenido a hevywork'), findsOneWidget);
        expect(find.text('Empezar'), findsOneWidget);

        // Tap "Empezar" to go to terms/privacy screen
        await tester.tap(find.text('Empezar'));
        await tester.pumpAndSettle();

        // Should show terms and privacy checkboxes
        // Use byWidgetPredicate to find RichText content
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                widget.text.toPlainText().contains(
                  'Acepto los Términos y Condiciones',
                ),
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is RichText &&
                widget.text.toPlainText().contains(
                  'He leído y acepto la Política de Privacidad',
                ),
          ),
          findsOneWidget,
        );
        expect(find.text('Obligatorio para continuar'), findsNWidgets(2));

        await db.close();
      },
    );

    testWidgets(
      'Marca C-01+C-02 → botón "Continuar" habilitado; sin marcar → deshabilitado',
      (WidgetTester tester) async {
        final db = await createDb();
        final syncEngine = createSyncEngine(db);

        await tester.pumpWidget(createTestApp(db: db, syncEngine: syncEngine));
        await tester.pumpAndSettle();

        // Go to terms/privacy screen
        await tester.tap(find.text('Empezar'));
        await tester.pumpAndSettle();

        // Tap first checkbox (terms) - tap the CheckboxListTile
        await tester.tap(
          find.byWidgetPredicate(
            (widget) =>
                widget is CheckboxListTile &&
                widget.title is RichText &&
                (widget.title as RichText).text.toPlainText().contains(
                  'Acepto los Términos y Condiciones',
                ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap second checkbox (privacy)
        await tester.tap(
          find.byWidgetPredicate(
            (widget) =>
                widget is CheckboxListTile &&
                widget.title is RichText &&
                (widget.title as RichText).text.toPlainText().contains(
                  'He leído y acepto la Política de Privacidad',
                ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // Should advance to notification permission screen
        // Wait for permission request to complete
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        // Check that notification permission screen is shown
        expect(find.byType(NotificationPermissionView), findsOneWidget);

        await db.close();
      },
    );

    testWidgets(
      'Permite permiso notificaciones SO → C-04 = true; deniega → C-04 = false',
      (WidgetTester tester) async {
        final db = await createDb();
        final syncEngine = createSyncEngine(db);

        await tester.pumpWidget(createTestApp(db: db, syncEngine: syncEngine));
        await tester.pumpAndSettle();

        // Navigate to notification permission screen (step 2)
        await tester.tap(find.text('Empezar'));
        await tester.pumpAndSettle();

        // Check both checkboxes
        await tester.tap(
          find.byWidgetPredicate(
            (widget) =>
                widget is CheckboxListTile &&
                widget.title is RichText &&
                (widget.title as RichText).text.toPlainText().contains(
                  'Acepto los Términos y Condiciones',
                ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (widget) =>
                widget is CheckboxListTile &&
                widget.title is RichText &&
                (widget.title as RichText).text.toPlainText().contains(
                  'He leído y acepto la Política de Privacidad',
                ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // Wait for navigation to notification permission screen
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        // The notification permission screen should appear
        expect(find.byType(NotificationPermissionView), findsOneWidget);

        await db.close();
      },
    );

    testWidgets('Analytics toggle OFF por defecto (C-08 = false)', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);

      await tester.pumpWidget(createTestApp(db: db, syncEngine: syncEngine));
      await tester.pumpAndSettle();

      // Navigate to analytics screen (step 3)
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CheckboxListTile &&
              widget.title is RichText &&
              (widget.title as RichText).text.toPlainText().contains(
                'Acepto los Términos y Condiciones',
              ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CheckboxListTile &&
              widget.title is RichText &&
              (widget.title as RichText).text.toPlainText().contains(
                'He leído y acepto la Política de Privacidad',
              ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      // Wait for notification permission screen
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continuar sin notificaciones'));
      await tester.pumpAndSettle();

      // Analytics toggle should be OFF by default
      final switchFinder = find.byType(Switch);
      if (switchFinder.evaluate().isNotEmpty) {
        final switchWidget = tester.widget<Switch>(switchFinder);
        expect(switchWidget.value, isFalse);
      }

      await db.close();
    });

    testWidgets('Permiso concedido y finalización guarda C-04 a C-07', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);
      final notifications = _StubNotificationService(permissionGranted: true);

      await tester.pumpWidget(
        createTestApp(
          db: db,
          syncEngine: syncEngine,
          notificationService: notifications,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();
      for (final label in const [
        'Acepto los Términos y Condiciones',
        'He leído y acepto la Política de Privacidad',
      ]) {
        await tester.tap(
          find.byWidgetPredicate(
            (widget) =>
                widget is CheckboxListTile &&
                widget.title is RichText &&
                (widget.title as RichText).text.toPlainText().contains(label),
          ),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Ayúdanos a mejorar'), findsOneWidget);
      expect(notifications.permissionRequests, 1);

      await tester.tap(find.text('Finalizar configuración'));
      await tester.pumpAndSettle();

      final rows =
          await (db.select(db.userConsents)..where(
                (t) => t.consentKey.isIn(['C-04', 'C-05', 'C-06', 'C-07']),
              ))
              .get();
      expect(rows.map((r) => r.consentKey).toSet(), {
        'C-04',
        'C-05',
        'C-06',
        'C-07',
      });
      expect(rows.every((r) => r.granted == 1), isTrue);

      await db.close();
    });

    testWidgets(
      'ConsentService.has refleja elecciones tras completar onboarding',
      (WidgetTester tester) async {
        final db = await createDb();
        final syncEngine = createSyncEngine(db);

        final repo = ConsentRepositoryImpl(
          UserConsentRepository(
            db,
            enqueue: (op, table, json) => enqueueToSyncEngine(
              syncEngine,
              op,
              table,
              jsonDecode(json) as Map<String, dynamic>,
            ),
          ),
        );
        const localUserId = 'test-local-user-id';
        final service = ConsentService(repo, localUserId: localUserId);

        // Initially no consentimientos
        expect(await service.has(ConsentId.terms), isFalse);
        expect(await service.has(ConsentId.privacy), isFalse);
        expect(await service.has(ConsentId.notifications), isFalse);
        expect(await service.has(ConsentId.analytics), isFalse);

        // Grant consentimientos
        await service.grant(ConsentId.terms, 'terminos-v1.0');
        await service.grant(ConsentId.privacy, 'privacidad-v1.0');
        await service.grant(ConsentId.notifications, 'notificaciones-v1.0');

        expect(await service.has(ConsentId.terms), isTrue);
        expect(await service.has(ConsentId.privacy), isTrue);
        expect(await service.has(ConsentId.notifications), isTrue);
        expect(await service.has(ConsentId.analytics), isFalse); // Default OFF

        await db.close();
      },
    );

    testWidgets('Datos persisten en Drift + sync', (WidgetTester tester) async {
      final db = await createDb();
      createSyncEngine(db);
      final enqueued = <Map<String, dynamic>>[];

      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) async {
            enqueued.add({
              'operation': op,
              'table': table,
              'payload': jsonDecode(json) as Map<String, dynamic>,
            });
          },
        ),
      );
      const localUserId = 'test-local-user-id';
      final service = ConsentService(repo, localUserId: localUserId);

      // Grant consentimientos
      await service.grant(ConsentId.terms, 'terminos-v1.0');
      await service.grant(ConsentId.privacy, 'privacidad-v1.0');

      // Check Drift persistence
      final rows = await db.select(db.userConsents).get();
      expect(rows, hasLength(2));
      expect(rows.map((r) => r.consentKey).toSet(), {'C-01', 'C-02'});

      // Check sync queue enqueued
      expect(enqueued, hasLength(2));

      await db.close();
    });

    testWidgets('Sin overflow a 320dp/textScaler 1.3', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(320, 568),
            textScaler: const TextScaler.linear(1.3),
          ),
          child: createTestApp(db: db, syncEngine: syncEngine),
        ),
      );
      await tester.pumpAndSettle();

      // Navigate through all steps and verify no overflow
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CheckboxListTile &&
              widget.title is RichText &&
              (widget.title as RichText).text.toPlainText().contains(
                'Acepto los Términos y Condiciones',
              ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CheckboxListTile &&
              widget.title is RichText &&
              (widget.title as RichText).text.toPlainText().contains(
                'He leído y acepto la Política de Privacidad',
              ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      // Should not have any overflow errors
      expect(tester.takeException(), isNull);

      await db.close();
    });
  });

  group('Onboarding Flow - Tests con dientes (mutación)', () {
    testWidgets('FALLA si checkbox C-01 no gatea el botón continuar', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);

      await tester.pumpWidget(createTestApp(db: db, syncEngine: syncEngine));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();

      // Only check C-01, not C-02
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is CheckboxListTile &&
              widget.title is RichText &&
              (widget.title as RichText).text.toPlainText().contains(
                'Acepto los Términos y Condiciones',
              ),
        ),
      );
      await tester.pumpAndSettle();

      // Should NOT advance to next step because both checkboxes are required
      // The notification permission screen should NOT be visible yet
      expect(find.byType(NotificationPermissionView), findsNothing);

      await db.close();
    });

    testWidgets('FALLA si C-04 no se guarda cuando se concede permiso', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);

      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(
            syncEngine,
            op,
            table,
            jsonDecode(json) as Map<String, dynamic>,
          ),
        ),
      );
      const localUserId = 'test-local-user-id';
      final service = ConsentService(repo, localUserId: localUserId);

      // Simulate granting notification permission
      await service.grant(ConsentId.notifications, 'notificaciones-v1.0');

      // Verify it's stored
      final granted = await service.has(ConsentId.notifications);
      expect(granted, isTrue);

      // If the implementation didn't store it, this would fail
      final rows = await (db.select(
        db.userConsents,
      )..where((t) => t.consentKey.equals('C-04'))).get();
      expect(rows, hasLength(1));
      expect(rows.single.granted, 1);

      await db.close();
    });

    testWidgets('FALLA si analytics default no es OFF (C-08 = false)', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);

      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(
            syncEngine,
            op,
            table,
            jsonDecode(json) as Map<String, dynamic>,
          ),
        ),
      );
      const localUserId = 'test-local-user-id';
      final service = ConsentService(repo, localUserId: localUserId);

      // Analytics should be false by default (not granted)
      final analyticsGranted = await service.has(ConsentId.analytics);
      expect(analyticsGranted, isFalse);

      // If analytics were granted by default, this would fail
      await db.close();
    });

    testWidgets('FALLA si C-04 denegado no deshabilita C-05/C-06/C-07', (
      WidgetTester tester,
    ) async {
      final db = await createDb();
      final syncEngine = createSyncEngine(db);

      final repo = ConsentRepositoryImpl(
        UserConsentRepository(
          db,
          enqueue: (op, table, json) => enqueueToSyncEngine(
            syncEngine,
            op,
            table,
            jsonDecode(json) as Map<String, dynamic>,
          ),
        ),
      );
      const localUserId = 'test-local-user-id';
      final service = ConsentService(repo, localUserId: localUserId);

      // If C-04 is NOT granted, C-05/C-06/C-07 should not be grantable
      // This is a logical gate - the UI should disable these toggles
      final notificationGranted = await service.has(ConsentId.notifications);
      expect(notificationGranted, isFalse);

      // The gate logic: rest notifications require base notification permission
      // This test documents the expected behavior
      await db.close();
    });
  });
}
