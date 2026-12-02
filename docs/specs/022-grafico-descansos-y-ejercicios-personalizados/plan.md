# Plan técnico — Spec 022

**Estado: CERRADO EN ALCANCE LOCAL/SEAMS (2026-12-01); T-001…T-006 APROBADAS.**
**`tarea_actual: ninguna/spec022 cerrada`.** La revisión independiente de T-006 iter5
devolvió **APROBADO**, sin hallazgos bloqueantes/mayores/menores, y confirmó validador
T004 real en sink/refresh, async anti-solape, D-169/D-170 y **1050=1188−138**. La spec
queda completada en el alcance local/seams ejecutado, sin autoaprobación ni production
readiness declarado. Tests/analyze declarados, no reejecutados por el revisor y `/tmp`
inaccesible; hosted/RLS/Storage sin verificar (D-144) y pendiente antes de producción.
HEAD/origin `ccdaf263…` sin cambios. Se conservan iteraciones y D-140…D-172; no hay
nuevas decisiones/preguntas. Chart diferido y MapLibre independiente quedan fuera.

## 1. Preflight y límites

- Proyecto móvil Flutter con backend Supabase: réplica local drift, cola de subida
  y Storage. No se crean carpetas `app/`, `api/` ni `web/`.
- `schemaVersion` al planificar: 18; vigente tras T-003: 19; vigente actual tras
  T-004 aprobada: **20**. T-005 no cambia esquema ni generado; destino tras la
  secuencia: 21, sin aplicar hasta T-006. `image_picker` ya está declarado; no se
  añaden dependencias ni se modifica `pubspec.lock`.
- La 021 está cerrada; no se tocan sus criterios ni sus archivos.
- Al inicio había cambios preexistentes en `docs/DESIGN.md` y `pubspec.lock`. Solo
  se actualizó la sección 022 del primero; el lock se preservó.
- No se ejecutan suites ni analyze en planificación. La puerta completa es
  obligatoria al implementar cada tarea.

## 2. Evidencia estática que debe convertirse en regresión

### Gráfico (`ExerciseInfoView`)

En `lib/ui/widgets/exercise_progress_chart.dart`:

- `_computeXPositions()` devuelve siempre cuatro posiciones para dos o más puntos.
- Desde el quinto punto, el painter cambia a otra fórmula basada en
  `i / (points.length - 1)`, lo que mezcla posiciones duplicadas o no crecientes;
  área y destacado usan `xPositions.last`, no necesariamente el último nodo real.
- El ancho se deriva de `MediaQuery`, no de las restricciones reales del padre.
  `shouldRepaint` no compara todos los valores/fechas/posiciones/tamaño relevantes.
- El eje inferior usa etiquetas fijas `1M/3M/6M/<ventana>`, no fechas de puntos.
- `progressWindowDays(all)=0` hace que la UI calcule y muestre `0x / semana`.
- `PeriodDelta.absolute` ya contiene la resta con signo y `formatChartDeltaKg` ya
  conserva negativos: CA-07 necesita cobertura, no un cambio de dominio forzado.
- El test con doce puntos no inspecciona coordenadas ni cierre del área.

T-002 debe demostrar primero el fallo con coordenadas/pintura observable y después
corregir con una única distribución cronológica por índice consumida por línea,
área, nodos y destacado. Usará constraints reales, fechas reales (máximo cuatro,
deduplicadas), conservará delta/puntos/ventanas 021 y ocultará solo la frecuencia
cero artificial de «Todo». También comprobará repaint y nodos dentro del alto útil.
Sin cambios previstos en `exercise_stats.dart`/`chart_enums.dart`, sin goldens.

### Descanso

- `ExerciseInfoView._changeRest()` solo ejecuta `setState`;
  `CatalogRepository.updateRestSeconds()` todavía escribe el legacy
  `exercises.rest_seconds`, no una preferencia por usuario.
- `LiveWorkoutView._adjustRest()` solo transforma y guarda el timer del workout;
  no actualiza el predeterminado. `watchExercises` tampoco observa preferencias.
- El workout vigente tiene un único `restEndsAt/restPausedSeconds`, sin
  `workoutExerciseId` asociado; fases/avisos dismissed también son globales.
- `RestNotifier` usa ID fijo 1 y una única bandera: no representa avisos simultáneos.
- El contrato previo considera ese countdown local y no lo encola.

T-003 sustituye el modelo operativo por timers por `workout_exercise`, conserva el
global solo como fallback legacy y aplica opción C. Migra a preferencias solo los
rests de catálogo distintos de 90 y usa preferencia/90 como valor efectivo reactivo.
T-006 activa la réplica del predeterminado/countdown aprobada por D-117. El delta
aplicado al restante es el mismo que realmente cambia el predeterminado tras su
límite 15–300 s; ambas escrituras se coordinan localmente y los avisos se clavean por
`workoutExerciseId`.

