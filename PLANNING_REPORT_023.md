# Planning Report — Spec 023 (v2.3.0)

**Slug:** `023-v2.3.0-animaciones-rendimiento-sonido`
**Fecha:** 2026-12-15
**Estado actual:** Fase 0 ✅, Fase 3 (T-ANIM-01 aprobada, 02-07 implementadas), Fase 4 ✅, Fase 5 ✅ (T-NOTIF-06 cerrada en device). **Fase 1 PARCIAL (solo T-PERF-02 planificada), Fase 2 PENDIENTE, Fase 6 PENDIENTE.**

---

## 🎯 Misión
Planificar **solo las tareas que NO requieren device físico** para completar la spec 023. Las tareas que requieren device (T-PERF-01, T-PERF-03, T-CLOSE-01) se marcan como **"diferir hasta device"**.

---

## 📋 Tareas a ejecutar AHORA (sin device)

### 1. T-PERF-02 — Auditoría Riverpod: listar providers, clasificar eager/lazy, medir init time
**FR:** FR-7, FR-8, FR-9 | **SCR:** A-8 | **D:** D-003
**Dependencias:** Ninguna (puede empezar ya)
**Archivos a tocar:**
- `tool/provider_audit.dart` (nuevo: script análisis estático + runtime con `ProviderLogger` en debug)
- `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/PROVIDER_AUDIT.md` (output)
- `lib/main.dart` (añadir `ProviderLogger` en debug)
- `lib/domain/providers/*.dart`, `lib/data/providers/*.dart` (lectura para auditoría)

**Criterios de aceptación (Given/When/Then):**
- **Given** código actual con providers en `lib/domain/providers/`, `lib/data/providers/`
- **When** se ejecuta auditoría (script + `ProviderLogger` en debug run)
- **Then** `PROVIDER_AUDIT.md` lista: provider ID, tipo, eager/lazy actual, init time (ms), dependientes, `cacheTime`/`staleTime` actual, clasificación propuesta (crítico/no crítico); `StartupMetrics` provider implementado y expone `providerInitMs` por provider.

---

### 2. T-RIVER-01 — Convertir providers no críticos a lazy (`autoDispose`)
**FR:** FR-8 | **SCR:** A-8 | **D:** D-003, plan.md tabla providers
**Dependencias:** T-PERF-02 (necesita clasificación del auditoría)
**Archivos a tocar:**
- `lib/domain/providers/catalog_providers.dart` (nuevo: `exerciseCatalogProvider`, `customExercisesProvider` → `autoDispose`)
- `lib/domain/providers/fatigue_providers.dart` (ya `autoDispose` — verificar)
- `lib/domain/providers/sync_providers.dart` (nuevo: `syncStatusProvider`, `workoutHistoryProvider` → `autoDispose`)
- `lib/domain/providers/template_providers.dart` (nuevo: `routineTemplatesProvider` → `autoDispose`)
- `lib/domain/providers/analytics_providers.dart` (nuevo: `analyticsProvider` → `autoDispose` + gate C-08)
- `lib/data/providers/` equivalentes (si existen)
- `test/domain/providers/*_lazy_test.dart` (nuevos)

**Criterios de aceptación (Given/When/Then):**
- **Given** providers marcados como no críticos en `PROVIDER_AUDIT.md`
- **When** se cambia a `FutureProvider.autoDispose` / `StreamProvider.autoDispose` con `initialValue: null` y se elimina `keepAlive: true` si existía
- **Then** providers no se inicializan al arranque (ver `ProviderLogger`); se crean bajo demanda al hacer `ref.watch`/`read`; se `.dispose()` tras `cacheTime` sin listeners; tests de integración verifican lazy load + recreate.

---

### 3. T-RIVER-02 — Configurar `cacheTime` / `staleTime` por provider
**FR:** FR-11 | **SCR:** A-8 | **D:** D-003, plan.md tabla providers
**Dependencias:** T-RIVER-01
**Archivos a tocar:**
- Mismos que T-RIVER-01 + `lib/domain/providers/core_providers.dart` (settingsProvider → 30min/10min)
- `test/domain/providers/cache_behavior_test.dart` (nuevo)

**Criterios de aceptación (Given/When/Then):**
- **Given** cada provider con configuración objetivo (ver plan.md tabla)
- **When** se accede a provider, se espera `staleTime`, se vuelve a acceder
- **Then** no hay refetch durante `staleTime`; tras `staleTime` + `cacheTime` sin listeners, provider se dispose; refetch solo si `stale` y hay listener; `settingsProvider` cache 30min/10min verificado.

---

