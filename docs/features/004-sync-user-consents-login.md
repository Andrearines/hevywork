# F-04 — Sincronización fiable y recuperación del outbox

**Estado:** US-001 [x] COMPLETADA (2026-12-28); US-002 [x] COMPLETADA (2026-12-29); US-003 [x] COMPLETADA (2026-12-29); US-004 [x] COMPLETADA (2026-12-29); US-005 [x] COMPLETADA (2026-12-29); US-006 [x] COMPLETADA (2026-12-30); US-007 [x] COMPLETADA (2026-12-30).  
**Alcance:** US-001 impide generar nuevas adopciones legacy inválidas; US-002 elimina las intenciones inválidas que ya quedaron persistidas en `sync_queue`; US-003 ordena el push padre→hijo para evitar violaciones de FK por desempates aleatorios; US-004 evita que una foto remota huérfana (metadata sin objeto en Storage) bloquee la hidratación y el ciclo completo; US-005 impide empujar hijos cuyo padre siga sin confirmar o haya sido borrado localmente, y limpia del outbox local los upserts obsoletos para que la cola no entre en un bucle de violaciones de FK; US-006 autocura los hijos cuyo padre no está en cola: purga del outbox local los upserts cuyo padre falta también en local, bloquea sin consumir intentos los que tienen padre local pero no encolado, y purga en el mismo ciclo los que el remoto rechaza con FK 23503 cuando el padre no existe localmente (con backoff normal si el padre local existe). Se conserva F-04 porque las seis historias corrigen el mismo outbox, la hidratación y el ciclo de sincronización, sin crear una funcionalidad de producto nueva. Sin dependencias, migraciones de esquema ni cambios de UI. US-007 corrige dos regresiones detectadas en uso real: el desmontaje/recreación de `MainNavigator` por emisiones duplicadas de `localUserIdProvider` al escribir `local_profiles`, y el bloqueo permanente de hijos con padre ya sincronizado o con cadena local rota introducido por US-006; mantiene F-04 y no toca UI (salvo el estado interno de `OnboardingGate`), esquema ni dependencias.  
**Fuera de alcance de US-003:** hidratación o descarga de `user_consents`; cambios en `syncEntityKey`, `remoteColumns`, `syncEntityOrder`, `syncEntityRank`, `buildRemoteRow`, adopción, hidratación, `processQueue`, `runCycle`, `retryDeadLetters`, repositorios/providers, esquemas y datos remotos. La incidencia de `progress_photos` queda registrada al final, sin tareas en esta historia.

## Diagnóstico confirmado y decisión de US-001

`user_consents` es una tabla nueva de la spec 023, pero se añadió por error a `legacyAdoptionColumns`. La adopción legacy serializa sus columnas locales con `consent_key`, mientras que el contrato remoto y el outbox propio usan `consent_id`. Al calcular la identidad se obtiene `null`, se genera una intención `adopt_*user_consents*` inválida y el push termina lanzando `StateError('El payload de user_consents no trae consent_id')`. Los reintentos pueden terminar en dead letter, activar `syncNeedsAttention` y mostrar el error de sincronización al iniciar sesión.

La corrección aprobada es eliminar únicamente la entrada `user_consents` de `legacyAdoptionColumns`. Los consentimientos nuevos ya se escriben y encolan correctamente mediante `UserConsentRepository.grant/revoke` y `SyncEngine.enqueueLocalMutation`; no necesitan adopción legacy.

## Plan técnico breve de US-001

- Conservar la arquitectura actual de outbox: la adopción legacy queda limitada a las nueve tablas anteriores a `user_consents`, y los consentimientos siguen usando su mutación outbox habitual.
- Hacer un cambio quirúrgico en `lib/data/sync/sync_outbox.dart`; no convertir el fix en una refactorización del motor de sincronización.
- Añadir regresión de comportamiento en la suite existente `test/t006_sync_cycle_test.dart`, reutilizando su base en memoria, `FakeBackend`, `SyncEngine` y ciclo real. Sembrar C-01/C-02 mediante la composición real del repositorio con outbox, no insertando pushes remotos ficticios.
- Complementar el comportamiento con una aserción contractual directa de que `legacyAdoptionColumns` no contiene `user_consents`, para que la entrada defectuosa no pueda reintroducirse silenciosamente.

## US-001 — Inicio de sesión sin adopción legacy inválida de consentimientos [x]

**Como** usuario con consentimientos locales que inicia sesión,  
**quiero** que esos consentimientos se sincronicen únicamente mediante su outbox y no mediante la adopción legacy,  
**para** completar la sincronización sin el falso estado «Necesita atención» ni errores por un `consent_id` ausente.

### Usabilidad inmediata

Al iniciar sesión con C-01/C-02 concedidos localmente y un backend disponible, el ciclo puede terminar en `SyncStatus.upToDate`, sin `syncNeedsAttention` ni dead letters causados por la adopción de consentimientos. Los dos consentimientos se suben con su `consent_id` y el `user_id` autenticado. No se modifica ninguna pantalla ni se añade descarga de consentimientos desde otros dispositivos.

## Tareas

### T-001 — Excluir consentimientos de la adopción legacy [x]

Eliminar el bloque `user_consents` de `legacyAdoptionColumns` en `lib/data/sync/sync_outbox.dart`. Conservar intactas las otras nueve entradas y todo el comportamiento de serialización, orden referencial, claves remotas, reintentos y outbox propio. No añadir comentarios ni código defensivo alternativo.

### T-002 — Regresión de adopción y ciclo de login [x]

Ampliar `test/t006_sync_cycle_test.dart` sin cambiar las aserciones existentes:

1. Sembrar C-01 y C-02 con `UserConsentRepository.grant`, conectado al outbox del motor mediante la composición existente (`createConsentRepositoryWithSync` o el mismo adapter usado por `consent_providers.dart`). Comprobar en la fase de adopción que no aparece ningún item cuyo id sea `adopt_*user_consents*`; las mutaciones propias conservan `consent_id` C-01/C-02. Incluir la guarda directa `legacyAdoptionColumns` no contiene `user_consents`.
2. En un ciclo completo con sesión y backend fake disponible, ejecutar `runCycle` con esos consentimientos pendientes. Verificar estado `SyncStatus.upToDate`, perfil con `syncNeedsAttention == false`, ausencia de items pendientes/dead letter de este flujo y exactamente dos pushes de `user_consents`, con identidades C-01/C-02 y `user_id == authUid`.

El caso de ciclo debe fallar si se restaura temporalmente la entrada rota; la guarda contractual debe fallar de inmediato ante esa misma mutación. No debilitar ni reescribir los tests existentes para acomodar el fix. La aserción dinámica que usa `legacyAdoptionColumns.length` se adapta sola de 10 a 9 y no necesita edición.

### T-003 — Puerta de calidad y cierre documental [x]

Ejecutar la nueva regresión y las suites enfocadas de sincronización, autenticación y consentimientos. Formatear/verificar solo los dos archivos Dart permitidos, comprobar `flutter analyze` sin incidencias nuevas en ellos y `git diff --check`. Registrar en esta feature y en `memory.md` los cambios y resultados reales. No corregir incidencias preexistentes ajenas ni hacer commit.

## Criterios de aceptación

### CA-001 — Sin adopción legacy de consentimientos [x]

- **Dado** C-01/C-02 locales concedidos mediante `UserConsentRepository.grant` y sus mutaciones propias pendientes en el outbox,
- **cuando** se ejecuta la adopción inicial de datos,
- **entonces** no se encola ningún `adopt_*user_consents*`, no se genera una identidad `null` y `legacyAdoptionColumns` no contiene la clave `user_consents`.

### CA-002 — Ciclo de inicio de sesión actualizado [x]

- **Dado** un usuario autenticado, C-01/C-02 pendientes de subir y un backend fake sin fallos,
- **cuando** termina `SyncEngine.runCycle`,
- **entonces** el estado es `SyncStatus.upToDate`, `syncNeedsAttention` es `false` y no queda ningún item de consentimientos pendiente o en dead letter por el defecto corregido.

### CA-003 — Contrato remoto correcto [x]

- **Dado** las mutaciones outbox de C-01/C-02,
- **cuando** se ejecuta el push,
- **entonces** se emiten dos operaciones para `user_consents`, una por cada `consent_id`, ambas con `user_id == authUid` y los valores concedidos/versiones sembrados; ninguna depende de `consent_key` para construir la fila remota.

### CA-004 — Regresión acotada y con dientes [x]

- **Dado** la nueva cobertura y las suites existentes,
- **cuando** se reintroduce temporalmente la entrada `user_consents` en `legacyAdoptionColumns` o se ejecutan las suites de regresión con el fix aplicado,
- **entonces** la nueva cobertura falla con la entrada rota y pasa con el fix, mientras las pruebas previas conservan sus aserciones y las suites enfocadas terminan en verde.

### CA-005 — Alcance mínimo preservado [x]

- **Dado** el cambio terminado,
- **cuando** se revisa el diff,
- **entonces** solo cambian el whitelist de adopción, su suite de regresión y la documentación viva; no hay hidratación/descarga nueva de consentimientos, migraciones, dependencias, cambios de UI ni modificaciones de `syncEntityKey`, `remoteColumns` o `syncEntityOrder`.

## Archivos permitidos / esperados

### Producción

- `lib/data/sync/sync_outbox.dart` — eliminar exclusivamente la entrada `user_consents` de `legacyAdoptionColumns`.

### Tests

- `test/t006_sync_cycle_test.dart` — archivo existente elegido porque ya contiene `FakeBackend`, la base Drift en memoria, la composición de `SyncEngine`, las pruebas de adopción y el ciclo `runCycle`. Reutilizar ese arnés evita duplicar infraestructura en un archivo nuevo y prueba el comportamiento en la frontera real donde ocurría el fallo.

### Documentación al cerrar

- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

No modificar otros archivos. En particular, quedan fuera `lib/data/sync/sync_records.dart`, `lib/data/sync/sync_payload.dart`, `lib/data/sync/sync_engine.dart`, `lib/data/sync/sync_hydration.dart`, `lib/data/sync/consent_sync.dart`, repositorios/providers de producción, `docs/db.md`, migraciones y specs.

## Comandos de verificación propuestos

```bash
flutter test test/t006_sync_cycle_test.dart
flutter test test/t006_sync_cycle_test.dart test/t006_sync_contract_test.dart test/sync_engine_test.dart test/auth_service_test.dart test/data/repositories/user_consent_repository_test.dart test/domain/services/consent_service_test.dart
flutter analyze lib/data/sync/sync_outbox.dart test/t006_sync_cycle_test.dart
dart format --output=none --set-exit-if-changed lib/data/sync/sync_outbox.dart test/t006_sync_cycle_test.dart
git diff --check
```

La puerta de esta historia son las suites enfocadas en verde y cero incidencias nuevas en los archivos tocados. Si se ejecuta `flutter analyze` o `flutter test` global, comparar con los fallos preexistentes ya documentados en `memory.md`; no arreglarlos ni modificarlos dentro de F-04.

## Referencias técnicas

- `lib/data/sync/sync_outbox.dart:183-192` — entrada legacy incorrecta que debe eliminarse.
- `lib/data/sync/sync_records.dart:57-68` — identidad de `user_consents` basada en `consent_id`; se conserva.
- `lib/data/sync/sync_payload.dart:189-193` — error cuando falta `consent_id`; se conserva como defensa del contrato.
- `lib/data/repositories/user_consent_repository.dart:77-83,122-128` — outbox propio con `consent_id` correcto.
- `lib/data/sync/consent_sync.dart:47-57` y `lib/domain/providers/consent_providers.dart:11-23` — composición real repositorio → `SyncEngine.enqueueLocalMutation` reutilizable en el arnés.
- `supabase/migrations/20261208000000_user_consents.sql` — contrato remoto con `consent_id`; no se modifica.
- `test/t006_sync_cycle_test.dart:17-67,152-276,385-413` — backend fake, adopción y ciclo completo existentes.
- `docs/db.md:435,481,527` — referencia a las nueve tablas de adopción legacy; documento informativo, no permitido para edición en esta historia.
- Diagnóstico y alcance mínimo confirmados por el usuario/coordinador el 2026-12-28. No hay referencias visuales aplicables.

## Cierre y verificación de US-001 (2026-12-28)

**Archivos modificados:** `lib/data/sync/sync_outbox.dart` (−10 líneas: solo la entrada `user_consents` de `legacyAdoptionColumns`, quedan 9), `test/t006_sync_cycle_test.dart` (+96: `consentVersions`, `seedConsents`, `payloadOf` y el grupo `US-001 consentimientos en el login` con 3 tests), esta feature y `memory.md`. Sin dependencias, migraciones, UI, comentarios nuevos ni cambios en `syncEntityKey`, `remoteColumns`, `syncEntityOrder`, motor, payload, hidratación o repositorios.

**Comandos y resultados reales** (logs en `/tmp/opencode/f04-us001/`):

| Comando | Resultado literal | Exit | Log |
|---|---|---|---|
| `flutter test test/t006_sync_cycle_test.dart` | `00:01 +18: All tests passed!` | 0 | `final_01_t006.log` |
| `flutter test` (6 suites enfocadas) | `00:10 +79: All tests passed!` | 0 | `final_02_focused.log` |
| `flutter analyze lib/data/sync/sync_outbox.dart test/t006_sync_cycle_test.dart` | `No issues found! (ran in 4.1s)` | 0 | `final_03_analyze.log` |
| `dart format --output=none --set-exit-if-changed lib/data/sync/sync_outbox.dart test/t006_sync_cycle_test.dart` | `Formatted 2 files (0 changed) in 0.14 seconds.` | 0 | `final_04_format.log` |
| `git diff --check` | sin salida, sin incidencias | 0 | `final_05_diffcheck.log` |

Las incidencias preexistentes ajenas documentadas en `memory.md` no se corrigieron; el análisis se limitó a los dos archivos Dart permitidos.

**CA-004 — prueba de mutación:** restaurada temporalmente la entrada rota y ejecutado `flutter test test/t006_sync_cycle_test.dart` → **exit 1**, `00:01 +15 -3: Some tests failed.`; fallan exactamente los 3 tests nuevos: la guarda (`Expected: false / Actual: <true>`), la adopción (aparece `adopt_03_user_consents_null` con `consent_key` y sin `consent_id`) y el ciclo (`Fallo al sincronizar adopt_03_user_consents_null: Bad state: El payload de user_consents no trae consent_id`, con item pending y `attempts: 1`). Los 15 tests previos pasan intactos. Evidencia: `/tmp/opencode/f04-us001/mutation_broken.log`. El fix se restauró byte a byte (`cmp` OK) y la suite quedó en verde.

**Usabilidad inmediata:** al iniciar sesión con C-01/C-02 concedidos localmente, `runCycle` adopta solo las nueve tablas legacy, empuja los dos consentimientos por su outbox con `consent_id` y `user_id` autenticado, y termina en `SyncStatus.upToDate` sin `syncNeedsAttention` ni dead letters. No hay pantallas nuevas ni descarga de consentimientos entre dispositivos.

## US-002 — Recuperación de la cola local con consentimientos legacy inválidos [x]

**Como** usuario que ya tiene en su dispositivo intenciones legacy inválidas de consentimientos,  
**quiero** que la sincronización elimine únicamente esa basura de mi cola local y conserve mis consentimientos válidos,  
**para** poder reintentar, completar el ciclo y dejar de ver «Reintentar sincronización» sin reinstalar la app ni perder datos.

### Usabilidad inmediata

En el siguiente ciclo completo —incluido el iniciado por «Reintentar sincronización»— desaparecen de `sync_queue` los `adopt_*user_consents*` y los upserts de `user_consents` sin `consent_id` heredados del defecto. Los C-01/C-02 válidos se suben con normalidad. Si el resto del ciclo termina correctamente, el estado llega a `SyncStatus.upToDate`, `syncNeedsAttention` queda en `false` y la tarjeta existente deja de mostrar el aviso, sin cambios de UI.

### Diagnóstico residual confirmado

US-001 corrigió el origen, pero no los datos ya persistidos. `retryDeadLetters()` reactiva el item histórico y `runCycle()` vuelve a pasarlo por `buildRemoteRow`, que rechaza el payload sin `consent_id`; así retorna a dead letter. Además, `syncNeedsAttention` solo se limpia cuando un ciclo completo comprueba que no quedan pendientes ni dead letters. Por tanto, hace falta una limpieza de datos locales, no otra modificación del whitelist ni una migración.

### Plan técnico y decisión de ubicación

- Añadir en `SyncEngine` un helper privado de limpieza y llamarlo al inicio de `runCycle()`, después de validar sesión y serializar el ciclo con `_isSyncing`, pero antes de claim, adopción y `_pushPhase`. No se modifica `start()`: es síncrono, dispara `_kick()` sin esperar y puede delegar en `processQueue()`; esconder allí la limpieza haría el flujo menos determinista y no garantiza el cierre de atención que ya proporciona `runCycle()`.
- La misma llamada cubre el ciclo automático y `retryDeadLetters()`. No se añade un entry point público, un servicio nuevo ni una segunda llamada en `processQueue()`.
- Seleccionar únicamente items con `targetTable == 'user_consents'` y `operation == 'upsert'`, sin filtrar por `status` ni `attempts`. Eliminar por su `id` los que cumplan al menos una de estas reglas:
  1. `id.startsWith('adopt_')`.
  2. El payload se decodifica como `Map<String, dynamic>` y **no contiene la clave** `consent_id`.
- La segunda regla no convierte ni repara payloads: solo descarta la intención inválida. Un JSON no decodificable que no tenga id `adopt_` queda intacto; no se generaliza el borrado a datos desconocidos. Tampoco se tocan otras tablas, operaciones distintas de `upsert` ni items válidos con `consent_id`.
- La operación es idempotente: una segunda ejecución no encuentra esos ids y no produce pushes adicionales. No borra filas de la tabla local `user_consents` ni emite operaciones remotas de borrado.
- El helper **no** escribe `syncNeedsAttention = false` ni fuerza `SyncStatus.upToDate`. Se conserva la puerta `cycleComplete` existente: solo un ciclo sin fallos, pendientes ni dead letters limpia la atención.

### Tareas

#### T-004 — Purgar las intenciones legacy inválidas antes del push [x]

Implementar en `lib/data/sync/sync_engine.dart` el helper privado y su llamada al inicio de `runCycle()`, con el predicado y los límites anteriores. Usar las APIs Drift ya disponibles para seleccionar y borrar por ids; no cambiar `schemaVersion`, tablas, generados, reintentos, orden FIFO, `_pushPhase`, `buildRemoteRow` ni `retryDeadLetters`. No añadir comentarios ni dependencias.

#### T-005 — Regresión de recuperación, conservación e idempotencia [x]

Ampliar `test/t006_sync_cycle_test.dart` en un grupo `US-002`, reutilizando `FakeBackend`, Drift en memoria, `queueItem`, `seedConsents`, `payloadOf` y el motor ya compuesto:

1. Sembrar un item histórico `adopt_12_user_consents_null` (`upsert`, JSON con `consent_key`/`local_user_id` y sin `consent_id`, `dead_letter`, `attempts: 11`) y otro upsert no `adopt_` de `user_consents` sin `consent_id` para cubrir la segunda regla de forma independiente. Sembrar C-01/C-02 mediante `seedConsents()` y marcar `local_profiles.sync_needs_attention = true`.
2. Ejecutar `runCycle()` y comprobar que ambos items basura desaparecen sin llegar al backend; los dos válidos se conservan hasta el push y generan exactamente dos operaciones `user_consents`, con C-01/C-02 y `user_id == authUid`. Verificar cola sin pendientes/dead letters de este flujo, perfil sin atención y `SyncStatus.upToDate`.
3. Repetir `runCycle()` y comprobar que no aparecen nuevos items ni pushes adicionales de consentimientos y que el estado sigue actualizado.
4. Añadir el camino del botón existente: con un dead letter histórico y atención activa, ejecutar `retryDeadLetters()` y verificar que no se reintenta el `adopt_` inválido, no vuelve a dead letter y el ciclo completo limpia la atención. Las aserciones de US-001 y las demás suites existentes se conservan.

#### T-006 — Puerta de calidad y cierre documental [x]

Ejecutar la regresión y las suites enfocadas, formato y análisis de los dos Dart permitidos, además de las comprobaciones globales exigidas por `AGENTS.md`. Registrar resultados reales en esta feature y `memory.md`. No corregir fallos preexistentes ajenos, no revertir US-001 y no hacer commit.

### Criterios de aceptación

#### CA-006 — Basura persistida eliminada antes de construir la fila remota [x]

- **Dado** un `adopt_*user_consents*` dead letter y un upsert no `adopt_` de `user_consents` cuyo objeto JSON no contiene `consent_id`,
- **cuando** comienza `runCycle()` con sesión,
- **entonces** ambos se eliminan de `sync_queue` antes de `_pushPhase`, ninguno llega a `buildRemoteRow` ni al backend y no reaparece el `StateError` por `consent_id` ausente.

#### CA-007 — Consentimientos legítimos conservados y sincronizados [x]

