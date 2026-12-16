// Copyright 2026 HevyWork. All rights reserved.
// Test setup for performance tests - initializes repositories and providers.

import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/body_metric_repository.dart';
import 'package:hevywork/data/repositories/catalog_repository.dart';
import 'package:hevywork/data/repositories/consent_repository_impl.dart';
import 'package:hevywork/data/repositories/custom_exercise_repository.dart';
import 'package:hevywork/data/repositories/fatigue_repository.dart';
import 'package:hevywork/data/repositories/goal_repository.dart';
import 'package:hevywork/data/repositories/photo_repository.dart';
import 'package:hevywork/data/repositories/profile_repository.dart';
import 'package:hevywork/data/repositories/routine_repository.dart';
import 'package:hevywork/data/repositories/template_repository.dart';
import 'package:hevywork/data/repositories/user_consent_repository.dart';
import 'package:hevywork/data/repositories/workout_repository.dart';
import 'package:hevywork/data/sync/sync_engine.dart';
import 'package:hevywork/domain/exercise_filter.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/providers/core_providers.dart';
import 'package:hevywork/domain/providers/fatigue_providers.dart';
import 'package:hevywork/domain/providers/live_workout_providers.dart'
    as live_workout_providers;
import 'package:hevywork/domain/providers/catalog_providers.dart';
import 'package:hevywork/domain/providers/routine_providers.dart';
import 'package:hevywork/domain/providers/template_providers.dart';
import 'package:hevywork/app/theme/app_theme.dart';
import 'package:hevywork/domain/services/consent_service.dart';
import 'package:hevywork/domain/services/notification_service.dart';
import 'package:hevywork/main.dart' as app_main;

/// Creates a test database with sample data for performance testing.
Future<AppDatabase> createTestDatabase() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  final file = File(
    '${Directory.systemTemp.path}/hevywork_perf_${DateTime.now().microsecondsSinceEpoch}.sqlite',
  );

  final db = AppDatabase(NativeDatabase(file));

  // Create a test profile (LocalProfiles table)
  await db
      .into(db.localProfiles)
      .insert(
        LocalProfilesCompanion.insert(
          localUserId: 'perf-test-user-id',
          displayName: Value('Perf Test User'),
          unitSystem: Value('metric'),
          sex: Value('male'),
          heightCm: Value(180.0),
        ),
      );

  // Note: The catalog is loaded from assets via CatalogRepository.initializeCatalogIfEmpty()
  // which is called when the repository is created.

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

/// Test repositories container for pre-loading and reusing in tests.
class TestRepositories {
  final CatalogRepository catalogRepository;
  final CustomExerciseRepository customExerciseRepository;
  final WorkoutRepository workoutRepository;
  final RoutineRepository routineRepository;
  final GoalRepository goalRepository;
  final BodyMetricRepository bodyMetricRepository;
  final FatigueRepository fatigueRepository;
  final ProfileRepository profileRepository;
  final PhotoRepository photoRepository;
  final TemplateRepository templateRepository;

  TestRepositories({
    required this.catalogRepository,
    required this.customExerciseRepository,
    required this.workoutRepository,
    required this.routineRepository,
    required this.goalRepository,
    required this.bodyMetricRepository,
    required this.fatigueRepository,
    required this.profileRepository,
    required this.photoRepository,
    required this.templateRepository,
  });

  /// Creates all test repositories for the given database.
  static Future<TestRepositories> create(AppDatabase db) async {
    final workoutRepository = WorkoutRepository(db);
    return TestRepositories(
      catalogRepository: CatalogRepository(db),
      customExerciseRepository: CustomExerciseRepository(db),
      workoutRepository: workoutRepository,
      routineRepository: RoutineRepository(db, workoutRepository),
      goalRepository: GoalRepository(db),
      bodyMetricRepository: BodyMetricRepository(db),
      fatigueRepository: FatigueRepository(db),
      profileRepository: ProfileRepository(db),
      photoRepository: PhotoRepository(db),
      templateRepository: TemplateRepository(db, RoutineRepository(db, workoutRepository)),
    );
  }

