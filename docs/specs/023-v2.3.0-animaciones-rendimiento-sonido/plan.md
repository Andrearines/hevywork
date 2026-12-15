# Plan 023 — v2.3.0: Animaciones, Riverpod, Notificaciones, Skeletons

## Arquitectura general

La app sigue **Clean Architecture** por capas (domain / data / ui) con **Riverpod** como DI + state management. Esta spec es **transversal** (no añade pantalla nueva) y toca:

| Capa | Cambios principales |
|------|---------------------|
| **Domain** | `RestNotifier` (ya existe, spec 016), `NotificationService` (nuevo), `ConsentService` (nuevo), `StartupMetrics` (nuevo), `Skeleton` models (nuevo) |
| **Data** | Providers Riverpod reorganizados (eager/lazy, cacheTime), `ConsentRepository` (drift + Supabase sync), `NotificationRepository` (canal config) |
| **UI** | `SkeletonLoader` + 6 variantes (nuevo directorio), `NotificationsSettingsView`, `PrivacySettingsView` (extend), `OnboardingConsentViews`, animaciones optimizadas en vistas existentes |

**Patrón de datos**: Offline-first (Drift SQLite local) → Supabase Postgres (fuente verdad) → Sync queue (outbox pattern). Los consentimientos siguen el mismo flujo (tabla `user_consents` local + remota).

## Modelo de datos (consentimientos)

### Drift (local) — `lib/data/local/tables/user_consents.dart`

```dart
@Table(name: 'user_consents')
class UserConsents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get consentId => text().withLength(min: 1, max: 10)(); // 'C-01'..'C-10'
  IntColumn get granted => integer().withDefault(Constant(0))(); // 0/1
  IntColumn get grantedAt => integer().nullable()(); // unix ms
  IntColumn get revokedAt => integer().nullable()();
  TextColumn get version => text().withLength(min: 1, max: 50)(); // 'privacidad-v1.0'
  TextColumn get localUserId => text()(); // FK local_user_id
  IntColumn get synced => integer().withDefault(Constant(0))(); // 0/1
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  
  @override
  Set<Column> get primaryKey => {id};
}
```

### Supabase (remoto) — Migración `20261208000000_user_consents.sql`

```sql
CREATE TABLE IF NOT EXISTS user_consents (
  id BIGSERIAL PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  consent_id TEXT NOT NULL CHECK (consent_id IN ('C-01','C-02','C-03','C-04','C-05','C-06','C-07','C-08','C-09','C-10')),
  granted BOOLEAN NOT NULL DEFAULT FALSE,
  granted_at TIMESTAMPTZ,
  revoked_at TIMESTAMPTZ,
  version TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, consent_id)
);

ALTER TABLE user_consents ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users manage own consents" ON user_consents
  FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Trigger updated_at
CREATE TRIGGER set_updated_at
  BEFORE UPDATE ON user_consents
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
```

> **Nota**: Una migración por tarea (AGENTS.md). Esta se hará en T-LEGAL-01.

## Providers Riverpod — Clasificación y configuración

### Providers CRÍTICOS (eager, init < 500ms total)

| Provider | Tipo | Origen | `cacheTime` | `staleTime` | Justificación |
|----------|------|--------|-------------|-------------|---------------|
| `authStateProvider` | `StreamProvider<User?>` | Supabase Auth | — | — | Auth gate, userId |
| `currentUserIdProvider` | `Provider<String?>` | `authState` | — | — | Clave para todos los queries |
| `localDatabaseProvider` | `Provider<AppDatabase>` | Drift | — | — | Acceso BD local |
| `themeProvider` | `NotifierProvider<ThemeMode>` | SharedPreferences | — | — | UI inmediata |
| `settingsProvider` | `FutureProvider<AppSettings>` | Drift (user_prefs) | 30min | 10min | Unidades, notifs, preferencias |
| `startupMetricsProvider` | `Provider<StartupMetrics>` | Domain | — | — | Métricas arranque |

### Providers NO CRÍTICOS (lazy, `autoDispose`)

