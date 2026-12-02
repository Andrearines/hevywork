# Tareas — Spec 022

**Estado operativo vigente: `tarea_actual: T-OPS-022-03/04` **APLICADA Y VERIFICADA ESTRUCTURALMENTE (2026-12-02)**; D-179/D-180/D-181 superadas; CA-OPS-05 NO EJECUTADA.**
Migraciones 014 y 022 aplicadas en transacción única con COMMIT. `verify` PASS 15/15.
**CA-OPS-05: NO EJECUTADA** — Sin Auth Admin para crear/limpiar dos usuarios sintéticos de forma segura. El usuario eligió opción 3: cerrar sin Auth Admin / usuarios sintéticos. No se crearon usuarios ni datos de prueba. No se declara *production readiness* ni validación RLS/Storage completa con dos usuarios.
El usuario autorizó expresamente **014 → 022 en una única transacción**, con copia lógica previa y
registro de ambas. La regla vinculante es D-177 en `memory.md` y las secciones
T-OPS-022-03/04 de este archivo. **Migraciones aplicadas y verificadas estructuralmente; no se autorizan
nuevos commits/push ni cambios en código/tests/SQL.**

> **Enmienda 2026-12-02 (D-181):** se elimina de la 022 el bloque de grants de
> `storage.objects`; RLS pasa a ser el control efectivo y `anon` conserva sus grants
> de tabla. §14 (D-179) queda como registro histórico superado. `T-OPS-022-04`
> **VERIFICACIÓN ESTRUCTURAL COMPLETADA (15/15 checks PASS)**. **Estado real: APLICADA Y VERIFICADA ESTRUCTURALMENTE (2026-12-02).**
> **CA-OPS-05: NO EJECUTADA — Limitación explícita documentada en memory.md.**

**Contexto previo conservado:** T-OPS-022-01 está implementada local/estáticamente y su
incidencia Git quedó resuelta por D-176. La autorización actual declara la 022 aprobada
localmente con el guarda de `claim_local_data`; no se inventa un veredicto independiente
adicional. D-173…D-176 permanecen intactos.

**Estado histórico local/seams: T-001…T-006 APROBADAS; SPEC 022 CERRADA en ese alcance.**
La revisión independiente de T-006 iter5 devolvió **APROBADO**, sin hallazgos
bloqueantes/mayores/menores, y confirmó **1050=1188−138**. Se conservan íntegramente las
iteraciones y D-140…D-172. Tests/analyze son evidencia declarada no reejecutada por el
revisor y `/tmp` fue inaccesible; hosted/RLS/Storage siguen sin verificar (D-144).
HEAD/origin de referencia `ccdaf263…`. Chart textScaler queda diferido y MapLibre
independiente. La nueva tarea operativa no reabre ni invalida ese cierre histórico, pero
bloquea el despliegue hasta su revisión y posterior validación hosted.

Orden histórico local: T-001 → T-002 → T-003 → T-004 → T-005 → T-006.
T-002 es técnicamente independiente de T-001; las demás dependencias son
obligatorias. Los contratos congelados están en `docs/db.md`. Cada tarea exige sus
CA, revisión independiente y la puerta completa `flutter test --exclude-tags
golden` + `flutter analyze`, sin PNG, dependencias ni commits/push nuevos sin
permiso. Las únicas excepciones son conservar los commits/push ya existentes
expresamente delimitados por D-119, D-135, D-139 y D-176; ninguna habilita nuevas
operaciones Git ni reescritura.

## T-001 — Diagnosticar y corregir la sincronización actual con evidencia

- **Estado:** **APROBADA POR EL REVISOR — 2026-11-23**, sin hallazgos
  bloqueantes, mayores ni menores. Q-007/D-119 permanece cerrada.
- **Trazabilidad:** US-05, FR-10, SCR-05; NFR-01/NFR-03/NFR-05/NFR-06/NFR-08.
- **Dependencias:** ninguna técnica previa. T-006 depende de su diagnóstico.
- **Alcance:** reproducir el fallo actual antes de extender sync a nuevas entidades.
  Recorrer escritura local → cola → `processQueue`, claim, errores y esquema/RLS
  real solo si los fakes no explican el rojo. Aplicar el fix mínimo únicamente a
  la causa demostrada. No hay migración prevista.
- **Archivos relevantes:** `lib/data/sync/sync_engine.dart`,
  `lib/data/sync/sync_payload.dart`, `lib/domain/services/auth_service.dart`,
  `lib/main.dart`, `test/sync_engine_test.dart`, `test/auth_service_test.dart`,
  `test/fake_supabase.dart` y, solo si la evidencia lo exige, remoto.

### Criterios de aceptación

- **CA-01:** **Given** una mutación local y una sesión controlada, **When** se
  recorre escritura → `sync_queue` → mapeo → envío con los seams existentes,
  **Then** se registra qué invariantes pasan y cuál falla, sin borrar la cola ni
  atribuir el síntoma a una capa no ejercitada.
- **CA-02:** **Given** un camino de login con claim, **When** el claim tiene éxito
  o falla de forma inyectada, **Then** se comprueba el estado local y la intención
  de sincronización; si aparece un rojo, la corrección conserva los datos y ese
  mismo caso pasa a verde.
- **CA-03:** **Given** el caso rojo que representa la avería encontrada, **When**
  se aplica la corrección mínima, **Then** el caso pasa de rojo a verde y las
  pruebas adyacentes de éxito, backoff, `dead_letter` y mapping siguen verdes. Si
  no se obtiene rojo ni evidencia remota, la tarea permanece abierta y devuelve el
  bloqueo; no se declara sync reparada ni se piden síntomas antes de agotar las
  comprobaciones automatizables.
- **CA-04:** **Given** un rojo que demuestre que necesita SQL, **When** se prepara
  esa corrección, **Then** se devuelve al planner para delimitar una única
  migración antes de aplicarla, sin improvisarla ni mezclarla con T-006; **Given**
  el cierre, **When** se ejecuta la puerta, **Then** toda la selección no golden y
  analyze están en verde sin PNG ni commits/push nuevos sin permiso. La excepción
  documental D-119 se limita a conservar
  `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd`, sin reescritura de historial.

### Resultado de la primera implementación — 2026-11-23

- La primera entrega declaró CA-01…CA-04 cumplidos, pero la revisión la
  **RECHAZÓ** por cobertura insuficiente de CA-02 y por la transición de HEAD.
- La escritura real de perfil demostró que `avatar_url` existía en el payload
  local y en Postgres, pero desaparecía en `buildRemoteRow` por faltar en la
  whitelist. Regresión roja (`Expected` la URL, `Actual: null`) → verde tras añadir
  solo esa columna a `remoteColumns['profiles']`. No necesitó SQL ni replanificar.
- El claim exitoso comprobaba `localUserId`/`authUserId`, pero no sembraba cola.
  El fallido sí conservaba identidad, payload, `pending`, `attempts = 0` y
  `nextAttemptAt`. La cobertura de éxito se completó en la iteración correctora.
- Sync/auth: 33/33; suites adyacentes: 114/114. Puerta completa repetida tras un
  primer aborto del runner y nuevamente tras formatear: salida 0, 65/65 suites y
  727 pruebas reales verdes, 0 skips/goldens. `flutter analyze`: 0 incidencias;
  `git diff --check`: limpio.
- Modificados: `lib/data/sync/sync_payload.dart`, `test/sync_engine_test.dart`,
  `test/auth_service_test.dart` y `test/fake_supabase.dart`. Aquella implementación
  no añadió migraciones/dependencias ni cambió PNG/lock; el agente no ejecutó
  commits en esa fase. El estado Git posterior se describe en la iteración siguiente.

### Iteración correctora 1 — 2026-11-23

- **CA-02 corregida, pendiente de revisión:** la prueba de claim exitoso ahora
  siembra `q-claim-success` con `attempts = 2` y `nextAttemptAt` fijo, y verifica
  que la misma mutación conserva payload, `pending`, intentos y fecha tras el claim.
  Mantiene las comprobaciones anteriores de RPC e identidad; no relaja tests ni
  cambia producción. La regresión dirigida pasa 1/1.
- Sync/auth: **33/33**; adyacentes: **114/114**. Puerta completa: salida 0,
  `done.success=true`, **65/65 suites**, **727 pruebas reales verdes**, 0 fallos,
  0 skips/goldens. `flutter analyze`: 0 incidencias; format/diff-check limpios;
  33 PNG y lock sin cambios.
- **Estado Git comprobado en solo lectura:** HEAD actual es
  `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd` (`sicronizacion`), posterior a
  `9730e8e`; la referencia local `origin/2.2.0` apunta al mismo hash y su reflog
  registra `update by push`. El commit incluye fix, pruebas, documentación y el
  `pubspec.lock` preexistente. Los diffs de código/pruebas y lock coinciden con las
  evidencias de la primera entrega.
- La autoría material del commit/push **no puede establecerse** con los metadatos
  disponibles; se registra como cambio no atribuible. Se conservan commit y lock,
  sin reset/revert/rebase/push/clean ni commits nuevos en esta iteración.
- **Q-007 en aquella iteración:** CA-04/NFR-06 exigía «sin commits», requisito
  incumplido en el estado actual aunque la puerta técnica estuviera verde. No se
  falseó la documentación ni se reescribió el historial para obtener aprobación.
- Archivos de esta iteración: `test/auth_service_test.dart`, `memory.md` y este
  `tasks.md`. Sin dependencias, migraciones ni cambios de producción/PNG/lock.

### Revisión técnica y refinamiento Q-007/D-119 — 2026-11-23

- El revisor considera resueltos todos los hallazgos técnicos, incluida CA-02 con
  cola sembrada y conservada tras claim exitoso. Rechazó únicamente por la regla
  literal «sin commits» y no recomendó reset ni reescritura.
- El usuario respondió **«autorizado»** a conservar ese commit como válido y
  documentar la excepción, manteniendo prohibidos commits nuevos sin permiso.
  Q-007 queda cerrada por **D-119**, exclusivamente para el commit ya
  existente/publicado `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd`
  (`sicronizacion`), con HEAD y `origin/2.2.0` en ese hash según evidencia local.
- No se atribuye autoría ni se autorizan commits/push futuros, reset, revert,
  rebase u otra reescritura. La regla general de AGENTS sigue vigente para
  T-001…T-006. No cambia ningún CA técnico.
- **Estado resultante:** devolver T-001 al mismo implementador para cierre y luego
  al mismo revisor para nueva revisión obligatoria. D-119 no equivale a APROBADO.

### Cierre de implementación tras D-119 — 2026-11-23

- Se verificó que spec/plan/tasks/db/README/memory limitan D-119 a conservar el
  commit `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd`, sin ampliar la excepción ni
  cambiar los CA técnicos. HEAD y `origin/2.2.0` estaban en ese hash; no había
  archivos staged y se conservaron los cambios del planner y la prueba de claim.
- No se modificó producción ni tests. La regresión de claim exitoso que siembra y
  conserva la cola quedó intacta, igual que spec/plan/db/README, comprobado por hash.
- Puerta repetida: `flutter test --exclude-tags golden --reporter json` → salida 0,
  `done.success=true`, **65/65 suites**, **727 pruebas reales verdes**, 0 fallos,
  0 skips/goldens. `flutter analyze`: **0 incidencias**; format/diff-check limpios;
  33 PNG sin cambios y `pubspec.lock` idéntico al HEAD. Evidencias en
  `/tmp/opencode/hevywork-t001-cierre/`.
- Sin commit, push, reset, rebase, revert, clean ni reescritura. Solo se actualizaron
  `memory.md` y este `tasks.md`. **Resultado: T-001 IMPLEMENTADA — PENDIENTE DE
  REVISIÓN FINAL**, sin declarar aprobación unilateral.

### Veredicto de revisión final — 2026-11-23

- **APROBADO**, sin hallazgos bloqueantes, mayores ni menores. Se aceptan CA-01…
  CA-04 y el cierre documental de Q-007/D-119.
- Limitaciones no bloqueantes: los resultados de puerta son los declarados por el
  implementador; el revisor trabajó en solo lectura y no tuvo acceso a `/tmp` para
  reejecutar/inspeccionar esas evidencias.
- Supabase real, RLS, Storage y segunda réplica quedan diferidos al alcance
  posterior ya delimitado; este veredicto no los declara verificados.
- Se habilita el inicio serial de **T-002**, sin reabrir diseño ni CA.

## T-002 — Reproducir y corregir datos/geometría del gráfico

- **Estado:** **APROBADA POR EL REVISOR — 2026-11-24**. CA-05…CA-08 aceptados,
  sin hallazgos bloqueantes ni mayores; una observación menor no bloqueante queda
  registrada abajo, sin reabrir la tarea.
- **Trazabilidad:** US-01, FR-01/FR-02/FR-15, SCR-06; NFR-04/NFR-05/NFR-06.
- **Dependencias:** T-001 ya está aprobada; no hay dependencia de código entre
  ambas. Debe terminar y aprobarse antes de T-003. Sin migraciones, dependencias,
  commits/push, PNG ni goldens.
- **Archivos de producción previstos:** `lib/ui/widgets/exercise_progress_chart.dart`.
  `lib/ui/views/exercise_info_view.dart` solo si hace falta ajustar la integración
  de constraints; no se prevén cambios en `lib/domain/exercise_stats.dart` ni
  `lib/ui/widgets/chart_enums.dart`.
- **Pruebas previstas:** `test/exercise_progress_chart_test.dart` como foco;
  `test/exercise_info_view_test.dart` para integración si hace falta; conservar y
  ejecutar como regresión `test/exercise_stats_test.dart` y
  `test/t002_chart_format_test.dart` de la 021.

### Criterios de aceptación

- **CA-05:** **Given** cinco o más sesiones válidas con fechas conocidas, **When**
  se pinta el gráfico, **Then** una regresión sin golden demuestra primero la
  posición incorrecta y después exige un nodo por punto, x estrictamente creciente,
  todos dentro del ancho real y área/destacado cerrados en el último nodo. Cubrir
  también 2, 4, 6 y 12 puntos.
- **CA-06:** **Given** un padre más estrecho que `MediaQuery` y viewports de 320 y
  375 dp, **When** se calcula el painter, **Then** usa las restricciones reales,
  no produce overflow y conserva la correspondencia entre puntos y fechas.
- **CA-07:** **Given** una serie cronológica cuyo último valor es menor que el
  primero, **When** se muestra el delta, **Then** conserva el signo negativo y los
  puntos del dominio/ventanas aprobados no cambian.
- **CA-08:** **Given** fechas reales y la ventana «Todo», **When** se pintan eje e
  insights, **Then** hay como máximo cuatro etiquetas `dd/MM` —con año si hace
  falta— sin duplicados ni overflow y se oculta cualquier frecuencia cero artificial
  en lugar de mostrar `0x / semana`.

### Encargo refinado contra el código vigente — 2026-11-23

No se reabren DESIGN ni CA-05…CA-08. La ejecución debe seguir este orden:

1. **Rojo geométrico antes del fix.** Con más de cuatro puntos, obtener las
   posiciones o llamadas de pintura reales y demostrar duplicados/no crecimiento.
   Hoy `_computeXPositions()` devuelve cuatro x para todo `points.length >= 2` y
   el painter cambia desde `i = 4` a `i * width / (points.length - 1)`. No vale
   como única regresión comprobar que el widget existe o que no lanza overflow.
2. **Una sola geometría para todo el painter.** Para 2/4/6/12 puntos, exigir un
   nodo por punto, `x.length == points.length`, x estrictamente creciente y
   `0 <= x <= anchoReal`. Línea, área, nodos y destacado deben consumir la misma
   distribución cronológica por índice; el cierre del área y las dos circunferencias
   del destacado terminan en `nodes.last`, no en `xPositions.last` de una lista
   auxiliar. Comprobar también los nodos dentro del alto útil del canvas conforme
   al DESIGN.
3. **Constraints reales.** Sustituir el ancho derivado de
   `MediaQuery.of(context).size.width` por el que realmente recibe el chart
   (`LayoutBuilder` o equivalente). Probar un padre explícitamente más estrecho que MediaQuery y
   viewports/padres a 320 y 375 dp, sin excepción/overflow y conservando la
   correspondencia punto-fecha. Repetir con cambio de ancho y mismo número de
   puntos: `shouldRepaint` vigente solo compara longitud/min/max/window/metric y no
   debe dejar geometría obsoleta al cambiar valores, fechas, x o tamaño.
4. **Dominio 021 intacto.** No cambiar `exerciseProgressPoints`, el filtrado de
   ventanas, `periodDelta`, `weeklyFrequency`, `formatChartDeltaKg` ni los valores
   devueltos por `progressChartPoints`. La inspección actual muestra que
   `PeriodDelta.absolute` ya contiene la resta con signo y el formateador ya admite
   negativos: CA-07 necesita una regresión de UI con último valor menor que el
   primero, no convertirlo a magnitud ni modificar dominio por una suposición
   histórica. Solo el rojo geométrico >4 es obligatorio antes del fix; los demás
   comportamientos ya correctos se caracterizan sin romperlos.
5. **Fechas reales y frecuencia.** Reemplazar las etiquetas inferiores fijas
   `1M/3M/6M/<ventana>` por fechas de puntos representativos, como máximo cuatro,
   incluyendo primer/último punto cuando sean fechas distintas. Usar `dd/MM`,
   añadir año cuando el rango lo haga necesario y deduplicar sesiones del mismo
   día. Probar rango de años cruzados, más de cuatro fechas y 320 dp sin overflow.
   No eliminar el título de ventana seleccionada ni confundirlo con el eje.
6. **«Todo» sin cero artificial.** `progressWindowDays(all)` devuelve 0 y
   `weeklyFrequency` devuelve entonces 0. En ese caso no se crea el insight de
   frecuencia ni aparece `0x / semana`; en ventanas finitas se conserva el cálculo
   actual, incluida la expectativa `0.16x / semana` de `t002_chart_format_test`.
   Cero/un punto mantiene el estado vacío sin plot/insights.

**Seam de prueba/API:** mantener el constructor y callbacks de
`ExerciseProgressChart`, las claves públicas existentes y las funciones de dominio.
La primera prueba roja puede inspeccionar el `CustomPaint.painter` vigente y sus
posiciones/llamadas con un canvas de registro de prueba. Para la solución se permite
extraer una geometría pura `@visibleForTesting` —nodos, área y destacado— consumida
realmente por el painter, o añadir claves semánticas al eje si facilitan contar las
etiquetas. No exponer una API de dominio nueva ni añadir mockito/goldens. Una prueba
que solo compare una nueva helper consigo misma no demuestra el rojo original.

**Regresiones dirigidas mínimas antes de la puerta común:** chart, stats y
`t002_chart_format_test`; añadir ficha si se modifica su integración. Al cierre se
mantiene obligatoria la selección completa no golden + `flutter analyze`.

**Riesgos acotados:** acceder a un painter privado desde prueba es frágil; centralizar
solo x pero olvidar área/destacado; `shouldRepaint` obsoleto tras resize; etiquetas
duplicadas en sesiones del mismo día o con año truncado; ocultar también frecuencias
finitas válidas; y romper expectativas 021 al «arreglar» un delta que ya conserva
el signo.

**Estado Git de entrega:** al cerrar esta planificación HEAD es
`d227ebcbb13355cc4561a9c91b7ae2ec5db27956` (`fix`), distinto del hash histórico
de D-119; la transición no se atribuye ni se reescribe. D-119 no cubre ese nuevo
hash ni habilita commits/push. El implementador debe conservarlo y trabajar sin
nuevas operaciones de este tipo.

### Implementación — 2026-11-24

- **Reanudación e integridad:** se conservó el trabajo parcial válido sin reiniciar
  planificación. HEAD permaneció en `d227ebcbb13355cc4561a9c91b7ae2ec5db27956`
  durante la interrupción; no hay otra transición que atribuir. No se ejecutaron
  commit, push, reset, rebase, revert ni clean.
- **CA-05, rojo→verde:** antes del fix, una prueba con seis sesiones ejecutó el
  painter real sobre `TestRecordingCanvas` y falló porque el quinto nodo retrocedía:
  `Expected: a value less than <236.0>`, `Actual: <295.0>`, salida 1. Evidencia:
  `/tmp/opencode/hevywork-t002/red-geometry.txt`. La misma prueba terminó 1/1 verde
  tras el fix (`green-geometry-final.txt`). Las regresiones de 2/4/6/12 puntos
  comprueban un nodo por punto, x estrictamente creciente dentro del canvas, nodos
  dentro del alto, identidad de paths consumidos y dos circunferencias destacadas en
  `nodes.last`; el área termina horizontal y verticalmente en el cierre previsto.
- **CA-06:** `LayoutBuilder` sustituye el ancho de `MediaQuery`. Los casos con padre
  24 dp más estrecho que viewports de 320/375 dp verifican el ancho real y la
  alineación del eje. Otra regresión cambia valores, fechas y ancho con el mismo
  número de puntos y exige `shouldRepaint`; el caso sin cambios no repinta.
- **CA-07:** una serie desordenada de 100 → 80 kg conserva los puntos cronológicos,
  la ventana de 90 días y muestra `-20.0 kg`. No se modificó dominio ni se cambió el
  signo a magnitud. Las regresiones de `exercise_stats` y `t002_chart_format` siguen
  verdes.
- **CA-08, segundo rojo→verde:** el eje usa días únicos representativos, como máximo
  cuatro, con primer/último día y año al cruzar años. La primera versión con cuatro
  fechas completas falló a 320 dp por `A RenderFlex overflowed by 170 pixels on the
  right`; `FittedBox` ajusta las fechas sin truncarlas y el caso pasó a verde. «Todo»
  omite el insight de frecuencia; una ventana finita conserva `0.16x / semana` y los
  estados de cero/un punto permanecen vacíos. Se registra **D-120** en `memory.md`.
- **Archivos de implementación:** `lib/ui/widgets/exercise_progress_chart.dart` y
  `test/exercise_progress_chart_test.dart`, además de esta ficha y `memory.md`. No fue
  necesario modificar `exercise_info_view.dart`, `exercise_stats.dart` ni
  `chart_enums.dart`; se conservaron T-001, specs, planificación y trabajo ajeno.
- **Pruebas dirigidas:** chart **17/17**; chart + stats + formato 021 **37/37**;
  esas tres suites más `exercise_info_view_test` y `routine_detail_view_test`,
  **64/64**. Todas con `--exclude-tags golden` cuando corresponde y sin skips.
- **Puerta completa:** `flutter test --exclude-tags golden --reporter json` → salida
  0, `done.success=true`, **65/65 suites**, **735 pruebas reales verdes**, 0 fallos,
  0 skips y 0 goldens iniciados. `testStart=testDone=844`, incluidos 109 eventos
  ocultos del runner. Evidencias: `/tmp/opencode/hevywork-t002/full-test.json` y
  `full-test-summary.txt`.
- **Análisis e higiene:** `flutter analyze` → 0 incidencias; format check y
  `git diff --check` limpios. `pubspec.lock` y los **33 PNG** conservan sus hashes
  iniciales. Sin dependencias, migraciones, goldens, skips ni timeouts de prueba.
- **Resultado:** CA-05…CA-08 implementados y puerta verde. **T-002 IMPLEMENTADA —
  PENDIENTE DE REVISIÓN OBLIGATORIA**; no se inicia T-003 ni se declara aprobación.

### Veredicto de revisión — 2026-11-24

- **APROBADO**, sin hallazgos bloqueantes ni mayores. CA-05…CA-08 quedan aceptados
  y T-002 no se reabre.
- **Observación menor no bloqueante:** la regresión de fechas a 320 dp no ejercita
  `textScaler` 1.3 ni la escala efectiva aplicada por `FittedBox`. El revisor
  recomienda caracterizar después la legibilidad según DESIGN §9.
- Seguimiento diferido, **fuera de T-003**: no se añade trabajo de chart, no cambia
  la puerta aprobada ni crea una dependencia para persistencia/timers.

## T-003 — Persistir descanso y aplicar opción C con timers independientes

- **Estado:** **APROBADA POR EL REVISOR — 2026-11-25**, sin hallazgos
  bloqueantes, mayores ni menores. CA-09…CA-12 quedan aceptados y T-004 ya puede
  iniciarse; las limitaciones de evidencia se conservan en el veredicto posterior.
- **Trazabilidad:** US-02, FR-03/FR-04/FR-11, SCR-03/SCR-06;
  NFR-01/NFR-03/NFR-04/NFR-05/NFR-07.
- **Dependencias:** T-002 ya aprobada. Precede a T-004 por la secuencia drift.
  T-006 activa la réplica remota; esta tarea no encola columnas remotas todavía
  inexistentes ni añade migración Supabase.
- **Migración:** una sola migración drift **18→19**, crea `exercise_preferences`
  completa y añade `rest_ends_at/rest_paused_seconds` a `workout_exercises`; migra
  descansos de catálogo distintos de 90 y ejecuta `build_runner` en implementación.
- **Producción prevista:** `lib/data/local/tables/exercise_preferences.dart` (nueva),
  `lib/data/local/tables/workouts.dart`, `lib/data/local/database.dart` y el generado
  `lib/data/local/database.g.dart`; `lib/data/repositories/catalog_repository.dart`,
  `lib/data/repositories/workout_repository.dart`, `lib/domain/rest_timer.dart`,
  `lib/domain/services/rest_notifier.dart`, `lib/ui/views/exercise_info_view.dart` y
  `lib/ui/views/live_workout_view.dart`. No tocar chart, PNG, lock ni whitelist remota.
- **Pruebas previstas:** `test/migration_test.dart`,
  `test/catalog_repository_test.dart`, `test/workout_repository_test.dart`,
  `test/rest_timer_test.dart`, `test/rest_notifier_test.dart`,
  `test/exercise_info_view_test.dart` y `test/live_workout_view_test.dart`; conservar
  las regresiones previas y añadir integración/sync solo si se toca ese código.

### Criterios de aceptación

- **CA-09:** **Given** un ejercicio con descanso inicial conocido, **When** se
  cambia en la ficha, se desmonta y se vuelve a abrir, **Then** se lee el nuevo
  valor persistido y no se inicia ni modifica un countdown desde la ficha.
- **CA-10:** **Given** una tarjeta live con countdown corriendo o en pausa,
  **When** se edita su descanso, **Then** en la misma interacción se persisten el
  nuevo predeterminado y el nuevo restante visible; una segunda serie y una
  reapertura usan el predeterminado actualizado.