  /// Pre-loads all data needed for performance tests to avoid async loading during measurement.
  Future<void> preloadAllData() async {
    // Initialize catalog from assets
    await catalogRepository.initializeCatalogIfEmpty();
    // Pre-load all exercises
    await catalogRepository.getAllExercises();
    // Pre-warm the catalog search provider
    await catalogRepository.searchPage(
      query: '',
      filter: const ExerciseFilter(),
      offset: 0,
      pageSize: 50,
    );
    // Pre-load routines data
    await routineRepository.watchRoutines().first;
    // Pre-load workouts
    await workoutRepository.watchFinishedWorkouts().first;
    // Pre-load body metrics
    await bodyMetricRepository.watchRecords().first;
    // Pre-load goals
    await goalRepository.watchGoals().first;
    // Pre-load fatigue data
    await fatigueRepository.watchFatigue().first;
  }
}

/// Creates test repositories and initializes global variables.
Future<void> initializeTestRepositories(
  AppDatabase db,
  SyncEngine engine,
) async {
  app_main.localDb = db;
  app_main.syncEngine = engine;
  final repos = await TestRepositories.create(db);
  app_main.catalogRepository = repos.catalogRepository;
  app_main.customExerciseRepository = repos.customExerciseRepository;
  app_main.workoutRepository = repos.workoutRepository;
  app_main.routineRepository = repos.routineRepository;
  app_main.goalRepository = repos.goalRepository;
  app_main.bodyMetricRepository = repos.bodyMetricRepository;
  app_main.fatigueRepository = repos.fatigueRepository;
  app_main.profileRepository = repos.profileRepository;
  app_main.photoRepository = repos.photoRepository;
  app_main.templateRepository = repos.templateRepository;
  // GifCache is initialized in main.dart with Supabase; skip for local testing
}

/// Creates a ProviderScope with all necessary providers overridden for testing.
Widget buildPerformanceTestApp({
  required Widget child,
  required AppDatabase db,
  required SyncEngine engine,
  required TestRepositories repositories,
}) {
  final repos = repositories;
  final consentRepo = ConsentRepositoryImpl(
    UserConsentRepository(db, enqueue: (op, table, json) async {}),
  );
  final testConsentService = ConsentService(
    consentRepo,
    localUserId: 'perf-test-user-id',
  );

  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      syncEngineProvider.overrideWithValue(engine),
      profileRepositoryProvider.overrideWithValue(repos.profileRepository),
      consentServiceProvider.overrideWithValue(testConsentService),
      // Override both fatigueRepositoryProvider definitions (fatigue_providers and live_workout_providers)
      fatigueRepositoryProvider.overrideWithValue(repos.fatigueRepository),
      live_workout_providers.fatigueRepositoryProvider.overrideWithValue(repos.fatigueRepository),
      // Override repositories directly to avoid lazy provider loading during tests
      catalogRepositoryProvider.overrideWithValue(repos.catalogRepository),
      routineRepositoryProvider.overrideWithValue(repos.routineRepository),
      workoutRepositoryProvider.overrideWithValue(repos.workoutRepository),
      bodyMetricRepositoryProvider.overrideWithValue(repos.bodyMetricRepository),
      goalRepositoryProvider.overrideWithValue(repos.goalRepository),
      photoRepositoryProvider.overrideWithValue(repos.photoRepository),
      customExerciseRepositoryProvider.overrideWithValue(repos.customExerciseRepository),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
}

/// Creates a test NotificationService for testing.
NotificationService createTestNotificationService() {
  return NotificationService(
    applySettings: ({
      required bool restEnabled,
      required bool soundEnabled,
      required bool vibrationEnabled,
    }) async {},
    openSystemSettings: () async {},
  );
}
