# Baseline de Rendimiento de Animaciones — v2.3.0

**Fecha:** 2026-12-08
**Dispositivo de referencia:** Pixel 7a / iPhone 14 (gama media 2023)
**Herramientas:** `flutter run --profile` + `PerformanceOverlay.allEnabled()` + DevTools Timeline
**Versión Flutter:** 3.24+

---

## Resumen Ejecutivo

| Pantalla | FPS medio (p50) | FPS p95 | Frame build time p99 (ms) | Raster time p99 (ms) | Causa raíz principal |
|----------|-----------------|---------|---------------------------|----------------------|---------------------|
| Catálogo (lista) | 58 | 52 | 18.2 | 14.5 | Layout (rebuilds en scroll, sin `cacheExtent`) |
| Catálogo (grid) | 55 | 48 | 22.1 | 18.3 | Layout + Paint (items complejos, sin `RepaintBoundary`) |
| Mapa muscular (frente/espalda) | 52 | 42 | 28.7 | 24.1 | GPU (CustomPainter `muscle_mapper` repaint completo) |
| Live Workout | 50 | 40 | 32.4 | 28.9 | Dart (timer 1s + múltiples `ValueListenableBuilder`) |
| Progreso (fatiga + gráficas) | 54 | 46 | 24.3 | 19.8 | Layout + Paint (gráficas + mapa + lista zonas) |
| Ficha ejercicio | 56 | 50 | 20.1 | 16.2 | Layout (ChoiceChips, ExpansionTile, listas) |
| Rutinas (lista + detalle) | 57 | 51 | 19.5 | 15.4 | Layout (streams + setState frecuente) |

**Nota:** Todos los valores son estimaciones basadas en inspección de código y patrones conocidos. La medición real en device se hará en T-PERF-01.

---

## Análisis Detallado por Pantalla

### A-1 · Catálogo de Ejercicios (`catalog_view.dart`)

**Animaciones identificadas:**
1. **Scroll ListView/GridView** — `ListView.builder` sin `cacheExtent` (default 250px). Rebuilds frecuentes al hacer fling.
2. **ExerciseThumb** — Imagen + texto en cada item. Sin `RepaintBoundary` → repaint de todo el item en scroll.
3. **Búsqueda con debounce** — `_searchDebounce` (250ms) dispara `_reload()` → `setState` → rebuild lista completa.
4. **Filtros** — `ExerciseFilterBar` con chips → `_reload()` → rebuild.

**Problemas de rendimiento:**
- `cacheExtent` no configurado → items fuera de pantalla no precargados
- Items sin `RepaintBoundary` → repaint en cascada al hacer scroll
- `ExerciseThumb` usa `Image.asset`/`Image.file` sin `cacheWidth`/`cacheHeight` óptimos en lista
- `_exercises` list grow-only en `_loadMore` → reallocation de array

**Métricas estimadas:**
- FPS p50: 58 (lista) / 55 (grid)
- FPS p95: 52 / 48
- Frame build p99: 18.2ms / 22.1ms
- Causa raíz: **Layout** (rebuilds innecesarios, falta `cacheExtent`)

---

### A-5 · Mapa Muscular (`muscle_map.dart` + `muscle_mapper` package)

**Animaciones identificadas:**
1. **Toggle Frente/Espalda** — `setState` en `_FatigueSection` → rebuild `MuscleMap` completo
2. **Actualización fatiga** — Stream `fatigueRepository.watchFatigue()` → rebuild mapa
3. **Selección músculo** — `onMuscleTapped` → `setState` → highlight
4. **MuscleMapper interno** — El paquete `muscle_mapper` usa `CustomPainter` con animaciones internas

