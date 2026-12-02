# Spec 022 — Gráfico, descansos y ejercicios personalizados

**Estado: CERRADA EN ALCANCE LOCAL/SEAMS — 2026-12-01.**
**Tarea actual:** **ninguna/spec022 cerrada**. **T-001…T-006 APROBADAS** y spec
**completada funcional y técnicamente en el alcance local/seams ejecutado**, mediante
revisión independiente, no autoaprobación. La revisión final de T-006 iter5 no encontró
hallazgos bloqueantes/mayores/menores y confirmó validador T004 real en sink/refresh,
async anti-solape, D-169/D-170 y **1050=1188−138**. Tests/analyze son evidencia
declarada no reejecutada por el revisor y `/tmp` fue inaccesible. Hosted/RLS/Storage
siguen sin verificar (D-144); su despliegue/validación queda pendiente antes de
producción. HEAD/origin `ccdaf263…` sin cambios. Chart textScaler diferido y MapLibre
investigación independiente quedan fuera. **No se afirma Supabase aplicado ni production
readiness.**

La spec 021 está cerrada y aprobada; esta petición nueva no la reabre ni cambia sus
criterios. Q-006 quedó cerrada por D-117, Q-007 por D-119, Q-008 por D-135 y Q-009 por
D-139. El diseño vinculante está en `DESIGN.md` y los contratos de datos en `docs/db.md`.

## 1. Contexto y objetivo

La ficha de ejercicio todavía puede representar incorrectamente una serie
cronológica de más de cuatro puntos. Además, el descanso editado en la ficha no
sobrevive por sí solo a reabrir la pantalla y el ajuste live debe actualizar a la
vez el valor predeterminado y el countdown activo. El usuario quiere crear
personalizados con imagen propia o placeholder, editar músculos de cualquier
ejercicio con restauración y sincronizar los nuevos datos. También reporta que la
sincronización actual no funciona, sin aportar un síntoma más concreto.

El objetivo es corregir esos flujos sin perder datos locales, sin inventar una
causa para la avería de sincronización y manteniendo el trabajo offline.

## 2. Usuarios

Deportistas que entrenan offline, consultan su progresión, personalizan el
catálogo y pueden usar una cuenta en más de un dispositivo.

## 3. Decisiones de producto

- **D-111:** opción C para el descanso live: la edición desde la tarjeta cambia el
  predeterminado y el countdown activo, con efecto inmediato.
- **D-112:** objetivo y secundarios son editables en cualquier ejercicio; para
  catálogo existe una restauración reversible de los valores originales.
- **D-113:** el personalizado admite galería, cámara o ausencia de imagen con
  placeholder; sus datos e imagen se sincronizan.
- **D-114 (histórica, superada por D-117):** recogió el estado previo de los
  puntos 1–7 cuando aún eran propuestas. No describe el alcance vigente.
- **D-117:** el usuario respondió «aprovado» a la pregunta que pedía «Apruebo el
  diseño 022 completo» o cambios. Se registra como aprobación explícita del DESIGN
  completo, sin cambios, el 2026-11-23.
- **D-119:** ante Q-007, el usuario respondió **«autorizado»** a «¿Autorizas
  conservar ese commit como válido y actualizar la spec para registrar esta
  excepción, manteniendo prohibido hacer commits nuevos sin tu permiso?». Autoriza
  exclusivamente conservar como válido el commit ya existente/publicado
  `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd` (`sicronizacion`) para la excepción
  documental de T-001. No atribuye autoría, no autoriza commits/push futuros sin
  permiso expreso ni permite reset, revert, rebase u otra reescritura de historial.

D-117 confirma expresamente los siete puntos que estaban pendientes:

1. Timers independientes por ejercicio, varios countdown simultáneos, retirada de
   la píldora global salvo fallback legacy y controles del módulo descritos en SCR-03.
2. Sincronización remota del descanso predeterminado y del countdown activo.
3. Placeholder tonal con mancuerna de `ThumbFallback`, sin asset nuevo.
4. Nombre, objetivo, equipo y parte del cuerpo obligatorios; secundarios
   opcionales; descanso inicial de 90 s y rango 15–300 s.
