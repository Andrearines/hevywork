import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/theme/app_theme.dart';
import 'app_config.dart';
import 'data/local/database.dart';
import 'data/repositories/body_metric_repository.dart';
import 'data/repositories/catalog_repository.dart';
import 'data/repositories/custom_exercise_repository.dart';
import 'data/repositories/fatigue_repository.dart';
import 'data/repositories/gif_cache.dart';
import 'data/repositories/goal_repository.dart';
import 'data/repositories/photo_repository.dart';
import 'data/repositories/profile_repository.dart';
import 'data/repositories/routine_repository.dart';
import 'data/repositories/template_repository.dart';
import 'data/repositories/workout_repository.dart';
import 'data/sync/media_service.dart'
    show MediaGateway, MediaNotFoundException, CustomExerciseMediaService;
import 'data/sync/sync_engine.dart';
import 'data/sync/sync_hydration.dart';
import 'data/sync/sync_records.dart';
import 'data/sync/supabase_gateways.dart';
import 'domain/media.dart';
import 'domain/providers/consent_providers.dart';
import 'domain/providers/core_providers.dart';
import 'domain/providers/fatigue_providers.dart';
import 'domain/providers/onboarding_providers.dart';
import 'domain/providers/catalog_providers.dart';
import 'domain/providers/routine_providers.dart';
import 'domain/providers/template_providers.dart';
import 'domain/services/auth_service.dart';
import 'domain/services/consent_service.dart';
import 'core/logging/provider_logger.dart';
import 'ui/layout/screen_breakpoints.dart';
import 'ui/unit_system_scope.dart';
import 'ui/views/catalog_view.dart';
import 'ui/views/live_workout_view.dart';
import 'ui/views/onboarding/onboarding_flow_view.dart';
import 'ui/views/profile_view.dart';
import 'ui/views/progress_view.dart';
import 'ui/views/routines_view.dart';
import 'ui/views/train_view.dart';
import 'ui/widgets/hevy_adaptive_nav.dart';
import 'ui/widgets/hevy_app_bar.dart';
import 'ui/widgets/hevy_bottom_nav.dart';

// Credenciales por --dart-define (constitución §10):
// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...

late final AppDatabase localDb;
late final SyncEngine syncEngine;
late final CatalogRepository catalogRepository;
late final CustomExerciseRepository customExerciseRepository;
late WorkoutRepository workoutRepository;
late final RoutineRepository routineRepository;
late final GoalRepository goalRepository;
late final BodyMetricRepository bodyMetricRepository;
late final FatigueRepository fatigueRepository;
late final ProfileRepository profileRepository;
late final PhotoRepository photoRepository;
late final TemplateRepository templateRepository;
late final GifCache gifCache;
AuthService? authService;