### Catálogo y personalizados

- La tabla local `exercises` es una proyección común; el asset no se reescribe.
- Las preferencias de catálogo se separan para no convertir un cambio del usuario
  en una mutación del maestro.
- Las referencias de rutinas/workouts usan `exercise_id` en texto; los custom usan
  `custom_<uuid>` y se descargan antes de hidratar referencias.
- La restauración lee el asset con `kCatalogMusclePatches`, no una fila ya editada.

Lectura vigente para T-004: el selector solo carga 50; el loader se detiene con
cualquier fila, aunque sea custom; thumb/ficha tratan toda ruta como asset; y ficha/
Live/inicio/opción C todavía aplican preferencia/90 a todo ejercicio. La v20 filtra
customs por perfil, importa según filas `catalog`, añade paginación al selector,
invalida resultados/opciones conservando consulta y usa archivo local/fallback.
El descanso custom se lee/escribe en su propia fila, incluida la opción C, mientras
catálogo conserva preferencia/90. No hay borrado custom ni SCR-09 en esta tarea.

El editor nuevo/completo usa un seam de `image_picker` (1600×1600, calidad 85),
validación de bytes/MIME/tamaño, almacenamiento en documentos y cambio de imagen
tri-estado conservar/reemplazar/quitar. Rutas nombradas aprobadas mediante
`MaterialPageRoute.settings`, configuración de permisos del plugin ya declarado y
pruebas inyectadas. Sin red, Storage, cola nueva, payloads/whitelist ni Supabase.

### Sincronización actual

Lectura acotada de `sync_engine.dart`, `sync_payload.dart`, `auth_service.dart`,
`main.dart`, `sync_engine_test.dart` y `auth_service_test.dart`:

- El motor procesa hasta 50 elementos `pending`, hace upsert/delete con `user_id`,
  borra el item solo tras éxito, aplica backoff y conserva `dead_letter`.
- Los tests existentes usan `pusher` inyectado; no prueban por sí solos Supabase
  real, RLS, Storage, claim fallido ni restauración en otra réplica.
- El claim tiene manejo propio de errores; no se afirma que sea la avería.
- No aparece una descarga general de tablas de usuario en el motor consultado; se
  contrasta mediante pruebas antes de llamarla causa.

T-001 empieza por casos automatizables y, solo si son insuficientes, por una
prueba remota acotada con datos desechables. No requiere otra pregunta de producto.

## 3. Arquitectura aprobada por fases

### Fase 1 — Diagnósticos

1. **T-001:** caracterizar sync actual, obtener rojo, aplicar el fix mínimo si la
   evidencia lo identifica y volver a verde. Sin migración prevista.
2. **T-002:** regresión geométrica >4 puntos, dimensiones reales, signo y etiquetas
   aprobadas; después, corrección mínima.

Son independientes en código. El orden de entrega recomendado es T-001 → T-002,
aunque T-002 podría ejecutarse en paralelo sin tocar sync.

### Fase 2 — Datos y comportamiento local

3. **T-003:** drift v19, persistencia de descanso, timers independientes y opción C.
4. **T-004:** drift v20, alta/edición local de personalizados, imagen y catálogo.
5. **T-005:** override muscular/restauración sobre v19/v20, sin otra migración.

T-003 sigue a T-002 por la ficha compartida. T-004 sigue a T-003 por la secuencia
drift y catálogo. T-005 sigue a T-004 para cubrir catálogo y custom con el mismo
editor. Toda escritura funciona sin red.

### Fase 3 — Sincronización y visibilidad

6. **T-006:** depende de T-001 y T-005 (transitivamente de todas). Drift v21, una
   única migración Supabase, whitelist, subida/descarga, Storage, claim, resolución
   de referencias y SCR-05. No añade realtime ni dependencias.

## 4. Contratos congelados

La fuente normativa detallada es `docs/db.md`. Resumen para implementación:

| Contrato | Decisión |
|---|---|
| Preferencias de catálogo | `exercise_preferences`, una por usuario/ejercicio, con `rest_seconds` y triplete muscular nullable. Restaurar solo anula el triplete y conserva descanso. |
| Descanso efectivo | Catálogo: preferencia o 90. Custom: `exercises.rest_seconds`. `workout_sets.rest_seconds` sigue siendo planificación de serie. |
| Timers | `workout_exercises.rest_ends_at/rest_paused_seconds`, uno por tarjeta; global de `workouts` solo fallback legacy local. |
| Personalizados | Proyección local en `exercises` con `origin=custom`, `local_user_id` y `custom_<uuid>`; réplica en `custom_exercises`, nunca en el asset ni en una tabla remota maestra. |
| Músculos | Target/secundarios canónicos; `muscle_group = secondary[0]` u objetivo si lista vacía. Restauración desde asset + patches. |
| Media | Bucket privado `custom-exercise-images`, clave `<auth.uid()>/<exerciseId>`, JPEG/PNG/WebP ≤2 MiB. Ruta local nunca se sube como remota. |
| Sincronización | `user_id` real tras claim, FIFO, pull sin sobrescribir mutaciones locales pendientes, servidor `updated_at` para conflicto final. |
| Perfil | Derivado de claim, motor, cola, media y descarga; `Actualizado` solo tras ciclo completo. Reintento reactiva dead-letter sin borrar nada. |

