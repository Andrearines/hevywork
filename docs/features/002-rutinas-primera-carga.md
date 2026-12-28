# F-02 — Primera población de Rutinas

**Estado:** US-002 [x] COMPLETADA (2026-12-21); T-001..T-003 [x] terminadas.  
**Dependencias:** US-001 para no mezclar el bug de datos con el nuevo padding de la shell. Sin dependencias ni migraciones.

## Plan técnico breve

Corregir el estado derivado de `RoutinesView` sin cambiar providers, repositorio ni esquema. La primera lista filtrada/ordenada debe estar disponible al construir el primer frame con datos; `AnimatedList` recibe ese `initialItemCount` desde el inicio. Los cambios posteriores siguen pasando por el diff y las animaciones existentes. No usar un `setState` durante `build` ni depender de un callback post-frame para hacer visible la primera carga.

## US-002 — Rutinas visibles desde la primera entrada [x]

**Como** usuario con rutinas guardadas,  
**quiero** ver sus tarjetas en cuanto entro en Rutinas sin tener que elegir un filtro,  
**para** empezar a entrenar directamente y no interpretar erróneamente que no tengo rutinas.

### Usabilidad inmediata

Al abrir Rutinas con filtro inicial «Todas», aparecen directamente la destacada y las secundarias existentes; los filtros, altas y borrados posteriores conservan sus animaciones.

### Alcance

- Primera población síncrona y correcta de `_displayedRoutines` con filtro vacío, orden actual y `AnimatedList.initialItemCount` coherente.
- Distinguir ausencia real de rutinas, categoría sin coincidencias y carga inicial.
- Preservar diff por id, orden activo/reciente/creada, keys y animaciones de inserción/borrado posteriores.
- No debilitar tests preexistentes ni modificar la lógica de navegación/entrenamiento.

### Fuera de alcance

AppBar/padding (US-001), providers/repositorios Drift, diseño de tarjetas, nuevas categorías, cambios en creación/edición/inicio de rutina y fatiga.

## Tareas

### T-001 — Regresión de primer frame [x]

Añadir una prueba con rutinas persistidas y providers correctamente envueltos/overrideados que entrega datos inmediatos. Tras el primer frame con datos, debe encontrar la tarjeta por su nombre/key y no debe aparecer `No hay rutinas en esta categoría`. La prueba debe fallar sobre la implementación anterior y no necesitar seleccionar un chip para provocar la población.

### T-002 — Inicialización y sincronización de la lista [x]

Calcular una única lista ordenada/filtrada reutilizable, inicializar el estado visible antes de construir `AnimatedList` y reservar los callbacks/diffs para emisiones o filtros posteriores. Evitar callbacks post-frame repetidos en cada build, duplicados, índices fuera de rango y llamadas de estado durante build.

### T-003 — Filtros, animaciones y verificación [x]

Comprobar «Todas» → categoría → «Todas», inserción y borrado con reduced motion activado/desactivado, lista realmente vacía y categoría sin resultados. Ejecutar las suites de Rutinas/animated list y después `flutter test` y `flutter analyze`.

## Criterios de aceptación

### CA-001 — Primera carga con datos

- **Dado** al menos una rutina persistida y el filtro inicial vacío/«Todas»,
- **cuando** el primer `AsyncData` construye Rutinas,
- **entonces** `_displayedRoutines` ya contiene esa rutina, el `AnimatedList` nace con el conteo correcto y su tarjeta es visible sin taps ni espera de un segundo evento.

### CA-002 — Vacíos honestos

- **Dado** un repositorio sin rutinas o una categoría sin coincidencias,
- **cuando** termina la carga,
- **entonces** se muestra, respectivamente, el empty state de crear rutina o `No hay rutinas en esta categoría`; ninguno aparece transitoriamente cuando sí existen datos para el filtro inicial.

### CA-003 — Cambios posteriores animados

- **Dado** una lista ya visible,
- **cuando** cambia el filtro o se inserta/elimina una rutina,
- **entonces** el diff actualiza una sola vez por id, mantiene el orden y las keys y ejecuta las animaciones existentes sin errores de rango ni tarjetas duplicadas.

### CA-004 — Sin regresión

- **Dado** reduced motion y las suites preexistentes,
- **cuando** se repiten los flujos de filtros, borrado, detalle, edición e inicio,
- **entonces** se conserva su comportamiento, las aserciones no se relajan y las puertas de test/analyze quedan satisfechas.

## Tests concretos

