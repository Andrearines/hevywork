# db.md — estado y contratos de datos de hevywork

## Estado general

- **Local vigente:** drift SQLite en `lib/data/local/database.dart`,
  `schemaVersion = 21`. La v19 está aprobada en T-003, v20 en T-004 y v21 en T-006.
  T-001…T-006 y la spec 022 están **APROBADAS/CERRADAS en alcance local/seams**:
  D-169/D-170 y D-171/D-172 quedaron aceptadas por revisión independiente en iter5.
  Se conserva `beforeOpen` → `_repairIntermediateV20Schema`, sin nuevas versiones.
- **Remoto:** Supabase Postgres/Storage; cambios solo mediante migraciones en
  `supabase/migrations/`, una por tarea cuando aplique. La migración única de
  T-006 está **redactada y revisada estáticamente en local**, **no aplicada a un
  proyecto hosted**. Despliegue y validación real de SQL/RLS/Storage quedan pendientes
  antes de producción (D-144); no se afirma production readiness.
- **Réplica/cola:** SQLite es réplica de trabajo offline; Supabase es fuente de
  verdad compartida. Toda escritura local es inmediata y toda tabla remota de
  usuario tiene `user_id` + RLS.
- **Unidades:** pesos en kg en base; conversión a lb solo al mostrar.
- **Ejecución:** T-003 aplicó 18→19, T-004 aplicó 19→20 y T-006 aplicó 20→21,
  todas con su código drift generado. T-006 añadió la única migración Supabase
  `20261123000000_spec022_custom_exercises_rest_sync.sql` (sin aplicar hosted) y
  la réplica local de personalizados, preferencias, timers e imágenes mediante
  seams inyectables. La validación real de RLS/Storage/hosted sigue pendiente.

## Relación con specs previas

Esquema fijado por las specs 001 (núcleo/sync), 005 (metas), 006 (medidas),
009 (fotos progreso), 010 (plantillas), 011 (health_metrics) y 013 (avatar,
drift v18). La 020 no cambia datos. La 021 permanece cerrada sin cambios de
esquema asociados a esta ampliación.

## Spec 022 — mapa de migraciones aprobado

| Tarea | drift | Supabase | Regla |
|---|---|---|---|
| T-001, sync existente | Sin cambio previsto | Sin migración prevista | Si el rojo exige SQL, se devuelve al planner para delimitar una única migración antes de aplicarla; no se improvisa ni se mezcla con T-006. |
| T-002, gráfico | Sin cambio | Sin migración | Solo cálculo/presentación. |
| T-003, descansos | **18→19** | Sin cambio remoto todavía | Crea preferencias locales finales y timers por `workout_exercise`; no encola columnas remotas inexistentes. Ejecuta `build_runner` en implementación. |
| T-004, personalizados | **19→20** | Sin cambio remoto todavía | Extiende `exercises` para filas custom/media; guardado offline. Ejecuta `build_runner`. |
| T-005, músculos | Reutiliza v19/v20 | Sin migración | Usa las columnas musculares creadas en v19; no añade otra versión. |
| T-006, sync nueva y Perfil | **20→21** | **Una migración** | Añade metadatos locales de sync y todo el contrato remoto en `20261123000000_spec022_custom_exercises_rest_sync.sql`. Ejecuta `build_runner`; no crea una segunda migración. |

La numeración drift es secuencial por dependencias T-003 → T-004 → T-006. Ninguna
tarea salta de versión ni modifica a mano `database.g.dart`.

## 1. Preferencias de catálogo — T-003/v19 y T-006/remoto

### Tabla local `exercise_preferences` (v19)

| Columna | Tipo | Regla |
|---|---|---|
| `id` | texto UUID | PK local; se conserva en remoto. |
| `local_user_id` | texto UUID | Obligatorio; propietario local. |
| `exercise_id` | texto | Referencia local a `exercises.id`; solo filas de catálogo. |
| `rest_seconds` | entero nullable | `NULL` o 15–300; preferencia de descanso de catálogo. |
| `target` | texto nullable | Parte del override muscular; los tres campos musculares son todos nulos o todos no nulos. |
| `muscle_group` | texto nullable | Derivado del primer secundario canónico u objetivo si no hay secundarios. |
| `secondary_muscles` | texto JSON nullable | Array JSON, incluido `[]` para override sin secundarios. |
| `created_at`, `updated_at` | `DateTime` | Auditoría local; `updated_at` cambia en cada mutación. |

Restricciones: PK `id` y `UNIQUE(local_user_id, exercise_id)`. Una fila sin
`rest_seconds` ni override muscular se elimina. La restauración muscular pone a
`NULL` únicamente `target`, `muscle_group` y `secondary_muscles`; conserva
`rest_seconds`. Si ello deja la fila vacía, borra la fila y encola su delete en
T-006.

En la migración 18→19 se copian únicamente los descansos de catálogo distintos de
90 que ya existan en `exercises.rest_seconds`, asociándolos al `local_user_id` del
perfil único. Desde v19, el descanso efectivo de catálogo es
`exercise_preferences.rest_seconds ?? 90`; la antigua columna queda como dato
legacy de migración y no se vuelve a escribir para catálogo. Los personalizados
usan directamente su propio `exercises.rest_seconds` desde v20.

### Tabla remota `public.exercise_preferences` (T-006)

Mismos campos de dominio, sustituyendo `local_user_id` por
`user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE`, más
`created_at/updated_at timestamptz NOT NULL DEFAULT now()`.

- `id uuid PRIMARY KEY`; `UNIQUE(user_id, exercise_id)`.
- `exercise_id text` no tiene FK remota: los IDs maestros viven en el asset.
- Checks para rango de descanso, consistencia de los tres campos musculares y JSON
  array de `secondary_muscles jsonb`.
- Índice `(user_id, exercise_id)`, trigger `set_updated_at` y RLS completa:
  select/insert/update/delete solo cuando `auth.uid() = user_id`.