5. Fechas reales en el eje, como máximo cuatro etiquetas sin overflow, y ninguna
   frecuencia `0x / semana` falsa en «Todo».
6. Estados de sincronización y reintento de `dead_letter` en Perfil.
7. `muscle_group` derivado del primer secundario canónico, u objetivo si no hay
   secundarios, y paginación de catálogo de 50 elementos.

## 4. Historias de usuario y pantallas

| US | Historia | SCR |
|---|---|---|
| US-01 | Como usuario quiero que el gráfico represente todos mis puntos en orden y dentro del lienzo para interpretar mi progresión. | SCR-06 |
| US-02 | Como usuario quiero conservar mi descanso y que el ajuste live actualice predeterminado y countdown para no repetir cambios. | SCR-03, SCR-06 |
| US-03 | Como usuario quiero crear personalizados con o sin imagen y encontrarlos en el catálogo para usarlos como cualquier otro ejercicio. | SCR-06, SCR-07, SCR-08 |
| US-04 | Como usuario quiero corregir objetivo/secundarios de cualquier ejercicio y restaurar el catálogo para controlar filtros y fatiga sin perder historial. | SCR-06, SCR-09 |
| US-05 | Como usuario quiero que la sincronización actual y la de mis personalizados conserven mis cambios entre dispositivos. | SCR-05 y efectos de datos en SCR-03/06/07/08/09 |

SCR-01, SCR-02 y SCR-04 solo reciben efectos de datos. No se rediseñan por esta
spec.

## 5. Requisitos funcionales

### Gráfico

- **FR-01:** CUANDO el gráfico recibe dos o más puntos válidos, incluidos más de
  cuatro, EL SISTEMA representa un nodo por punto en orden cronológico creciente,
  con posiciones horizontales estrictamente crecientes dentro del ancho real del
  lienzo; el área y el punto destacado terminan en el último punto real.
- **FR-02:** CUANDO el último valor es menor que el primero, EL SISTEMA conserva
  el signo negativo del delta; las correcciones no alteran los puntos calculados
  por el dominio ni las ventanas ya aprobadas en la 021.
- **FR-15:** EL SISTEMA etiqueta el eje con fechas de puntos representativos en
  `dd/MM`, añadiendo año cuando sea necesario, con un máximo de cuatro etiquetas,
  sin duplicados ni overflow a 320 dp. CUANDO la ventana «Todo» produzca una
  frecuencia cero por carecer de una ventana temporal finita, EL SISTEMA oculta ese
  insight en lugar de mostrar `0x / semana`.

### Descanso

- **FR-03:** CUANDO el usuario cambia el descanso en `ExerciseInfoView`, cierra y
  vuelve a abrir la ficha, EL SISTEMA recupera el valor guardado para ese
  ejercicio. La escritura es local primero y no inicia un countdown.
- **FR-04:** CUANDO el usuario edita el descanso desde una tarjeta live con un
  countdown activo o en pausa, EL SISTEMA aplica la opción C: persiste el nuevo
  predeterminado y ajusta el countdown visible sin esperar otra serie ni reabrir
  la sesión. Pausar, reanudar o saltar no cambia el predeterminado.
- **FR-11:** CADA tarjeta de ejercicio de una sesión activa mantiene su propio
  countdown asociado a `workoutExerciseId`; varios pueden coexistir. El timer
  global anterior solo sobrevive como fallback legacy hasta terminar, saltarse o
  iniciarse un timer asociado. Los controles `−15/+15/+30` aplican al restante el
  delta realmente aplicado al predeterminado tras limitar este a 15–300 s; el
  restante nunca es negativo.
- **FR-12:** CUANDO existe una cuenta sincronizable, EL SISTEMA propaga entre
  dispositivos el descanso predeterminado y el estado del countdown asociado
  (`endsAt` o pausa), sin confundirlo con el `rest_seconds` planificado de una
  serie. La UI local responde de inmediato y no espera la réplica.

### Personalizados e imagen

- **FR-05:** CUANDO el usuario guarda un ejercicio personalizado válido, EL
  SISTEMA lo conserva localmente y lo hace utilizable en catálogo, búsqueda y
  selección de ejercicios, también sin conexión.