### Migraciones por tarea

- **T-003:** drift 18→19; `exercise_preferences` completa + timer por workout
  exercise. Sin SQL remoto ni encolado de campos todavía inexistentes.
- **T-004:** drift 19→20; origen/propietario/media/update de `exercises`. Sin SQL
  remoto.
- **T-005:** sin versión nueva; usa las columnas de v19/v20.
- **T-006:** drift 20→21 para estado sync + una sola migración
  `20261123000000_spec022_custom_exercises_rest_sync.sql` con tablas, checks,
  índices, triggers, RLS, Storage y claim completo.
- **T-001/T-002:** sin migración prevista. Si T-001 demuestra que necesita SQL, se
  devuelve al planner antes de aplicarla; no se consume la migración de T-006.

En implementación, cada cambio drift usa
`dart run build_runner build --delete-conflicting-outputs`; no se edita a mano el
generado. En planificación no se ejecuta.

## 5. Reglas de sincronización y offline

1. Escritura local primero; sin sesión/red no se consumen intentos y UI nunca
   espera red.
2. Un custom se encola antes de nuevas referencias. La descarga resuelve custom y
   preferencias antes que rutinas/workouts; no se rompe el FIFO de subida vigente.
3. Una réplica remota no pisa una entidad con mutación local pendiente/dead-letter.
   Tras confirmar la subida, manda la versión del servidor.
4. Metadata y bytes pueden converger en momentos distintos: si falta el objeto se
   muestra `ThumbFallback`; el perfil sigue pendiente/atención hasta completarlo.
5. Reemplazo usa upsert en la misma clave. Quitar imagen propaga metadata nula y
   conserva `pending_delete` hasta borrar el objeto remoto.
6. `claim_local_data` conserva todas las tablas anteriores y añade las nuevas;
   `auth_user_id` local solo cambia tras claim completo.
7. No hay canal realtime: arranque/login, escrituras, reanudación y ciclo de 30 s.
   La opción C sí es inmediata en la tarjeta local.

## 6. Estrategia de pruebas

- **Rojo→verde:** cada bugfix comienza con una prueba que falle por la firma
  observada y conserva evidencia del rojo.
- **Gráfico:** coordenadas de 2, 4, 5, 6 y 12 puntos; último nodo/área; ancho del
  padre a 320/375 dp; fechas reales sin duplicados; delta negativo; frecuencia.
- **Sync:** éxito, fallo de red, claim, backoff/dead-letter, descarga, payload/RLS
  según el rojo. Un fake verde no se presenta como prueba de Supabase real.
- **Descanso:** reapertura, countdown corriendo/en pausa, ajuste inmediato, varios
  timers, fallback legacy y dos dispositivos en T-006.
- **Personalizados:** galería/cámara mediante seams, permiso denegado, archivo
  inválido, offline, búsqueda/páginas de 50, reemplazo/borrado de imagen y segunda
  réplica.
- **Músculos:** catálogo/custom, aliases, sin secundarios, duplicados, restauración
  parcial y conservación del historial.
- **Seguridad:** dos usuarios para RLS y Storage; sin rutas locales remotas.
- **Puerta final por tarea:** `flutter test --exclude-tags golden` completa y
  `flutter analyze`, sin modificar PNG ni añadir skips para obtener verde.

## 7. Riesgos y mitigación

| Riesgo | Mitigación |
|---|---|
| Atribuir sync a claim/RLS/descarga sin evidencia | T-001 rojo→verde; escalado solo con evidencia. |
| Romper referencias remotas a un custom | ID estable, orden de descarga y prueba de dos réplicas. |
| Sobrescribir catálogo o perder restauración | Maestro separado de preferencias; prueba de restauración parcial. |
| Metadata sin imagen u objeto huérfano | Estado local explícito, fallback y reintento de media/delete. |
| Sobrescribir trabajo offline al descargar | Guardia de cola por entidad y servidor como ganador tras ack. |
| Migraciones incompatibles | Versiones por tarea, tests de upgrade y una sola migración T-006. |
| Tocar 021, lock, PNG o trabajo ajeno | Diff acotado y revisión inicial/final. |