- El payload usa `secondary_muscles` como array JSON, no como cadena con JSON
  escapado. Los nulos musculares y de descanso se conservan cuando representan
  restauración/borrado de preferencia.

## 2. Countdown por ejercicio — T-003/v19 y T-006/remoto

Se añaden a `workout_exercises`, no a `workouts`:

| Columna | Local/remoto | Regla |
|---|---|---|
| `rest_ends_at` | `DateTime` / `timestamptz`, nullable | Fin absoluto cuando corre o instante pasado cuando terminó. |
| `rest_paused_seconds` | entero nullable | Restante en pausa, `>= 0`. |

`rest_ends_at` y `rest_paused_seconds` no pueden ser no nulos a la vez. Idle/skip
usa ambos nulos; running usa solo `rest_ends_at`; paused usa solo
`rest_paused_seconds`; done conserva un `rest_ends_at` pasado. El tiempo restante
siempre se calcula contra `DateTime.now()`, nunca mediante decrementos de ticks.

Cada fila `workout_exercise` es un timer independiente. Los antiguos
`workouts.rest_ends_at/rest_paused_seconds` permanecen solo como fallback local
legacy: no se migran a un ejercicio arbitrario y desaparecen al terminar, saltarse
o comenzar un timer asociado. No se añaden al whitelist remoto.

T-003 implementa el modelo local sin encolar los nuevos campos. T-006 los añade a
Postgres con los mismos checks y al payload remoto de `workout_exercises`. Los
nulos se propagan al pausar/reanudar/saltar. El `rest_seconds` de `workout_sets`
continúa siendo planificación de serie y no se mezcla con este estado.

## 3. Personalizados locales — T-004/v20

La tabla local `exercises` sigue siendo la proyección común para catálogo y
personalizados. Se añaden:

| Columna | Tipo | Uso |
|---|---|---|
| `origin` | texto, default `catalog` | `catalog` o `custom`. |
| `local_user_id` | texto UUID nullable | `NULL` para catálogo compartido; obligatorio por check SQL para `custom`. |
| `image_storage_path` | texto nullable | Última/ruta prevista de Storage; nunca se confunde con `image_path` local. |
| `image_mime_type` | texto nullable | `image/jpeg`, `image/png` o `image/webp`. |
| `image_upload_status` | texto nullable | Custom: `none`, `pending_upload`, `uploaded`, `pending_delete`, siempre no nulo; catálogo: `NULL`. |
| `image_has_remote` | booleano nullable | Metadata solo local: distingue una primera subida pendiente (`false`) de un objeto remoto conocido (`true`), incluso durante un reemplazo; `NULL` en catálogo/legacy. |
| `updated_at` | `DateTime` nullable | Obligatorio para custom; `NULL` para filas maestras antiguas. |

Las columnas existentes se reutilizan así:

- `id = 'custom_<uuid>'`, evitando colisiones con los IDs del asset.
- `image_path` conserva asset path para catálogo y ruta absoluta del fichero local
  para custom. Nunca se envía esa ruta local a Postgres.
- `target`, `secondary_muscles`, `muscle_group`, `body_part`, `equipment` y
  `rest_seconds` contienen directamente los valores del custom.
- `gif_path` y `attribution` son `NULL` para custom; `created_at` se conserva.

El alta exige nombre, objetivo, equipo y parte del cuerpo recortados/no vacíos,
secundarios opcionales canónicos sin duplicados ni equivalencia con el objetivo y
descanso 15–300 s (90 al crear). `muscle_group` se deriva del primer secundario
canónico o del objetivo canónico si la lista está vacía. Como `cardiovascular system`
es un objetivo válido sin zona muscular, conserva ese mismo valor filtrable/no vacío y
fatiga, roles y mapa lo omiten sin inventar una región. Los helpers de canonicalización
aceptan tanto aliases como todos los valores ya canónicos reconocidos; el objetivo se
normaliza al vocabulario permitido y los desconocidos se rechazan. No hay borrado de
personalizados ni instrucciones custom en esta spec.

La búsqueda/paginación opera sobre la misma proyección con páginas de 50. El asset
nunca se reescribe al crear/editar un custom.

**Estado de implementación T-004 (2026-11-27):** la única migración 19→20, sus
checks e idempotencia y el generado v20 están implementados, incluida la metadata
local `image_has_remote`. Las pruebas de migración pasan 25/25 y, tras la iteración
correctora 2, la puerta completa no golden pasa 862/862 con `flutter analyze` sin
incidencias. La visibilidad limita customs al propietario; el descanso custom vive en
`exercises.rest_seconds` y las rutas locales no se añaden a payloads. Esta ejecución
fue **aprobada en revisión final**; T-005 también quedó aprobada el 2026-11-30. La
sincronización y Storage se activan únicamente en el encargo T-006, todavía no
implementado durante esta planificación.

La apertura también repara una **v20 intermedia real** creada por la primera
implementación, aunque `onUpgrade` no se ejecute porque `user_version` ya sea 20. La
comprobación en `beforeOpen` es no-op si la tabla todavía no existe o si columna y CHECK
ya son correctos. Añade `image_has_remote` cuando esa es la única estructura ausente;
si el CHECK de status es antiguo, reconstruye `exercises` preservando datos, referencias
y cola. Un custom legacy con `image_upload_status NULL` se conserva como `none` durante
esa reconstrucción, y cualquier NULL nuevo queda rechazado. Una base ya correcta no se
reconstruye en reaperturas. No se incrementa la versión ni se crea otra migración.

## 4. Personalizados remotos — T-006

### Tabla `public.custom_exercises`