- **Dado** C-01/C-02 encolados por el repositorio real, con id no `adopt_` y payload con `consent_id`,
- **cuando** se ejecutan la limpieza y el ciclo con backend disponible,
- **entonces** la limpieza no los descarta, se emiten exactamente dos upserts con sus identidades y `user_id == authUid`, y sus items solo desaparecen tras el push exitoso.

#### CA-008 — Reintento recuperado y aviso resuelto por el estado real [x]

- **Dado** el dead letter histórico, `syncNeedsAttention == true` y un ciclo sin otros fallos,
- **cuando** el usuario pulsa el reintento existente y se ejecuta `retryDeadLetters()`,
- **entonces** el item inválido no vuelve a dead letter, el estado final es `SyncStatus.upToDate`, los contadores de pendientes/dead letters son cero y `syncNeedsAttention` es `false`; por tanto, la condición actual de `_SyncStatusCard` deja de mostrar «Reintentar sincronización».

#### CA-009 — Limpieza idempotente y estrecha [x]

- **Dado** una cola ya limpia o sin items que cumplan el predicado,
- **cuando** se ejecuta otro ciclo,
- **entonces** no hay borrados ni pushes duplicados derivados de la limpieza; los items válidos, otras tablas/operaciones y payloads no decodificables no `adopt_` no se eliminan, y la atención solo se limpia mediante `cycleComplete`.

#### CA-010 — Alcance mínimo preservado [x]

- **Dado** la historia terminada,
- **cuando** se revisa el diff atribuible a US-002,
- **entonces** solo cambian `sync_engine.dart`, su suite de regresión y la documentación viva; no hay UI, dependencias, migraciones, cambios de esquema, borrado de consentimientos locales/remotos ni modificaciones de outbox, payload, identidad, hidratación o repositorios.

### Archivos permitidos / esperados para US-002

#### Producción

- `lib/data/sync/sync_engine.dart` — único archivo de producción: helper privado de limpieza y llamada al inicio de `runCycle()`.

#### Tests

- `test/t006_sync_cycle_test.dart` — único archivo de tests: grupo US-002 y helpers de siembra estrictamente necesarios dentro del arnés existente.

#### Documentación al cerrar

- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

No modificar otros archivos para US-002. En particular quedan fuera `lib/data/sync/sync_outbox.dart` (su cambio pertenece a US-001 y debe conservarse), `sync_payload.dart`, `sync_records.dart`, `sync_state.dart`, `sync_hydration.dart`, `consent_sync.dart`, `lib/ui/views/profile_view.dart`, repositorios/providers, `lib/data/local/`, `pubspec.yaml`, migraciones y specs.

### Comandos de verificación de US-002

```bash
flutter test test/t006_sync_cycle_test.dart
flutter test test/t006_sync_cycle_test.dart test/t006_sync_contract_test.dart test/sync_engine_test.dart test/auth_service_test.dart test/data/repositories/user_consent_repository_test.dart test/domain/services/consent_service_test.dart
flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
dart format --output=none --set-exit-if-changed lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
git diff --check
flutter test
flutter analyze
```

Las suites enfocadas y los archivos tocados deben quedar en verde, y los comandos globales son la puerta final exigida por `AGENTS.md`. Si reaparecen fallos globales ya documentados, registrarlos literalmente y no modificarlos dentro de esta historia; no afirmar que la puerta global pasó sin evidencia.

### Referencias técnicas de US-002

- `lib/data/sync/sync_engine.dart:194-379` — `runCycle`, orden de fases y puerta `cycleComplete`.
- `lib/data/sync/sync_engine.dart:440-484` — `_pushPhase`, punto que no debe recibir los items inválidos.
- `lib/data/sync/sync_engine.dart:522-534` — `retryDeadLetters`, camino del botón que reutiliza `runCycle`.
- `lib/data/sync/sync_payload.dart:189-193` — defensa `consent_id` que permanece intacta.
- `lib/ui/views/profile_view.dart:1255` — condición visual existente; referencia solamente, no editable.
- `test/t006_sync_cycle_test.dart:23-97,143-171,173-246,611-637` — backend fake, helpers de cola/consentimientos, regresión US-001 y patrón existente de retry.
- `supabase/migrations/20261208000000_user_consents.sql` — migración ya aplicada; no se modifica ni se crea otra.
- Diagnóstico residual y alcance confirmados por el usuario/coordinador el 2026-12-29. No hay referencias visuales aplicables.

## Cierre y verificación de US-002 (2026-12-29)

**Archivos modificados:** `lib/data/sync/sync_engine.dart` (+26: llamada `await _purgeInvalidConsentIntents()` al inicio del `try` de `runCycle()` y los helpers privados `_purgeInvalidConsentIntents`/`_payloadLacksConsentId`), `test/t006_sync_cycle_test.dart` (+261 respecto al estado con US-001 aplicada: constantes `legacyConsentAdoptId`/`legacyConsentStrayId`, `seedLegacyConsentIntents`, `engineCapturingQueueAtPush` y el grupo `US-002` con 4 tests), esta feature y `memory.md`. Sin comentarios nuevos en código, sin dependencias, sin migraciones, sin cambios de UI, sin tocar `sync_outbox.dart`, `sync_payload.dart`, `sync_records.dart`, `_pushPhase`, `start()`, `processQueue()` ni `retryDeadLetters()`.

**Arquitectura y patrones:** la limpieza es un helper privado del motor, invocado tras validar sesión y adquirir `_isSyncing`, antes de claim/adopción/push. Selecciona solo `upsert` de `user_consents` sin filtrar por estado ni intentos y borra por `id` los que empiezan por `adopt_` o cuyo payload es un objeto JSON sin `consent_id`; `cycleComplete` sigue siendo la única puerta que limpia `syncNeedsAttention`. El test captura la cola en cada push para demostrar que la basura ya no existe en `_pushPhase`.

**Cobertura nueva (4 tests, arnés real):** purga antes del push con conservación de C-01/C-02 y exactamente dos upserts válidos; segundo ciclo sin borrados ni pushes extra; camino `retryDeadLetters()` sin re-dead-letter y con ciclo actualizado; estrechez del predicado (delete, otra tabla con id `adopt_`, JSON roto y JSON no objeto sobreviven, y la atención solo la limpia un ciclo completo).

**Comandos y resultados reales** (logs en `/tmp/opencode/f04-us002/`):

| Comando | Resultado literal | Exit | Log |
|---|---|---|---|
| `flutter test test/t006_sync_cycle_test.dart` | `00:03 +22: All tests passed!` | 0 | `final_01_t006.log` |
| `flutter test` (6 suites enfocadas) | `00:10 +83: All tests passed!` | 0 | `final_02_focused.log` |
| `flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` | `No issues found! (ran in 5.5s)` | 0 | `final_03_analyze.log` |
| `dart format --output=none --set-exit-if-changed lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` | `Formatted 2 files (0 changed) in 0.15 seconds.` | 0 | `final_04_format.log` |
| `git diff --check` | sin salida, sin incidencias | 0 | `final_05_diffcheck.log` |
| `flutter analyze` (global) | `46 issues found. (ran in 11.6s)` — 13 warnings + 33 infos, 0 errores, ninguna en los dos archivos de la historia | 1 | `final_07_analyze_global.log` |
| `flutter test` (global) | **NO COMPLETADO** por timeout preexistente: `14:52 +674 -56`, dos `TimeoutException after 0:10:00.000000: Test timed out after 10 minutes.`; detenido con SIGTERM (exit 143) tras superar los 600 s, igual que en US-001 | 143 | `final_06_test_global.log` |

Los 56 errores de la suite global son las incidencias preexistentes documentadas en `memory.md` (`routines_view_test`, `catalog_view_test`, `app_shell_test`, `responsive_layout_test`, `profile_view_test`, etc.); **0 errores en `test/t006_sync_cycle_test.dart`**, donde los 4 tests nuevos de US-002 pasan dentro de la suite enfocada. Las incidencias globales no se corrigieron dentro de F-04, como en US-001.

**Prueba de mutación (regresión con dientes):** eliminada temporalmente la llamada de limpieza, `flutter test test/t006_sync_cycle_test.dart` → **exit 1**, `00:03 +19 -3: Some tests failed.`; fallan exactamente 3 de los 4 tests nuevos (purga antes del push, idempotencia y `retryDeadLetters()`), con `Fallo al sincronizar legacy-consent-without-consent-id: Bad state: El payload de user_consents no trae consent_id` y `Fallo al sincronizar adopt_12_user_consents_null: Bad state: El payload de user_consents no trae consent_id`. El cuarto test (estrechez del predicado) pasa también sin limpieza, como corresponde a una guarda contra borrados excesivos. Los 18 tests previos y el US-001 siguen intactos. Fix restaurado byte a byte (`cmp` OK) y la suite vuelve a verde. Evidencia: `/tmp/opencode/f04-us002/mutation_broken.log`.

**Usabilidad inmediata:** en el siguiente ciclo completo —incluido el del botón «Reintentar sincronización»— el motor descarta las intenciones heredadas `adopt_*user_consents*` y los upserts de `user_consents` sin `consent_id`, sube C-01/C-02 por su outbox y termina en `SyncStatus.upToDate` con `syncNeedsAttention == false`, por lo que la tarjeta existente deja de mostrar el aviso sin editar la UI.

**Decisiones nuevas:** D-199 (la regla de purga se evalúa en cualquier estado/intento y borra por id, sin tocar la tabla local ni emitir deletes remotos), D-200 (la regresión demuestra el orden con una instantánea de la cola en cada push, en vez de inferirlo solo del backend), D-201 (cobertura de estrechez con items de `nextAttemptAt` futuro para que sobrevivan al ciclo sin ser empujados).

## US-003 — Orden de push padre→hijo para evitar violaciones de FK en el remoto [x]

**Como** usuario que guarda entrenamientos o rutinas completas sin conexión,  
**quiero** que la sincronización suba cada padre antes que sus ejercicios y series aunque compartan el mismo segundo de creación,  
**para** que el remoto no rechace los hijos por una FK ausente y mis datos terminen sincronizados sin reintentos artificiales.

### Usabilidad inmediata

Al terminar la historia, un entrenamiento `workouts → workout_exercises → workout_sets` o una rutina `routines → routine_exercises → routine_sets` creados localmente en el mismo segundo se empujan en orden referencial dentro del lote. Los hijos encuentran a su padre ya insertado en el backend, no se les programa un backoff por ese desorden y los tres items confirmados salen de `sync_queue`. No cambia ninguna pantalla ni el contrato remoto.

### Diagnóstico delimitado

`SyncEngine._pushPhase` selecciona como máximo 50 pendientes debidos con `ORDER BY created_at ASC, id ASC`. Drift persiste `created_at` con precisión de segundos; por tanto, las tres escrituras de una misma acción pueden empatar y el UUID aleatorio de la cola puede colocar serie→ejercicio→entrenamiento. El remoto rechaza entonces `workout_sets_workout_exercise_id_fkey` o `workout_exercises_workout_id_fkey`, y el caso equivalente ocurre con rutinas.

La política referencial ya existe en `sync_records.dart`: `syncEntityRank` deriva de `syncEntityOrder` los rangos `routines=4 < routine_exercises=5 < routine_sets=6` y `workouts=7 < workout_exercises=8 < workout_sets=9`. `sync_engine.dart` ya importa ese módulo. No hace falta modificar la adopción, la hidratación ni la lista de entidades.

### Plan técnico y mecanismo elegido: opción (a)

- Mantener los filtros actuales `status == pending` y `nextAttemptAt <= clock()`, pero obtener **todos** los items debidos antes de limitar el lote.
- Ordenar ese snapshot en Dart con un comparador total: primero `syncEntityRank(item.targetTable)` ascendente, después `createdAt` ascendente y finalmente `id` ascendente. Iterar únicamente `take(50)` tras completar ese orden.
- El `LIMIT 50` deja de aplicarse en SQL antes de conocer el rango. Aplicarlo antes del reorden, o reordenar solo esos 50, puede excluir al padre y conservar a sus hijos en el lote; no es una implementación válida de esta historia. El número máximo de items intentados por ciclo sigue siendo 50 y el resto permanece pendiente para ciclos posteriores.
- Se elige (a) frente a (b), un `ORDER BY CASE`, porque usa directamente `syncEntityRank` como única fuente de la política y evita duplicar tabla→rango en SQL o introducir una expresión Drift específica. El coste aceptado es materializar los pendientes debidos; no se afirma una cota de memoria para una cola offline arbitrariamente grande. La red y el trabajo del bucle conservan su cota de 50.
- Conservar intactos el bucle posterior, `blockedEntities`, `_entityOf`, borrado solo del item confirmado, `_scheduleRetry`, backoff, dead letter, avisos y contadores. Los items insertados en vuelo siguen fuera del snapshot actual.
- No cambiar `processQueue`, `runCycle`, `retryDeadLetters`, `_pullPhase`, adopción, hidratación, `syncEntityOrder`, `syncEntityRank`, `buildRemoteRow` ni ningún esquema. No añadir dependencias ni comentarios salvo que sean estrictamente necesarios.

### Tareas

#### T-007 — Aplicar el orden referencial antes de recortar el lote [x]

Modificar únicamente `_pushPhase` en `lib/data/sync/sync_engine.dart`: cargar los pendientes debidos, ordenarlos en Dart por `(syncEntityRank(targetTable), createdAt, id)` y tomar después un máximo de 50. Mantener intacto el comportamiento del resto del método y de los mecanismos de fallo. No introducir un servicio, una columna persistida, SQL `CASE`, dependencias ni cambios fuera del método.

#### T-008 — Regresiones de entrenamiento y rutina con el mismo `createdAt` [x]

Ampliar `test/t006_sync_cycle_test.dart` con un grupo `US-003` y reutilizar `queueItem`, el reloj fijo, Drift en memoria y `FakeBackend`. Ejecutar `processQueue()` para aislar exactamente `_pushPhase`, sin adopción ni pull:

1. Sembrar una cadena remota vacía `workouts → workout_exercises → workout_sets`, con payloads que referencien los ids de su padre, los tres pendientes/debidos con exactamente el mismo `createdAt` y UUID de cola cuyo orden lexicográfico sea `set < exercise < workout`. Verificar el orden exacto de intentos `workouts`, `workout_exercises`, `workout_sets`, la presencia del padre al aceptar cada hijo y la cola final sin esos items ni reintentos.
2. Repetir el caso con `routines → routine_exercises → routine_sets` y UUID ordenados `set < exercise < routine`, verificando el orden inverso al antiguo desempate y la aceptación referencial.
3. Dotar al fake usado por estos casos de una validación local de las cuatro FK (`workout_exercises.workout_id`, `workout_sets.workout_exercise_id`, `routine_exercises.routine_id`, `routine_sets.routine_exercise_id`) antes de aceptar cada upsert. Puede ser un wrapper/helper o un flag exclusivo de US-003, sin alterar el comportamiento de los tests anteriores. Registrar también los intentos para que la aserción de orden falle con diagnóstico claro. Esta es una simulación fiel de la precondición remota, no una prueba contra Supabase real.

Elegir `t006_sync_cycle_test.dart` y no `sync_engine_test.dart`: el primero ya ofrece `FakeBackend` con estado remoto, helper `queueItem` con `createdAt` inyectable, reloj fijo y el grupo existente de push por entidad. El segundo solo acumula filas en listas y su helper no admite `createdAt`, por lo que exigiría duplicar más arnés para reproducir el empate y las FK.

#### T-009 — Guarda del límite de 50 y regresión con dientes [x]

Añadir un tercer caso con 52 items debidos y el mismo `createdAt`: la cadena de entrenamiento anterior más 49 `body_metrics` válidos e independientes. Los UUID deben producir, con el orden antiguo, `set < exercise < 49 fillers < workout`; así el antiguo `LIMIT 50` deja fuera al entrenamiento pero incluye a sus dos hijos.

Con el fix, comprobar que los tres primeros intentos son `workouts`, `workout_exercises`, `workout_sets`, que ningún hijo falla por padre ausente, que se intentan como máximo 50 items y que quedan dos `body_metrics` pendientes sin intentos. Este caso debe fallar tanto con el orden antiguo como con una implementación que reordene solo los 50 ya limitados.

Como verificación temporal de mutación, retirar el criterio de rango y restaurar el orden/límite anterior: los dos casos básicos deben fallar por orden hijo→padre y el de frontera debe dejar al padre fuera. Probar también la variante que conserva el rango pero limita antes de ordenar: la guarda de frontera debe fallar. Restaurar el fix byte a byte y repetir la suite; nunca relajar aserciones ni cambiar los UUID para acomodar la implementación.

#### T-010 — Puerta de calidad y cierre documental [x]

Formatear solo los dos Dart permitidos; ejecutar la regresión US-003, las suites enfocadas de sincronización, análisis de archivos, `git diff --check` y las puertas globales de `AGENTS.md`. Comparar cualquier fallo global con la línea base ya registrada, sin corregir incidencias ajenas. Registrar resultados literales, mutaciones y archivos reales en esta feature y `memory.md`; no hacer commit.

### Criterios de aceptación

#### CA-011 — Entrenamiento completo en orden referencial [x]

- **Dado** un remoto fake vacío y tres upserts debidos de `workout_sets`, `workout_exercises` y `workouts` con el mismo `createdAt`, referencias padre→hijo correctas y UUID que el orden antiguo colocaría como serie→ejercicio→entrenamiento,
- **cuando** se ejecuta `processQueue()`,
- **entonces** los intentos llegan exactamente como `workouts → workout_exercises → workout_sets`, cada hijo encuentra a su padre, no hay backoff ni dead letter por FK y los tres items confirmados se eliminan de la cola.

#### CA-012 — Rutina completa en orden referencial [x]

- **Dado** el caso análogo de `routine_sets`, `routine_exercises` y `routines`, con el mismo segundo y UUID que antes colocaría serie→ejercicio→rutina,
- **cuando** se ejecuta el push,
- **entonces** el orden es `routines → routine_exercises → routine_sets`, el fake con validación referencial acepta los tres upserts y no quedan reintentos de esa cadena.

#### CA-013 — El lote nunca excluye al padre por limitar antes de ordenar [x]

- **Dado** más de 50 pendientes debidos donde el orden `createdAt,id` antiguo incluye a los hijos pero deja al padre fuera de los primeros 50,
- **cuando** se selecciona el lote con el fix,
- **entonces** el orden global por rango se calcula antes de `take(50)`, la cadena completa queda ordenada padre→hijo, se intentan como máximo 50 items y los excedentes permanecen pendientes sin intentos; limitar antes de ordenar hace fallar la regresión.

#### CA-014 — Fallos, determinismo y ciclo existentes preservados [x]

- **Dado** operaciones mezcladas, incluidos dos items de una misma entidad y un fallo del primero seleccionado,
- **cuando** se ejecuta `_pushPhase`,
- **entonces** el desempate es determinista por rango→`createdAt`→id, las operaciones posteriores de esa entidad quedan bloqueadas, otras entidades pueden avanzar, y backoff, dead letter, avisos, contadores y borrado por confirmación conservan su comportamiento; las suites previas no se reescriben para ocultar cambios.

#### CA-015 — Regresión con dientes y alcance mínimo [x]

- **Dado** la nueva cobertura y el diff terminado,
- **cuando** se reintroduce temporalmente el orden antiguo o el límite prematuro y después se restaura el fix,
- **entonces** las regresiones fallan sin el comportamiento correcto y pasan con él; en el diff atribuible a US-003 solo cambian `sync_engine.dart`, `t006_sync_cycle_test.dart` y la documentación viva, sin dependencias, migraciones, UI ni cambios en las fases o archivos excluidos.

### Archivos permitidos / esperados para US-003

#### Producción

- `lib/data/sync/sync_engine.dart` — únicamente selección/ordenación del snapshot dentro de `_pushPhase`; conservar la limpieza US-002 y todo lo demás.

#### Tests

- `test/t006_sync_cycle_test.dart` — grupo US-003, validación referencial del fake o wrapper local, helpers de siembra estrictamente necesarios y casos de entrenamiento, rutina y frontera de 50.

#### Documentación al cerrar

- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

No modificar otros archivos. En particular quedan fuera `test/sync_engine_test.dart` —se ejecuta como regresión, pero no se edita—, `lib/data/sync/sync_records.dart`, `sync_outbox.dart`, `sync_payload.dart`, `sync_hydration.dart`, `sync_state.dart`, repositorios/providers, `lib/data/local/`, `pubspec.yaml`, migraciones, specs y cualquier código de fotos.

### Comandos de verificación de US-003

```bash
dart format lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'
flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart
dart format --output=none --set-exit-if-changed lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
git diff --check
flutter test
flutter analyze
```

Las pruebas de mutación de T-009 se documentan aparte con resultado y restauración del fix. Las suites enfocadas y los archivos tocados deben quedar en verde. Las puertas globales son obligatorias, pero los fallos preexistentes ya registrados se reportan literalmente y no se corrigen dentro de esta historia; no se afirma que pasaron sin evidencia.

### Referencias técnicas de US-003