## 8. Cierre y revisión final de T-005

El cierre documental del implementador posterior a D-139 está **completado**; queda
únicamente someter T-005 a **revisión final independiente**. El último revisor ya confirmó
corregidos los cuatro defectos técnicos, sin nuevos hallazgos; no se abre otra iteración
funcional. La puerta declarada es 914/914 no golden y analyze 0, con evidencias en
`/tmp/opencode/hevywork-t005-iter1/`, no reejecutadas por el revisor ni por este cierre.

Hasta el nuevo veredicto, T-005 está **IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL
INDEPENDIENTE**, no aprobada. T-006 permanece bloqueada y se deja para mañana por petición
expresa del usuario. No se reabren CA-17…CA-19 ni se adelanta sincronización de T-006. El documento independiente
`docs/research/2026-11-28-mapas-outdoor-maplibre.md` se conserva intacto y fuera de
T-005. Se mantienen prohibidos commits/push nuevos sin permiso y cualquier reescritura;
D-139 es solo la excepción documental del hash hijo existente.

## 9. Refinamiento de proceso T-001 — Q-007/D-119

El revisor considera resueltos todos los hallazgos técnicos, incluida CA-02 con
cola sembrada y conservada tras claim exitoso; su rechazo restante fue únicamente
la exigencia literal «sin commits». No recomendó reset ni reescritura.

El usuario respondió **«autorizado»** a conservar el commit como válido y registrar
la excepción, manteniendo prohibidos commits nuevos sin permiso. D-119 cierra
Q-007 y se limita al commit ya existente/publicado
`9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd` (`sicronizacion`), con HEAD y
`origin/2.2.0` en ese hash según evidencia local. No atribuye autoría ni autoriza
commits/push futuros, reset, revert, rebase u otra reescritura.

La puerta común queda: sin PNG ni dependencias nuevas y sin commits/push nuevos
sin permiso en T-001…T-006. La excepción no alteró CA-01…CA-03 ni ningún otro CA
técnico. La revisión final posterior devolvió **APROBADO** para T-001, sin
hallazgos bloqueantes/mayores/menores; sus límites no bloqueantes constan en
`tasks.md` y `memory.md`.

## 10. Cierre de proceso T-004 — Q-008/D-135

El último revisor confirmó que todos los defectos técnicos de T-004 están corregidos,
sin nuevos hallazgos bloqueantes/mayores/menores. Su único rechazo restante era
Q-008: HEAD y `origin/2.2.0` ya contenían un commit/push que **D-119 no cubría**.

La respuesta explícita del usuario **«si ya pasalo»** autoriza mediante **D-135**
conservar como válidos exclusivamente el commit
`9c2ec8a2c6f019177996658009d85a7260e098eb` (`T4`) y su push ya existente a
`origin/2.2.0`. Se conservan HEAD/origin actuales, sin atribuir autoría ni ejecutar
operaciones Git. La excepción no habilita otros commits/push sin permiso ni reset,
revert, rebase, clean o reescritura, y no autoriza commitear el trabajo posterior.

D-135 cierra Q-008 pero **no aprueba T-004**. El cierre documental del implementador
posterior a D-135 está completado; el siguiente paso es una nueva revisión final
independiente. Hasta ese veredicto, T-004 permanece implementada pendiente de revisión
final; T-005/T-006 no se inician.

## 11. Aprobación T-004 y riesgos concretos T-005 — 2026-11-28

La revisión final posterior devolvió **APROBADO** para T-004, sin hallazgos ni
pendientes, y confirmó D-135/Q-008 limitados al hash autorizado sin escrituras Git
posteriores. Limitación: revisor en solo lectura, puerta/hashes/staged declarados y
`/tmp` inaccesible. Se activa T-005; T-006 sigue bloqueada.

| Riesgo vigente | Mitigación exigida en el encargo |
|---|---|
| Guardar preferencia no emite `watchVisibleExercises` | Join/watch de preferencias y prueba de cambio sin tocar `exercises`. |
| Página/count/filtros mezclan override y baseline | Predicado efectivo común para página y total; opciones efectivas, JSON exacto y página 50. |
| Preferencia de solo descanso parece override | Badge/restauración solo si el triplete muscular existe; restaurar conserva descanso y borra fila solo si queda vacía. |
| Restauración canonicaliza o corrompe baseline | Volver al maestro asset+17→18 intacto; pruebas patch/no-patch con orden/aliases exactos y reoverride. |
| Editor muscular custom reutiliza guardado completo y pisa media/descanso | Escritura estrecha de cuatro campos; cero preferencias custom y prueba de invariantes de imagen/referencias. |
| Aliases divergen entre editor custom y muscular | Validador puro compartido, pruebas cruzadas e idempotencia; cardio sin región falsa. |
| Cache/mapa/zonas/metas quedan obsoletos | Lecturas efectivas en fatiga y `GoalRepository`, watch de preferencias y recálculo local vigente sin tocar sets ni crear contratos sync. |
| Reload global pierde consulta/borradores/cargas/timers | Emisiones dirigidas de metadata, generación de requests y pruebas de conservación de estado. |
| Join sin propietario mezcla perfiles o duplica filas | Condición `local_user_id` + ejercicio/origen y pruebas de aislamiento/paginación. |
| Se adelanta T-006 o se cambia drift | Sin enqueue/payload/remoto; `schemaVersion=20`, generado intacto y bloqueo al planner si se pidiera esquema. |