| Provider | Tipo | Origen | `cacheTime` | `staleTime` | Trigger activación |
|----------|------|--------|-------------|-------------|-------------------|
| `exerciseCatalogProvider` | `FutureProvider<List<Exercise>>` | Drift (asset) | 10min | 5min | Catálogo view, ficha, live |
| `customExercisesProvider` | `FutureProvider<List<CustomExercise>>` | Drift | 5min | 2min | Catálogo, editor rutinas |
| `fatigueHistoryProvider` | `FutureProvider<FatiguePanel>` | Drift + calc | 5min | 2min | Progreso, live fatigue |
| `workoutHistoryProvider` | `StreamProvider<List<Workout>>` | Drift | 2min | 1min | Progreso, rutinas, ficha |
| `syncStatusProvider` | `StreamProvider<SyncStatus>` | SyncEngine | 30s | 10s | Header, ajustes |
| `analyticsProvider` | `Provider<AnalyticsService>` | Domain | — | — | Solo si C-08 granted |
| `routineTemplatesProvider` | `FutureProvider<List<RoutineTemplate>>` | Supabase | 10min | 5min | Editor, comunidad |

### Optimizaciones de rebuild

- **Regla**: `ref.watch(provider)` → solo en widgets que necesitan **todo** el estado.
- **`ref.select((p) => p.value.field)`** → para extraer un campo (evita rebuild si otros campos cambian).
- **`ref.listen(provider, (prev, next) => ...)`** → para side-effects (navigation, snackbar, logging) sin rebuild.
- **`ProviderScope(observers: [ProviderLogger()])`** en debug (main.dart) → log de creaciones/disposals.

## Métricas de arranque (StartupMetrics)

```dart
class StartupMetrics {
  final Stopwatch total = Stopwatch()..start();
  final Map<String, Stopwatch> providerInit = {};
  int? firstFrameMs;
  int? timeToInteractiveMs;
  
  void markProviderInit(String name) => providerInit[name] = Stopwatch()..start();
  void markProviderReady(String name) => providerInit[name]?.stop();
  void markFirstFrame() => firstFrameMs ??= total.elapsedMilliseconds;
  void markInteractive() => timeToInteractiveMs ??= total.elapsedMilliseconds;
  
  Map<String, dynamic> toJson() => {
    'totalMs': total.elapsedMilliseconds,
    'firstFrameMs': firstFrameMs,
    'timeToInteractiveMs': timeToInteractiveMs,
    'providerInitMs': providerInit.map((k, v) => MapEntry(k, v.elapsedMilliseconds)),
  };
}
```

Expuesto en `debugPrint` (modo debug) y opcional en analytics (C-08).

## Animaciones — Estrategia técnica

| Área | Problema actual | Solución |
|------|-----------------|----------|
| **Catálogo (ListView/GridView)** | Rebuilds en scroll, `cacheExtent` bajo | `ListView.builder(cacheExtent: 500)`, `RepaintBoundary` en item, `AutomaticKeepAlive` solo en visibles |
| **Mapa muscular (CustomPainter)** | Repaint completo en cada frame fatiga | **Path cache**: precalcular paths músculos (frente/espalda) en `MusclePathCache` (Lazy, `autoDispose`). `RepaintBoundary` en `MuscleMap`. `shouldRepaint` → solo si `fatigueData` cambió. |
| **Fatiga pills (LiveWorkout)** | Rebuild padre al cambiar color/escala | `AnimatedContainer` + `AnimatedScale` **local** en `_RestPill` (stateless con `AnimationController` interno). `ValueKey(restId)` para reuso. |
| **Transiciones navegación** | `MaterialPageRoute` sin Hero | `Hero(tag: 'exercise-$exerciseId', child: ExerciseThumb...)` en miniatura → ficha. `PageTransitionsTheme` custom (200ms, `Curves.easeInOutCubic`). |
| **Toggles (Frente/Espalda, métricas ficha)** | `setState` + rebuild completo | `AnimatedSwitcher` / `AnimatedCrossFade` (200ms) con `switchInCurve`/`switchOutCurve`. |
| **Listas (rutinas, historial, series)** | Sin stagger, jump al insertar | `AnimatedList` / `SliverAnimatedList` + `AnimatedSwitcher` en items. `staggered` delay 50ms/item. |
| **Reduced Motion** | No respetado global | `MediaQuery.disableAnimations` / `prefersReducedMotion` → `AnimationController` duration = 0, `AnimatedSwitcher` duration = 0, shimmer disabled. |