Future<void>? catalogReady;

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // La cuenta es opcional: sin credenciales la app funciona en local (RF-16).
  final hasSupabase =
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
  if (hasSupabase) {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
    );
  }

  localDb = AppDatabase();
  fatigueRepository = FatigueRepository(localDb);
  final supabase = hasSupabase ? Supabase.instance.client : null;

  // El servicio de media se comparte entre la fase de subida del ciclo y la
  // descarga bajo demanda tras hidratar metadata. Sin Supabase, el gateway
  // nunca se usa (no hay mediaRunner ni pull).
  final mediaService = CustomExerciseMediaService(
    db: localDb,
    gateway: supabase == null
        ? _UnavailableMediaGateway()
        : SupabaseMediaGateway(supabase),
    authUserIdProvider: () => supabase?.auth.currentSession?.user.id ?? '',
    enqueueMetadata: (table, payload) =>
        syncEngine.enqueueLocalMutation('upsert', table, payload),
  );
  final hydration = DefaultHydrationSink(
    db: localDb,
    imageHydrator: (exerciseId, remotePath, mimeType) =>
        mediaService.hydrateImage(
          exerciseId: exerciseId,
          remotePath: remotePath,
          mimeType: mimeType,
        ),
    photoHydrator: (photoId, remotePath) =>
        photoRepository.hydrateRemotePhoto(id: photoId, remotePath: remotePath),
    onChanged: () async {
      catalogRepository.invalidateFilterOptions();
      await fatigueRepository.recalculate();
      await goalRepository.recalculate();
    },
  );
  syncEngine = SyncEngine(
    localDb,
    supabase,
    // Spec 007 (RF-6/H2): tras cada sync completado se recalcula la fatiga.2
    onSyncCompleted: fatigueRepository.recalculate,
    // Reservado a `processQueue` (spec 009). En el ciclo completo las fotos
    // se procesan en la fase de media, antes de fijar la fecha de éxito.
    onCycleCompleted: () => photoRepository.uploadPending(),
    pageFetcher: supabase == null ? null : supabasePageFetcher(supabase),
    hydrationSink: hydration.call,
    absenceReconciler: hydration.reconcileAbsences,
    claimInvoker: supabase == null ? null : supabaseClaimInvoker(supabase),
    pullTables: syncEntityOrder,
    mediaRunner: supabase == null ? null : () => mediaService.processPending(),
    photoRunner: () => photoRepository.uploadPending(),
  );
  catalogRepository = CatalogRepository(
    localDb,
    outbox: syncEngine.enqueueLocalMutation,
    onCommitted: syncEngine.kickAfterCommit,
  );
  customExerciseRepository = CustomExerciseRepository(
    localDb,
    onChanged: catalogRepository.invalidateFilterOptions,
    outbox: syncEngine.enqueueLocalMutation,
    onCommitted: syncEngine.kickAfterCommit,
  );
  workoutRepository = WorkoutRepository(
    localDb,
    enqueue: syncEngine.enqueueMutation,
    timerOutbox: syncEngine.enqueueLocalMutation,
    onCommitted: syncEngine.kickAfterCommit,
  );
  routineRepository = RoutineRepository(
    localDb,
    workoutRepository,
    enqueue: syncEngine.enqueueMutation,
  );
  templateRepository = TemplateRepository(
    localDb,
    routineRepository,
    supabase: hasSupabase ? Supabase.instance.client : null,
  );
  goalRepository = GoalRepository(localDb, enqueue: syncEngine.enqueueMutation);
  bodyMetricRepository = BodyMetricRepository(
    localDb,
    enqueue: syncEngine.enqueueMutation,
  );
  profileRepository = ProfileRepository(
    localDb,
    enqueue: syncEngine.enqueueMutation,
  );
  photoRepository = PhotoRepository(
    localDb,
    supabase: hasSupabase ? Supabase.instance.client : null,
    enqueue: syncEngine.enqueueMutation,
    // RF-7: subida en segundo plano al bucket privado `progress-photos`.
    uploader: (storagePath, bytes) async {
      await Supabase.instance.client.storage
          .from('progress-photos')
          .uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
    },
  );
  // RF-3 de la 001: caché con nombre de los GIFs del catálogo en la ficha.
  gifCache = GifCache(
    download: hasSupabase
        ? (gifPath) => Supabase.instance.client.storage
              .from(mediaBucket)
              .download(gifPath)
        : null,
  );
  if (hasSupabase) {
    authService = AuthService(Supabase.instance.client, localDb);
  }

  catalogReady = catalogRepository.initializeCatalogIfEmpty().catchError((
    Object error,
  ) {
    debugPrint('El catálogo no pudo inicializarse: $error');
  });

  syncEngine.notices.listen((message) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text(message)),
    );
  });

  final providerLogger = ProviderLogger();

  runApp(
    ProviderScope(
      observers: kDebugMode ? [providerLogger] : [],
      overrides: [
        fatigueRepositoryProvider.overrideWithValue(fatigueRepository),
        catalogRepositoryProvider.overrideWithValue(catalogRepository),
        customExerciseRepositoryProvider.overrideWithValue(
          customExerciseRepository,
        ),
        routineRepositoryProvider.overrideWithValue(routineRepository),
        workoutRepositoryProvider.overrideWithValue(workoutRepository),
        templateRepositoryProvider.overrideWithValue(templateRepository),
        goalRepositoryProvider.overrideWithValue(goalRepository),
        bodyMetricRepositoryProvider.overrideWithValue(bodyMetricRepository),
        photoRepositoryProvider.overrideWithValue(photoRepository),
        profileRepositoryProvider.overrideWithValue(profileRepository),
        appDatabaseProvider.overrideWithValue(localDb),
        syncEngineProvider.overrideWithValue(syncEngine),
        startupMetricsProvider.overrideWith((ref) {
          final metrics = StartupMetrics();
          // Mark critical providers as initializing
          metrics.markProviderInit('appDatabaseProvider');
          metrics.markProviderInit('syncEngineProvider');
          metrics.markProviderInit('profileRepositoryProvider');
          metrics.markProviderInit('localUserIdProvider');
          metrics.markProviderInit('currentLocalUserIdProvider');
          return metrics;
        }),
      ],
      child: const HevyWorkApp(),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    syncEngine.start();
  });
}