| Columna | Tipo/regla |
|---|---|
| `id` | `text PRIMARY KEY`, formato `custom_<uuid>`. |
| `user_id` | `uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE`. |
| `name`, `body_part`, `equipment`, `target`, `muscle_group` | `text NOT NULL`, recortados por la app. |
| `secondary_muscles` | `jsonb NOT NULL DEFAULT '[]'`, array de strings. |
| `rest_seconds` | `integer NOT NULL DEFAULT 90`, check 15–300. |
| `image_path` | `text NULL`; canonical `<user_id>/<exerciseId>` cuando hay imagen remota. |
| `image_mime_type` | `text NULL`; mismo vocabulario MIME que local. |
| `client_updated_at` | `timestamptz NULL`, informativo. |
| `created_at`, `updated_at` | `timestamptz NOT NULL DEFAULT now()`; actualización por trigger del servidor. |

Índice `(user_id, name)`, trigger `set_updated_at` y RLS select/insert/update/
delete con `auth.uid() = user_id`. Aunque no se ofrece borrado custom en la UI,
delete queda protegido por la misma política. No se crea una tabla remota general
`exercises` ni se replica el catálogo maestro.

## 5. Imagen y Storage — T-004/local y T-006/remoto

- Bucket privado **`custom-exercise-images`**, límite **2 MiB** y MIME permitidos
  `image/jpeg`, `image/png`, `image/webp`.
- Clave canónica: **`<auth.uid()>/<exerciseId>`**, sin extensión obligatoria. El
  contenido y `image_mime_type` determinan el formato; reemplazar usa upsert en la
  misma clave.
- Políticas `TO authenticated` para select/insert/update/delete que exigen
  `bucket_id = 'custom-exercise-images'` y
  `(storage.foldername(name))[1] = auth.uid()::text`.
- Antes del claim, la ruta prevista puede usar `local_user_id`; al subir se deriva
  siempre del usuario Auth real y se reescribe `image_path`. Nunca se confía en un
  `user_id` del payload.
- `image_picker` se configura con compresión razonable (máximo 1600×1600, calidad
  85 cuando la plataforma la admita). Antes de reemplazar una imagen se comprueban
  tamaño/firma, se decodifica un frame real con las APIs Flutter/Dart existentes y se
  validan dimensiones positivas; RIFF WebP debe declarar su longitud exacta. Un
  archivo vacío, corrupto/truncado, MIME no soportado o >2 MiB se rechaza en español
  conservando borrador, selección e imagen anterior.
- `pending_upload`: el fichero local permanece disponible offline y la subida se
  reintenta. `uploaded`: la metadata remota apunta al objeto; si falta el fichero
  local se descarga bajo demanda. `pending_delete`: la UI ya muestra fallback y la
  metadata remota queda nula, pero se conserva la última clave hasta borrar el
  objeto con éxito. `none`: sin imagen ni operación.
- `image_has_remote` se fija a `true` al conocer un objeto `uploaded`/`pending_delete`
  y no se pierde al reemplazarlo por una nueva subida pendiente. Por tanto, retirar
  ese reemplazo conserva clave y `pending_delete`; retirar una primera imagen nunca
  subida vuelve a `none`, sin clave. Filas `uploaded`/`pending_delete` legacy sin el
  bit se tratan como remotas conocidas. El bit nunca se serializa a sync.
- Metadata y bytes son eventualmente consistentes: un cliente que aún no puede
  descargar el objeto muestra `ThumbFallback`, sin error de guardado ni atribución.
  Perfil no puede mostrar «Actualizado» mientras exista media pendiente.
- Quitar/reemplazar imagen no elimina el ejercicio ni su historial. El borrado del
  objeto usa la última clave remota conocida; un fallo deja `pending_delete` y no
  pierde la intención.
- **Control efectivo (D-181, §17):** la 022 no altera grants de tabla de
  `storage.objects`. `anon` conserva los grants de la plataforma, pero RLS es el
  control: no hay políticas anónimas de escritura y la lectura pública se limita a
  los buckets públicos de 014/GIFs. `has_table_privilege` no se usa como prueba de
  denegación.

## 6. Estado de sincronización — T-006/v21

Se añaden a `local_profiles`:

- `last_successful_sync_at DateTime NULL`: solo se actualiza tras claim válido,
  cola sin errores, media completa y descarga correcta.
- `sync_needs_attention boolean NOT NULL DEFAULT false`: se activa ante fallo de
  claim, dead-letter, descarga o Storage; se limpia tras un ciclo completamente
  correcto.

El estado de Perfil se deriva, no se persiste como texto independiente:

1. Sin sesión → «Sin cuenta».
2. Sesión con claim pendiente, cola/media pendiente y motor ocupado →
   «Sincronizando»; si no está ocupado → «Pendiente».
3. Dead-letter o `sync_needs_attention` → «Necesita atención».
4. Claim completo, cola vacía, sin media pendiente y descarga correcta →
   «Actualizado» con `last_successful_sync_at`.

Reintentar cambia cada `dead_letter` a `pending`, `attempts = 0` y
`next_attempt_at = now`, sin borrar payloads ni ficheros. Sin sesión no se consumen
intentos.

## 7. Whitelist, claim, descarga y conflictos

T-006 amplía `remoteColumns`:

- `custom_exercises`: columnas remotas anteriores, sin rutas locales ni estados de
  subida.
- `exercise_preferences`: columnas remotas de preferencia.
- `workout_exercises`: añade `rest_ends_at` y `rest_paused_seconds`.

Reglas especiales de payload:

- Los nulos que representan borrado de imagen, restauración muscular, ausencia de
  preferencia o transición de timer se conservan; no desaparecen por el filtro
  general de nulos.
- `secondary_muscles` viaja como array `jsonb`; fechas en ISO-8601; `created_at` y
  `updated_at` los asigna el servidor.
- `custom_exercises.image_path` se recalcula con el Auth UID. No se aceptan
  `origin`, `local_user_id`, `image_upload_status`, `image_has_remote` ni
  `image_storage_path` remoto.

La migración reemplaza `claim_local_data` preservando todas las reasignaciones
vigentes y añade `custom_exercises` y `exercise_preferences`. En una colisión de
preferencia `(user_id, exercise_id)` se resuelve de forma determinista por el
`updated_at` del servidor más reciente, sin violar unicidad ni dejar el claim a
medio completar. El perfil local solo fija `auth_user_id` tras éxito completo.