## Skeleton Loaders — Arquitectura de componentes

### Directorio: `lib/ui/widgets/skeleton/`

```
skeleton/
├── skeleton_loader.dart          # Base: shimmer, reduced motion, geometría
├── skeleton_list.dart            # Lista vertical (catálogo, rutinas, historial)
├── skeleton_grid.dart            # Grid 2 col (catálogo ejercicios)
├── skeleton_card.dart            # Tarjeta ficha (KPIs, biomecánica, activación)
├── skeleton_chart.dart           # Área gráfica (progreso, volume chart)
├── skeleton_map.dart             # Silhueta mapa + pills fatiga
├── skeleton_table.dart           # Tabla fatiga live/progreso, series live
├── skeleton_live_workout.dart    # Compuesto: card + sets + fatiga + mapa mini
└── skeleton_theme.dart           # Colores, durations, border radius tokens
```

### `SkeletonLoader` (base)

```dart
class SkeletonLoader extends StatefulWidget {
  final Widget child; // Geometría final (usada para medir) — opcional, para layout 1:1
  final double? height;
  final double? width;
  final BorderRadius? borderRadius;
  final Duration shimmerDuration; // default 1500ms
  final bool enabled; // true = loading, false = muestra child o vacío
  
  const SkeletonLoader({
    super.key,
    this.child,
    this.height,
    this.width,
    this.borderRadius,
    this.shimmerDuration = const Duration(milliseconds: 1500),
    required this.enabled,
  });
}
```

**Shimmer**: `ShaderMask` + `LinearGradient` (colors: `surface-low` → `surface` → `surface-low`) animado con `AnimationController` (repeat, reverse). `prefersReducedMotion` → `enabled ? ColoredBox(color: surfaceLow) : child`.

**Transición**: En pantalla, `AsyncValue.when(loading: () => SkeletonLoader(...), data: (d) => RealContent(d), error: ...)` envuelto en `AnimatedCrossFade` (200ms).

## Notificaciones — Integración spec 016 + consentimientos

### Archivos existentes (spec 016)
- `lib/domain/services/rest_notifier.dart` → `alertNow()`, `scheduleRest()`, `cancelRest()`, canal `rest_timer_v2`.
- `lib/ui/views/live_workout_view.dart` → `_restPill`, `didChangeAppLifecycleState`.

### Archivos nuevos (spec 023)
- `lib/domain/services/notification_service.dart` — Configuración canal, permisos, toggles C-05/C-06/C-07.
- `lib/domain/services/consent_service.dart` — `ConsentService` (Riverpod provider), gates, sync.
- `lib/ui/views/settings/notifications_settings_view.dart` — UI toggles.
- `lib/ui/views/onboarding/consent_views.dart` — Onboarding C-01, C-02, C-04, C-08.

### Flujo consentimiento notificaciones

```mermaid
flowchart TD
    A[Onboarding: C-01 Términos + C-02 Privacidad] --> B{Permiso SO notificaciones?}
    B -- Sí (C-04 granted) --> C[Habilitar toggles C-05/C-06/C-07]
    B -- No --> D[Toggles deshabilitados + enlace Ajustes SO]
    C --> E[Usuario configura: avisos ON/OFF, sonido ON/OFF, vibración ON/OFF]
    E --> F[NotificationService.applySettings()]
    F --> G[Actualiza canal rest_timer_v2 / pending notifications]
    G --> H[ConsentService.grant(C-05/C-06/C-07) + sync Supabase]
```

## Fases de implementación