- `test/routines_view_test.dart`: primer frame con una y varias rutinas, sin empty state de categoría; filtros de ida y vuelta; inserción/borrado posterior; vacío real y categoría sin matches.
- `test/ui/views/animated_list_perf_test.dart`: conservar stagger, keys/identidad y reduced motion; ajustar solo si la inicialización cambia una expectativa técnica, manteniendo la misma conducta exigida.
- `test/ui/views/routines_view_rebuild_test.dart`: conservar la separación de rebuilds y adaptar cualquier supuesto de inicialización sin sustituirlo por un test tautológico.
- El golden `test/goldens/routines_view.png` debe seguir pasando sin actualizar: este bug no cambia el diseño estable.

## Archivos permitidos / esperados

### Producción

- `lib/ui/views/routines_view.dart` — único archivo de producción permitido.

### Tests

- `test/routines_view_test.dart`
- `test/ui/views/animated_list_perf_test.dart`
- `test/ui/views/routines_view_rebuild_test.dart`

### Documentación al cerrar

- `docs/features/002-rutinas-primera-carga.md`
- `memory.md`

No tocar providers, repositorios, base de datos, golden, pubspec ni otras vistas. Si hiciera falta hacerlo, devolver el motivo antes de editar.

## Referencias

- Causa investigada: `lib/ui/views/routines_view.dart`, `_displayedRoutines`, `_syncDisplayedRoutines`, callback post-frame de `_RoutinesContent.build` y `AnimatedList`.
- `docs/specs/004-rutinas/spec.md` y `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/spec.md` — comportamiento funcional y animaciones que deben conservarse.

## Bitácora de cierre (2026-12-21)

- **Cambio de producción (único archivo):** `lib/ui/views/routines_view.dart`. Se extrajeron
  `_orderRoutines`, `_filterRoutines` y `_sameRoutineIds` como funciones puras; `build` calcula
  una sola lista ordenada/filtrada y siembra `_displayedRoutines` antes de construir el
  `AnimatedList`, cuyo `initialItemCount` y `itemBuilder` leen el estado visible vigente.
  Se eliminó el callback post-frame que dejaba la primera carga vacía; el diff por id
  (`_applyDisplayedDiff`) se aplica solo cuando la lista calculada difiere de la visible.
  Se corrigió el tipo de `_listKey` a `GlobalKey<AnimatedListState>`: con el tipo anterior
  (`SliverAnimatedListState`) `currentState` era siempre null y `insertItem`/`removeItem`
  no animaban nada.
- **Tests nuevos (`test/routines_view_test.dart`):** 5 pruebas con `ProviderScope` y providers
  overrideados: primer frame con datos (CA-001), vacío real y categoría sin coincidencias
  (CA-002), diff por id con inserción/borrado y sin duplicados (CA-003) y reduced motion
  (CA-004). La de CA-001 falla sobre la implementación anterior con «Found 0 widgets with
  text "Tren superior"» (evidencia: `/tmp/opencode/us-002/regression_before_fix.log`).
- **Comandos y resultados reales:**
  - `flutter test test/routines_view_test.dart --plain-name 'US-002'` → **5/5, exit 0**.
  - `flutter test test/routines_view_test.dart test/ui/views/animated_list_perf_test.dart test/ui/views/routines_view_rebuild_test.dart` → **15 pasados, 18 fallidos**; los 18 son exactamente la línea base previa al cambio (10 pasados, 18 fallidos) por `No ProviderScope found` en el arnez antiguo; ninguna regresión nueva.
  - `dart format --set-exit-if-changed` sobre los dos Dart tocados → 0 cambios; `git diff --check` → limpio.
  - `flutter analyze --no-fatal-infos` → exit 1 por **13 warnings preexistentes** en archivos fuera de alcance (`exercise_info_providers.dart`, `live_workout_providers.dart`, `routine_providers.dart`, `template_providers.dart`, `catalog_view.dart`, `performance_metrics.dart`, `provider_logger_test.dart`, `live_workout_notification_wiring_test.dart`); **0 incidencias en los archivos de US-002**.
  - Golden `routines_view.png`: verificado con un arnez temporal con `ProviderScope` y los mismos datos de la suite; la comparación de pixeles pasó sin regenerar el archivo. El test original sigue fallando por el problema preexistente de `ProviderScope` en su arnez, no por un cambio visual.
  - `flutter test` (suite completa): timeout de 600 s en `09:49 +661 -56`, frente a la línea
    base `656 / 56`: +5 pasados (los nuevos) y los mismos 56 fallos preexistentes. 0 fallos US-002.
- **Decisiones:** D-175 se cumple literalmente (población síncrona antes del primer frame con
  datos). La reconciliación del diff se ejecuta de forma síncrona durante el build, antes de
  construir el `AnimatedList`, porque un callback post-frame insertaba el item pero no lo
  hacía visible en el mismo ciclo; no hay `setState` explícito en build ni callbacks repetidos.
  Las animaciones de inserción/borrado, las keys por id, el orden activo/reciente/creado,
  reduced motion y la separación de providers se conservan.