- **FR-06:** CUANDO el usuario crea o edita un personalizado, EL SISTEMA permite
  elegir imagen de galería o cámara, conservar el borrador si el permiso/archivo
  falla y guardar sin imagen. La imagen es estática, privada y no sustituye los
  GIF/miniaturas del catálogo maestro.
- **FR-07:** CUANDO existe una cuenta sincronizable, EL SISTEMA propaga los datos
  e imágenes de los personalizados sin convertir el guardado local en un error;
  MIENTRAS no hay conexión, conserva el trabajo local y su intención de subida.
- **FR-13:** CUANDO un personalizado no tiene imagen o esta todavía no está
  disponible en el dispositivo, EL SISTEMA muestra `ThumbFallback` con fondo tonal
  e icono de mancuerna, sin crear un asset ni mostrar atribución inexistente.
- **FR-14:** EL SISTEMA exige nombre, objetivo, equipo y parte del cuerpo recortados
  y no vacíos; permite secundarios opcionales sin duplicados canónicos; y usa 90 s
  como descanso inicial editable dentro de 15–300 s. «Guardar» no queda bloqueado
  por ausencia de imagen.

### Músculos y catálogo

- **FR-08:** CUANDO el usuario edita objetivo o secundarios de un ejercicio de
  catálogo o personalizado, EL SISTEMA guarda la selección y actualiza las vistas
  y datos derivados que consumen esos músculos sin editar series ni cargas.
- **FR-09:** CUANDO el usuario restaura los músculos de un ejercicio de catálogo,
  EL SISTEMA recupera su objetivo y secundarios originales de forma reversible y
  no borra historial, descanso, imagen ni otras preferencias.
- **FR-17:** EL SISTEMA deriva `muscle_group` del primer secundario canónico o, si
  no hay secundarios, del objetivo canónico; impide un secundario equivalente al
  objetivo o duplicado canónico. Las páginas de catálogo conservan tamaño 50 y las
  mutaciones invalidan resultados/opciones sin perder la consulta activa.

### Sincronización actual y estado

- **FR-10:** CUANDO se investiga el fallo de sincronización actual, EL SISTEMA
  exige primero una reproducción automatizada o una evidencia remota acotada;
  cualquier corrección debe convertir ese caso rojo en verde y conservar cola y
  datos locales. No se declara una causa ni un arreglo si todas las comprobaciones
  disponibles pasan.
- **FR-16:** EL SISTEMA distingue en Perfil «Sin cuenta», «Pendiente»,
  «Sincronizando», «Actualizado» y «Necesita atención». «Actualizado» exige claim
  completado, cola sin pendientes/dead-letter, media sin operaciones pendientes y
  un ciclo de descarga correcto. «Reintentar sincronización» reactiva dead-letter
  sin borrar datos y nunca expone SQL, tokens ni stack traces.

## 6. Contratos de datos aprobados

`docs/db.md` es la fuente técnica detallada. Las decisiones estructurales son:

- Catálogo maestro inmutable por esta feature; preferencias de catálogo separadas
  en `exercise_preferences` para descanso y override muscular.
- Personalizados identificados como `custom_<uuid>` en la tabla local `exercises`
  y replicados en la tabla remota `custom_exercises`; las referencias históricas
  siguen usando `exercise_id` en texto.
- Un countdown por fila `workout_exercises`, con `rest_ends_at` y
  `rest_paused_seconds`; los campos globales de `workouts` quedan solo como
  fallback legacy local.
- Imágenes en bucket privado `custom-exercise-images`, clave
  `<auth.uid()>/<exerciseId>`, bytes JPEG/PNG/WebP y `ThumbFallback` mientras el
  objeto no esté disponible. La ruta local nunca se envía como ruta remota.
- Restauración muscular desde el asset maestro con `kCatalogMusclePatches`
  aplicado, nunca desde una fila ya personalizada.
- Cambios locales por drift v19 (T-003), v20 (T-004) y v21 (T-006). T-005 reutiliza
  v19/v20. T-006 tiene una única migración Supabase; ninguna se aplica durante la
  planificación.

## 7. Requisitos no funcionales y verificación