- `lib/data/sync/sync_engine.dart:466-510` — selección actual, desempate por UUID, límite y bucle que debe conservarse.
- `lib/data/sync/sync_records.dart:8-27` — `syncEntityOrder` y `syncEntityRank`, fuente existente que solo se consume.
- `lib/data/local/tables/sync_queue.dart:3-14` — `createdAt` y demás columnas; no se modifica el esquema.
- `test/t006_sync_cycle_test.dart:26-55,78-100,146-159,635-740` — `FakeBackend`, reloj/motor, helper con `createdAt` y pruebas de push existentes.
- `test/sync_engine_test.dart:321-525` — arnés alternativo revisado y descartado para estas regresiones; se conserva como suite de compatibilidad.
- `supabase/migrations/20260929194019_0001_esquema.sql:16-47`, `20261020225452_routines.sql:6-31` y `20261020225454_routine_sets.sql:7-10` — FK remotas de referencia; no se editan.
- Diagnóstico y log real aportados por el usuario/coordinador el 2026-12-29. No hay referencias visuales aplicables.

### Incidencia secundaria registrada, fuera de US-003

El mismo log incluye `Fallo al hidratar progress_photos: No se pudieron resolver 1 fotos remotas: 1525140f-...` (`PhotoHydrationException`). Es un problema distinto de datos/Storage —una foto remota cuyo path no se puede descargar— y puede impedir «Actualizado» aunque el orden de push quede corregido. No forma parte de tareas, criterios ni archivos permitidos; se tratará aparte solo si el usuario lo solicita.

## Cierre y verificación de US-003 (2026-12-29)

**Archivos modificados:** `lib/data/sync/sync_engine.dart` (únicamente `_pushPhase`: +11/−7, neto +4; el archivo acumula +37/−7 por las 26 adiciones de US-002, sin tocar su purga), `test/t006_sync_cycle_test.dart` (+310 líneas, **0 eliminadas**: constantes de UUID, `ReferentialBackend`, `us003Engine`/`seedUs003`/`us003WorkoutChain`/`us003RoutineChain`/`us003Date`/`us003BodyMetrics` y el grupo `US-003 orden de push padre→hijo` con 4 tests), esta feature y `memory.md`. Sin dependencias, migraciones, UI, esquemas, comentarios nuevos en código ni cambios en `sync_records.dart`, `sync_outbox.dart`, `sync_payload.dart`, hidratación, `_pullPhase`, `processQueue`, `runCycle` o `retryDeadLetters`.

**Arquitectura y patrones:** `_pushPhase` conserva los filtros `pending` + `nextAttemptAt <= clock()`, carga todos los debidos en un snapshot, aplica un comparador total determinista `syncEntityRank(targetTable)` → `createdAt` → `id` y solo después itera `due.take(50)`. `syncEntityRank` sigue siendo la única fuente de la política referencial; no se duplicó el rango en SQL ni se añadió un `ORDER BY CASE`. El bucle, `blockedEntities`, `_entityOf`, `_scheduleRetry`, dead letter, contadores y borrado solo del item confirmado permanecen byte a byte.

**Cobertura nueva (4 tests, arnés real con `processQueue()`):**
1. Cadena `workouts → workout_exercises → workout_sets` con el mismo `createdAt` y UUID `set < exercise < workout`: orden exacto de intentos, padre presente al aceptar cada hijo, cero violaciones FK, cola vacía y sin reintentos.
2. Cadena análoga `routines → routine_exercises → routine_sets` con el desempate inverso al nuevo orden.
3. Guarda de frontera: 52 items debidos (cadena + 49 `body_metrics` independientes) con UUID que en el orden antiguo dejan al padre en la posición 52. Con el fix los tres primeros intentos son la cadena, se intentan exactamente 50, los 47 `body_metrics` empujados y los 2 excedentes siguen `pending` con `attempts == 0`.
4. CA-014: dos `workouts` de la misma entidad y un fallo del primero, con `routines` avanzando antes por rango; bloqueo por entidad, `attempts: 1`, backoff de 1 s y contadores conservados.

`ReferentialBackend` es un wrapper exclusivo de US-003 sobre el `FakeBackend` existente: valida las cuatro FK (`workout_exercises.workout_id`, `workout_sets.workout_exercise_id`, `routine_exercises.routine_id`, `routine_sets.routine_exercise_id`) **antes** de aceptar cada upsert, lanza con el nombre real de la constraint y registra intentos, ids de padre presentes y violaciones. No altera el comportamiento de ningún test anterior; es simulación de la precondición de Postgres, no prueba contra Supabase real.

**Comandos y resultados reales** (logs en `/tmp/opencode/f04-us003/`):

| Comando | Resultado literal | Exit | Log |
|---|---|---|---|
| `dart format lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` | `Formatted 2 files (2 changed) in 0.14 seconds.` | 0 | `01_format.log` |
| `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'` | `00:00 +4: All tests passed!` | 0 | `02_us003_only.log` |
| `flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart` | `00:02 +52: All tests passed!` | 0 | `03_focused.log` |
| `flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` | `No issues found! (ran in 5.7s)` | 0 | `04_analyze.log` |
| `git diff --check` | sin salida, sin incidencias | 0 | `05_diffcheck.log` |
| `flutter analyze` (global) | `46 issues found. (ran in 8.6s)` — 13 warnings + 33 infos preexistentes, 0 errores, ninguna en los dos archivos de la historia | 1 | `07_analyze_global.log` |
| `flutter test` (global, cortado a 580 s) | `09:28 +678 -56` con dos `Bad state: Cannot close sink while adding stream.` al apagarse; 56 errores, **ninguno** en `test/t006_sync_cycle_test.dart` | 124 | `08_test_global.log` |

Frente a la línea base de US-002 (`+674 -56`), la suite global suma exactamente **+4 successes** (los 4 tests nuevos) y conserva los mismos **56 errores** preexistentes. Es el timeout/avisos ajenos ya documentados en `memory.md`; no se corrigieron dentro de F-04.

**Regresión con dientes (CA-015):**

- **Mutación A — retirar el rango y restaurar `ORDER BY created_at, id` + `LIMIT 50`:** `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'` → **exit 1**, `00:00 +0 -4: Some tests failed.` Fallan los 4 tests, con las cuatro FK reproducidas: `workout_sets_workout_exercise_id_fkey`, `workout_exercises_workout_id_fkey`, `routine_sets_routine_exercise_id_fkey` y `routine_exercises_routine_id_fkey`; el caso de frontera muestra `['workout_sets', 'workout_exercises', 'body_metrics']` y el CA-014 `['workouts', 'routines']`. Log: `mutation_a_no_rank.log`.
- **Mutación B — conservar el rango pero limitar antes de ordenar** (`..orderBy([...]) ..limit(50)` en la query y ordenar en Dart solo esos 50): → **exit 1**, `00:00 +3 -1: Some tests failed.`; **falla únicamente la guarda de frontera** con `Expected: ['workouts', 'workout_exercises', 'workout_sets'] / Actual: ['workout_exercises', 'workout_sets', 'body_metrics']` y las dos FK de workout; los otros 3 tests pasan, demostrando que la guarda detecta específicamente el límite prematuro. Archivo de la variante: `sync_engine.mutation_b_limit_first.dart`; log: `mutation_b_limit_first.log`.
- **Restauración:** `cp sync_engine.fix.dart` + `cmp` OK byte a byte; `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'` → `00:00 +4: All tests passed!` (`06_us003_after_restore.log`). No se relajó ninguna aserción ni se cambió ningún UUID para acomodar la implementación.

**Usabilidad inmediata:** el siguiente ciclo de sincronización —también el de `processQueue()` en motores sin ciclo completo— empuja cada entrenamiento o rutina creado en el mismo segundo en orden padre→ejercicio→serie dentro del lote de 50. Los hijos encuentran a su padre ya insertado, el remoto no rechaza la FK y los tres items confirmados salen de `sync_queue` sin backoff artificial. No cambia ninguna pantalla ni el contrato remoto.

**Decisiones nuevas:** D-205 (snapshot sin límite en SQL y `take(50)` tras el orden, con el bucle y los mecanismos de fallo intactos), D-206 (validación referencial como wrapper del fake existente, con registro de intentos y violaciones, sin editar `FakeBackend`), D-207 (frontera de 52 items con 49 `body_metrics` de identidad independiente y UUID que sitúan al padre en la posición 52 del orden antiguo).

## US-004 — Foto remota huérfana sin bloquear el ciclo de sincronización [x]

**Como** usuario cuya cuenta tiene una fila remota de `progress_photos` cuyo objeto falta en Storage,  
**quiero** que la sincronización tolere esa referencia huérfana y complete el ciclo,  
**para** que la app muestre «Actualizado» y no repita el fallo de hidratación en cada pasada.

### Usabilidad inmediata

En el siguiente ciclo con sesión, una fila remota de `progress_photos` cuyo objeto falta de forma confirmada (Storage responde «no encontrado»/404) deja de lanzar `PhotoHydrationException` y no impide completar el pull ni fijar fecha de éxito. Las fotos sanas siguen hidratándose normalmente. La fila local huérfana se reconcilia localmente (se elimina; no se muestra una tarjeta rota ni se cuenta como media pendiente) y la app no repite el error en bucle. Los errores reales de red, permisos, descarga o escritura siguen bloqueando el ciclo y activando «Necesita atención», como hasta ahora. No hay UI nueva ni borrado remoto.

### Diagnóstico confirmado (log real y Supabase)

- Log en bucle: `Fallo al hidratar progress_photos: No se pudieron resolver 1 fotos remotas: 1525140f-d0f2-4692-a1f1-251aa9634c93`.
- Fila remota en `public.progress_photos`: id `1525140f-...`, `user_id = 7fdced98-...`, `path = 7fdced98-..../1525140f-....jpg`, `date = 2026-11-06`.
- En el bucket `progress-photos` no existe ningún objeto con ese id; solo hay un objeto correspondiente a la otra fila remota, que sí es sana. Policies/RLS y carpeta coinciden con `user_id`.
- `PhotoRepository._download` devuelve `null` ante **cualquier** error, confundiendo «objeto ausente» con red/permisos; `hydrateRemotePhoto` propaga `null`; `DefaultHydrationSink` lo trata como fallo y lanza `PhotoHydrationException`; `_pullPhase` devuelve fallo y el ciclo nunca llega a «Actualizado». `uploadPending` y `SyncStatusNotifier` también cuentan la fila `uploaded` con `path` vacío como media pendiente.
- La metadata huérfana puede volver a aparecer (p. ej. una subida interrumpida), así que la limpieza manual de datos no puede ser la única defensa.

### Enfoque elegido: opción (c) acotada a la defensa en la app

Se implementa primero **solo la defensa en la app** (variante de (a) con reconciliación local). La limpieza de la fila remota huérfana queda como decisión de producto separada y **requiere confirmación explícita del usuario** antes de ejecutar cualquier DML remoto; no forma parte de esta historia ni de su implementación.

1. **Distinguir «objeto ausente» de «fallo real» en `PhotoRepository`**
   - Nuevo error tipado `PhotoObjectNotFoundException` para que un `PhotoDownloader` inyectado señale que el objeto no existe (los tests lo lanzan; otros errores genéricos siguen siendo fallo real).
   - En producción, `_download` usa el cliente `_supabase` ya inyectado y clasifica el error de Storage: solo `StorageException` con `statusCode == '404'` (o mensaje con `404`/`not found`, misma convención que `SupabaseMediaGateway._isNotFound`) se traduce en ausente; red, timeout, permisos (401/403), otros 4xx/5xx y errores desconocidos siguen siendo fallo.
   - Se elimina el `downloader` redundante de `lib/main.dart` para que la descarga real pase por esa clasificación centralizada; el comportamiento de descarga es la misma llamada `storage.from('progress-photos').download(remotePath)`.
   - Nuevo resultado tipado `PhotoHydrationResult` con estado `resolved` / `missing` / `failed` y `path`. `hydrateRemotePhoto` lo devuelve en lugar de `String?`; mantiene su idempotencia (si ya hay archivo local válido, `resolved` sin red) y solo escribe `path` cuando resuelve bytes. `ensureLocal`/`ensureLocalPhoto` devuelven `null` si el resultado no es `resolved` (fallback actual de UI).

2. **No fallar el pull por un objeto ausente y reconciliar la fila local**
   - `DefaultHydrationSink.photoHydrator` pasa a devolver `Future<PhotoHydrationResult>`.
   - En `progress_photos`, tras el upsert legacy actual de metadata:
     - `resolved` → conservar/actualizar `path` local como hoy.
     - `missing` → eliminar la fila local huérfana (solo local, sin encolar operación ni tocar el remoto) salvo que su id esté en `unconfirmedKeys(db, 'progress_photos')` (nunca borrar una mutación local sin confirmar). No se añade a `failures`.
     - `failed` → añadir el id a `failures` y conservar la fila con `path` vacío como intención reintentable.
   - `PhotoHydrationException` se lanza solo si hay fallos reales; un ciclo con únicamente objetos ausentes no lanza excepción y puede marcar «Actualizado».
   - `PhotoRepository.uploadPending`: para filas `uploaded` sin archivo local, `resolved` sigue igual; `missing` aplica la misma reconciliación local protegida y no suma `downloadFailures`/`pendingRemaining`; `failed` sigue sumando fallo como hoy.
   - `SyncStatusNotifier` no cambia: al eliminarse la fila local huérfana antes del refresh de estado, deja de contar como media pendiente.

3. **Sin cambios de esquema, dependencias ni UI**
   - No se añade estado SQL nuevo a `progress_photos` ni migración drift/Postgres.
   - No se toca `sync_state.dart`, el motor, el outbox, `_pushPhase`, el contrato remoto ni la UI.
   - No se añaden comentarios nuevos en código.

### Tareas

#### T-011 — Resultado tipado ausente/fallo en `PhotoRepository` [x]

Introducir en `lib/data/repositories/photo_repository.dart` `PhotoObjectNotFoundException`, `PhotoHydrationStatus`/`PhotoHydrationResult`, la clasificación de descarga (`resolved` / `missing` / `failed`) y adaptar `hydrateRemotePhoto`, `ensureLocal` y `ensureLocalPhoto`. En `lib/main.dart`, retirar únicamente el `downloader:` redundante de la construcción de `PhotoRepository` para que la descarga real use `_supabase` con la clasificación 404. Conservar la idempotencia y la escritura de archivo existentes. Sin dependencias, esquema ni comentarios nuevos.

#### T-012 — Reconciliación local en hidratación y fase de fotos [x]

Adaptar `lib/data/sync/sync_hydration.dart` (typedef `photoHydrator` y rama `progress_photos`) para que `missing` elimine la fila local huérfana con guarda `unconfirmedKeys`, `failed` mantenga el comportamiento de fallo actual y `PhotoHydrationException` solo se lance con fallos reales. Adaptar `PhotoRepository.uploadPending` con la misma semántica `resolved`/`missing`/`failed`. No encolar `delete` ni ejecutar operaciones remotas por `missing`. No tocar `sync_state.dart`, `sync_engine.dart` ni UI.

#### T-013 — Regresiones de ausencia, fallo real e idempotencia [x]

Ampliar `test/photo_repository_test.dart` y `test/t006_iter3_test.dart` reutilizando sus arneses (Drift en memoria, `PhotoRepository`, `DefaultHydrationSink`, `SyncEngine`, `MemRemote`/`buildEngine`):

1. `photo_repository_test.dart`: `hydrateRemotePhoto` devuelve `resolved` con path y bytes, `missing` cuando el downloader lanza `PhotoObjectNotFoundException`, `failed` con un error genérico; `uploadPending` con fila `uploaded` sin archivo local y objeto ausente elimina solo la fila local huérfana y devuelve `PhotoCycleResult` completo (`failed == 0`, `pendingRemaining == 0`), mientras que un fallo genérico conserva la fila, `path` vacío y resultado incompleto; `ensureLocal`/`ensureLocalPhoto` devuelven `null` en ausente/fallo y el path en resuelto.
2. `t006_iter3_test.dart`: ciclo completo (`runCycle`) con dos filas remotas en `progress_photos` —una sana con objeto y otra huérfana cuyo downloader lanza `PhotoObjectNotFoundException`—; verificar que no se lanza `PhotoHydrationException`, la foto sana se hidrata con archivo y bytes reales, la fila local huérfana no existe, el perfil fija `lastSuccessfulSyncAt`, `syncNeedsAttention == false`, el estado es `upToDate` y `mediaPendingCount == 0`; repetir el ciclo y comprobar idempotencia sin filas nuevas, descargas innecesarias de la sana ni pushes de `progress_photos` (en particular ningún `delete`). Añadir un caso con fallo genérico (red/permiso) que siga sin fijar fecha, con atención activa y fila local conservada.
3. No debilitar ni reescribir los tests existentes (en especial el fallo de bytes de `t006_iter3_test.dart` y la réplica de `t006_replica_test.dart`). Solo adaptar la firma del stub `photoHydrator` de `test/t006_consumers_test.dart` si el cambio de tipo lo exige, sin cambiar aserciones.

#### T-014 — Puerta de calidad y cierre documental [x]

Formatear y analizar solo los archivos permitidos; ejecutar las suites enfocadas de fotos/sync y la regresión de mutación (tratar 404 como fallo debe romper la cobertura nueva; tratar un error genérico como ausente debe romper el caso de fallo real). Ejecutar las puertas globales de `AGENTS.md` y registrar resultados literales comparando con la línea base documentada en `memory.md`, sin corregir fallos ajenos. Registrar archivos reales, resultados y decisiones en esta feature y `memory.md`. No hacer commit.

### Criterios de aceptación

#### CA-016 — Objeto ausente no bloquea hidratación ni ciclo [x]

- **Dado** una cuenta con una fila remota de `progress_photos` cuyo objeto Storage responde 404/ausente, junto con otra foto remota sana con objeto y bytes válidos,
- **cuando** se ejecuta `runCycle()`,
- **entonces** no se lanza `PhotoHydrationException`, la foto sana queda hidratada con archivo y bytes reales, la fila local huérfana desaparece y no cuenta como media pendiente, el perfil fija `lastSuccessfulSyncAt`, `syncNeedsAttention` es `false`, el estado es `SyncStatus.upToDate` y `mediaPendingCount == 0`.

#### CA-017 — Fallo real de red/permisos sigue bloqueando [x]

- **Dado** una descarga de foto que falla por red, timeout, permisos (401/403) o error genérico no clasificable como 404/not found,
- **cuando** ocurre en hidratación de pull o en `uploadPending`,
- **entonces** se trata como `failed` (no como `missing`): la fila local se conserva con `path` vacío como intención reintentable, el pull falla / `PhotoCycleResult` queda incompleto y no se fija fecha ni «Actualizado».

#### CA-018 — Reconciliación local del huérfano sin borrado remoto [x]

- **Dado** un resultado `missing` para una fila `progress_photos`,
- **cuando** el sink de hidratación o `uploadPending` lo procesa,
- **entonces** solo se elimina la fila local si no tiene una mutación local sin confirmar (`unconfirmedKeys` la protege); no se encola ningún `delete`, no se emite ninguna operación remota y ciclos repetidos son idempotentes sin filas ni archivos duplicados.

#### CA-019 — API de fotos y UI existentes preservadas [x]

- **Dado** el cambio terminado,
- **cuando** se usa `hydrateRemotePhoto`, `ensureLocal` o `ensureLocalPhoto`,
- **entonces** resuelve/actualiza `path` como antes cuando hay bytes; devuelve `missing`/`failed` y `null` de fallback cuando no; no hay cambios de UI, esquema, migraciones, dependencias ni comentarios nuevos, y las suites previas conservan sus aserciones.

#### CA-020 — Regresión con dientes y alcance mínimo [x]

- **Dado** la nueva cobertura,
- **cuando** se revierte la distinción (clasificar 404 como fallo) o se clasifica cualquier error como ausente,
- **entonces** fallan respectivamente la regresión de ciclo con huérfana y el caso de fallo real; con el fix las suites enfocadas quedan en verde y el diff solo toca los archivos permitidos.

### Archivos permitidos / esperados para US-004

#### Producción

- `lib/data/repositories/photo_repository.dart` — error/resultado tipado, clasificación de descarga, `hydrateRemotePhoto`, `uploadPending`, `ensureLocal`/`ensureLocalPhoto`.
- `lib/data/sync/sync_hydration.dart` — typedef `photoHydrator`, rama `progress_photos` y reconciliación local protegida.
- `lib/main.dart` — únicamente retirar el `downloader` redundante de `PhotoRepository` (sin cambios de UI ni de otros cableados).

#### Tests

- `test/photo_repository_test.dart` — regresiones unitarias de resultados y reconciliación local.
- `test/t006_iter3_test.dart` — regresión de ciclo completo con foto sana + huérfana y fallo real.
- `test/t006_consumers_test.dart` — solo si el compilador exige adaptar la firma del stub `photoHydrator`; sin cambiar aserciones.

#### Documentación al cerrar

- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

No modificar otros archivos. Quedan fuera `lib/data/sync/sync_state.dart`, `lib/data/sync/sync_engine.dart`, `lib/data/sync/sync_outbox.dart`, `lib/data/sync/sync_payload.dart`, `lib/data/sync/sync_records.dart`, `lib/data/sync/media_service.dart`, `lib/data/sync/supabase_gateways.dart`, el resto de repositorios/providers, `lib/data/local/`, `pubspec.yaml`, migraciones, specs, `docs/db.md` y cualquier UI.

### Comandos de verificación de US-004

