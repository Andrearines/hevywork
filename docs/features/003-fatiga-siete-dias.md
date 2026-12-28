# F-03 — Fatiga y zonas limitadas a siete días

**Estado:** US-003 [x] COMPLETADA (2026-12-21); T-001..T-004 [x] terminadas.  
**Dependencias:** ninguna técnica adicional. Sin dependencias ni migraciones.

## Decisión y plan técnico breve

El usuario aprobó expresamente sustituir la ventana histórica de **30 por 7 días** para color/fatiga del mapa y para series/volumen musculares. Esta decisión prevalece sobre la referencia de 30 días de la spec 007 únicamente en ese punto.

- Cambiar `kFatigueWindowDays` a 7 y los comentarios/tests que describen esa ventana; mantener intactos el modelo por roles, decaimiento, estados y escala de fatiga.
- Mantener `kWeeklyZoneWindowDays = 7` y el límite inclusivo: actividad con antigüedad `<= 7 días` entra; `> 7 días` queda fuera.
- Alimentar mapa, zonas y tendencia desde la misma fuente viva `watchFatiguePanel` mediante `fatiguePanelProvider` y selectores/proyecciones. `volumeChartProvider` no puede seguir siendo un `FutureProvider` de una única llamada a `weeklyZoneStats()`.
- Resolver el reloj en cada emisión productiva de zonas/tendencia cuando no se inyecta uno fijo, no solo al crear el stream. Un reloj fijo inyectado en tests debe seguir siendo determinista.
- No cambiar la tendencia de 14 días ni otras ventanas del producto: peso 30/90/365, metas mensuales, frescura `ensureFresh(maxAge: 30 minutos)` y textos legales no son la ventana muscular de esta historia.

## US-003 — Progreso muscular semanal y siempre fresco [x]

**Como** usuario que consulta su progreso,  
**quiero** que el color del mapa, las series y el volumen representen solo mis últimos siete días y se actualicen con nuevos datos,  
**para** entender mi carga reciente sin cifras antiguas ni zonas congeladas.

### Usabilidad inmediata

Al terminar o actualizar una sesión, Progreso refleja sin reconstruir la vista la fatiga y las zonas de los últimos siete días. Una actividad de hace más de siete días deja de aportar color/series/volumen; el mapa y la lista no muestran valores congelados mientras la vista permanece en `IndexedStack`.

## Tareas

### T-001 — Ventana de dominio/repositorio y fronteras [x]

Cambiar la constante a 7 y actualizar las referencias estrictamente afectadas. Añadir pruebas con reloj fijo para exactamente 7 días (incluido), 7 días + 1 segundo (excluido), y para series/volumen de zonas en esas mismas fronteras. Mantener sin cambios las reglas de roles y recuperación.

### T-002 — Fuente viva compartida en providers/UI [x]

Convertir las zonas a una proyección reactiva del panel compartido y conectar `_FatigueSection`/consumidores mediante selectores de `fatigue`, `zones` y `trend`. Evitar suscripciones duplicadas independientes y conservar loading/error/retry y rebuilds selectivos. No introducir otro modelo de fatiga ni una segunda consulta semanal para la UI.

### T-003 — Ventana móvil y refresco sin recrear Progreso [x]

Hacer que `watchFatiguePanel` use el instante correcto en cada recálculo de una emisión. Añadir una prueba con reloj controlable que avanza el tiempo, provoca una nueva emisión de datos y comprueba que una serie que cruzó la frontera deja de contar. Añadir otra prueba de provider/UI que, sin desmontar ni invalidar manualmente Progreso, reciba nuevas series/volumen tras escribir una sesión.

### T-004 — Regresiones y puerta de calidad [x]

Ejecutar dominio, repositorio, providers, Progreso, mapa y Live Workout; actualizar solo expectativas que realmente dependían de 30 días o del antiguo `FutureProvider`. Conservar la tendencia de 14 días y las ventanas no musculares. Ejecutar `flutter test` y `flutter analyze`.

## Criterios de aceptación

### CA-001 — Frontera inclusiva de fatiga

- **Dado** un reloj fijo y dos sesiones, una exactamente a 7 días y otra a 7 días + 1 segundo,
- **cuando** se recalcula el mapa,
- **entonces** la primera sigue representada según las reglas existentes y la segunda no aporta ninguna entrada/color al caché de fatiga.

### CA-002 — Series y volumen solo de siete días

- **Dado** series conocidas dentro del límite, exactamente en el límite y fuera de él,
- **cuando** se calculan las zonas,
- **entonces** las series y el volumen incluyen las dos primeras y excluyen la tercera, sin alterar factores de músculo secundario ni tipos de serie.