| NFR | Regla | Método de verificación |
|---|---|---|
| NFR-01 | Toda escritura de personalizados, músculos y descanso funciona localmente sin esperar red. | Tests de repositorio con Supabase ausente y fallos de red inyectados. |
| NFR-02 | No se añaden dependencias ni se modifica `pubspec.lock`; se reutiliza `image_picker` ya declarado. | Revisión de diff y manifiesto de dependencias. |
| NFR-03 | Cada cambio drift incrementa `schemaVersion` y pasa por `build_runner`; cada cambio remoto usa una migración por tarea, RLS y `user_id`. | Tests de migración local y revisión SQL/políticas antes de aplicar. |
| NFR-04 | Las pantallas mantienen AA, targets ≥44 dp y comportamiento usable a 320/375/640/1024 dp con `textScaler` hasta 1.3. | Tests widget/unitarios, semántica y comprobaciones de overflow sin goldens. |
| NFR-05 | La puerta es `flutter test --exclude-tags golden` completa en verde y `flutter analyze` sin incidencias; ningún PNG se modifica. | Salida completa de ambos comandos y comprobación de hashes/diff de PNG. |
| NFR-06 | Se preservan la 021, el trabajo ajeno y los archivos no relacionados; no se hacen commits/push nuevos sin permiso expreso. Las únicas excepciones son conservar los commits/push ya existentes/publicados delimitados por D-119, D-135 y D-139, sin reescribir historial. | Revisión de estado/diff al inicio y cierre de cada tarea; D-119 nombra exactamente `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd` para T-001, D-135 `9c2ec8a2c6f019177996658009d85a7260e098eb` para T-004 y D-139 `ccdaf2637c188ed0be677136c24c8f38bebd1f76` para T-005; cualquier commit/push nuevo exige permiso independiente. |
| NFR-07 | Los contadores se calculan contra `DateTime`, no contra ticks, y la UI no se bloquea por sincronización. | Tests con reloj fijo, pausa/reanudación y latencia/fallo de red. |
| NFR-08 | Una réplica nunca sobrescribe una mutación local pendiente; el servidor resuelve el orden final con `updated_at`. | Tests de dos réplicas, cola pendiente y conflictos de subida/descarga. |
| NFR-09 | El acceso anónimo a Storage se controla por RLS sobre `storage.objects`; la 022 no altera grants de tabla (se conservan los de la plataforma) y no se usa `has_table_privilege` como prueba de denegación. | Preflight/verify: RLS habilitado, sin políticas anon/public de escritura, lectura pública 014/GIFs por URL y medición efectiva como rol `anon` con 0 filas en el bucket privado. |

> NFR-09 se añade por D-181 (2026-12-02): `anon` conserva los grants de tabla de
> `storage.objects`, pero RLS impide escritura y lectura privada. La enmienda no cambia
> FR-01…FR-17 ni el alcance funcional.

## 8. Fuera de alcance

- Reabrir o rehacer la spec 021 y ejecutar el rediseño general pendiente de la 020.
- Sustituir el catálogo maestro ni editar sus datos originales para personalizar
  músculos: se usa una personalización reversible.
- Añadir dependencias, generar goldens, modificar PNG o hacer commits/push nuevos
  sin permiso expreso. D-119, D-135 y D-139 solo exceptúan conservar los commits/push
  históricos expresamente indicados; no autorizan reescritura ni operaciones Git futuras.
- Reescribir toda la sincronización sin un caso rojo que lo justifique.
- Aplicar migraciones o cambiar `database.g.dart` durante la planificación.
- Temporizadores de fases, ejercicios compartidos públicamente, borrado de
  personalizados, instrucciones personalizadas y edición de plantillas ajenas.
- Sincronización realtime por canales: la réplica usa arranque/login, escrituras,
  reanudación y ciclo periódico existente; «tiempo real» se refiere a la respuesta
  inmediata de la tarjeta local.

## 9. Q-006 — Cerrada

El usuario aprobó explícitamente el DESIGN completo sin cambios el 2026-11-23 con
la respuesta «aprovado». D-117 sustituye el estado pendiente anterior y D-114 se
conserva solo como antecedente histórico. **No quedan preguntas de producto
abiertas.**