class _UnavailableMediaGateway implements MediaGateway {
  const _UnavailableMediaGateway();

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async =>
      throw StateError('Supabase no está configurado');

  @override
  Future<Uint8List?> download(String path) async =>
      throw const MediaNotFoundException();

  @override
  Future<void> remove(String path) async =>
      throw StateError('Supabase no está configurado');
}

class HevyWorkApp extends ConsumerStatefulWidget {
  const HevyWorkApp({super.key});

  @override
  ConsumerState<HevyWorkApp> createState() => _HevyWorkAppState();
}

class AppMediaQuery extends StatelessWidget {
  final Widget child;

  const AppMediaQuery({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: mediaQuery.copyWith(
        disableAnimations: mediaQuery.disableAnimations,
        textScaler: mediaQuery.textScaler.clamp(
          minScaleFactor: 1.0,
          maxScaleFactor: 1.3,
        ),
      ),
      child: child,
    );
  }
}

class _HevyWorkAppState extends ConsumerState<HevyWorkApp>
    with WidgetsBindingObserver {
  String _unitSystem = 'metric';
  StreamSubscription<LocalProfile>? _profileSub;
  bool _firstFrameReported = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _profileSub = profileRepository.watchProfile().listen((profile) {
      if (_unitSystem == profile.unitSystem) return;
      setState(() => _unitSystem = profile.unitSystem);
    });
    // Track first frame rasterized
    WidgetsBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!_firstFrameReported && timings.isNotEmpty) {
      _firstFrameReported = true;
      final metrics = ref.read(startupMetricsProvider);
      metrics.markFirstFrame();
      // Mark critical providers as ready (they're overridden at startup)
      metrics.markProviderReady('appDatabaseProvider');
      metrics.markProviderReady('syncEngineProvider');
      metrics.markProviderReady('profileRepositoryProvider');
      metrics.markProviderReady('localUserIdProvider');
      metrics.markProviderReady('currentLocalUserIdProvider');
    }
  }

  @override
  void dispose() {
    syncEngine.stop();
    WidgetsBinding.instance.removeObserver(this);
    _profileSub?.cancel();
    super.dispose();
  }

  /// Al reanudar la app se relanza el ciclo sin depender de Live ni de un
  /// timer; el guard `_isSyncing` evita ciclos solapados.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncEngine.kickAfterCommit();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Mark interactive on first build completion
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final metrics = ref.read(startupMetricsProvider);
      metrics.markInteractive();
      metrics.printSummary();
    });

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'HevyWork',
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: buildAppTheme(),
      builder: (context, child) => AppMediaQuery(
        child: UnitSystemScope(
          unitSystem: _unitSystem,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const OnboardingGate(),
    );
  }
}

class OnboardingGate extends ConsumerStatefulWidget {
  const OnboardingGate({super.key, this.mainBuilder = _defaultMain});

  final WidgetBuilder mainBuilder;

  static Widget _defaultMain(BuildContext context) => const MainNavigator();

  @override
  ConsumerState<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends ConsumerState<OnboardingGate> {
  String? _consentsLocalUserId;
  Future<bool>? _consentsFuture;

  @override
  Widget build(BuildContext context) {
    final localUserIdAsync = ref.watch(localUserIdProvider);
    if (!localUserIdAsync.hasValue) {
      return const _LoadingScreen();
    }
    final localUserId = localUserIdAsync.value!;
    final onboardingComplete = ref.watch(onboardingCompleteProvider);
    final consentService = ref.watch(consentServiceProvider);
    if (_consentsFuture == null || _consentsLocalUserId != localUserId) {
      _consentsLocalUserId = localUserId;
      _consentsFuture = _checkRequiredConsents(consentService);
    }

    return FutureBuilder<bool>(
      future: _consentsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScreen();
        }

        final requiredConsentsGranted = snapshot.data ?? false;
        final showOnboarding = !onboardingComplete && !requiredConsentsGranted;

        if (showOnboarding) {
          return const OnboardingFlowView();
        }

        return widget.mainBuilder(context);
      },
    );
  }

  Future<bool> _checkRequiredConsents(ConsentService service) async {
    final terms = await service.has(ConsentId.terms);
    final privacy = await service.has(ConsentId.privacy);
    return terms && privacy;
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Center(
        child: CircularProgressIndicator(color: colorScheme.primary),
      ),
    );
  }
}