- **CA-11:** **Given** una tarjeta sin countdown o una acción pausar/reanudar/
  saltar, **When** se ejecuta, **Then** solo cambia el estado que corresponde y el
  predeterminado permanece intacto; los límites 15–300 s no producen tiempo
  restante negativo y el restante recibe el delta realmente aplicado al default.
- **CA-12:** **Given** varias tarjetas y un reloj fijo, **When** coexisten timers
  o cambia el ciclo de vida, **Then** cada countdown conserva su
  `workoutExerciseId`, corre simultáneamente y no depende de ticks; el global solo
  funciona como fallback legacy hasta terminar, saltarse o iniciar uno asociado.

### Encargo refinado contra el código vigente — 2026-11-24

No se reabren producto, DESIGN ni CA-09…CA-12. La observación de chart de T-002
queda explícitamente fuera. El trabajo aprobado de T-002 está aún sin commitear y
debe conservarse.

#### A. Orden obligatorio de cambios

1. Conservar evidencia inicial de Git/archivos y obtener rojos ejecutables del
   comportamiento actual cuando sea posible: ficha que olvida al remontar, ajuste
   live que no cambia el predeterminado de la serie siguiente y dos tarjetas que
   terminan compartiendo el timer del workout. No borrar las pruebas legacy: las
   que describen el modelo nuevo se adaptan a `workout_exercise`; el global recibe
   cobertura específica de fallback.
2. Crear las tablas/columnas y el paso 18→19 completos, registrar la nueva tabla en
   `@DriftDatabase` y **después** ejecutar una sola vez
   `dart run build_runner build --delete-conflicting-outputs`. No editar a mano
   `database.g.dart`, no crear v20/v21 ni SQL Supabase.
3. Implementar primero dominio puro y repositorios con pruebas de migración,
   preferencias, estados y opción C; después conectar ficha, LiveWorkout y avisos.
   Una corrección de UI no debe duplicar reglas ya cubiertas en dominio/repositorio.
4. Ejecutar regresiones dirigidas y, al cierre, la puerta completa
   `flutter test --exclude-tags golden` + `flutter analyze`. Sin skips, dependencias,
   PNG/goldens, commits ni push.

#### B. Migración drift 18→19 y conservación

- `exercise_preferences` se crea ya con su contrato final de `docs/db.md`: `id` PK,
  `local_user_id`, `exercise_id`, `rest_seconds` nullable, triplete muscular
  nullable, `created_at/updated_at`, `UNIQUE(local_user_id, exercise_id)`, rango
  `NULL o 15–300` y consistencia muscular todo-nulo/todo-no-nulo. T-003 solo escribe
  descanso; no adelanta la UI ni las reglas musculares de T-005.
- `workout_exercises` recibe `rest_ends_at` y `rest_paused_seconds`, ambos nullable,
  con checks `rest_paused_seconds >= 0` y prohibición de ambos no nulos. No se añaden
  a `workouts`, que conserva sus dos columnas legacy.
- En `onUpgrade`, `from < 19` usa las guardas idempotentes existentes para tabla y
  columnas. La copia toma el `local_user_id` del perfil único y solo los valores de
  `exercises.rest_seconds != 90`: inserta una preferencia por ejercicio, con UUID,
  timestamps y `INSERT OR IGNORE`/upsert que no duplica ni pisa una fila dejada por
  una migración interrumpida. No crea usuarios ni copia el valor 90 como override.
- No se reescribe `exercises.rest_seconds`: queda legacy para catálogo. Tampoco se
  copia `workouts.rest_*` a un ejercicio arbitrario ni se borra durante la apertura.
  Workouts, ejercicios, series, historial, cola y payloads anteriores deben quedar
  byte/lógicamente intactos salvo las nuevas filas/columnas aprobadas.
- Adaptar las expectativas mecánicas `user_version` 18→19 en `migration_test.dart`
  y añadir una base v18 real/simulada con descansos 90/120/15, perfil conocido,
  historial y cola. Comprobar copia selectiva, propietario, unicidad, checks,
  idempotencia, generated v19 y conservación. Sembrar después una preferencia en
  una base creada directamente como v19: `onCreate` no ejecuta backfill.

#### C. Preferencia y descanso efectivo reactivo

- `CatalogRepository.updateRestSeconds` deja de escribir el maestro `exercises` para
  catálogo: valida 15–300 y hace upsert solo de `rest_seconds` + `updated_at` en la
  preferencia del usuario/ejercicio, conservando el triplete muscular. El valor 90
  es válido; la limpieza de filas vacías corresponde a las operaciones nullable de
  T-005, no a esta mutación entera.
- Exponer lectura y `watch` del descanso efectivo por usuario/ejercicio. En toda
  pantalla con base real, catálogo usa **`preference.restSeconds ?? 90`**, nunca una
  segunda lectura del legacy. `workout_sets.rest_seconds` sigue siendo el override
  planificado de esa serie y `exercises.rest_seconds` no se vuelve a escribir en T-003.
- `watchExercises` debe reaccionar también a `exercise_preferences` y proporcionar a
  LiveWorkout el valor efectivo sin romper su forma de record `(item, exercise)` ni
  el consumo de `TrainView`; se permite proyectar una copia de `Exercise` con el rest
  efectivo o un seam equivalente. El arranque de un descanso resuelve el valor fresco
  en ese momento, no una copia obsoleta; un override planificado no nulo conserva
  prioridad.
- `ExerciseInfoView` sustituye su `setState`-only por lectura/watch y escritura del
  repositorio, cancelando suscripciones al desmontar. Mantener `rest-detail-*`.
  Remontar recupera la preferencia y cambiarla no toca `rest_ends_at`,
  `rest_paused_seconds` ni el countdown legacy. Un cambio desde ficha sí actualiza
  el predeterminado visible/usable en Live, pero no reinicia un timer ya activo.
- Las pruebas actuales que insertan directamente un `Exercise(restSeconds: 120)` en
  una base v19 deben sembrar también su preferencia 120 y limpiar/restaurar
  preferencias entre casos; no se debe reintroducir el fallback legacy para hacerlas
  pasar.

#### D. Timers por `workoutExerciseId` y opción C

- Mantener `RestTimer` anclado a `DateTime`: **idle** = ambos nulos/módulo oculto;
  **running** = solo `rest_ends_at` futuro; **paused** = solo `rest_paused_seconds`;
  **done** = `rest_ends_at` pasado y restante cero. Skip/clear pasa a idle; un nuevo
  set que no sea warmup arranca/reinicia solo su tarjeta. Guardar/restaurar no usa
  decrementos de ticks ni altera otros items.
- Centralizar la opción C en una función pura con un único `now` y probarla con reloj
  fijo. Para running/paused:
  `newDefault = clamp(oldDefault + requestedDelta, 15, 300)`,
  `appliedDelta = newDefault - oldDefault` y
  `newRemaining = max(0, remainingAt(now) + appliedDelta)`.
  Se persiste `newDefault` y se reconstruye `endsAt = now + newRemaining` o el restante
  pausado, conservando fase. Nunca se asigna `newDefault = newRemaining` ni se aplica
  dos veces el delta. En los límites, el restante recibe el delta efectivo —incluido
  cero— y puede llegar a cero, nunca a negativo.
- La mutación de predeterminado + countdown se coordina en una única transacción
  local de repositorio/servicio compartido; no se muestra éxito con solo una mitad
  persistida y no espera red. Pausar/reanudar/saltar no cambia preferencia. Idle/done
  no inventan una opción C: pausar un done no lo convierte en `paused(0)` y una
  tarjeta idle solo arranca por la acción de serie prevista.
- Una tarjeta running/paused muestra `DESCANSO` + nombre, tiempo tabular y controles
  `−15/+15/+30`, pausa/reanudación y salto; done queda visible como `LISTO` hasta
  clear/skip. Las claves de controles se scopean por `workoutExerciseId`, por ejemplo
  `rest-plus-<id>`, para poder actuar sobre dos módulos simultáneos. El módulo vive en
  la tarjeta expandida, no en `_summaryStrip`; colapsar solo oculta presentación.
- Añadir ejercicio deja su timer idle; borrarlo elimina su fila. **Reemplazar** un
  ejercicio limpia sus dos campos de timer para no heredar el countdown del ejercicio
  anterior. Dos items del mismo `exerciseId` comparten predeterminado, pero un ajuste
  modifica solo el countdown del `workoutExerciseId` pulsado.

#### E. Fallback legacy, ciclo de vida y notificaciones

- El método/estado antiguo de `workouts` queda explícitamente separado como legacy.
  No se migra a un item ni recibe opción C por carecer de ejercicio asociado. La antigua
  píldora/módulo global solo puede representarlo mientras no haya pasado a done, no se
  haya saltado y no se inicie ningún timer asociado; esos tres caminos lo retiran de la
  UI y limpian ambos campos legacy sin tocar preferencias. El modelo nuevo no vuelve a
  escribir el global; iniciar un timer asociado también cancela el aviso legacy.
- El ticker existente solo actualiza `now` y evalúa transiciones por item. Sustituir
  `_restDismissed/_lastRestPhase` globales por estado por `workoutExerciseId`, para que
  dos timers lleguen a done y alerten una vez cada uno, sin aviso repetido en cada tick.
- `RestNotifier` deja de compartir el ID fijo 1 y una única bandera para el modelo nuevo.
  Usar una clave por `workoutExerciseId` y un ID entero **determinista entre procesos**;
  reservar la clave/ID legacy para el fallback. `scheduleAt`, `cancel`, `alertNow` y
  `resetAlertFlag` deben dirigirse a esa clave. Al ir a background se programa cada
  running futuro, no los paused/idle; al volver se cancelan los avisos gestionados.
  Pausa/skip/clear/done y nuevo start cancelan o reprograman solo la clave afectada.
- Para pruebas se permite inyectar reloj y notifier/fake en `LiveWorkoutView`, sin nueva
  dependencia. Verificar coexistencia, reanudación con `endsAt` absoluto, pausa congelada,
  background/resume y una alerta por item. El fallo de permiso/plataforma sigue sin
  romper el entrenamiento.
- Controles nuevos/tocados con targets ≥44 dp (los actuales `_restAction` y botones de
  ficha usan 36), labels/tooltips y `tabular-nums`. Comprobar SCR-03/SCR-06 a 320/375 dp
  y `textScaler` 1.3 sin overflow; no incluir el chart ni su `FittedBox` en este trabajo.

#### F. Límite de sincronización y pruebas de cierre

- No modificar `remoteColumns`, `sync_payload.dart`, `sync_queue`, migraciones Supabase
  ni `_exercisePayload` para introducir los campos nuevos. Guardar preferencia/timer no
  llama al enqueuer ni crea mutaciones remotas; conservar la regla de no tocar
  `updated_at` de workout/workout_exercise por estado local salvo que un contrato v19
  explícito lo exija. `exercise_preferences.updated_at` sí cambia en cada mutación.
- **Migración/repositorio:** upgrade real e interrumpido, checks running/paused/done/
  idle, preferencia efectiva/streams, rango invocado con 14/301, preservación muscular,
  payload/cola sin entradas nuevas y `updated_at` esperado.
- **Dominio:** running/paused, ±15/+30, topes 15/300 con delta efectivo, restante a cero,
  idle/done y reanudación con reloj fijo.
- **Ficha:** cambio → desmontar → remontar, persistencia entre dos instancias, countdown
  previo intacto y reactividad del predeterminado en Live.
- **Live:** dos ejercicios simultáneos con distinto restante; cada control actúa solo en
  su ID; opción C persiste ambas mitades y la segunda serie sin override usa el nuevo
  default; pausa/reanudación/skip conservan default; remontar restaura estados; warmup no
  arranca; replace limpia; global legacy termina/salta/se desplaza al iniciar asociado.
- **Avisos/responsive:** IDs estables/distintos y cancelación por clave, alertas no
  duplicadas, schedule/cancel en ciclo de vida, 320/375 + textScaler 1.3 y targets 44 dp.

**Riesgos concretos:** backfill que copia 90 o duplica filas; lectura legacy que deja
ficha/Live divergentes; upsert que borra músculos de T-005; dos escrituras no atómicas;
delta crudo en vez de delta efectivo; timer compartido por `exerciseId` en vez de
`workoutExerciseId`; reemplazo que hereda countdown; ID de notificación no estable o
cancelación de otro timer; global legacy que reaparece tras done; suites antiguas que
siguen leyendo `workouts.rest_*` sin distinguir fallback; y actualizar generated antes de
terminar el esquema.

### Registro de implementación — 2026-11-25

- **CA-09:** la ficha lee/escribe `exercise_preferences`, recupera el valor tras
  desmontar y conserva intactos countdown, `workout_exercises.updated_at`, valor
  legacy y cola. El rojo inicial de reapertura quedó en
  `/tmp/opencode/hevywork-t003/red-info-reopen.txt`.
- **CA-10/CA-11:** opción C pura con delta efectivo y topes 15–300; preferencia y
  countdown se escriben en una transacción local. La segunda serie y la reapertura
  usan el nuevo default; pausa/reanudar/skip no lo alteran y done/idle no inventan
  ajustes. Los rojos iniciales de segunda serie y dos items están en
  `red-live-second-set.txt` y `red-live-two-items.txt`.
- **CA-12:** módulos por `workoutExerciseId`, reloj absoluto y notifier fake
  inyectable; coexistencia, controles aislados, warmup, replace, reanudación,
  legacy acotado, background/resume y una alerta por item tienen regresiones.
  `RestNotifier` reserva legacy/ID 1 y deriva IDs FNV-1a estables para items.
- **Datos:** solo drift 18→19 y su generado. La generación recuperada terminó en
  43 s con 315 outputs; el aviso del runner indica que la opción retirada
  `--delete-conflicting-outputs` fue ignorada. No hubo regeneraciones posteriores
  porque el esquema no volvió a cambiar. Backfill selectivo !=90, idempotencia,
  checks y conservación quedaron cubiertos.
- **Responsive:** controles tocados ≥44 dp; Live y ficha pasan 320/375 dp con
  `textScaler` 1.3. El encabezado de activación usa `Wrap` para evitar overflow;
  no se modificó el chart ni su observación diferida de T-002.
- **Pruebas:** lote dominio/datos/ficha **119/119**, Live **25/25**, ficha final
  **20/20**, notifier **3/3** y workout tras lint **52/52**. Puerta final
  `flutter test --exclude-tags golden --reporter expanded`: **758/758, salida 0**;
  `flutter analyze`: **0 incidencias, salida 0**. Formato y `git diff --check`
  limpios. Evidencias en `/tmp/opencode/hevywork-t003/full-gate-test-final.txt`,
  `full-gate-test-final.exit`, `full-gate-analyze.txt` y
  `full-gate-analyze.exit`.
- **Límites:** sin cambios en sync/payloads/whitelist/cola, Supabase, dependencias,
  lock, PNG/goldens, skips ni timeouts de pruebas. `pubspec.lock` y hashes de PNG
  fuente coinciden con el inicio; HEAD sigue en
  `d227ebcbb13355cc4561a9c91b7ae2ec5db27956`, sin commits/push ni operaciones
  destructivas. Se conservaron T-001/T-002, la 021 y el trabajo ajeno.
- **Cierre:** implementación completada con CA-09…CA-12 cubiertos; queda
  **pendiente de revisión independiente**, no aprobada. Decisiones D-121…D-123 y
  bitácora completa en `memory.md`. Sin bloqueos ni preguntas abiertas.

### Veredicto de revisión — 2026-11-25

- **APROBADO**, sin hallazgos bloqueantes, mayores ni menores. CA-09…CA-12 quedan
  aceptados: migración v19/backfill/checks, opción C transaccional, estados y timers
  independientes, fallback legacy, notificaciones, responsive y ausencia de sync
  anticipado. T-003 no se reabre.
- **Limitaciones de evidencia, no nuevos hallazgos:** revisor en solo lectura;
  758/758 pruebas no golden y `flutter analyze` sin incidencias son resultados
  declarados por el implementador, no una repetición independiente; el diff Git
  completo no fue reconstruible por el revisor. Durante su revisión HEAD permaneció
  en `d227ebcbb13355cc4561a9c91b7ae2ec5db27956`, sin cambios.
- Al planificar T-004 se observó HEAD `1e22b4af5967fb585c004ea5aa2eee15766d580d`
  (`T4`), una posición por delante de `origin/2.2.0` (`d227ebc…`). Se registra sin
  atribuir la transición ni autoría, sin reescribir historial y sin ampliar D-119.
  La prohibición de commits/push nuevos sigue vigente para T-004.
- **Siguiente:** `tarea_actual: T-004`. T-004 deberá superar su propia puerta y
  revisión independiente; este veredicto no aprueba producción futura.

## T-004 — Crear personalizados locales con imagen e integrarlos en catálogo

- **Estado:** **IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL (2026-11-27)**; T-003
  está aprobada. El último revisor confirmó corregidos todos los defectos técnicos,
  sin nuevos hallazgos bloqueantes/mayores/menores; su único rechazo restante era
  Q-008, cerrada por D-135. El cierre documental del implementador posterior a D-135
  está completado; debe obtenerse un nuevo veredicto final independiente, sin declarar
  aprobación ni iniciar T-005.
- **Trazabilidad:** US-03, FR-05/FR-06/FR-13/FR-14/FR-17,
  SCR-06/SCR-07/SCR-08; NFR-01…NFR-06.
- **Dependencias:** T-003 y contratos v19/v20 de `docs/db.md`. No requiere T-001
  para guardado local; T-006 activa su sincronización. Precede a T-005 por el modelo
  custom y a T-006 por la secuencia drift.
- **Migración:** una sola drift **19→20**, extiende `exercises` con origen,
  propietario, metadata/estado de imagen y `updated_at`; después ejecuta una sola
  generación `build_runner`. Sin SQL remoto ni edición manual del generado.
- **Archivos relevantes:** `tables/exercises.dart`, `database.dart` y su generado;
  dominio puro de custom/imagen, almacenamiento local inyectable,
  `CatalogRepository`, `WorkoutRepository`, `CatalogView`, `ExercisePicker`,
  `ExerciseInfoView`, `CustomExerciseEditorView` nueva, `ExerciseThumb`/
  `ThumbFallback`, reanudación mínima de rutinas y configuración existente de
  `image_picker` en Android/iOS. Pruebas de dominio, repositorio, migración, editor,
  catálogo/selector, ficha, miniaturas, rutinas y workouts.

### Criterios de aceptación

- **CA-13:** **Given** nombre, objetivo, equipo y parte del cuerpo válidos,
  secundarios opcionales y descanso inicial de 90 s, **When** el usuario guarda sin
  red, **Then** el custom `custom_<uuid>` queda disponible de inmediato, sobrevive
  a reapertura y aparece en búsqueda/selección con páginas de 50 sin alterar el
  asset; el rango 15–300 s y los campos obligatorios se validan.
- **CA-14:** **Given** galería o cámara, **When** la selección es válida, **Then**
  los bytes/ruta local y MIME se conservan y la miniatura/ficha muestran esa imagen;
  **When** no hay imagen o aún no está disponible, **Then** aparece `ThumbFallback`
  tonal con mancuerna y el guardado sigue permitido.
- **CA-15:** **Given** permiso denegado, cámara no disponible, MIME no soportado o
  archivo vacío/>2 MiB, **When** falla la selección, **Then** se informa en español
  y se conservan borrador e imagen anterior; **Given** un guardado repetido,
  **When** está en curso, **Then** no crea duplicados.
- **CA-16:** **Given** una base v19, **When** se aplica v20, **Then** conserva
  catálogo/historial/preferencias, exige `local_user_id` en todo custom y pasa
  migración + `build_runner`; no hay dependencias ni PNG nuevos.

### Encargo refinado contra el código vigente — 2026-11-25

No se reabren producto, DESIGN, CA-13…CA-16 ni el borrado ya excluido por la spec.
T-003 está aprobada. Al iniciar esta delimitación la worktree estaba limpia y HEAD
era `1e22b4af5967fb585c004ea5aa2eee15766d580d` (`T4`), una posición por delante de
`origin/2.2.0`; se conserva sin atribuir la transición desde el HEAD revisado.

Evidencia estática que el implementador debe convertir en pruebas, sin repetir la
suite durante planificación:

- `Exercises` aún no tiene origen/propietario/media remota prevista ni `updated_at`;
  `schemaVersion` es 19. No existe `CustomExerciseEditorView`.
- `CatalogRepository` solo importa/busca el maestro y cachea opciones sin propietario;
  `initializeCatalogIfEmpty` se detiene con cualquier fila. Un custom insertado antes
  de importar el asset no debe bloquear esa importación en v20.
- `CatalogView` pagina de 50, pero `ExercisePicker` solo pide la primera página;
  ambos cargan con futuros y necesitan invalidación/reanudación para reflejar altas y
  ediciones sin perder la consulta activa.
- `ExerciseThumb` y la ficha tratan todo `imagePath` como asset. Para custom deben
  usar `Image.file` con `errorBuilder` a `ThumbFallback`; el maestro conserva
  `Image.asset`/GIF y ningún custom muestra atribución inexistente.
- La ficha, la proyección `watchExercises`, `startRestTimer` y `adjustRestTimer`
  todavía resuelven todo como preferencia/90. En v20, custom usa su propia fila.
- `image_picker` ya está en `pubspec.yaml` y se usa con `pickImage` en otras vistas.
  Faltan `NSCameraUsageDescription`/`NSPhotoLibraryUsageDescription` en iOS y
  `android.permission.CAMERA` en Android. No se añade `permission_handler`.

#### A. Orden obligatorio de cambios

1. Registrar estado/diff inicial y obtener rojos ejecutables cuando sea posible:
   alta/edición inexistentes, custom tratado como asset, descanso custom que cae a
   90 o crea preferencia, selector limitado a 50 y custom que impide inicializar el
   asset. No borrar regresiones T-001…T-003 ni relajar tests para aceptar v20.
2. Completar tabla, checks y el único paso drift 19→20. **Después**, ejecutar una
   sola vez `dart run build_runner build --delete-conflicting-outputs`; no editar a
   mano `database.g.dart`, no crear v21 ni generar antes de cerrar el esquema.
3. Implementar dominio puro de validación/músculos/MIME, almacenamiento de archivos
   inyectable y repositorios. Después conectar editor, miniaturas/ficha, catálogo,
   selector y reanudaciones. La UI no duplica reglas canónicas ni de tamaño/MIME.
4. Añadir solo la configuración de plataforma requerida por el plugin y ejecutar
   regresiones dirigidas. Al cierre, puerta completa `flutter test --exclude-tags
   golden` + `flutter analyze`, sin skips, dependencias, PNG/goldens, commits ni push.

#### B. Migración drift 19→20 y conservación

- `schemaVersion` pasa a 20. En `onUpgrade`, `from < 20` añade mediante las guardas
  idempotentes existentes, en orden compatible con sus checks:
  `origin`, `local_user_id`, `image_storage_path`, `image_mime_type`,
  `image_upload_status` y `updated_at`. No se reconstruye `exercises` ni se ejecuta
  backfill de customs. Una actualización desde v18 ejecuta primero todo el paso v19
  y solo después añade estas columnas.
- `origin` es `NOT NULL DEFAULT 'catalog'` con vocabulario `catalog/custom`.
  `local_user_id` queda `NULL` en catálogo y un **check SQL** exige no nulo en todo
  custom. `updated_at` es obligatorio para custom; `image_upload_status` es `NULL`
  en catálogo y en custom pertenece a `none/pending_upload/uploaded/pending_delete`.
  `image_mime_type` solo admite nulo o `image/jpeg`, `image/png`, `image/webp`.
  Las filas maestras existentes quedan como `catalog`, propietario/status/update
  nulos y con todos sus valores anteriores intactos.
- La migración no toca `rest_seconds`, preferencias, timers, rutinas, workouts,
  series, objetivos, fatiga, cola ni payloads. No crea tabla remota ni índice/
  constraint no aprobado. El ID y los demás invariantes de negocio se validan en el
  repositorio; la propiedad custom obligatoria debe probarse también con SQL crudo,
  no solo mediante una helper que se valide a sí misma.
- `migration_test.dart` actualiza las expectativas mecánicas de versión actual a 20
  sin reescribir el sentido histórico de las pruebas 18→19. Añadir una base v19 real
  o simulada con catálogo, preferencia muscular/descanso, rutina, workout/sets y cola:
  comprobar `user_version=20`, defaults, checks, datos/rows/payloads conservados y
  generated v20. Simular migración interrumpida con un subconjunto de columnas ya
  presentes y `user_version=19`; debe reanudar sin duplicate column ni pérdida.
- Una base creada directamente como v20 no ejecuta migraciones ni backfill. Adaptar
  constructores/fixtures solo por las nuevas columnas generadas; catálogo conserva
  preferencia/90 y custom siempre recibe explícitamente origen, dueño, status y
  `updated_at` válidos.

#### C. Modelo, validación y operaciones de repositorio

- Añadir un valor de dominio para borrador y validación pura, sin widgets ni drift.
  El alta genera con `uuid` ya disponible **`custom_<uuid>`** una sola vez; edición
  conserva ID y `created_at`, y solo permite una fila `origin=custom` del perfil
  actual. Nunca se convierte una fila de catálogo en custom ni se edita el asset.
- Obligatorios recortados/no vacíos: nombre, objetivo, equipo y parte del cuerpo.
  Secundarios son opcionales. Descanso entero 15–300, **90 al crear** y valor actual
  al editar. Guardar sin imagen es válido. Equipo/parte admiten valores nuevos; el
  formulario ofrece los existentes como sugerencias, no como whitelist cerrada.
- Objetivo y secundarios usan el vocabulario reconocido por `kTargetMuscleAliases` y
  `kMuscleAliases`/lista canónica. Normalizar comparaciones a canónico, conservar el
  orden elegido y **rechazar** secundarios duplicados o equivalentes al objetivo;
  no deduplicar silenciosamente ni cambiar el orden. Guardar los secundarios en forma
  canónica JSON (incluido `[]` si no hay) y derivar
  `muscle_group = secondaryCanonico[0]`, u objetivo canónico si la lista está vacía.
  Esta helper será reusable por T-005, pero T-004 no escribe overrides musculares
  de catálogo ni abre SCR-09.
- En custom, `target`, `secondary_muscles`, `muscle_group`, `body_part`, `equipment`
  y `rest_seconds` viven directamente en `exercises`; `gif_path`, `media_id` y
  `attribution` son nulos y no se crean instrucciones. `created_at` se conserva y
  `updated_at` cambia en cada edición efectiva, incluidos descanso e imagen.