Descarga:

1. T-001 deja caracterizada/reparada la sincronización base sin presumir causa.
2. T-006 incorpora `custom_exercises` y `exercise_preferences` antes de resolver
   referencias de rutinas/workouts, y después los timers de `workout_exercises`.
3. Una fila remota no reemplaza una fila local con mutación pendiente/dead-letter
   para la misma entidad. Tras subir y confirmar, se acepta la versión del servidor.
4. Sin mutación local pendiente, Supabase gana; el servidor ordena escrituras
   concurrentes con `updated_at`. No se comparan relojes de dispositivos.
5. La réplica ocurre en arranque/login, tras escrituras, reanudación y ciclo de 30 s;
   no se añaden canales realtime ni dependencias.

La creación de un custom se encola antes de permitir referencias nuevas a él. La
cola existente conserva FIFO; los nuevos descargables resuelven custom/preferencias
antes de hidratar sus referencias. Un fallo de imagen no impide sincronizar los
datos del ejercicio, pero mantiene el estado global pendiente/de atención.

## 8. Restauración y compatibilidad

- La fuente maestra muscular es `assets/exercises.json` con
  `kCatalogMusclePatches` aplicado de forma idempotente. No se usa una fila local
  ya editada ni una versión remota custom como origen.
- Restaurar catálogo no modifica `exercises.target/secondary_muscles/muscle_group`
  maestros: elimina solo el override efectivo de `exercise_preferences`.
- Las migraciones conservan workouts, rutinas, series, historial, imágenes previas,
  descansos y asset. `custom_<uuid>` mantiene resolubles las referencias por texto.
- Toda operación funciona sin cuenta/red. RLS/Storage se prueban con dos usuarios;
  offline se prueba con Supabase ausente y errores inyectados.

## 9. Puerta de implementación

Cada tarea que toque drift ejecuta el comando aprobado de `build_runner` y tests de
upgrade. T-006 revisa SQL/RLS/Storage antes de aplicar su única migración. Al
terminar cada tarea: `flutter test --exclude-tags golden` completa en verde y
`flutter analyze` sin incidencias, sin modificar PNG, añadir dependencias ni hacer
commits/push nuevos sin permiso. Las únicas excepciones son D-119, para conservar en
T-001 el commit ya existente/publicado
`9d62bac3966bfbab78e8fb0e1f1a53c6fd7c07fd`; D-135, para conservar en T-004 el
commit/push ya existente `9c2ec8a2c6f019177996658009d85a7260e098eb`; y D-139, para
conservar en T-005 el commit/push ya existente
`ccdaf2637c188ed0be677136c24c8f38bebd1f76`. Ninguna se extiende a otro hash ni
autoriza nuevas operaciones Git o reescritura de historial. La migración Supabase de
T-006 se redacta/revisa localmente, pero no se aplica a un proyecto hosted sin
autorización, credenciales y evidencia explícitas.

## 10. Estado de implementación T-006 — iteración correctora 1 (pendiente de revisión)

- **Drift 20→21 (una sola migración, sin v22):** `local_profiles` añade
  `last_successful_sync_at` nullable, `sync_needs_attention` no nulo/default
  false y `adoption_auth_user_id` nullable (marca durable de adopción por
  identidad/réplica). `schemaVersion = 21`; `from < 21` usa guardas
  idempotentes; se conserva `_repairIntermediateV20Schema` en `beforeOpen`.
  Dos generaciones de `dart run build_runner build --delete-conflicting-outputs`
  (entrega inicial 209 outputs; iteración correctora 1 213 outputs, 58 s),
  ambas con salida 0; el generado nunca se editó a mano. Las migraciones
  19→20→21, 20→21 y v20 intermedia→21 están cubiertas.
- **SQL única redactada y corregida:** `custom_exercises`,
  `exercise_preferences`, los dos timers de `workout_exercises`,
  checks/índices/triggers/`set_updated_at`, RLS `TO authenticated` con
  `USING`/`WITH CHECK`, GRANT mínimos explícitos y revocación a `anon`,
  bucket privado `custom-exercise-images` con cuatro policies por carpeta Auth
  y `claim_local_data` completo con colisión de preferencia determinista por
  `updated_at`. PostgreSQL **no admite subconsultas en CHECK**: la validación
  de `secondary_muscles` (array de strings, sin duplicados canónicos ni
  equivalencia con el objetivo) se mueve a
  `public.spec022_muscle_array_valid(jsonb, text)` `IMMUTABLE STRICT`, y los
  CHECK solo la invocan. **No aplicada a Supabase hosted**; sin CLI, `psql`
  ni stack local desechable en el entorno.
- **Sincronización local con seams inyectables:** ciclo serializado D-141
  (claim/adopción → push FIFO por entidad → media custom + fotos → pull
  atómico paginado → derivados/estado). El motor persiste `auth_user_id` tras
  el RPC, resetea fecha/atención/adopción al cambiar de cuenta, prioriza
  «Sincronizando» durante un ciclo sano y solo fija `last_successful_sync_at`
  tras cola+media+fotos+pull completos. `last_successful_sync_at` no es cursor.
- **Adopción única:** `adoptPreSyncData` fija `adoption_auth_user_id` en la
  misma transacción que los items de outbox; no se repite tras el ack ni cada
  30 s, se re-deriva al cambiar de cuenta y no revierte un remoto más nuevo.
- **Hidratación completa:** `DefaultHydrationSink` reconstruye perfiles,
  customs, preferencias, rutinas+hijos, workouts+items+sets, metas, medidas y
  fotos en orden referencial, convirtiendo `user_id` remoto al
  `local_user_id` local, respetando FK/timestamps/`upload_status` y con recheck
  transaccional de pending/dead-letter. Las ausencias solo se reconcilian con
  TODOS los snapshots completos, en orden hijo→padre. La descarga de imagen
  está conectada tras el pull (`imageHydrator`): bytes reales o ThumbFallback;
  replace/remove remoto desvincula la referencia local sin borrar archivos aún
  necesarios ni perder pending local.