### Fase 0 — Legal & Consentimientos (bloqueante para notificaciones)

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-LEGAL-01** | Migración Supabase `user_consents` + RLS + drift table + `schemaVersion` | Migración aplicada, drift regenerado, tests SQL |
| **T-LEGAL-02** | `ConsentService` + `ConsentRepository` (local + sync) + providers | Provider `consentServiceProvider`, gates `has(C-xx)` |
| **T-LEGAL-03** | Onboarding: pantallas C-01, C-02 (checkboxes), C-04 (permiso SO), C-08 (analytics OFF default) | Flujo onboarding funcional, persistencia local + sync |
| **T-LEGAL-04** | Ajustes → Privacidad: Datos salud (C-03 retirar), Analytics (C-08), Eliminar cuenta | UI + lógica revocación + sync |
| **T-LEGAL-05** | Ajustes → Notificaciones: toggles C-05, C-06, C-07 + enlace SO | UI + `NotificationService.applySettings()` |

### Fase 1 — Auditoría y métricas base (animaciones + Riverpod)

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-PERF-01** | Script `devtools` / `integration_test` para medir fps actual en 6 áreas (A-1..A-6) | Reporte baseline: p50/p95 fps, frame build times, jank frames |
| **T-PERF-02** | Auditoría Riverpod: listar todos los providers, clasificar eager/lazy, medir init time | Documento `PROVIDER_AUDIT.md` + `StartupMetrics` implementado |
| **T-PERF-03** | Implementar `StartupMetrics` provider + medición cold start (10 runs) | Baseline `timeToInteractive` < 2000ms target |

### Fase 2 — Optimización Riverpod (lazy, cache, select)

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-RIVER-01** | Convertir providers no críticos a `autoDispose` + lazy (`FutureProvider`/`StreamProvider` con `initialValue` null) | Providers catalog, fatigue, sync, templates, analytics → lazy |
| **T-RIVER-02** | Configurar `cacheTime`/`staleTime` por provider (tabla arriba) | Providers con cache apropiado, sin refetch innecesarios |
| **T-RIVER-03** | Reemplazar `ref.watch` innecesarios por `ref.select` / `ref.listen` en vistas A-1..A-6 | Rebuilds reducidos (medir con `ProviderLogger`) |
| **T-RIVER-04** | Añadir `ProviderLogger` en debug + `RiverpodDevTools` | Log de creaciones/disposals, memory leaks detectados |

### Fase 3 — Animaciones 60fps

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-ANIM-01** | Mapa muscular: `MusclePathCache` (path precalculados frente/espalda), `RepaintBoundary`, `shouldRepaint` optimizado | Repaint ≤ 16ms/frame, 0 jank en toggle frente/espalda |
| **T-ANIM-02** | Catálogo: `ListView.builder(cacheExtent: 500)`, `RepaintBoundary` items, `AutomaticKeepAlive` selectivo | Scroll 60fps p95 ≥ 55fps |
| **T-ANIM-03** | Fatiga pills live: `AnimatedContainer` + `AnimatedScale` local, `ValueKey(restId)` | Cambio estado ≤ 16ms, sin rebuild padre |
| **T-ANIM-04** | Navegación miniatura→ficha: `Hero` + `PageTransitionsTheme` custom (200ms) | Transición suave, sin frames caídos |
| **T-ANIM-05** | Toggles (frente/espalda, métricas ficha): `AnimatedSwitcher`/`CrossFade` 200ms | Transición fluida, sin parpadeo |
| **T-ANIM-06** | Listas (rutinas, historial, series): `AnimatedList`/`SliverAnimatedList` + stagger 50ms | Inserción/borrado animado, sin jump |
| **T-ANIM-07** | `prefersReducedMotion`: global `AnimationController` duration = 0, shimmer disabled, transiciones instantáneas | Accesibilidad verificada |