- Implementar alta y edición local primero en `CatalogRepository`, con reloj,
  directorio de documentos y picker/archivo inyectables donde facilite pruebas. La
  escritura no consulta Supabase ni espera red. Un guardado en curso bloquea el CTA;
  doble tap no crea dos IDs/filas ni copia dos veces el archivo.
- Toda lectura pública del repositorio —detalle/lotes/nombres, búsqueda, páginas,
  opciones y grupos— limita customs al `localUserId` del perfil actual y siempre
  incluye el maestro. El caché de opciones queda asociado al propietario y se invalida
  tras alta/edición; no mezcla opciones de otro perfil. Ordenar por nombre **e ID**
  para páginas estables con nombres repetidos.
- `initializeCatalogIfEmpty` cuenta solo `origin=catalog` e inserta el asset sin
  borrar ni sobrescribir customs. Probar custom previo + inicialización, segunda
  inicialización sin duplicados y conservación exacta del asset.

#### D. Imagen local, picker y estados de media

- El editor recibe galería/cámara mediante un seam inyectable que usa
  `ImagePicker().pickImage(source: …, maxWidth: 1600, maxHeight: 1600,
  imageQuality: 85)`. Cancelar no cambia el borrador. Capturar excepciones de permiso,
  cámara no disponible y plataforma y mostrar mensajes breves en español, sin exponer
  stack traces ni descartar controladores/selecciones.
- Leer los bytes del `XFile` y validar antes de sustituir estado: no vacíos,
  **≤2 MiB (2 × 1024 × 1024)** y formato JPEG/PNG/WebP. Detectar MIME por firma de
  bytes —no confiar solo en extensión o en un `mimeType` nullable— y rechazar GIF,
  texto, formato desconocido o bytes corruptos detectables. La compresión del plugin
  no exime la comprobación del tamaño final. No añadir decodificador ni dependencia.
- Persistir el archivo validado bajo documentos, en un subdirectorio propio de
  custom, con nombre derivado del `exerciseId` y extensión coherente con su MIME.
  `image_path` es la ruta absoluta local; `image_storage_path` es la clave prevista
  `<localUserId>/<exerciseId>` y nunca esa ruta absoluta. Los bytes permanecen offline
  al cerrar/reabrir; no se guardan solo en caché temporal del picker.
- Modelar el cambio como **conservar/reemplazar/quitar**, no como nullable ambiguo:
  - alta sin imagen y sin operación pendiente: `image_path`, `image_storage_path`,
    `image_mime_type` nulos y status `none`;
  - nueva/reemplazada: archivo local + MIME + clave prevista y `pending_upload`;
  - conservar: no reescribir archivo ni metadata/status;
  - quitar sin subida previa: limpiar metadata local y pasar a `none`; si existe una
    clave remota subida, mostrar fallback y conservar la última clave con
    `pending_delete` para T-006. No borrar el ejercicio ni sus referencias.
- Escribir primero el archivo nuevo y confirmar después la mutación local; si falla
  la base, eliminar solo el archivo nuevo y conservar fila/archivo anteriores. Borrar
  el archivo viejo únicamente tras éxito y cuando sea distinto. Un error de validación,
  picker o guardado conserva borrador e imagen anterior; no deja una fila apuntando a
  un archivo que no se pudo persistir.
- `ExerciseThumb`, vista previa 16:9 y `_localMedia` de ficha eligen `Image.file`
  para custom y `Image.asset` para catálogo. Ruta nula, archivo ausente o fallo de
  decodificación muestran el `ThumbFallback` tonal/mancuerna sin excepción. No crear
  PNG/placeholder nuevo, no atribuir la imagen y no intentar descargarla en T-004.
- Añadir las descripciones de uso de cámara/galería en `ios/Runner/Info.plist` y
  `android.permission.CAMERA` en `android/app/src/main/AndroidManifest.xml`. No hace
  falta micrófono para imagen estática. Permiso denegado/cámara ausente se simula en
  tests; una prueba de plugin no se presenta como prueba de dispositivo real.

#### E. SCR-08, navegación y edición completa

- Crear `CustomExerciseEditorView` con modo alta/edición, app bar y textos aprobados,
  vista previa 16:9, «Galería», «Cámara» y «Quitar imagen» cuando proceda; nombre,
  objetivo simple, secundarios múltiples, equipo/parte con sugerencias editables,
  descanso y CTA «Guardar ejercicio»/«Guardar cambios».
- Los errores aparecen junto al campo, conservando todo el borrador y la selección
  muscular. Cargando imagen muestra progreso dentro de la vista previa sin bloquear
  el resto; guardando bloquea solo el CTA/acciones que puedan duplicar la mutación.
  El aviso pendiente/offline no afirma que ya exista réplica remota.
- Navegar con `MaterialPageRoute` y `RouteSettings.name` exactamente
  `/catalog/custom/new` y `/catalog/custom/<id>/edit`; no añadir router, deep links ni
  rutas globales no solicitadas. «Crear ejercicio» es visible en `CatalogView` sin
  desplazar la búsqueda y mantiene el CTA de entreno libre.
- La ficha ofrece «Editar ejercicio» solo para custom —puede usar su menú existente—
  y abre la edición completa. No mostrar borrado, restauración de catálogo ni el
  editor muscular modal de T-005. Tras guardar, la ficha vuelve a leer/observar la
  fila por ID para actualizar nombre, músculos, equipo/parte, descanso e imagen.
- Formulario y acciones tocadas con targets ≥44 dp, semántica de selección/labels,
  contraste AA y composición usable a 320/375/640/1024 dp con `textScaler` 1.3;
  contenido centrado hasta 640 dp cuando corresponda, teclado/scroll sin overflow.

#### F. Catálogo, selector, descanso y referencias reactivas

- Catálogo y `ExercisePicker` integran customs en búsqueda ≥2 caracteres, filtros,
  contador, miniaturas y páginas de **50**. Añadir al selector scroll/control de
  siguiente página con generación anti-respuestas obsoletas, como ya existe en
  `CatalogView`; seleccionar devuelve el custom completo por `Navigator.pop`.
- Altas/ediciones invalidan resultados y opciones sin borrar texto ni filtros. Usar
  un stream de cambios de `exercises` o recarga al volver con suscripciones canceladas
  y protección de generación; no depender solo del `setState` del editor. Una mutación
  externa al editor debe poder observarse en una vista ya montada.
- **Descanso efectivo:** catálogo mantiene `exercise_preferences.rest_seconds ?? 90`;
  custom usa `exercises.rest_seconds`. `effectiveRestSeconds`, su watch y
  `updateRestSeconds` bifurcan por origen: editar custom actualiza su fila y no crea
  preferencia; editar catálogo no reintroduce escritura legacy. Un custom inexistente
  o de otro perfil no se muta como si fuera maestro.
- Adaptar la proyección `WorkoutRepository.watchExercises`, el arranque sin override
  planificado y `adjustRestTimer` a esa misma regla. La opción C para custom conserva
  la transacción default+timer, pero escribe el default en `exercises`; para catálogo
  sigue en preferencias. `workout_sets.rest_seconds` no nulo conserva prioridad y
  timers, fallback legacy, avisos e `updated_at` de workout/item mantienen T-003.
- Las FK/referencias existentes por texto no cambian: probar añadir el custom desde
  selector a rutina, sesión libre e historial, resolver ficha/nombre/thumb y conservar
  sets/cargas al editar el custom. `watchRoutineCatalog`, `watchExercises` y demás
  joins existentes reaccionan a la fila. En `RoutineDetailView`/editor, que guardan
  snapshots, refrescar por ID al volver de ficha sin perder borradores/series.
- **No hay borrado de personalizados en el editor aprobado.** No añadir botón, método
  de repositorio, cascade ni acción de menú. Quitar/reemplazar imagen sí está aprobado
  y no elimina historial. La orden remota de custom antes de referencias es T-006;
  no improvisar bloqueos o cambios de cola en esta tarea.

#### G. Límite de sincronización y pruebas de cierre

- No modificar `remoteColumns`, `sync_payload.dart`, `sync_engine.dart`, esquema/cola
  de sync, payloads existentes, `main.dart` para activar réplica, migraciones Supabase,
  Storage ni Perfil. Guardar custom/imagen/descanso no llama al enqueuer ni crea una
  mutación remota nueva. Las operaciones preexistentes de rutina/workout conservan su
  comportamiento, sin ampliarlas con los campos v20.
- **Dominio:** trim/obligatorios, 14/15/90/300/301, aliases, duplicados/equivalencia,
  orden y derivación con/sin secundarios; MIME por bytes, 0, exactamente 2 MiB,
  2 MiB+1 y formatos rechazados.
- **Repositorio/migración:** alta offline/reapertura, edición completa, ID/formato,
  propietario/visibilidad, created/updated, conservar/reemplazar/quitar imagen,
  compensación de archivo, sin red/cola, filtro/caché, páginas de 50 estables y asset
  intacto. Upgrade e interrupción v20, custom SQL sin dueño rechazado y toda la
  conservación v19. Comprobar que ningún `image_path` local se serializa a sync.
- **Editor/widget:** galería y cámara, cancelación, permiso/cámara/IOException, archivo
  inválido con borrador e imagen anterior intactos, guardado sin imagen, doble tap,
  edición precargada, rutas nombradas, errores inline, fallback por archivo ausente y
  reactividad de ficha/catálogo/selector con consulta activa.
- **Integración:** custom directo en ficha/live/segunda serie/opción C sin preferencia;
  override planificado prioritario; rutina/workout/historial resuelven referencias y
  no alteran sets/cargas. Responsive en los cuatro breakpoints y textScaler 1.3,
  targets/semántica, sin overflow ni `pumpAndSettle` dependiente de imágenes reales.
- Puerta final obligatoria completa `flutter test --exclude-tags golden` y
  `flutter analyze`; conservar evidencia de salidas, `git diff --check`, lock sin
  cambios y hashes/diff de PNG. Sin nuevas dependencias, assets, skips, goldens,
  commits ni push. T-004 se marca implementada, **no aprobada**, hasta revisión.

**Riesgos concretos:** checks añadidos en orden incompatible o migración interrumpida
que duplica columnas; custom sin propietario aceptado por SQL; caché que mezcla
usuarios; custom que bloquea la importación del asset; paginación inestable con nombres
repetidos; confiar MIME en la extensión; archivo temporal no persistente; reemplazo
que borra la imagen anterior antes de confirmar; ruta local enviada como Storage key;
fallback que intenta cargar un asset absoluto; custom que obtiene 90 por preferencia;
opción C que escribe en la tabla equivocada; doble tap que duplica ID/archivo; vistas
snapshots que conservan datos obsoletos; borrado custom fuera de alcance que rompe FK/
historial; y sincronización/Storage adelantados a T-006.

### Registro de implementación — 2026-11-26

- **CA-13:** alta y edición offline generan/conservan `custom_<uuid>`, propietario y
  `created_at`; validan obligatorios recortados, vocabulario canónico, duplicados y
  descanso 15–300 con inicial 90. Catálogo y selector integran búsqueda, filtros,
  contador, páginas estables de 50 y recarga reactiva. La inicialización cuenta solo
  filas `catalog`, por lo que un custom previo no bloquea ni altera el asset.
- **CA-14/CA-15:** galería/cámara usan el picker existente con 1600×1600 y calidad 85.
  JPEG/PNG/WebP se detectan por bytes, con límite de 2 MiB; los archivos se conservan
  en documentos. Conservar/reemplazar/quitar imagen tiene compensación de archivo y
  `ThumbFallback` para ausencia, pérdida o fallo de decodificación. Permiso denegado,
  cámara/plataforma, archivo inválido y guardado fallido conservan borrador e imagen
  anterior; el guardado en curso impide duplicados.
- **CA-16:** una única migración drift **19→20** añade origen, propietario, metadata/
  estado de imagen y `updated_at`, con checks y guardas idempotentes. Se conservan
  catálogo, preferencias, rutinas, workouts, series, historial y cola, incluida la
  reanudación desde una migración interrumpida. `test/migration_test.dart`:
  **23/23 verdes**. La generación final de `build_runner` terminó con salida 0 en
  56 s y 180 outputs; el runner informó que la opción retirada
  `--delete-conflicting-outputs` fue ignorada. El generado conserva las invariantes
  previas de PK/FK y no se editó manualmente.
- **Descanso y referencias:** custom usa su propia fila en ficha, Live, inicio y
  opción C; catálogo conserva preferencia/90 y el descanso planificado mantiene
  prioridad. Las lecturas/escrituras excluyen customs ajenos. Rutinas, workouts e
  historial resuelven el custom y conservan IDs, sets y cargas al editarlo; editor y
  detalle recargan por ID al volver de ficha sin reconstruir borradores.
- **Reactividad y propietario:** el caché de opciones queda asociado a `localUserId`;
  alta/edición lo invalida mediante `CustomExerciseRepository.onChanged`. Las pruebas
  rojo→verde cubren cambio de perfil, invalidación, descanso ajeno en Live y recargas
  de rutinas. `test/custom_exercise_repository_test.dart`: **13/13 verdes**; las dos
  regresiones individuales de recarga terminaron **1/1** cada una.
- **Pruebas dirigidas:** lote final de 18 suites de dominio, editor, catálogo,
  migración, rutinas, workouts, historial, ficha, Live y Train: **264/264 verdes**,
  salida 0. Evidencia: `/tmp/opencode/hevywork-t004/directed-after-owner-routines.txt`.
- **Puerta final tras formato:** `flutter test --exclude-tags golden --reporter
  expanded` → **806/806 verdes, All tests passed!, salida 0**. `flutter analyze` →
  **No issues found!, salida 0**. Evidencias y códigos:
  `/tmp/opencode/hevywork-t004/full-gate-test-final.txt`,
  `full-gate-test-final.exit`, `full-gate-analyze-final.txt` y
  `full-gate-analyze-final.exit`.
- **Higiene e integridad:** `dart format --output=none --set-exit-if-changed` sobre
  los 24 Dart modificados terminó con **0 cambios**; `git diff --check` quedó limpio.
  Los **91 PNG** del manifiesto conservan sus hashes y `pubspec.lock` mantiene
  `f3f5f644ad10c729c8d4bb812582cb85d19d8c349121853be0f3ecc4bb9ac487`.
  HEAD permanece en `1e22b4af5967fb585c004ea5aa2eee15766d580d`.
- **Límites:** sin borrado custom, SCR-09, instrucciones custom, sincronización,
  Storage, payloads/whitelist, migraciones Supabase, dependencias, assets, skips,
  goldens, commits/push ni operaciones destructivas. No se probaron permisos en un
  dispositivo real; se ejercitaron mediante seams inyectados.
- **Cierre:** CA-13…CA-16 quedan implementados y la puerta está verde. **T-004 queda
  IMPLEMENTADA — PENDIENTE DE REVISIÓN INDEPENDIENTE**, no aprobada. Decisiones
  D-124…D-128 y bitácora completa en `memory.md`; sin bloqueos ni preguntas abiertas.

### Iteración correctora 1 tras RECHAZADO — 2026-11-27

- **Alcance conservado:** se mantiene el trabajo válido de CA-13…CA-16 y las
  decisiones D-124…D-128; no se iniciaron T-005/T-006. Las seis observaciones de la
  revisión se abordaron sin commits, push, reset, rebase, revert ni clean.
- **Imagen realmente decodificable:** `validateCustomImageBytes` es asíncrono y usa
  `ui.instantiateImageCodec`/`getNextFrame` antes de escribir o sustituir bytes.
  Conserva JPEG/PNG/WebP, 1600×1600, calidad 85, límite de 2 MiB y mensajes en
  español. Los fixtures base64 contienen imágenes mínimas reales; estructuras con
  firma válida pero truncadas, sin IDAT/payload o con CRC inválido se rechazan en
  dominio, guardado y editor sin perder borrador, selección ni imagen anterior.
- **Canonicalización:** aliases y valores canónicos son idempotentes en objetivo,
  secundarios, fatiga/mapa y `focusOfExercise`; `pectoralis_major` se clasifica como
  empuje. Sin secundarios, `muscle_group` conserva el objetivo canónico. Las pruebas
  rojas iniciales terminaron con 55 verdes/4 fallos en dominio-músculos y dos fallos
  adicionales fijaron la derivación canónica sin secundarios antes de corregirla.
- **Media y esquema:** `image_has_remote` es metadata booleana local añadida dentro de
  la misma v20 (D-129), no una v21 ni un campo remoto. Hace durable la existencia de
  un objeto ya subido durante un reemplazo pendiente: replace→retirada conserva clave
  y `pending_delete`; retirar una primera imagen nunca subida vuelve a `none`. El
  CHECK de v20 exige `image_upload_status IS NOT NULL` para todo custom, por SQL y
  drift. El generado se reconstruyó con salida 0, 202 outputs y 33 s.
- **Editor:** Objetivo y Secundarios muestran sus errores junto al campo y se añadió el
  aviso exacto «Se sincronizará cuando haya conexión». Cámara válida, cancelación,
  permiso/cámara/IOException, conservación al guardar y transiciones de imagen están
  cubiertos mediante seams inyectados; no se afirma verificación en dispositivo real.
- **Reactividad y matriz:** las dos pruebas de mutación externa con consulta activa
  pasaron 2/2 como caracterización previa, sin requerir fix. Se completaron reapertura
  real de SQLite con bytes en documentos, segunda inicialización del asset con custom
  previo, estados de subida y rechazo SQL de status NULL.
- **Rojo→verde:** repositorio partió de 13 verdes/5 fallos; editor, de 0 verdes/3
  fallos en imagen inválida/errores inline; el SQL NULL también falló antes del CHECK.
  Tras los fixes: repositorio 19/19, editor 18/18, migración 24/24 y lote dirigido
  final 133/133. Evidencias bajo `/tmp/opencode/hevywork-t004-iter1/`, incluidos
  `red-*.txt`, `green-*.txt`, `directed-after-format.txt` y sus códigos de salida.
- **Puerta final:** `flutter test --exclude-tags golden --reporter expanded` →
  **826/826 verdes, All tests passed!, salida 0** (`full-gate-test.txt`). `flutter
  analyze` → **No issues found!, salida 0** (`full-gate-analyze.txt`). El chequeo de
  formato sobre 17 Dart terminó con 0 cambios y `git diff --check` quedó limpio.
- **Integridad:** los 105 PNG del manifiesto inicial conservan hashes y cantidad; no
  hay PNG nuevos ni en diff. `pubspec.lock` mantiene
  `f3f5f644ad10c729c8d4bb812582cb85d19d8c349121853be0f3ecc4bb9ac487`. No se añadieron
  dependencias, assets, skips, goldens, borrado custom, SCR-09, sync/Storage,
  payload/whitelist ni SQL Supabase.
- **Estado Git y proceso:** al inicio/cierre de esta iteración HEAD y `origin/2.2.0`
  son `9c2ec8a2c6f019177996658009d85a7260e098eb`; la worktree estaba limpia al inicio
  y los cambios correctores quedan sin commitear. El reflog previo registra commit/push
  no atribuidos que contradicen el HEAD antes declarado y la regla de proceso. Queda
  registrado como **Q-008**, sin autoautorizar otra transición ni reescribir historia.
- **Cierre:** los seis hallazgos quedan implementados con regresiones verdes. **T-004
  continúa RECHAZADA hasta superar una nueva revisión independiente**; esta iteración
  no la autoaprueba. T-005/T-006 siguen bloqueadas. Decisiones D-129…D-131 y bitácora
  completa en `memory.md`.

### Iteración correctora 2 tras nuevo RECHAZADO — 2026-11-27

- **Alcance conservado:** se mantienen las correcciones aceptadas estáticamente y
  D-124…D-131. Solo se corrigieron los tres nuevos hallazgos y la sincronización de
  una prueba existente necesaria para la puerta; no se iniciaron T-005/T-006 ni se
  tocó Q-008, el historial, sync/Storage, payloads, dependencias o goldens.
- **v20 intermedia real (D-132):** `beforeOpen` ejecuta una reparación compatible
  después de `onCreate`/`onUpgrade`, incluso cuando la primera implementación ya dejó
  `user_version=20`. Si la tabla aún no existe o si columna y CHECK ya son correctos,
  no escribe. Si solo falta `image_has_remote`, añade esa columna; si el CHECK es
  antiguo, reconstruye `exercises` con `TableMigration`, añade el bit cuando falte y
  normaliza el status NULL heredado de customs a `none` para conservar esas filas al
  activar el invariante. No se creó v21 ni otra línea de esquema.
- **Regresión de apertura:** la prueba construye mediante SQL el esquema real de la
  primera v20, sin `image_has_remote` y con el CHECK antiguo, y fija `PRAGMA
  user_version=20` sin rebajarlo. Conserva una fila de catálogo, dos customs, clave/
  estado remoto, descanso, fechas y cola; después exige columna, CHECK no nulo,
  rechazo SQL de NULL, `foreign_key_check` vacío y reapertura idempotente. La segunda
  apertura conserva DDL y `rootpage`, demostrando que una base correcta no se vuelve a
  reconstruir. El rojo previo dejaba el status heredado en NULL; migración final:
  **25/25**.
- **Objetivos completos (D-133):** sin secundarios, cardio conserva `cardiovascular
  system` como `muscle_group` filtrable/no vacío, pero sigue sin zona en fatiga, roles
  ni mapa. `trapezius`, `rhomboids` y `obliques` se normalizan a `traps`, `upper back`
  y `serratus anterior`; el barrido comprueba los **15 canónicos reconocidos** y su
  idempotencia, sin aceptar desconocidos. Otro barrido recorre los **20 objetivos
  válidos**, valida fatiga y persiste cada uno en repositorio comprobando
  `muscle_group`. Rojos previos: dominio 40 verdes/4 fallos y persistencia 0/1 por el
  null check de cardio. Finales: dominio **44/44**, repositorio **20/20**.
- **Harness de imagen:** la primera puerta completa detectó que la espera fija de
  100 ms podía consultar la base antes de terminar la doble decodificación/guardado.
  La instrumentación mostró `saving=true`, ausencia de errores y aparición posterior
  de la fila. Las pruebas de galería/cámara ahora alternan ciclos `runAsync` y `pump`
  hasta observar la inserción o un error de UI, sin delays usados como condición de
  éxito, skips, relajación ni cambios de producción. Editor final: **18/18**.
- **Verificación dirigida y completa:** el lote de 19 suites de dominio, repositorio,
  editor, migración, fatiga, rutinas, catálogo y contrato T-004 terminó **291/291**
  con goldens excluidos. La puerta final desde el código definitivo,
  `flutter test --exclude-tags golden --reporter expanded`, terminó **862/862 verdes,
  All tests passed!, salida 0**. `flutter analyze`: **No issues found!, salida 0**.
  Evidencias bajo `/tmp/opencode/hevywork-t004-iter2/`, incluidos `red-*.txt`,
  `green-*.txt`, `directed-no-golden.txt`, `full-no-golden.txt` y códigos `.exit`.
- **Generado e higiene:** `build_runner` terminó con salida 0 y el SHA-256 de
  `database.g.dart` fue idéntico antes/después, confirmando coherencia sin una nueva
  versión. El chequeo de formato sobre 17 Dart terminó con **0 cambios**; `git diff
  --check` quedó limpio y no se añadieron tests con `skip: true`.
- **Integridad y proceso:** los **105 PNG** conservan cantidad/hashes y `pubspec.lock`
  mantiene `f3f5f644ad10c729c8d4bb812582cb85d19d8c349121853be0f3ecc4bb9ac487`.
  HEAD y `origin/2.2.0` permanecen en
  `9c2ec8a2c6f019177996658009d85a7260e098eb`; no hubo mutaciones Git y todas las
  correcciones/documentación siguen sin commitear. **Q-008 continúa abierta y
  separada**, sin atribución ni autorización nueva.
- **Cierre:** los tres hallazgos están implementados con regresiones verdes. **T-004
  continúa RECHAZADA hasta superar otra revisión independiente**; esta iteración no la
  autoaprueba. T-005/T-006 siguen bloqueadas. Decisiones D-132…D-134 y bitácora
  completa en `memory.md`.

### Revisión técnica posterior y cierre de Q-008/D-135 — 2026-11-27

- **Resultado técnico del último revisor:** todos los defectos de T-004 están
  corregidos, sin nuevos hallazgos bloqueantes, mayores ni menores. El único rechazo
  restante era **Q-008**, de proceso Git; no se solicita otra corrección funcional.
- **Puerta declarada, no reejecutada por esta planificación:** `flutter test
  --exclude-tags golden` → **862/862 verdes**; `flutter analyze` → **0 incidencias**.
  Evidencias en `/tmp/opencode/hevywork-t004-iter2/`, incluidos `full-no-golden.txt`,
  `full-no-golden.exit` y `analyze-final.txt`.
- **D-135 cierra Q-008:** la respuesta explícita del usuario **«si ya pasalo»**
  autoriza conservar como válidos únicamente el commit ya existente
  `9c2ec8a2c6f019177996658009d85a7260e098eb` (`T4`) y su push ya realizado a
  `origin/2.2.0`. **D-119 no cubría este commit ni este push.**
- HEAD y `origin/2.2.0` actuales se conservan en ese hash, sin atribuir autoría ni
  ejecutar operaciones Git. La excepción no habilita ningún otro commit/push sin
  permiso ni reset, revert, rebase, clean o reescritura. Las correcciones y la
  documentación posterior no quedan autorizadas a formar otro commit.
- **Estado para el coordinador:** devolver T-004 al implementador para su cierre
  posterior a D-135 y después a revisión final independiente. Hasta el nuevo
  veredicto, **T-004 está IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL**, no aprobada.
  D-135 no altera CA-13…CA-16 ni equivale a aceptación técnica final.
- **T-005 y T-006 no se inician.** Esta actualización fue exclusivamente documental:
  sin producción, suite completa, analyze, build_runner ni operaciones Git.

### Cierre de implementación posterior a D-135 — 2026-11-27

- Se revisó la coherencia de `spec.md`, `plan.md`, `docs/db.md`, `docs/specs/README.md`,
  `memory.md` y este archivo. D-135 queda limitada a conservar el commit/push existente
  `9c2ec8a2c6f019177996658009d85a7260e098eb`; Q-008 permanece cerrada. Ni la decisión
  ni el cierre de la pregunta autorizan nuevas operaciones Git, reescritura o aprobación
  unilateral.
- No se modificó producción ni pruebas. Un manifiesto SHA-256 de los **209 archivos**
  presentes en `lib/` y `test/`, tomado antes y después del cierre, es idéntico;
  `pubspec.lock` conserva
  `f3f5f644ad10c729c8d4bb812582cb85d19d8c349121853be0f3ecc4bb9ac487`. Los manifiestos
  están en `/tmp/opencode/hevywork-t004-cierre-d135/`.