### 4. T-RIVER-03 — Reemplazar `ref.watch` innecesarios por `ref.select` / `ref.listen`
**FR:** FR-10 | **SCR:** A-1..A-6 | **D:** D-003, plan.md §Optimizaciones rebuild
**Dependencias:** T-RIVER-01
**Archivos a tocar:**
- `lib/ui/views/catalog_view.dart` (select `catalog.length` en lugar de `watch(catalogProvider)`)
- `lib/ui/views/progress_view.dart` (select `fatigue.zones` para gráfico)
- `lib/ui/views/routine_list_view.dart` (select `routines` para lista)
- `lib/ui/views/exercise_info_view.dart` (select `kpis`, `history` por separado)
- `lib/ui/views/live_workout_view.dart` (select `restTimer` para pill, `fatigue` para mapa)
- `lib/ui/widgets/muscle_map.dart` (select `fatigueData` para painter)
- `test/ui/views/*_rebuild_test.dart` (nuevos, verificar rebuild count)

**Criterios de aceptación (Given/When/Then):**
- **Given** widget que hacía `ref.watch(provider)` recibiendo objeto completo
- **When** se cambia a `ref.select((p) => p.value.campoNecesario)` o `ref.listen` para side-effects
- **Then** widget solo rebuild cuando `campoNecesario` cambia (ver `ProviderLogger` / `flutter devtools` rebuild profiler); conteo rebuilds reducido ≥ 50% en scroll/navegación típica; 0 regresiones funcionales.

---

### 5. T-RIVER-04 — `ProviderLogger` en debug + `RiverpodDevTools` + memory leak check
**FR:** FR-12 | **SCR:** A-8 | **D:** D-003
**Dependencias:** T-RIVER-01
**Archivos a tocar:**
- `lib/main.dart` (observers: `[ProviderLogger()]` solo `kDebugMode`)
- `lib/core/logging/provider_logger.dart` (nuevo)
- `test/core/logging/provider_logger_test.dart` (nuevo)

**Criterios de aceptación (Given/When/Then):**
- **Given** app en `flutter run --debug`
- **When** se navega por todas las pantallas, se abren/cierran providers lazy
- **Then** consola muestra: `[ProviderLogger] CREATE providerId`, `[ProviderLogger] DISPOSE providerId`, `[ProviderLogger] INIT_MS providerId: Xms`; 0 providers "leaked" (creados sin dispose tras navegar away); `RiverpodDevTools` conectable y muestra grafo providers.

---

## ⏸️ Tareas que REQUIEREN DEVICE — Diferir hasta device

| Tarea | Motivo | Bloquea |
|-------|--------|---------|
| **T-PERF-01** | Medir FPS real en 6 áreas (A-1..A-6) en 3 Android + 3 iOS con `PerformanceOverlay`, `flutter drive --profile`, `FrameTimingSummarizer` | T-PERF-03, T-CLOSE-01 |
| **T-PERF-03** | Medición cold start real (10 runs, app killed entre runs) con `StartupMetrics` en device | T-CLOSE-01 |
| **T-CLOSE-01** | Suite `integration_test` completa: animaciones (6 áreas), arranque (20 runs), notificaciones (4 casos), skeletons (6 áreas) — todo en device farm | T-CLOSE-02, T-CLOSE-03, T-CLOSE-04 |

> **Nota:** T-ANIM-01..07 y T-SKEL-01..08 ya están **implementadas y verificadas en local** (tests verdes, analyze 0). Falta solo la medición de rendimiento real en device (p95 fps, jank, TTI) que hará T-PERF-01/T-PERF-03/T-CLOSE-01.

---

## ❓ Preguntas bloqueantes mínimas

### Q-RIVER-01: Clasificación de providers críticos vs no críticos
El `plan.md` (líneas 68-90) define una tabla de providers críticos y no críticos. **¿Confirma esta clasificación o hay ajustes?**

| Provider | Tipo actual | Clasificación plan.md | ¿Correcto? |
|----------|-------------|----------------------|------------|
| `authStateProvider` | StreamProvider | Crítico (eager) | ☐ Sí / ☐ No |
| `currentUserIdProvider` | Provider | Crítico (eager) | ☐ Sí / ☐ No |
| `localDatabaseProvider` | Provider | Crítico (eager) | ☐ Sí / ☐ No |
| `themeProvider` | NotifierProvider | Crítico (eager) | ☐ Sí / ☐ No |
| `settingsProvider` | FutureProvider | Crítico (eager, 30min/10min) | ☐ Sí / ☐ No |
| `startupMetricsProvider` | Provider | Crítico (eager) | ☐ Sí / ☐ No |
| `exerciseCatalogProvider` | **No existe aún** | No crítico (lazy, 10min/5min) | ☐ Crear / ☐ Distinto |
| `customExercisesProvider` | **No existe aún** | No crítico (lazy, 5min/2min) | ☐ Crear / ☐ Distinto |
| `fatigueHistoryProvider` | StreamProvider.autoDispose ✅ | No crítico (lazy, 5min/2min) | ☐ Sí / ☐ No |
| `workoutHistoryProvider` | **No existe aún** | No crítico (lazy, 2min/1min) | ☐ Crear / ☐ Distinto |
| `syncStatusProvider` | **No existe aún** | No crítico (lazy, 30s/10s) | ☐ Crear / ☐ Distinto |
| `analyticsProvider` | **No existe aún** | No crítico (lazy, gate C-08) | ☐ Crear / ☐ Distinto |
| `routineTemplatesProvider` | **No existe aún** | No crítico (lazy, 10min/5min) | ☐ Crear / ☐ Distinto |

