// Copyright 2026 HevyWork. All rights reserved.
// Test setup for performance tests - initializes repositories and providers.

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/template_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/main.dart' as app_main;

/// Creates a test database with sample data for performance testing.
Future<AppDatabase> createTestDatabase() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  final file = File(
    '${Directory.systemTemp.path}/hevywork_perf_${DateTime.now().microsecondsSinceEpoch}.sqlite',
  );

  final db = AppDatabase(NativeDatabase(file));

  // Create a test profile
  await db.into(db.localProfiles).insert(
    LocalProfilesCompanion(
      localUserId: const Value('perf-test-user-id'),
      name: const Value('Perf Test User'),
      weightKg: const Value(75.0),
      heightCm: const Value(180),
      gender: const Value('male'),
      birthDate: Value(DateTime.now().subtract(const Duration(days: 365 * 25))),
      createdAt: Value(DateTime.now()),
      updatedAt: Value(DateTime.now()),
    ),
  );

  // Note: The catalog is loaded from assets, not from the database.
  // The catalogRepository reads from the asset metadata.

  return db;
}

/// Creates a test SyncEngine.
SyncEngine createTestSyncEngine(AppDatabase db) {
  return SyncEngine(
    db,
    null, // No Supabase client for local testing
    userIdProvider: () => 'perf-test-user-id',
    pullTables: [],
  );
}

/// Creates test repositories and initializes global variables.
Future<void> initializeTestRepositories(AppDatabase db, SyncEngine engine) async {
  app_main.localDb = db;
  app_main.syncEngine = engine;
  app_main.catalogRepository = CatalogRepository(db);
  app_main.customExerciseRepository = CustomExerciseRepository(db);
  app_main.workoutRepository = WorkoutRepository(db);
  app_main.routineRepository = RoutineRepository(db);
  app_main.goalRepository = GoalRepository(db);
  app_main.bodyMetricRepository = BodyMetricRepository(db);
  app_main.fatigueRepository = FatigueRepository(db);
  app_main.profileRepository = ProfileRepository(db);
  app_main.photoRepository = PhotoRepository(db);
  app_main.templateRepository = TemplateRepository(db);
  app_main.gifCache = app_main.GifCache();
  app_main.catalogReady = app_main.catalogRepository.loadCatalogFromAssets();
  await app_main.catalogReady;
}

/// Creates a ProviderScope with all necessary providers overridden for testing.
Widget buildPerformanceTestApp({
  required Widget child,
  required AppDatabase db,
  required SyncEngine engine,
}) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      syncEngineProvider.overrideWithValue(engine),
      profileRepositoryProvider.overrideWithValue(ProfileRepository(db)),
    ],
    child: MaterialApp(
      theme: app_main.buildAppTheme(),
      home: child,
    ),
  );
}

/// Creates a test NotificationService for testing.
NotificationService createTestNotificationService() {
  return NotificationService(
    applySettings: ({required bool restEnabled, required bool soundEnabled, required bool vibrationEnabled}) async {},
    openSystemSettings: () async {},
  );
}