- **Puerta previa conservada, no reejecutada:** se consultaron las evidencias de la
  iteración correctora 2. `flutter test --exclude-tags golden --reporter expanded`
  terminó **862/862, All tests passed!, salida 0** (`full-no-golden.txt` y `.exit`) y
  `flutter analyze` terminó con **0 incidencias** (`analyze-final.txt`), bajo
  `/tmp/opencode/hevywork-t004-iter2/`. Desde esa puerta solo cambió documentación;
  este cierre no ejecutó tests, analyze, build_runner ni generó PNG.
- La inspección Git fue exclusivamente de lectura: HEAD y `origin/2.2.0` permanecen en
  `9c2ec8a2c6f019177996658009d85a7260e098eb`, sin archivos staged. No se ejecutó
  commit, push, reset, revert, rebase, clean ni reescritura; las correcciones y la
  documentación posterior continúan sin commitear.
- **Resultado:** T-004 queda **IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL
  INDEPENDIENTE**, lista para esa revisión y no aprobada por el implementador.
  T-005/T-006 permanecen bloqueadas y sin iniciar. No hay nuevas decisiones, preguntas
  abiertas ni bloqueos técnicos declarados en este cierre documental.

### Revisión final de T-004 — APROBADO (2026-11-28)

- **Veredicto:** **APROBADO**, sin hallazgos bloqueantes, mayores o menores y sin
  pendientes dentro de T-004. CA-13…CA-16 quedan aceptados.
- El revisor confirmó D-135/Q-008 correctamente limitados al commit/push existente
  `9c2ec8a2c6f019177996658009d85a7260e098eb`, sin escrituras Git posteriores ni
  cambios técnicos que invalidaran la revisión. No se amplía la excepción.
- **Limitación de evidencia:** el revisor trabajó en solo lectura; 862/862 no golden,
  analyze 0, hashes y ausencia de staged son evidencia declarada y `/tmp` no fue
  accesible. Esta planificación no reejecutó la puerta ni la presenta como verificación
  independiente nueva.

## T-005 — Editar músculos de cualquier ejercicio y restaurar catálogo

- **Estado:** **IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL INDEPENDIENTE —
  2026-11-28**. T-004 está aprobada. El último revisor confirmó corregidos los cuatro
  defectos técnicos, sin nuevos hallazgos bloqueantes/mayores/menores; su rechazo era
  exclusivamente Q-009, cerrada por D-139. El cierre del implementador posterior a D-139
  está completado; solo falta un nuevo veredicto final independiente. No se declara
  aprobación ni se desbloquea T-006, aplazada a mañana por petición expresa del usuario.
- **Trazabilidad:** US-04, FR-08/FR-09/FR-17, SCR-06/SCR-07/SCR-09;
  NFR-01/NFR-02/NFR-03/NFR-04/NFR-05/NFR-06. FR-07 y toda propagación remota son
  exclusivos de T-006.
- **Dependencias:** T-004 y contratos v19/v20 de `docs/db.md`. Precede a T-006;
  no requiere nuevas tablas/columnas. **Prohibido cambiar `schemaVersion`, tablas,
  migraciones o `database.g.dart`, y prohibido ejecutar `build_runner`.** Si el código
  revelara una necesidad estructural no prevista, devolver bloqueo al planner sin
  improvisar una migración.
- **Archivos relevantes:** `lib/domain/custom_exercise.dart` y `muscle_fatigue.dart`;
  `catalog_repository.dart`, `custom_exercise_repository.dart`,
  `workout_repository.dart`, `routine_repository.dart`, `fatigue_repository.dart` y
  `goal_repository.dart`;
  `exercise_info_view.dart`, editor muscular SCR-09, `custom_exercise_editor_view.dart`,
  `catalog_view.dart`, `exercise_picker.dart`, vistas de rutinas/live/historial y
  `main.dart`; `assets/exercises.json` solo como contrato de lectura en pruebas,
  `catalog_patches.dart`, `exercise_preferences.dart` y tests unitarios/repositorio/
  widget existentes más regresiones T-005.

### Criterios de aceptación

- **CA-17:** **Given** un ejercicio de catálogo o personalizado, **When** el
  usuario guarda objetivo y secundarios válidos, **Then** ficha, filtros y fatiga
  consumen la nueva selección sin duplicados ni modificar series/cargas; catálogo
  usa override y custom actualiza su propia fila.
- **CA-18:** **Given** un catálogo con override, **When** confirma «Restaurar
  originales», **Then** vuelven exactamente los valores del asset con patches,
  desaparece solo el override muscular y se conservan descanso, imagen e historial;
  **When** vuelve a editar, **Then** puede crear otro override.
- **CA-19:** **Given** ausencia de secundarios, aliases equivalentes o un
  secundario igual al objetivo, **When** se valida, **Then** se impiden duplicados/
  equivalencias y `muscle_group` queda en el primer secundario canónico u objetivo
  si la lista está vacía; **Given** un personalizado, **When** abre el editor,
  **Then** no se ofrece una restauración de catálogo inexistente.

### Encargo técnico y orden obligatorio

1. **Pruebas rojas acotadas antes de producción.** Cubrir validación/idempotencia,
   override y restauración, proyección/filtros y SCR-09. Conservar las regresiones
   verdes de descanso, custom, paginación y timers; no modificar tests para aceptar
   un comportamiento contrario a CA-17…CA-19.
2. **Dominio muscular único y reusable.** Extraer/compartir la validación pura que
   hoy reside en `CustomExerciseDraft.validate`, sin mantener dos tablas de aliases
   divergentes. El editor completo custom debe seguir usando exactamente la misma
   regla. Objetivo recortado, obligatorio y conocido; secundarios opcionales y
   conocidos; rechazo de duplicados o equivalencia objetivo/secundario por identidad
   canónica, aunque cambien alias, mayúsculas o espacios. Persistir objetivo en el
   vocabulario canónico de objetivo y secundarios canónicos, con JSON `[]` válido.
   `muscle_group = secondaryMuscles.first` u objetivo canónico si está vacía; nunca
   vacío para una selección válida. Validar una salida ya validada debe ser idempotente.
   `cardiovascular system` sin secundarios conserva ese valor filtrable y no genera
   zona de fatiga/mapa inventada; sus secundarios válidos sí siguen sus reglas.
3. **Persistencia transaccional separada por origen.** Resolver perfil local y
   ejercicio visible antes de escribir. Para `origin='catalog'`, upsert por
   `(local_user_id, exercise_id)` en `exercise_preferences`: rellenar los tres campos
   musculares, conservar `id`, `created_at` y `rest_seconds` si la fila existe y
   actualizar solo `updated_at` además del triplete al crear/actualizar. Nunca editar
   la fila maestra `exercises` ni el asset. Para `origin='custom'`, exigir propietario
   actual y actualizar únicamente `target`, `secondary_muscles`, `muscle_group` y
   `updated_at` de su propia fila; no crear preferencia ni tocar nombre, equipo,
   `body_part`, descanso, media/estado de imagen, instrucciones o referencias. El
   guardado es local y no llama a cola/sync ni espera red.
4. **Restauración exacta y reversible, solo catálogo.** La acción aparece únicamente
   si existe override muscular real, no por una preferencia que solo guarda descanso.
   Tras confirmación, poner a `NULL` únicamente `target`, `muscle_group` y
   `secondary_muscles`; conservar `rest_seconds`, `id` y `created_at`, actualizando
   `updated_at`. Si la fila queda sin descanso ni músculos, borrarla; si conserva
   descanso, mantenerla. No encolar delete/upsert hasta T-006. La proyección resultante
   debe ser exactamente la fila maestra importada del asset ya parcheado/corregida por
   17→18, incluidos aliases, orden y `[]`/nulos originales; no leer una fila override,
   no canonicalizar el baseline y no reaplicar patches como escritura. Añadir una
   prueba con un ID de `kCatalogMusclePatches` y otra sin patch. Un segundo override
   debe poder crearse y restaurarse de nuevo.
5. **Una sola proyección efectiva.** Compartir el helper/consulta que aplica el
   triplete de preferencias solo a catálogo y deja custom en sus propios campos;
   integrarlo con la proyección de descanso ya existente. Aplicarlo a
   `exerciseById/exercisesByIds`, nuevo watch por ID para ficha,
   `watchVisibleExercises`, `searchPage` (página **y total**), `filterOptions`,
   `muscleGroups`, `WorkoutRepository.watchExercises`,
   `RoutineRepository.watchRoutineCatalog/routineExercises`, todas las lecturas de
   músculos de `FatigueRepository` y el `muscleByItem` de
   `GoalRepository.recalculate`. El join debe incluir propietario y observar
   `exercise_preferences`, sin aplicar preferencias de otro perfil ni de un custom.
6. **Búsqueda/filtros/paginación coherentes.** Los predicados de objetivo, grupo y
   secundarios deben consultar los valores efectivos, no la fila base; count y página
   usan exactamente el mismo predicado y mantienen páginas de 50. Los secundarios JSON
   se comparan como elementos completos, evitando falsos positivos por substring.
   Invalidar opciones/caché en guardar/restaurar y conservar aislamiento por perfil.
   Catálogo y picker conservan texto, filtros y generación de peticiones; una emisión
   no debe concatenar páginas obsoletas ni borrar la consulta activa.
7. **Reactividad sin destruir estado.** `watchVisibleExercises` debe emitir también
   cuando solo cambia una preferencia. La ficha observa el ejercicio efectivo y
   sustituye solo sus metadatos: conserva idioma/instrucciones, métrica/ventana del
   chart, historial cargado/paginación, media/GIF, descanso y suscripción al workout.
   Rutinas y workouts reciben músculos efectivos sin reemplazar `routine_exercises`,
   `workout_exercises`, `workout_sets`, pesos/reps/RIR, orden, estados o timers. En
   editores de rutina/historial actualizar solo la metadata visible necesaria, sin
   reconstruir controladores ni perder borradores/cargas. En live, los campos
   `rest_ends_at/rest_paused_seconds` quedan byte a byte sin cambios por esta acción.
8. **Fatiga/mapa/historial derivados.** Las lecturas de sets para cache, zonas y
   tendencia usan objetivo/secundarios efectivos, incluidos workouts terminados y
   activo. `watchFatiguePanel` observa preferencias además de series/cache. Tras
   guardar/restaurar, esperar el recálculo local del cache antes de cerrar la UI de
   éxito para que mapa y panel no conserven valores antiguos. Las metas de volumen
   usan igualmente el grupo efectivo mediante su recálculo local vigente, sin añadir
   payloads, tablas de cola ni propagación de ejercicio/preferencias. No editar
   historial ni volúmenes: solo cambia su clasificación muscular derivada. Si fallara
   ese recálculo después de una escritura local ya confirmada, no fingir rollback ni
   pérdida del guardado; conservar el dato y exponer un error recuperable en español.
9. **SCR-09 y errores.** Añadir «Editar músculos» como acción secundaria en ficha
   para catálogo y custom. Bottom sheet/pantalla modal con ese título, selector simple
   de objetivo, múltiple de secundarios, «Guardar» y «Cancelar»; reutilizar selectores/
   vocabulario del editor custom cuando sea posible sin abrir el editor completo.
   Incluir carga inicial, guardado/restauración con doble clic bloqueado, errores inline
   por campo y error general en español conservando selección. Cancelar no escribe.
   En catálogo con override mostrar badge discreto «Personalizado» y «Restaurar
   originales»; la confirmación indica que solo revierte músculos. Un fallo deja el
   override/borrador intacto. En custom nunca mostrar restauración de catálogo. Mantener
   targets ≥44 dp, semántica, AA, safe area/teclado y pruebas a 320/375/640/1024 dp con
   textScaler 1.3, sin goldens.
10. **Puerta y revisión.** Ejecutar primero regresiones dirigidas rojo→verde y después
    `flutter test --exclude-tags golden` completa y `flutter analyze` sin incidencias.
    Revisar diff, `pubspec.lock`, PNG/goldens y ausencia de cambios drift/sync/remotos.
    Entregar evidencia y someter a revisión independiente; no autoaprobar ni iniciar
    T-006. Sin dependencias, assets/PNG, commits/push, reset/rebase/revert/clean ni
    reescritura. D-119/D-135/D-139 solo conservan sus hashes históricos delimitados.

### Pruebas mínimas exigidas

- Dominio: tabla de aliases de objetivo/secundario, equivalencias cruzadas, duplicados
  canónicos, lista vacía, orden del primer secundario, idempotencia y cardio sin zona.
- Repositorio: catálogo con y sin preferencia previa; conservación de descanso;
  propietario aislado; custom con todos sus campos/media intactos y cero preferencias;
  restauración con fila conservada/borrada según descanso, baseline patch/no-patch,
  reoverride y ausencia de mutaciones encoladas.
- Proyección: ficha por ID/lote/watch, búsqueda y filtros por nuevos/antiguos valores,
  count=página real, opciones sin valores efectivamente retirados, páginas de 50,
  rutinas/workouts/historial y ausencia de fugas entre perfiles.
- Derivados: cambio y restauración recalculan cache/zonas/tendencia/mapa y metas de
  volumen con el mismo historial y cargas; cardio no dibuja región; preferencia emite
  el panel; no aparecen mutaciones sincronizables de ejercicio/preferencias.
- Widget/integración: guardar/cancelar/validar/error/cargando, confirmación de
  restauración, badge solo con override, custom sin restauración, actualización de
  ficha/catálogo/picker/rutinas/live conservando consulta, borradores, sets y timers.
- Contrato: `schemaVersion=20`, `database.g.dart`, `pubspec.lock`, assets/PNG y archivos
  Supabase/sync sin cambios por T-005.

### Primera revisión independiente — RECHAZADO

- La tendencia degradaba `FatigueSet` a `ExerciseSetRow`, perdía objetivo/secundarios y
  no demostraba el efecto de editar/restaurar en workouts activos y terminados.
- Las zonas semanales solo consumían `target`: ignoraban secundarios efectivos y los
  descartaban junto con un objetivo sin zona, como cardio. Faltaba deduplicación canónica
  consistente con cache/mapa y cobertura de edición solo de secundarios.
- Faltaban aserciones reales de tendencia en `effective_muscle_projection_test.dart` y
  pruebas widget/integración de rutinas, editor de historial y Live que verificaran
  músculos efectivos y preservación de borradores, controladores, cargas, sets y timers.
- **Veredicto conservado: T-005 RECHAZADA hasta superar otra revisión independiente.**

### Iteración correctora 1 — implementada, pendiente de revisión (2026-11-28)

- La tendencia conserva `FatigueSet` y reutiliza `muscleFatigue` por día. Las regresiones
  de sesión activa/terminada comprueban `1.0 → 0.5 → 1.0` al editar a cardio con bíceps
  secundario y restaurar. Cache, roles y zonas comparten secundarios canónicos únicos;
  zonas pondera objetivo al 100 % y secundarios al 50 %, cuenta su participación y no
  inventa una zona cardiovascular.
- Se añadieron pruebas reales de edición/restauración por SCR-09 en rutina, historial y
  Live. Comprueban chips efectivos, identidad/texto de controladores, borradores, cargas,
  sets y timers. El editor de historial muestra metadata efectiva y abre la ficha; al
  volver solo actualiza nombre/músculos. Live compara además JSON de workout/item/set y
  conserva el descanso preferido.
- Evidencia roja inicial en `/tmp/opencode/hevywork-t005-iter1/red-derived-tests.txt`,
  `red-raw-aliases.txt` y `widget-history-red.txt`. Verificación verde: **63/63** en
  derivados, **118/118** en suites dirigidas y **194/194** en adyacentes.
- Puerta final: `flutter test --exclude-tags golden --reporter json`, salida 0,
  `done.success=true`, **75 suites, 914/914 pruebas visibles**, sin fallos ni skips;
  `flutter analyze` sin incidencias, formato sin cambios pendientes y `git diff --check`
  limpio. Evidencias: `full-test-final-1.json`, `analyze-final-1.txt` y `format-check-1.txt`.
- Contratos intactos: drift 20, lock/generated sin cambios, **91/91 PNG** con hash
  idéntico y diff vacío en assets/sync/Supabase/tablas. No se ejecutó build_runner ni se
  generaron goldens. No se añadieron decisiones D ni se modificó la implementación válida
  fuera de los hallazgos.
- **Proceso Git/Q-009:** HEAD y `origin/2.2.0` son
  `ccdaf2637c188ed0be677136c24c8f38bebd1f76` (`T4`), hijo directo de
  `9c2ec8a2c6f019177996658009d85a7260e098eb`. Los reflogs muestran commit/push previos;
  D-135 solo cubre el padre. Q-009 queda abierta para decisión del coordinador, sin
  atribuir autoría ni autorizar reescritura. Esta iteración solo hizo lecturas Git.
- **Cierre:** los cuatro hallazgos quedan implementados con regresiones verdes. **T-005
  continúa RECHAZADA hasta una nueva revisión independiente**; T-006 permanece bloqueada
  y sin iniciar.

### Revisión técnica posterior y cierre de Q-009/D-139 — 2026-11-28

- **Resultado técnico del último revisor:** los cuatro defectos de T-005 están
  corregidos, sin nuevos hallazgos bloqueantes, mayores ni menores. Su rechazo era
  exclusivamente **Q-009**, de proceso Git; no se solicita otra corrección funcional.
- **Puerta declarada, no reejecutada por el revisor ni por esta planificación:**
  `flutter test --exclude-tags golden` → **914/914 verdes**; `flutter analyze` →
  **0 incidencias**. Evidencias en `/tmp/opencode/hevywork-t005-iter1/`, incluidos
  `full-test-final-1.json` y `analyze-final-1.txt`.
- **D-139 cierra Q-009:** la respuesta explícita del usuario **«sí»** autoriza conservar
  como válidos únicamente el commit ya existente
  `ccdaf2637c188ed0be677136c24c8f38bebd1f76` (`T4`) y su push ya realizado a
  `origin/2.2.0`. Es **hijo directo** de
  `9c2ec8a2c6f019177996658009d85a7260e098eb`; **D-135 solo cubre el padre** y no este
  commit/push.
- HEAD y `origin/2.2.0` actuales se conservan en ese hash, sin atribuir autoría ni
  reescribir historial. Esta actualización no ejecutó operaciones Git. La excepción no
  habilita ningún otro commit/push sin permiso ni reset, revert, rebase o clean; las
  correcciones y documentación posteriores no pueden formar otro commit sin permiso.
- **Estado para el coordinador:** devolver T-005 al implementador para su cierre
  posterior a D-139 y después a revisión final independiente. Hasta el nuevo veredicto,
  **T-005 está IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL INDEPENDIENTE**, no aprobada.
  D-139 no altera CA-17…CA-19 ni equivale a aceptación técnica final.
- **T-006 permanece bloqueada.** `docs/research/2026-11-28-mapas-outdoor-maplibre.md`
  es un documento independiente: se conserva intacto y no se integra en T-005. Esta
  actualización fue exclusivamente documental, sin producción, pruebas, suite completa,
  analyze, build_runner ni operaciones Git.

### Cierre documental del implementador posterior a D-139 — completado

- Se armonizaron los estados vigentes de `memory.md`, `tasks.md`, `spec.md`, `plan.md` y
  `docs/specs/README.md`. `docs/db.md` ya era coherente: drift 20 y T-005 pendiente de
  revisión final. Las entradas históricas de rechazo y handoff se conservan.
- El cierre solo modificó Markdown. Los manifiestos SHA-256 anterior/posterior de los
  **216 archivos** de `lib/` y `test/` son idénticos, con diff vacío en
  `/tmp/opencode/hevywork-t005-cierre-d139/code-tests-integrity.diff`; se conserva
  exactamente el código validado en la iteración correctora 1. MapLibre permanece intacto.
- **No se repitió la puerta** porque no cambió ningún Dart. Se conserva como evidencia
  previa, no como nueva ejecución: **914/914 no golden** y `flutter analyze` **0** en
  `/tmp/opencode/hevywork-t005-iter1/` (`full-test-final-1.json`, `analyze-final-1.txt`).
- No se ejecutaron operaciones Git de escritura. **D-139/Q-009** quedan limitados al
  commit/push existente `ccdaf2637c188ed0be677136c24c8f38bebd1f76`; no hay autorización
  para nuevos commits/push ni reescritura y esto no aprueba T-005.
- **Estado listo para revisión final independiente:** T-005 **IMPLEMENTADA — PENDIENTE DE
  REVISIÓN FINAL INDEPENDIENTE**. **T-006 no se inicia y se deja para mañana (2026-11-29)
  por petición expresa del usuario.**

### Revisión final de T-005 — APROBADO (2026-11-30)

- **Veredicto:** **APROBADO**, sin hallazgos bloqueantes, mayores o menores y sin
  pendientes. T-001…T-005 quedan aprobadas.
- El revisor confirmó D-139/Q-009 limitados al commit/push
  `ccdaf2637c188ed0be677136c24c8f38bebd1f76`, HEAD/origin sin transiciones
  posteriores y código aceptado intacto.
- **Límite de evidencia:** 914/914 no golden, analyze 0 y manifiestos son evidencia
  declarada; revisión en solo lectura y `/tmp` inaccesible. El aplazamiento anterior
  queda como histórico: el usuario reanudó T-006 expresamente el 2026-11-30.

## T-006 — Sincronizar nuevos datos, countdown, imágenes y estado en Perfil

- **Estado:** **APROBADA POR REVISOR INDEPENDIENTE — ITERACIÓN FINAL 5 —
  2026-12-01**. T-001…T-006 están aprobadas y la spec queda **CERRADA EN ALCANCE
  LOCAL/SEAMS**, sin autoaprobación ni production readiness declarado. El revisor no
  encontró hallazgos bloqueantes/mayores/menores y confirmó validador T004 real en
  sink/refresh, async anti-solape, D-169/D-170 y **1050=1188−138**. Tests/analyze son
  evidencia declarada no reejecutada por el revisor y `/tmp` fue inaccesible; hosted/
  RLS/Storage siguen sin verificar (D-144), pendientes antes de producción. HEAD/origin
  `ccdaf263…` sin cambios. Se conservan iteraciones y D-140…D-172; chart diferido y
  MapLibre independiente quedan fuera.
- **Trazabilidad:** US-02/US-03/US-04/US-05,
  FR-07/FR-12/FR-16 y propagación de FR-03/FR-04/FR-08/FR-09;
  SCR-03/SCR-05/SCR-06/SCR-07/SCR-08/SCR-09; NFR-01…NFR-08.
- **Dependencias:** T-001 y T-005; contratos completos de `docs/db.md`. Sin preguntas
  abiertas. Si hiciera falta cambiar contrato, cursor/tombstones, propiedad del claim o
  desplegar hosted, devolver bloqueo al planner en vez de improvisar.
- **Migraciones:** una única drift **20→21** para `last_successful_sync_at` y
  `sync_needs_attention`, seguida de una única ejecución de
  `dart run build_runner build --delete-conflicting-outputs`; una única migración
  Supabase `20261123000000_spec022_custom_exercises_rest_sync.sql`. No editar el
  generado manualmente ni crear segundas migraciones.
- **Archivos relevantes:** `local_profiles.dart`, `database.dart` y su generado;
  `sync_payload.dart`, `sync_engine.dart`, outbox/pull/media con seams existentes;
  `auth_service.dart`; repositorios catalog/custom/workout/routine/profile/photo;
  `main.dart`, `ProfileView`, `LiveWorkoutView`; la migración SQL y pruebas de
  migración, sync, claim, pull, media, segunda réplica, RLS/Storage y Perfil.
- **Fuera de alcance:** MapLibre, observación diferida del chart, dependencias,
  PNG/goldens, realtime por canales y operaciones Git de escritura.

### Criterios de aceptación

- **CA-20:** **Given** un personalizado con o sin imagen creado offline, **When**
  vuelve la conexión, **Then** metadata y bytes se suben con la identidad real del
  usuario, en orden compatible con sus referencias y sin borrar el original local;
  un fallo deja una intención reintentable y nunca permite «Actualizado» con media
  pendiente.
- **CA-21:** **Given** una segunda réplica vacía con la misma cuenta, **When**
  descarga los datos, **Then** puede resolver el personalizado en catálogo,
  rutinas/workouts y ficha, recuperar su imagen o `ThumbFallback` y aplicar
  override/restauración; **When** no hay red o Storage falla, **Then** los datos
  locales existentes siguen utilizables y una mutación pendiente no se sobrescribe.
- **CA-22:** **Given** descanso predeterminado y countdown asociado, **When** dos
  dispositivos editan, pausan, reanudan o saltan y sincronizan, **Then** replican
  `rest_seconds`, `rest_ends_at/rest_paused_seconds` con nulos de transición
  correctos, sin mezclarlos con el descanso planificado de una serie.
- **CA-23:** **Given** la migración remota y dos usuarios, **When** se revisa y
  prueba, **Then** cada tabla nueva tiene `user_id`, RLS y políticas Storage sin
  acceso cruzado; **Given** elementos pendientes/`dead_letter` o fallo de claim/
  descarga/media, **When** se consulta o reintenta desde Perfil, **Then** se
  distinguen los cinco estados aprobados, se reactiva dead-letter sin borrar datos
  y nunca se exponen secretos.

### Lectura vigente y riesgo de la tarea

- `SyncEngine` solo hace push FIFO: no existe descarga/hidratación. `remoteColumns`
  descarta timers y todavía no conoce customs/preferencias; el filtro general elimina
  nulos salvo `profiles`. Customs, preferencias y transiciones de timer no encolan.
- `AuthService` silencia el fallo de claim y solo fija `auth_user_id` tras éxito;
  Perfil no deriva los cinco estados ni reintenta dead-letter. No existe cobertura de
  segunda réplica. T-001 solo reparó `profiles.avatar_url`: no acredita pull/RLS real.
- La mutación y outbox deben quedar atómicas; las filas anteriores a T-006 no tienen
  outbox y deben adoptarse antes del primer pull. Riesgo alto de pérdida de datos,
  acceso cruzado y media inconsistente si se implementa como simple upsert/download.

### Orden técnico obligatorio

1. **Rojo→verde y baseline.** Registrar diff/manifiestos sin alterar trabajo ajeno.
   Escribir primero regresiones de migración, payload/nulos, outbox, pull pendiente,
   segunda réplica, media y Perfil. No relajar tests ni añadir skips/timeouts para
   obtener verde. Mantener intactos MapLibre, chart y dependencias.