## 12. Cierre de proceso T-005 — Q-009/D-139

El último revisor confirmó corregidos los cuatro defectos técnicos de T-005, sin nuevos
hallazgos bloqueantes/mayores/menores. Su rechazo era exclusivamente Q-009: HEAD y
`origin/2.2.0` ya contenían un commit/push hijo que **D-135 no cubría**.

La respuesta explícita del usuario **«sí»** autoriza mediante **D-139** conservar como
válidos exclusivamente el commit `ccdaf2637c188ed0be677136c24c8f38bebd1f76` (`T4`) y
su push ya existente a `origin/2.2.0`. Es hijo directo de
`9c2ec8a2c6f019177996658009d85a7260e098eb`; D-135 solo cubre ese padre. Se conservan
HEAD/origin actuales, sin atribuir autoría, ejecutar operaciones Git ni reescribir
historial. No se autoriza otro commit/push, reset, revert, rebase o clean, y las
correcciones/documentación posteriores no pueden formar otro commit sin permiso.

La puerta declarada es 914/914 no golden y analyze 0, en
`/tmp/opencode/hevywork-t005-iter1/`, no reejecutada por el revisor ni por el cierre
documental. D-139 cierra Q-009 pero **no aprueba T-005**. El cierre del implementador está
completado y el único siguiente paso es una nueva revisión final independiente. T-006
permanece bloqueada y aplazada a mañana por petición expresa del usuario. El documento MapLibre
`docs/research/2026-11-28-mapas-outdoor-maplibre.md` se conserva independiente y fuera
de T-005.

## 13. Activación y entrega T-006 — 2026-11-30

La revisión final de T-005 devolvió **APROBADO**, sin hallazgos ni pendientes. Se
conserva su límite de evidencia declarada/solo lectura y `/tmp` inaccesible. Quedan
T-001…T-005 aprobadas. El usuario reanudó T-006 y asignó el implementador
**`opencode-go/hy4`**; no hay preguntas abiertas.

Entregar el encargo completo de `tasks.md` §T-006 en este orden: pruebas rojas → drift
20→21/generación única → SQL Supabase única estática/local → payload/outbox/claim/push →
pull/adopción/hidratación → media → segunda réplica/consumidores → Perfil/ciclo → puerta
y revisión. D-140…D-144 fijan modelo asignado, ciclo serializado, orden por entidad,
máquina de media y separación entre evidencia local y hosted.

| Riesgo crítico | Mitigación obligatoria |
|---|---|
| Borrar datos pre-T-006 sin outbox al descargar | Adopción antes del primer pull, snapshots completos y guarda transaccional por entidad. |
| Retry antiguo revierte mutación nueva | Orden FIFO por entidad, bloqueo tras fallo y delete solo del item confirmado. |
| Restauración/timer pierde nulos por whitelist | Nulos tabla-específicos, identidad preference por usuario+ejercicio y tests de transiciones. |
| Actualizado prematuro | Fecha solo tras claim+cola+media+pull completos; atención hasta ciclo posterior correcto. |
| Media/estado remoto incoherente | Bytes válidos antes de uploaded, upsert Auth, pending_delete hasta confirmar y fallback. |
| SQL estático se presenta como despliegue | Ninguna aplicación hosted; evidencia real separada y límites explícitos. |
| Reparación v20 se rompe al elevar versión | Archivos 19→20→21, 20→21 e intermedia→21 conservando `beforeOpen`. |

Sin dependencias, PNG/goldens, MapLibre/chart, realtime ni operaciones Git de escritura.
T-006 no se marca implementada/aprobada por esta planificación.

## 14. Iteración correctora 2 — estado de entrega (2026-12-01)