El diagnóstico de sync no exige otra pregunta inicial. Si T-001 no reproduce un
rojo ni obtiene evidencia remota, devolverá el bloqueo concreto sin declarar la
avería corregida.

## 10. Orden y finalización

Orden previsto: **T-001 → T-002 → T-003 → T-004 → T-005 → T-006**. T-002 no tiene
dependencia técnica de T-001 y podría ejecutarse en paralelo, pero la entrega
recomendada es serial. T-006 depende de T-001 y T-005, transitivamente de todas.

La spec no se cierra hasta que todos los FR tengan regresión, todas las tareas
estén aprobadas por revisión y se cumpla NFR-05 sin excepciones.

## 11. Q-007 — Cerrada por D-119; T-001 aprobada

El revisor considera resueltos todos sus hallazgos técnicos, incluida CA-02 con una
mutación sembrada cuyo payload, estado, intentos y fecha se conservan tras claim
exitoso.
Rechazó únicamente por la redacción literal «sin commits» de CA-04/NFR-06/puerta
común; no recomendó reset ni reescritura.

La respuesta **«autorizado»** cierra Q-007 y permite conservar como válido solo
`9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd` (`sicronizacion`), ya existente y
publicado, con HEAD y `origin/2.2.0` en ese hash según la evidencia local. La
autoría material sigue sin atribuirse. Se mantiene la regla de AGENTS: ningún
commit nuevo sin permiso; tampoco se autoriza push futuro ni reescritura.

D-119 no modificó CA-01…CA-03 ni ningún otro CA técnico. Tras el cierre del
implementador, la revisión final devolvió **APROBADO** para T-001, sin hallazgos
bloqueantes, mayores ni menores. Limitaciones no bloqueantes: puerta declarada por
el implementador, revisor en solo lectura sin acceso a `/tmp`; Supabase real/RLS/
Storage/segunda réplica diferidos al alcance posterior.

La revisión posterior aprobó T-002 sin bloqueantes ni mayores. Su observación menor
de legibilidad a 320 dp/textScaler 1.3/FittedBox queda diferida sin reabrir la tarea.

## 12. T-003 aprobada; T-004 actual

La revisión independiente de T-003 devolvió **APROBADO**, sin hallazgos bloqueantes,
mayores ni menores, y aceptó CA-09…CA-12. Confirmó migración/backfill/checks,
opción C transaccional, timers/avisos independientes, fallback, responsive y ausencia
de sync anticipado. Limitaciones: revisor en solo lectura, 758/758/analyze declarados
por el implementador y diff Git completo no reconstruible; HEAD observado entonces
`d227ebc…`, sin cambios. Estas limitaciones no reabren la tarea ni prueban T-004.

La spec continúa con **T-004**, delimitada contra el código v19 vigente y sin reabrir
diseño ni CA-13…CA-16. Incluye alta/edición local completa, imagen/fallback,
integración/reacción de vistas y descanso directo custom. El borrado de personalizados,
SCR-09 y toda réplica/supabase permanecen fuera; se exige drift 19→20, una sola
generación y la puerta completa no golden + analyze antes de otra revisión.

## 13. Q-008 — Cerrada por D-135; T-004 pendiente de revisión final

El último revisor confirmó que **todos los defectos técnicos de T-004 están
corregidos**, sin nuevos hallazgos bloqueantes, mayores ni menores. Su único rechazo
restante era **Q-008**, relativo al commit/push ya existente no cubierto por D-119.
La puerta declarada es **862/862 pruebas no golden** y `flutter analyze` con **0
incidencias**, con evidencias en `/tmp/opencode/hevywork-t004-iter2/`; esta
actualización documental no la reejecutó.

La respuesta explícita del usuario **«si ya pasalo»** cierra Q-008 mediante **D-135**
y autoriza conservar como válidos exclusivamente el commit
`9c2ec8a2c6f019177996658009d85a7260e098eb` (`T4`) y su push ya realizado a
`origin/2.2.0`. **D-119 no cubría este hash ni este push**: su excepción permanece
limitada a `9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd`.