2. **Drift 20→21, una sola migración.** Añadir a `local_profiles`
   `last_successful_sync_at` nullable y `sync_needs_attention` no nulo/default false;
   elevar `schemaVersion=21` y usar `_addColumnIfMissing` en `from < 21`. Conservar la
   llamada `beforeOpen` a `_repairIntermediateV20Schema`: al abrir una v20 intermedia
   real debe ejecutarse la migración a 21 conservando también esa reparación, sin
   duplicar DDL ni perder filas, cola o media. Ejecutar build_runner una vez. Probar archivos reales **19→20→21**, **20→21**,
   v20 intermedia→21 y reapertura 21, comprobando checks v20, `image_has_remote`,
   workouts/rutinas/series/customs/preferencias/timers/cola/ficheros y valores nuevos.
3. **Una sola migración Supabase, sin aplicar hosted.** Redactar exactamente
   `20261123000000_spec022_custom_exercises_rest_sync.sql` con:
   - `custom_exercises`: ID `custom_<uuid>`, `user_id` FK auth, campos del contrato,
     JSON array, descanso 15–300, MIME/ruta canónica, `client_updated_at`,
     `created_at/updated_at` servidor, índice `(user_id,name)` y trigger.
   - `exercise_preferences`: UUID PK, `UNIQUE(user_id,exercise_id)`, rest nullable,
     triplete muscular todo nulo/todo no nulo, `secondary_muscles jsonb` array incluido
     `[]`, ausencia de fila vacía, índice/trigger y timestamps servidor.
   - `workout_exercises`: solo `rest_ends_at` y `rest_paused_seconds >=0`, nunca ambos
     no nulos. No añadir los campos globales legacy de `workouts` ni tocar
     `workout_sets.rest_seconds`, que sigue siendo planificación.
   - RLS `TO authenticated` por `auth.uid()=user_id`, UPDATE con `USING` y `WITH CHECK`,
     GRANT mínimos explícitos para Data API y revocación de acceso anónimo no aprobado.
     Bucket privado `custom-exercise-images`, 2 MiB, JPEG/PNG/WebP y políticas
     select/insert/update/delete por bucket+primera carpeta Auth; upsert requiere
     SELECT+INSERT+UPDATE y update debe impedir mover el objeto a otra carpeta.
   - `claim_local_data` completo, conservando todas las reasignaciones vigentes de
     workouts/items/sets, rutinas/series, metas, body_metrics, progress_photos y
     profiles, y añadiendo customs/preferencias. Colisión de preferencia resuelta de
     forma determinista por `updated_at` servidor sin violar unicidad. Mantener guarda
     `auth.uid()` y limitar EXECUTE a authenticated; no registrar IDs/credenciales.
   - Revisión estática de SQL y, solo si ya existe stack local desechable, ejecución
     local descubierta mediante `supabase --help`. Ningún comando linked/hosted ni
     afirmación de despliegue sin autorización, credenciales y evidencia específica.
4. **Payload y escrituras locales.** Ampliar whitelist con `custom_exercises`,
   `exercise_preferences` y los dos timers de `workout_exercises`. Serializar
   `secondary_muscles` como array JSON, fechas ISO y nulos de restauración/imagen/timer;
   no relajar el filtro de nulos de tablas antiguas. No enviar `origin`, `local_user_id`,
   rutas locales absolutas, estados de subida/`image_has_remote`, ni timestamps servidor.
   Derivar `custom_exercises.image_path` del Auth UID real, nunca del payload/local ID.
   Las operaciones preference usan identidad `(user_id,exercise_id)` para upsert/delete,
   incluida restauración con fila recreada; conservar ID y `client_updated_at` custom.
   Instrumentar alta/edición/músculos/descanso custom y catálogo, restauración parcial o
   delete de preferencia y start/pause/resume/skip/adjust del timer. Encolar solo
   transiciones, no ticks. `workout_sets.rest_seconds` permanece separado.
5. **Outbox/claim/push ordenado.** Confirmar fila local+outbox en la misma transacción
   y disparar red después del commit, sin esperar red en UI. Un custom queda encolado
   antes de que picker/rutina/workout pueda crear referencias. Adoptar datos pre-T-006
   antes del primer pull con upserts idempotentes y orden referencial: perfiles/customs/
   preferencias → rutinas/hijos → workouts/items → sets y demás entidades vigentes.
   Conservar FIFO global y orden por entidad: un fallo impide continuar operaciones
   posteriores de esa entidad; otras entidades pueden avanzar. Un retry antiguo nunca
   puede sobrescribir una mutación más nueva. Borrar solo el item confirmado, no uno
   nuevo creado durante el vuelo. Dead-letter conserva payload/intención y no se duplica.
   Reintentar claim pendiente hasta éxito antes de push/pull; `auth_user_id` solo tras
   RPC completo. Un fallo de claim activa atención, conserva sesión/datos/cola y no
   consume intentos sin sesión.
6. **Pull/hidratación con protección local.** Introducir seams de descarga para todas
   las tablas necesarias, con snapshots completos paginados y RLS; no usar
   `last_successful_sync_at` como cursor. Orden: customs/preferencias antes de referencias;
   después rutinas/hijos, workouts/items con timers, sets y resto de entidades vigentes.
   Convertir `user_id` remoto al propietario local vigente sin romper visibilidad ni IDs.
   Antes de cada escritura local, volver a comprobar dentro de la transacción que no hay
   mutación pending/dead-letter para esa entidad; para preferencias incluir identidad por
   ejercicio además del UUID. Tras ack y si no hay mutación nueva, aceptar la versión
   servidor. Sin pendientes, Supabase gana por `updated_at` servidor, sin comparar relojes.
   Una respuesta parcial/fallida no produce borrados ni estado Actualizado. Las ausencias
   solo se reconcilian tras snapshot completo, en orden hijo→padre y con la misma guarda;
   nunca borrar datos pre-T-006 por no tener outbox. Invalidar catálogo y recalcular
   fatiga/metas tras hidratar, aunque no hubiera push; no alterar cargas/series.
7. **Media Storage y archivos.** Servicio inyectable de upload/download/delete y almacenamiento
   atómico. Validar bytes reales, MIME/tamaño/firma/dimensiones también al descargar y
   rechazar paths fuera de `<auth.uid()>/<exerciseId>`. `pending_upload`: conservar archivo
   original, reintentar y marcar `uploaded`/`image_has_remote=true` solo tras bytes válidos
   subidos; si falta el archivo, conservar intención/atención sin fingir éxito. Reemplazo
   usa upsert en la misma clave sin borrar el original local. `pending_delete`: UI/metadata
   en fallback/nulo, conservar última clave hasta confirmar borrado idempotente; solo NotFound
   cuenta como ya ausente, no error de red/permiso. Entonces pasar a `none`, limpiar metadata
   local aplicable y `image_has_remote`. Un fallo de metadata tras bytes subidos mantiene
   outbox/atención; un fallo de bytes no impide datos pero impide Actualizado. En pull,
   imagen remota crea estado `uploaded`, conserva archivo válido existente o descarga bajo
   demanda con `ThumbFallback` ante fallo; nunca enviar la ruta local. Cubrir replace→remove,
   primera imagen cancelada antes de subir, objeto huérfano y ediciones concurrentes con
   relectura de estado antes de confirmar. Incluir media de progreso pendiente en el ciclo.
8. **Segunda réplica y consumidores.** Con dos bases locales y backend fake/inyectado,
   descargar en réplica vacía de la misma cuenta custom, imagen, overrides/restauración,
   descanso, timers, rutinas/workouts/historial y metadatos. Debe funcionar en catálogo,
   picker, ficha, rutinas, Live e historial; segunda descarga es idempotente. Con usuario B,
   ninguna fila/objeto/claim de A es visible/modificable. Fallos de red/Storage conservan
   datos existentes y fallback; pendientes locales no se sobrescriben. Live recibe timers
   por streams y reprograma/cancela avisos con claves por `workoutExerciseId`, sin reiniciar
   countdown ni tocar el fallback legacy remoto inexistente.
9. **Perfil y ciclo de app.** Modelo observable con sesión, claim, busy, cola, media,
   atención y último ciclo. Estados: Sin cuenta; Sincronizando si ciclo sano en curso;
   Pendiente si claim/cola/media/descarga quedan por completar sin motor ocupado;
   Necesita atención ante dead-letter o fallo de claim/descarga/Storage; un fallo push
   transitorio queda pendiente y pasa a atención al llegar a dead-letter. Actualizado
   solo con claim completo, cola vacía, sin media pendiente, descarga completa y motor libre.
   `last_successful_sync_at` se fija únicamente al terminar todo ello y
   `sync_needs_attention` solo se limpia tras un ciclo posterior completamente correcto.
   Un error posterior conserva la fecha pero activa atención; otra cuenta no hereda un
   Actualizado previo. Reintentar cambia dead_letter a pending, attempts=0 y
   next_attempt_at=now, conserva payloads/ficheros y ejecuta también claim/media/pull;
   no limpiar atención solo al pulsar. Integrar arranque/login/escrituras/reanudación/
   ciclo 30 s sin canales realtime, evitando ciclos solapados y cancelando timers/subs.
   Mensajes breves en español, sin SQL/tokens/stack traces, targets ≥44 dp, semántica,
   AA y pruebas 320/375/640/1024 dp con textScaler 1.3.

### Matriz mínima de pruebas y evidencia

| Ámbito/CA | Pruebas obligatorias | Evidencia y límite |
|---|---|---|
| Drift/CA-20…22 | Archivos reales 19→20→21 y 20→21; v20 intermedia→21; reapertura; datos/cola/media/checks preservados | SQLite local real; una migración y generación, sin editar `database.g.dart` |
| SQL/CA-23 | Contrato estático de tablas/columnas/checks/índices/triggers/GRANT/RLS/bucket/policies/claim; si hay stack local, migración y dos usuarios | SQL estático no prueba sintaxis/despliegue; stack local no prueba hosted. Sin entorno autorizado, declarar RLS/Storage real no verificado |
| Payload/outbox/CA-20…22 | Arrays/nulos/ISO/path Auth; upsert/delete preferencia; timers idle/running/paused/done; atomicidad, adopción, FIFO por entidad, retry sin duplicados | Tests Dart con DB real en memoria/archivo y pusher/reloj/latencia controlados |
| Claim/push/pull/CA-20…22 | Claim éxito/fallo; colisión preferencia; orden referencial; pending/dead-letter guardado dentro de hidratación; ack seguido de nueva mutación; snapshots parciales sin borrado | Seams de RPC/push/pull, no afirmar Supabase real |
| Segunda réplica/CA-21 | Misma cuenta, réplica vacía y segunda pasada; custom en todas las vistas/referencias, override/restauración/descanso/timers; usuario B aislado | Dos `AppDatabase` y backend/archivos inyectados; prueba funcional realista sin red |
| Media/CA-20/21/23 | Primera subida, reemplazo, remove tras replace, pending_delete/NotFound/error, archivo ausente/corrupto, descarga/fallback, idempotencia, compensación y no borrar original | Storage y reloj/latencia fake; bytes y filesystem reales en temporal; RLS real separada |
| Countdown/CA-22 | Dos dispositivos editando default y start/pause/resume/skip/adjust; nulos de transición; varios timers; `workout_sets.rest_seconds` intacto; avisos reconciliados | Reloj fijo, sin ticks encolados, sin esperas reales arbitrarias |
| Perfil/CA-23 | Cinco estados y transiciones de claim/cola/pull/media; fecha solo ciclo completo; retry; cambio de cuenta; ausencia de secretos; responsive/semántica | Widget/integración con streams y fallos inyectados |
| Regresión/puerta | Suites dirigidas rojo→verde, luego `flutter test --exclude-tags golden` completa y `flutter analyze`; SQL/diff/format; lock/generated/PNG/assets | Informar comandos/resultados exactos, sin skips/goldens/deps ni Git de escritura |

### Riesgos y límites que deben quedar en el cierre

- No presentar `Actualizado` por push parcial: media, progreso, claim y descarga forman
  parte del ciclo completo. No ocultar dead-letter bajo un spinner.
- No reconciliar ausencias de páginas parciales ni permitir que retry viejo revierta un
  estado más reciente. Recheck de outbox dentro de cada transacción de pull.
- No confiar en `updated_at` de dispositivos ni usar la fecha de éxito como cursor.
- No tratar `claim_local_data` como prueba de RLS: es SECURITY DEFINER; exigir Auth,
  EXECUTE mínimo, preservar todas las tablas y no registrar el UUID local como secreto.
- No confundir evidencia fake/local con Supabase hosted. Si no hay autorización/
  credenciales/stack, dejar explícitamente pendiente la validación real y no desplegar.
- No añadir dependencias, PNG/goldens, MapLibre/chart, commits/push/reset/rebase/revert/
  clean ni reescritura. D-119/D-135/D-139 solo cubren sus hashes históricos.
- Entregar al revisor el diff completo, SQL y resultados; **no autoaprobar T-006 ni cerrar
  la spec**. Si surge una decisión estructural no aprobada, devolver bloqueo/pregunta.

### Registro de implementación — 2026-11-30 (pendiente de revisión)

- **Baseline y rojos:** manifiestos SHA-256 de `lib/`+`test/` y de los 34 PNG,
  `git status`/HEAD (`ccdaf2637c188ed0be677136c24c8f38bebd1f76`), lock
  `f3f5f644…` y diff inicial conservados en `/tmp/opencode/hevywork-t006/`.
  Suite dirigida de baseline `sync_engine_test`+`auth_service_test`: **33/33**.
  Rojos dirigidos en `test/t006_sync_contract_test.dart`: **4 fallos / 1 verde**
  (`custom_exercises` y `exercise_preferences` sin whitelist, timers descartados,
  `user_version=20`). Evidencia: `red-contract.txt` y `green-contract.txt`
  (**26/26** tras el fix).
- **Drift 20→21:** `local_profiles.last_successful_sync_at` nullable y
  `sync_needs_attention` no nulo/default false; `schemaVersion=21`;
  `from < 21` con `_addColumnIfMissing`; se conserva `beforeOpen` →
  `_repairIntermediateV20Schema`. Una sola generación `dart run build_runner
  build --delete-conflicting-outputs`: **salida 0, 209 outputs**; el generado
  incluye ambas columnas y no se editó a mano. `test/migration_test.dart`
  actualizó 21 expectativas mecánicas de versión 20→21 sin relajar su sentido;
  `test/t006_migration_v21_test.dart` cubre 20→21, reapertura 21 (DDL/rootpage
  intactos), 19→20→21, datos/cola/media/checks: **3/3**.
- **SQL única:** `supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql`
  redactada según `docs/db.md` (tablas, checks, índices, triggers, GRANT/RLS,
  bucket privado, cuatro policies Storage, claim completo con colisión por
  `updated_at`). `test/t006_sql_contract_test.dart`: **12/12** de contrato
  estático. **No aplicada a hosted**; sin Supabase CLI ni stack local
  desechable en el entorno (D-144).
- **Payload/outbox/ciclo:** whitelist ampliada, nulos tabla-específicos,
  arrays JSON, fechas ISO y `image_path` derivado del Auth UID; `enqueueLocal`
  atómico, adopción idempotente por PK determinista con orden referencial,
  push FIFO con bloqueo por entidad y borrado solo del item confirmado, claim
  éxito/fallo, pull paginado con recheck transaccional, `retryDeadLetters` y
  fecha de éxito solo tras ciclo completo. `test/t006_sync_cycle_test.dart`:
  **13/13**. La instrumentación de repositorios usa un `LocalOutbox` opcional
  inyectado desde `main.dart`, de modo que las regresiones de T-004/T-005
  conservan su comportamiento local puro sin modificarlas.
- **Media:** `test/t006_media_test.dart`: **11/11** (primera subida con bytes
  válidos, reemplazo en la misma clave, replace→remove, `pending_delete`
  con NotFound/error, archivo ausente/corrupto, fallo de subida, compensación
  de metadata, descarga/fallback, path no permitido e idempotencia). El
  archivo local original no se borra al subir.
- **Segunda réplica y consumidores:** `test/t006_replica_test.dart`: **7/7**
  (réplica vacía de la misma cuenta resuelve custom/imagen/override/descanso
  en catálogo y ficha, segunda descarga idempotente, `usuarioB` aislado,
  pendiente local no sobrescrito, start/pause/resume/skip y `adjust` con nulos
  exactos, y `workout_sets.rest_seconds` intacto). Dos `AppDatabase`, backend
  compartido, Storage y reloj/latencia inyectados.
- **Perfil:** `test/t006_profile_state_test.dart`: **10/10** (cinco estados
  derivados, reintento sin borrar datos ni limpiar atención por sí solo,
  cambio de cuenta, ausencia de secretos y 320/375/640/1024 dp con
  `textScaler` 1.3). Tarjeta `ValueListenableBuilder` con targets ≥44 dp.
- **Puerta y análisis:** lote dirigido/adyacente de 19 suites: **295/295**.
  `dart format` sobre 23 Dart (20 reformateados solo por estilo) y verificación
  `--set-exit-if-changed`: **0 cambios**. `flutter analyze`: **No issues found!,
  salida 0**. `git diff --check`: limpio. `flutter test --exclude-tags golden
  --reporter json`: **salida 0**, `done.success=true`, **82 suites**,
  `testStart=testDone=1105`, 130 eventos ocultos del runner, **0 errores**
  (evidencia `full-test-final.json`). Una primera corrida completa tuvo un fallo
  de temporización en la regresión T-001 «un fallo incrementa attempts…»
  (backoff de 1 s bajo carga); aislada, en combinación y en la repetición
  completa pasó sin cambios de producción ni relajación.
- **Límites para el revisor (entrega inicial, superados en la iteración 1):** el
  `DefaultHydrationSink` solo aplicaba snapshots a las entidades nuevas;
  RLS/Storage hosted, sintaxis SQL ejecutada y despliegue real siguen sin
  verificar (D-144): no hay CLI/stack local ni autorización/credenciales. No se
  añadieron dependencias, PNG/goldens, cursores/tombstones/claim fuera de
  contrato, MapLibre/chart ni operaciones Git de escritura. HEAD, lock, 34 PNG,
  MapLibre y el trabajo de T-001…T-005 permanecen intactos. **T-006 no se marca
  aprobada.**

### Iteración correctora 1 — 2026-11-30 (RECHAZADO → corregido, pendiente de revisión)

Se conserva todo el trabajo válido de la entrega inicial y T-001…T-005. Se
corrigen los 4 bloqueantes y 6 mayores con rojo→verde y sin crear v22, nuevo
SQL remoto, dependencias, PNG/goldens ni operaciones Git de escritura.

| # | Hallazgo | Corrección | Prueba |
|---|---|---|---|
| 1 | CHECK con `NOT EXISTS`/subquery inválido en PostgreSQL | `public.spec022_muscle_array_valid(jsonb,text)` `IMMUTABLE STRICT` (array, strings, duplicados `lower/btrim`, equivalencia objetivo); los CHECK solo la invocan. GRANT/REVOKE de la función en la misma migración. | `t006_sql_contract_test.dart`: parser de `CONSTRAINT ... CHECK` sin subconsultas (excluye `WITH CHECK` de RLS), semántica simulada en Dart y revisión de la definición. **16/16**, rojo 2 fallos → verde. Sin afirmar sintaxis ejecutada (no hay Postgres/`psql`). |
| 2 | Hidratación legacy ignorada y `_hydrateTimers` descartaba items ausentes | `DefaultHydrationSink` reconstruye perfiles, customs, preferencias, rutinas+hijos, workouts+items+sets, metas, medidas y fotos con `local_user_id`, FK, timestamps, `upload_status` y recheck transaccional. `reconcileAbsences` solo con snapshots completos, hijo→padre. | `t006_replica_test.dart`: réplica **realmente vacía** (sin siembra de referencias) reconstruye rutinas/workouts/historial/countdown; `t006_consumers_test.dart`: **4/4** widget/integración picker, Live, historial y lifecycle. |
| 3 | Adopción se repetía cada ciclo y tras el ack revertía remoto | Marca durable `local_profiles.adoption_auth_user_id` dentro de la **misma v21** (única regeneración, sin v22). `adoptPreSyncData` transaccional, una vez por identidad, re-derivada al cambiar de cuenta. | `t006_sync_cycle_test.dart`: helper+ack+ciclo completo repetido+dos dispositivos+cambio cuenta; `t006_migration_v21_test.dart` y `migration_test.dart` cubren 19→20→21, 20→21 e intermedia. |
| 4 | «Actualizado» con fotos pendientes/fallo | `PhotoRepository.uploadPending()` → `PhotoCycleResult` que propaga el fallo; `photoRunner` en la fase de media **antes** de fecha/atención (ya no en `finally`); `sync_state` cuenta `progress_photos.upload_status != 'uploaded'`. | `t006_iter1_test.dart`: foto pendiente/fallo Storage/éxito posterior y fecha solo tras toda cola+media+pull. |
| 5 | Descarga de imágenes no conectada; `imagePath` viejo conservado | `imageHydrator` cableado en `main.dart` y en la réplica; `_hydrateCustoms` desvincula la referencia local en replace/remove remoto sin borrar archivos necesarios ni perder pending. | Segunda réplica con bytes reales, remove remoto sin borrar archivo, fallo de descarga reintentable e idempotencia (`t006_replica_test.dart`, `t006_media_test.dart`, `t006_iter1_test.dart`). |
| 6 | Race A→B durante upload | `_upload` verifica fila **y** contenido del archivo contra los bytes efectivamente subidos; si cambió conserva/reencola `pending_upload` para B, sin `uploaded` ni metadata confirmada, conservando `image_has_remote`. | `t006_media_test.dart`: edición con path distinto, mismo path con contenido distinto y corrección en el ciclo siguiente. **14/14**. |
| 7 | Nuevas escrituras no disparan red ni `resumed` | `onCommitted` en catalog/custom/workout, invocado **después** del commit y nunca dentro de la transacción; `WidgetsBindingObserver.didChangeAppLifecycleState(resumed)` en `HevyWorkApp` → `kickAfterCommit()`. | `t006_iter1_test.dart` (orden outbox→commit) y `t006_consumers_test.dart` (reanudación sin solape). |
| 8 | Claim real no persistía `auth_user_id`; fake lo ocultaba | El **motor** persiste `auth_user_id` transaccionalmente tras el RPC; los fakes solo simulan la llamada. | `t006_iter1_test.dart`: claim fallido→éxito sin repetir RPC en ciclos posteriores; fakes de ciclo/réplica sin trabajo oculto. |
| 9 | `upToDate` antes de `busy` y herencia entre cuentas | `_deriveStatus` prioriza «Sincronizando» en ciclo sano; `switchAccount` resetea claim/pull/fecha/atención; el motor limpia la BD al cambiar identidad. | `t006_iter1_test.dart`: A→B login real con relojes distintos y emisión de reset. |
| 10 | Paginación sin orden y borrados por snapshot parcial | `.order(id)` / `.order(date)` en el gateway; el motor descarga TODOS los snapshots antes de hidratar/borrar, detecta claves duplicadas y aborta sin escribir si una página falla. | `t006_iter1_test.dart`: tres páginas, duplicado entre páginas y fallo en página 2. |

**Efectos colaterales revisados:** `user_id` remoto → `local_user_id` local, FK
en orden referencial, timestamps ISO→segundos con defaults para columnas NOT
NULL, auditoría local no reescrita en updates, `progress_photos.upload_status`
`uploaded` al hidratar, `workout_sets.completed` y `rest_seconds` conservados,
`deleted flags` inexistentes en estas tablas (borrado físico solo con snapshot
completo). Sin `skips`, relajación de expectativas, `timeouts` ni goldens.

**Verificación de la iteración:** lote dirigido/adyacente de 26 suites
**362/362**; `flutter test --exclude-tags golden --reporter json` **salida 0**,
`done.success=true`, **84 suites**, `testStart=testDone=1133`, 134 eventos
ocultos, **999 pruebas reales, 0 errores**; `flutter analyze` **0 incidencias**;
`dart format --set-exit-if-changed` **0 cambios**; `git diff --check` limpio;
`build_runner` único de la iteración **salida 0, 213 outputs, 58 s**.
`pubspec.lock` `f3f5f644…`, 34/34 PNG y MapLibre con hashes intactos; HEAD
`ccdaf2637c188ed0be677136c24c8f38bebd1f76`, sin staged ni operaciones Git de
escritura. **Límite hosted (D-144):** sin Supabase CLI, `psql` ni stack local;
RLS/Storage reales, sintaxis SQL ejecutada y despliegue siguen sin verificar.
**T-006 continúa IMPLEMENTADA — PENDIENTE DE REVISIÓN INDEPENDIENTE**, sin
autoaprobación ni cierre de spec.

### Iteración correctora 2 — 2026-12-01 (RECHAZADO → corregido, pendiente de revisión)

Se conservan todos los fixes aceptados de la iteración 1. **Sin cambio de
esquema**: `schemaVersion = 21`, `tables/*.dart` y `database.g.dart` byte a byte
idénticos al manifiesto de la iteración 1, por lo que **no se ejecutó
`build_runner`**. Una sola SQL remota, sin aplicar hosted.

| # | Hallazgo | Corrección | Prueba |
|---|---|---|---|
| B1 | v21 inicial real no recibía `adoption_auth_user_id` | `_repairIntermediateV21Schema()` en `beforeOpen`: idempotente, sin bajar `user_version`, con guarda de tabla legacy inexistente; conserva la reparación v20 | `t006_iter2_test.dart` `PRAGMA user_version=21` + columna ausente, datos/`LocalProfile`/reapertura no-op; rojo→verde también en `migration_test.dart «esquema antiguo se reconstruye»` |
| B2 | `_hydrateProfile` pisaba nombre/unidades/sexo/altura/avatar | `unconfirmedKeys` + recheck transaccional como el resto de entidades | 2/2: pending, backoff futuro, dead_letter, snapshot viejo, avatar_url T-001 y éxito confirmado |
| B3 | adopción excluía legacy y `reconcileAbsences` borraba datos pre-T-006 sin outbox | `legacyAdoptionColumns`/`legacyAdoptionPayload` adoptan 9 entidades legacy en orden referencial con marca atómica; reconciliación exige identidad y propietario local (JOIN con el padre) | 4/4: filas sin cola sobreviven, ack posterior, A→B sin destruir A, snapshot de B no borra A, dead_letter/rechazo y borrado remoto legítimo |
| M4 | replace remoto con la MISMA clave conservaba bytes A | `remoteNewer` compara `updated_at` con la revisión hidratada; invalida `image_path` y fuerza descarga | 1/1: bytesA→B, contenido B en archivo, idempotencia sin descargas innecesarias y remove |
| M5 | fotos hidratadas `path=''`, `Image.file('')` | `PhotoDownloader`/`hydrateRemotePhoto`/`ensureLocal`/`ensureLocalPhoto` + `photoHydrator`; fallo de descarga propaga a `PhotoCycleResult` | 2/2 repositorio + réplica con `path` real/archivo existente + widget `ProgressView` con `FileImage`; sin «Actualizado» prematuro |
| M6 | reset A→B no ocurría si `AuthService` ya escribió `authUserId=B` | `previousIdentity = adoptionAuthUserId ?? authUserId` antes de `runCycle` | 1/1 con `AuthService` real (`FakeGoTrue.overrideUserId`), fallo de pull de B y sin heredar «Actualizado» de A |
| M7 | `DATE` civil parseada como UTC cambiaba día/identidad | `civilDateSeconds` (medianoche local) vs `instantSeconds` (UTC); `syncEntityKey`, specs y reconcile coherentes | 2/2: componentes año/mes/día, `civil − utcMidnight = −offset`, upsert/reconcile sin duplicados ni borrados |
| m8 | consumidores eran smoke tests | Live con countdown running (`DESCANSO · …`, `1:00`, controles por ID), historial con picker que añade el custom, rutinas vía `routineExercises()`, anti-solape con primer ciclo bloqueado por `Completer` | `t006_consumers_test.dart` 5/5, sin skips/timeouts |