```bash
flutter test test/photo_repository_test.dart test/t006_iter3_test.dart
flutter test test/photo_repository_test.dart test/t006_iter3_test.dart test/t006_replica_test.dart test/t006_iter2_test.dart test/t006_iter1_test.dart test/t006_media_test.dart test/t006_sync_cycle_test.dart test/sync_engine_test.dart
dart format --output=none --set-exit-if-changed lib/data/repositories/photo_repository.dart lib/data/sync/sync_hydration.dart lib/main.dart test/photo_repository_test.dart test/t006_iter3_test.dart
flutter analyze lib/data/repositories/photo_repository.dart lib/data/sync/sync_hydration.dart lib/main.dart test/photo_repository_test.dart test/t006_iter3_test.dart
git diff --check
flutter test
flutter analyze
```

Las suites enfocadas y los archivos tocados deben quedar en verde; las puertas globales se comparan con la línea base documentada en `memory.md` (56 errores preexistentes y 46 incidencias de análisis preexistentes; no corregirlos dentro de esta historia). Si se adapta `test/t006_consumers_test.dart`, comprobar que sus fallos preexistentes no aumentan.

### Referencias técnicas de US-004

- `lib/data/repositories/photo_repository.dart:13-45,150-253,255-275` — `PhotoUploader`/`PhotoDownloader`, `PhotoCycleResult`, `uploadPending`, `_download`, `hydrateRemotePhoto`, `ensureLocal`.
- `lib/data/sync/sync_hydration.dart:55-67,92-116,356-381,453-473` — `PhotoHydrationException`, `photoHydrator`, spec legacy de `progress_photos` y rama de hidratación.
- `lib/data/sync/sync_engine.dart:316-331,342-370,410-464` — fase de fotos, puerta de ciclo completo y `_pullPhase`.
- `lib/data/sync/sync_state.dart:260-268` — conteo de fotos pendientes (`uploaded` con `path` vacío).
- `lib/data/sync/supabase_gateways.dart:49-52` — convención existente `_isNotFound` (404/not found).
- `lib/main.dart:104-135,172-190` — cableado de `photoHydrator`, `photoRunner` y `downloader`.
- `test/photo_repository_test.dart:91-139,162-199` — arnés de `PhotoRepository`.
- `test/t006_iter3_test.dart:329-413` — arnés de foto descubierta en pull con fallo de bytes; `test/t006_replica_test.dart:98-148,276-393,488-497` — réplica con foto sana; `test/t006_consumers_test.dart:150-160` — stub de `photoHydrator` a adaptar solo si hace falta.
- Log real y diagnóstico de Supabase aportados por el usuario/coordinador el 2026-12-29. No hay referencias visuales aplicables.

### Cierre de US-004 (2026-12-29)

- **Estado:** [x] US-004, T-011..T-014 y CA-016..CA-020 terminados y verificados. **Usabilidad inmediata:** en el siguiente ciclo con sesión, una fila remota de `progress_photos` cuyo objeto falta de forma confirmada (404/not found) ya no lanza `PhotoHydrationException`; la foto sana se hidrata con archivo y bytes reales, la fila local huérfana se elimina sin encolar ni borrar en remoto, y el perfil queda con `lastSuccessfulSyncAt`, `syncNeedsAttention == false`, estado `SyncStatus.upToDate` y `mediaPendingCount == 0`. Los fallos reales de red/permisos/escritura siguen bloqueando y conservan la fila con `path` vacío. Sin cambios de UI, esquema, migraciones ni dependencias.
- **Arquitectura y patrones:** resultado tipado `PhotoHydrationStatus`/`PhotoHydrationResult` y error `PhotoObjectNotFoundException` en `PhotoRepository` (estado explícito en lugar de `null`); `Repository` sigue concentrando descarga/escritura; el `DefaultHydrationSink` traduce el resultado a reconciliación local o fallo real; `uploadPending` comparte la guarda `unconfirmedKeys` mediante `_removeLocalOrphan`; `ensureLocal`/`ensureLocalPhoto` conservan el contrato `String?`/`ProgressPhoto?`. Sin comentarios nuevos de código (solo se actualizaron comentarios existentes para reflejar la nueva semántica).
- **Archivos creados/modificados:**
  - `lib/data/repositories/photo_repository.dart` — `PhotoObjectNotFoundException`, `PhotoHydrationStatus`/`PhotoHydrationResult`, `_isNotFound` solo para `StorageException` 404/not found, `_download` con error tipado, `hydrateRemotePhoto` tipado e idempotente, `uploadPending` con `_removeLocalOrphan`, `ensureLocal`/`ensureLocalPhoto` con fallback `null`. Importa `sync_outbox.dart` para `unconfirmedKeys`.
  - `lib/data/sync/sync_hydration.dart` — typedef `photoHydrator` tipado, rama `progress_photos` con `resolved`/`missing`/`failed`, conservación de `path` local válido frente al upsert legacy, borrado local protegido por `unconfirmedKeys(db, 'progress_photos')` y `PhotoHydrationException` solo con fallos reales.
  - `lib/main.dart` — solo se retiró el bloque `downloader:` redundante de `PhotoRepository`; la descarga real pasa por `_supabase` con clasificación 404.
  - `test/photo_repository_test.dart` — 7 tests unitarios nuevos (resolved/missing/failed, `ensureLocal`/`ensureLocalPhoto`, `uploadPending` huérfano/protegido/fallo real) y `buildRepo` ampliado con `downloader`; sin cambios en aserciones previas.
  - `test/t006_iter3_test.dart` — 3 tests nuevos de ciclo completo (huérfana + sana e idempotencia, fallo real bloquea, `missing` no borra fila protegida); sin cambios en tests previos.
  - `test/t006_consumers_test.dart` — solo la firma del stub `photoHydrator` (`PhotoHydrationResult.resolved(preResolvedPhotoPath)`); aserciones intactas.
  - `docs/features/004-sync-user-consents-login.md` y `memory.md` — cierre documental.
- **Comandos y resultados reales** (logs en `/tmp/opencode/f04-us004/`):
  - `dart format` de los 6 archivos permitidos → `Formatted 6 files (4 changed) in 0.29 seconds.`; comprobación `dart format --output=none --set-exit-if-changed` → `Formatted 6 files (0 changed)`, **exit 0**.
  - `flutter test test/photo_repository_test.dart test/t006_iter3_test.dart` → `00:01 +24: All tests passed!`, **exit 0**.
  - `flutter test` (8 suites enfocadas: `photo_repository`, `t006_iter3`, `t006_replica`, `t006_iter2`, `t006_iter1`, `t006_media`, `t006_sync_cycle`, `sync_engine`) → `00:11 +117: All tests passed!`, **exit 0**.
  - `flutter test test/t006_consumers_test.dart` → `00:05 +2 -3: Some tests failed.`; los 3 fallos son los preexistentes `Bad state: No ProviderScope found` (sin aumento respecto a la línea base).
  - `flutter analyze` de los 5 archivos tocados → `No issues found! (ran in 10.3s)`, **exit 0**.
  - `git diff --check` → sin salida, **exit 0**.
  - `flutter analyze` global → **exit 1**, `46 issues found.` (13 warnings + 33 infos preexistentes, 0 errores, ninguno en los archivos de la historia), igual que la línea base.
  - `flutter test` global cortado a 580 s → **exit 124**, `09:28 +678 -56`; mismos 56 errores preexistentes y dos `Bad state: Cannot close sink while adding stream.` al apagarse. El corte ocurre antes de alcanzar `photo_repository_test.dart`/`t006_iter3_test.dart` (no aparecen en el log global), por lo que su cobertura se valida en las suites enfocadas.
- **CA-020, regresión con dientes:**
  - **Mutación 1 — 404 como fallo** (`PhotoObjectNotFoundException` devuelve `failed`): `flutter test test/t006_iter3_test.dart --plain-name 'US-004'` → **exit 1**, `00:00 +1 -2: Some tests failed.`; fallan el ciclo con huérfana y el caso de fila protegida; el fallo real sigue pasando. Log `09_mutation1_404_as_failure.log`.
  - **Mutación 2 — cualquier error como ausente** (catch genérico devuelve `missing`): `flutter test test/t006_iter3_test.dart --plain-name 'US-004'` → **exit 1**, `00:00 +2 -1: Some tests failed.`; falla solo el caso de fallo real (`Expected: null / Actual: <2026-12-01 10:00:00.000>`). Log `10_mutation2_any_error_as_missing.log`.
  - **Restauración:** `cp` + `cmp` byte a byte OK; `flutter test test/photo_repository_test.dart test/t006_iter3_test.dart test/t006_replica_test.dart test/t006_iter2_test.dart` → `00:05 +45: All tests passed!`, **exit 0** (`11_post_restore_green.log`). No se relajó ninguna aserción ni se tocó fuera de los archivos permitidos (el resto de cambios del árbol son las historias previas US-001..US-003 sin commit).
- **Decisiones nuevas:** **D-208** (resultado tipado y clasificación restrictiva a `StorageException` 404/not found; errores genéricos de downloader inyectado solo son ausentes si lanza `PhotoObjectNotFoundException`), **D-209** (`missing` elimina solo la fila local no protegida por `unconfirmedKeys` tanto en hidratación como en `uploadPending`, conservando `path` local válido frente al upsert legacy y sin operación remota), **D-210** (regresiones unitarias y de ciclo con mutaciones bidireccionales; `t006_consumers_test.dart` solo adapta la firma del stub).
- **Riesgo / fuera de alcance:** la metadata remota huérfana no se limpió dentro de US-004; Q-001 se resolvió después (2026-12-29) con confirmación explícita del usuario y un `DELETE` puntual aprobado aparte, ver Q-001 abajo. Sin commits.

## US-005 — Push seguro con padres no confirmados y limpieza de hijos obsoletos [x]

**Como** usuario que sincroniza entrenamientos y rutinas después de crearlos, editarlos o borrarlos sin conexión,  
**quiero** que el motor no empuje hijos cuyo padre siga pendiente o en dead letter y que descarte del outbox los upserts de filas locales ya borradas,  
**para** que la sincronización deje de repetir errores de clave foránea y la cola drene cuando el padre se confirme.

### Usabilidad inmediata

Al terminar la historia, en el siguiente ciclo (`processQueue()` o `runCycle()`) ningún hijo `workout_exercises`, `workout_sets`, `routine_exercises` ni `routine_sets` se intenta contra el remoto mientras su padre tenga una intención sin confirmar en `sync_queue` (pendiente en backoff, bloqueada o en dead letter). Los hijos esperan sin consumir intentos ni backoff y sin generar nuevas violaciones 23503. Cuando el padre se confirma, la cadena se empuja padre→hijo en el mismo ciclo (o en el siguiente si el padre aún no estaba vencido) y la cola drena. Los upserts locales de hijos cuyo registro ya no existe en la base local —por ejemplo, restos de `deleteWorkout`, de un `finishWorkout` sin series completadas o de `deleteRoutine`— se eliminan del outbox sin llamada remota ni DML remoto. La UI existente no cambia; el estado y la atención se siguen derivando de la cola real.

### Diagnóstico confirmado (log real y Supabase)

1. **Evidencia del log:** se repiten fallos `Fallo al sincronizar <uuid>: ... violates foreign key constraint "workout_exercises_workout_id_fkey"` (ids `e306ee11-3c2e-43f1-8dfc-f80582d0f604`, `5938d82b-1c1f-4864-aff9-e6a80e94483e`, `fcb5e320-1550-4751-a682-9f9da7e10940`, `0c97b124-1126-4ac3-942e-dc354991115c`, `53a52356-d58e-4775-95cb-f7c5f2ca6abc`, `81fd58a3-660a-4533-b980-dad1d6e0b2fe`) y `workout_sets_workout_exercise_id_fkey` (ids `7a7ebfe1-2b55-48d4-b250-d9abe0911abb`, `92cb3ec7-cf44-49b7-b638-da04359d1ea5`, `abed8ef0-c666-49ed-b09f-5fd7b828d44c`). `81fd58a3-...` ya había aparecido en el incidente de US-003, así que el arreglo de ordenación no resolvió este camino.
2. **Qué identifica el UUID del log:** `SyncEngine._pushPhase` imprime `item.id` (`lib/data/sync/sync_engine.dart:502`), el UUID de la fila de `sync_queue`, no el id de la entidad remota. En la consulta de solo lectura a Supabase del usuario `7fdced98-2cc4-474a-93de-4ef9872d17eb` hay `workouts=9` (1 `abandoned`, 8 `finished`), `workout_exercises=49`, `workout_sets=186`, `routines=11`, `routine_exercises=82` y `routine_sets=310`; ninguno de los 9 UUID del log existe como `id` en `workouts`, `workout_exercises` ni `workout_sets`. Las FK desplegadas impiden filas hijas huérfanas en remoto. Por tanto, el fallo nace del estado del outbox local, no de padres corruptos en Supabase.
3. **Causa principal confirmada — la ordenación de US-003 solo cubre los items ya vencidos:** `_pushPhase` selecciona únicamente `status == 'pending' AND nextAttemptAt <= clock()` (`sync_engine.dart:466-470`), ordena ese subconjunto por `syncEntityRank`, `createdAt`, `id` y empuja. Si el padre está en backoff (`nextAttemptAt` futuro), en `dead_letter` o no está en el lote, el hijo sí puede estar vencido y se empuja sin padre → 23503. Además, cuando el padre falla en el mismo ciclo, `blockedEntities` solo bloquea la misma entidad `tabla:entityKey` (`_entityOf`), no a sus descendientes: el hijo se intenta igualmente, recibe 23503, consume un intento y retrocede en backoff/dead letter. `retryDeadLetters()` (`sync_engine.dart:552-564`) reactiva todos los dead letter a `pending`/0/ahora; si el padre vuelve a fallar, los hijos se reintentan justo después y repiten la FK, lo que explica los fallos recurrentes incluso con el mismo id antiguo.
4. **Segunda causa de la misma familia — upserts obsoletos tras borrar el padre en local:** `WorkoutRepository.deleteWorkout` (`workout_repository.dart:879-904`) y `finishWorkout` cuando no hay series completadas (`808-853`) borran localmente padre, ejercicios y series y solo encolan `delete workouts`, confiando en el `ON DELETE CASCADE` remoto; los upserts de hijos pendientes anteriores siguen en `sync_queue`. Como `workouts` tiene rango 7 y los hijos 8/9, el borrado del padre se empuja antes que los hijos: el remoto elimina al padre y los upserts viejos de hijos fallan FK indefinidamente. En `deleteRoutine` (`routine_repository.dart:524-547`) sí se encolan deletes de hijos, pero el de `routines` (rango 4) se empuja antes que los de hijos (rangos 5/6), y el upsert antiguo de un hijo (mismo rango, `createdAt` anterior) se intenta antes que su propio delete; al fallar, `blockedEntities` bloquea ese delete de la misma entidad en el ciclo y el upsert vuelve a fallar en cada vuelta.
5. **Riesgo adicional verificado en código:** `deleteRoutine` no limpia `workouts.routine_id` en local; el `ON DELETE SET NULL` remoto solo afecta a filas ya existentes en Supabase. Un upsert posterior de un workout con `routine_id` de una rutina local ya borrada falla `workouts_routine_id_fkey` (no aparece en el log aportado, pero es la misma clase de padre obsoleto) y, al fallar el workout, sus hijos quedarían expuestos al mismo 23503. Otras restricciones (`uniq_workouts_one_active`, `uniq_we_order`, `uniq_ws_order`) pueden provocar el fallo inicial del padre, pero no son la causa de que los hijos se sigan empujando sin él; el bloqueo por dependencia las hace inocuas para los descendientes sin modificarlas.

### Plan técnico breve

- **Solo `lib/data/sync/sync_engine.dart`:** mantener la arquitectura de outbox y el contrato remoto. La corrección vive en `_pushPhase` y helpers privados del motor; no se cambian esquemas, dependencias, repositorios, payloads remotos ni UI.
- **Mapa de dependencias referenciales (única fuente en el motor):**
  - `workout_exercises.workout_id` → `workouts.id`
  - `workout_sets.workout_exercise_id` → `workout_exercises.id`
  - `routine_exercises.routine_id` → `routines.id`
  - `routine_sets.routine_exercise_id` → `routine_exercises.id`
  - `workouts.routine_id` (opcional, solo si no es nulo) → `routines.id`
- **Autocuración local antes de empujar:** para upserts de las seis tablas relacionales (`routines`, `routine_exercises`, `routine_sets`, `workouts`, `workout_exercises`, `workout_sets`), comprobar si la fila local con el `id` del payload existe. Si no existe, borrar el item de `sync_queue` aunque esté `pending` o `dead_letter`, sin operación remota, sin `buildRemoteRow` y sin consumir intentos. Esto elimina los upserts obsoletos que dejaron `deleteWorkout`, `finishWorkout` sin series y `deleteRoutine` tras el borrado local. Para un upsert de `workouts` con `routine_id` no nulo cuya rutina ya no existe en local, normalizar el payload usado en el push quitando `routine_id` (equivalente local al `ON DELETE SET NULL` remoto); no se modifica la fila local ni se emite DML remoto extra.
- **Padre sin confirmar:** cargar todas las filas restantes de `sync_queue` (`pending` y `dead_letter`, sin filtrar por `nextAttemptAt`) y contar por entidad (`tabla:syncEntityKey`, p. ej. `workouts:w1`) cuántas intenciones siguen sin confirmar. Durante el recorrido ordenado de los vencidos:
  - Un `upsert` hijo cuyo padre tiene contador > 0 se omite: el item queda intacto (`status`, `attempts`, `nextAttemptAt`), no llama a `_scheduleRetry`, no emite aviso, no suma `failed`/`deadLetters` y no consume el cupo de 50 intentos. Se añade su entidad a `blockedEntities` para que una operación posterior de esa misma entidad no se adelante; al seguir sin confirmación, el hijo volverá a omitirse en los siguientes ciclos sin gastar intentos.
  - Si el padre se confirma en el mismo ciclo (su rango siempre es menor y se procesa antes), se borra su item y se decrementa su contador; cuando llega a 0 el hijo queda habilitado y se empuja en ese mismo ciclo. Al confirmar un padre, los hijos `pending` que referencien su id se reprograman a `nextAttemptAt = clock()` si tenían un backoff futuro, sin tocar `attempts` ni `status`; los `dead_letter` no se resucitan automáticamente (ver Q-002).
  - Los fallos reales del padre siguen su curso actual (`_scheduleRetry`, backoff, dead letter, avisos); sus hijos se omiten mientras tanto sin recibir FK. Las operaciones `delete` no se bloquean por dependencia de padre (pueden borrar un hijo antes o después de su padre; el remoto las acepta como no-op si la cascada ya lo hizo), pero conservan el bloqueo por entidad existente.
  - El límite de 50 pasa a ser un cupo de **50 intentos reales de push** (`pushed + failed`): se recorre el snapshot ordenado de vencidos sin recortarlo antes y se corta al llegar a 50 intentos; los omitidos y los purgados no consumen cupo. Así 50 hijos bloqueados no pueden dejar sin turno a `goals`, `body_metrics` o `progress_photos`, y se conserva la garantía de US-003 de no empujar más de 50 items por ciclo.
- **`retryDeadLetters()` no cambia:** reactiva todos los dead letter y llama a `runCycle()`; tras el reset, el orden por rango procesa al padre antes que a sus hijos, el mapa de no confirmados se libera al confirmarse y la cadena drena en el mismo ciclo. Si el padre vuelve a fallar, los hijos siguen pendientes sin consumir intentos ni provocar FK.
- **Estado y cierre:** no se toca `sync_state.dart`; `cycleComplete` sigue siendo la única puerta que limpia `syncNeedsAttention`. Al purgarse upserts obsoletos (incluidos dead letter), los contadores reales de la cola reflejan la recuperación en el siguiente refresh/ciclo completo.
- **Fuera de alcance:** resurrección automática de dead letter de hijos (Q-002), DML remoto (no hace falta: las FK garantizan consistencia y los datos remotos existentes son válidos), cambios en restricciones únicas, purga de otras tablas, cambios en repositorios o UI, migraciones y dependencias.

### Tareas

#### T-015 — Bloqueo de hijos por padre sin confirmar y cupo de 50 intentos [x]

Modificar únicamente `_pushPhase` y helpers privados de `lib/data/sync/sync_engine.dart`: definir el mapa de dependencias, construir el contador de entidades sin confirmar desde todas las filas `pending`/`dead_letter` de `sync_queue`, omitir los `upsert` hijos con padre sin confirmar sin modificar el item ni consumir intentos (añadiendo su entidad a `blockedEntities` para conservar el FIFO de la misma entidad), liberar el contador al confirmar el padre, reprogramar `nextAttemptAt = clock()` en hijos `pending` del padre confirmado, y aplicar el cupo de 50 a intentos reales de push en lugar de a entradas del snapshot. Conservar intactos `processQueue`, `runCycle`, `retryDeadLetters`, `_scheduleRetry`, `_entityOf`, `blockedEntities`, avisos, contadores y US-003. No tocar `sync_records.dart`, `sync_payload.dart`, `sync_outbox.dart` ni `sync_hydration.dart`.