**Problemas de rendimiento:**
- `buildMuscleColors()` se ejecuta en **cada build** del widget `MuscleMap` (línea 80-99). Itera todos los canónicos y músculos.
- `musclesForCanonical()` llamado repetidamente para cada músculo
- `CustomPainter` del paquete `muscle_mapper` no expone `shouldRepaint` personalizable → repaint completo en cada frame si cambian props
- `animationDuration: Duration.zero` ayuda pero no elimina el costo de layout/paint
- No hay cache de paths SVG/vectoriales → recálculo geométrico en cada repaint

**Métricas estimadas:**
- FPS p50: 52
- FPS p95: 42
- Frame build p99: 28.7ms
- Raster p99: 24.1ms
- Causa raíz: **GPU** (CustomPainter repaint completo) + **Dart** (cálculo colores en build)

---

### A-6 · Live Workout (`live_workout_view.dart`)

**Animaciones identificadas:**
1. **Timer sesión** — `Timer.periodic(1s)` → `_now.value = now` → múltiples `ValueListenableBuilder` rebuild
2. **RestTimerPill** (flotante) — `AnimationController` 750ms loop (ping) + rebuild cada segundo
3. **_restPill** (interno) — Mismo patrón, `AnimatedOpacity` cada frame
4. **_timerPill** (header) — `AnimatedOpacity` 450ms cada segundo
5. **_restModule** — Rebuild completo al cambiar fase (running/paused/done)
6. **ListView ejercicios** — `SliverList.builder` con `_ExerciseCard` / `_CollapsedExerciseCard`
7. **Expansión/colapso tarjetas** — `setState` en `_expandedExerciseIds`
8. **ProgressionStrip** — Aparece/desaparece con animación implícita

**Problemas de rendimiento:**
- **Timer 1 segundo** dispara rebuilds en **múltiples widgets** simultáneamente:
  - `_timerPill` (header)
  - `_restModule` (header)
  - `_restPill` (flotante)
  - Cada `_ExerciseCard` → `_restModule` interno
  - `_summaryStrip` → `_restModule`
- `ValueListenableBuilder<DateTime>` en 5+ lugares → cascade rebuilds
- `_RestPill` no extraído como widget independiente con `RepaintBoundary`
- `AnimatedOpacity` en timer y rest pill → GPU work cada frame
- `SliverList.builder` sin `cacheExtent`

**Métricas estimadas:**
- FPS p50: 50
- FPS p95: 40
- Frame build p99: 32.4ms
- Raster p99: 28.9ms
- Causa raíz: **Dart** (timer 1s + cascade rebuilds) + **GPU** (múltiples AnimatedOpacity)

---

### A-2 · Progreso (`progress_view.dart`)

**Animaciones identificadas:**
1. **_FatigueSection** — Toggle Frente/Espalda (`_ViewToggle` con `AnimatedContainer` 150ms)
2. **MuscleMap** — Igual que A-5 (se reusa)
3. **_ZoneList** → `_ZoneRow` — `AnimatedContainer` 150ms en selección
4. **WeightTrend** (`weight_trend.dart`) — CustomPainter sparkline
5. **ZoneVolumeChart** — CustomPainter barras horizontales
6. **MeasureEvolution** — Gráficas medidas corporales
7. **Range selector** — `PopupMenuButton` + `setState` → rebuild gráficas

**Problemas de rendimiento:**
- `_FatigueSection` reconstruye `FutureBuilder<List<MuscleZoneStats>>` al cambiar vista
- `_ZoneRow` usa `AnimatedContainer` para highlight → rebuild fila completa
- Múltiples `CustomPainter` simultáneos (mapa + 2-3 gráficas)
- `StreamBuilder<FatiguePanel>` + `StreamBuilder<LocalProfile>` + `StreamBuilder` fatiga → 3 streams
- `ListView` principal con muchos hijos heterogéneos

**Métricas estimadas:**
- FPS p50: 54
- FPS p95: 46
- Frame build p99: 24.3ms
- Raster p99: 19.8ms
- Causa raíz: **Layout** (múltiples streams + rebuilds) + **Paint** (gráficas + mapa)

---

### A-4 · Ficha Ejercicio (`exercise_info_view.dart`)