**Efectos colaterales revisados:** adopción legacy en orden referencial sin
reintroducir reversión remota (FIFO por entidad y marca durable intactos),
`updated_at` de auditoría local no reescrito en updates, media/fotos en la fase
correcta del ciclo, SQL válida, claim persistido, `busy` prioritario y paginación
ordenada conservados. Sin cursores/tombstones/claim fuera de contrato.

**Incidencias de entorno documentadas (no relajación):** el cambio de fecha del
sistema Nov 30 → Dic 1 dejó `train_view_test.dart` en rojo porque
`volumeInMonth` excluye `now − 1 día` el día 1 del mes; se aplicó `feedSeedDate()`
(día 1 del mes en curso) **sin modificar ninguna aserción** (precedente D-134).
La capa RW del unionfs del SDK desapareció y el pub cache quedó incompleto; se
restauró con `flutter pub get`, con `pubspec.lock` byte a byte idéntico.

**Verificación:** lote dirigido/adyacente de 23 suites **335/335**; `flutter test
--exclude-tags golden --reporter json` **salida 0**, `done.success=true`,
**85 suites**, `testStart=testDone=1149` **eventos del runner**, **135
ocultos** (`hidden` en `testDone`), **1014 pruebas reales/visibles, 0 errores**
(repetida tras el último `dart format`); recuento corregido en iteración 3:
1149 era el total de eventos, no de pruebas. `flutter analyze` **0 incidencias**;
`dart format --set-exit-if-changed` **0 cambios**; `git diff --check` limpio.
`pubspec.lock` `f3f5f644…`, 34/34 PNG, MapLibre, HEAD
`ccdaf2637c188ed0be677136c24c8f38bebd1f76` y trabajo T-001…T-005 intactos; sin
staged ni operaciones Git de escritura. **Límite hosted (D-144):** sin CLI/`psql`
ni stack local; RLS/Storage/sintaxis PostgreSQL ejecutada y despliegue siguen sin
verificar. **T-006 continúa IMPLEMENTADA — PENDIENTE DE REVISIÓN INDEPENDIENTE**,
sin autoaprobación ni cierre de spec.

### Iteración correctora 3 — 2026-12-01 (RECHAZADO → corregido, última del ciclo)

Se conservan todos los fixes aceptados de las iteraciones 1 y 2. **Sin cambio
de esquema**: `schemaVersion = 21`, `tables/*.dart` y `database.g.dart`
intactos, **sin `build_runner`**; única SQL remota sin aplicar hosted.

| # | Hallazgo | Corrección | Prueba roja→verde |
|---|---|---|---|
| B1 | La adopción convertía toda legacy en upsert y la empujaba antes de conocer el remoto; `updated_at` del servidor hacía parecer nueva una copia vieja | `AdoptionPrefetch` + `localWinsAdoption`: prefetch seguro de los 9 snapshots de adopción ANTES de encolar/empujar, comparación de revisiones por identidad, remoto ausente adopta, remoto más nuevo se conserva, local efectivamente más nuevo se sube. Prefetch sólo LEE (no hidrata/reconcilia/toca pending). Fallo de prefetch → aborta antes de push/marca sin pérdida (D-165) | Rojo `Actual: 'Rutina local vieja'` y `adoptionAuthUserId=null` en fallo → **5/5**: remoto más nuevo conservado (0 pushes de esas entidades), ausente adoptado, local más nuevo subido, fallo prefetch con 0 push/sin marca/atención, segundo dispositivo |
| B2 | Foto descubierta en pull con `photoHydrator` null quedaba `uploaded/path=''`; `photoRunner` ya había pasado y el ciclo marcaba «Actualizado» | `PhotoHydrationException` invalida el pull; `sync_state.refresh` cuenta `uploaded`+`path` vacío como media pendiente; `hydrateRemotePhoto` idempotente; `uploadPending` reintenta sin subir la foto remota como nueva | Rojo `fecha fijada pese al fallo` → **1/1**: sin fecha/atención/`upToDate`, intención reintentable, ciclo siguiente con `path` real y fecha, sin filas duplicadas y 0 pushes de `progress_photos` |
| M3 | `hydrateImage` escribía `uploaded/path` sin recheck tras el `await download` | Identidad de fila + huella de contenido capturadas antes y rechequeadas en transacción con `unconfirmedKeys`; escritura `.tmp`+`rename` con destino único por contenido; limpieza de temporales sin borrar originales | Rojo `Actual: 'uploaded'` → **2/2**: descarga A bloqueada → edición B → conserva B/`pending_upload`/bytes B/outbox y luego el ciclo de media sube B y converge; mismo path + dead_letter |
| m4 | Recuento inflado: se afirmaba «1149 pruebas reales» | Los `testStart/testDone` son eventos del runner; se separan eventos, ocultos y pruebas reales/visibles en todos los docs y en el informe | Verificación JSON: iteración 1 = 1133 eventos/134 ocultos/**999 reales**; iteración 2 = 1149/135/**1014**; iteración 3 = **1158 eventos, 86 suites, 136 ocultos, 1022 pruebas reales/visibles**, 0 errores, salida 0 |

**Efectos colaterales revisados:** el prefetch añade 9 lecturas puntuales por
ciclo de adopción (se adaptó la expectativa de conteo en
`t006_sync_cycle_test.dart`, ahora exige MÁS lecturas, sin relajar); el fallo
de pull del test A→B se simuló en una tabla no prefetcheada. No se reintrodujo
reversión remota, no se hidrataron pendientes, no se añadieron cursores/
tombstones/versiones nuevas, y `claim → adopción → push → media → pull` sigue
vigente. Conservadas: reparaciones v21/v20, perfil protegido, reset A→B,
`DATE` civil, replace remoto, consumers fuertes, SQL válida, adopción no
repetida, fotos en fase media, race upload, postcommit, claim persistido,
`busy`, paginación y harness de fecha.

**Verificación:** lote dirigido/adyacente de 24 suites **355/355**; `flutter
test --exclude-tags golden --reporter json` **salida 0**, `done.success=true`,
**86 suites**, `testStart=testDone=1158` eventos, **136 ocultos**, **1022
pruebas reales/visibles, 0 errores**; `flutter analyze` **0 incidencias**;
`dart format --set-exit-if-changed` **0 cambios**; `git diff --check` limpio.
`pubspec.lock` `f3f5f644…`, 34/34 PNG, MapLibre, HEAD
`ccdaf2637c188ed0be677136c24c8f38bebd1f76` y trabajo T-001…T-005 intactos; sin
staged ni operaciones Git de escritura. **Límite hosted (D-144):** sin CLI/
`psql` ni stack local; RLS/Storage/sintaxis PostgreSQL ejecutada y despliegue
siguen sin verificar. **T-006 continúa IMPLEMENTADA — PENDIENTE DE REVISIÓN
INDEPENDIENTE**, sin autoaprobación ni cierre de spec.

### Corrección adicional autorizada «si termina» — IMPLEMENTADA, pendiente de revisión independiente (2026-12-01)

- **Estado:** **T-006 IMPLEMENTADA — CORRECCIÓN FINAL (ITERACIÓN 5) —
  PENDIENTE DE REVISIÓN INDEPENDIENTE**, sin aprobación ni cierre de spec.
  Implementador obligatorio: **`opencode-go/hy4`**. Solo los dos bloqueantes
  siguientes; se conservan los demás fixes y el histórico de las tres iteraciones.
  No hay preguntas de producto: las reglas derivan de constitution, spec, `docs/db.md`,
  D-141/D-142 y del patrón D-166 para fotos.
- **Límites:** sin cambiar schemaVersion, SQL, dependencias, cursores/tombstones,
  MapLibre/chart ni hosted; sin producción/tests/Git desde esta planificación.

#### Bloqueo 1 — D-169: adopción legacy sin comparación de relojes

D-165 queda **histórica superada únicamente en `localWinsAdoption`/comparación de
`updated_at`/`client_updated_at`**. Su prefetch, aborto antes de push/marca, orden y
protección de pendientes se mantienen. El antiguo test «local más nuevo gana» deja de
ser un contrato válido y debe sustituirse, no conservarse como comportamiento esperado.

Ámbito: únicamente las nueve tablas de `legacyAdoptionColumns` que usan esa rama;
no se amplía a profiles/customs/preferencias ni a otras áreas. Regla exacta:

1. **Identidad remota existente + fila legacy sin pending/dead-letter explícito:**
   Supabase prevalece siempre por presencia. No crear/ejecutar upsert de adopción y
   dejar que el pull hidrate el remoto, con cualquier skew de días. Un `adopt_*` previo
   no confirmado puede retirarse por ser intención de adopción, nunca una mutación del
   usuario. No se compara ningún timestamp.
2. **Identidad remota ausente:** conservar/crear una única intención `adopt_*` con los
   datos locales y orden referencial. Inserción/adopción idempotente, sin relojes.
3. **Pending/dead-letter explícito:** no es una fila legacy adoptable. Se conserva su
   outbox y orden normal, no se descarta ni se reemplaza por `adopt_*`; la hidratación
   sigue sin pisarlo. Esto incluye una mutación creada durante prefetch, protegida por
   recheck transaccional. Tras ack puede aceptarse la versión servidor.
4. **Prefetch incompleto/fallido:** aborta antes de encolar/push y antes de fijar
   `adoption_auth_user_id`; datos intactos, atención y sin nueva fecha de éxito.

#### Bloqueo 2 — D-170: fallo de bytes custom durante pull

- Si la imagen remota esperada no tiene hydrator, la descarga/validación falla o el
  archivo válido no puede persistirse, lanzar un fallo de hidratación explícito como
  `PhotoHydrationException`; no devolver éxito `uploaded/path=null`. El pull falla,
  activa atención y no fija/renueva `last_successful_sync_at`. Una fecha anterior solo
  queda como histórico, nunca como Actualizado.
- `sync_state.refresh` cuenta como pendiente un custom `uploaded` cuya imagen remota
  carezca de bytes locales válidos: ruta nula, archivo ausente/ilegible/corrupto o bytes
  que no pasan el validador real, aunque exista `image_path`. No añadir estados SQL.
  Un archivo válido offline no requiere red; sin bytes válidos se conserva metadata y
  `ThumbFallback`, pero no Actualizado.
- Conservar metadata/clave remota para el siguiente pull; no crear alta, upload/outbox
  ni borrar el custom. El reintento descarga el mismo objeto con escritura atómica e
  idempotencia (una fila, archivo válido único, sin duplicados). Solo un ciclo posterior
  completamente correcto fija fecha y limpia atención.
- Distinguir fallo real de cancelación por carrera: A→B conserva la identidad/huella,
  pending/outbox y bytes de B, sin confirmar A. La cancelación no acredita bytes de A;
  el estado de B determina pendiente/éxito. Mantener las pruebas D-167 y fallback offline.

#### Matriz mínima para implementador/revisor

| Bloqueo | Casos | Aserciones imprescindibles |
|---|---|---|
| D-169/skew | Local +días/remoto −días y local −días/remoto +días, identidad remota existente | 0 upsert de adopción en ambos; remoto intacto e hidratado, sin leer relojes |
| D-169/local-only | Remoto ausente; reintento de adopción | Un único `adopt_*`, payload/orden correctos, sin duplicados |
| D-169/pending | Pending y dead-letter con remoto existente; mutación durante prefetch | Nada eliminado/hidratado encima; outbox explícito y ack normal |
| D-169/dispositivo | A adopta local-only; B abre después con identidad remota | B no revierte ni re-sube; ambos convergen a Supabase |
| D-169/prefetch | Fallo/página incompleta | 0 push/adopción/marca/fecha; atención y datos intactos |
| D-170/pull falla | Descarga falla, bytes nulos/corruptos o hydrator ausente | Sin fecha/Actualizado, atención, media pendiente, metadata/fallback y 0 alta |
| D-170/reintento | Siguiente ciclo con bytes válidos y repetición | Una fila/archivo, sin upload/duplicados; fecha y atención limpia |
| D-170/race/offline | A bloqueada→B reemplaza; path corrupto; offline sin bytes | B preservado; uploaded inválido pendiente; fallback sin éxito falso |

**Cierre requerido:** regresiones dirigidas rojo→verde y después puerta completa no
golden + analyze, revisión independiente y límites hosted explícitos. No autoaprobar
T-006 ni cerrar la spec.

#### Bitácora de implementación — iteración 4 (`opencode-go/hy4`, 2026-12-01)

| # | Bloqueante | Corrección | Rojo → verde |
|---|---|---|---|
| D-169 | `localWinsAdoption` comparaba relojes y permitía que una copia local pre-T-006 con `updated_at` adelantado revertiera un remoto existente | Eliminada la comparación `updated_at`/`client_updated_at` en las 9 tablas `legacyAdoptionColumns`. Decisión por presencia: remoto existente → 0 upsert de adopción y pull hidrata; ausente → único `adopt_*` idempotente. `_pendingItemsByKey` + `_retireAdoptionIntent` distinguen mutación del usuario de intención de adopción; recheck transaccional protege pending/dead-letter y mutaciones nacidas durante el prefetch. Guarda de prefetch completo (tabla ausente → `StateError`) antes de abrir la transacción | Rojo: `Actual: 'Rutina local pre-T-006'`/upsert indebido → **8/8** en D-169: skew +días/−días y −días/+días con 0 upsert y remoto hidratado, local-only + reintento, pending/dead-letter, mutación durante prefetch, `adopt_*` retirado, segundo dispositivo, fallo/incompleto con 0 push/marca/fecha y atención |
| D-170 | Un custom `uploaded` con `image_path` remoto pero sin bytes válidos contaba como ciclo completo: `hydrateImage` tragaba el fallo y `sync_state` sólo miraba `pending_upload` | `CustomImageHydrationException` (equivalente a `PhotoHydrationException`) desde el sink; `ImageHydrationResult {resolved, cancelled, failed}` en `hydrateImage`; verificación de metadata/clave y de bytes reales (D-171 sustituye después la primera etapa por `validateCustomImageBytes` completo); `sync_state.refresh` cuenta custom `uploaded` con ruta nula/ausente/ilegible/corrupta; cancelación A→B (`cancelled`) no acredita A | Rojo: `fecha fijada` y `mediaPendingCount=0` → **3/3** en D-170: hydrator ausente/null/corrupto/download fallido sin fecha y con atención + convergencia idempotente sin upload/duplicados; path corrupto/offline pendiente; race A→B con B/pending/outbox/bytes preservados y distinción cancelación/fallo |

- **Rojo global de la iteración:** 11 pruebas, **5 verdes / 6 rojos** (todos de
  comportamiento, sin errores de compilación). **Verde global: 11/11**, salida 0.
- **Contrato antiguo sustituido, no relajado:** `t006_iter3_test.dart` «local
  efectivamente más nuevo sí se adopta y sube» pasa a «sin relojes: remoto
  existente prevalece aunque el local sea más nuevo» con 0 upsert y remoto
  hidratado. `t006_consumers_test.dart` inyecta bytes válidos y endurece
  `imagePath` de `isNull` a ruta real.
- **Conservado íntegro:** D-165 (prefetch y aborto antes de push/marca, superada
  SOLO en comparación de relojes), D-166/D-167, perfiles, reset A→B, `DATE`
  civil, replace remoto, consumers, SQL única, adopción no repetida, fotos en
  fase media, race upload, postcommit, claim/busy/paginación y harness de fecha.
- **Verificación:** lote dirigido/adyacente 21 suites **240/240**; `flutter test
  --exclude-tags golden --reporter json` **salida 0**, `done.success=true`,
  **87 suites**, `testStart=testDone=1170` eventos, **137 ocultos**, **1033
  pruebas reales/visibles**, **0 errores/0 fallos/0 skips**; `flutter analyze` **0**;
  `dart format --output=none --set-exit-if-changed` **0 cambios** sobre los 9
  Dart modificados; `git diff --check` limpio. **Sin `build_runner`**
  (`schemaVersion = 21`, `tables/*.dart` y `database.g.dart` intactos);
  `pubspec.lock` `f3f5f644…`; 34/34 PNG (3 artefactos de fallo golden restaurados
  byte a byte); MapLibre `3e86601b…`; una sola SQL `spec022` sin aplicar hosted;
  HEAD `ccdaf2637c188ed0be677136c24c8f38bebd1f76`, sin staged ni Git de escritura.
- **Recuento corregido (D-168):** iteración 1 = 1133/134/**999**; iteración 2 =
  1149/135/**1014**; iteración 3 = 1158/136/**1022**; iteración 4 =
  **1170/137/1033** (1022 + 11 regresiones + 1 `loading` oculto).
- **Límite hosted (D-144):** sin CLI/`psql` ni stack local; RLS/Storage reales,
  sintaxis PostgreSQL ejecutada y despliegue continúan sin verificar.
- **Estado:** **IMPLEMENTADA — ITERACIÓN CORRECTORA 4 — PENDIENTE DE REVISIÓN
  INDEPENDIENTE**. Sin autoaprobación ni cierre de spec; sin preguntas abiertas.

#### Bitácora de corrección final — iteración 5 (2026-12-01)

| # | Hallazgo | Corrección | Rojo → verde |
|---|---|---|---|
| D-171 (bloqueante) | `hasValidCustomImageSignature` sólo miraba delimitadores y se usaba como criterio completo en refresh/sink; aceptaba JPEG6B, PNG sin IDAT y PNG CRC inválido | Eliminado el helper. `DefaultHydrationSink` y `SyncStatusNotifier` usan `validateCustomImageBytes` real, incluido `ui.instantiateImageCodec`; cualquier imagen no decodificable queda pendiente o invalida el pull | **7/15 verdes y 8/15 rojos → 17/17**: JPEG6B, PNG sin IDAT, PNG CRC inválido, WebP sin payload, arbitrarios y válidos en refresh/sink/ciclo; reintento converge |
| D-172 (menor) | `refresh` repetía `readAsBytesSync` de hasta 2 MiB por custom en UI y dos refrescos solapados duplicaban cálculo/emisión | Lectura y validación `await`; ausencia/ilegible/error = pendiente; `_refreshInFlight` comparte el cálculo en vuelo | Rojo anti-solape `Expected: <1> Actual: <2>` → verde; pruebas adicionales de espera real del validador, error asíncrono y nuevo cálculo tras completar |

- **Conservado:** D-169 y todos los fixes anteriores, incluidos prefetch/aborto,
  race A→B, `pending_upload`/outbox, fecha sólo tras ciclo completo, v21/v20,
  `DATE` civil, replace remoto, consumers y harness de fecha. Sin nuevos estados
  SQL, esquema, SQL, dependencias, PNG/goldens ni Git de escritura.
- **Verificación:** lote dirigido/adyacente de **27 suites, 351/351**; `flutter
  test --exclude-tags golden --reporter json` **salida 0**, `done.success=true`,
  **88 suites**, `testStart=testDone=1188` eventos, **138 ocultos**, **1050
  pruebas reales/visibles**, **0 errores/0 fallos/0 skips**; `flutter analyze`
  **0**; `dart format --output=none --set-exit-if-changed` **0 cambios** sobre 6
  Dart; `git diff --check` limpio. `schemaVersion=21`, sin `build_runner`,
  `pubspec.lock` `f3f5f644…`, 34/34 PNG y MapLibre `3e86601b…` intactos; una SQL
  `spec022` sin hosted; HEAD `ccdaf2637c188ed0be677136c24c8f38bebd1f76`,
  `staged=0`.
- **Recuento (D-168):** iteración 1 = 1133/134/**999**; iteración 2 =
  1149/135/**1014**; iteración 3 = 1158/136/**1022**; iteración 4 =
  1170/137/**1033**; iteración 5 = **1188/138/1050** (1033 + 17 nuevas + 1
  `loading` oculto).
- **Límite hosted (D-144):** sin Supabase CLI/`psql` ni stack local; RLS/Storage
  reales, sintaxis PostgreSQL ejecutada y despliegue siguen sin verificar.
- **Estado:** **IMPLEMENTADA — ITERACIÓN FINAL 5 — PENDIENTE DE REVISIÓN
  INDEPENDIENTE**, sin autoaprobación ni cierre de spec.

### Revisión final T-006 iter5 — APROBADO y cierre de la spec (2026-12-01)

- **Veredicto independiente:** **APROBADO**, sin hallazgos bloqueantes, mayores o
  menores. Confirmó validador real T004 en sink/refresh, async anti-solape, D-169/D-170
  y **1050 pruebas reales/visibles = 1188 eventos − 138 ocultos**. **T-001…T-006
  APROBADAS**; `tarea_actual: ninguna/spec022 cerrada`.
- **Cierre:** spec **completada/cerrada funcional y técnicamente en alcance local/seams**,
  por revisión independiente y no autoaprobación. Se conservan iteraciones y D-140…D-172,
  sin nuevas decisiones ni preguntas.
- **Límites de evidencia:** tests/analyze declarados, no reejecutados por el revisor y
  `/tmp` inaccesible. HEAD/origin `ccdaf2637c188ed0be677136c24c8f38bebd1f76` sin cambios.
- **Pendientes fuera del alcance ejecutado:** despliegue/validación hosted de
  SQL/RLS/Storage antes de producción (D-144); chart textScaler diferido; MapLibre
  investigación independiente, no implementación. **No se afirma Supabase aplicado ni
  production readiness.** Registro final sin código/tests/MapLibre/pubspec/PNG, suite,
  Git ni hosted.

## T-OPS-022-01 — Blindar `claim_local_data` antes del despliegue 022

- **Estado:** **IMPLEMENTADA — INCIDENCIA GIT RESUELTA POR D-176.** El guarda y sus
  regresiones estáticas ya están implementados. La autorización T-OPS-022-03/04 declara
  la 022 aprobada localmente, sin inventar otro veredicto independiente; la migración
  continúa sin aplicar y CA-OPS-05 sigue pendiente.
- **Trazabilidad:** US-05, FR-07/FR-16, CA-23, NFR-03/NFR-05/NFR-06/NFR-08;
  despliegue hosted pendiente de D-144.
- **Dependencias:** D-173…D-176. T-001…T-006 permanecen aprobadas solo en su
  alcance histórico local/seams. Esta tarea no autoriza hosted, instalación,
  dependencias ni operaciones Git.
- **Resultado de la tarea:** corrección y evidencia estática/local revisada. La
  aplicación y validación hosted son una puerta operativa posterior, no un
  resultado que el implementador pueda marcar como completado aquí.

### Regla mínima obligatoria — D-173

1. `auth.uid()` NULL falla con `42501`; no se ejecuta DML.
2. `p_local_user_id` NULL falla con `22023`; ya no es un no-op.
3. `p_local_user_id = auth.uid()` devuelve éxito sin efectos.
4. Para cualquier otro UUID, una fila coincidente en `auth.users` prueba que la
   fuente es una identidad Auth existente: fallar con `42501` antes de cualquier
   DML. La regla incluye identidades anónimas y no admite bypass por email,
   proveedor, `is_anonymous` o metadata.
5. Solo un UUID ausente de `auth.users` puede continuar por el cuerpo legacy.
   `auth.users` es la fuente necesaria y suficiente. No consultar `profiles`:
   también tiene FK a Auth, es mutada por el claim y no aporta una prueba mejor.
6. No se afirma propiedad criptográfica del UUID local: un UUID inventado y
   ausente solo recibe un no-op en el esquema válido. La adopción real ocurre
   después, cuando el cliente inyecta el `auth.uid()` actual en cada upsert.

### SQL exacto que debe sustituir solo al guarda inicial

El `declare`, la firma, `SECURITY DEFINER`, `SET search_path TO ''`, los DML
posteriores y los `REVOKE`/`GRANT` se conservan. Inmediatamente después del
`begin`, y antes de todos los `update`/`delete`, el contrato es:

```sql
  if v_uid is null then
    raise exception 'claim_local_data requiere sesion iniciada'
      using errcode = '42501';
  end if;

  if p_local_user_id is null then
    raise exception 'claim_local_data requiere un identificador local'
      using errcode = '22023';
  end if;

  if p_local_user_id = v_uid then
    return;
  end if;

  if exists (
    select 1
    from auth.users u
    where u.id = p_local_user_id
  ) then
    raise exception 'claim_local_data no puede reclamar una identidad Auth existente'
      using errcode = '42501';
  end if;
```

Después continúa, sin reordenar ni reescribir, el primer `update public.workouts`
y el resto del cuerpo existente. Cualquier excepción debe propagarse: no capturarla
ni devolver éxito parcial. Los mensajes no incluyen UUID, tokens ni datos de filas.

### Invariantes quirúrgicos

- Se edita **la misma** `20261123000000_spec022_custom_exercises_rest_sync.sql`
  porque sigue sin aplicar; nombre/versión y total de 15 archivos no cambian.
  Las 14 migraciones anteriores permanecen byte a byte intactas. No crear una 16.
- El diff SQL queda limitado al guarda anterior. No cambiar tablas, constraints,
  índices, triggers, RLS, grants, bucket, policies, validador muscular ni las
  reasignaciones/colisión de preferencias existentes.
- No modificar `auth_service.dart`, `sync_engine.dart`, `supabase_gateways.dart`,
  payloads, firma/parámetros del RPC, drift ni `database.g.dart`. Sin `build_runner`.
- Conservar los `update` de workouts/items/sets, rutinas/hijos, goals,
  body_metrics, progress_photos, custom_exercises, exercise_preferences y
  profiles, y los dos `delete` de colisión de preferencias. Todos quedan detrás
  del guarda; ninguno puede ejecutarse para una fuente Auth distinta del llamante.
- No introducir una excepción para cuentas anónimas: sin una relación de
  propiedad verificable, permitiría a B reclamar el UID anónimo de A.

### Límite de la prueba positiva que no debe ocultarse — D-174

El flujo vigente es `claim → adopción/push`, y `buildRemoteRow` ya inyecta el Auth
UID. Por eso un UUID local ausente de `auth.users` puede completar el RPC como
no-op y el push posterior adopta correctamente los datos locales.

Todas las tablas reasignadas tienen FK a `auth.users`. En consecuencia, **no es
posible sembrar hosted filas válidas cuya fuente carezca de identidad Auth**.
No desactivar FK/RLS, no usar `session_replication_role`, no alterar tablas para
crear ese fixture y no registrar un usuario anónimo como si fuera «sin Auth».
La conservación de los DML legacy se verifica estáticamente; la prueba positiva
hosted del flujo real es RPC no-op + push completo del cliente. La prueba con una
fuente Auth existente es negativa y debe demostrar cero reasignaciones. Si se
exigiera además una reasignación positiva desde otra identidad Auth, haría falta
una nueva decisión de producto/autenticación con prueba de propiedad del
_dispositivo_; no se improvisa en esta tarea.

### Archivos autorizados para el implementador

- `supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql`:
  únicamente el guarda indicado.
- `test/t006_sql_contract_test.dart`: regresiones estáticas rojo→verde del guarda
  y conservación del resto del contrato.
- `memory.md` y este `tasks.md`: resultados reales y revisión.
- Ningún otro archivo. Las pruebas hosted se documentan como evidencia operativa
  posterior, sin incorporar credenciales ni artefactos al repositorio.

### Criterios de aceptación

- **CA-OPS-01:** **Given** una sesión de B y filas pertenecientes a A, **When** B
  invoca el RPC con el UID Auth de A, **Then** falla con `42501` antes del primer
  DML y todas las filas, preferencias, claves y objetos de A/B quedan intactos.
- **CA-OPS-02:** **Given** una sesión de A, **When** invoca su propio UID, un NULL
  o un UUID local ausente de Auth, **Then** respectivamente obtiene no-op exitoso,
  error `22023` o continuación sin apropiación cruzada; sin sesión, la llamada es
  denegada y no toca datos.
- **CA-OPS-03:** **Given** la migración previa, **When** se revisa el diff final,
  **Then** solo cambia el guarda, se conservan todas las reasignaciones y la
  colisión de preferencias, RLS/Storage no cambian y sigue habiendo 15 migraciones.
- **CA-OPS-04:** **Given** el SQL vulnerable actual, **When** se ejecutan las nuevas
  regresiones estáticas, **Then** primero fallan por ausencia/orden del guarda y
  después pasan sin relajar aserciones; las suites existentes y la puerta completa
  no golden + `flutter analyze` terminan en verde.
- **CA-OPS-05:** **Given** dos usuarios sintéticos y un UUID local inexistente en
  Auth, **When** se ejecute posteriormente la matriz hosted, **Then** se archivan
  resultados de rechazo cruzado, no-op, NULL/anon, adopción mediante push, RLS y
  Storage. Hasta obtener esa evidencia, el despliegue permanece pendiente y esta
  tarea no declara producción ni SQL aplicada.

### Matriz mínima de pruebas

| Capa | Casos obligatorios | Evidencia/límite |
|---|---|---|
| Estática roja | Extraer el cuerpo del RPC y comprobar que el SQL actual no contiene el guarda `auth.users`, acepta NULL como no-op y permite DML tras solo comprobar sesión | Rojo conservado en `/tmp/opencode/hevywork-t-ops-022-01/`; no modificar la expectativa para aceptar el SQL vulnerable |
| Estática verde | Orden sesión → NULL → propio UID → existencia Auth → DML; `22023`/`42501`; ningún bypass `is_anonymous`/metadata; todos los `update`/`delete` y grants conservados | Comparar cuerpo completo y diff, no solo `contains` aislados; hash nuevo de SQL y hashes de las 14 previas |
| Regresión local | `t006_sql_contract_test`, sync/auth/ciclo/réplica; después selección completa `flutter test --exclude-tags golden --reporter json`, `flutter analyze` y formato del test tocado | Resultados exactos, sin skips, dependencias, `build_runner`, PNG o Git; no equivale a Postgres hosted |
| Hosted anti-claim | Con grafos completos sintéticos de A y B, B→A y A→B fallan; comprobar antes/después todas las tablas, unicidad de preferencias, FK, Storage y que B no recibe filas de A | Dos usuarios sintéticos; cero filas cambiadas. No registrar JWT, secretos ni datos reales |
| Hosted límites | Propio UID no-op; NULL autenticado `22023`; anon denegado; UUID aleatorio ausente no-op; error sin fuga de UUID | Respuestas/códigos y snapshots saneados |
| Hosted adopción legítima | Datos locales bajo UUID L ausente → RPC como A → push real del cliente → todas las entidades quedan con `user_id=A`, FK/referencias y preferencia íntegras; segunda pasada idempotente | Prueba el flujo vigente claim→push, no una reasignación imposible desde L remoto |
| Hosted RLS/Storage | A/B sin lectura/escritura/borrado cruzado; UPDATE con `USING`+`WITH CHECK`; upsert propio, carpeta ajena denegada; buckets previos sin regresión | CA-23 sigue siendo una puerta separada antes de producción |

### Resultado de implementación local — 2026-12-01

- **CA-OPS-04, rojo→verde demostrado:** antes de modificar SQL,
  `flutter test test/t006_sql_contract_test.dart --exclude-tags golden --reporter expanded`
  terminó con salida 1 y **17 verdes / 3 rojas**: NULL todavía compartía el no-op, faltaba
  el guarda `auth.users` y el prefijo no era el requerido. El control de conservación de
  DML/grants ya pasaba. Tras el guarda, la misma selección terminó **20/20**, salida 0.
  Evidencias: `/tmp/opencode/hevywork-t-ops-022-01/red-targeted.txt`,
  `red-targeted.exit`, `green-targeted.txt` y `green-targeted.exit`. Un primer intento del
  harness falló por flags inline de `RegExp`; se corrigió solo esa construcción y se repitió
  el rojo válido antes del fix, sin alterar expectativas.
- **Regresiones añadidas, sin relajar las existentes:** cuatro casos extraen la función.
  Los tres primeros comprueban `NULL → 22023`, propio UID como único no-op, identidad Auth
  existente → `42501` antes del primer DML y prefijo completo/ordenado sin bypass por
  anonimato, email, proveedor, metadata/JWT ni captura de excepciones. El cuarto exige byte
  a byte los 12 `update`, 2 `delete`, su orden, colisión de preferencias, perfil y grants.
- **Dirigidas/adyacentes:** `t006_sql_contract_test`, `sync_engine_test`,
  `auth_service_test`, `t006_sync_cycle_test`, `t006_replica_test` y
  `t006_sync_contract_test` terminaron **80/80**, salida 0 (`directed.txt`).
- **Puerta no golden:** `flutter test --exclude-tags golden --reporter json` terminó con
  salida 0, `done.success=true`, **88 suites**, `testStart=testDone=1192`, **138 ocultos**,
  **1054 pruebas reales/visibles exitosas**, 1192 resultados `success`, **0 errores, 0
  fallos y 0 skips**. Evidencias: `full-test.json` y `full-test-summary.txt`; SHA-256 JSON
  `31de94a5ad41f5c4b9840244e88e5925db4942865dc09db542bcac159319f735`.
- **Análisis y formato:** `flutter analyze` terminó con **0 incidencias**, salida 0;
  `dart format --output=none --set-exit-if-changed test/t006_sql_contract_test.dart`
  terminó con **0 cambios**, salida 0; `git diff --check` quedó limpio.
- **CA-OPS-03, diff quirúrgico:** el diff entre el SQL previo y el corregido se limita al
  guarda inicial. Se conservan firma, `SECURITY DEFINER`, `search_path`, todo el DML legacy,
  orden, colisión de preferencias, RLS, Storage y grants. Hash previo
  `af68fbe8ce7fc815ce88b9caf56c8ed44653d34b9e8fd313315a6c733b22d07e`; hash corregido
  **`db26f6187a1e92ac9ff369a594901762bcda5318f22fef86239985dc072c1b5f`**. Diff:
  `migration-guard.diff`; diff de implementación: `implementation.diff`.
- **Inventario:** hay exactamente **15 migraciones**, sin una número 16. Las **14/14
  previas están sin cambios**, con estos hashes iniciales = finales:

  | Migración previa, sin cambios | SHA-256 |
  |---|---|
  | `20260929194019_0001_esquema.sql` | `c8e3e9a56869061b5b82dd9652c16a11bd67d87f15f49a15c6b88731e8f08e92` |
  | `20260929194042_0002_rls_y_funciones.sql` | `b72494e50b1af51d1e8bdcd5663be6280f2b8831d8993bf59f2f3a75c3947f99` |
  | `20261006161609_0003_exercise_media_bucket.sql` | `c8a6a37a6f2b39408328e055ac324458a6d067fa3683f3d2739c99090809b9f5` |
  | `20261020225452_routines.sql` | `99521d6b68c042f4140e541fb3ea44595afba06f0cf0748ab1cfe3b9184375f2` |
  | `20261020225453_goals.sql` | `932733c1e5560f48c5536f08a9a3bb319ab8d7aee352e2f4a5bc63b1eaa1f585` |
  | `20261020225454_routine_sets.sql` | `84304ca0f9c3545829f9b1729f9584d5f17e59edf66589036f78a1f6af437471` |
  | `20261020225455_body_metrics.sql` | `a56be3ceb955bd7daee3fb69028794c4197a013b8402e57433e42a7763030baa` |
  | `20261020225456_workout_set_routine_link.sql` | `4518b931819cf599579979ac33906d50e31edf2a6134004d631e9efa59423e94` |
  | `20261020225457_routine_metadata.sql` | `92160a7ea962496e5208c7d6198d6237e32c25f6260aa17654563354ed8aa6c3` |
  | `20261020225458_body_composition.sql` | `0ad6cbe6903aec61b18925f7bf14482ad45f61606daf9efe33a0fe33c7846445` |
  | `20261020225459_progress_photos.sql` | `7242e34555cd635789d299f640e9489e4ae69138c257bcc8cfb385650a35cd10` |
  | `20261020225460_workouts_name.sql` | `6be3149cc66e2541eb3cfeb4a265ff0d08b7e7ad3b51b8b415238e88d4e80ea3` |
  | `20261020225461_community_templates.sql` | `788f2f07a5cbfb345e8ca0a8323e0914c3e9c13e699fc9172f946e9e48448604` |
  | `20261026000000_profile_photos_bucket.sql` | `48267aa1ccfa590edca3196171f5f7619b4848417b4b07775bcb83d1170c9bbe` |

  La comparación automatizada está en `hash-verification.txt` y el manifiesto completo en
  `final-migration-hashes.txt`.
- **Archivos modificados:** solamente la migración 022 existente,
  `test/t006_sql_contract_test.dart`, `memory.md` y este `tasks.md`. Sin cliente,
  `auth_service`, RLS, Storage, tablas, drift, dependencias, PNG ni migraciones previas.
  Sin `build_runner`, `supabase`, `psql`, hosted, commits, push ni otras operaciones Git de
  escritura; las inspecciones Git fueron de solo lectura.
- **Estado de CA:** la protección y los límites de CA-OPS-01/02 quedan implementados y
  verificados estáticamente, no ejecutados contra PostgreSQL hosted. CA-OPS-03/04 tienen
  evidencia local completa y aguardan revisión. **CA-OPS-05 permanece pendiente**, al igual
  que la matriz anti-claim, adopción claim→push, RLS/Storage y sintaxis PostgreSQL ejecutada.
  No se marca la migración como aplicada ni se declara producción.

### Resolución de la incidencia Git — D-176

- El usuario declaró **«yo hice un commit»**, confirmando que
  `ed0bede03e40144e1665bf67d9df163213cf286f` fue creado por el usuario. El commit y
  el push existente referido por el revisor se conservan sin reescritura, revert ni
  modificación; HEAD no se toca y no se ejecutan operaciones Git desde este registro.
- No se atribuye autoría material de cambios concretos ni se afirma que el guard local
  esté incluido en ese commit; el fix puede seguir sin commit. No se autorizan nuevos
  commits/push. La incidencia Git queda resuelta, sin convertirla en aprobación hosted.

### Puerta y entrega al revisor

1. Ejecutar primero las regresiones estáticas contra el SQL vigente y conservar el
   rojo; aplicar solo el guarda y repetir verde.
2. Ejecutar pruebas dirigidas y luego la puerta completa no golden + analyze.
3. Recalcular SHA-256 de la SQL y demostrar que las otras 14 migraciones no cambian.
4. Entregar diff completo, resultados y el límite D-174 al revisor independiente.
5. Tras aprobación estática, `tarea_actual` pasa a la operación hosted separada;
   **no ejecutar la migración desde esta tarea ni marcarla aplicada**.

## T-OPS-022-03 — Respaldo lógico y transacción única 014→022

- **Estado:** **APLICADA Y VERIFICADA (2026-12-02).** Transacción única con COMMIT exitosa.
  `verify` PASS 15/15. `CA-OPS-05` **PENDIENTE** (sin Auth Admin para usuarios sintéticos con limpieza garantizada).
- **Destino:** `puhxlxraqwwmvawnfscn`. **Migraciones aplicadas:** 014 y 022 en transacción atómica.
  15 migraciones totales en `supabase_migrations.schema_migrations` (13 previas + 2 nuevas).
- **Dependencias:** D-173…D-177, D-181; copia lógica completa/legible antes de cualquier
  escritura; runner temporal auto comprobado; preflight idéntico al contexto autorizado.
- **Archivos exactos, sin editar:**
  - 014: `supabase/migrations/20261026000000_profile_photos_bucket.sql`, SHA-256
    `48267aa1ccfa590edca3196171f5f7619b4848417b4b07775bcb83d1170c9bbe`.
  - 022: `supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql`, SHA-256
    `c7ac9cf78a8d013e2c4ad9a22d510287932263df9e32444fcebf7ac61cfc7a7b` (52 sentencias, D-181).
  - **Runbook previo (histórico):** runbook D-179 (56 sentencias, hash
    `b730ced1631c56b148ae421ab3dec889c5923eb087fec8cceb1c2bafe678223c`); superado por D-181.

### Criterios de aceptación de la aplicación

- **CA-OPS-06:** **Given** 13 migraciones aplicadas y solo 014/022 pendientes,
  **When** comienza la operación, **Then** primero existe una copia lógica completa,
  cifrada y verificada por cobertura, conteos y hashes; sin ella no hay escritura.
- **CA-OPS-07:** **Given** la copia y el preflight válidos, **When** se ejecuta la
  transacción, **Then** 014 precede a 022 y ambas entradas de historial se confirman
  en el único COMMIT; cualquier fallo anterior deja esquema e historial sin cambios.

### A. Artefactos temporales y disponibilidad

El implementador crea/revisa un único `runner.py` temporal con subcomandos
`selftest`, `backup`, `preflight`, `apply` y `verify`. No se añade al repo ni se instalan
paquetes. Se usa `pg8000==1.31.7`, ya disponible en
`/tmp/opencode/hevywork-t-ops-022-02/pyclient`. Si ese path deja de ser importable,
**abortar**: no instalar ni cambiar dependencias como improvisación.

`runner.py` lee solo `DIRECT_URL` del `.env`, nunca imprime DSN, contraseñas, JWT,
claves, filas o parámetros sensibles. Usa pooler de **sesión**, TLS `require` (o
`verify-full` con certificado), `connect_timeout=10`, `application_name` identificable
y `autocommit=false`. No usar `DATABASE_URL` de pooler transacción, PAT ni MCP.

`selftest` se ejecuta sin red y debe demostrar: hashes exactos de ambos archivos;
ninguna directiva `pg-delta: transaction=false`; ausencia de operaciones no
transaccionales; despiece sin comillas/comentarios/dollar quotes abiertos; cada
statement ejecutable una sola vez y en orden; conversión de `statements` a `text[]`;
rollback simulado ante fallo en 014, 022 y ambos INSERT; y logs sin secretos.

### B. Respaldo previo obligatorio

1. Crear `OPS_DIR=/tmp/opencode/hevywork-t-ops-022-03/<UTC>` con `umask 077` y
   subcarpetas `catalog/`, `data/`, `evidence/` y `secure/` a 0700. Archivos a 0600.
2. En una conexión independiente, abrir `BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY`.
   Descubrir todos los esquemas/tablas no internos accesibles, incluidos `public`,
   `auth`, `storage`, `extensions` y `supabase_migrations`; cualquier omisión o error de
   permiso invalida la cobertura declarada y aborta.
3. Exportar, sin imprimir contenido:
   - `catalog/schema-before.sql` y catálogos JSON: tipos/columnas/defaults,
     constraints/índices, funciones con `pg_get_functiondef`, triggers, vistas,
     policies/RLS, grants/ACL, secuencias, extensiones y metadata de roles sin
     contraseñas. Debe cubrir también el claim anterior y todos los objetos que
     014/022 crean o reemplazan.
   - `catalog/schema_migrations.before.json`, buckets/policies/grants previos y
     conteos de objetos.
   - `data/<schema>.<table>.jsonl.gz`: todas las filas de todas las tablas
     descubiertas, incluida metadata Storage e historial. No se exportan binarios
     de Storage; estas SQL no borran objetos. Cualquier necesidad de restaurar bytes
     exige otra exportación y detiene la operación.
4. Cifrar datos/catálogos sensibles con AES-GCM (`cryptography` ya disponible),
   nonces únicos y clave aleatoria en `secure/backup.key` a 0600, separada de los
   archivos cifrados y fuera de logs/manifests. No conservar credenciales en el runner.
5. Generar conteos por tabla y `SHA256SUMS`. Releer/descomprimir/descifrar **todo**,
   repetir hashes y conteos, contrastarlos con `SELECT count(*)` en el mismo snapshot,
   verificar cobertura del inventario y del DDL de compensación, y cerrar con `ROLLBACK`.
   Si falta una tabla/objeto, hay truncado, hash distinto o DDL insuficiente, la copia
   no es válida y no se aplica.
6. Guardar límites: es una copia lógica de contingencia, no `pg_dump` físico ni ensayo
   real de restauración. Sin Postgres desechable no se afirma restore rehearsal.
   Conservar hasta aceptación; crypto-shredding de clave y borrado posterior, máximo
   24 h en éxito o 7 días en incidencia, salvo nueva decisión del usuario.

### C. Preflight y transacción única

Antes de `apply`, `preflight` vuelve a comprobar en solo lectura: destino, PostgreSQL,
13 versiones aplicadas, solo 014/022 ausentes, ausencia parcial de sus objetos,
`archive_mode`/WAL, y estas columnas del historial:

```sql
select column_name, data_type, udt_name, is_nullable
from information_schema.columns
where table_schema = 'supabase_migrations'
  and table_name = 'schema_migrations'
order by ordinal_position;
```

Se espera `version text` (PK), `name text` y `statements text[]` si existe en el
esquema remoto. Inspeccionar también PK y nullabilidad de las filas existentes sin
imprimir statements. Cualquier columna NOT NULL desconocida, divergencia de nombres,
historial extra o esquema inesperado aborta.

`apply` ejecuta, en una única conexión de sesión:

1. `BEGIN`; `SET LOCAL lock_timeout = '10s'`,
   `SET LOCAL statement_timeout = '120s'` y
   `SET LOCAL idle_in_transaction_session_timeout = '60s'`.
2. `LOCK TABLE supabase_migrations.schema_migrations IN SHARE ROW EXCLUSIVE MODE`
   para impedir otro escritor de historial durante la operación. Repetir la
   comprobación de 13 versiones y solo 014/022 pendientes dentro de la transacción.
3. Ejecutar **014 completa**, una sentencia por vez y en orden.
4. Ejecutar **022 completa**, una sentencia por vez y en orden.
5. Insertar en orden, sin UPSERT ni `ON CONFLICT` que encubra duplicados:

```sql
insert into supabase_migrations.schema_migrations(version, name, statements)
values (%s, %s, ARRAY[/* un parámetro por statement */]::text[]);
```

   Registros: (`20261026000000`, `profile_photos_bucket`, statements014) y
   (`20261123000000`, `spec022_custom_exercises_rest_sync`, statements022). El array se
   construye dinámicamente con placeholders `%s` y parámetros, nunca concatenando SQL.
   Usa exactamente el despiece validado por `selftest`, sin statements vacíos. Si el
   esquema remoto no tiene `statements`, insertar solo `(version,name)` tras haberlo
   comprobado; no inventar columnas. Todo conflicto aborta.
6. Dentro de la transacción, exigir 15 versiones, nombres correctos, statements
   idénticos a los archivos, `profiles.avatar_url`, ambos buckets y el nuevo guarda
   `auth.users`. Después, y solo entonces, `COMMIT` una única vez.
7. Ante cualquier error: `ROLLBACK`, cierre y comprobación externa de ausencia de
   014/022 y de objetos nuevos. Si se pierde conexión durante COMMIT, resultado
   **desconocido**: no reintentar; reconectar en solo lectura y decidir por historial
   y catálogos. Nunca dejar historial falso ni hacer una segunda aplicación ciega.

Ambas SQL son transaccionales: no contienen `CREATE/DROP INDEX CONCURRENTLY`,
`CREATE EXTENSION`, `ALTER SYSTEM`, `VACUUM`, `REINDEX`, `LISTEN/NOTIFY`, `COPY` ni
la directiva de no transacción. El reparto en sentencias no cambia el orden 014→022.
No usar MCP `apply_migration`, porque dos llamadas no ofrecen esta atomicidad ni
permiten fijar de forma controlada la versión/historial de los archivos existentes.

### D. Comandos/operaciones previstos

Los artefactos se crean y revisan antes de abrir red. En una misma shell, sin `source
.env` y sin imprimir secretos:

```bash
set -euo pipefail
umask 077
export PYTHONPATH=/tmp/opencode/hevywork-t-ops-022-02/pyclient
export OPS_DIR=/tmp/opencode/hevywork-t-ops-022-03/$(date -u +%Y%m%dT%H%M%SZ)
install -d -m 700 "$OPS_DIR"/{catalog,data,evidence,secure}
RUNNER=/tmp/opencode/hevywork-t-ops-022-03/runner.py