HEAD y `origin/2.2.0` actuales se conservan en el hash autorizado, sin atribuir
autoría ni ejecutar operaciones Git. D-135 no habilita ningún otro commit/push sin
permiso ni reset, revert, rebase, clean o reescritura, y no autoriza a commitear las
correcciones o documentación posteriores.

**Estado histórico del handoff:** T-004 está **IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL**. El
cierre documental del implementador posterior a D-135 está completado; debe someterse
a una nueva revisión final independiente. D-135 no aprueba la tarea ni modifica
CA-13…CA-16. **T-005 y T-006 permanecen bloqueadas y sin iniciar** hasta que T-004
reciba aprobación expresa.

## 14. Revisión final T-004 y activación de T-005 — 2026-11-28

La revisión final devolvió **APROBADO** para T-004, sin hallazgos bloqueantes, mayores
o menores y sin pendientes dentro de la tarea. Confirmó D-135/Q-008 correctamente
limitados al commit/push `9c2ec8a2c6f019177996658009d85a7260e098eb`, sin escrituras
Git posteriores ni cambios técnicos que invalidaran la revisión. Se conserva la
limitación de evidencia: revisor en solo lectura, 862/862 no golden/analyze 0, hashes
y ausencia de staged declarados, y `/tmp` inaccesible.

Quedan **T-001…T-004 APROBADAS** y se activa **`tarea_actual: T-005`**, delimitada en
`tasks.md` contra CA-17…CA-19, US-04, FR-08/FR-09/FR-17 y SCR-09. Las decisiones
D-136…D-138 concretan validación compartida, persistencia/restauración y proyección
reactiva sin alterar estos criterios. T-005 reutiliza v19/v20, sin migración,
build_runner, sincronización, dependencias, PNG ni operaciones Git de escritura.
**T-006 permanece bloqueada** hasta la aprobación de T-005.

## 15. Q-009 — Cerrada por D-139; T-005 pendiente de revisión final

El último revisor confirmó que **los cuatro defectos técnicos de T-005 están
corregidos**, sin nuevos hallazgos bloqueantes, mayores ni menores. Su rechazo era
exclusivamente **Q-009**, relativo al commit/push hijo no cubierto por D-135. La puerta
declarada es **914/914 pruebas no golden** y `flutter analyze` con **0 incidencias**,
con evidencias en `/tmp/opencode/hevywork-t005-iter1/`; el revisor no la reejecutó y
esta actualización documental tampoco.

La respuesta explícita del usuario **«sí»** cierra Q-009 mediante **D-139** y autoriza
conservar como válidos exclusivamente el commit
`ccdaf2637c188ed0be677136c24c8f38bebd1f76` (`T4`) y su push ya realizado a
`origin/2.2.0`. Es **hijo directo** de
`9c2ec8a2c6f019177996658009d85a7260e098eb`; **D-135 solo cubre el padre** y no este
commit/push.

HEAD y `origin/2.2.0` actuales se conservan en el hash autorizado, sin atribuir autoría
ni reescribir historial. Esta actualización no ejecutó operaciones Git. D-139 no habilita
ningún otro commit/push sin permiso ni reset, revert, rebase o clean, y las correcciones
o documentación posteriores no pueden formar otro commit sin permiso.

**Estado histórico del handoff:** T-005 está **IMPLEMENTADA — PENDIENTE DE REVISIÓN FINAL
INDEPENDIENTE**. El cierre del implementador posterior a D-139 está completado y el único
siguiente paso es una nueva revisión final independiente. D-139 no aprueba la tarea ni
modifica CA-17…CA-19. **T-006 permanece bloqueada y se deja para mañana por petición
expresa del usuario**, además de requerir la aprobación de T-005.
El documento independiente `docs/research/2026-11-28-mapas-outdoor-maplibre.md` se
conserva intacto y fuera de T-005.

## 16. Revisión final T-005 y activación de T-006 — 2026-11-30

La revisión final devolvió **APROBADO** para T-005, sin hallazgos bloqueantes, mayores
o menores y sin pendientes. Confirmó D-139/Q-009 limitados al commit/push
`ccdaf2637c188ed0be677136c24c8f38bebd1f76`, HEAD/origin sin transiciones posteriores
y código aceptado intacto. La evidencia 914/914 no golden/analyze 0 y manifiestos fue
declarada; revisor en solo lectura y `/tmp` inaccesible.