#### T-016 — Purgar upserts locales obsoletos y normalizar `workouts.routine_id` [x]

En el mismo motor, antes de seleccionar los vencidos: recorrer los `upsert` de las seis tablas relacionales en `sync_queue` (`pending` y `dead_letter`), comprobar la existencia de la fila local por `id` y eliminar el item por id si la fila ya no existe, sin push, sin conteo de intentos y sin operación remota. Para `workouts` con `routine_id` no nulo y rutina local ausente, normalizar el payload usado en `buildRemoteRow` eliminando `routine_id` (sin mutar la fila local ni emitir un delete/update remoto adicional). Mantener el resto de tablas y operaciones intactos; un payload no decodificable o sin `id` no se purga por esta regla.

#### T-017 — Regresiones de backoff, dead letter, hijos obsoletos y cupo [x]

Ampliar `test/t006_sync_cycle_test.dart` con un grupo `US-005`, reutilizando Drift en memoria, `queueItem(createdAt:)`, reloj mutable, `FakeBackend` y `ReferentialBackend`/`us003Engine` sin reescribir ni debilitar las aserciones de US-001..US-003:

1. **Caso real padre en backoff:** padre `workouts` `pending` con `attempts: 1` y `nextAttemptAt = now + 30s`; hijos `workout_exercises` y `workout_sets` `pending` vencidos a `now` y con el mismo `createdAt`; remoto fake vacío con validación FK. Al ejecutar `processQueue()`: cero intentos a hijos, `violations` vacío, hijos `pending` con `attempts == 0` y su `nextAttemptAt` sin cambios. Avanzar el reloj a `now + 30s` y repetir `processQueue()`: orden exacto `workouts → workout_exercises → workout_sets`, cero violaciones y cola vacía. Repetir al menos con la cadena `routines → routine_exercises → routine_sets` o parametrizar ambas.
2. **Caso real padre en dead letter y liberación:** padre `dead_letter` (`attempts: 11`, `nextAttemptAt` futuro) + hijos vencidos `pending`; `processQueue()` no intenta hijos ni registra FK y los hijos conservan `attempts == 0`. Después, en el arnés con ciclo completo (`FakeBackend` + perfil con identidad de adopción resuelta) ejecutar `retryDeadLetters()`: el padre se reactiva, se empuja primero, los hijos después, cero violaciones y cola vacía. Incluir el caso de fallo del padre en el mismo ciclo (tabla del padre fallando): hijos intactos, `attempts == 0`, sin FK, y entidad independiente avanzando.
3. **Hijos obsoletos tras borrado local:** cola con `delete workouts` (o `delete routines` + deletes de hijos) y upserts antiguos de hijos —uno `pending` y otro `dead_letter`— cuyas filas locales ya no existen. Al ejecutar `processQueue()`: los upserts obsoletos desaparecen sin llegar al backend/FK, los deletes legítimos se empujan (los de hijos no quedan bloqueados por un upsert purgado) y la cola queda vacía. Añadir el caso de upsert de `workouts` con `routine_id` de rutina local inexistente: el push se acepta sin violar una FK `workouts_routine_id_fkey` simulada y la fila enviada no referencia la rutina borrada.
4. **Cupo 50 y no inanición:** 50 hijos vencidos bloqueados por un padre en backoff más `body_metrics` independientes (p. ej. 1 o varios); el ciclo empuja los `body_metrics` (hasta 50 intentos reales) y los hijos bloqueados permanecen `pending` con `attempts == 0`; verificar también que un fallo real sigue consumiendo cupo y que no se superan 50 intentos por ciclo.

Los tests nuevos deben fallar con el código actual: el caso 1 reproduce las violaciones 23503 y consume intentos; el 3 empuja upserts obsoletos y falla FK; el 4 deja sin turno a los `body_metrics` por el `take(50)` previo. No simulan Supabase real: `ReferentialBackend` puede ampliarse solo para validar `workouts.routine_id` cuando no sea nulo, conservando los índices y aserciones de US-003.

#### T-018 — Puerta de calidad, mutaciones y cierre documental [x]

Formatear y analizar solo los archivos permitidos; ejecutar la regresión US-005, US-003 y las suites enfocadas de sincronización, más `git diff --check` y las puertas globales de `AGENTS.md` comparando con la línea base documentada en `memory.md` sin corregir incidencias ajenas. Verificar mutaciones: (a) retirar el bloqueo por padre sin confirmar debe romper CA-021/CA-022 con FK y consumo de intentos; (b) volver a recortar el snapshot con `take(50)` antes de omitir bloqueados debe romper la guarda de cupo; (c) retirar la purga de upserts locales obsoletos debe romper el caso de hijos huérfanos. Restaurar el fix byte a byte y documentar resultados literales, archivos reales y decisiones en esta feature y `memory.md`. No hacer commit.

### Criterios de aceptación

#### CA-021 — Padre en backoff no permite empujar hijos [x]

- **Dado** un padre `workouts` (y el caso equivalente `routines`) pendiente en backoff con `nextAttemptAt` futuro y sus hijos `workout_exercises`/`workout_sets` (o `routine_exercises`/`routine_sets`) vencidos y pendientes, con remoto fake vacío y validación de FK,
- **cuando** se ejecuta `processQueue()`,
- **entonces** no se intenta ningún hijo, `violations` está vacío, los hijos permanecen `pending` con `attempts == 0` y su `nextAttemptAt` intacto, y el padre no se modifica.

#### CA-022 — Padre en dead letter se libera y la cadena drena sin FK [x]

- **Dado** un padre en `dead_letter` (`attempts: 11`) y sus hijos vencidos `pending`, y después de que el padre sea liberado por el camino existente (`retryDeadLetters()`),
- **cuando** se ejecuta el ciclo antes y después de la liberación,
- **entonces** antes no hay intentos ni violaciones de hijos y sus `attempts` siguen en 0; después se empuja en orden padre→hijo→serie, sin violaciones 23503, sin nuevos dead letter por dependencia y la cola queda vacía.

#### CA-023 — Un fallo del padre bloquea a sus descendientes sin consumir intentos [x]

- **Dado** un padre vencido que falla en el ciclo (red/restricción simulada por el backend) y sus hijos vencidos pendientes, junto con una entidad independiente,
- **cuando** se ejecuta `processQueue()`,
- **entonces** el padre recibe su backoff habitual y bloquea su entidad; los hijos no se intentan, no reciben FK y conservan `attempts == 0`; la entidad independiente puede empujarse y el cupo de 50 se mantiene.

#### CA-024 — Upserts locales obsoletos se purgan y `routine_id` huérfano se normaliza [x]

- **Dado** una cola con upserts antiguos de hijos (o padres) cuyas filas locales ya no existen, incluidos `dead_letter`, y un upsert de `workouts` cuyo `routine_id` apunta a una rutina local inexistente,
- **cuando** se ejecuta el push,
- **entonces** los upserts obsoletos se eliminan de `sync_queue` sin operación remota, sin `buildRemoteRow` y sin consumir intentos; los deletes legítimos se empujan sin quedar bloqueados por esos upserts; el workout se empuja sin `routine_id` obsoleto (sin `workouts_routine_id_fkey`) y no se ejecuta DML remoto adicional.

#### CA-025 — Cupo de 50 intentos reales y comportamiento previo preservado [x]

- **Dado** 50 hijos vencidos bloqueados por un padre no confirmado más items independientes vencidos, y el conjunto de regresiones de US-003,
- **cuando** se ejecuta el push,
- **entonces** los bloqueados no consumen cupo ni intentos y los independientes se empujan hasta el máximo de 50 intentos reales; el orden referencial, la frontera de 52 items, el bloqueo por entidad, backoff, dead letter, avisos y contadores de US-003 se conservan sin reescribir sus aserciones.

#### CA-026 — Regresión con dientes y alcance mínimo [x]

- **Dado** la nueva cobertura,
- **cuando** se retira temporalmente el bloqueo por padre, se vuelve al `take(50)` previo o se desactiva la purga de obsoletos,
- **entonces** fallan los casos correspondientes (FK/consumo de intentos, inanición de independientes, upserts obsoletos empujados); con el fix restaurado todo pasa y el diff atribuible a US-005 solo toca `lib/data/sync/sync_engine.dart`, `test/t006_sync_cycle_test.dart` y la documentación viva, sin dependencias, migraciones, UI, cambios de esquema ni DML remoto.

### Archivos permitidos / esperados para US-005

#### Producción

- `lib/data/sync/sync_engine.dart` — único archivo de producción: helper privado de dependencias/estado de outbox, purga local de upserts obsoletos, normalización de `workouts.routine_id`, bloqueo por padre sin confirmar, reprogramación de hijos `pending` y cupo de 50 intentos dentro de `_pushPhase`. Conserva US-002 y US-003.

#### Tests

- `test/t006_sync_cycle_test.dart` — único archivo de tests: grupo US-005, reloj mutable, helpers de siembra estrictamente necesarios y ampliación compatible de `ReferentialBackend` para la FK opcional `workouts.routine_id` (sin romper índices ni aserciones previas).

#### Documentación al cerrar

- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

No modificar otros archivos. Quedan fuera `lib/data/sync/sync_records.dart`, `sync_outbox.dart`, `sync_payload.dart`, `sync_hydration.dart`, `sync_state.dart`, `lib/data/repositories/workout_repository.dart`, `routine_repository.dart`, `photo_repository.dart`, otros repositorios/providers, `lib/data/local/`, `pubspec.yaml`, migraciones, specs, `docs/db.md`, UI y cualquier DML/DDL remoto o de Storage.

### Comandos de verificación de US-005

```bash
dart format lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-005'
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'
flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart test/t006_replica_test.dart test/t006_iter1_test.dart test/t006_iter2_test.dart
dart format --output=none --set-exit-if-changed lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
git diff --check
flutter test
flutter analyze
```

Las suites enfocadas y los archivos tocados deben quedar en verde. Las puertas globales se comparan con la línea base ya documentada en `memory.md` (56 errores preexistentes y 46 incidencias de análisis preexistentes); si reaparecen, se reportan literalmente sin corregirlos dentro de esta historia. Las pruebas de mutación de T-018 se documentan aparte con restauración byte a byte del fix.

### Referencias técnicas de US-005

- `lib/data/sync/sync_engine.dart:466-514` — `_pushPhase` actual: filtro de vencidos, orden, `blockedEntities`, bucle `due.take(50)` y log de `item.id`; `:516-526` `_entityOf`; `:532-548` `_scheduleRetry`; `:552-564` `retryDeadLetters`.
- `lib/data/sync/sync_records.dart:8-27` — `syncEntityOrder` y `syncEntityRank` (routines=4 < routine_exercises=5 < routine_sets=6; workouts=7 < workout_exercises=8 < workout_sets=9); solo lectura.
- `lib/data/sync/sync_outbox.dart:392-412` — `unconfirmedKeys` y criterio de `pending`/`dead_letter`; referencia de estado de cola, no editable.
- `lib/data/repositories/workout_repository.dart:808-853,879-904` — `finishWorkout` sin series y `deleteWorkout`, que borran hijos localmente y encolan solo el delete del padre.
- `lib/data/repositories/routine_repository.dart:524-547` — `deleteRoutine` y `_deleteExerciseCascade`.
- `supabase/migrations/20260929194019_0001_esquema.sql:32-47`, `20261020225452_routines.sql:8-36`, `20261020225454_routine_sets.sql:9-10` — FK remotas y acciones `ON DELETE CASCADE`/`SET NULL`; no se editan.
- `test/t006_sync_cycle_test.dart:23-97,146-159,1020-1236` — `FakeBackend`, `ReferentialBackend`, `queueItem(createdAt:)`, `us003Engine`, `seedUs003` y grupo US-003 reutilizables; `test/sync_engine_test.dart` se ejecuta como regresión y no se edita.
- Log real aportado por el usuario/coordinador y consulta de solo lectura a Supabase el 2026-12-29 (conteos de tablas y comprobación de UUID del log; sin credenciales impresas, sin DML/DDL). No hay referencias visuales aplicables.

### Cierre de US-005 (2026-12-29)