python3 "$RUNNER" selftest --ops-dir "$OPS_DIR" \
  --migration supabase/migrations/20261026000000_profile_photos_bucket.sql \
  --migration supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql
python3 "$RUNNER" backup --ops-dir "$OPS_DIR" --env-file .env --dsn-name DIRECT_URL
python3 "$RUNNER" preflight --ops-dir "$OPS_DIR" --env-file .env --dsn-name DIRECT_URL
# Punto de control humano: revisar evidencia y confirmar destino/orden otra vez.
python3 "$RUNNER" apply --ops-dir "$OPS_DIR" --env-file .env --dsn-name DIRECT_URL \
  --migration supabase/migrations/20261026000000_profile_photos_bucket.sql \
  --migration supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql
python3 "$RUNNER" verify --ops-dir "$OPS_DIR" --env-file .env --dsn-name DIRECT_URL
```

Los logs van a `evidence/`, saneados y a 0600. Un código de salida distinto de cero
detiene la secuencia; `apply` nunca se repite sin inspección de estado.

## T-OPS-022-04 — Verificación posterior, aislamiento y evidencia

- **Estado:** **VERIFICACIÓN ESTRUCTURAL COMPLETADA (2026-12-02).** `verify` PASS 15/15.
  `CA-OPS-05` **PENDIENTE** (sin Auth Admin para usuarios sintéticos con limpieza garantizada).
  No se declara production readiness ni validación RLS/Storage con dos usuarios.

### Criterios de aceptación de verificación

- **CA-OPS-08:** **CUMPLIDO (2026-12-02).** Historial: 15 filas exactas; 014/022 con versiones/nombres/statements correctos. `profiles.avatar_url` existe. Bucket `profile-photos`: público, límites MIME, 4 policies. Bucket `custom-exercise-images`: privado, límites MIME, 4 policies. Tablas `custom_exercises`/`exercise_preferences`: columnas, checks, triggers, índices, RLS, 4 policies cada una, grants mínimos. `workout_exercises`: timers + checks. `spec022_muscle_array_valid`: IMMUTABLE STRICT, anon no execute. `claim_local_data`: SECURITY DEFINER, guards, 12 update + 2 delete, grants solo authenticated. Seguridad cruzada: 014 intacta, anon sin escritura en tablas 022, lectura pública profile-photos.
- **CA-OPS-09:** **PENDIENTE (CA-OPS-05).** Sin Auth Admin disponible para crear/limpiar usuarios sintéticos de forma segura. No se crearon usuarios ni datos. Limitación explícita: no se declara production readiness ni validación RLS/Storage con dos usuarios.

### Verificación post-commit obligatoria

1. **Historial:** exactamente 15 filas; 014/022 con versiones/nombres anteriores;
   statements iguales al despiece de cada archivo; ninguna versión extra ni duplicada.
2. **014 intacta:** `profiles.avatar_url text` nullable; bucket `profile-photos`
   `public=true`, límite `5242880`, MIME JPEG/PNG/WebP; las cuatro policies
   `Public read access`, `Authenticated users can upload their own avatar`,
   `Authenticated users can update their own avatar` y
   `Authenticated users can delete their own avatar`, con sus expresiones originales.
3. **022 completa:** columnas/tipos/defaults de `custom_exercises` y
   `exercise_preferences`; timers y checks de `workout_exercises`; PK/FK/UNIQUE/CHECK;
   índices; triggers `set_updated_at`; validador muscular `IMMUTABLE STRICT`;
   RLS y cuatro policies por tabla; grants mínimos; bucket `custom-exercise-images`
   privado, `2097152`, MIME correctos y cuatro policies por carpeta Auth.
4. **Claim:** `pg_get_functiondef` conserva `SECURITY DEFINER`, search path y los 12
   `update` + 2 `delete`, y contiene NULL `22023`, propio UID no-op, consulta
   `auth.users` y rechazo `42501` antes del primer DML; grants solo a authenticated.
5. **Seguridad cruzada 014+022 (modelo D-181):** 022 no borra ni altera las policies/bucket 014.
   RLS es el control efectivo; `anon` conserva sus grants de tabla. Verificar:
   - Lectura pública 014/GIFs por URL pública funcionando.
   - Ausencia de políticas `TO anon`/`TO public` de escritura en 022 (bucket `custom-exercise-images` privado sin lectura anónima).
   - Grants de tabla conservados; un grant no equivale a acceso efectivo: RLS filtra filas.
   - Si RLS no está habilitado, la estrategia no es válida y se aborta.
   (§13 histórico se conserva intacto como registro de la versión anterior con revocación global).
6. **Sin regresión:** 001–013 no cambian; no se ejecutó `db reset`, `db push`,
   `migration repair` general ni otra migración. Guardar resultados de catálogos,
   counts y hashes en `evidence/post/`, sin volcar filas.

### Prueba sintética condicionada

Solo si existe Auth Admin seguro (por ejemplo, clave secreta ya disponible, sin PAT)
y es posible crear/eliminar dos usuarios sintéticos sin correos reales ni tocar datos
de usuarios: crear A/B, ejecutar B→A y A→B con cero reasignaciones, propio UID no-op,
NULL/anon rechazados, adopción L local→RPC no-op→push, CRUD/RLS cruzado y Storage
propio/ajeno, incluido upsert y lectura pública 014. Limpiar primero objetos/filas de
prueba y después A/B, comprobando cero residuos. Nunca usar service role para medir RLS.

Si no se puede garantizar creación/limpieza o Auth Admin, **no improvisar usuarios ni
sembrar datos**: registrar CA-OPS-05/aislamiento como pendiente y no declarar
production readiness. T-OPS-022-03 puede constar como aplicada solo tras verificación
estructural, pero T-OPS-022-04 no se cierra completa sin la evidencia requerida o una
aceptación explícita del usuario de esa limitación.

### Rollback/compensación y retención

- Un fallo antes de COMMIT revierte esquema, policies, grants e historial 014+022.
  No hay commit parcial posible en este diseño; comprobarlo antes de cualquier retry.
- Un fallo post-commit no se arregla reaplicando. Congelar escrituras, conservar
  evidencia e historial coherente y preparar compensación desde `schema-before.sql`
  y el backup. No borrar versiones mientras sus efectos existan.
- La restauración/compensación es una operación separada y requiere autorización.
  No restaurar toda la base ni borrar tablas/columnas con datos como primera acción.
- Tras aceptación, destruir la clave para crypto-shredding y eliminar copias/temporales;
  registrar fecha, hash de evidencia no sensible y retención aplicada.

## 7. Matriz SCR → tarea

| SCR | Tareas |
|---|---|
| SCR-03 | T-003, T-006 |
| SCR-05 | T-001, T-006, T-OPS-022-01, T-OPS-022-03/04 (validación hosted) |
| SCR-06 | T-002, T-003, T-004, T-005, T-006 |
| SCR-07 | T-004, T-005, T-006 |
| SCR-08 | T-004, T-006 |
| SCR-09 | T-005, T-006 |

## 8. Matriz FR → tarea

| FR | Tareas |
|---|---|
| FR-01, FR-02, FR-15 | T-002 |
| FR-03, FR-04, FR-11 | T-003; T-006 para propagación |
| FR-05, FR-06, FR-13, FR-14 | T-004 |
| FR-07, FR-12, FR-16 | T-006; T-OPS-022-01 para propiedad del claim; T-OPS-022-03/04 para despliegue/validación |
| FR-08, FR-09 | T-005; T-006 para propagación |
| FR-10 | T-001 |
| FR-17 | T-004, T-005 |

## 9. Verificación NFR

| NFR | Verificación asociada |
|---|---|
| NFR-01 | T-001/CA-01…03, T-003/CA-09…12, T-004/CA-13, T-005/CA-17…19 sin red/cola, T-006/CA-20…22 |
| NFR-02 | T-004/CA-16 y T-005/T-006 sin dependencias; revisión final de diff/lock |
| NFR-03 | T-001/CA-04, T-003/migración v19, T-004/CA-16, T-006/CA-23, T-OPS-022-01/CA-OPS-03…05, T-OPS-022-03/04/CA-OPS-06…09; T-005 sin migración |
| NFR-04 | T-002/CA-06/08, T-003/CA-12, T-004/CA-13…15, T-005/CA-17…19, T-006/CA-23 |
| NFR-05 | Puerta obligatoria al cierre de cada tarea, incluida T-OPS-022-01/CA-OPS-04; hashes/diff de PNG |
| NFR-06 | Revisión inicial/final de cada tarea; 021 y trabajo ajeno intactos; sin commits/push nuevos sin permiso ni reescritura. D-119 exceptúa solo `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd` en T-001; D-135 solo `9c2ec8a2c6f019177996658009d85a7260e098eb` en T-004; D-139 solo conservar el commit/push existente `ccdaf2637c188ed0be677136c24c8f38bebd1f76` en T-005, hijo del anterior y no cubierto por D-135; D-176 solo conserva `ed0bede03e40144e1665bf67d9df163213cf286f`, confirmado por el usuario, sin afirmar su contenido |
| NFR-07 | T-003/CA-10…12 y T-006/CA-20…22 con reloj/latencia controlados |
| NFR-08 | T-001/CA-01…03 y T-006/CA-21…22 con dos réplicas/cola pendiente; T-OPS-022-01/CA-OPS-01…02/05 y T-OPS-022-04/CA-OPS-09 para aislamiento del claim |

## 10. Validación documental del cierre local/seams histórico

- US-01…US-05, FR-01…FR-17, NFR-01…NFR-08, CA-01…CA-23 y T-001…T-006 son únicos
  y secuenciales dentro de la 022.
- Cada SCR-03/05/06/07/08/09 del DESIGN tiene tarea; cada FR y NFR tiene
  verificación asociada.
- Todos los criterios usan Given/When/Then; no quedan condicionados a Q-006.
- T-001…T-006 implementaron sus contratos y quedaron **APROBADAS** por revisión.
  La revisión final de T-006 iter5 confirmó validador T004 real en sink/refresh,
  async anti-solape, D-169/D-170 y **1050=1188−138**. La spec queda cerrada en
  alcance local/seams; no se aplicó SQL hosted ni se afirma production readiness.
- Q-006 está cerrada por D-117, Q-007 por D-119, Q-008 por D-135 y Q-009 por D-139.
  D-135 se limita al padre `9c2ec8a2c6f019177996658009d85a7260e098eb`; D-139 se limita
  a su hijo directo `ccdaf2637c188ed0be677136c24c8f38bebd1f76` y su push existente.
  Ninguna decisión atribuye autoría, autoriza otros commits/push o reescritura, ni permite
  commitear las correcciones/documentación posteriores sin permiso.
- **T-001…T-006 APROBADAS** por revisión; `tarea_actual: ninguna/spec022 cerrada`.
  La revisión final de T-006 iter5 no encontró hallazgos y confirmó **1050=1188−138**.
  Tests/analyze declarados, no reejecutados por el revisor y `/tmp` inaccesible;
  HEAD/origin `ccdaf263…` sin cambios. Se conservan iteraciones y D-140…D-172, sin
  nuevas decisiones/preguntas.
- **Spec 022 CERRADA en alcance local/seams**, sin autoaprobación ni production
  readiness. Pendientes fuera del alcance: despliegue/validación hosted SQL/RLS/
  Storage antes de producción (D-144), chart textScaler diferido y MapLibre
  investigación independiente. Este registro no ejecutó producción, suite, analyze,
  build_runner, Git ni hosted.

## 11. Validación documental previa de T-OPS-022-01

- `T-OPS-022-01`, CA-OPS-01…05 y D-173…D-176 son identificadores únicos; la tarea
  queda trazada a US-05, FR-07/FR-16, CA-23 y NFR-03/05/06/08.
- La regla tiene criterios Given/When/Then, pruebas negativas de abuso y una prueba
  positiva limitada por las FK reales. No se presenta una simulación estática como
  evidencia hosted ni una fuente Auth anónima como identidad local sin Auth.
- El artefacto sigue siendo una única migración 022 no aplicada y la número 15;
  no se creó otra migración ni se modificaron las 14 anteriores.
- **Estado previo:** `T-OPS-022-01`, **IMPLEMENTADA — INCIDENCIA GIT RESUELTA POR
  D-176**. La autorización T-OPS-022-03/04 declara la 022 aprobada localmente y pasa a
  primer plano la operación; producción y aplicación no se marcaron aquí.
- La implementación modificó exclusivamente el guarda de la migración 022, añadió cuatro
  regresiones a `t006_sql_contract_test.dart` y actualizó `memory.md` y este archivo. El
  rojo válido fue 17 verdes/3 rojas; el verde final fue 20/20, las dirigidas 80/80 y la
  puerta completa 1054 pruebas visibles sin fallos, con analyze y formato limpios.
- El hash corregido es
  `db26f6187a1e92ac9ff369a594901762bcda5318f22fef86239985dc072c1b5f`; las 14 previas
  conservan sus hashes. No se ejecutó hosted, `build_runner`, `supabase`, `psql`, commit,
  push ni otra operación Git de escritura. CA-OPS-05 y la revisión siguen pendientes.

## 12. Validación documental de T-OPS-022-03/04

- D-177 es única y conserva D-173…D-176. La autorización es explícita para 014→022,
  copia previa y una sola transacción, no para otras migraciones, commits/push o cambios
  de código/tests/SQL.
- El runbook separa respaldo/apply de verificación, usa una sola conexión de sesión y
  registra historial y esquema en la misma transacción. Incluye aborto por divergencia,
  rollback total, resultado desconocido tras pérdida de conexión y compensación separada.
- La copia exige cobertura e integridad, pero no se afirma restore rehearsal. La prueba
  de dos usuarios queda condicionada a Auth Admin y limpieza seguros; sin ella,
  CA-OPS-05 permanece abierto y no se declara production readiness.
- **Estado vigente:** `tarea_actual: T-OPS-022-03`, autorizada/pendiente; T-OPS-022-04
  posterior. Ninguna migración está marcada aplicada. Esta planificación solo actualizó
  `memory.md` y este archivo; no ejecutó Git, tests, Supabase ni escrituras remotas.

## 13. Ejecución real de la fase B — `ABORTO` sin COMMIT (2026-12-02)

> Este registro sustituye el «Estado vigente» de §12, que queda como planificación
> histórica. Refleja **lo realmente ejecutado y verificado**, no una intención.

- **Resultado: `ABORTO`.** `apply` se ejecutó **exactamente una vez**. No hubo
  `COMMIT`; hubo **ROLLBACK total** de esquema, policies, grants e historial. No se
  ejecutó `verify` (solo procede tras COMMIT) y no existe `evidence/post/`.
- **Transacción única:** `BEGIN`; `SET LOCAL lock_timeout='10s'`,
  `statement_timeout='120s'`, `idle_in_transaction_session_timeout='60s'`;
  `LOCK TABLE supabase_migrations.schema_migrations IN SHARE ROW EXCLUSIVE MODE`;
  recheck en transacción de 13 aplicadas y solo 014/022 ausentes; 014 completa
  (6 sentencias) antes que 022 completa (54 sentencias); dos inserciones en orden
  `(version, name, statements)` con `ARRAY[...]::text[]` por parámetro, sin UPSERT ni
  `ON CONFLICT`; 29 comprobaciones previas al COMMIT. **28/29 pasaron**.
- **Bloqueo exacto:** `anon_sin_escritura_ni_lectura_directa = False`. Causa en
  catálogo: `storage.objects` pertenece a `supabase_storage_admin` y los grants de
  `anon` (`anon=arwd/supabase_storage_admin`) tienen ese grantor; el
  `REVOKE ALL ON TABLE storage.objects FROM anon` de la 022, ejecutado como
  `postgres`, no los elimina, de modo que `anon` conserva acceso directo a
  `storage.objects`, incumpliendo T-OPS-022-04 §5. La comprobación previa impidió el
  COMMIT. No se relajó la comprobación ni se reintentó `apply`.
- **Estado externo verificado en solo lectura tras el ROLLBACK:** 13 filas de
  historial, 0 registros 014/022, 0 objetos parciales (`profiles.avatar_url`,
  buckets `profile-photos`/`custom-exercise-images`, `custom_exercises`,
  `exercise_preferences`, `spec022_muscle_array_valid`), `claim_local_data` en versión
  legacy. Sin commit parcial. Marcador `apply.attempted` activo.
- **Hashes sin cambios (no se editó SQL del repo):** 014
  `48267aa1ccfa590edca3196171f5f7619b4848417b4b07775bcb83d1170c9bbe`, 022
  `db26f6187a1e92ac9ff369a594901762bcda5318f22fef86239985dc072c1b5f`. Las 13 SQL
  previas conservan sus hashes. Runner fase A `911dc54d…8faf50`; fase B (final,
  tras `review`) `c8d497cc…ab1a` (la fase A dejó `apply`/`verify` como guardas; la fase B completó
  el runbook según §C y T-OPS-022-04). `review` offline 20/20; mecánica pg8000 y 13
  formas de consulta validadas en solo lectura.
- **Evidencias:** `/tmp/opencode/hevywork-t-ops-022-03/20261202T171509Z/evidence/`
  (`review.out`, `apply-review.json`, `mechanics-check.out`, `query-shapes.out`,
  `pre-apply-state.out`, `grants-public.out`, `apply.out`, `apply.json`,
  `phase-b-VERDICT.txt`, `aborto-diagnostico.out`, `aborto-grantor.out`,
  `phase-b-final-state.out`). Escaneo de 28 archivos: sin secretos.
- **Backup/clave:** conservados (59 payloads AES-256-GCM, `SHA256SUMS`,
  `secure/backup.key` 0600). **Sin crypto-shredding** hasta revisión.
- **Pendientes:** `CA-OPS-05` **PENDIENTE** (sin Auth Admin ni limpieza segura de dos
  usuarios sintéticos; la única vía es la conexión `postgres`/service role, que la
  spec prohíbe para medir RLS; no se crearon usuarios ni datos). **No se declara
  production readiness**, ni validación RLS/Storage con dos usuarios, ni restore
  rehearsal. T-OPS-022-03/04 no se marcan aplicadas ni completas. `Q-010` abierta en
  `memory.md`: requiere decisión explícita para corregir la 022 o ajustar la
  verificación y reautorizar un único `apply` nuevo tras inspección de estado.
- **Alcance del registro:** solo `memory.md` y este archivo. Sin Git de escritura,
  commits/push, golden tests, dependencias nuevas ni cambios en código/tests/SQL
  del repo. D-178 y Q-010 en `memory.md`; conserva D-173…D-177.

## 14. Replanificación D-179 — corrección mínima de la 022 (SUPERADA por D-181)

- **Estado:** `T-OPS-022-03` **IMPLEMENTADA LOCAL, PENDIENTE DE REVISIÓN, NO
  APLICADA**; `T-OPS-022-04` **PENDIENTE** y condicionada a un `COMMIT` verificado.
  No hay migración aplicada, ni reautorización de `apply`, ni cambios en remoto. El
  `preflight` del `OPS_DIR` nuevo terminó en `ABORTO` porque `postgres` no puede
  `SET ROLE supabase_storage_admin`; no se ejecutó `apply`.
- **CA-OPS-10:** **Given** la 022 sin aplicar y el fallo de `anon` en la fase B,
  **When** se implemente D-179, **Then** el `REVOKE` de `storage.objects` se ejecuta
  bajo `SET ROLE supabase_storage_admin` con `RESET ROLE` antes del `GRANT` a
  `authenticated`, la 022 mide 56 sentencias y el check
  `anon_sin_escritura_ni_lectura_directa` sigue siendo obligatorio y sin cambios.
- **CA-OPS-11 (verificación diferida):** **Given** un `COMMIT` exitoso con D-179,
  **When** T-OPS-022-04 ejecute la verificación, **Then** `anon` no tiene privilegios
  directos sobre `storage.objects` y la lectura pública de 014 (y GIFs) sigue
  respondiendo por URL pública; si no, se registra incidencia y no se declara
  production readiness.
- **D-179 — parche implementado (solo este bloque, sin comentarios nuevos):**

```sql
SET ROLE supabase_storage_admin;
REVOKE ALL ON TABLE storage.objects FROM anon;
RESET ROLE;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON TABLE storage.objects TO authenticated;
```

- **Archivos:** `supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql`
  (solo el bloque), `test/t006_sql_contract_test.dart` (nueva regresión),
  `/tmp/opencode/hevywork-t-ops-022-03/runner.py` y `verify_query_shapes.py`
  (temporales, fuera del repo). Sin migración nueva.
- **Cifras y hashes reales:** 014 = 6 sentencias, SHA-256
  `48267aa1ccfa590edca3196171f5f7619b4848417b4b07775bcb83d1170c9bbe` sin cambios;
  022 = 56 sentencias, SHA-256
  `b730ced1631c56b148ae421ab3dec889c5923eb087fec8cceb1c2bafe678223c`. El objetivo
  `3160da4c…` correspondía al parche con comentarios; no se añadieron porque AGENTS
  los prohíbe y el hash se recalculó.
- **Runner (temporal):** `EXPECTED_STATEMENT_COUNTS = {'014': 6, '022': 56}`; hash
  022 nuevo; 7 checks de review (orden `SET ROLE`→`REVOKE`→`RESET ROLE`→`GRANT`,
  sin `SET LOCAL ROLE`, revoke único, conteos exactos); 4 checks de preflight
  (owner `supabase_storage_admin`, `pg_has_role(current_user, ..., 'SET')`, conteos
  6/56); una forma de consulta nueva en `verify_query_shapes.py` (13→14). `apply`
  no se toca ni se ejecuta; el check previo al COMMIT no se relaja.
- **Comandos (solo lectura de BD):** `OPS_DIR` nuevo
  `/tmp/opencode/hevywork-t-ops-022-03/<UTC>-d179`; `selftest` → `review` →
  `backup` → `preflight`; sin `apply`/`verify`. El `backup` es snapshot
  `REPEATABLE READ READ ONLY` y escribe solo en `/tmp`.
- **Implementación local (2026-12-02):** parche aplicado solo al bloque de
  `storage.objects`; regresión estática añadida en `test/t006_sql_contract_test.dart`
  (orden `SET ROLE`→`REVOKE`→`RESET ROLE`→`GRANT`, una sola ocurrencia y ausencia de
  `SET LOCAL ROLE`); runner con hash real y conteos 6/56, 7 checks nuevos de review y
  4 de preflight; `verify_query_shapes.py` con 14 formas. `OPS_DIR` nuevo
  `/tmp/opencode/hevywork-t-ops-022-03/20261202T185211Z-d179`: `selftest` PASS 19/19,
  `review` PASS 27/27, `backup` VALID 14/14 (10 esquemas, 56 tablas, 2.303 filas,
  59 payloads, AES-256-GCM), `verify_query_shapes` 14/14. `preflight` **ABORTO**
  28/29: `storage.objects` pertenece a `supabase_storage_admin`, pero
  `pg_has_role(current_user,'supabase_storage_admin','SET') = false` y `postgres`
  no es miembro; `anon` conserva SELECT/INSERT/UPDATE/DELETE directos. No se ejecutó
  `apply` ni `verify`.
- **Pruebas locales:** `flutter test test/t006_sql_contract_test.dart` 21/21;
  `flutter test --exclude-tags golden` 1055/1055; `flutter analyze` sin incidencias;
  `dart format --set-exit-if-changed` sin cambios.
- **Pendiente:** revisión independiente y decisión del coordinador sobre el bloqueo
  de `SET ROLE` (`postgres` no es miembro de `supabase_storage_admin`). No hay
  autorización para `apply`; R-022-01 se verifica tras un COMMIT futuro.

## 15. Enmienda D-181 — RLS como control efectivo en `storage.objects` (IMPLEMENTADA LOCAL, PENDIENTE DE REVISIÓN)

> Decisión del usuario (opción 1): no se aporta credencial ni membresía de
> `supabase_storage_admin`; la 022 deja de alterar grants de tabla de `storage.objects`
> y RLS queda como control efectivo. Sustituye a D-179/D-180 (§14), que no se borran.

- **Estado:** `T-OPS-022-03` **IMPLEMENTADA LOCAL, PENDIENTE DE REVISIÓN**; `T-OPS-022-04`
  **PENDIENTE**. `apply` no reautorizado. Se conservan 13 migraciones aplicadas, 0
  objetos parciales y el backup válido; no hay `COMMIT` de 014/022.
- **D-181 — parche exacto (solo este bloque, sin comentarios nuevos):** eliminar de la
  022 los cuatro statements siguientes; conservar bucket, `DROP/CREATE POLICY`,
  tablas, claim y todo lo demás.

```diff
@@
     USING (bucket_id = 'custom-exercise-images'
         AND (storage.foldername(name))[1] = (select auth.uid())::text);