Quedan **T-001…T-005 APROBADAS** y se activa **`tarea_actual: T-006`**, reanudada por
el usuario el 2026-11-30 con implementador asignado **`opencode-go/hy4`**. El encargo
normativo está en `tasks.md` §T-006 y las decisiones D-140…D-144 concretan orquestación,
outbox/adopción, media y límites de evidencia sin cambiar CA-20…CA-23 ni el contrato de
`docs/db.md`. No hay preguntas abiertas; cualquier cambio estructural no previsto debe
volver como bloqueo al planner.

T-006 ejecutó una única migración drift 20→21 con build_runner y redactó una única
migración Supabase, **sin aplicar cambios hosted** (sin autorización, credenciales ni
stack local). Las iteraciones correctoras 3, 4 y 5 no cambiaron el esquema ni
ejecutaron `build_runner`. Incluye outbox/push/pull, media, segunda réplica, dos
usuarios y Perfil con cinco estados, con adopción por presencia remota y sin
relojes (D-169, que refina D-165), bytes custom obligatorios (D-170) y validación
real completa de esos bytes (D-171/D-172). La puerta no golden completa
(88 suites, `testStart=testDone=1188` eventos del runner, 138 ocultos, **1050
pruebas reales/visibles**, 0 errores; recuento corregido en D-168) y `flutter
analyze` están en verde; la revisión independiente sigue pendiente y el
implementador no aprueba la tarea. MapLibre y el chart diferido permanecen
fuera; sin dependencias, PNG ni Git de escritura.

## 17. Corrección adicional autorizada — D-169/D-170 (2026-12-01)

Tras tres iteraciones, el usuario autorizó continuar con **«si termina»**, limitado a
los dos bloqueantes siguientes y al implementador **`opencode-go/hy4`**. Ambos están
**IMPLEMENTADOS en la iteración correctora 4**; T-006 queda **IMPLEMENTADA —
PENDIENTE DE REVISIÓN INDEPENDIENTE**, no aprobada ni cerrada. No existe una
decisión de producto no cubierta: la fuente de verdad Supabase y la protección de
mutaciones explícitas ya están aprobadas en constitution, spec y `docs/db.md`.

**D-169:** en la rama `localWinsAdoption` de las nueve entidades legacy, si la identidad
existe remoto, Supabase prevalece sin comparar timestamps y no se ejecuta upsert de
adopción; si no existe, se adopta la copia local una vez y en orden referencial.
Pending/dead-letter explícitos, incluidos durante prefetch, siguen protegidos por su
outbox normal. Prefetch fallido aborta antes de push/marca con atención y datos intactos.
D-165 queda superada únicamente en comparación de relojes; su prefetch/aborto permanece.
Pruebas obligatorias: skew ±días, remoto existente, local-only, pending, segundo
dispositivo y prefetch fallido.

**D-170:** un fallo de descarga/validación/persistencia de imagen custom durante pull
invalida el ciclo, activa atención y no fija/renueva `last_successful_sync_at`. Un
`uploaded` sin bytes locales válidos cuenta como media pendiente aunque conserve
metadata/`image_path`; no hay Actualizado hasta descargar bytes válidos en un ciclo
completo. El reintento es idempotente, sin alta/upload/duplicados, y conserva
`ThumbFallback`, la carrera A→B y el archivo/metadata. Pruebas: fallo→sin fecha/
atención, siguiente éxito, path corrupto, idempotencia y race/offline.

No se cambian schemaVersion, SQL, dependencias, MapLibre/chart ni hosted. El cierre exige
regresiones rojo→verde, puerta completa no golden + analyze y revisión independiente;
esta planificación no ejecutó producción, pruebas, Git ni hosted.