- **Estado:** `[x]` US-005, T-015..T-018 y CA-021..CA-026 completados y verificados. Sin dependencias, migraciones, cambios de esquema, UI, DML/DDL remoto ni commits.
- **Arquitectura y patrones aplicados:** se conserva la arquitectura de outbox y el contrato del motor. En `lib/data/sync/sync_engine.dart`, `_pushPhase` ejecuta la autocuración local de upserts obsoletos, construye el contador de entidades sin confirmar (`pending`/`dead_letter`, sin filtro de `nextAttemptAt`) y recorre el snapshot ordenado de vencidos con cupo de 50 intentos reales (`pushed + failed`). El mapa `_relationalParentRefs` es la única fuente de dependencias (`workout_exercises→workouts`, `workout_sets→workout_exercises`, `routine_exercises→routines`, `routine_sets→routine_exercises`, `workouts.routine_id→routines` opcional). Los hijos omitidos no se modifican ni consumen cupo; al confirmar el padre se decrementa su contador, se reprograma `nextAttemptAt = clock()` de sus hijos `pending` con backoff futuro y los hijos ya vencidos se empujan en el mismo ciclo por el orden referencial. Los `delete` conservan su bloqueo por entidad pero no se bloquean por dependencia de padre. La normalización de `workouts.routine_id` se aplica solo al payload enviado a `buildRemoteRow`, sin mutar la fila local ni emitir DML adicional. `sync_state.dart`, `sync_records.dart`, `sync_payload.dart`, `sync_outbox.dart`, `sync_hydration.dart`, repositorios, UI y esquemas quedan intactos.
- **Decisión D-215 (autocuración local acotada por evidencia de borrado):** la purga local de upserts `pending`/`dead_letter` de las seis tablas relacionales exige, además de la ausencia de la fila local, evidencia de borrado: un `delete` encolado en la misma tabla o en una tabla ancestro de la FK, o un padre cuyo upsert ya no está en la cola (los hijos purgados en orden de rango propagan la evidencia a sus descendientes). Esta condición es necesaria porque `test/t006_replica_test.dart` (fuera de los archivos permitidos) encola el ledger legacy de rutinas sin filas locales y debe seguir siendo verde; con la purga sin condición, ese fixture y las regresiones de orden se rompían. En los caminos reales de `deleteWorkout`, `finishWorkout` sin series y `deleteRoutine` hay `delete` en cola o padre ausente; los upserts huérfanos se eliminan de `sync_queue` sin `buildRemoteRow`, sin push y sin consumir intentos.
- **Decisión D-216 (regresiones y mutaciones bidireccionales):** grupo `US-005` en `test/t006_sync_cycle_test.dart` con 9 tests: backoff workout y routine, dead letter + `retryDeadLetters()`, fallo del padre con entidad independiente, purga de obsoletos + deletes legítimos (workouts y rutinas), `workouts.routine_id` huérfano normalizado y dos guardas de cupo (éxito y fallo real, 50 intentos máximo). Se amplió `ReferentialBackend` de forma compatible para simular `workouts_routine_id_fkey` solo cuando `routine_id` no es nulo, y `queueItem` acepta `attempts/status/nextAttemptAt` opcionales; no se reescribió ni debilitó ninguna aserción previa.
- **Comandos y resultados literales** (logs en `/tmp/opencode/f04-us005/`):
  - `dart format lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` → `Formatted 2 files (2 changed)`; `dart format --output=none --set-exit-if-changed ...` → `Formatted 2 files (0 changed)`, **exit 0**.
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-005'` → `00:01 +9: All tests passed!`, **exit 0** (`01_us005.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'` → `00:01 +4: All tests passed!`, **exit 0** (`02_us003.log`).
  - `flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart test/t006_replica_test.dart test/t006_iter1_test.dart test/t006_iter2_test.dart` → `00:11 +93: All tests passed!`, **exit 0** (`03_focused.log`).
  - `flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` → `No issues found! (ran in 4.2s)`, **exit 0** (`04_analyze.log`).
  - `git diff --check` → sin salida, **exit 0**.
  - `flutter analyze` global → **exit 1**, `46 issues found. (ran in 8.1s)`, igual que la línea base (`09_analyze_global.log`).
  - `flutter test` global → **exit 124** (cortado a 580 s), `09:29 +687 -56` con dos `Bad state: Cannot add event while adding stream.` al apagarse; mismos 56 errores preexistentes que la línea base (`10_test_global.log`).
- **Mutaciones (CA-026):**
  - **(a) Retirar bloqueo por padre:** `flutter test ... --plain-name 'US-005'` → **exit 1**, `00:01 +3 -6: Some tests failed.`; fallan backoff workout/routine, dead letter, fallo del padre y ambas guardas de cupo con FK y consumo de intentos (`Actual: ['workout_exercises', 'workout_sets']`, `['routine_exercises', 'routine_sets']`) (`05_mutation_a_no_block.log`).
  - **(b) Volver a `due.take(50)`:** → **exit 1**, `00:01 +7 -2: Some tests failed.`; fallan solo las dos guardas de cupo por inanición de `body_metrics` (`Expected: ['body_metrics', 'body_metrics'] / Actual: []` y `Expected length <50> / Actual: []`) (`06_mutation_b_take50.log`).
  - **(c) Retirar purga de obsoletos:** → **exit 1**, `00:01 +7 -2: Some tests failed.`; fallan los dos casos de obsoletos, con push del upsert obsoleto (`workouts, workout_exercises`) y FK `routine_exercises_routine_id_fkey` (`07_mutation_c_no_purge.log`).
  - **Restauración:** `cp` + `cmp` byte a byte y `sha256sum -c` OK (`1ef9057d...`); `flutter test ... --plain-name 'US-005'` → `00:01 +9: All tests passed!`, **exit 0** (`08_post_restore_us005.log`). Sin relajar aserciones ni tocar archivos fuera de alcance; sin commits.
- **Riesgo / decisión abierta:** la purga local no elimina upserts raíz sin fila local cuando ya no queda ni `delete` ni padre ausente en la cola (estado histórico ya drenado); se conservó la condición de evidencia para no romper fixtures legacy fuera de alcance. Los dead letter de hijos no se resucitan automáticamente (Q-002 confirmado: se usa `retryDeadLetters()`); los obsoletos en `dead_letter` sí se purgan localmente (Q-003 confirmado).

## US-006 — Autocuración de hijos cuyo padre no está en cola ni en remoto [x]

**Como** usuario que sincroniza entrenamientos y rutinas después de borrar o editar datos, con restos persistidos de ciclos anteriores en la base local,  
**quiero** que el motor descarte del outbox los upserts de hijos cuyo padre no existe en local y no está en cola, bloquee los que tienen padre local sin estar encolado y purgue en el mismo ciclo los que el remoto rechaza con FK 23503 sin padre local,  
**para** que la cola deje de repetir errores `workout_exercises_workout_id_fkey`/`workout_sets_workout_exercise_id_fkey` y drene sin bucles ni dead letters artificiales.

### Usabilidad inmediata

Al terminar la historia, en el siguiente ciclo de push (`processQueue()` o `runCycle()`): si un `upsert` hijo (`workout_exercises`, `workout_sets`, `routine_exercises` o `routine_sets`) tiene un padre que no está en `sync_queue` en `pending`/`dead_letter` y tampoco existe en local, el item se elimina solo del outbox local, sin llamada remota, sin `buildRemoteRow`, sin consumir intentos/cupo y sin DML remoto. Si el padre no está en cola pero sí existe en la tabla local, el hijo queda bloqueado ese ciclo (`attempts` intactos, mismo `nextAttemptAt`) sin empujarse ni generar FK; si el padre sí está en cola, se conserva el bloqueo US-005. Si un `upsert` hijo llega al remoto y recibe `PostgrestException` con `code == '23503'`: cuando el padre no existe en local, el item se elimina de `sync_queue` en el mismo ciclo sin reintento ni dead letter; cuando el padre existe en local, se mantiene el backoff normal de `_scheduleRetry`. `workouts.routine_id` sigue siendo un padre opcional y conserva la normalización de US-005 (no se purga preventivamente por rutina local ausente). La UI existente no cambia; los contadores de pendientes y dead letters se derivan de la cola real ya limpia.

### Diagnóstico confirmado (log real, SQlite del dispositivo y Supabase en solo lectura)

1. **Log real persistente tras US-005:** se siguen repitiendo `Fallo al sincronizar <uuid>: PostgrestException(... code: 23503 ... violates foreign key constraint "workout_sets_workout_exercise_id_fkey", ... Key is not present in table "workout_exercises")` y la variante `workout_exercises_workout_id_fkey`. Los UUID del log (`abed8ef0-...`, `92cb3ec7-...`, `7a7ebfe1-...`, `053d99e1-...`, `5938d82b-...`, `fcb5e320-...`, `0c97b124-...`, `53a52356-...`, `81fd58a3-...`) son `sync_queue.id`, no ids remotos.
2. **Estado real de la réplica local** (copia de solo lectura de `hevywork.sqlite` extraída del dispositivo, `PRAGMA user_version = 22`, sin modificar el dispositivo): la cola tiene 30 items: 5 `upsert workout_exercises` (todos con `workout_id = 91030770-9be5-42fd-a451-3d8b7b80d1a4`, `attempts = 9`, `next_attempt_at` 19:37:35–36 UTC), 24 `upsert workout_sets` (20 bajo esos 5 ejercicios y 4 bajo `workout_exercise_id = 2408595e-55c7-463a-9d49-9cb6effa7825`, `attempts = 5..9`) y 1 `delete workouts` de `6c691fdc-6d35-468f-84f9-1129551d3313` (`attempts = 0`). En las tablas locales **no existen** los workouts `91030770-...` ni `96f9acf6-1d90-4526-b75f-bb029f540a6d`, ni el ejercicio `2408595e-...`; sin embargo, sí existen 5 ejercicios huérfanos de `91030770-...` (15b97bc4, d7728059, bc9e08f2, e7e29cb8, 14f6e513), 7 ejercicios huérfanos de `96f9acf6-...` sin cola pendiente y 4 series huérfanas de `2408595e-...` con upsert en cola. Ninguno de esos 5 `workout_exercises` upsert tiene fila de padre local ni item de padre en `sync_queue`; ninguno de los 4 `workout_sets` bajo `2408595e-...` tiene fila de padre local ni item de padre en cola.
3. **Comprobación remota de solo lectura** (`user_id = 7fdced98-2cc4-474a-93de-4ef9872d17eb`): `workouts = 10`, `workout_exercises = 57`, `workout_sets = 217`; ninguno de los ids huérfanos locales existe en remoto y no hay filas huérfanas remotas. El workout `6c691fdc-...` sí existe en remoto y su `delete` local pendiente lo eliminará con la cascada remota. No se propone ni ejecuta DML/DDL remoto.
4. **Causa raíz en el motor (por qué US-005 no lo detiene):**
   - `_pushPhase` solo bloquea un hijo cuando `unconfirmed[parentEntity] > 0`; `_unconfirmedEntityCounts` cuenta únicamente items de `sync_queue` en `pending`/`dead_letter`. Si el padre no está en la cola (nunca encolado, purgado o ya confirmado y ausente en remoto), el hijo es empujado y recibe 23503; el `catch` lo manda a `_scheduleRetry` y repite el ciclo hasta `dead_letter`.
   - `_purgeObsoleteRelationalUpserts` solo purga cuando la **propia** fila local del hijo ya no existe y hay evidencia de borrado (`_hasDeletionEvidence`). Los hijos huérfanos del dispositivo sí tienen fila local (aunque su padre no), por lo que nunca se purgan; además la evidencia de borrado puede desaparecer cuando el `delete` del padre ya drenó.
   - `_payloadForPush` solo normaliza el `routine_id` opcional de `workouts`; no valida que el padre requerido exista localmente/remotamente ni recupera padres ausentes.
   - Los mismos ids del log coinciden con los items de la cola local (p. ej. `abed8ef0-...` = upsert de la serie `ae902b0d-...` con padre `2408595e-...`; `5938d82b-...` = upsert del ejercicio `15b97bc4-...` con padre `91030770-...`), lo que cierra la cadena log→cola→filas huérfanas.
5. **Nota de origen de los huérfanos locales:** los restos de `91030770-...` son del 2026-12-22 y los de `96f9acf6-...` del 2026-12-29 16:38–16:42 UTC, anteriores a la instalación actual (lastUpdate 13:33 local); `reconcileAbsences` protege por fila las mutaciones `pending`/`dead_letter`, de modo que puede borrar un padre ausente en remoto mientras conserva hijos protegidos, y los JOIN de propietario no vuelven a ver hijos cuyo padre falta. US-006 autocura la cola para cualquier origen; limpiar filas locales huérfanas sin cola queda fuera de alcance.

### Ajuste de alcance de ejecución (2026-12-30)

El encargo del coordinador para ejecutar US-006 acotó la política respecto a la planificación inicial: **no** se re-encola el padre desde la réplica local ni se usa `legacyAdoptionPayload`, y la comprobación preventiva mira solo el padre directo de `_relationalParentRefs` (sin alcanzabilidad de toda la cadena ancestral). La política ejecutada es: purgar si el padre directo no está encolado y no existe en local; bloquear ese ciclo si el padre directo no está encolado pero sí existe en local; conservar el bloqueo US-005 si el padre está en cola; ante FK 23503 purgar en el mismo ciclo si el padre directo no existe en local y mantener backoff normal si existe. `workouts.routine_id` es padre opcional y queda excluido del pase preventivo para preservar la normalización verde de US-005. Las decisiones de planificación D-217/D-218/D-219 quedan como historial superadas por D-220/D-221/D-222.

### Plan técnico ejecutado

- Único archivo de producción: `lib/data/sync/sync_engine.dart`; `_relationalParentRefs` sigue siendo la única fuente de dependencias. Se añadió `_requiredParentTables` (`workout_exercises`, `workout_sets`, `routine_exercises`, `routine_sets`) y el helper `_relationalParentOf(table, payload)` que devuelve `(table, id)` del padre directo.
- **Pase preventivo directo (`_purgeOrphanRelationalUpserts`):** se invoca en `_pushPhase` justo después de `_purgeObsoleteRelationalUpserts()` y antes de `_unconfirmedEntityCounts()`. Lee los items `pending`/`dead_letter`, construye el mapa de entidades encoladas y recorre en orden de rango los `upsert` de las cuatro tablas hijas con payload decodificable. Si el padre directo tiene item en cola, deja el item para el bloqueo US-005. Si no está en cola y `_localRelationalRowExists(parent.table, parent.id)` es falsa, elimina solo ese item de `sync_queue` y descuenta su entidad del mapa (sin añadirlo a bloqueados); los descendientes se procesan después gracias al orden de rango y caen en la misma pasada cuando corresponde. Si no está en cola pero el padre local existe, añade el id a bloqueados; el bucle de `_pushPhase` añade la entidad a `blockedEntities` y hace `continue` sin push, sin `buildRemoteRow` y sin consumir intentos ni cupo. `workouts` con `routine_id` no entra en el pase preventivo.
- **Recuperación acotada ante FK 23503 (`_purgeForeignKeyOrphan`):** en el `catch` de `_pushPhase`, solo si el error es `PostgrestException` con `code == '23503'`, el item es `upsert` y el payload permite derivar el padre directo: si el padre no existe localmente, elimina el item de `sync_queue` y hace `continue` (sin `_scheduleRetry`, sin dead letter y sin contar como fallo); si el padre existe localmente, devuelve `false` y sigue el `_scheduleRetry` normal con backoff. Cualquier otro error o item no atribuible conserva el camino existente. `ReferentialBackend` de los tests existentes lanza `StateError`, no `PostgrestException`, por lo que sus regresiones US-005 conservan el comportamiento previo; los tests nuevos de CA-030/CA-031 simulan explícitamente `PostgrestException(code: '23503')`.
- **Límites preservados:** `_purgeObsoleteRelationalUpserts`, `_hasDeletionEvidence`, `_ancestorTablesOf`, `_unconfirmedEntityCounts`, `_parentEntityOf`, `_payloadForPush`, `_releaseConfirmedParent`, `_reschedulePendingChildrenOf`, `_localRelationalRowExists`, `_decodePayload`, `_entityOf`, `_scheduleRetry`, `retryDeadLetters`, el cupo de 50 intentos reales, avisos y contadores quedan intactos. No se toca `sync_outbox.dart`, `sync_hydration.dart`, repositorios, esquemas, migraciones, UI ni dependencias.
- **Fuera de alcance:** re-encolar padres desde local, alcanzabilidad de cadenas ancestrales, borrar filas locales huérfanas sin cola, resucitar `dead_letter`, DML/DDL remoto, cambios en `reconcileAbsences`/hidratación, repositorios, UI, migraciones o dependencias.

### Tareas

#### T-019 — Pase preventivo directo, bloqueo local y recuperación FK 23503 [x]

Implementado en `lib/data/sync/sync_engine.dart`: pase preventivo de upserts hijos con padre directo no encolado (purga si falta en local, bloqueo sin intentos si existe en local, US-005 si está en cola), exclusión de `workouts.routine_id` opcional y purga/backoff acotados en el `catch` ante `PostgrestException` 23503. No se modificó la purga US-005 ni otros archivos de producción.

#### T-020 — Regresiones US-006 con dientes en `test/t006_sync_cycle_test.dart` [x]

Grupo `US-006` con 6 tests (CA-027..CA-031 más una regresión combinada de bloqueo previo, obsoletos e independientes) reutilizando Drift en memoria, reloj mutable, `FakeBackend`, `ReferentialBackend`, `us003Engine`, `seedUs003` y `queueItem(createdAt:)`; se añadieron helpers mínimos de siembra local y un fake de push que lanza `PostgrestException(code: '23503')` para CA-030/CA-031. No se reescribió ni debilitó ninguna aserción previa; el import añadido es `PostgrestException` desde `supabase_flutter` (dependencia ya aprobada).

#### T-021 — Puerta de calidad, mutaciones y cierre documental [x]

Se ejecutaron format, suites US-006/US-005/US-003, suites enfocadas, análisis de los dos archivos, `git diff --check`, análisis global y test global comparados con la línea base. Se ejecutaron mutaciones de prevención, recuperación FK y bloqueo local con restauración byte a byte del fix. Se actualizaron solo esta feature y `memory.md`; sin commits.

### Criterios de aceptación

#### CA-027 — Hijo huérfano sin padre en cola ni en local se purga antes del push [x]

- **Dado** un `upsert` hijo vencido (`workout_exercises`) con fila local propia y padre ausente tanto de `sync_queue` como de la tabla local, con remoto vacío y un item independiente `body_metrics` en cola,
- **cuando** se ejecuta `processQueue()`,
- **entonces** el item huérfano se elimina de `sync_queue` sin llamada al backend, sin `buildRemoteRow`, sin incrementar `attempts`, sin consumir cupo y sin añadirse a `blockedEntities`, `violations` permanece vacío y el item independiente avanza y se confirma. Verificado en `CA-027 purga hijo sin padre en cola ni local y otros avanzan`; repetir `processQueue()` no recrea el item.

#### CA-028 — Hijo con padre local no encolado se bloquea sin intentos ni FK [x]

- **Dado** un `upsert` hijo vencido cuyo padre directo no está en `sync_queue` pero sí existe en la tabla local, junto a un item independiente,
- **cuando** se ejecuta `processQueue()`,
- **entonces** el hijo permanece `pending` con `attempts == 0` y `nextAttemptAt` intacto, no se intenta contra el backend ni genera `violations`, y los independientes avanzan. Verificado en `CA-028 bloquea hijo con padre local inexistente en cola`.
- **Actualización justificada en US-007 (D-224, Q-006 aprobada):** la política anterior de bloqueo con `attempts == 0` queda superada porque ese estado es el normal de un padre ya sincronizado y bloqueaba indefinidamente ediciones de hijos. El test se renombró `CA-028 revisada: hijo con cadena local completa se intenta y aplica backoff`: con cadena local completa el hijo se intenta y, si el backend lo rechaza, queda `pending`, `attempts == 1` y `nextAttemptAt > now`; CA-031 sigue cubriendo el 23503 con padre local.

#### CA-029 — Hijos huérfanos sin padre local se purgan en todas las tablas hijas [x]

- **Dado** upserts vencidos de `workout_sets` con `workout_exercise_id` inexistente en cola/local, `routine_exercises` con `routine_id` inexistente y `routine_sets` con `routine_exercise_id` inexistente, con sus correspondientes filas locales huérfanas,
- **cuando** se ejecuta `processQueue()`,
- **entonces** los tres items se eliminan de `sync_queue` en la misma pasada sin push, sin intentos y sin violaciones. Verificado en `CA-029 purga hijos sin padre en cola ni local en todas las tablas hijas`.

#### CA-030 — FK 23503 con padre ausente local se purga en el mismo ciclo [x]

- **Dado** un `upsert` hijo cuyo padre se empuja primero desde la cola (en remoto vacío) sin existir la fila local del padre, y el backend inyectado lanza `PostgrestException(code: '23503')` al empujar el hijo,
- **cuando** se ejecuta `processQueue()`,
- **entonces** el hijo se elimina de `sync_queue` en el mismo ciclo, no queda en `pending` con reintento ni en `dead_letter`, `attempts` no se persiste y un segundo `processQueue()` no reintenta el item; solo el padre quedó empujado. Verificado en `CA-030 purga hijo con FK 23503 si el padre no existe localmente`.

#### CA-031 — FK 23503 con padre local existente conserva backoff normal [x]

- **Dado** un `upsert` hijo cuyo padre existe en la tabla local y se empuja primero, y el backend inyectado lanza `PostgrestException(code: '23503')` al empujar el hijo,
- **cuando** se ejecuta `processQueue()`,
- **entonces** el hijo no se purga: permanece `pending`, `attempts` pasa a 1 y `nextAttemptAt` es futuro (backoff normal). Verificado en `CA-031 mantiene backoff normal con FK 23503 y padre local existente`.

#### CA-032 — Regresión previa, mutaciones y alcance mínimo [x]

- **Dado** las regresiones de US-001..US-005 y `test/t006_replica_test.dart`,
- **cuando** se ejecutan con el fix aplicado y se prueban mutaciones,
- **entonces** siguen verdes sin reescribir ni debilitar aserciones; el bloqueo por padre en cola, `retryDeadLetters()`, la purga de obsoletos, el orden referencial, el cupo de 50 y el ledger legacy se preservan. Las mutaciones documentadas abajo rompen exclusivamente los casos esperados y el fix se restaura byte a byte; el diff atribuible a US-006 solo toca `lib/data/sync/sync_engine.dart`, `test/t006_sync_cycle_test.dart`, `docs/features/004-sync-user-consents-login.md` y `memory.md`, sin dependencias, migraciones, esquemas, UI, repositorios, hidratación, outbox ni DDL/DML remoto.

### Archivos permitidos / esperados para US-006

#### Producción

- `lib/data/sync/sync_engine.dart` — único archivo de producción: `_requiredParentTables`, `_relationalParentOf`, `_purgeOrphanRelationalUpserts` y `_purgeForeignKeyOrphan` integrados en `_pushPhase`; conserva US-001..US-005.

#### Tests

- `test/t006_sync_cycle_test.dart` — único archivo de tests: grupo `US-006` (6 tests) con helpers de siembra local y un fake de push para `PostgrestException` 23503; sin cambios en `FakeBackend`/`ReferentialBackend`.

#### Documentación al cerrar

- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

No modificar otros archivos. Quedan fuera `lib/data/sync/sync_records.dart`, `sync_outbox.dart`, `sync_payload.dart`, `sync_hydration.dart`, `sync_state.dart`, `lib/data/repositories/`, `lib/data/local/`, `lib/main.dart`, UI, `pubspec.yaml`, migraciones, specs, `docs/db.md` y cualquier DDL/DML remoto.

### Comandos de verificación de US-006

```bash
dart format lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-006'
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-005'
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'
flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart test/t006_replica_test.dart test/t006_iter1_test.dart test/t006_iter2_test.dart
dart format --output=none --set-exit-if-changed lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart
git diff --check
flutter test
flutter analyze
```

Las suites enfocadas y los archivos tocados quedan en verde; las puertas globales se comparan con la línea base documentada en `memory.md` (56 errores preexistentes y 46 incidencias de análisis, sin corregirlos dentro de esta historia). Las mutaciones de T-021 van aparte con restauración byte a byte.

### Referencias técnicas de US-006

- `lib/data/sync/sync_engine.dart:55-75` — `_relationalParentRefs`, `_relationalTables` y `_requiredParentTables` (fuente única de dependencias y tablas hijas con padre requerido).
- `lib/data/sync/sync_engine.dart:490-554` — `_pushPhase`: purga de obsoletos, pase preventivo, `unconfirmed`, orden, cupo 50, `blockedEntities`, catch con recuperación FK y `_scheduleRetry`.
- `lib/data/sync/sync_engine.dart:559-620` — `_purgeOrphanRelationalUpserts` y `_purgeForeignKeyOrphan`.
- `lib/data/sync/sync_engine.dart:622-688` — purga US-005, `_hasDeletionEvidence` y `_ancestorTablesOf`.
- `lib/data/sync/sync_engine.dart:690-745` — `_unconfirmedEntityCounts`, `_parentEntityOf`, `_relationalParentOf` y `_payloadForPush` (normalización `workouts.routine_id`).
- `lib/data/sync/sync_engine.dart:746-810` — `_releaseConfirmedParent`, `_reschedulePendingChildrenOf` y `_localRelationalRowExists`.
- `lib/data/sync/sync_engine.dart:813-867` — `_decodePayload`, `_entityOf`, `_scheduleRetry` y avisos dead letter.
- `test/t006_sync_cycle_test.dart:53-149,211-233,307-348,1245-1813,1815-2207` — `ReferentialBackend`, `FakeBackend`, `queueItem`, `us003Engine`, `seedUs003`, grupo US-005 y grupo US-006 reutilizables.
- `lib/data/repositories/workout_repository.dart:808-853,879-904` y `lib/data/repositories/routine_repository.dart:524-547` — borrados locales que encolan deletes del padre (referencia histórica; no editables).
- `lib/data/sync/sync_hydration.dart:725-815` — `reconcileAbsences` (protección por fila que puede dejar hijos huérfanos; fuera de alcance).
- Evidencia de solo lectura: base local del dispositivo en `/tmp/opencode/f04-us006/device.sqlite` (copia, sin cambios), consultas de solo lectura a Supabase del usuario `7fdced98-2cc4-474a-93de-4ef9872d17eb` y log real del coordinador. No hay referencias visuales aplicables.

### Cierre de US-006 (2026-12-30)

- **Estado:** `[x]` US-006, T-019..T-021 y CA-027..CA-032 completados y verificados. Sin dependencias, migraciones, cambios de esquema, UI, DML/DDL remoto ni commits.
- **Arquitectura y patrones aplicados:** se conserva la arquitectura de outbox y el contrato del motor. `_pushPhase` ejecuta primero la purga US-005 y luego el pase preventivo directo antes de contar entidades no confirmadas; el pase usa `_relationalParentOf` como derivación única del padre y `_localRelationalRowExists` como comprobación local. Los hijos con padre local no encolado se integran en `blockedEntities` sin consumir cupo; los huérfanos sin padre local se eliminan antes del snapshot `due`. La recuperación FK en el `catch` solo actúa sobre `PostgrestException` 23503 de upserts con padre derivable y conserva `_scheduleRetry` cuando el padre local existe o el error no es atribuible. `workouts.routine_id` opcional queda fuera del pase para no romper la normalización US-005.
- **Decisiones registradas (D-220..D-222):** D-220 alcance directo acotado por el encargo del coordinador; D-221 recuperación FK 23503 purga/backoff; D-222 regresiones y mutaciones honestas. Detalle en `memory.md`.
- **Archivos creados/modificados (solo permitidos):** `lib/data/sync/sync_engine.dart` (T-019), `test/t006_sync_cycle_test.dart` (T-020; +6 tests en grupo `US-006` y helpers locales), `docs/features/004-sync-user-consents-login.md` y `memory.md` (cierre T-021). Sin commits.
- **Comandos y resultados literales** (logs en `/tmp/opencode/f04-us006/`):
  - `dart format --output=none --set-exit-if-changed lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` → `Formatted 2 files (0 changed) in 0.22 seconds.`, **exit 0** (`30_format_post.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-006'` → `00:00 +6: All tests passed!`, **exit 0** (`31_us006_post.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-005'` → `00:01 +9: All tests passed!`, **exit 0** (`32_us005_post.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'` → `00:00 +4: All tests passed!`, **exit 0** (`13_us003.log`).
  - `flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart test/t006_replica_test.dart test/t006_iter1_test.dart test/t006_iter2_test.dart` → `00:08 +99: All tests passed!`, **exit 0** (`14_focused.log`).
  - `flutter analyze lib/data/sync/sync_engine.dart test/t006_sync_cycle_test.dart` → `No issues found! (ran in 2.6s)`, **exit 0** (`33_analyze_files_post.log`).
  - `git diff --check` → sin salida, **exit 0** (`34_diff_check_post.log`).
  - `flutter analyze` global → **exit 1**, `46 issues found. (ran in 7.9s)`, mismas 46 incidencias preexistentes de la línea base (`35_analyze_global.log`).
  - `flutter test` global → **timeout/pendiente, no bloquea: línea base 56 errores preexistentes**. El proceso en segundo plano se cortó a los `04:26` con marcador parcial `+490 -33` y errores de apagado `Bad state: Cannot add event while adding stream.` (sin exit code; log `36_test_global.log`); no se esperó más y no invalida las suites enfocadas en verde (`36_test_global.log`).