class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});

  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  static const List<({String title, Widget body})> destinations = [
    (title: 'Entrenar', body: TrainView()),
    (title: 'Rutinas', body: RoutinesView()),
    (title: 'Progreso', body: ProgressView()),
    (title: 'Perfil', body: ProfileView()),
  ];

  int _currentIndex = 0;
  final Set<int> _visited = {0};

  /// Hueco entre el final del contenido scrolleable y el borde superior de
  /// la pill flotante, para que la última fila no quede justo pegada.
  static const double bottomGap = 12;

  @override
  void initState() {
    super.initState();
    _maybeRestoreSession();
  }

  /// RF-10/RF-11 de la 002: al arrancar, si hay una sesión activa marcada se
  /// reabre sola; si tiene más de 7 días se pregunta reanudar o abandonar
  /// (abandonar = RF-19 de la 001). El resto del descanso vive en la sesión,
  /// así que se restaura con ella.
  Future<void> _maybeRestoreSession() async {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await syncEngine.runCycle();
      final workout = await workoutRepository.restoreLastActiveWorkout();
      if (workout == null || !mounted) return;

      final age = DateTime.now().difference(workout.startedAt);
      if (age.inDays > 7) {
        await _askReanudarOAbandonar(workout);
      } else {
        _openSession(workout.id);
      }
    });
  }

  void _openSession(String workoutId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveWorkoutView(workoutId: workoutId),
      ),
    );
  }

  Future<void> _askReanudarOAbandonar(Workout workout) async {
    final resume = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sesión sin terminar'),
        content: Text(
          'Tienes una sesión sin terminar del '
          '${_formatDate(workout.startedAt)}. ¿La reanudas o la abandonas?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abandonar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reanudar'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (resume == true) {
      _openSession(workout.id);
    } else {
      await workoutRepository.abandonWorkout(workout.id);
    }
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  void _goTo(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      _visited.add(index);
    });
  }

  /// RF-10 de la 008: el catálogo pasa de tab a pantalla propia, accesible
  /// desde el icono de búsqueda del header de Entrenar.
  void _openCatalog() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          extendBodyBehindAppBar: true,
          appBar: hevySecondaryAppBar(context, title: 'Ejercicios'),
          body: Padding(
            padding: hevyAppBarTopPadding(context),
            child: CatalogView(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final topInset = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final sizeClass = windowSizeClassOf(width);

    final pages = IndexedStack(
      index: _currentIndex,
      children: [
        for (var i = 0; i < destinations.length; i++)
          if (_visited.contains(i))
            TickerMode(
              enabled: i == _currentIndex,
              child: destinations[i].body,
            )
          else
            const SizedBox.shrink(),
      ],
    );

    if (sizeClass == WindowSizeClass.compact) {
      final scrollReserve = EdgeInsets.only(
        top: hevyAppBarHeight(context),
        bottom:
            bottomInset +
            HevyBottomNav.bottomOffset +
            HevyBottomNav.height +
            bottomGap,
      );
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: hevyAppBar(
          context,
          onProfileTap: () => _goTo(3),
          onCatalogTap: _currentIndex == 0 ? _openCatalog : null,
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: HevyScrollReserve(insets: scrollReserve, child: pages),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: HevyBottomNav(currentIndex: _currentIndex, onTap: _goTo),
            ),
          ],
        ),
      );
    }

    final wideScrollReserve = EdgeInsets.only(
      top: topInset + 16,
      bottom: bottomInset + 24,
    );
    final nav = sizeClass == WindowSizeClass.medium
        ? HevyNavigationRail(
            currentIndex: _currentIndex,
            onTap: _goTo,
            onCatalogTap: _openCatalog,
          )
        : HevySideNavigation(
            currentIndex: _currentIndex,
            onTap: _goTo,
            onCatalogTap: _openCatalog,
          );

    return Scaffold(
      body: Row(
        children: [
          nav,
          Expanded(
            child: HevyScrollReserve(
              insets: wideScrollReserve,
              child: pages,
            ),
          ),
        ],
      ),
    );
  }
}