### CA-003 — Zonas reactivas en IndexedStack

- **Dado** Progreso ya montado y escuchando el panel, como ocurre en `IndexedStack`,
- **cuando** se escribe una nueva serie válida sin desmontar la vista ni invalidar manualmente el provider,
- **entonces** `zones` emite los nuevos totales y la UI los muestra, mientras mapa y tendencia proceden del mismo panel vivo.

### CA-004 — Reloj no congelado

- **Dado** una serie inicialmente dentro de la ventana y un stream de panel activo,
- **cuando** el reloj avanza hasta dejarla a más de 7 días y una emisión vuelve a calcular zonas/tendencia,
- **entonces** la serie se excluye en esa emisión; no se reutiliza indefinidamente el `DateTime.now()` capturado al crear el stream.

### CA-005 — Modelo y demás ventanas intactos

- **Dado** los flujos existentes de fatiga en vivo, peso, metas y tendencia muscular,
- **cuando** finaliza el cambio,
- **entonces** se conservan escala/estados/decaimiento, tendencia muscular de 14 días, peso 30/90/365, metas mensuales y `ensureFresh` de 30 minutos; no hay migraciones ni dependencias nuevas.

## Tests concretos

- `test/fatigue_repository_test.dart`
  - Sustituir el caso «fuera de la ventana de 30 días» por frontera de 7 días, sin limitarse a renombrarlo: exactamente 7 incluido y 7 días + 1 segundo excluido.
  - `weeklyZoneStats`/`watchFatiguePanel`: series y volumen en ambos lados de la frontera.
  - Panel con reloj controlable: primera emisión incluye; tras avanzar el reloj y emitir de nuevo, excluye.
  - `watchFatiguePanel` emite zonas actualizadas al escribir otra serie sin cerrar el stream.
- `test/muscle_fatigue_test.dart`
  - Mantener las pruebas de decaimiento y roles; añadir/ajustar solo la frontera de zona de 7 días si el caso pertenece a dominio puro.
- `test/domain/providers/fatigue_providers_test.dart` (nuevo)
  - Con base en memoria/repositorio real o seam equivalente, escuchar zonas, escribir datos y comprobar una segunda emisión con totales nuevos sin recrear el `ProviderContainer`.
  - Comprobar que `fatigue`, `zones` y `trend` se proyectan desde `fatiguePanelProvider`; loading/error siguen propagándose.
- `test/progress_view_test.dart` y `test/ui/views/progress_view_rebuild_test.dart`
  - Sustituir assertions de identidad del antiguo `FutureProvider` por comportamiento observable: misma fuente, actualización de zonas y selectividad de rebuilds. No borrar los tests de select ni convertirlos en `isNotNull` tautológicos.
  - Confirmar que el selector «Últimos 30 días» de peso sigue existiendo: no pertenece a la fatiga.
- `test/effective_muscle_projection_test.dart`: conservar proyección de preferencias y refresco de zonas efectivas.
- Suites de mapa/Live (`test/muscle_map_test.dart`, `test/live_fatigue_section_test.dart`, `test/live_workout_view_test.dart`) como regresión; solo modificar expectativas directamente afectadas por la nueva ventana.

## Archivos permitidos / esperados

### Producción

- `lib/domain/muscle_fatigue.dart`
- `lib/data/repositories/fatigue_repository.dart`
- `lib/domain/providers/fatigue_providers.dart`
- `lib/ui/views/progress_view.dart` — solo consumo del panel/etiquetas de fatiga y retry asociado; no cambiar peso ni metas.

### Tests

- `test/fatigue_repository_test.dart`
- `test/muscle_fatigue_test.dart`
- `test/domain/providers/fatigue_providers_test.dart` — nuevo.
- `test/progress_view_test.dart`
- `test/ui/views/progress_view_rebuild_test.dart`
- `test/effective_muscle_projection_test.dart`
- `test/muscle_map_test.dart`
- `test/ui/widgets/muscle_map_rebuild_test.dart`
- `test/live_fatigue_section_test.dart`
- `test/live_workout_view_test.dart`
- `test/ui/views/live_workout_view_rebuild_test.dart`

### Documentación al cerrar

- `docs/features/003-fatiga-siete-dias.md`
- `memory.md`

No modificar esquemas, migraciones, otros repositorios/providers, `main.dart`, selectores de peso/metas, goldens o specs. La desviación aprobada se registra en `memory.md`, no reescribiendo retroactivamente la spec 007.

## Referencias