- **Mutaciones (CA-032):**
  - **(a) Retirar el pase preventivo** (sustituir la llamada por `blockedChildren = <String>{}`): `--plain-name 'US-006'` → **exit 1**, `00:00 +2 -4: Some tests failed.`; fallan CA-027 (huérfano empujado y con FK), CA-028 (empujado con backoff), CA-029 (los tres hijos empujados y con FK) y la regresión combinada; CA-030 y CA-031 siguen pasando porque su camino es el `catch` FK y el padre estaba encolado en el setup. Se documenta la diferencia con la expectativa inicial (CA-030 se cubre con la mutación b) (`20_mutation_a.log`).
  - **(b) Tratar FK 23503 como fallo normal sin purgar** (retirar la llamada a `_purgeForeignKeyOrphan`): → **exit 1**, `00:00 +5 -1: Some tests failed.`; falla solo CA-030 con el hijo residual `attempts: 1` en `pending` (`21_mutation_b.log`).
  - **(c) Retirar el bloqueo cuando el padre local existe** (eliminar `blocked.add(item.id)`): → **exit 1**, `00:00 +5 -1: Some tests failed.`; falla solo CA-028 con `Expected: <0> / Actual: <1>` (`22_mutation_c.log`).
  - **Restauración:** `cp` + `cmp` byte a byte y `sha256sum -c` OK (`fd7746db6e7b7e0051b25d703d2d1244f7b5d00ae52efdbd860fe1e20c9d3072`); post-restauración `--plain-name 'US-006'` → `00:00 +6: All tests passed!`, `--plain-name 'US-005'` → `00:01 +9: All tests passed!` (logs `31_us006_post.log`, `32_us005_post.log`). Sin relajar aserciones ni tocar archivos fuera de alcance; sin commits.
- **Riesgos / notas:** al no re-encolar padres desde local, un hijo con padre local pero no encolado queda bloqueado sin consumir intentos mientras el padre siga sin subir; la limpieza de filas locales huérfanas sin cola y la eventual recuperación/re-encole automática del padre quedan fuera de esta historia. `ReferentialBackend` lanza `StateError` y por eso no activa la rama `PostgrestException` 23503; los tests nuevos usan el fake de push con la excepción real simulada.

## US-007 — Estabilidad de la navegación y drenaje del aviso de sincronización [x]

**Como** usuario que inicia sesión, entrena y registra series o actualiza datos con la app sincronizando en segundo plano,  
**quiero** que la app no se recargue ni vuelva al inicio cuando se escribe el perfil local y que el aviso «Revisa la sincronización y vuelve a intentarlo» desaparezca cuando la cola local queda drenada,  
**para** permanecer en la sesión de entrenamiento sin interrupciones y confiar en el estado real de sincronización.

### Usabilidad inmediata

Al terminar la historia:

1. **Navegación estable:** cualquier escritura de `local_profiles` que no cambie `local_user_id` (marcador de sesión `_setMarker`/`_clearMarker`, `setDisplayName`/`setUnitSystem`, `last_successful_sync_at`, `sync_needs_attention`, `auth_user_id` del login) deja de reemitir `localUserIdProvider` y de desmontar `MainNavigator`. El usuario permanece en la misma pestaña, ruta y estado de sesión (`LiveWorkoutView`, cronómetro, descanso, sets); no aparece `_LoadingScreen`, no se re-ejecuta `_maybeRestoreSession()` y no se duplica `LiveWorkoutView`. El gate de onboarding/consentimientos sigue reaccionando solo a cambios reales de `local_user_id` y a `onboardingCompleteProvider`.
2. **Sincronización que drena y aviso que se limpia:** en el siguiente `processQueue()`/`runCycle()`, un upsert hijo `workout_exercises`, `workout_sets`, `routine_exercises` o `routine_sets` cuyo padre directo no está encolado pero la cadena local requerida está completa (p. ej. una serie editada/registrada de un ejercicio ya sincronizado) ya no queda bloqueado para siempre: se empuja y confirma normalmente. Los upserts hijos con cadena local requerida rota (fila local de padre presente pero algún ancestro requerido falta en local y no está en cola, como los 20 sets zombis del dispositivo) se purgan del outbox en la misma pasada sin llamada remota ni intentos. Con `pendingCount == 0`, `deadLetterCount == 0` y media/pull/claim correctos, el ciclo termina `SyncStatus.upToDate`, `syncNeedsAttention == false`, `lastSuccessfulSyncAt` actualizado y la tarjeta de Perfil deja de mostrar «Necesita atención»/«Revisa la sincronización y vuelve a intentarlo» y el botón «Reintentar sincronización».

### Diagnóstico confirmado (síntoma 1: la app se recarga / vuelve al inicio)

1. **Emisión duplicada de `localUserIdProvider`:** `lib/domain/providers/core_providers.dart:36-42` expone un `StreamProvider.autoDispose<String>` cuya fuente es `profileRepository.watchProfile().map((p) => p.localUserId)`. `ProfileRepository.watchProfile()` (`lib/data/repositories/profile_repository.dart:18-28`) usa `watchSingleOrNull()` de Drift sobre la fila `local_profiles id=1`, por lo que emite ante **cualquier** UPDATE de esa fila aunque `local_user_id` no cambie.
2. **Riverpod no deduplica:** en `riverpod 2.6.1`, `FutureHandlerProviderElementMixin.handleUpdateShouldNotify` (`~/.pub-cache/hosted/pub.dev/riverpod-2.6.1/lib/src/async_notifier/base.dart:177-186`, usado por `StreamProvider`) devuelve `true` para cualquier transición `AsyncData→AsyncData`; no compara valores. Cada emisión de Drift notifica a todos los `ref.watch(localUserIdProvider)`.
3. **El gate recrea el Future y desmonta la app:** `OnboardingGate` (`lib/main.dart:372-413`) es `ConsumerWidget`; en cada build crea `FutureBuilder<bool>(future: _checkRequiredConsents(consentService), ...)`. Al notificarse `localUserIdProvider` (o reconstruirse `consentServiceProvider`, que depende de él) el nuevo Future queda en `ConnectionState.waiting` → devuelve `_LoadingScreen` → **se desmonta `MainNavigator`**; al resolver se remonta de nuevo. `_MainNavigatorState` (`lib/main.dart:437-476`) pierde `_currentIndex` (vuelve a la pestaña 0 «Entrenar») y `_visited`, y al montarse ejecuta `initState → _maybeRestoreSession()` (`lib/main.dart:454-476`) que lanza otra vez `syncEngine.runCycle()` (`sync_engine.dart:218`) y `workoutRepository.restoreLastActiveWorkout()`, pudiendo **empujar un segundo `LiveWorkoutView`** sobre el actual. Cada ciclo completado vuelve a escribir `lastSuccessfulSyncAt`/`syncNeedsAttention` en `local_profiles` (`sync_engine.dart:380-386`), realimentando el bucle.
4. **Escrituras de perfil durante el uso normal:** `_setMarker`/`_clearMarker` (`lib/data/repositories/workout_repository.dart:1009-1023`) escriben `local_profiles` en `startWorkout` (`:415`), `startWorkoutFromRoutine` (`:396`), `finishWorkout` (`:851`), `abandonWorkout` (`:872`) y `restoreLastActiveWorkout` (`:1001`); también `ProfileRepository.setDisplayName`/`setUnitSystem` (`:44-59`), `runCycle` (`sync_engine.dart:380-386`), `_markAttention` (`:830-833`), login (`auth_service`) y reset de identidad A→B (`sync_engine.dart:267-273`). En `TrainView._startNewSession` (`lib/ui/views/train_view.dart:66-70`), la escritura del marcador dentro de `startWorkout()` puede desmontar `TrainView` durante el `await` y hacer que `if (!mounted) return;` cancele la apertura de la sesión; en sesión abierta, el remontaje de `MainNavigator` duplica la ruta de `LiveWorkoutView`. Esto explica los síntomas «se recarga sola» y «vuelve al inicio» al registrar el entrenamiento/serie.
5. **Hipótesis previa de `memory.md` verificada:** sí, `OnboardingGate` recrea el Future en cada build; el disparador real de esos rebuilds es la emisión duplicada de `localUserIdProvider`. Hacen falta ambas correcciones para no tener rebuilds innecesarios ni perder estado si el gate se reconstruye por otra causa.

### Diagnóstico confirmado (síntoma 2: «Revisa la sincronización…» persiste)

1. **Bloqueo permanente introducido por US-006:** `_purgeOrphanRelationalUpserts()` (`lib/data/sync/sync_engine.dart:559-608`) añade a `blockedChildren` todo upsert hijo `pending`/`dead_letter` cuyo padre directo no está en `sync_queue` y sí existe en la tabla local. `_pushPhase` (`:490-516`) omite esos hijos en todos los ciclos sin consumir intentos, y no existe ninguna vía que los libere después.
2. **Rompe actualizaciones normales:** tras confirmarse un padre su intención se borra de `sync_queue`, pero su fila local permanece. Cualquier edición posterior de un hijo que solo encola el hijo (p. ej. `WorkoutRepository.updateSet` `:776`, `setSetCompleted` `:801` o `logSet` `:599` → solo `upsert workout_sets`; `RoutineRepository.updateSet`/edición de serie `:757,800` → solo `upsert routine_sets`) queda bloqueada indefinidamente con `attempts = 0`. Es un estado normal, no un huérfano.
3. **Cadena zombi del dispositivo (evidencia US-006):** de los 30 items iniciales, el pase US-006 purgó 5 `workout_exercises` (padre `workouts` `91030770-...` ausente en local y cola) y 4 `workout_sets` (padre `2408595e-...` ausente); empujó el `delete workouts` de `6c691fdc-...`. Los 20 `workout_sets` restantes bajo esos 5 ejercicios tienen fila local del padre `workout_exercises`, pero el ancestro `workouts` falta en local y no está en cola: el chequeo solo mira el padre directo → quedan bloqueados para siempre.
4. **El aviso nunca se limpia:** con `pendingCount = 20` (bloqueados), `runCycle` nunca cumple `cycleComplete` (`sync_engine.dart:368-379`): no actualiza `lastSuccessfulSyncAt` ni pone `syncNeedsAttention=false` (`:380-386`). Si la bandera ya estaba en true por un fallo anterior (`_markAttention`, `:830-833`), `SyncStatusSnapshot._deriveStatus` (`lib/data/sync/sync_state.dart:138-166`) sigue mostrando `SyncStatus.needsAttention` («Necesita atención» / «Revisa la sincronización y vuelve a intentarlo», `sync_state.dart:11-24`) en `_SyncStatusCard` (`lib/ui/views/profile_view.dart:1244-1336`). El botón «Reintentar sincronización» llama `retryDeadLetters()` (`sync_engine.dart:856`), que solo resetea `dead_letter`: los 20 items están en `pending` bloqueado, así que el botón no cambia nada.
5. **Causa del bloqueo:** la política ejecutada de US-006 (`D-220`) miraba solo el padre directo y trataba «padre local presente y no encolado» como «pendiente de subir», cuando en realidad ese estado es el normal de un padre ya sincronizado; la planificación original `D-217` ya contemplaba la alcanzabilidad de toda la cadena local requerida.

### Plan técnico y decisiones de US-007

- **D-223 — Emisión estable de `localUserIdProvider` y gate con Future cacheado:**
  - `lib/domain/providers/core_providers.dart`: aplicar `.distinct()` al stream mapeado a `localUserId` (`watchProfile().map((p) => p.localUserId).distinct()`). Así una escritura de `local_profiles` que no cambia `local_user_id` no emite evento y no notifica a `OnboardingGate` ni a `consentServiceProvider`.
  - `lib/main.dart`: convertir `OnboardingGate` en `ConsumerStatefulWidget` que guarda el `Future<bool>` de `_checkRequiredConsents` y el `localUserId` con el que se creó, y solo lo recrea si cambia `localUserId` (mismo API público `OnboardingGate({super.key, this.mainBuilder})`, mismo `_LoadingScreen`, `OnboardingFlowView` y `mainBuilder`). Una reconstrucción por `onboardingCompleteProvider` u otra causa reutiliza el snapshot y no desmonta `MainNavigator`; un cambio real de `local_user_id` (cambio/reset de identidad) sí re-evalúa consentimientos.
  - Se descarta tocar el resto de providers/UI o eliminar el gate; no basta solo con `const` porque el `Future` es estado y el gate necesita reaccionar a `localUserId`/onboarding.
- **D-224 — Pase preventivo por cadena requerida y sin bloqueo de padres ya sincronizados (supera el punto 2 de D-220):**
  - En `_purgeOrphanRelationalUpserts`, para cada upsert hijo candidato se recorre la cadena de padres requeridos con `_relationalParentRefs`/`_requiredParentTables`: si un ancestro requerido (empezando por el padre directo) no está en `queuedEntities` (`pending`/`dead_letter`) y su fila local no existe, la cadena está rota → se elimina el item de `sync_queue`, se descuenta su entidad del mapa y se continúa (los descendientes se evalúan después por el orden de rango). Si el ancestro está en cola o existe localmente se sigue subiendo por la fila local (nueva lectura puntual `_localRequiredParentOf(table, id)` para `workout_exercises`, `workout_sets`, `routine_exercises` y `routine_sets`; `workouts.routine_id` opcional y las raíces `routines`/`workouts` cortan la cadena como sanos). Si la cadena completa está presente o encolada, el hijo **no se bloquea**: se deja en la cola para el push normal; si el padre directo está en cola, sigue aplicando el bloqueo US-005 (`unconfirmed`); si el remoto rechaza con `PostgrestException 23503` se conserva `_purgeForeignKeyOrphan` (backoff normal si el padre local existe, purga en el mismo ciclo si no existe). Se elimina el `Set<String> blockedChildren` y la rama correspondiente de `_pushPhase`; no se re-encola el padre desde la réplica local (se conserva D-220 en ese punto) y no se tocan `_purgeObsoleteRelationalUpserts`, `_hasDeletionEvidence`, `_ancestorTablesOf`, `runCycle`, `sync_state.dart`, `retryDeadLetters`, cupo, avisos ni UI.
  - Efecto en el dispositivo: los 5 ejercicios huérfanos se purgan primero; al evaluar los 20 sets su padre local existe pero su ancestro `workouts` falta en local y ya no está en cola → se purgan en la misma pasada. El `delete` se empuja; `pendingCount = 0`; el siguiente ciclo completo limpia `syncNeedsAttention` y marca `lastSuccessfulSyncAt`.
  - Efecto en el uso normal: editar/registrar una serie o ejercicio con padres locales completos ya no queda bloqueado; se empuja y confirma (si el remoto tiene el padre) o mantiene backoff normal (si el remoto responde 23503 y el padre local existe).
  - **Revisión explícita de CA-028 de US-006:** la aserción antigua «bloquea hijo con padre local inexistente en cola» (`attempts = 0`, sin intento) queda superada por D-224 porque representa el estado normal de un padre ya sincronizado y causa el bloqueo permanente. El test se actualizará de forma justificada (no se debilita): con padre local y cadena completa el hijo se intenta; si el backend lo rechaza, queda en backoff con `attempts = 1` y `nextAttemptAt > now` (CA-031 sigue cubriendo el 23503 con padre local); la nueva regresión de cadena rota cubre la purga de zombis. Queda como Q-006 la confirmación de producto de este cambio de política.
- **D-225 — Regresiones y mutaciones:**
  - `test/onboarding_gate_test.dart`: (a) con `localUserIdProvider` real y `profileRepositoryProvider` sobrescrito con `profiles`, un listener recibe una única emisión aunque se escriba el perfil sin cambiar `local_user_id`; (b) widget test con override de `localUserIdProvider` emitiendo dos veces el mismo id y consentimientos concedidos: `MainNavigator` (sonda con estado/`initState` count) no se desmonta ni se recrea, no aparece `_LoadingScreen`, no se pierde pestaña/estado; (c) cambio real de `local_user_id` sí re-evalúa, y se conservan el flujo onboarding→app y el arranque directo con C-01/C-02 persistidos. Los dos tests existentes se conservan.
  - `test/t006_sync_cycle_test.dart`: grupo `US-007` con: (1) set existente con cadena local workout→exercise→set completa y backend remoto con padres: `processQueue` empuja `workout_sets` y vacía la cola (análogo rutina si se añade); (2) cadena zombi workout→exercise→set (ejercicio local existe, workout local falta y no está en cola; con upsert del ejercicio y del set) y análogo rutina: el set se purga sin push ni intentos en la misma pasada; (3) `runCycle` con perfil `syncNeedsAttention = true` y restos solo purgables/empujables termina con `syncNeedsAttention = false`, `lastSuccessfulSyncAt = now`, `SyncStatus.upToDate`, `pendingCount = 0`, `deadLetterCount = 0`; (4) CA-028 revisada según D-224. No se reescriben otras aserciones.
  - Mutaciones (restaurar byte a byte): (a) quitar `.distinct()` rompe el test de emisiones; (b) volver a crear el Future en cada build (sin caché) rompe el test de doble emisión/estabilidad del gate; (c) restaurar el bloqueo directo de US-006 rompe el test de actualización normal y el de cola que drena; (d) volver a mirar solo el padre directo (sin cadena) rompe el test de sets zombis; (e) retirar la purga rompe CA-027/CA-029 y zombis. Todas las suites US-005/US-006 existentes (salvo la actualización justificada de CA-028) siguen verdes.

### Tareas

#### T-022 — Gate de navegación estable ante escrituras de perfil [x]

- `lib/domain/providers/core_providers.dart`: aplicar `.distinct()` al stream de `localUserId` en `localUserIdProvider`; conservar firma, tipo y `autoDispose`.
- `lib/main.dart`: `OnboardingGate` a `ConsumerStatefulWidget` con caché del `Future<bool>` de consentimientos ligada al `localUserId` actual (recrear solo si cambia), manteniendo `mainBuilder`, `_defaultMain`, `_LoadingScreen`, `OnboardingFlowView` y toda la API/imports existentes; sin comentarios nuevos innecesarios.

#### T-023 — Pase preventivo con cadena requerida y drenaje de hijos ya sincronizados [x]

- `lib/data/sync/sync_engine.dart`: sustituir `_purgeOrphanRelationalUpserts` por la versión de cadena (D-224), añadir el helper de lectura del padre requerido local y actualizar `_pushPhase` para no usar `blockedChildren`; conservar intactos US-005/US-006 en el resto (`_purgeObsoleteRelationalUpserts`, `_purgeForeignKeyOrphan`, `_scheduleRetry`, cupo, orden, `runCycle`, `retryDeadLetters`, avisos y contadores).

#### T-024 — Regresiones US-007 con dientes y CA-028 revisada [x]

- Ampliar `test/onboarding_gate_test.dart` (emisión única del provider real, estabilidad del gate/`MainNavigator` ante id duplicado, cambio real de identidad) y `test/t006_sync_cycle_test.dart` (grupo `US-007` CA-033..CA-037; actualización justificada de CA-028; sin debilitar otras aserciones). `test/app_shell_test.dart` y demás suites se ejecutan como regresión sin editar.

#### T-025 — Puerta de calidad, mutaciones y cierre documental [x]

- Formatear y analizar solo los archivos permitidos; ejecutar `test/onboarding_gate_test.dart`, grupo `US-007`, `US-006`, `US-005`, `US-003` y suites enfocadas (`t006_sync_cycle`, `t006_profile_state`, `t006_iter1`, `t006_iter2`, `t006_replica`, `sync_engine`, `app_shell`, `workout_repository`); `git diff --check`; comparar `flutter analyze`/`flutter test` global con la línea base documentada en `memory.md` (46 incidencias / 56 errores preexistentes) sin corregir incidencias ajenas. Ejecutar y documentar las mutaciones de D-225 con restauración byte a byte. Actualizar esta feature y `memory.md`. Sin commits.

### Criterios de aceptación

#### CA-033 — Escritura de perfil sin cambiar identidad no desmonta la app [x]

- **Dado** un usuario con onboarding completado (o C-01/C-02 persistidos) dentro de `MainNavigator`, con una pestaña/ruta y estado montados,
- **cuando** se escribe `local_profiles` sin cambiar `local_user_id` (p. ej. `setDisplayName`, `setUnitSystem`, `_setMarker`, `_clearMarker`, `last_successful_sync_at` o `sync_needs_attention`),
- **entonces** `localUserIdProvider` no emite un nuevo valor, `OnboardingGate` no pasa a `ConnectionState.waiting` ni muestra `_LoadingScreen`, `MainNavigator` no se desmonta/remonta, se conserva `_currentIndex` y el estado de la ruta/sesión, y `_maybeRestoreSession` no se vuelve a ejecutar.

#### CA-034 — Gate resiliente a rebuilds y reacción a identidad real [x]

- **Dado** `OnboardingGate` con consentimientos resueltos y `MainNavigator` montado,
- **cuando** el gate se reconstruye sin cambiar `local_user_id` (p. ej. una segunda emisión idéntica de `localUserIdProvider` o un cambio de `onboardingCompleteProvider`),
- **entonces** reutiliza el `Future` de consentimientos y no desmonta `MainNavigator`; **cuando** cambia el `local_user_id` real, sí crea un nuevo `Future`, re-evalúa C-01/C-02 y continúa mostrando onboarding o app según corresponda; el flujo onboarding→app y el arranque directo con C-01/C-02 siguen verdes.

#### CA-035 — Hijo con cadena local requerida completa no queda bloqueado [x]

- **Dado** un `workout_set` (o `routine_set`) pendiente en `sync_queue` cuyo `workout_exercise`/`routine_exercise` padre y cuyos ancestros requeridos existen localmente y no tienen upsert en cola (padre ya sincronizado), con el backend aceptando el push,
- **cuando** se ejecuta `processQueue()`/`runCycle()`,
- **entonces** el hijo se empuja (no se omite con `attempts = 0`), se confirma y desaparece de la cola; si el remoto responde `PostgrestException 23503` y el padre local existe, se conserva el backoff normal (`attempts` incrementa, `nextAttemptAt > now`). El bloqueo US-005 por padre en cola (`pending`/`dead_letter`) se mantiene.