> **Acción requerida:** Responda "Sí" a todos o indique cambios. Esto desbloquea T-PERF-02 (auditoría) y T-RIVER-01 (implementación).

### Q-RIVER-02: Providers en `lib/data/providers/`
El plan.md menciona "equivalentes data layer providers". **¿Existen providers en `lib/data/providers/`?** (Actualmente no hay archivos allí según glob). Si no existen, T-RIVER-01 solo toca `lib/domain/providers/`.

### Q-RIVER-03: `riverpod` ya en `pubspec.yaml` ^2.6.1 — ¿confirmado?
AGENTS.md §2 lista `riverpod: ^2.6.1` y `flutter_riverpod: ^2.6.1` como añadidos en spec 023 (T-RIVER-01 pendiente de migración). **¿Está ya en `pubspec.yaml`?** (Verificar antes de tocar código).

---

## 📝 Actualizaciones de documentación (honestidad de estado)

### `memory.md` — Entrada a añadir
```markdown
### Planificación Fase 1/2 (2026-12-15)
- **Tareas SIN device planificadas**: T-PERF-02, T-RIVER-01..04
- **Tareas CON device diferidas**: T-PERF-01, T-PERF-03, T-CLOSE-01
- **Estado honesto**: Fase 1 PARCIAL (02 planificada, 01/03 diferidas), Fase 2 planificada completa
- **Preguntas bloqueantes**: Q-RIVER-01 (clasificación providers), Q-RIVER-02 (data providers), Q-RIVER-03 (riverpod en pubspec)
```

### `tasks.md` — Cambios de estado
- T-PERF-01: `Estado: DIFERIDA HASTA DEVICE`
- T-PERF-02: `Estado: PLANIFICADA (lista para empezar)`
- T-PERF-03: `Estado: DIFERIDA HASTA DEVICE`
- T-RIVER-01..04: `Estado: PLANIFICADAS (esperan Q-RIVER-01)`
- T-CLOSE-01: `Estado: DIFERIDA HASTA DEVICE`

### `plan.md` — Actualizar fase 1/2
- Fase 1: Marcar T-PERF-01/03 como "require device"
- Fase 2: Confirmar dependencia T-PERF-02 → T-RIVER-01

---

## 📁 Archivos que se generarán/modificarán en esta planificación

### Nuevos (implementación)
```
tool/provider_audit.dart
lib/core/logging/provider_logger.dart
lib/domain/providers/catalog_providers.dart
lib/domain/providers/sync_providers.dart
lib/domain/providers/template_providers.dart
lib/domain/providers/analytics_providers.dart
test/domain/providers/*_lazy_test.dart
test/domain/providers/cache_behavior_test.dart
test/ui/views/*_rebuild_test.dart
test/core/logging/provider_logger_test.dart
docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/PROVIDER_AUDIT.md
```

### Existentes (modificación)
```
lib/main.dart                    ← ProviderLogger en debug
lib/domain/providers/core_providers.dart  ← settingsProvider cacheTime
lib/domain/providers/fatigue_providers.dart  ← ya autoDispose (verificar)
lib/ui/views/catalog_view.dart
lib/ui/views/progress_view.dart
lib/ui/views/routine_list_view.dart
lib/ui/views/exercise_info_view.dart
lib/ui/views/live_workout_view.dart
lib/ui/widgets/muscle_map.dart
```

### Documentación (actualización estado)
```
memory.md
docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/tasks.md
docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/plan.md
```

---

## ✅ Próximos pasos

1. **Usuario responde Q-RIVER-01, Q-RIVER-02, Q-RIVER-03**
2. **Ejecutar T-PERF-02** (auditoría + `ProviderLogger` + `PROVIDER_AUDIT.md`)
3. **Ejecutar T-RIVER-01..04** en secuencia
4. **Usuario entrega device** → T-PERF-01, T-PERF-03, T-CLOSE-01

---

> **Nota importante:** Esta planificación **no ejecuta tests ni código**. Solo delimita tareas, criterios, dependencias y preguntas. La implementación la hará el agente `implementador` cuando se le entregue esta planificación.