### Fase 4 — Skeleton Loaders

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-SKEL-01** | `SkeletonLoader` base + `SkeletonTheme` (colores, duration, radius) | Componente base testeable, `prefersReducedMotion` |
| **T-SKEL-02** | `SkeletonList` + `SkeletonGrid` → Catálogo (A-1), Rutinas (A-3) | Geometría 1:1 verificada |
| **T-SKEL-03** | `SkeletonCard` → Ficha ejercicio KPIs, biomecánica, activación (A-4) | Geometría 1:1 |
| **T-SKEL-04** | `SkeletonChart` → Progreso gráficas, volume chart (A-2) | Área reservada exacta |
| **T-SKEL-05** | `SkeletonMap` → Mapa muscular silhueta + pills (A-5) | Silhueta vectorial gris + pills |
| **T-SKEL-06** | `SkeletonTable` → Tabla fatiga live/progreso, series live (A-2, A-6) | Filas/columnas reservadas |
| **T-SKEL-07** | `SkeletonLiveWorkout` → Compuesto tarjeta + sets + fatiga + mapa mini (A-6) | Vista completa skeleton |
| **T-SKEL-08** | Integración: `AsyncValue.when(loading: SkeletonX, data: Real, error: ErrorPlaceholder)` + `AnimatedCrossFade` 200ms en A-1..A-6 | Transición suave, sin layout shift |

### Fase 5 — Notificaciones descanso (extiende spec 016)

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-NOTIF-01** | `NotificationService`: configuración canal `rest_timer_v2`, permisos, `applySettings(toggles)` | Servicio testeable, sin UI |
| **T-NOTIF-02** | Integrar `ConsentService` gates en `RestNotifier`: `if (!consent.has(C-05)) return;` | Foreground/background respetan consentimiento |
| **T-NOTIF-03** | `smallIcon = @drawable/ic_stat_logo` (vectorial monocromo) + iOS plantilla app icon, sin `largeIcon` | Icono visible en barra estado |
| **T-NOTIF-04** | Ajustes → Notificaciones: toggles C-05, C-06, C-07 + enlace SO | UI funcional, cambios inmediatos |
| **T-NOTIF-05** | Fallback FR-17: `SystemSound` + `HapticFeedback` si plugin/no permiso | Verificado en device sin permisos |
| **T-NOTIF-06** | Test E2E: foreground + background + permission denied + toggles (✅ completada en device 2026-12-15) | 4/4 casos verdes en device físico (ADB Wi-Fi) + callback real + screenshots; `notifications_e2e_test.dart` consolidado |

> **Estrategia de verificación T-NOTIF-06 (decidida 2026-12-15)**: device físico Android por ADB Wi-Fi; `onDidReceiveNotificationResponse` real asertado en el E2E; screenshot del panel de notificaciones por caso, referenciado desde `INTEGRATION_RESULTS.md`; `integration_test/notifications_full_test.dart` se consolida en `notifications_e2e_test.dart` y T-CLOSE-01 solo invoca el archivo consolidado. Ver D-NOTIF-18..21 y Q-NOTIF-03 en `memory.md`.

### Fase 6 — Cierre y verificación

| Tarea | Descripción | Entregable |
|-------|-------------|------------|
| **T-CLOSE-01** | `integration_test` suite: animaciones (6 áreas), arranque (10 runs), notificaciones (4 casos), skeletons (6 áreas) | Todos verdes, métricas en CI |
| **T-CLOSE-02** | `flutter test` completo + `flutter analyze` 0 | Puerta calidad |
| **T-CLOSE-03** | Actualizar `docs/specs/README.md`, `memory.md`, `AGENTS.md` (versión 2.3.0) | Docs al día |
| **T-CLOSE-04** | Revisión final independiente (agente `revisor`) | APROBADO/RECHAZADO |

## Riesgos y mitigaciones

| Riesgo | Probabilidad | Impacto | Mitigación |
|--------|--------------|---------|------------|
| **R-01**: Animaciones 60fps no alcanzables en gama baja | Media | Alto | Feature flag `reducedAnimations` automático si device < threshold (RAM/CPU). `prefersReducedMotion` forzado. |
| **R-02**: Riverpod lazy rompe providers que esperan eager init | Media | Medio | Auditoría completa (T-PERF-02) antes de tocar. Tests de integración por provider. Rollback por provider individual. |
| **R-03**: Notificaciones background no suenan en Android 14+ (restricciones) | Media | Alto | Probar en Android 14/15. `zonedSchedule` con `AndroidScheduleMode.exactAllowWhileIdle`. Fallback `WorkManager` si necesario (sin deps nuevas: `flutter_local_notifications` lo soporta). |
| **R-04**: Skeletons causan layout shift (geometría no 1:1) | Baja | Medio | Medir geometría real con `LayoutBuilder` en `RealContent` y pasársela a `SkeletonLoader(child: realContent)` para clonar constraints. |
| **R-05**: Consentimientos sync falla → UI inconsistente | Baja | Alto | Outbox pattern + retry exponencial. UI optimista + rollback visual si sync falla. Test de red intermitente. |
| **R-06**: `timeToInteractive` > 2000ms tras optimizaciones | Baja | Medio | Profiling granular por provider. Eliminar trabajo síncrono en `main.dart` antes de `runApp`. Deferir `ProviderScope` observers. |
| **R-07**: Migración `user_consents` conflictúa con specs previas | Baja | Bajo | Migración independiente, tabla nueva, sin FK a tablas existentes salvo `auth.users`. RLS estándar. |