-SET ROLE supabase_storage_admin;
-REVOKE ALL ON TABLE storage.objects FROM anon;
-RESET ROLE;
-GRANT SELECT, INSERT, UPDATE, DELETE
-    ON TABLE storage.objects TO authenticated;
-
 -- ------------------------------------------------------------------
 -- 5. CLAIM COMPLETO (docs/db.md §7)
```

- **Justificación:** `authenticated` ya tiene `arwd` con grantor
  `supabase_storage_admin` (`authenticated=arwd/supabase_storage_admin` en
  `aborto-grantor.out`), por lo que el `GRANT` era redundante; `anon` conserva
  `arwd/supabase_storage_admin` y el `REVOKE` desde `postgres` no era efectivo. No se
  usa `SET ROLE`, `SET LOCAL ROLE` ni credencial privilegiada. El comentario existente
  sobre el upsert se conserva tal cual.
- **Cifras y hash real:** 014 = 6 sentencias, SHA-256
  `48267aa1ccfa590edca3196171f5f7619b4848417b4b07775bcb83d1170c9bbe` sin cambios;
  022 = **52 sentencias**, SHA-256
  **`c7ac9cf78a8d013e2c4ad9a22d510287932263df9e32444fcebf7ac61cfc7a7b`** (prefijo
  `c7ac9cf7`). El hash se calculó sobre el archivo actual con el bloque eliminado; si
  el diff no coincide byte a byte, recalcular y actualizar antes del preflight.
- **CA-OPS-10:** **Given** la 022 sin aplicar y `anon` con grants de tabla conservados,
  **When** se implemente D-181, **Then** la 022 no contiene `SET ROLE`,
  `REVOKE`/`GRANT` sobre `storage.objects` ni comentarios nuevos; mide 52 sentencias;
  conserva bucket, cuatro policies, tablas, claim y `authenticated` mantiene sus
  grants base. **VERIFICADO LOCALMENTE.**
- **CA-OPS-11:** **Given** un `COMMIT` exitoso, **When** T-OPS-022-04 verifique,
  **Then** `storage.objects` tiene RLS habilitado, no existen políticas permisivas
  `anon`/`public` de INSERT/UPDATE/DELETE, no hay política anónima de lectura para
  `custom-exercise-images`, la política pública de 014 sigue presente y las URL
  públicas de `profile-photos`/GIFs responden 200; **Then** la medición efectiva como
  rol `anon` devuelve 0 filas del bucket privado aunque conserve el grant. Si algo
  falla, no se declara production readiness.
- **Runner (temporal, fuera del repo):** `/tmp/opencode/hevywork-t-ops-022-03/runner.py`
  y `verify_query_shapes.py`; `EXPECTED_STATEMENT_COUNTS = {'014': 6, '022': 52}`;
  `selftest` 19/19 PASS; `review` 26/26 PASS; `backup` VALID (simulado);
  `preflight` 29/29 PASS; `verify_query_shapes` 15/15.
- **`verify` (post-COMMIT):** además del snapshot, comprobar como rol `anon` en
  conexión de solo lectura (RLS aplica; no se usa `service_role`):
  `has_table_privilege('storage.objects','SELECT')` y
  `select count(*) ... where bucket_id='custom-exercise-images' = 0`; comprobar
  `public=true` en `profile-photos`/`exercise-media`; hacer `GET` sin auth a una
  muestra de cada bucket y exigir 200. Si un bucket no tiene objetos, registrar
  `SIN_OBJETO` y dejar CA-OPS-11 en `PARCIAL` (no verde ni rojo). Añadir los checks
  granulares desde `details.seguridad_efectiva_022` sin alterar el gate de 29.
- **Matriz de pruebas:** (1) `t006` estático: ausencia de `SET ROLE`/`REVOKE`/`GRANT`
  sobre `storage.objects`, presencia de 4 `CREATE POLICY` + bucket **21/21 PASS**; (2) `selftest`
  hash/conteo 6/52 **PASS**; (3) `review` 26/26 offline **PASS**; (4) `preflight` 29/29 en solo lectura
  **PASS**; (5) `apply` en una transacción 014→022 con 29/29 pre-COMMIT y rollback total ante fallo;
  (6) `verify` estructural + RLS efectivo + lectura pública; (7) `flutter test
  test/t006_sql_contract_test.dart` 21/21, `flutter analyze` limpio **PASS**.
- **Secuencia:** reutilizar el backup validado o crear uno nuevo en un `OPS_DIR`
  nuevo; `selftest` → `review` → `backup` → `preflight`; solo tras revisión
  independiente y autorización explícita, `apply` único 014→022; después `verify`.
  Sin `SET ROLE`, sin credenciales privilegiadas y sin cambios de Storage fuera de la
  migración. Si falla: ROLLBACK total y no reintento.
- **Riesgo aceptado R-022-02:** `anon` conserva grants de tabla; una política futura
  permisiva `TO anon/public` de escritura abriría escritura anónima. Se mitiga con los
  checks de políticas y RLS; si RLS no está habilitado, la opción 1 no es válida y se
  aborta. La lectura pública no requiere compensación porque 014/GIFs no cambian.
- **Archivos:** `supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql`
  (solo el bloque), `test/t006_sql_contract_test.dart` (regresión ya compatible),
  `/tmp/opencode/hevywork-t-ops-022-03/runner.py` y `verify_query_shapes.py`
  (temporales), `memory.md`, este archivo, `docs/db.md` §17, `spec.md` NFR-09 y
  `plan.md` §20. Sin migración nueva y sin editar código Flutter.
- **Evidencia de implementación local (2026-12-02):**
  - `flutter test test/t006_sql_contract_test.dart`: 21/21 PASS
  - `flutter analyze`: 0 incidencias
  - `dart format --set-exit-if-changed`: sin cambios
  - `git diff --check`: limpio
  - Runner: `selftest` 19/19, `review` 26/26, `preflight` 29/29, `verify_query_shapes` 15/15