- **Paginación:** el gateway real ordena por PK (`id`, o `date` en
  `body_metrics`) antes de `range`; el motor descarga todos los snapshots
  antes de hidratar/borrar y rechaza claves duplicadas entre páginas.
- **Fotos de progreso:** `PhotoRepository.uploadPending()` devuelve
  `PhotoCycleResult` y propaga el fallo reintentable; el ciclo lo ejecuta
  antes de fijar la fecha y `sync_state` cuenta `upload_status != 'uploaded'`.
- **Media y concurrencia:** `_upload` verifica fila + contenido del archivo
  contra los bytes efectivamente subidos; si B editó durante el vuelo conserva
  `pending_upload` para B sin marcar `uploaded` ni encolar metadata confirmada.
- **Límite de evidencia:** SQL estático, fakes, dos `AppDatabase` y archivos
  temporales no equivalen a RLS/Storage/sintaxis PostgreSQL ejecutada ni a
  despliegue hosted (D-144). No se ejecutó `supabase`/`psql` (no instalados)
  ni ningún comando linked/hosted. La semántica del validador SQL se simula en
  Dart y se revisa estáticamente; no se afirma ejecución en Postgres.

## 11. Iteración correctora 2 — 2026-12-01 (pendiente de revisión)

- **Sin cambio de esquema:** `schemaVersion` sigue en **21**; `tables/*.dart` y
  `database.g.dart` están byte a byte idénticos al manifiesto de la iteración 1,
  por lo que **no se ejecutó `build_runner`**. Se conserva la única migración
  `20261123000000_spec022_custom_exercises_rest_sync.sql` sin aplicar a hosted.
- **Apertura de v21 intermedia:** `beforeOpen` ejecuta, además de la reparación
  v20, `_repairIntermediateV21Schema()`: añade `local_profiles.adoption_auth_user_id`
  si falta con `PRAGMA user_version=21`, sin bajar versión, sin v22, con no-op en
  reaperturas y con guarda cuando la tabla aún no existe (esquemas legacy que se
  reconstruyen completos).
- **Perfil:** `_hydrateProfile` aplica `unconfirmedKeys('profiles')` y recheck
  transaccional; un snapshot viejo no pisa `display_name`, `unit_system`, `sex`,
  `height_cm` ni `avatar_url` mientras exista pending/backoff/dead_letter.
- **Adopción y reconciliación:** `adoptPreSyncData` adopta también rutinas+hijos,
  workouts+items+sets, metas, medidas y fotos pre-T-006 sin outbox, en orden
  referencial, con payload ISO/JSON/bool y marca atómica; excluye entidades con
  mutación sin confirmar. `reconcileAbsences(keys, userId)` solo borra si la
  identidad coincide (`adoption_auth_user_id`/`auth_user_id`) y la fila pertenece
  al propietario local (filtro `local_user_id` o JOIN con el padre): un snapshot
  de B nunca borra datos de A.
- **Media:** el replace remoto con la MISMA clave Storage se detecta por
  `updated_at` más nuevo que la revisión hidratada; se invalida `image_path` y se
  descargan los bytes nuevos. Las fotos hidratadas resuelven y persisten una ruta
  local real (`hydrateRemotePhoto`, `ensureLocal`, `ensureLocalPhoto`,
  `photoHydrator`); un fallo de descarga deja fallback explícito y bloquea
  «Actualizado».
- **Identidad A→B:** el motor usa `adoption_auth_user_id` como identidad
  persistente del último ciclo, porque `AuthService` escribe `auth_user_id = B`
  antes de `runCycle`; resetea fecha, atención y adopción sin destruir datos de A.
- **Fechas:** `civilDateSeconds` interpreta `DATE` (`body_metrics.date`,
  `progress_photos.date`) como medianoche **local** sin conversión UTC;
  `instantSeconds` conserva el offset de `created_at`/`updated_at`. La clave de
  `body_metrics` y el reconcile usan la misma conversión, sin duplicados.
- **Verificación (iteración 2, recuento corregido en iteración 3):** 335/335
  dirigidas; puerta `flutter test --exclude-tags golden` **salida 0**, 85 suites,
  `testStart=testDone=1149` **eventos del runner**, **135 ocultos**, **1014
  pruebas reales/visibles**, 0 errores; `flutter analyze` 0; formato y
  `git diff --check` limpios; lock/PNG/MapLibre/HEAD intactos.
- **Entorno:** el rollover de fecha Nov 30 → Dic 1 y la desaparición de la capa RW
  del unionfs del SDK se repararon con un hardening de harness determinista en
  `train_view_test.dart` (sin cambiar aserciones) y `flutter pub get` (lock
  intacto). No son cambios de producción ni de dependencias.
- **Límite hosted (D-144):** RLS/Storage reales, sintaxis PostgreSQL ejecutada y
  despliegue continúan sin verificar; sin CLI/`psql` ni stack local. T-006 sigue
  **IMPLEMENTADA — PENDIENTE DE REVISIÓN INDEPENDIENTE**.

## 12. Iteración correctora 3 — 2026-12-01 (última del ciclo, pendiente de revisión)

- **Sin cambio de esquema:** `schemaVersion = 21`; `tables/*.dart` y
  `database.g.dart` intactos, **sin `build_runner`**. Única SQL remota sin
  aplicar a hosted. Sin cursores, tombstones ni versiones nuevas.