## Dependencias entre tareas

```mermaid
flowchart TD
    T_LEGAL_01 --> T_LEGAL_02 --> T_LEGAL_03 --> T_LEGAL_04 --> T_LEGAL_05
    T_LEGAL_05 --> T_NOTIF_01 --> T_NOTIF_02 --> T_NOTIF_03 --> T_NOTIF_04 --> T_NOTIF_05 --> T_NOTIF_06
    
    T_PERF_01 --> T_PERF_02 --> T_PERF_03
    T_PERF_02 --> T_RIVER_01 --> T_RIVER_02 --> T_RIVER_03 --> T_RIVER_04
    
    T_PERF_01 --> T_ANIM_01 --> T_ANIM_02 --> T_ANIM_03 --> T_ANIM_04 --> T_ANIM_05 --> T_ANIM_06 --> T_ANIM_07
    
    T_SKEL_01 --> T_SKEL_02 --> T_SKEL_03 --> T_SKEL_04 --> T_SKEL_05 --> T_SKEL_06 --> T_SKEL_07 --> T_SKEL_08
    
    T_RIVER_04 --> T_CLOSE_01
    T_ANIM_07 --> T_CLOSE_01
    T_SKEL_08 --> T_CLOSE_01
    T_NOTIF_06 --> T_CLOSE_01
    
    T_CLOSE_01 --> T_CLOSE_02 --> T_CLOSE_03 --> T_CLOSE_04
```

## Comandos de verificación

```bash
# Tests unitarios + widget + integration
flutter test --coverage
flutter test integration_test/performance_test.dart --profile
flutter test integration_test/notifications_test.dart --profile
flutter test integration_test/skeleton_test.dart --profile

# Análisis estático
flutter analyze

# Formato
dart format --set-exit-if-changed .

# Métricas arranque (debug)
flutter run --profile --dart-define=STARTUP_METRICS=true

# Performance overlay (manual)
# En app: PerformanceOverlay.allEnabled() + devtools timeline
```

## Criterios de aceptación por fase (resumen)

| Fase | Criterio clave |
|------|----------------|
| Legal | Migración aplicada, consentimientos C-01..C-10 funcionales, sync Supabase verificado |
| Auditoría | Baseline fps + tiempo arranque documentados, providers clasificados |
| Riverpod | `timeToInteractive` < 2000ms, providers lazy funcionan, `ref.select`/`listen` usados, 0 memory leaks |
| Animaciones | p95 ≥ 55fps en 6 áreas, transiciones ≤ 300ms, mapa ≤ 16ms/frame, reduced motion OK |
| Skeletons | 6 variantes en 6 áreas, geometría 1:1, shimmer 1500ms, reduced motion, crossfade 200ms |
| Notificaciones | Foreground + background suenan (alarma + vib), smallIcon logo, toggles C-05/C-06/C-07, fallback OK |
| Cierre | Todo verde, docs actualizados, revisor APROBADO |

---

> **Orden de ejecución**: Fases 0 → 1 → (2+3+4 en paralelo si recursos) → 5 → 6.
> **Bloqueo legal**: Fase 0 debe completarse antes de T-NOTIF-01 (notificaciones requieren consentimientos).
> **Sin dependencias nuevas** en todo el plan (AGENTS.md §2).