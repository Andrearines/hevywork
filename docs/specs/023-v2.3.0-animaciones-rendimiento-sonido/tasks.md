# Tasks 023 — v2.3.0: Animaciones, Riverpod, Notificaciones, Skeletons

## Convenciones
- **T-xxx**: ID de tarea (secuencial dentro de la spec)
- **FR-xxx**: Requisito funcional trazado (ver `spec.md`)
- **SCR-xxx**: Área UI afectada (ver `spec.md` tabla A-xxx)
- **D-xxx**: Decisión de `spec.md` / `plan.md`
- **Criterios**: Formato **Given / When / Then**
- **Dependencias**: Tareas que deben completarse antes
- **Archivos**: Rutas principales a tocar (no exhaustivo)

---

## FASE 0 — Legal & Consentimientos (bloqueante para notificaciones)

### T-LEGAL-01 — Migración `user_consents` (Supabase + Drift)
**FR**: Legal (consentimientos C-01..C-10) | **SCR**: A-10 | **D**: D-006, plan.md §Modelo de datos
**Dependencias**: Ninguna (inicio spec)
**Archivos**:
- `supabase/migrations/20261208000000_user_consents.sql` (nuevo)
- `lib/data/local/tables/user_consents.dart` (nuevo)
- `lib/data/local/app_database.dart` (añadir tabla)
- `lib/data/local/migrations/` (schemaVersion bump)
- `test/t006_sql_contract_test.dart` (regresión SQL)

**Criterios de aceptación**:
- **Given** la migración SQL y la tabla Drift definidas
- **When** se ejecuta `dart run build_runner build --delete-conflicting-outputs` y se aplica la migración en Supabase
- **Then** la tabla `user_consents` existe en Postgres con RLS habilitado, política `user_id = auth.uid()`, trigger `updated_at`, y en Drift con `schemaVersion` incrementado; `flutter test test/t006_sql_contract_test.dart` pasa

---

### T-LEGAL-02 — `ConsentService` + `ConsentRepository` (local + sync)
**FR**: Legal (C-01..C-10 gates) | **SCR**: A-10 | **D**: D-006, plan.md §Fase 0
**Dependencias**: T-LEGAL-01
**Archivos**:
- `lib/domain/services/consent_service.dart` (nuevo)
- `lib/data/repositories/consent_repository.dart` (nuevo)
- `lib/data/repositories/consent_repository_impl.dart` (nuevo)
- `lib/domain/providers/consent_providers.dart` (nuevo)
- `lib/data/sync/consent_sync.dart` (nuevo, outbox pattern)
- `supabase/functions/upsert_user_consents/index.ts` (nuevo Edge Function)
- `test/domain/services/consent_service_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `ConsentService` con métodos `has(ConsentId)`, `grant(ConsentId, version)`, `revoke(ConsentId)`, `watch(ConsentId)`
- **When** se llama `grant('C-03', 'privacidad-v1.0')` y luego `has('C-03')`
- **Then** retorna `true` inmediatamente (local), se escribe en Drift `user_consents`, se encola en outbox, y la Edge Function `upsert_user_consents` sincroniza a Supabase (verificar en BD remota); `revoke` pone `revoked_at` y `granted=0`; `watch` emite cambios en tiempo real

---

### T-LEGAL-03 — Onboarding: C-01, C-02 (checkboxes), C-04 (permiso SO), C-08 (analytics OFF)
**FR**: Legal (onboarding consentimientos) | **SCR**: A-10 | **D**: D-006, plan.md §Fase 0, consentimientos.md §2.1
**Dependencias**: T-LEGAL-02
**Archivos**:
- `lib/ui/views/onboarding/onboarding_flow_view.dart` (nuevo o extendido)
- `lib/ui/views/onboarding/terms_privacy_consent_view.dart` (nuevo)
- `lib/ui/views/onboarding/notification_permission_view.dart` (nuevo)
- `lib/ui/views/onboarding/analytics_consent_view.dart` (nuevo)
- `lib/ui/widgets/onboarding/consent_checkbox.dart` (nuevo)
- `lib/domain/providers/onboarding_providers.dart` (nuevo/extend)
- `test/ui/views/onboarding/onboarding_flow_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** usuario nuevo abre la app por primera vez
- **When** completa onboarding: marca checkboxes C-01 + C-02 (obligatorios), permite/deniega permiso notificaciones SO (C-04), analytics toggle OFF por defecto (C-08)
- **Then** `ConsentService.has('C-01')`..`has('C-04')`/`has('C-08')` reflejan elecciones; datos persisten en Drift + sync; botón "Continuar" solo habilitado si C-01 y C-02 checked; si permiso SO denegado, C-04 = false y toggles C-05/C-06/C-07 deshabilitados luego

---

### T-LEGAL-04 — Ajustes → Privacidad: C-03 (retirar salud), C-08 (analytics), Eliminar cuenta
**FR**: Legal (gestión consentimientos) | **SCR**: A-10 | **D**: D-006, consentimientos.md §2.4–2.5
**Dependencias**: T-LEGAL-02
**Archivos**:
- `lib/ui/views/settings/privacy_settings_view.dart` (extendido)
- `lib/ui/views/settings/health_data_consent_view.dart` (nuevo)
- `lib/ui/views/settings/delete_account_view.dart` (nuevo)
- `lib/ui/widgets/settings/consent_toggle.dart` (nuevo)
- `supabase/functions/delete_account_and_data/index.ts` (nuevo Edge Function)
- `test/ui/views/settings/privacy_settings_test.dart` (nuevo/extend)

**Criterios de aceptación**:
- **Given** usuario en Ajustes → Privacidad con C-03 granted
- **When** pulsa "Retirar consentimiento datos salud" → confirma
- **Then** `ConsentService.revoke('C-03')` ejecuta; `health_data_consent = false` local + sync; datos corporales/fotos marcados para supresión (cola); mapa fatiga muestra "Consentimiento requerido"; notificación push informativa enviada
- **And** toggle Analytics (C-08) funciona ON/OFF inmediato + sync
- **And** "Eliminar cuenta" pide escribir "ELIMINAR" → llama Edge Function `delete_account_and_data` → borra auth user + cascada RLS + Storage + tokens push + revoca todos consentimientos

---