- **Adopción remote-aware (D-165, histórica; comparación superada por D-169 en §13):** `AdoptionPrefetch` lee, ANTES de encolar/
  empujar, los snapshots remotos de las 9 tablas de adopción legacy y los indexa
  por `syncEntityKey`. `localWinsAdoption` compara `updated_at` local (segundos
  drift) con `updated_at`/`client_updated_at` remoto (ISO → `instantSeconds`):
  remoto ausente → adopta; remoto con revisión igual/nueva → conserva el
  servidor (lo hidratará el pull); local efectivamente más nuevo → adopta y
  sube. El prefetch SÓLO LEE: no hidrata, no reconcilia, no toca pendientes ni
  autoriza fases posteriores. Un fallo de prefetch aborta el ciclo antes del
  push y de la marca durable (`adoption_auth_user_id`), con atención y sin
  pérdida. `claim → adopción → push → media → pull` se mantiene conceptualmente.
- **Foto descubierta en pull:** `PhotoHydrationException` (desde
  `DefaultHydrationSink` cuando `photoHydrator` no resuelve bytes) invalida el
  pull: sin fecha, sin «Actualizado», con atención. `sync_state.refresh` cuenta
  también las fotos `uploaded` con `path` vacío como media pendiente;
  `hydrateRemotePhoto` es idempotente (reutiliza un archivo válido ya resuelto)
  y `uploadPending` reintenta en el ciclo siguiente sin subir la foto remota
  como si fuera nueva.
- **Race download→edición local:** `hydrateImage` captura identidad de fila y
  huella del archivo local antes del `await` de descarga y las rechequea en
  transacción (incluido `unconfirmedKeys` de `custom_exercises`). Si B editó
  durante el vuelo, no se marca `uploaded` con A ni se desvincula B: se
  conserva `pending_upload`/outbox y se limpia el temporal. `_writeImage`
  usa `.tmp` + `rename` con destino único por contenido, sin sobrescribir
  bytes de B ni borrar originales.
- **Recuento verificado:** `testStart`/`testDone` son EVENTOS del runner, no
  pruebas reales. Iteración 1: 1133 eventos, 134 ocultos, **999 reales**.
  Iteración 2: 1149 eventos, 135 ocultos, **1014 reales** (no 1149).
  Iteración 3: 1158 eventos, 86 suites, 136 ocultos, **1022 pruebas
  reales/visibles** (1014 + 8 regresiones nuevas), 0 errores, salida 0.
- **Verificación:** 355/355 dirigidas (24 suites), puerta completa salida 0,
  `flutter analyze` 0, formato/diff-check limpios, lock/PNG/MapLibre/HEAD
  intactos, sin operaciones Git de escritura. **Límite hosted (D-144):** sin
  CLI/`psql` ni stack local; RLS/Storage/sintaxis PostgreSQL ejecutada y
  despliegue continúan sin verificar.

## 13. Corrección adicional autorizada — D-169/D-170 (IMPLEMENTADA en §14)

La autorización «si termina» limita el trabajo a dos bloqueantes, con
**`opencode-go/hy4`**. T-006 está **IMPLEMENTADA — CORRECCIÓN FINAL
(ITERACIÓN 5) — PENDIENTE DE REVISIÓN INDEPENDIENTE**, no aprobada. No hay
preguntas de producto ni cambios de schemaVersion, SQL, dependencias,
cursores/tombstones o hosted. La corrección adicional está en §14 y la revisión
final en §15.

### D-169 — Regla de adopción legacy sin relojes

D-165 queda superada **solo** en `localWinsAdoption`/comparación de timestamps. En las
nueve tablas de `legacyAdoptionColumns` que usan esa rama, para filas legacy sin
pending/dead-letter explícito:

| Prefetch por identidad | Acción aprobada |
|---|---|
| Remoto existente | Supabase prevalece sin comparar `updated_at`/`client_updated_at`: no upsert de adopción; el pull hidrata remoto. Solo un `adopt_*` previo no confirmado puede retirarse como intención de adopción. |
| Remoto ausente | Conservar/crear un único `adopt_*` local, idempotente y en orden referencial. |
| Pending/dead-letter explícito | No es adopción legacy: no descartar ni reemplazar; mantener outbox/recheck y proteger en pull, incluso si nace durante prefetch. |
| Prefetch fallido/incompleto | Abortar antes de encolar/push y antes de `adoption_auth_user_id`; atención, datos intactos y sin nueva fecha. |

Esto no cambia profiles/customs/preferencias ni otras áreas. Pruebas mínimas: local
adelantado días/remoto atrasado días y viceversa con remoto existente; remoto ausente;
pending/dead-letter; segundo dispositivo; prefetch fallido. El histórico caso «local
más nuevo gana» deja de ser contrato.

### D-170 — Bytes de imagen custom exigidos por el ciclo

- Si una imagen remota esperada no tiene hydrator o la descarga, validación o escritura
  no produce un archivo local válido, la hidratación lanza un fallo explícito equivalente
  a `PhotoHydrationException`. El pull falla y activa atención; no se fija/renueva
  `last_successful_sync_at`. Una fecha previa es solo histórica, no Actualizado.
- `sync_state.refresh` cuenta como pendiente un custom `uploaded` con imagen remota y
  ruta nula, archivo ausente/ilegible o bytes que no pasan el validador real, aunque
  `image_path` exista. No se crea un estado SQL nuevo ni alta/upload/outbox. Metadata y
  clave remota se conservan; offline sin bytes válidos muestra `ThumbFallback`.
- El siguiente pull repite la misma descarga con escritura atómica e idempotencia: una
  fila, un archivo válido, sin alta/upload/duplicados. Solo un ciclo completo posterior
  fija fecha y limpia atención. La cancelación A→B no confirma A: se conservan
  B/pending/outbox/bytes y se evalúa el estado actual.
- Pruebas mínimas equivalentes a fotos: fallo descubierto en pull→sin fecha/atención/
  media pendiente/metadata+fallback; siguiente ciclo con bytes válidos→fecha y atención
  limpia; idempotencia; path corrupto; race A→B y fallback offline.

Estas reglas refinan la protección ya aprobada de fuente de verdad, pending y ciclo
completo. No autorizan producción, tests completos, Git ni cambios remotos desde la
planificación.

## 14. Iteración correctora 4 — D-169/D-170 aplicados (2026-12-01)

