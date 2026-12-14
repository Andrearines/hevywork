# Baseline de rendimiento — v2.3.0

**Fecha:** 2026-12-08
**Tarea:** T-ANIM-01 / T-PERF-01 (documento de trabajo)
**Estado:** auditoría estática. **No hay mediciones en dispositivo.**

> Este documento **no** presenta FPS medidos. No se ejecutó `flutter run --profile`
> ni `integration_test` sobre Pixel 7a / iPhone 14 en esta tarea. Las cifras de
> tareas posteriores deben venir del test de frames que se cree en T-PERF-01
> (`integration_test/performance_baseline_test.dart`, todavía inexistente) y del
> cierre (T-CLOSE-01). Las causas raíz de aquí son hipótesis derivadas de leer el
> código y del comportamiento del paquete `muscle_mapper`.

---

## Resumen

| Pantalla | Riesgo observado (estático) | Causa raíz probable | Estado T-ANIM-01 |
|----------|-----------------------------|---------------------|------------------|
| A-1 Catálogo | Medio en scroll de lista/grid | Rebuild de items, decode de miniaturas | `scrollCacheExtent` + `RepaintBoundary` + `cacheWidth/Height` aplicados |
| A-2 Progreso | Medio en scroll y toggle | `CustomScrollView` sin padding sliver, gráficos con repaint | `SliverPadding` + `RepaintBoundary` en gráficos aplicados |
| A-3 Rutinas | Bajo/medio al expandir | Colisión de `Key` en tarjetas del detalle | Fix de `ValueKey` aplicado |
| A-4 Ficha | Bajo/medio al cambiar métrica | Sparkline sin `RepaintBoundary` | `RepaintBoundary` aplicado |
| A-5 Mapa muscular | Alto al alternar/actualizar | Parseo SVG y colores recalculados | `MusclePathCache` + `CustomPainter` con `shouldRepaint` estricto |
| A-6 Live Workout | Medio en countdown | Ticks de `RestTimer` y rebuild de tarjetas | Pendiente en T-ANIM-03 |

---

## Detalle por área

### A-1 · Catálogo (`lib/ui/views/catalog_view.dart`)

- **Escenario:** scroll de lista y grid, búsqueda con debounce, transición a ficha.
- **Hipótesis:** el coste dominante es el decode/decodificación de miniaturas y el
  rebuild de items; el debounce de búsqueda usa `Timer` y `setState`.
- **Aplicado:**
  - `scrollCacheExtent: ScrollCacheExtent.pixels(500)` (precarga fuera de pantalla).
  - `RepaintBoundary` por item.
  - `ExerciseThumb`: `RepaintBoundary` + `cacheWidth`/`cacheHeight` según DPR.
- **Pendiente:** medir jank real y evaluar `AutomaticKeepAlive` selectivo (T-ANIM-02).

### A-2 · Progreso (`lib/ui/views/progress_view.dart`)

- **Escenario:** scroll, toggle Frente/Espalda, selección de zona, gráficos.
- **Hipótesis:** repaint de `ZoneVolumeChart`/`FatigueTrendChart` y rebuild de la
  lista de zonas; el `CustomScrollView` necesita padding como sliver.
- **Aplicado:**
  - `SliverPadding` en lugar de `padding` inexistente en `CustomScrollView`.
  - `RepaintBoundary` en `ZoneVolumeChart`, `FatigueTrendChart` y sparkline.
  - Toggle unificado en `ViewToggle` (ver A-5).
- **Pendiente:** medir con datos reales; `prefersReducedMotion` en T-ANIM-07.

### A-3 · Rutinas (`lib/ui/views/routine_detail_view.dart`)

- **Escenario:** expandir/colapsar ejercicio y editar series.
- **Hipótesis:** dos tarjetas con la misma `Key` forzaban reuso incorrecto y rebuild
  completo al expandir.
- **Aplicado:** `ValueKey` estable por id de fila rutina-ejercicio (`itemId`) en
  lugar de la posición `index - 3`.
- **Pendiente:** `AnimatedList` para insert/delete (T-ANIM-06).

### A-4 · Ficha de ejercicio (`exercise_info_view.dart`)

- **Escenario:** cambiar métrica/ventana del gráfico y expandir biomecánica.
- **Hipótesis:** sparkline y `ExpansionTile` provocan repaint del contenedor.
- **Aplicado:** `RepaintBoundary` en `ExerciseProgressChart`.
- **Pendiente:** medir transición y evaluar `AnimatedSwitcher` (T-ANIM-05).

### A-5 · Mapa muscular (`lib/ui/widgets/muscle_map.dart`)

- **Escenario:** alternar Frente/Espalda y actualizar fatiga.
- **Hipótesis:** `buildMuscleColors` recalculaba el mapa de colores en cada build y
  el paquete re-parsea el SVG si cambia la vista.
- **Aplicado:**
  - `MusclePathCache` (`lib/ui/widgets/muscle_path_cache.dart`): parsea una vez los
    paths de cada vista y los cachea.
  - `MuscleFatiguePainter` (`lib/ui/widgets/muscle_fatigue_painter.dart`): pinta solo
    la selección con paths cacheados; `shouldRepaint` compara paths, vista,
    selección y color de resalte. La fatiga la sigue pintando `MuscleMapper` con
    `muscleColors`, así que el overlay no se repinta al cambiar fatiga.
  - `RepaintBoundary` envolviendo el `CustomPaint` del overlay.
  - `buildMuscleColors` con cache por contenido real (no por hash de 32 bits).
  - `animationDuration: Duration.zero` en `MuscleMapper`.