### T-LEGAL-05 — Ajustes → Notificaciones: toggles C-05, C-06, C-07 + enlace SO
**FR**: FR-18, FR-19 | **SCR**: A-7, A-10 | **D**: D-004, D-006, consentimientos.md §2.3
**Dependencias**: T-LEGAL-02, T-LEGAL-03
**Archivos**:
- `lib/ui/views/settings/notifications_settings_view.dart` (nuevo)
- `lib/ui/widgets/settings/notification_toggle.dart` (nuevo)
- `lib/domain/services/notification_service.dart` (nuevo, ver T-NOTIF-01)
- `test/ui/views/settings/notifications_settings_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** usuario en Ajustes → Notificaciones con permiso SO granted (C-04)
- **When** alterna toggles: "Avisos de descanso" (C-05), "Sonido" (C-06), "Vibración" (C-07)
- **Then** `ConsentService.grant/revoke` correspondiente; `NotificationService.applySettings()` llamado; canal `rest_timer_v2` actualizado (playSound/enableVibration); notificaciones pendientes reprogramadas; cambios persisten local + sync
- **And** si permiso SO denegado: toggles deshabilitados, texto "Activa en ajustes del sistema" + botón abre `AppSettings.openAppSettings()`
- **And** enlace "Gestionar en ajustes del sistema" abre settings SO

---

## FASE 1 — Auditoría y métricas base

### T-PERF-01 — Baseline rendimiento: medir fps actual en 6 áreas (A-1..A-6)
**FR**: FR-1, FR-2, FR-3 | **SCR**: A-1..A-6 | **D**: D-007, plan.md §Fase 1
**Dependencias**: Ninguna (puede ir en paralelo con T-PERF-02)
**Archivos**:
- `integration_test/performance_baseline_test.dart` (nuevo)
- `tool/performance_metrics.dart` (nuevo, helpers medición)
- `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/PERFORMANCE_BASELINE.md` (output)

**Criterios de aceptación**:
- **Given** app en perfil `profile` en 3 dispositivos Android + 3 iOS (o emuladores representativos)
- **When** se ejecuta `integration_test/performance_baseline_test.dart` que navega y hace scroll en: Catálogo, Progreso, Rutinas, Ficha, Mapa, Live Workout
- **Then** se genera `PERFORMANCE_BASELINE.md` con: p50/p95 fps por área, frame build time (ms), jank frames (>16ms), memoria; métricas base para comparar tras optimizaciones

---

### T-PERF-02 — Auditoría Riverpod: listar providers, clasificar eager/lazy, medir init time
**FR**: FR-7, FR-8, FR-9 | **SCR**: A-8 | **D**: D-003, plan.md §Fase 1
**Dependencias**: Ninguna
**Archivos**:
- `tool/provider_audit.dart` (nuevo, script análisis estático + runtime)
- `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/PROVIDER_AUDIT.md` (output)
- `lib/main.dart` (añadir `ProviderLogger` en debug)

**Criterios de aceptación**:
- **Given** código actual con providers en `lib/domain/providers/`, `lib/data/providers/`
- **When** se ejecuta auditoría (script + `ProviderLogger` en debug run)
- **Then** `PROVIDER_AUDIT.md` lista: provider ID, tipo, eager/lazy actual, init time (ms), dependientes, `cacheTime`/`staleTime` actual, clasificación propuesta (crítico/no crítico); `StartupMetrics` provider implementado y expone `providerInitMs` por provider

---

### T-PERF-03 — Medición cold start: `timeToInteractive` baseline (10 runs)
**FR**: FR-7 | **SCR**: A-8 | **D**: D-008, plan.md §Fase 1
**Dependencias**: T-PERF-02 (StartupMetrics implementado)
**Archivos**:
- `integration_test/startup_metrics_test.dart` (nuevo)
- `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/STARTUP_BASELINE.md` (output)

**Criterios de aceptación**:
- **Given** `StartupMetrics` provider registrado en `ProviderScope`
- **When** se ejecuta `integration_test/startup_metrics_test.dart` (10 cold starts, app killed entre runs)
- **Then** `STARTUP_BASELINE.md` con: media/p95/p99 `timeToInteractiveMs`, `firstFrameMs`, desglose `providerInitMs` por provider crítico; target < 2000ms documentado

---

## FASE 2 — Optimización Riverpod

### T-RIVER-01 — Convertir providers no críticos a lazy (`autoDispose`)
**FR**: FR-8 | **SCR**: A-8 | **D**: D-003, plan.md tabla providers
**Dependencias**: T-PERF-02
**Archivos**:
- `lib/domain/providers/catalog_providers.dart` (catalog, customExercises → `autoDispose`)
- `lib/domain/providers/fatigue_providers.dart` (fatigueHistory → `autoDispose`)
- `lib/domain/providers/sync_providers.dart` (syncStatus → `autoDispose`)
- `lib/domain/providers/template_providers.dart` (routineTemplates → `autoDispose`)
- `lib/domain/providers/analytics_providers.dart` (analytics → `autoDispose` + gate C-08)
- `lib/data/providers/` (equivalent data layer providers)
- `test/domain/providers/*_lazy_test.dart` (nuevos)

**Criterios de aceptación**:
- **Given** providers marcados como no críticos en `PROVIDER_AUDIT.md`
- **When** se cambia a `FutureProvider.autoDispose` / `StreamProvider.autoDispose` con `initialValue: null` y se elimina `keepAlive: true` si existía
- **Then** providers no se inicializan al arranque (ver `ProviderLogger`); se crean bajo demanda al hacer `ref.watch`/`read`; se.dispose() tras `cacheTime` sin listeners; tests de integración verifican lazy load + recreate

---

### T-RIVER-02 — Configurar `cacheTime` / `staleTime` por provider
**FR**: FR-11 | **SCR**: A-8 | **D**: D-003, plan.md tabla providers
**Dependencias**: T-RIVER-01
**Archivos**:
- Mismos archivos que T-RIVER-01 + `lib/domain/providers/core_providers.dart` (settings → 30min/10min)
- `test/domain/providers/cache_behavior_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** cada provider con configuración objetivo (ver plan.md tabla)
- **When** se accede a provider, se espera `staleTime`, se vuelve a acceder
- **Then** no hay refetch durante `staleTime`; tras `staleTime` + `cacheTime` sin listeners, provider se dispose; refetch solo si `stale` y hay listener; `settingsProvider` cache 30min/10min verificado

---

### T-RIVER-03 — Reemplazar `ref.watch` innecesarios por `ref.select` / `ref.listen`
**FR**: FR-10 | **SCR**: A-1..A-6 | **D**: D-003, plan.md §Optimizaciones rebuild
**Dependencias**: T-RIVER-01
**Archivos**:
- `lib/ui/views/catalog_view.dart` (select `catalog.length` en lugar de `watch(catalogProvider)`)
- `lib/ui/views/progress_view.dart` (select `fatigue.zones` para gráfico)
- `lib/ui/views/routine_list_view.dart` (select `routines` para lista)
- `lib/ui/views/exercise_info_view.dart` (select `kpis`, `history` por separado)
- `lib/ui/views/live_workout_view.dart` (select `restTimer` para pill, `fatigue` para mapa)
- `lib/ui/widgets/muscle_map.dart` (select `fatigueData` para painter)
- `test/ui/views/*_rebuild_test.dart` (nuevos, verificar rebuild count)

**Criterios de aceptación**:
- **Given** widget que hacía `ref.watch(provider)` recibiendo objeto completo
- **When** se cambia a `ref.select((p) => p.value.campoNecesario)` o `ref.listen` para side-effects
- **Then** widget solo rebuild cuando `campoNecesario` cambia (ver `ProviderLogger` / `flutter devtools` rebuild profiler); conteo rebuilds reducido ≥ 50% en scroll/navegación típica; 0 regresiones funcionales

---

### T-RIVER-04 — `ProviderLogger` en debug + `RiverpodDevTools` + memory leak check
**FR**: FR-12 (métricas) | **SCR**: A-8 | **D**: D-003
**Dependencias**: T-RIVER-01
**Archivos**:
- `lib/main.dart` (añadir `observers: [ProviderLogger()]` en `ProviderScope` solo `kDebugMode`)
- `lib/core/logging/provider_logger.dart` (nuevo)
- `test/core/logging/provider_logger_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** app en `flutter run --debug`
- **When** se navega por todas las pantallas, se abren/cierran providers lazy
- **Then** consola muestra: `[ProviderLogger] CREATE providerId`, `[ProviderLogger] DISPOSE providerId`, `[ProviderLogger] INIT_MS providerId: Xms`; 0 providers "leaked" (creados sin dispose tras navegar away); `RiverpodDevTools` conectable y muestra grafo providers

---

## FASE 3 — Animaciones 60fps

### T-ANIM-01 — Mapa muscular: `MusclePathCache` + `RepaintBoundary` + `shouldRepaint` optimizado
**FR**: FR-3 | **SCR**: A-5 | **D**: D-002, D-007
**Dependencias**: T-PERF-01 (baseline)
**Archivos**:
- `lib/ui/widgets/muscle_map.dart` (refactor)
- `lib/ui/widgets/muscle_fatigue_painter.dart` (refactor)
- `lib/ui/widgets/muscle_path_cache.dart` (nuevo)
- `lib/domain/providers/muscle_path_cache_provider.dart` (nuevo, lazy, autoDispose)
- `test/ui/widgets/muscle_map_perf_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `MuscleMap` renderizando frente/espalda con datos fatiga
- **When** se alterna toggle Frente/Espalda o se actualiza fatiga (stream)
- **Then** `CustomPainter.shouldRepaint` retorna `true` SOLO si `fatigueData` cambió (comparación `DeepCollectionEquality`); paths músculos precacheados en `MusclePathCache` (frente/espalda) — 0 path allocation en repaint; `RepaintBoundary` envuelve `CustomPaint`; `integration_test` mide repaint ≤ 16ms/frame (p95) en toggle y actualización fatiga

---

### T-ANIM-02 — Catálogo: `ListView.builder(cacheExtent: 500)` + `RepaintBoundary` items + `AutomaticKeepAlive` selectivo
**FR**: FR-1 | **SCR**: A-1 | **D**: D-002, D-007
**Dependencias**: T-PERF-01
**Archivos**:
- `lib/ui/views/catalog_view.dart` (refactor ListView/GridView)
- `lib/ui/widgets/exercise_list.dart` / `exercise_grid.dart` (items con `RepaintBoundary` + `AutomaticKeepAliveClientMixin` solo si visible)
- `test/ui/views/catalog_scroll_perf_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** catálogo con 200+ ejercicios en lista/grid
- **When** usuario hace scroll rápido (fling) y lento
- **Then** `PerformanceOverlay` muestra 0 jank frames en scroll sostenido; p95 fps ≥ 55; `cacheExtent: 500` precarga items fuera de pantalla; `RepaintBoundary` evita repaint de items no cambiados; `AutomaticKeepAlive` solo en items visibles ± 2 (memoria controlada)

---

### T-ANIM-03 — Fatiga pills live: `AnimatedContainer` + `AnimatedScale` local + `ValueKey(restId)`
**FR**: FR-4 | **SCR**: A-6 | **D**: D-002, D-007
**Dependencias**: T-PERF-01
**Archivos**:
- `lib/ui/views/live_workout_view.dart` (`_RestPill` widget refactor)
- `lib/ui/widgets/rest_pill.dart` (nuevo, extraído)
- `test/ui/widgets/rest_pill_animation_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `_RestPill` mostrando countdown → llega a 0 → estado "LISTO" (color accent + scale 1.05)
- **When** cambia estado (timer tick, done, user tap)
- **Then** animación color + scale en **150–200ms** `Curves.easeOutCubic`; widget **no** rebuild padre (`LiveWorkoutView`); `ValueKey(restId)` preserva estado al reordenar; `prefersReducedMotion` → cambio inmediato sin animación

---

### T-ANIM-04 — Navegación miniatura→ficha: `Hero` + `PageTransitionsTheme` custom (200ms)
**FR**: FR-2 | **SCR**: A-1, A-4, A-8 | **D**: D-002, D-007
**Dependencias**: T-PERF-01
**Archivos**:
- `lib/ui/views/catalog_view.dart` (ExerciseThumb wrap Hero)
- `lib/ui/views/routine_editor_view.dart` (ExerciseThumb wrap Hero)
- `lib/ui/views/live_workout_view.dart` (ExerciseThumb expandida/colapsada wrap Hero)
- `lib/ui/views/exercise_info_view.dart` (Hero target)
- `lib/main.dart` (`PageTransitionsTheme` custom en `ThemeData`)
- `test/ui/views/hero_navigation_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** usuario toca miniatura ejercicio en catálogo / editor / live workout
- **When** navega a `ExerciseInfoView`
- **Then** `Hero` animation (image + nombre) **200ms** `Curves.easeInOutCubic`; sin frames caídos; transición de página custom (no `MaterialPageRoute` default); al volver (`pop`), Hero reverse suave; `prefersReducedMotion` → transición instantánea

---

### T-ANIM-05 — Toggles (frente/espalda, métricas ficha): `AnimatedSwitcher`/`CrossFade` 200ms
**FR**: FR-5 | **SCR**: A-2, A-4 | **D**: D-002, D-007
**Dependencias**: T-PERF-01
**Archivos**:
- `lib/ui/widgets/live_fatigue_section.dart` (toggle Frente/Espalda → `AnimatedSwitcher`)
- `lib/ui/views/exercise_info_view.dart` (selector métrica → `AnimatedCrossFade`)
- `lib/ui/widgets/view_toggle.dart` (compartido spec 016, refactor para animación)
- `test/ui/widgets/animated_toggle_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** toggle Frente/Espalda en fatiga live o selector métrica en ficha
- **When** usuario cambia opción
- **Then** transición **200ms** `Curves.easeInOutCubic` con `AnimatedSwitcher`/`CrossFade`; contenido entrante/saliente crossfade; sin parpadeo (layout reservado); `prefersReducedMotion` → cambio instantáneo

---

### T-ANIM-06 — Listas (rutinas, historial, series): `AnimatedList`/`SliverAnimatedList` + stagger 50ms
**FR**: FR-1 (scroll), FR-2 (transiciones) | **SCR**: A-3, A-6 | **D**: D-002, D-007
**Dependencias**: T-PERF-01
**Archivos**:
- `lib/ui/views/routine_list_view.dart` (`AnimatedList` para insert/delete)
- `lib/ui/views/routine_detail_view.dart` / `live_workout_view.dart` (series → `SliverAnimatedList`)
- `lib/ui/views/progress_view.dart` (historial → `AnimatedList`)
- `lib/ui/widgets/animated_list_item.dart` (nuevo, stagger logic)
- `test/ui/views/animated_list_perf_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** lista con items (rutinas, series, historial)
- **When** se inserta/borra item (añadir serie, borrar rutina, deshacer)
- **Then** animación **stagger 50ms/item** (fade + slide); `AnimatedList`/`SliverAnimatedList` usado correctamente; 0 layout jump; duración total ≤ 300ms para 5 items; `prefersReducedMotion` → instantáneo

---

### T-ANIM-07 — `prefersReducedMotion`: global duration=0, shimmer disabled, transiciones instantáneas
**FR**: FR-6, FR-22 | **SCR**: A-1..A-6, A-9 | **D**: D-002, D-005, constitution.md (accesibilidad)
**Dependencias**: T-ANIM-01..T-ANIM-06, T-SKEL-01
**Archivos**:
- `lib/main.dart` (`MediaQuery` wrapper para `disableAnimations` basado en setting + SO)
- `lib/ui/widgets/skeleton/skeleton_loader.dart` (respeta `prefersReducedMotion`)
- `lib/ui/widgets/rest_pill.dart`, `view_toggle.dart`, `animated_list_item.dart`, `hero` transitions (todos leen `MediaQuery.disableAnimations`)
- `test/ui/accessibility_reduced_motion_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `prefersReducedMotion` = true (setting app + SO)
- **When** se ejecutan: shimmer skeletons, Hero navigation, toggles, fatiga pills, listas animadas, mapa repaint
- **Then** **Todas** animaciones no esenciales: duration = 0 / estado final inmediato; shimmer = color sólido; transiciones = sin crossfade; `AnimatedList` = instantáneo; `flutter test` incluye test de accesibilidad verificando 0 `AnimationController` activos en reduced motion

---

## FASE 4 — Skeleton Loaders

### T-SKEL-01 — `SkeletonLoader` base + `SkeletonTheme` (colores, duration, radius)
**FR**: FR-20, FR-21, FR-22 | **SCR**: A-9 | **D**: D-005, plan.md §Skeleton arquitectura
**Dependencias**: Ninguna (puede ir en paralelo con Fase 3)
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_theme.dart` (nuevo)
- `lib/ui/widgets/skeleton/skeleton_loader.dart` (nuevo)
- `test/ui/widgets/skeleton/skeleton_loader_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `SkeletonLoader(enabled: true, height: 100, width: double.infinity, borderRadius: 12)`
- **When** se renderiza
- **Then** muestra shimmer: gradiente `surface-low` → `surface` → `surface-low` animado **1500ms** loop `Curves.easeInOut`; `prefersReducedMotion` → `ColoredBox(color: surfaceLow)` sin animación; `enabled: false` → muestra `child` o `SizedBox`; `SkeletonTheme` provee tokens: `shimmerDuration`, `baseColor`, `highlightColor`, `borderRadius`, `spacing`

---

### T-SKEL-02 — `SkeletonList` + `SkeletonGrid` → Catálogo (A-1), Rutinas (A-3)
**FR**: FR-20, FR-23, FR-24 | **SCR**: A-1, A-3, A-9 | **D**: D-005
**Dependencias**: T-SKEL-01
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_list.dart` (nuevo)
- `lib/ui/widgets/skeleton/skeleton_grid.dart` (nuevo)
- `lib/ui/views/catalog_view.dart` (integración `AsyncValue.when(loading: SkeletonGrid...)`)
- `lib/ui/views/routine_list_view.dart` (integración `SkeletonList`)
- `test/ui/views/catalog_skeleton_test.dart`, `routine_list_skeleton_test.dart` (nuevos)

**Criterios de aceptación**:
- **Given** `catalogProvider` / `routinesProvider` en `loading`
- **When** se renderiza vista
- **Then** `SkeletonGrid` (2 cols, item aspectRatio 0.8) / `SkeletonList` (item height 88dp) muestran placeholders con **geometría 1:1** al contenido real (verificar con `LayoutBuilder` midiendo item real); `AnimatedCrossFade` 200ms al recibir `data`; `error` → `ErrorPlaceholder` mismo espacio

---

### T-SKEL-03 — `SkeletonCard` → Ficha ejercicio KPIs, biomecánica, activación (A-4)
**FR**: FR-20, FR-23, FR-24 | **SCR**: A-4, A-9 | **D**: D-005
**Dependencias**: T-SKEL-01
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_card.dart` (nuevo, variantes: kpi, biomechanics, activation)
- `lib/ui/views/exercise_info_view.dart` (integración por sección)
- `test/ui/views/exercise_info_skeleton_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `exerciseInfoProvider` (kpis, chart, biomechanics, activation, history) en `loading`
- **When** se renderiza `ExerciseInfoView`
- **Then** cada sección muestra `SkeletonCard` con geometría 1:1: KPIs 2×2 grid (label + metric + subtitle), Gráfico (altura 240dp), Biomecánica (tarjeta plegable altura collapsed), Activación (leyenda + barras), Historial (tabla rows); `AnimatedCrossFade` 200ms por sección al llegar data

---

### T-SKEL-04 — `SkeletonChart` → Progreso gráficas, volume chart (A-2)
**FR**: FR-20, FR-23, FR-24 | **SCR**: A-2, A-9 | **D**: D-005
**Dependencias**: T-SKEL-01
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_chart.dart` (nuevo)
- `lib/ui/views/progress_view.dart` (fatiga chart, volume chart integración)
- `lib/ui/widgets/zone_volume_chart.dart` (integración)
- `test/ui/views/progress_skeleton_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `fatigueHistoryProvider` / `volumeChartProvider` en `loading`
- **When** se renderiza `ProgressView` / `ZoneVolumeChart`
- **Then** `SkeletonChart` reserva área exacta del gráfico (altura 240dp, ejes, leyenda, tooltip area); shimmer en área de barras/líneas; `AnimatedCrossFade` 200ms al recibir data; error → `ErrorPlaceholder` con botón "Reintentar" que hace `ref.invalidate(provider)`

---

### T-SKEL-05 — `SkeletonMap` → Mapa muscular silhueta + pills (A-5)
**FR**: FR-20, FR-23, FR-24 | **SCR**: A-5, A-9 | **D**: D-005
**Dependencias**: T-SKEL-01, T-ANIM-01 (path cache)
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_map.dart` (nuevo)
- `lib/ui/widgets/muscle_map.dart` (integración)
- `test/ui/widgets/muscle_map_skeleton_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `fatiguePanelProvider` en `loading`
- **When** se renderiza `MuscleMap` (en live fatigue o progreso)
- **Then** `SkeletonMap` dibuja **silhueta vectorial gris** (usa `MusclePathCache` paths sin fatiga) + **pills fatiga** en posiciones estándar (gris animado); geometría 1:1 con mapa real; `AnimatedCrossFade` 200ms al recibir fatiga data; `prefersReducedMotion` → silhueta + pills estáticos

---

### T-SKEL-06 — `SkeletonTable` → Tabla fatiga live/progreso, series live (A-2, A-6)
**FR**: FR-20, FR-23, FR-24 | **SCR**: A-2, A-6, A-9 | **D**: D-005
**Dependencias**: T-SKEL-01
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_table.dart` (nuevo, configurable cols/rows)
- `lib/ui/widgets/live_fatigue_section.dart` (tabla fatiga integración)
- `lib/ui/views/live_workout_view.dart` (tabla series integración)
- `test/ui/widgets/skeleton_table_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `fatiguePanelProvider` / `setsProvider` en `loading`
- **When** se renderiza tabla
- **Then** `SkeletonTable` muestra filas/columnas con geometría 1:1 (header fijo, rows height 48dp, cols: zona, series, volumen, estado); shimmer en celdas; `AnimatedCrossFade` 200ms; error → `ErrorPlaceholder`

---

### T-SKEL-07 — `SkeletonLiveWorkout` → Compuesto tarjeta + sets + fatiga + mapa mini (A-6)
**FR**: FR-20, FR-23, FR-24 | **SCR**: A-6, A-9 | **D**: D-005
**Dependencias**: T-SKEL-02, T-SKEL-05, T-SKEL-06
**Archivos**:
- `lib/ui/widgets/skeleton/skeleton_live_workout.dart` (nuevo)
- `lib/ui/views/live_workout_view.dart` (integración principal)
- `test/ui/views/live_workout_skeleton_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `liveWorkoutProvider` (ejercicios + sets + fatiga + mapa) en `loading`
- **When** se renderiza `LiveWorkoutView`
- **Then** `SkeletonLiveWorkout` compone: `SkeletonCard` por ejercicio (nombre + sets), `SkeletonTable` sets, `SkeletonMap` miniatura, `SkeletonList` fatiga pills; todo con geometría 1:1; `AnimatedCrossFade` 200ms global al recibir data completa

---

### T-SKEL-08 — Integración global: `AsyncValue.when` + `AnimatedCrossFade` 200ms en A-1..A-6
**FR**: FR-24, FR-25 | **SCR**: A-1..A-6, A-9 | **D**: D-005
**Dependencias**: T-SKEL-02..T-SKEL-07
**Archivos**:
- `lib/ui/views/catalog_view.dart`, `progress_view.dart`, `routine_list_view.dart`, `routine_detail_view.dart`, `exercise_info_view.dart`, `live_workout_view.dart`, `muscle_map.dart` (todos refactor para patrón unificado)
- `lib/ui/widgets/async_value_builder.dart` (nuevo, wrapper estándar)
- `test/ui/views/*_skeleton_integration_test.dart` (nuevos)

**Criterios de aceptación**:
- **Given** cualquier vista A-1..A-6 con provider `AsyncValue`
- **When** provider emite `loading` → `data` → `error` → `data`
- **Then** transiciones: `loading` (skeleton) → `data` (contenido) **200ms** `AnimatedCrossFade`; `data` → `error` (ErrorPlaceholder) **200ms**; `error` → `data` (retry) **200ms**; **0 layout shift** (espacio reservado por skeleton = tamaño contenido real); `prefersReducedMotion` → transiciones instantáneas

---

## FASE 5 — Notificaciones descanso (extiende spec 016)

### T-NOTIF-01 — `NotificationService`: canal `rest_timer_v2`, permisos, `applySettings(toggles)`
**FR**: FR-14, FR-15, FR-18 | **SCR**: A-7 | **D**: D-004, plan.md §Notificaciones
**Dependencias**: T-LEGAL-05 (ConsentService + UI toggles)
**Archivos**:
- `lib/domain/services/notification_service.dart` (nuevo)
- `lib/domain/services/notification_service_impl.dart` (nuevo)
- `lib/domain/providers/notification_providers.dart` (nuevo)
- `test/domain/services/notification_service_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `NotificationService` inicializado
- **When** `applySettings({restEnabled: true, soundEnabled: true, vibrationEnabled: false})`
- **Then** canal `rest_timer_v2` configurado: Android `Importance.HIGH`, `Priority.HIGH`, `playSound: true`, `enableVibration: false`, `audioAttributesUsage: AudioAttributesUsage.ALARM`, `smallIcon: 'assets/images/logo.png'`; iOS `presentSound: true`; notificaciones pendientes canceladas/reprogramadas según nuevos ajustes; servicio testeable sin UI (mocks plugin)

---

### T-NOTIF-02 — Integrar `ConsentService` gates en `RestNotifier`
**FR**: FR-13, FR-16, FR-18 | **SCR**: A-6, A-7 | **D**: D-004, D-006
**Dependencias**: T-NOTIF-01, T-LEGAL-02
**Archivos**:
- `lib/domain/services/rest_notifier.dart` (refactor spec 016)
- `test/domain/services/rest_notifier_consent_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `RestNotifier` con `ConsentService` inyectado
- **When** timer descanso llega a 0 en foreground
- **Then** `if (!consent.has(C-05)) return;` → no suena; si `has(C-05)` → `alertNow()` con canal `rest_timer_v2`; si `has(C-06)` → playSound, si no → silent; si `has(C-07)` → vibración; background: `zonedSchedule` solo si `has(C-05)`; consentimientos checked en tiempo real (watch)

---

### T-NOTIF-03 — `smallIcon = assets/images/logo.png` en Android + iOS
**FR**: FR-15 | **SCR**: A-7 | **D**: D-004 (usuario: icono app actual, smallIcon solo)
**Dependencias**: T-NOTIF-01
**Archivos**:
- `lib/domain/services/notification_service_impl.dart` (Android `AndroidNotificationDetails(smallIcon: 'assets/images/logo.png')`)
- `ios/Runner/Assets.xcassets/AppIcon.appiconset/` (verificar logo.png incluido)
- `test/domain/services/notification_icon_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** notificación disparada (foreground o background)
- **When** aparece en barra de estado / centro notificaciones
- **Then** **smallIcon** visible = logo de hevywork (monocromo Android, template iOS); **NO largeIcon** (heads-up no muestra imagen grande); icono correcto en Android 8+/iOS 15+

---

### T-NOTIF-04 — Ajustes → Notificaciones: toggles C-05, C-06, C-07 + enlace SO (UI ya en T-LEGAL-05, aquí lógica)
**FR**: FR-18, FR-19 | **SCR**: A-7, A-10 | **D**: D-004, D-006
**Dependencias**: T-NOTIF-01, T-LEGAL-05
**Archivos**:
- `lib/ui/views/settings/notifications_settings_view.dart` (conectar toggles a `NotificationService.applySettings`)
- `test/ui/views/settings/notifications_settings_integration_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** usuario en Ajustes → Notificaciones
- **When** alterna cualquier toggle
- **Then** cambio inmediato: `ConsentService.grant/revoke` + `NotificationService.applySettings()` + sync; notificación de prueba opcional ("Ajustes guardados") si habilita avisos; si permiso SO denegado → UI deshabilitada + botón abre settings SO

---

### T-NOTIF-05 — Fallback FR-17: `SystemSound` + `HapticFeedback` si plugin/no permiso
**FR**: FR-17 | **SCR**: A-6, A-7 | **D**: D-004 (spec 016 RF-4)
**Dependencias**: T-NOTIF-01, T-NOTIF-02
**Archivos**:
- `lib/domain/services/rest_notifier.dart` (método `fallbackAlert()`)
- `test/domain/services/rest_notifier_fallback_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** `RestNotifier.alertNow()` pero `flutterLocalNotificationsPlugin` no disponible / `hasPermission` = false / plataforma Linux
- **When** se llama `fallbackAlert()`
- **Then** `SystemSound.play(SystemSoundType.alert)` + `HapticFeedback.heavyImpact()` ejecutados **sin excepción**; descanso continúa normal; log debug "Fallback alert used"; test en device sin permisos verifica sonido+vibración nativa

---

### T-NOTIF-06 — Test E2E notificaciones: foreground + background + permission denied + toggles
**FR**: FR-13..FR-19 | **SCR**: A-7 | **D**: D-004
**Dependencias**: T-NOTIF-01..T-NOTIF-05
**Archivos**:
- `integration_test/notifications_e2e_test.dart` (nuevo)
- `test/domain/services/rest_notifier_integration_test.dart` (nuevo)

**Criterios de aceptación**:
- **Given** app instalada en device/emulador físico (requerido para notificaciones reales)
- **When** se ejecutan 4 casos: (1) foreground descanso done → suena, (2) background descanso done → suena, (3) permiso denegado → fallback, (4) toggles ON/OFF → respeta inmediato
- **Then** todos los casos pasan; notificaciones recibidas verificadas via `flutter_local_notifications` callback + verificación visual en device; `integration_test` verde en CI (requiere device farm o device local)

---

## FASE 6 — Cierre y verificación

### T-CLOSE-01 — `integration_test` suite completa: animaciones, arranque, notificaciones, skeletons
**FR**: Todos | **SCR**: A-1..A-10 | **D**: D-007, D-008, plan.md §Cierre
**Dependencias**: T-ANIM-07, T-RIVER-04, T-SKEL-08, T-NOTIF-06
**Archivos**:
- `integration_test/performance_full_test.dart` (animaciones 6 áreas, 10 runs cada)
- `integration_test/startup_full_test.dart` (cold start 20 runs, timeToInteractive)
- `integration_test/skeleton_full_test.dart` (6 áreas, loading→data→error→retry)
- `integration_test/notifications_full_test.dart` (4 casos)
- `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/INTEGRATION_RESULTS.md` (output)

**Criterios de aceptación**:
- **Given** suite completa en device farm (3 Android + 3 iOS) o devices locales representativos
- **When** `flutter test integration_test/` completa
- **Then** **TODOS** tests verdes; métricas: p95 fps ≥ 55 en 6 áreas, timeToInteractive p95 < 2000ms, skeletons 1:1 geometry verificado, notificaciones 4/4 casos; `INTEGRATION_RESULTS.md` generado con evidencias

---

### T-CLOSE-02 — `flutter test` completo + `flutter analyze` 0
**FR**: RNF-5, RNF-9 | **SCR**: Todos | **D**: AGENTS.md §Al terminar
**Dependencias**: T-CLOSE-01
**Archivos**: Todo el repo

**Criterios de aceptación**:
- **Given** repo con todos los cambios de la spec
- **When** `flutter test --coverage` y `flutter analyze`
- **Then** **0 fallos, 0 errores, 0 warnings** en analyze; coverage ≥ 80% en código nuevo (domain/services, ui/widgets/skeleton, providers); 0 regresiones en tests specs 001–022

---

### T-CLOSE-03 — Actualizar docs: `README.md` specs, `memory.md`, `AGENTS.md` (versión 2.3.0)
**FR**: RNF-10 (trazabilidad) | **SCR**: Docs | **D**: AGENTS.md, plan.md §Cierre
**Dependencias**: T-CLOSE-02
**Archivos**:
- `docs/specs/README.md` (añadir fila 023)
- `memory.md` (añadir entrada spec 023 completada)
- `AGENTS.md` (verificar versión 2.3.0, principios vigentes)

**Criterios de aceptación**:
- **Given** spec 023 completada y verificada
- **When** se actualizan docs
- **Then** `docs/specs/README.md` tiene fila 023 con slug, estado, fecha; `memory.md` tiene entrada final spec 023 con tareas completadas, métricas finales, decisiones; `AGENTS.md` versión 2.3.0 confirmada

---

### T-CLOSE-04 — Revisión final independiente (agente `revisor`)
**FR**: Todos | **SCR**: Todos | **D**: Pipeline planificador → implementador → revisor
**Dependencias**: T-CLOSE-03
**Archivos**: `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/` (spec.md, plan.md, tasks.md), `memory.md`

**Criterios de aceptación**:
- **Given** implementador marca spec 023 como completada
- **When** agente `revisor` ejecuta revisión en solo lectura contra spec + memory.md
- **Then** emite **APROBADO** (cumple todos FR, RNF, criterios, tests verdes, docs al día) o **RECHAZADO** con lista de hallazgos bloqueantes/menores; si APROBADO → spec 023 CERRADA

---

## Matriz de trazabilidad FR → Tareas

| FR | Tareas principales |
|----|-------------------|
| FR-1 | T-PERF-01, T-ANIM-02, T-ANIM-06 |
| FR-2 | T-PERF-01, T-ANIM-04, T-ANIM-06 |
| FR-3 | T-PERF-01, T-ANIM-01 |
| FR-4 | T-ANIM-03 |
| FR-5 | T-ANIM-05 |
| FR-6 | T-ANIM-07 |
| FR-7 | T-PERF-02, T-PERF-03, T-RIVER-01, T-RIVER-04 |
| FR-8 | T-RIVER-01 |
| FR-9 | T-RIVER-01 (críticos eager < 500ms) |
| FR-10 | T-RIVER-03 |
| FR-11 | T-RIVER-02 |
| FR-12 | T-RIVER-04, T-PERF-03 |
| FR-13 | T-NOTIF-02, T-NOTIF-06 |
| FR-14 | T-NOTIF-01, T-NOTIF-06 |
| FR-15 | T-NOTIF-03 |
| FR-16 | T-NOTIF-02 |
| FR-17 | T-NOTIF-05 |
| FR-18 | T-LEGAL-05, T-NOTIF-01, T-NOTIF-04 |
| FR-19 | T-LEGAL-03, T-LEGAL-05 |
| FR-20 | T-SKEL-01..T-SKEL-08 |
| FR-21 | T-SKEL-01 |
| FR-22 | T-SKEL-01, T-ANIM-07 |
| FR-23 | T-SKEL-02..T-SKEL-07 |
| FR-24 | T-SKEL-08 |
| FR-25 | T-SKEL-08 |

## Matriz SCR → Tareas

| SCR (Área) | Tareas |
|------------|--------|
| A-1 Catálogo | T-PERF-01, T-ANIM-02, T-SKEL-02, T-ANIM-04 |
| A-2 Progreso | T-PERF-01, T-ANIM-05, T-SKEL-04, T-SKEL-06 |
| A-3 Rutinas | T-PERF-01, T-ANIM-06, T-SKEL-02, T-ANIM-04 |
| A-4 Ficha ejercicio | T-PERF-01, T-ANIM-05, T-SKEL-03, T-ANIM-04 |
| A-5 Mapa muscular | T-PERF-01, T-ANIM-01, T-SKEL-05 |
| A-6 Live Workout | T-PERF-01, T-ANIM-03, T-ANIM-06, T-SKEL-06, T-SKEL-07, T-NOTIF-02, T-NOTIF-06 |
| A-7 Notificaciones | T-LEGAL-03, T-LEGAL-05, T-NOTIF-01..T-NOTIF-06 |
| A-8 Riverpod providers | T-PERF-02, T-PERF-03, T-RIVER-01..T-RIVER-04 |
| A-9 Skeletons | T-SKEL-01..T-SKEL-08 |
| A-10 Consentimientos | T-LEGAL-01..T-LEGAL-05 |

---

## Resumen de archivos nuevos/principales a crear

```
specs/023-v2.3.0-animaciones-rendimiento-sonido/
├── spec.md
├── plan.md
├── tasks.md
├── PERFORMANCE_BASELINE.md          (output T-PERF-01)
├── PROVIDER_AUDIT.md                (output T-PERF-02)
├── STARTUP_BASELINE.md              (output T-PERF-03)
├── INTEGRATION_RESULTS.md           (output T-CLOSE-01)

supabase/
├── migrations/
│   └── 20261208000000_user_consents.sql
└── functions/
    ├── upsert_user_consents/index.ts
    └── delete_account_and_data/index.ts

lib/
├── data/
│   ├── local/
│   │   ├── tables/user_consents.dart
│   │   └── app_database.dart (mod)
│   ├── repositories/
│   │   ├── consent_repository.dart
│   │   ├── consent_repository_impl.dart
│   │   └── notification_repository.dart (si aplica)
│   └── sync/
│       └── consent_sync.dart
├── domain/
│   ├── services/
│   │   ├── consent_service.dart
│   │   ├── notification_service.dart
│   │   ├── notification_service_impl.dart
│   │   ├── rest_notifier.dart (mod)
│   │   └── startup_metrics.dart
│   └── providers/
│       ├── consent_providers.dart
│       ├── notification_providers.dart
│       ├── muscle_path_cache_provider.dart
│       └── core_providers.dart (mod cacheTime)
├── ui/
│   ├── views/
│   │   ├── onboarding/
│   │   │   ├── onboarding_flow_view.dart
│   │   │   ├── terms_privacy_consent_view.dart
│   │   │   ├── notification_permission_view.dart
│   │   │   └── analytics_consent_view.dart
│   │   ├── settings/
│   │   │   ├── privacy_settings_view.dart (mod)
│   │   │   ├── health_data_consent_view.dart
│   │   │   ├── delete_account_view.dart
│   │   │   └── notifications_settings_view.dart
│   │   ├── catalog_view.dart (mod)
│   │   ├── progress_view.dart (mod)
│   │   ├── routine_list_view.dart (mod)
│   │   ├── routine_detail_view.dart (mod)
│   │   ├── exercise_info_view.dart (mod)
│   │   └── live_workout_view.dart (mod)
│   └── widgets/
│       ├── skeleton/
│       │   ├── skeleton_theme.dart
│       │   ├── skeleton_loader.dart
│       │   ├── skeleton_list.dart
│       │   ├── skeleton_grid.dart
│       │   ├── skeleton_card.dart
│       │   ├── skeleton_chart.dart
│       │   ├── skeleton_map.dart
│       │   ├── skeleton_table.dart
│       │   └── skeleton_live_workout.dart
│       ├── muscle_path_cache.dart
│       ├── muscle_fatigue_painter.dart (mod)
│       ├── muscle_map.dart (mod)
│       ├── rest_pill.dart (nuevo, extraído)
│       ├── view_toggle.dart (mod animación)
│       ├── animated_list_item.dart
│       ├── async_value_builder.dart
│       ├── onboarding/consent_checkbox.dart
│       └── settings/
│           ├── consent_toggle.dart
│           └── notification_toggle.dart
└── main.dart (mod ProviderLogger, PageTransitionsTheme, MediaQuery)

test/
├── domain/services/
│   ├── consent_service_test.dart
│   ├── notification_service_test.dart
│   ├── rest_notifier_consent_test.dart
│   ├── rest_notifier_fallback_test.dart
│   └── rest_notifier_integration_test.dart
├── data/repositories/consent_repository_test.dart
├── ui/
│   ├── views/
│   │   ├── onboarding/onboarding_flow_test.dart
│   │   └── settings/
│   │       ├── privacy_settings_test.dart
│   │       └── notifications_settings_test.dart
│   └── widgets/
│       ├── skeleton/
│       │   ├── skeleton_loader_test.dart
│       │   └── skeleton_table_test.dart
│       ├── muscle_map_perf_test.dart
│       ├── catalog_scroll_perf_test.dart
│       ├── rest_pill_animation_test.dart
│       ├── hero_navigation_test.dart
│       ├── animated_toggle_test.dart
│       ├── animated_list_perf_test.dart
│       ├── accessibility_reduced_motion_test.dart
│       └── views/*_skeleton_test.dart (varios)
├── integration_test/
│   ├── performance_baseline_test.dart
│   ├── startup_metrics_test.dart
│   ├── performance_full_test.dart
│   ├── startup_full_test.dart
│   ├── skeleton_full_test.dart
│   ├── notifications_e2e_test.dart
│   └── notifications_full_test.dart
└── core/logging/provider_logger_test.dart

tool/
├── performance_metrics.dart
└── provider_audit.dart
```

---

## Orden de ejecución recomendado

```
┌─ FASE 0 (Legal - BLOQUEANTE notificaciones)
│  ├─ T-LEGAL-01 → T-LEGAL-02 → T-LEGAL-03 → T-LEGAL-04 → T-LEGAL-05
│
├─ FASE 1 (Auditoría - puede paralelizarse)
│  ├─ T-PERF-01
│  ├─ T-PERF-02 → T-PERF-03
│
├─ FASE 2 (Riverpod - secuencial)
│  ├─ T-RIVER-01 → T-RIVER-02 → T-RIVER-03 → T-RIVER-04
│
├─ FASE 3 (Animaciones - secuencial por área, puede paralelizar áreas independientes)
│  ├─ T-ANIM-01 (Mapa)
│  ├─ T-ANIM-02 (Catálogo)
│  ├─ T-ANIM-03 (Fatiga pills)
│  ├─ T-ANIM-04 (Hero nav)
│  ├─ T-ANIM-05 (Toggles)
│  ├─ T-ANIM-06 (Listas)
│  └─ T-ANIM-07 (Reduced motion - tras 01-06 + T-SKEL-01)
│
├─ FASE 4 (Skeletons - secuencial componentes, integración final)
│  ├─ T-SKEL-01 → T-SKEL-02 → T-SKEL-03 → T-SKEL-04 → T-SKEL-05 → T-SKEL-06 → T-SKEL-07 → T-SKEL-08
│
├─ FASE 5 (Notificaciones - requiere FASE 0 completa)
│  ├─ T-NOTIF-01 → T-NOTIF-02 → T-NOTIF-03 → T-NOTIF-04 → T-NOTIF-05 → T-NOTIF-06
│
└─ FASE 6 (Cierre - secuencial)
   ├─ T-CLOSE-01 → T-CLOSE-02 → T-CLOSE-03 → T-CLOSE-04
```

**Bloqueos críticos**:
- FASE 5 **no inicia** hasta FASE 0 completa (consentimientos requeridos para notificaciones)
- T-ANIM-07 requiere T-SKEL-01 (shimmer reduced motion)
- T-CLOSE-01 requiere todas las fases 2-5 completadas

---

> **Nota para el implementador**: Cada tarea **debe cerrarse** con `flutter test` verde y `flutter analyze` 0 (AGENTS.md). Las tareas de `integration_test` requieren device físico/emulador con Google Play Services (Android) para notificaciones reales. Documentar métricas en los `.md` de output correspondientes.