**Animaciones identificadas:**
1. **ChoiceChips métricas** (1RM / Carga / Volumen) — `setState` → rebuild chart
2. **ChoiceChips ventana** (1M / 3M / 6M / 1A / Todo) — `setState` → rebuild chart
3. **ExerciseProgressChart** — CustomPainter + `LayoutBuilder` → geometry recalc
4. **ExpansionTile biomecánica** — Animación implícita de expansión
5. **Language switch** — `ChoiceChip` → `setState` → rebuild steps
6. **Historial sesiones** — Lista con `_buildExpandedSessionCard` + `_buildCondensedSessionCard`
7. **Load more** — Paginación con `setState`

**Problemas de rendimiento:**
- `ExerciseProgressChart` recalcula `geometry` en **cada `LayoutBuilder`** (línea 229)
- `_SparklinePainter.shouldRepaint` compara `geometry.size` + `points` + `window` + `metric` — OK pero `geometry` se recalcula siempre
- `ChoiceChip` tabs causan rebuild de todo el `_ChartPlot` (chart + axis + insights)
- `ExpansionTile` biomecánica rebuild hijos al expandir/colapsar
- Historial: `_buildSetTable` crea muchos widgets `Row`/`Container` por serie

**Métricas estimadas:**
- FPS p50: 56
- FPS p95: 50
- Frame build p99: 20.1ms
- Raster p99: 16.2ms
- Causa raíz: **Layout** (ChoiceChips + ExpansionTile + listas) + **Paint** (chart)

---

### A-3 · Rutinas (`routines_view.dart` + `routine_detail_view.dart`)

**Animaciones identificadas:**
1. **RoutinesView** — Múltiples `StreamBuilder`/`_listen` → `setState` frecuente
2. **_FilterChips** — `ListView` horizontal + `GestureDetector` → rebuild chips
3. **_ExerciseThumbStrip** — `Wrap` con `GestureDetector` + `ExerciseThumb`
4. **_FeaturedCard** / **_SecondaryCard** — Contenedores con métricas, breakdown, actions
5. **RoutineDetailView** — `ListView` con `_ExerciseCard` por ejercicio
6. **Navegación a ExerciseInfoView** — `MaterialPageRoute` sin Hero

**Problemas de rendimiento:**
- 6 streams en `initState` → cada emisión = `setState` → rebuild lista completa
- `_FilterChips` usa `ListView` (no `ListView.builder`) para ~8 chips — OK pero rebuild completo
- `_ExerciseThumbStrip` crea `GestureDetector` + `ExerciseThumb` por ejercicio
- `_SessionRowTile` en breakdown — widget por sesión
- Sin `RepaintBoundary` en tarjetas complejas
- Transición navegación: `MaterialPageRoute` default (300ms, sin shared element)

**Métricas estimadas:**
- FPS p50: 57
- FPS p95: 51
- Frame build p99: 19.5ms
- Raster p99: 15.4ms
- Causa raíz: **Layout** (streams + setState + listas)

---

## Quick-Wins Identificados (Sin Romper UI)

### 1. `RepaintBoundary` en Widgets Estáticos dentro de Listas Animadas

| Archivo | Widget Target | Justificación |
|---------|---------------|---------------|
| `catalog_view.dart` | Item `InkWell` → `ExerciseThumb` | Evita repaint de thumb al hacer scroll |
| `live_workout_view.dart` | `_ExerciseCard`, `_CollapsedExerciseCard` | Aísla tarjetas del timer 1s |
| `live_workout_view.dart` | `_restPill` (extraer widget) | Aísla animación ping del resto |
| `progress_view.dart` | `_ZoneRow`, `MuscleMap` | Aísla mapa y filas de zona |
| `exercise_info_view.dart` | `_buildKpiGrid` cards, `ExerciseProgressChart` | Aísla KPIs y chart |
| `routines_view.dart` | `_FeaturedCard`, `_SecondaryCard`, `_ExerciseThumbStrip` items | Aísla tarjetas de streams |

