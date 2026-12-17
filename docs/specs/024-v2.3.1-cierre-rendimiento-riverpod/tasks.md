# Tasks 024 — v2.3.1: Cierre Rendimiento + Riverpod + E2E Device Farm

## Convenciones
- **T-xxx**: ID tarea (secuencial en esta spec)
- **FR-xxx**: Requisito funcional (spec.md)
- **SCR-xxx**: Área UI (spec.md tabla A-xxx)
- **Criterios**: Formato **Given / When / Then**
- **Dependencias**: Tareas que deben completarse antes (en esta spec o spec 023)
- **Archivos**: Rutas principales (no exhaustivo)

---

## FASE 1 — Auditoría Real en Dispositivo

### T-PERF-01 — Medición FPS real 6 áreas en 6 dispositivos
**FR**: FR-1, FR-2, FR-3 | **SCR**: A-1..A-6 | **Dep**: Spec 023 T-ANIM-07, T-SKEL-08, dispositivos ADB WiFi
**Archivos**: `integration_test/performance_full_test.dart` (actualizar), `tool/performance_metrics.dart`, `PERFORMANCE_BASELINE.md` (output)

**Criterios**:
- **Given** 3 dispositivos Android (API 34+) + 3 iOS conectados via ADB WiFi
- **When** se ejecuta `integration_test/performance_full_test.dart` que navega y hace scroll en: Catálogo, Progreso, Rutinas, Ficha, Mapa, Live Workout (10 runs c/u)
- **Then** se genera `PERFORMANCE_BASELINE.md` con: p50/p95 fps por área, frame build time p95 (ms), jank frames %, memoria; **p95 ≥ 55fps** en las 6 áreas

---

### T-PERF-02 — Auditoría Riverpod completa con ProviderLogger
**FR**: FR-7, FR-8, FR-9, FR-12 | **SCR**: A-8 | **Dep**: T-RIVER-04 (ProviderLogger implementado, puede paralelo)
**Archivos**: `tool/provider_audit.dart`, `PROVIDER_AUDIT.md` (output), `main.dart` (ProviderLogger debug)

**Criterios**:
- **Given** código actual con providers en `domain/providers/`, `data/providers/`, ProviderLogger activo en debug
- **When** se ejecuta auditoría (script + `flutter run --debug` navegando todas las pantallas)
- **Then** `PROVIDER_AUDIT.md` lista: provider ID, tipo, eager/lazy real, init time (ms) medido, dependientes, cacheTime/staleTime actual, clasificación propuesta (crítico/no crítico); `StartupMetrics.providerInitMs` expuesto por provider

---

### T-PERF-03 — Medición cold start real 10 runs
**FR**: FR-7, FR-12 | **SCR**: A-8 | **Dep**: T-PERF-02, `StartupMetrics` provider (ya implementado spec 023 T-ANIM-01)
**Archivos**: `integration_test/startup_full_test.dart` (actualizar), `STARTUP_BASELINE.md` (output)

**Criterios**:
- **Given** `StartupMetrics` registrado en `ProviderScope`, app compilada `profile`
- **When** se ejecuta `integration_test/startup_full_test.dart` (10 cold starts, app killed entre runs) en device representativo
- **Then** `STARTUP_BASELINE.md` con: media/p95/p99 `timeToInteractiveMs`, `firstFrameMs`, desglose `providerInitMs` por provider crítico; **p95 < 2000ms** documentado

---

## FASE 2 — Riverpod Gradual

### T-RIVER-01 — Providers no-críticos → lazy (autoDispose)
**FR**: FR-8, FR-9 | **SCR**: A-8 | **Dep**: T-PERF-02 (auditoría completada)
**Archivos**: `catalog_providers.dart`, `fatigue_providers.dart`, `sync_providers.dart`, `template_providers.dart`, `analytics_providers.dart`, `data/providers/` equivalentes, `test/domain/providers/*_lazy_test.dart`