- **Nota de arquitectura:** `muscle_mapper` no expone su cache de paths (son privados)
  y se mantiene como renderer base y hit-tester para no reimplementar la geometría
  SVG ni romper goldens (RNF-9). El `CustomPainter` propio aporta la capa vectorial
  cacheada con `shouldRepaint` estricto.
- **Pendiente:** medición real de frames en dispositivo (B-3 / T-CLOSE-01).

### A-6 · Live Workout (`live_workout_view.dart`, `rest_pill.dart`)

- **Escenario:** countdown de descanso cada segundo y expansión de tarjetas.
- **Hipótesis:** ticks de `ValueListenableBuilder` + `AnimatedOpacity` y rebuild de
  `_ExerciseCard`.
- **Aplicado:** ninguno en T-ANIM-01.
- **Pendiente:** T-ANIM-03 (`RestPill` con `AnimationController` local).

---

## Optimizaciones pendientes (prioridad)

| # | Archivo | Optimización | Tarea |
|---|---------|--------------|-------|
| 1 | `rest_pill.dart` | `AnimationController` interno + `RepaintBoundary` | T-ANIM-03 |
| 2 | `exercise_thumb.dart` / catálogo | `Hero` miniatura → ficha | T-ANIM-04 |
| 3 | `catalog_view.dart` | `AutomaticKeepAlive` selectivo | T-ANIM-02 |
| 4 | listas | `AnimatedList` + stagger | T-ANIM-06 |
| 5 | global | `prefersReducedMotion` | T-ANIM-07 |

---

## Tests de regresión estructural (no son regresión visual ni FPS)

`test/animation_structure_test.dart` (10 casos: estado del mapa, `RepaintBoundary`
propio de cada widget y caché de colores) y `test/ui/widgets/muscle_map_perf_test.dart`
(10 casos: parser, caché de paths y `shouldRepaint`) comprueban estructura y contrato:

- `RepaintBoundary` propio dentro del subárbol de `MuscleMap`, `ExerciseThumb` y los
  gráficos (se busca un descendiente del widget, nunca el boundary ambiente de
  `ModalScope`; si se elimina el boundary propio el test falla).
- `buildMuscleColors` memoiza por vista y contenido de fatiga, y
  `clearMuscleColorsCache` invalida esa memoización.
- `MusclePathCache` devuelve geometría cacheada para frente/espalda.
- `MuscleFatiguePainter.shouldRepaint` es falso sin cambios y verdadero cuando
  cambian los paths cacheados o la selección. El overlay **no** pinta fatiga: eso lo
  hace el renderer del paquete debajo, así que la fatiga no entra en su repaint.
- `parseSvgPathData` cubre comandos absolutos y relativos de los assets y lanza
  `FormatException` ante comandos no soportados (`A/a`) o números sin comando, en
  lugar de quedarse en un bucle.

**No hay test automatizado del `PerformanceOverlay`**: los frames se leen con
`FrameTiming` en el test de integración, y el overlay de Flutter solo se activa a
mano con `flutter run --profile` cuando se quiere ver en pantalla.

**Medición real de frames:** `integration_test/animation_frame_timing_test.dart`
recoge `FrameTiming` durante 120 iteraciones por escenario al alternar la vista y al
ejecutar 120 actualizaciones efectivas de fatiga. Cada pulsación cambia `biceps`
dentro de una secuencia cíclica de 0.2 a 0.8, sin saturar en 1.0 ni repetir el estado
anterior; una aserción comprueba el cambio en cada iteración. El presupuesto p95 ≤ 16 ms
solo se exige en modo profile; en debug solo imprime las cifras.
No se ejecuta con `flutter test` (requiere dispositivo):

```bash
flutter test integration_test/animation_frame_timing_test.dart -d <device>
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/animation_frame_timing_test.dart --profile -d <device>
```

El primer comando compila en debug y sirve como humo; el presupuesto de 16 ms solo
se aplica con el segundo (`--profile`).

---

## Comandos de verificación

```bash
flutter test --exclude-tags golden
flutter test test/animation_structure_test.dart test/ui/widgets/muscle_map_perf_test.dart
flutter analyze
```

Los goldens se regeneraron en T-ANIM-01 con el SDK actual (Flutter 3.47.5), porque el
`HEAD` anterior no compilaba y no había línea base ejecutable (ver `memory.md`,
D-ANIM-08): `progress_empty.png` cambia por el `SliverPadding` y el `ViewToggle`
compartidos; `routine_detail.png` solo por antialiasing al añadir los `RepaintBoundary`
de las tarjetas; `live_workout_view.png` por ~100 px de deriva en un icono; y
`train_view.png`, que **depende del calendario** (`DateTime.now()` en `TrainView` y
semilla `DateTime.now() - 1 día` en el test), se regeneró para dejar la suite verde
hoy. Ese último sigue sin ser determinista: hace falta inyectar reloj en `TrainView`
(Q-ANIM-04, fuera de T-ANIM-01).