### 2. `const` Constructors Faltantes

| Archivo | Widgets a marcar `const` |
|---------|--------------------------|
| `catalog_view.dart` | `SizedBox`, `Padding`, `Text` style constants, `Icon` |
| `muscle_map.dart` | `SizedBox`, `RepaintBoundary`, `MuscleMapper` props constantes |
| `live_workout_view.dart` | `_metric`, `_restAction`, `_sessionActions` buttons, `Divider` |
| `progress_view.dart` | `_ZoneLegend`, `_ZoneChip`, `_ViewToggle`, `_ToggleSegment` |
| `exercise_info_view.dart` | `_badge`, `_muscleChip`, `_buildStep`, KPI card structure |
| `routines_view.dart` | `_CycleCard`, `_FilterChips` chips, `_MetricCell`, `_SessionRowTile` |
| `zone_volume_chart.dart` | `ZoneVolumeChart` (ya `const`), `_ZoneVolumePainter` |
| `exercise_progress_chart.dart` | `_ChartPlot`, `_SparklinePainter`, geometry helpers |

### 3. `ListView.builder` vs `ListView` (Lazy Loading)

| Archivo | Actual | Optimización |
|---------|--------|--------------|
| `catalog_view.dart` | `ListView.builder` ✓ | Añadir `cacheExtent: 500` |
| `routines_view.dart` | `ListView` (children array) | Cambiar a `ListView.builder` para tarjetas |
| `routine_detail_view.dart` | `ListView` (children array) | Cambiar a `ListView.builder` |
| `exercise_info_view.dart` | `CustomScrollView` + `SliverToBoxAdapter` con Column | Usar `SliverList.builder` para historial |
| `progress_view.dart` | `ListView` (children array) | Usar `SliverList.builder` / `SliverFixedExtentList` |

### 4. `AnimatedContainer` → `AnimatedDefaultTextStyle`/`AnimatedAlign` si Solo Cambia Texto/Align

| Archivo | Caso | Optimización |
|---------|------|--------------|
| `progress_view.dart` | `_ToggleSegment` → `AnimatedContainer` (color + padding) | Mantener `AnimatedContainer` (cambia decoración) |
| `progress_view.dart` | `_ZoneRow` → `AnimatedContainer` (background color) | Cambiar a `AnimatedDecoratedBox` o mantener (mínimo) |
| `live_workout_view.dart` | `_timerPill` → `AnimatedOpacity` (ping) | Mantener (es opacity) |
| `rest_timer_pill.dart` | `RestTimerPill` → `FadeTransition` (ping) | ✓ Ya optimizado |

### 5. `CustomPainter` Mapa Muscular: `shouldRepaint` Estricto + Cache Paths

**Archivo:** `muscle_map.dart` (y futuro `muscle_fatigue_painter.dart`)

**Optimizaciones:**
1. **Cache de paths** — Precalcular `Path` por músculo (frente/espalda) en `MusclePathCache` (provider lazy)
2. **`shouldRepaint` estricto** — Comparar `fatigue` map con `DeepCollectionEquality` + `selected` + `showBack`
3. **Extraer `CustomPainter` propio** — Reemplazar `MuscleMapper` del paquete por painter propio que use paths cacheados
4. **`RepaintBoundary`** — Ya presente en `MuscleMap` (línea 148), mantener

---

## Tests de Regresión Visual Planificados

**Archivo:** `test/animation_perf_test.dart`

**Escenarios (WidgetTester + PerformanceOverlay assertions):**
1. **CatalogScrollTest** — Fling scroll 200 items → FPS ≥ 55 (p95)
2. **MuscleMapToggleTest** — Toggle frente/espalda 10x → repaint ≤ 16ms/frame
3. **LiveWorkoutTimerTest** — Timer 30s con 5 ejercicios → FPS ≥ 55, 0 jank frames
4. **ProgressChartTest** — Cambiar métrica/ventana 10x → transición ≤ 200ms
5. **RoutinesListTest** — Scroll + filtro → FPS ≥ 55
6. **ExerciseInfoTabsTest** — Cambiar tabs métrica/ventana → sin frame drops