**Criterios**:
- **Given** providers marcados no-críticos en `PROVIDER_AUDIT.md`
- **When** se cambia a `FutureProvider.autoDispose` / `StreamProvider.autoDispose` con `initialValue: null`, se elimina `keepAlive: true`
- **Then** providers no se inicializan en arranque (ProviderLogger); se crean bajo demanda al `ref.watch`/`read`; se dispose tras `cacheTime` sin listeners; tests verifican lazy load + recreate

---

### T-RIVER-02 — Configurar cacheTime / staleTime por provider
**FR**: FR-11 | **SCR**: A-8 | **Dep**: T-RIVER-01
**Archivos**: Mismos que T-RIVER-01 + `core_providers.dart` (settings → 30min/10min), `test/domain/providers/cache_behavior_test.dart`

**Criterios**:
- **Given** cada provider con configuración objetivo (ver tabla plan.md spec 023)
- **When** se accede a provider, se espera `staleTime`, se vuelve a acceder
- **Then** no hay refetch durante `staleTime`; tras `staleTime` + `cacheTime` sin listeners, provider se dispose; refetch solo si `stale` y hay listener; `settingsProvider` cache 30min/10min verificado

---

### T-RIVER-03 — Reemplazar ref.watch innecesarios por ref.select / ref.listen
**FR**: FR-10 | **SCR**: A-1..A-6 | **Dep**: T-RIVER-01
**Archivos**: `catalog_view.dart`, `progress_view.dart`, `routine_list_view.dart`, `exercise_info_view.dart`, `live_workout_view.dart`, `muscle_map.dart`, `test/ui/views/*_rebuild_test.dart`

**Criterios**:
- **Given** widget que hacía `ref.watch(provider)` recibiendo objeto completo
- **When** se cambia a `ref.select((p) => p.value.campoNecesario)` o `ref.listen` para side-effects
- **Then** widget solo rebuild cuando `campoNecesario` cambia (ProviderLogger / DevTools rebuild profiler); conteo rebuilds reducido ≥ 50% en scroll/navegación típica; 0 regresiones funcionales

---

### T-RIVER-04 — ProviderLogger + RiverpodDevTools + Memory Leak Check
**FR**: FR-12 | **SCR**: A-8 | **Dep**: Ninguna (puede paralelo con T-PERF-02)
**Archivos**: `main.dart` (observers: [ProviderLogger()] en kDebugMode), `core/logging/provider_logger.dart`, `test/core/logging/provider_logger_test.dart`

**Criterios**:
- **Given** app en `flutter run --debug`
- **When** se navega por todas las pantallas, se abren/cierran providers lazy
- **Then** consola muestra: `[ProviderLogger] CREATE providerId`, `[ProviderLogger] DISPOSE providerId`, `[ProviderLogger] INIT_MS providerId: Xms`; **0 providers "leaked"** (creados sin dispose tras navegar away); `RiverpodDevTools` conectable y muestra grafo providers

---

## FASE 3 — Cierre Real

### T-CLOSE-01 — Suite E2E device farm completa
**FR**: Todos + RNF-6 | **SCR**: A-1..A-10 | **Dep**: T-PERF-01, T-PERF-03, T-RIVER-04, Spec 023 T-ANIM-07, T-SKEL-08, T-NOTIF-06
**Archivos**: `integration_test/performance_full_test.dart`, `integration_test/startup_full_test.dart`, `integration_test/skeleton_full_test.dart`, `integration_test/notifications_full_test.dart`, `INTEGRATION_RESULTS.md` (output)

**Criterios**:
- **Given** suite completa en 3 Android + 3 iOS locales ADB WiFi (o device farm)
- **When** `flutter test integration_test/` completa en todos los devices
- **Then** **TODOS** tests verdes; métricas reales: p95 fps ≥ 55 en 6 áreas, TTI p95 < 2000ms, skeletons 1:1 geometry verificado device, notificaciones 4/4 casos; `INTEGRATION_RESULTS.md` generado con **evidencias reales** (no placeholders)

---

### T-CLOSE-02 — flutter test completo + analyze 0 + coverage ≥ 80%
**FR**: RNF-5, RNF-9 | **SCR**: Todos | **Dep**: T-CLOSE-01
**Archivos**: Todo el repo