- Aprobación explícita del usuario (2026-12-21): ventana muscular 30 → 7 días y zonas frescas.
- `lib/domain/muscle_fatigue.dart`, `lib/data/repositories/fatigue_repository.dart`, `lib/domain/providers/fatigue_providers.dart`, `lib/ui/views/progress_view.dart`.
- `docs/specs/007-mapa-muscular-fatiga/spec.md` — modelo base, con la ventana de 30 días expresamente sustituida por esta decisión.
- `docs/specs/014-optimizacion-fatiga-tiempo-real/spec.md` — `watchFatiguePanel` como fuente única viva.
- `docs/specs/016-mejoras-entrenamiento-vivo/spec.md` — zonas semanales existentes que se conservan.

## Bitácora de cierre (2026-12-21)

- **Usabilidad inmediata:** al terminar o añadir una serie, Progreso renueva el color del
  mapa, las zonas y el volumen sin desmontar la vista ni invalidar a mano. Las sesiones
  de más de siete días dejan de aportar fatiga, series y volumen.
- **Cambio aprobado:** `kFatigueWindowDays` 30 → 7 (`<= 7` incluido; `7d + 1s` excluido).
  `kWeeklyZoneWindowDays` sigue 7, con el mismo límite inclusivo. Sin tocar modelo por
  roles, decaimiento, estados, escala, tendencia de 14 días ni ventanas de peso/metas.
- **Fuente única:** `fatiguePanelProvider` es el único `watchFatiguePanel()`; `fatigue`,
  `zones` y `trend` son proyecciones del panel (`_panelField`), sin `FutureProvider` de
  `weeklyZoneStats()` ni segunda suscripción. El reloj se resuelve en cada emisión
  (`clock?.call() ?? now ?? DateTime.now()`); `now:` sigue siendo determinista en tests.
- **Archivos de producción:** los cuatro listados en «Archivos permitidos». En
  `progress_view.dart` solo se cambiaron el comentario del panel y los dos `onRetry`
  para invalidar `fatiguePanelProvider`; peso y metas intactos.
- **Tests:** `test/fatigue_repository_test.dart` (frontera de caché, frontera de zonas,
  panel vivo y reloj móvil), `test/muscle_fatigue_test.dart` (frontera de dominio),
  `test/domain/providers/fatigue_providers_test.dart` (nuevo: fuente única, segunda
  emisión, loading/error y retry), `test/progress_view_test.dart` (renovación sin
  desmontar; selector «Últimos 30 días» conservado), y los tres `*_rebuild_test.dart`
  (identidades débiles sustituidas por selectividad observable).
- **Comandos y resultados reales:**
  - `flutter test` sobre 11 suites enfocadas → **142/142, exit 0**
    (`/tmp/opencode/us-003/focused_final.log`).
  - `flutter test test/fatigue_repository_test.dart test/muscle_fatigue_test.dart
    test/domain/providers/fatigue_providers_test.dart` → **62/62, exit 0**.
  - `flutter test` sobre tendencia/peso/metas (5 suites) → **48/48, exit 0**.
  - `flutter test test/ui/widgets/muscle_map_skeleton_test.dart` → **12/12, exit 0**
    (fuera de alcance; verificado contra regresión por el cambio de providers).
  - `dart format --output=none --set-exit-if-changed` (11 Dart) → 0 cambios;
    `git diff --check` → limpio.
  - `flutter analyze --no-fatal-infos` → exit 1 por 46 incidencias, **todas en archivos
    fuera del alcance de US-003** (13 `async_value_builder.dart`, 11 `provider_audit.dart`,
    8 `catalog_view.dart`, etc.); 0 errores en los archivos de esta historia.
  - `flutter test --reporter json` (suite completa) → EXIT=124 (timeout 600 s),
    766 successes / 56 errors; los 56 son los fallos preexistentes documentados
    (`routines_view` 18, `responsive_layout` 14, `custom_catalog_integration` 7,
    `catalog_view` 5, `t006_consumers` 3, `small_screen_layout` 3, etc.), 0 en esta
    historia. Evidencia: `/tmp/opencode/us-003/full_suite.json`.
  - `flutter test test/live_workout_view_test.dart --timeout 30s` → reproduce los fallos
    preexistentes (`muestra la tabla de series…` y `sin repeticiones…`), ajenos a US-003.
- **Decisions:** registradas en `memory.md` (D-190..D-193).
- **Riesgo residual:** el botón de reintento de `muscle_map.dart` (fuera de alcance)
  invalida `fatigueHistoryProvider`; al ser ahora una proyección del panel, un error del
  panel se reintenta desde Progreso invalidando `fatiguePanelProvider`. No se tocó
  `muscle_map.dart` por el alcance estricto de la historia.