- **Sin cambio de esquema ni de contrato remoto:** `schemaVersion = 21`,
  `tables/*.dart` y `database.g.dart` byte a byte idénticos al manifiesto de la
  iteración 1, **sin `build_runner`**. Única SQL `spec022` sin aplicar a hosted.
  Sin cursores, tombstones, versiones nuevas, altas/uploads/outbox nuevos ni
  estados SQL nuevos.
- **D-169 — adopción por presencia, sin relojes:** se elimina `localWinsAdoption`
  y toda comparación `updated_at`/`client_updated_at` de las 9 tablas
  `legacyAdoptionColumns`. `adoptPreSyncData` valida que el prefetch devolvió las
  9 tablas (si falta alguna → `StateError` antes de abrir la transacción) y decide
  con `remoteRows[key] != null`: identidad remota existente → 0 upsert de adopción,
  el pull hidrata; ausente → único `adopt_*` idempotente en orden referencial.
  `_pendingItemsByKey` + `_retireAdoptionIntent` separan la mutación del usuario
  (pending/dead-letter, incluso nacida durante el prefetch) de la intención de
  adopción: aquélla no se adopta, no se borra/reemplaza su outbox y el sink no
  hidrata encima (recheck transaccional con `unconfirmedKeys`); el `adopt_*` no
  confirmado se retira solo si el remoto ya existe y sigue pendiente/upsert.
  Prefetch fallido o incompleto → aborta antes de encolar/push, antes de fijar
  `adoption_auth_user_id` y antes de cualquier fecha, con datos intactos y
  atención. Permanecen el prefetch y el aborto seguro de D-165.
- **D-170 — bytes custom obligatorios:** en la iteración 4 se expuso una primera
  etapa de delimitadores que D-171 deja sin uso por insuficiente; el criterio
  vigente es `validateCustomImageBytes` completo, incluido el codec.
  `hydrateImage` devuelve
  `ImageHydrationResult {resolved, cancelled, failed}`: fallo de descarga,
  validación o persistencia → `failed`; edición local durante el vuelo →
  `cancelled` (no acredita A, conserva B/`pending_upload`/outbox/bytes). El sink
  añade `CustomImageHydrationException` (equivalente a `PhotoHydrationException`)
  y, tras `resolved`, verifica que la fila siga apuntando a la misma clave remota,
  esté `uploaded` y tenga un archivo existente cuyos bytes superen el validador;
  `cancelled` y una intención local `pending_upload`/`pending_delete`/outbox se
  omiten sin contarse como fallo. `sync_state.refresh` cuenta como media pendiente
  el custom `uploaded` con clave remota y ruta nula, archivo ausente/ilegible o
  bytes corruptos. Sin fecha ni «Actualizado»; metadata/clave y `ThumbFallback`
  conservados (offline). El siguiente pull reintenta el mismo objeto con escritura
  `.tmp`+`rename` de destino único por contenido: una fila, un archivo, sin
  upload/duplicados. Solo el ciclo completo fija fecha y limpia atención.
- **Contrato sustituido sin relajar:** el antiguo caso «local más nuevo gana» de
  `t006_iter3_test.dart` pasa a exigir 0 upsert y remoto hidratado con cualquier
  skew; `t006_consumers_test.dart` inyecta bytes válidos y afirma ruta real.