**Criterios**:
- **Given** repo con todos los cambios de specs 023+024
- **When** `flutter test --coverage` (excluyendo suites preexistentes con timeout) y `flutter analyze --no-fatal-infos`
- **Then** **0 fallos, 0 errores, 0 warnings** en analyze; **coverage ≥ 80%** en código nuevo (domain/services, ui/widgets/skeleton, providers); 0 regresiones specs 001–022

---

### T-CLOSE-03 — Actualizar docs: README.md specs, memory.md, AGENTS.md v2.3.1
**FR**: RNF-10 | **SCR**: Docs | **Dep**: T-CLOSE-02
**Archivos**: `docs/specs/README.md` (fila 024), `memory.md` (entrada final 024), `AGENTS.md` (versión 2.3.1), `pubspec.yaml` (version: 2.3.1)

**Criterios**:
- **Given** specs 023+024 completadas y verificadas
- **When** se actualizan docs
- **Then** `docs/specs/README.md` tiene fila 024 con slug, estado COMPLETADO, fecha; `memory.md` entrada final 024 con tareas, métricas reales, decisiones; `AGENTS.md` versión 2.3.1 confirmada; `pubspec.yaml` version: 2.3.1

---

### T-CLOSE-04 — Revisión final independiente (agente revisor)
**FR**: Todos | **SCR**: Todos | **Dep**: T-CLOSE-03
**Archivos**: `docs/specs/024-v2.3.1-cierre-rendimiento-riverpod/` (spec.md, plan.md, tasks.md), `memory.md`

**Criterios**:
- **Given** implementador marca spec 024 como completada
- **When** agente `revisor` ejecuta revisión en solo lectura contra spec + memory.md
- **Then** emite **APROBADO** (cumple todos FR, RNF, criterios, tests verdes, docs al día, métricas reales) o **RECHAZADO** con lista bloqueantes; si APROBADO → spec 024 CERRADA

---

## Matriz Trazabilidad FR → Tareas 024

| FR | Tareas 024 principales |
|----|------------------------|
| FR-1 | T-PERF-01, T-CLOSE-01 |
| FR-2 | T-PERF-01, T-CLOSE-01 |
| FR-3 | T-PERF-01, T-CLOSE-01 |
| FR-7 | T-PERF-02, T-PERF-03, T-RIVER-01, T-RIVER-04, T-CLOSE-01 |
| FR-8 | T-RIVER-01 |
| FR-9 | T-RIVER-01 |
| FR-10 | T-RIVER-03 |
| FR-11 | T-RIVER-02 |
| FR-12 | T-PERF-02, T-PERF-03, T-RIVER-04 |
| FR-24 | T-CLOSE-01 |
| RNF-6 | T-PERF-01, T-CLOSE-01 |

## Matriz SCR → Tareas 024

| SCR | Tareas 024 |
|-----|------------|
| A-1 Catálogo | T-PERF-01, T-RIVER-01, T-RIVER-03, T-CLOSE-01 |
| A-2 Progreso | T-PERF-01, T-RIVER-03, T-CLOSE-01 |
| A-3 Rutinas | T-PERF-01, T-RIVER-03, T-CLOSE-01 |
| A-4 Ficha ejercicio | T-PERF-01, T-RIVER-03, T-CLOSE-01 |
| A-5 Mapa muscular | T-PERF-01, T-RIVER-03, T-CLOSE-01 |
| A-6 Live Workout | T-PERF-01, T-RIVER-03, T-CLOSE-01 |
| A-7 Notificaciones | T-CLOSE-01 |
| A-8 Riverpod providers | T-PERF-02, T-PERF-03, T-RIVER-01..04 |
| A-9 Skeletons | T-CLOSE-01 |
| A-10 Consentimientos | (completado spec 023) |

## Orden de Ejecución Recomendado

```
T-PERF-01
  ↓
T-PERF-02 ←→ T-RIVER-04 (paralelo)
  ↓
T-PERF-03
  ↓
T-RIVER-01 → T-RIVER-02 → T-RIVER-03
  ↓
T-CLOSE-01 → T-CLOSE-02 → T-CLOSE-03 → T-CLOSE-04
```