#### CA-036 — Hijo con cadena local requerida rota se purga [x]

- **Dado** un `workout_set`/`routine_set` pendiente cuyo padre directo existe en local pero algún ancestro requerido (p. ej. `workouts` o `routines`) no existe en local y no está en cola; y un `workout_exercise`/`routine_exercise` huérfano con el mismo escenario,
- **cuando** se ejecuta `processQueue()` (en el mismo pase en que se purgan los padres huérfanos),
- **entonces** el hijo se elimina de `sync_queue` sin llamada remota, sin `buildRemoteRow`, sin consumir intentos ni cupo, y los hijos huérfanos de padre directo ausente siguen purgándose como en US-006.

#### CA-037 — El aviso de sincronización se limpia al drenar la cola [x]

- **Dado** un perfil con `syncNeedsAttention = true` y una cola compuesta solo por restos resolubles por D-224 (zombis purgables y/o sets de padres ya sincronizados empujables, más un delete válido), con backend, media, fotos, claim y pull correctos,
- **cuando** termina `runCycle()`,
- **entonces** la cola queda sin pendientes ni dead letters, el perfil queda `syncNeedsAttention = false` y `lastSuccessfulSyncAt` actualizado a `clock()`, el estado derivado es `SyncStatus.upToDate` y la tarjeta de Perfil ya no presenta «Necesita atención»/«Revisa la sincronización y vuelve a intentarlo» ni el botón «Reintentar sincronización» (la UI no cambia; deriva del estado real).

#### CA-038 — Regresión y puerta de calidad preservadas [x]

- **Dado** las suites de US-001..US-006 (con la actualización justificada de CA-028), `onboarding_gate_test.dart`, `app_shell_test.dart` y las suites enfocadas de sincronización,
- **cuando** se ejecutan con el fix,
- **entonces** pasan sin debilitar aserciones; las mutaciones de D-225 rompen exactamente los tests previstos; `flutter analyze` de los archivos tocados no reporta incidencias y el global no aumenta la línea base (46 incidencias, 56 errores preexistentes); el diff atribuible solo toca los archivos permitidos, sin dependencias, migraciones, cambios de esquema, DDL/DML remoto ni commits.

### Archivos permitidos / esperados para US-007

**Producción**
- `lib/domain/providers/core_providers.dart` — solo `localUserIdProvider` con `.distinct()`.
- `lib/main.dart` — solo `OnboardingGate` (estado y caché del Future de consentimientos) sin cambiar comportamiento visual/API.
- `lib/data/sync/sync_engine.dart` — solo `_pushPhase`, `_purgeOrphanRelationalUpserts` y helpers de cadena requerida local; sin tocar el resto del motor.

**Tests**
- `test/onboarding_gate_test.dart` — nuevas regresiones de emisión/gate (sin romper los 2 tests existentes).
- `test/t006_sync_cycle_test.dart` — grupo `US-007`, actualización justificada de CA-028 y helpers mínimos; sin debilitar US-001..US-006.

**Documentación al cerrar**
- `docs/features/004-sync-user-consents-login.md`
- `memory.md`

**Prohibido:** `lib/data/sync/sync_state.dart`, `lib/ui/views/profile_view.dart`, repositorios, `sync_outbox.dart`, `sync_hydration.dart`, esquemas/migraciones, `pubspec.yaml`, DML/DDL remoto, dependencias nuevas y commits.

### Comandos de verificación propuestos

```
dart format lib/domain/providers/core_providers.dart lib/main.dart lib/data/sync/sync_engine.dart test/onboarding_gate_test.dart test/t006_sync_cycle_test.dart
flutter test test/onboarding_gate_test.dart
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-007'
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-006'
flutter test test/t006_sync_cycle_test.dart --plain-name 'US-005'
flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart test/t006_replica_test.dart test/t006_iter1_test.dart test/t006_iter2_test.dart
flutter test test/t006_profile_state_test.dart test/app_shell_test.dart test/workout_repository_test.dart
flutter analyze lib/domain/providers/core_providers.dart lib/main.dart lib/data/sync/sync_engine.dart test/onboarding_gate_test.dart test/t006_sync_cycle_test.dart
git diff --check
```

### Referencias técnicas de US-007

- `lib/domain/providers/core_providers.dart:36-42` — `localUserIdProvider`.
- `lib/data/repositories/profile_repository.dart:18-28,44-59` — `watchProfile()` y writes de perfil.
- `lib/main.dart:372-413,437-476` — `OnboardingGate` y `MainNavigator`/`_maybeRestoreSession`.
- `lib/data/repositories/workout_repository.dart:396,415,563,744,801,839-872,1001-1023` — marcador de sesión y upserts de sets.
- `lib/data/repositories/routine_repository.dart:757,800` — upserts de `routine_sets`.
- `lib/ui/views/train_view.dart:57-78` — `_openSession`/`_startNewSession` y `if (!mounted) return`.
- `lib/ui/views/live_workout_view.dart:1608-1694` — `_finish` y `Navigator.pop`.
- `lib/data/sync/sync_engine.dart:368-392,490-516,559-608,830-833,856` — `cycleComplete`, `_pushPhase`, pase preventivo US-006, `_markAttention`, `retryDeadLetters`.
- `lib/data/sync/sync_state.dart:11-24,138-166` — estados, label/description y derivación.
- `lib/ui/views/profile_view.dart:1244-1336` — `_SyncStatusCard` y botón de reintento.
- `~/.pub-cache/hosted/pub.dev/riverpod-2.6.1/lib/src/async_notifier/base.dart:177-186` — `handleUpdateShouldNotify` (sin deduplicación AsyncData→AsyncData).
- `test/onboarding_gate_test.dart` — arnés y overrides; `test/t006_sync_cycle_test.dart:1815-2207` — grupo US-006 y `ReferentialBackend`/`FakeBackend`; `:410-583` — ciclos completos de login.

### Cierre de US-007 (2026-12-30)

- **Estado:** `[x]` US-007, T-022..T-025 y CA-033..CA-038 completados y verificados; Q-006 resuelta. Sin dependencias, migraciones, cambios de esquema, UI de tarjeta, DML/DDL remoto ni commits.
- **Usabilidad inmediata conseguida:**
  - **Navegación estable:** cualquier escritura de `local_profiles` que no cambie `local_user_id` (marcador de sesión, `setDisplayName`/`setUnitSystem`, `last_successful_sync_at`, `sync_needs_attention`, `auth_user_id`) ya no reemite `localUserIdProvider` ni desmonta `MainNavigator`; la pestaña/ruta y la sesión de entrenamiento permanecen montadas sin `_LoadingScreen` ni segundo `restoreLastActiveWorkout()`. El gate sigue reaccionando al onboarding y a un cambio real de `local_user_id`.
  - **Cola que drena y aviso que se limpia:** en el siguiente `processQueue()`/`runCycle()`, un upsert hijo con cadena local requerida completa (p. ej. una serie editada de un ejercicio ya sincronizado) se empuja y confirma; una cadena local rota (p. ej. set cuyo padre directo existe en local pero falta el `workouts`/`routines` ancestro y no está en cola) se purga del outbox sin push ni intentos; al quedar la cola drenada, `runCycle()` limpia `syncNeedsAttention`, actualiza `lastSuccessfulSyncAt` y deriva `SyncStatus.upToDate`, por lo que la tarjeta de Perfil deja de mostrar «Necesita atención»/«Revisa la sincronización y vuelve a intentarlo».
- **Arquitectura y patrones aplicados:**
  - `lib/domain/providers/core_providers.dart`: `.distinct()` sobre el stream mapeado a `localUserId` en `localUserIdProvider`; misma firma, tipo `StreamProvider.autoDispose<String>` y sin cambios en `currentLocalUserIdProvider`.
  - `lib/main.dart`: `OnboardingGate` pasó a `ConsumerStatefulWidget` con estado `_consentsLocalUserId`/`_consentsFuture`; reutiliza el `Future<bool>` de C-01/C-02 entre rebuilds con la misma identidad y solo lo recrea si cambia `localUserId`, usando el `consentServiceProvider` vigente; misma API (`mainBuilder`), `_defaultMain`, `_LoadingScreen`, `OnboardingFlowView` y flujo visual.
  - `lib/data/sync/sync_engine.dart`: `_purgeOrphanRelationalUpserts` recorre la cadena requerida con `_relationalParentRefs`/`_requiredParentTables` y el nuevo helper `_localRequiredParentOf(table, id)` (lecturas locales de `workout_exercises`, `workout_sets`, `routine_exercises`, `routine_sets`); si un ancestro requerido no está encolado (`pending`/`dead_letter`) ni existe en local, la cadena está rota y se purga solo el item de `sync_queue` descontando su entidad (los descendientes se evalúan después por orden de rango). Si la cadena está completa o encolada, el hijo no se bloquea y sigue el push normal: se conserva el bloqueo US-005 por padre en cola (`_unconfirmedEntityCounts`/`blockedEntities`), `_purgeForeignKeyOrphan` (23503 sin padre local purga; con padre local aplica `_scheduleRetry`), `_purgeObsoleteRelationalUpserts`, backoff, cupo de 50 y orden referencial. Raíces `routines`/`workouts` y `workouts.routine_id` opcional cortan como sanos. Se eliminó `blockedChildren` de `_pushPhase`.
- **Decisiones registradas (D-223..D-225):** D-223 `.distinct()` + gate con Future cacheado por `localUserId`; D-224 pase preventivo por cadena requerida sin bloquear hijos con cadena completa, con revisión justificada de CA-028; D-225 regresiones, mutaciones y alcance mínimo. **Q-006 RESUELTA (2026-12-30):** el usuario aprobó D-224.
- **Archivos creados/modificados (solo permitidos):** `lib/domain/providers/core_providers.dart` (T-022), `lib/main.dart` (T-022), `lib/data/sync/sync_engine.dart` (T-023), `test/onboarding_gate_test.dart` (T-024; 2 tests existentes conservados + 4 nuevos), `test/t006_sync_cycle_test.dart` (T-024; CA-028 revisada y grupo `US-007` con 5 tests, sin debilitar US-001..US-006), `docs/features/004-sync-user-consents-login.md` y `memory.md` (cierre T-025). `test/app_shell_test.dart` no se editó. Sin commits.
- **Comandos y resultados literales** (logs en `/tmp/opencode/f04-us007/`):
  - `dart format lib/domain/providers/core_providers.dart lib/main.dart lib/data/sync/sync_engine.dart test/onboarding_gate_test.dart test/t006_sync_cycle_test.dart` → `Formatted 5 files (2 changed) in 0.76 seconds.`; `dart format --output=none --set-exit-if-changed` sobre los 5 → `Formatted 5 files (0 changed) in 0.61 seconds.`, **exit 0**.
  - `flutter test test/onboarding_gate_test.dart` → `00:02 +6: All tests passed!`, **exit 0** (`01_onboarding.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-007'` → `00:01 +5: All tests passed!`, **exit 0** (`02_us007.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-006'` → `00:00 +6: All tests passed!`, **exit 0** (`03_us006.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-005'` → `00:01 +9: All tests passed!`, **exit 0** (`04_us005.log`).
  - `flutter test test/t006_sync_cycle_test.dart --plain-name 'US-003'` → `00:01 +4: All tests passed!`, **exit 0** (`05_us003.log`).
  - `flutter test test/t006_sync_cycle_test.dart test/sync_engine_test.dart test/t006_sync_contract_test.dart test/t006_replica_test.dart test/t006_iter1_test.dart test/t006_iter2_test.dart` → `00:09 +104: All tests passed!`, **exit 0** (`06_focused.log`).
  - `flutter test test/t006_profile_state_test.dart` → `00:03 +10: All tests passed!`, **exit 0** (`07a_profile_state.log`); `flutter test test/workout_repository_test.dart` → `00:02 +54: All tests passed!`, **exit 0** (`07b_workout_repository.log`). `test/app_shell_test.dart` sigue con sus 2 fallos preexistentes (`No ProviderScope found` al montar `HevyWorkApp` sin `ProviderScope` en la prueba; no editado) y el timeout heredado: la corrida combinada `07_extra` cortó a 300 s con `04:45 +67 -2` (`07_extra.log`), igual que la línea base documentada.
  - `flutter analyze lib/domain/providers/core_providers.dart lib/main.dart lib/data/sync/sync_engine.dart test/onboarding_gate_test.dart test/t006_sync_cycle_test.dart` → `No issues found! (ran in 5.0s)`, **exit 0** (`08_analyze_touched.log`).
  - `git diff --check` → sin salida, **exit 0** (`09_diff_check.log`).
  - `flutter analyze` global → **exit 1**, `46 issues found. (ran in 8.0s)`, mismas 46 incidencias preexistentes de la línea base (`10_analyze_global.log`).
  - `flutter test` global → **exit 124** (cortado a 580 s), `09:27 +698 -56` con `Bad state: Cannot close sink while adding stream.` / `Cannot add event while adding stream.` al apagarse; los 56 errores son los preexistentes de la línea base, sin errores nuevos en las suites tocadas (`11_test_global.log`).
- **Mutaciones (D-225), todas restauradas byte a byte con `cp` + `cmp` y `sha256sum -c` OK** (`lib/domain/providers/core_providers.dart` `60565a31…051d3`, `lib/main.dart` `85841c93…5e62`, `lib/data/sync/sync_engine.dart` `0ad7ab0d…57985`):
  - **(a) Quitar `.distinct()`:** `flutter test test/onboarding_gate_test.dart --plain-name 'localUserIdProvider emite solo'` → **exit 1**, `00:00 +0 -1: Some tests failed.`; recibe 4 emisiones del mismo `localUserId` (`mutation_a.log`).
  - **(b) Quitar la caché del `Future` (recrearlo en cada build):** `flutter test test/onboarding_gate_test.dart` → **exit 1**, `00:03 +5 -1: Some tests failed.`; falla solo CA-034 de emisión idéntica con `CircularProgressIndicator` visible (`mutation_b.log`).
  - **(c) Restaurar el bloqueo directo de US-006:** `--plain-name 'US-007'` → **exit 1**, `00:01 +0 -5: Some tests failed.`; fallan CA-035 (hijos sin intentar), CA-036 (sets zombis quedan `pending` con `attempts: 0`) y CA-037 (cola no drena) (`mutation_c.log`).
  - **(d) Mirar solo el padre directo sin cadena:** `--plain-name 'US-007'` → **exit 1**, `00:01 +2 -3: Some tests failed.`; CA-035 sigue verde; fallan CA-036 workout/routine (el set zombi se empuja y recibe FK con `attempts: 1`) y CA-037 (`syncNeedsAttention` sigue `true`) (`mutation_d.log`).
  - **(e) Retirar la purga preventiva:** `--plain-name 'US-006'` → **exit 1**, `00:00 +3 -3: Some tests failed.` (CA-027, CA-029 y regresión combinada); `--plain-name 'US-007'` → **exit 1**, `00:01 +2 -3: Some tests failed.` (CA-036 workout/routine y CA-037) (`mutation_e_us006.log`, `mutation_e_us007.log`).
- **Riesgos / notas:** `test/app_shell_test.dart` mantiene sus fallos/timeout preexistentes (no forma parte del alcance editable); la suite global se comporta como la línea base. `UserConsentRepository.isGranted` usa caché global por `consentKey` sin `localUserId`, así que el test de cambio real de identidad invalida explícitamente la caché del repositorio del provider para observar la reevaluación del gate; no se modificó el repositorio por estar fuera de alcance. No se tocó `sync_state.dart`, `profile_view.dart`, repositorios, outbox/hidratación, esquemas, migraciones ni `pubspec.yaml`. Sin commits.

## Preguntas abiertas

- **Q-004 (US-006) — ABIERTA:** confirmar que tras aplicar US-005 se relanzó la app con build nuevo en frío (`flutter run`/reinstalación, no solo hot reload) y que el log persistente procede de la base local con restos huérfanos históricos (la copia analizada muestra restos del 22 y 29 de diciembre anteriores a la instalación actual). No bloquea US-006: el arreglo purga o bloquea también esos restos en el siguiente ciclo; solo se pide confirmación para descartar un build viejo.
- **Q-006 (US-007) — RESUELTA (2026-12-30):** el usuario aprobó expresamente D-224: un hijo con padre local existente y cadena local requerida completa deja de bloquearse y se empuja (el remoto decide; `PostgrestException 23503` con padre local existente mantiene backoff normal), y solo se purga cuando la cadena requerida está rota (algún ancestro requerido falta en local y no está en cola). Se revisó de forma justificada CA-028 (ver arriba); CA-031 sigue cubriendo el 23503 con padre local. La alternativa de mantener el bloqueo actual fue rechazada porque perpetúa el aviso «Revisa la sincronización…» y deja sin sincronizar ediciones normales de series/ejercicios.
- **Q-005 (US-006) — ABIERTA (decisión de producto):** la ejecución de US-006 siguió el encargo del coordinador: no se re-encola el padre desde la réplica local; se purga el hijo huérfano sin padre local, se bloquea el que tiene padre local no encolado y se purga por FK 23503 solo cuando el padre falta en local (con backoff normal si existe). Queda abierta la confirmación de producto sobre si se desea una historia/limpieza separada para borrar filas locales huérfanas sin cola (p. ej. los 7 ejercicios de `96f9acf6-...`), que no causan errores de sincronización y quedan fuera de US-006, y si en el futuro se quiere recuperación/re-encolado automático del padre. Recomendación: dejar la limpieza local sin cola y la recuperación automática fuera de esta historia. La propuesta original de re-encolar el padre quedó superada por el alcance ejecutado (D-220/D-221).
- **DML remoto:** US-006 no requiere ni propone ninguna escritura remota correctiva; las FK de Supabase ya garantizan que no existan hijos huérfanos en remoto y el `delete` pendiente de `6c691fdc-...` se encargará de su cascada. Cualquier limpieza remota futura requeriría confirmación explícita del usuario.

- **Q-002 — RESUELTA (2026-12-29):** se confirma mantener el reintento manual existente (`retryDeadLetters()`) y no resucitar automáticamente hijos en `dead_letter` al confirmar su padre. La política original planteada era: **Política de dead letter de hijos al confirmar el padre (decisión de producto, no bloquea el alcance base de US-005):** el plan base no resucita automáticamente un hijo que ya esté en `dead_letter`; lo deja para el botón existente «Reintentar sincronización» (`retryDeadLetters()`), que resetea todos los dead letter y, con el nuevo bloqueo, drena la cadena. ¿Se desea además que, al confirmarse un padre, sus hijos en `dead_letter` se reactiven automáticamente una sola vez (`pending`, `attempts: 0`, `nextAttemptAt: now`)? Es un cambio de política de dead letter y requiere confirmación explícita antes de añadirlo a T-015/T-017. Recomendación: mantener el reintento manual existente en esta historia y evaluar la reactivación automática como mejora separada.
- **Q-003 — RESUELTA (2026-12-29):** con confirmación explícita del usuario se acepta purgar también los upserts obsoletos en `dead_letter` (decisión D-215): eliminar automáticamente de `sync_queue` los upserts `pending` y `dead_letter` de las seis tablas relacionales cuya fila local ya no existe. Es una operación exclusivamente local, sin DML remoto; sin ella esos restos seguirían contando como pendientes/dead letters o fallando FK. La propuesta original planteada era: **Purga local de upserts obsoletos en dead letter (decisión de producto, no bloquea el alcance base):** se propone eliminar automáticamente de `sync_queue` los upserts `pending` y `dead_letter` de las seis tablas relacionales cuya fila local ya no existe. Es una operación exclusivamente local, sin DML remoto; sin ella esos restos seguirían contando como pendientes/dead letters o fallando FK. Confirmar si se acepta purgar también los que están en `dead_letter` (recomendado) o si se prefiere conservarlos para inspección manual.
- **DML remoto:** US-005 no requiere ni propone ninguna escritura remota correctiva; las FK de Supabase ya garantizan que no existan hijos huérfanos en remoto. Cualquier limpieza remota futura requeriría confirmación explícita del usuario, como en Q-001.

- **Q-001 — RESUELTA (2026-12-29):** el usuario dio confirmación explícita para limpiar del remoto solo la fila huérfana `1525140f-d0f2-4692-a1f1-251aa9634c93` de `public.progress_photos` (`user_id 7fdced98-2cc4-474a-93de-4ef9872d17eb`, path `7fdced98-2cc4-474a-93de-4ef9872d17eb/1525140f-d0f2-4692-a1f1-251aa9634c93.jpg`). Resultado literal: antes 1 fila coincidente y 0 objetos en `storage.objects` con ese id; `DELETE ... WHERE id = ... AND user_id = ...` → **`DELETE 1`**; después 0 filas con ese id, la fila sana `15b9eb56-1e54-4efc-95d8-2eb938dec84c` sigue existiendo con su objeto en `progress-photos`, total de filas del usuario = **1**. No se tocó Storage, otras filas/tablas ni se ejecutó DDL. La decisión y el resultado quedan también en `memory.md` (D-211).
- `F-LEGAL` permanece al final del roadmap y no forma parte de estas correcciones técnicas.