Tras el segundo RECHAZO se corrigieron 3 bloqueantes, 4 mayores y 1 menor
obligatorio con rojo→verde: reparación de v21 intermedia en `beforeOpen` (sin
v22 ni downgrade), perfil protegido por outbox, adopción de todas las entidades
legacy pre-T-006 con reconciliación restringida por identidad/propietario,
replace remoto por revisión, ruta local persistida de fotos, reset A→B detectado
por `adoption_auth_user_id`, `DATE` civil en medianoche local y cobertura widget
fuerte (Live/historial/rutinas/anti-solape). **No cambió el esquema**: sin
`build_runner` en esta iteración; una sola SQL remota sin aplicar hosted.
Puerta `flutter test --exclude-tags golden` salida 0 (85 suites,
`testStart=testDone=1149` eventos, 135 ocultos, **1014 pruebas reales**,
0 errores), `flutter analyze` 0, formato/diff-check limpios, lock/PNG/MapLibre/
HEAD intactos. **Corrección de recuento (iteración 3):** 1149 era el total de
eventos del runner, no de pruebas reales. Incidencias de entorno (rollover de fecha en `train_view_test.dart`
y capa RW del unionfs del SDK) resueltas con hardening de harness sin relajar
aserciones y `flutter pub get` con lock idéntico. T-006 sigue **PENDIENTE DE
REVISIÓN INDEPENDIENTE**; el implementador no la aprueba.

## 15. Iteración correctora 3 — última del ciclo (2026-12-01)

Tras el RECHAZO se corrigieron con rojo→verde: (1) adopción **remote-aware**
(`AdoptionPrefetch` + `localWinsAdoption`, D-165): prefetch seguro de snapshots
antes de encolar/empujar legacy, comparación de revisiones, remoto ausente
adopta, remoto más nuevo se conserva, local más nuevo se sube, fallo de
prefetch aborta antes de push/marca; (2) foto descubierta en pull con fallo de
bytes → `PhotoHydrationException` invalida el pull y `sync_state` cuenta
`uploaded`+`path` vacío como pendiente; (3) `hydrateImage` con recheck
transaccional de identidad/contenido y escritura atómica; (4) recuento
corregido: `testStart/testDone` son eventos del runner. **Sin cambio de
esquema ni `build_runner`**, una sola SQL remota sin aplicar hosted.
Puerta completa: **86 suites, `testStart=testDone=1158` eventos, 136 ocultos,
1022 pruebas reales/visibles, 0 errores, salida 0**; 355/355 dirigidas;
`flutter analyze` 0; formato/diff-check limpios; lock/PNG/MapLibre/HEAD
intactos. T-006 sigue **PENDIENTE DE REVISIÓN INDEPENDIENTE**, sin
autoaprobación.

## 16. Corrección adicional limitada — D-169/D-170 (2026-12-01)

La autorización «si termina» habilita solo dos correcciones, con implementador
**`opencode-go/hy4`**. Ambas están **IMPLEMENTADAS en la iteración correctora 4**;
T-006 queda **IMPLEMENTADA — PENDIENTE DE REVISIÓN INDEPENDIENTE**, no aprobada
ni cerrada. No hay preguntas de producto: las reglas aplican la fuente de verdad
Supabase, D-141/D-142 y el patrón de fotos D-166 sin cambiar contrato.

### D-169 — Adopción legacy por presencia remota

En las nueve ramas `legacyAdoptionColumns` que usan `localWinsAdoption`, se elimina
toda comparación de relojes. Para una fila legacy sin pending/dead-letter explícito:

| Situación | Regla mínima |
|---|---|
| Identidad ya presente en Supabase | Remoto prevalece siempre; 0 upsert de adopción, pull hidrata remoto. Un `adopt_*` previo puede retirarse solo como intención de adopción. |
| Identidad ausente | Conservar/crear un único `adopt_*` local, idempotente y en orden referencial. |
| Pending/dead-letter explícito, incluso durante prefetch | No descartar ni reemplazar: outbox normal, recheck transaccional y protección en pull. |
| Prefetch incompleto/fallido | Abortar antes de encolar/push/marcar adopción; atención, datos intactos y sin fecha nueva. |

D-165 queda superada únicamente en la comparación `updated_at/client_updated_at`;
prefetch, aborto y orden permanecen. El test «local más nuevo gana» deja de ser válido.
Pruebas: skew ±días, remoto existente, local-only, pending/dead-letter, segundo
dispositivo y prefetch fallido. No tocar profiles/customs/preferencias ni otras áreas.

### D-170 — Bytes custom requeridos para el ciclo

Una imagen remota esperada cuyo hydrator falta o cuya descarga/validación/persistencia
no entrega bytes locales válidos produce fallo explícito de pull. No fijar/renovar
`last_successful_sync_at`, activar atención y conservar metadata/clave para reintentar;
`ThumbFallback` local sigue disponible. Una fecha anterior es solo histórica.