**Resultado de la iteración 4 (bitácora):** `t006_iter4_test.dart` 11 regresiones,
rojo **5 verdes / 6 rojos** → verde **11/11**; lote dirigido/adyacente 21 suites
**240/240**; `flutter test --exclude-tags golden --reporter json` **salida 0**,
`done.success=true`, **87 suites**, `testStart=testDone=1170`, **137 ocultos**,
**1033 pruebas reales/visibles**, **0 errores/0 fallos/0 skips**; `flutter analyze`
**0**; `dart format --output=none --set-exit-if-changed` **0 cambios** sobre los 9
Dart modificados; `git diff --check` limpio; sin `build_runner` (`schemaVersion=21`
y `tables/*.dart`/`database.g.dart` intactos). `pubspec.lock` `f3f5f644…`, 34/34
PNG, MapLibre `3e86601b…`, una sola SQL `spec022` sin aplicar hosted y HEAD
`ccdaf2637c188ed0be677136c24c8f38bebd1f76` intactos. Recuento histórico corregido
(D-168): 1133/134/**999**, 1149/135/**1014**, 1158/136/**1022**,
1170/137/**1033**. **Límite hosted (D-144):** sin Supabase CLI/`psql` ni stack
local; RLS/Storage reales, sintaxis PostgreSQL ejecutada y despliegue siguen sin
verificar. Revisor independiente obligatorio; sin autoaprobación.

**Resultado de la iteración 5 (corrección final):** se eliminó
`hasValidCustomImageSignature` y los dos boundaries usan
`validateCustomImageBytes` real (D-171); `refresh` hace I/O y validación
`await`, con `_refreshInFlight` anti-solape (D-172). `t006_iter5_test.dart`
reutiliza JPEG6B, PNG sin IDAT, PNG CRC inválido, WebP sin payload, arbitrarios
y válidos en refresh/sink/ciclo: rojo **7 verdes / 8 rojos** → **17/17**. Lote
dirigido/adyacente de **27 suites, 351/351**; `flutter test --exclude-tags golden
--reporter json` **salida 0**, `done.success=true`, **88 suites**,
`testStart=testDone=1188`, **138 ocultos**, **1050 pruebas reales/visibles**,
**0 errores/0 fallos/0 skips**; `flutter analyze` **0**; formato de 6 Dart **0
cambios**; `git diff --check` limpio. `schemaVersion=21`, sin `build_runner`,
`pubspec.lock` `f3f5f644…`, 34/34 PNG, MapLibre `3e86601b…`, una SQL `spec022`
sin hosted y HEAD `ccdaf2637c188ed0be677136c24c8f38bebd1f76` intactos. Recuento
(D-168): 1133/134/**999**, 1149/135/**1014**, 1158/136/**1022**,
1170/137/**1033**, **1188/138/1050**. **Límite hosted (D-144):** sin Supabase
CLI/`psql` ni stack local; RLS/Storage reales, sintaxis PostgreSQL ejecutada y
despliegue siguen sin verificar. **T-006 queda IMPLEMENTADA — PENDIENTE DE
REVISIÓN INDEPENDIENTE**, sin autoaprobación ni cierre de spec.

## 18. Revisión final T-006 y cierre de la spec — 2026-12-01

La revisión independiente de T-006 iter5 devolvió **APROBADO**, sin hallazgos
bloqueantes, mayores o menores. Confirmó el validador real T004 en sink/refresh,
async anti-solape, D-169/D-170 y el recuento **1050=1188−138**. **T-001…T-006 quedan
APROBADAS** y `tarea_actual: ninguna/spec022 cerrada`.

La spec queda **completada/cerrada funcional y técnicamente en el alcance local/seams
ejecutado**, sin autoaprobación. Se conservan las iteraciones y D-140…D-172, sin nuevas
decisiones ni preguntas. Tests/analyze son evidencia declarada, no reejecutada por el
revisor, y `/tmp` fue inaccesible. HEAD/origin permanecen en
`ccdaf2637c188ed0be677136c24c8f38bebd1f76`, sin cambios.

**Pendientes explícitos fuera del alcance ejecutado:** despliegue y validación hosted
de SQL/RLS/Storage antes de producción (D-144); observación chart textScaler diferida;
MapLibre como investigación independiente, no implementación. **No se afirma Supabase
aplicado ni production readiness.** Este registro no modificó código/tests/MapLibre/
pubspec/PNG y no ejecutó suite/Git/hosted.