- **Recuento verificado (D-168):** iteración 1 = 1133 eventos/134 ocultos/**999
  reales**; iteración 2 = 1149/135/**1014**; iteración 3 = 1158/136/**1022**;
  iteración 4 = **1170 eventos, 87 suites, 137 ocultos, 1033 pruebas
  reales/visibles** (1022 + 11 regresiones + 1 `loading` oculto), 0 errores,
  salida 0. Rojo→verde de `t006_iter4_test.dart`: **5 verdes / 6 rojos → 11/11**.
- **Verificación:** lote dirigido/adyacente 21 suites **240/240**; puerta
  `flutter test --exclude-tags golden --reporter json` **salida 0**,
  `done.success=true`, 0 errores/0 fallos/0 skips; `flutter analyze` **0**;
  `dart format --output=none --set-exit-if-changed` **0 cambios** sobre los 9
  Dart modificados; `git diff --check` limpio. `pubspec.lock` `f3f5f644…`, 34/34
  PNG (3 artefactos de fallo golden restaurados byte a byte), MapLibre
  `3e86601b…`, HEAD `ccdaf2637c188ed0be677136c24c8f38bebd1f76` intactos; sin
  staged ni operaciones Git de escritura.
- **Límite hosted (D-144):** sin Supabase CLI, `psql` ni stack local; RLS/Storage
  reales, sintaxis PostgreSQL ejecutada y despliegue continúan sin verificar.
  T-006 queda **IMPLEMENTADA — ITERACIÓN CORRECTORA 4 — PENDIENTE DE REVISIÓN
  INDEPENDIENTE**, sin autoaprobación ni cierre de spec.

## 15. Corrección final — validador real y refresh asíncrono (2026-12-01)

- **D-171 — validación completa en ambos boundaries:** se elimina
  `hasValidCustomImageSignature`, que sólo comprobaba delimitadores y aceptaba
  JPEG6B SOI/EOI, PNG sin IDAT y PNG con CRC inválido. `DefaultHydrationSink` y
  `SyncStatusNotifier` reciben `ImageBytesValidator` con defecto
  `validateCustomImageBytes`, es decir, la misma validación de T004/D131 con
  `ui.instantiateImageCodec`. La primera etapa de formato permanece dentro del
  validador real, pero nunca es suficiente por sí sola. Un archivo ausente,
  ilegible, arbitrario o no decodificable produce media pendiente en refresh y
  `CustomImageHydrationException` en el pull; no hay fecha ni «Actualizado».
- **D-172 — I/O sin bloqueo y anti-solape:** `SyncStatusNotifier.refresh` usa
  `readImageBytes` y `await imageBytesValidator`; cualquier error se trata como
  pendiente. `_refreshInFlight` hace que los refrescos concurrentes esperen el
  mismo cálculo, sin repetir lectura, validación ni notificación. Al completarse,
  una llamada posterior vuelve a evaluar la base de datos. Las funciones reales
  son el comportamiento por defecto; sólo el test widget con fake-async inyecta
  dobles de lectura/validación, mientras las regresiones usan el validador real.
- **Cobertura:** `t006_iter5_test.dart` reutiliza los casos exactos de
  `custom_exercise_draft_test.dart:210-257` (JPEG6B, PNG sin IDAT, PNG CRC
  inválido, WebP sin payload), bytes arbitrarios y válidos reales. Comprueba
  refresh, sink y ciclo completo con reintento convergente, además de espera del
  validador, error asíncrono y anti-solape. Rojo inicial **7 verdes / 8 rojos**;
  verde final **17/17**.
- **Verificación:** lote dirigido/adyacente de **27 suites, 351/351**; puerta
  `flutter test --exclude-tags golden --reporter json` **salida 0**,
  `done.success=true`, **88 suites**, `testStart=testDone=1188`, **138 ocultos**,
  **1050 pruebas reales/visibles**, 0 errores/0 fallos/0 skips; `flutter analyze`
  **0**; formato de 6 Dart **0 cambios**; `git diff --check` limpio. Sin cambios
  de `schemaVersion=21`, tablas, `database.g.dart` ni `build_runner`; una SQL
  `spec022` sin hosted, lock `f3f5f644…`, 34/34 PNG y MapLibre intactos.
- **Recuento (D-168):** iteración 1 = 1133/134/**999**; iteración 2 =
  1149/135/**1014**; iteración 3 = 1158/136/**1022**; iteración 4 =
  1170/137/**1033**; iteración 5 = **1188/138/1050**.
- **Límite hosted (D-144):** sin Supabase CLI/`psql` ni stack local; RLS/Storage
  reales, sintaxis PostgreSQL ejecutada y despliegue siguen sin verificar.
  T-006 queda **IMPLEMENTADA — ITERACIÓN FINAL 5 — PENDIENTE DE REVISIÓN
  INDEPENDIENTE**, sin autoaprobación ni cierre de spec.

## 16. Aprobación final T-006 y cierre de la spec 022 (2026-12-01)

- **Revisión independiente:** **APROBADO** para T-006 iter5, sin hallazgos
  bloqueantes/mayores/menores. Confirmó validador real T004 en sink/refresh, async
  anti-solape, D-169/D-170 y **1050=1188−138**. **T-001…T-006 APROBADAS**;
  `tarea_actual: ninguna/spec022 cerrada`.
- **Alcance cerrado:** spec **completada funcional y técnicamente en alcance local/
  seams**, por revisión independiente y no autoaprobación. Se conservan iteraciones y
  D-140…D-172, sin decisiones/preguntas nuevas.
- **Evidencia:** tests/analyze declarados, no reejecutados por el revisor y `/tmp`
  inaccesible. HEAD/origin `ccdaf2637c188ed0be677136c24c8f38bebd1f76` sin cambios.
- **Pendiente antes de producción:** despliegue y validación hosted de
  `20261123000000_spec022_custom_exercises_rest_sync.sql`, RLS y Storage, por falta de
  entorno/autorización (D-144). La migración sigue **sin aplicar** y no se afirma
  production readiness.
- **Fuera del cierre:** observación chart textScaler diferida; MapLibre investigación
  independiente, no implementación. Registro documental sin código/tests/MapLibre/
  pubspec/PNG, suite, Git ni hosted.

## 17. Enmienda D-181 — grants de tabla vs acceso efectivo en Storage (2026-12-02)

- **Estado:** **IMPLEMENTADA LOCAL, PENDIENTE DE REVISIÓN**. Sustituye a
  D-179/D-180, que quedan como registro histórico.
- **Decisión:** la 022 elimina `SET ROLE supabase_storage_admin`,
  `REVOKE ALL ON TABLE storage.objects FROM anon`, `RESET ROLE` y el
  `GRANT SELECT, INSERT, UPDATE, DELETE ... TO authenticated`. Conserva bucket,
  cuatro policies, tablas, claim y el resto. 022 = **52 sentencias**, SHA-256
  `c7ac9cf78a8d013e2c4ad9a22d510287932263df9e32444fcebf7ac61cfc7a7b`; 014 sigue en 6.
- **Grants reales:** `storage.objects` pertenece a `supabase_storage_admin`;
  `anon=arwd` y `authenticated=arwd` tienen ese grantor. `authenticated` ya dispone de
  lo necesario para upload/upsert; el `GRANT` de la 022 era redundante. `anon` conserva
  SELECT/INSERT/UPDATE/DELETE de tabla.
- **Control efectivo:** RLS sobre `storage.objects`. `anon` no tiene políticas de
  INSERT/UPDATE/DELETE; `custom-exercise-images` no tiene política anónima de lectura;
  `profile-photos` (014) mantiene su política pública de SELECT y se verifica que
  `exercise-media` (GIFs) sea público. La diferencia es deliberada: **tener un grant no
  equivale a poder acceder a filas**; RLS filtra. `has_table_privilege` no demuestra
  denegación mientras el grant exista.
- **Verificación:** `preflight` bloquea si `storage.objects` no tiene RLS o si existe
  una política permisiva `anon`/`public` de escritura. `verify` repite esas
  comprobaciones, comprueba la política pública de 014, mide como rol `anon` que el
  bucket privado devuelve 0 filas y hace `GET` público a muestras de
  `profile-photos`/`exercise-media` (200). Sin `service_role` para medir RLS.
- **Riesgo aceptado R-022-02:** `anon` conserva grants de tabla; una política futura
  permisiva `TO anon/public` de escritura abriría escritura anónima. Se acepta con los
  checks anteriores; si RLS no está habilitado, la estrategia no es válida y se aborta.