`sync_state.refresh` debe considerar pendiente cualquier `uploaded` con imagen remota
y archivo local nulo, ausente, ilegible o inválido, aunque tenga `image_path`. No añadir
estados SQL ni crear alta/upload. El siguiente pull repite la misma descarga con escritura
atómica e idempotencia; solo un ciclo completo posterior fija fecha/limpia atención.
La cancelación A→B no confunde éxito: B/pending/outbox mandan y nunca se confirman bytes
de A. Pruebas equivalentes a fotos: fallo→sin fecha/atención, siguiente éxito, una fila/
archivo sin upload/duplicados, race, path corrupto y fallback offline.

**Límites:** sin versión/SQL/dependencias nuevas, producción/tests/Git/hosted desde esta
planificación. Cierre con regresiones rojo→verde, puerta completa y revisión independiente.

## 17. Bitácora de la iteración correctora 4 (2026-12-01)

- `opencode-go/hy4` aplicó D-169/D-170 conservando íntegros T-001…T-005 y los
  fixes de las iteraciones 1…3. Sin cambio de esquema (`schemaVersion = 21`,
  `tables/*.dart`/`database.g.dart` intactos, **sin `build_runner`**), una sola
  SQL `spec022` sin aplicar hosted, sin dependencias, PNG/goldens, skips/timeouts,
  cursores/tombstones ni Git de escritura.
- **Rojo→verde:** `test/t006_iter4_test.dart` 11 regresiones, estado rojo
  **5 verdes / 6 rojos** → verde **11/11**, salida 0. Contrato antiguo «local más
  nuevo gana» sustituido (no relajado) por 0 upsert y remoto hidratado con
  cualquier skew; `t006_consumers_test.dart` endurecido con bytes válidos.
- **Puerta final:** lote dirigido/adyacente 21 suites **240/240**; `flutter test
  --exclude-tags golden --reporter json` **salida 0**, `done.success=true`,
  **87 suites**, `testStart=testDone=1170` eventos, **137 ocultos**, **1033
  pruebas reales/visibles**, **0 errores/0 fallos/0 skips**; `flutter analyze`
  **0 incidencias**; `dart format --output=none --set-exit-if-changed` **0 cambios**
  sobre los 9 Dart modificados; `git diff --check` limpio. `pubspec.lock`
  `f3f5f644…`, 34/34 PNG (3 artefactos de fallo golden restaurados byte a byte),
  MapLibre `3e86601b…`, HEAD `ccdaf2637c188ed0be677136c24c8f38bebd1f76` intactos.