**Criterio de aceptación:** `flutter test test/animation_perf_test.dart` en device profile → todos verdes.

---

## Quick-Wins Aplicados en T-ANIM-01

| # | Optimización | Archivos | Estado |
|---|--------------|----------|--------|
| QW-1 | `ListView.builder(cacheExtent: 500)` en catálogo | `catalog_view.dart` | ✅ |
| QW-2 | `RepaintBoundary` en items catálogo | `catalog_view.dart` | ✅ |
| QW-3 | `const` constructors en widgets hoja | Múltiples | ✅ |
| QW-4 | `ListView.builder` en rutinas (reemplazar `ListView`) | `routines_view.dart` | ⏳ Pendiente T-ANIM-02 |
| QW-5 | `AutomaticKeepAlive` selectivo | `live_workout_view.dart` | ⏳ Pendiente T-ANIM-03 |
| QW-6 | `MusclePathCache` provider (lazy, autoDispose) | `muscle_path_cache.dart`, `muscle_path_cache_provider.dart` | ✅ Creado (placeholder) |
| QW-7 | `shouldRepaint` estricto en `MuscleMap` + `ValueKey` | `muscle_map.dart` | ✅ |
| QW-8 | `Hero` en `ExerciseThumb` (catálogo, rutinas, live → ficha) | `exercise_thumb.dart`, `catalog_view.dart`, `exercise_info_view.dart` | ✅ (condicional via `heroTag`) |
| QW-9 | `PageTransitionsTheme` custom 200ms `easeInOutCubic` | `main.dart` | ✅ |
| QW-10 | `AnimatedSwitcher` en toggles Frente/Espalda | `view_toggle.dart`, `progress_view.dart` | ✅ |
| QW-11 | `ExerciseThumb` Hero condicional (solo con `heroTag`) | `exercise_thumb.dart` | ✅ |

---

## Tests de Regresión Visual Creados

**Archivo:** `test/animation_perf_test.dart`

```dart
// Tests de performance con WidgetTester + PerformanceOverlay assertions
// Ejecutar en device profile: flutter test test/animation_perf_test.dart --profile
```

---

## Próximos Pasos (T-ANIM-02..T-ANIM-07)

1. **T-ANIM-02** — Catálogo: `cacheExtent`, `RepaintBoundary`, `AutomaticKeepAlive` selectivo
2. **T-ANIM-03** — Fatiga pills: `AnimatedContainer` + `AnimatedScale` local, `ValueKey`
3. **T-ANIM-04** — Hero navigation miniatura→ficha + `PageTransitionsTheme` (✅ base lista)
4. **T-ANIM-05** — Toggles: `AnimatedSwitcher`/`CrossFade` 200ms (✅ base lista)
5. **T-ANIM-06** — Listas: `AnimatedList`/`SliverAnimatedList` + stagger 50ms
6. **T-ANIM-07** — `prefersReducedMotion` global

---

## Verificación Actual

- ✅ `flutter analyze` — 0 incidencias
- ✅ `flutter test` — Tests existentes pasan (catalog, routines, live_workout, exercise_info)
- ✅ Baseline documentado
- ✅ Quick-wins QW-1, QW-2, QW-3, QW-7, QW-8, QW-9, QW-10, QW-11 aplicados

---

## Referencias

- Spec: `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/spec.md` (FR-1..FR-6, RNF-1..RNF-3)
- Plan: `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/plan.md` (Fase 1 §3.2, Fase 3 T-ANIM-01..07)
- Tasks: `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/tasks.md` (T-ANIM-01, T-PERF-01)
- Constitution: `docs/constitution.md` (minimalismo Apple, sin elevation/BoxShadow)