- **Recuento histórico corregido (D-168):** iteración 1 = 1133/134/**999**;
  iteración 2 = 1149/135/**1014**; iteración 3 = 1158/136/**1022**; iteración 4 =
  **1170/137/1033** (1022 + 11 regresiones + 1 `loading` oculto).
- **Límite hosted (D-144):** sin Supabase CLI/`psql` ni stack local; RLS/Storage
  reales, sintaxis PostgreSQL ejecutada y despliegue continúan sin verificar.
- **Estado:** **IMPLEMENTADA — ITERACIÓN CORRECTORA 4 — PENDIENTE DE REVISIÓN
  INDEPENDIENTE**. Sin autoaprobación, sin cierre de spec, sin preguntas abiertas
  de producto ni bloqueos. Revisor independiente obligatorio.

## 18. Bitácora de la iteración final 5 (2026-12-01)

- Se conservan D-169, D-170 y todos los fixes anteriores. Sin Git de escritura,
  dependencias, PNG/goldens, esquema, hosted ni operaciones destructivas.
- **D-171 (bloqueante):** eliminado `hasValidCustomImageSignature`; sink y
  `SyncStatusNotifier` usan `validateCustomImageBytes` real, incluido
  `ui.instantiateImageCodec`. JPEG6B, PNG sin IDAT, PNG CRC inválido, WebP sin
  payload y bytes arbitrarios ya no se aceptan como imagen completa. Los casos
  válidos reales pasan y el siguiente ciclo converge.
- **D-172 (menor):** `refresh` usa lectura y validación `await`, trata
  ausencia/ilegible/error como pendiente y comparte `_refreshInFlight` para no
  duplicar I/O, validación ni notificaciones. Se comprueba espera real del
  validador, error asíncrono y rearme al completar.
- **Rojo→verde:** `t006_iter5_test.dart` comenzó con **7 verdes / 8 rojos**;
  final **17/17**. Lote dirigido/adyacente de **27 suites, 351/351**. Puerta
  `flutter test --exclude-tags golden --reporter json` **salida 0**,
  `done.success=true`, **88 suites**, `testStart=testDone=1188`, **138 ocultos**,
  **1050 pruebas reales/visibles**, **0 errores/0 fallos/0 skips**;
  `flutter analyze` **0**, formato de 6 Dart **0 cambios**, `git diff --check`
  limpio. `schemaVersion=21`, sin `build_runner`, lock `f3f5f644…`, 34/34 PNG y
  MapLibre intactos, una SQL `spec022`, HEAD
  `ccdaf2637c188ed0be677136c24c8f38bebd1f76`, `staged=0`.
- **Recuento (D-168):** 1133/134/**999**, 1149/135/**1014**, 1158/136/**1022**,
  1170/137/**1033**, **1188/138/1050** (1033 + 17 nuevas + 1 oculto).
- **Límite hosted (D-144):** sin Supabase CLI/`psql` ni stack local; RLS/Storage
  reales, sintaxis PostgreSQL ejecutada y despliegue siguen sin verificar.
- **Estado:** **IMPLEMENTADA — ITERACIÓN FINAL 5 — PENDIENTE DE REVISIÓN
  INDEPENDIENTE**, sin autoaprobación ni cierre de spec.

## 19. Veredicto final y cierre en alcance local/seams — 2026-12-01

- **T-006 iter5: APROBADO por revisor independiente**, sin hallazgos bloqueantes/
  mayores/menores. Confirmó validador T004 real en sink/refresh, async anti-solape,
  D-169/D-170 y **1050=1188−138**. **T-001…T-006 APROBADAS**;
  `tarea_actual: ninguna/spec022 cerrada`.
- **Spec 022 completada/cerrada funcional y técnicamente en alcance local/seams**, no
  autoaprobación ni production readiness. Se conservan iteraciones y D-140…D-172, sin
  decisiones/preguntas nuevas.
- **Evidencia y entorno:** tests/analyze declarados, no reejecutados por el revisor;
  `/tmp` inaccesible. HEAD/origin `ccdaf263…` sin cambios. Hosted/RLS/Storage reales
  sin verificar (D-144), con despliegue/validación pendiente antes de producción.
- **Diferidos:** chart textScaler y MapLibre investigación independiente quedan fuera
  del alcance cerrado. No se afirma Supabase aplicado.
- Registro exclusivamente documental, sin código/tests/MapLibre/pubspec/PNG, suite,
  Git ni hosted.

## 20. Enmienda D-181 — RLS como control efectivo en `storage.objects` (2026-12-02)

- **Contexto:** D-179 (`SET ROLE supabase_storage_admin`) no es aplicable: `postgres` no
  es miembro ni tiene `SET` sobre ese rol (D-180). El usuario elige la opción 1: no
  aportar credencial privilegiada y dejar que RLS sea el control.
- **Parche:** en la misma 022 se eliminan los cuatro statements `SET ROLE
  supabase_storage_admin`, `REVOKE ALL ON TABLE storage.objects FROM anon`, `RESET ROLE`
  y `GRANT SELECT, INSERT, UPDATE, DELETE ... TO authenticated`. Se conservan bucket,
  cuatro policies, tablas, claim y el resto; sin comentarios nuevos. 022: 56 → **52
  sentencias**, SHA-256 `c7ac9cf78a8d013e2c4ad9a22d510287932263df9e32444fcebf7ac61cfc7a7b`.
- **Por qué es suficiente:** `authenticated` ya tiene `arwd` con grantor
  `supabase_storage_admin` (el `GRANT` era redundante) y `anon` conserva `arwd`; las
  cuatro policies de la 022 son `TO authenticated`, no hay política anónima de
  escritura y `custom-exercise-images` no tiene lectura anónima. 014 mantiene su
  política pública de SELECT y se verifica que el bucket de GIFs sea público. Un grant
  no equivale a acceso efectivo: RLS filtra filas.
- **Seguridad y riesgo aceptado R-022-02:** `anon` conserva grants de tabla; una
  política futura permisiva `TO anon/public` de escritura abriría escritura anónima.
  Mitigación: `preflight`/`verify` abortan si falta RLS o si existe esa política, y
  `verify` mide como rol `anon` (0 filas del bucket privado) y comprueba lectura
  pública 014/GIFs. No se usa `service_role` para medir RLS. Si RLS no está habilitado,
  la estrategia no es válida y se aborta.
- **Runner:** conteos 6/52; `review` 26/26; `preflight` 29/29 (RLS y políticas
  anónimas); `pre_commit_state` 29/29 con la compuesta `seguridad_efectiva_022`;
  `verify` añade comprobaciones RLS/HTTP y `verify_query_shapes` 15/15. `apply` sigue
  siendo una única transacción 014→022 con ROLLBACK total ante fallo y sin `SET ROLE`.
- **Secuencia y estado:** backup validado (reutilizable o nuevo), `selftest` → `review`
  → `backup` → `preflight`, revisión independiente, autorización explícita, `apply`
  único y `verify`. `T-OPS-022-03` **IMPLEMENTADA LOCAL, PENDIENTE DE REVISIÓN**; `T-OPS-022-04`
  **PENDIENTE**. Nada aplicado; sin Git de escritura.
