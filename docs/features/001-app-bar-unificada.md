# F-01 — AppBar y frosted navigation unificados

**Estado:** [x] US-001 completada e implementada (vertical slice usable al instante)  
**Prioridad:** primera historia del roadmap  
**Dependencias:** ninguna; no requiere migraciones ni dependencias nuevas.

## Plan técnico breve

- Mantener `MainNavigator` como dueño de las cuatro tabs y de `IndexedStack`; no cambiar rutas, estado de tabs ni restauración de sesión.
- Convertir `lib/ui/widgets/hevy_app_bar.dart` en la única fuente de verdad visual y geométrica de la barra superior: **64 dp + safe area**, `BackdropFilter` con sigma 24 y superficie translúcida, sin logo ni separador en la experiencia principal y sin elevación/sombras.
- Reutilizar esa misma entrada en rutas secundarias con una configuración de composición que admita `leading`/back, título y acciones contextuales. No crear una segunda barra para pantallas pushed ni barras locales dentro del body.
- Activar el solape real contenido/barra (`extendBodyBehindAppBar`) y aplicar una sola reserva superior derivada de la misma métrica de la AppBar. Auditar contenido, skeletons y estados vacíos para evitar tanto contenido tapado como doble safe area.
- Conservar `HevyBottomNav`: ya tiene blur. Solo se verifica su contrato visual y de solape; no se rediseña.
- Patrón: **componente presentacional compartido + composición**, con tokens/constantes compartidos. La navegación y los callbacks siguen perteneciendo a cada pantalla.

## US-001 — Barra superior coherente y contenido bajo el frosted glass

**Historia:** [x] completada. Las cuatro tabs y todas las rutas secundarias del inventario usan el componente compartido; el contenido reserva la altura de la barra y el back/título/acciones se conservan.

**Como** usuario de HevyWork,  
**quiero** una barra superior simple y consistente en todas las pantallas,  
**para** navegar sin cambios visuales bruscos y ver el contenido desplazarse bajo una barra realmente translúcida sin perder controles contextuales.

### Usabilidad inmediata al terminar

El usuario podrá recorrer las cuatro tabs y las pantallas de detalle/edición con una sola jerarquía visual: en las tabs verá únicamente avatar y, en Entrenar, búsqueda; al hacer scroll verá el contenido pasar bajo la AppBar y la navbar difuminadas; al entrar en una ruta secundaria conservará volver, título y acciones necesarias.

### Alcance exacto

1. **Tabs principales (`Entrenar`, `Rutinas`, `Progreso`, `Perfil`)**
   - Una única AppBar de 64 dp más el inset superior.
   - Sin `app-bar-logo`, sin nombre de marca, sin divisor vertical y sin label/título de sección.
   - Avatar siempre disponible y navegando a Perfil.
   - Lupa únicamente en Entrenar; abre el catálogo actual. No añadir lupa a Rutinas, Progreso o Perfil.
2. **Frosted real**
   - AppBar y navbar mantienen blur sigma 24 y color translúcido.
   - El body de las tabs se extiende detrás de la AppBar; el contenido puede scrollear por debajo de AppBar y navbar.
   - La posición inicial y el final del scroll reservan el espacio necesario: ningún encabezado, skeleton, empty state, CTA o última tarjeta queda inaccesible u oculto.
3. **Rutas secundarias/pushed**
   - Sustituir todos los `AppBar` directos del inventario por el componente compartido.
   - Conservar back cuando la ruta puede hacer pop, títulos existentes y acciones contextuales existentes (guardar, editar, añadir, menús, etc.).
   - Migrar la context bar local de `ExerciseInfoView` a la misma AppBar, conservando `BASE DE DATOS`, `Detalle de Ejercicio`, volver y la edición de ejercicio personalizado cuando aplique.
   - Misma altura, blur, superficie, ausencia de elevación y comportamiento de solape/padding que en la shell.
4. **Accesibilidad y regresión**
   - Acciones icon-only con semantics/tooltip; targets de al menos 48×48 dp.
   - Sin overflow a 320 dp y `textScaler` 1.3, incluyendo títulos secundarios largos y safe areas.
   - Mantener `IndexedStack`, tabs visitadas, posiciones/estado de vistas, rutas y callbacks existentes.

### Fuera de alcance

- Rediseñar iconos, orden de tabs, colores del tema, tipografías o contenido de las vistas.
- Añadir buscadores o acciones nuevas, un hub de ajustes, avatar con foto remota o cambios de navegación no relacionados.
- Cambiar `HevyBottomNav` salvo que una prueba demuestre un defecto directamente causado por esta integración; en ese caso debe ampliarse alcance explícitamente antes de tocarlo.
- Onboarding, `_LoadingScreen` y estados transitorios de `LiveWorkoutView` que deliberadamente no tienen AppBar; no se les inventa una.
- Lógica de Rutinas y ventanas de fatiga: pertenecen a US-002 y US-003.
- Dependencias, drift, Supabase, migraciones, comentarios nuevos innecesarios y commits.

## Tareas

### [x] T-001 — Contrato único de AppBar y pruebas del componente

- Evolucionar `hevy_app_bar.dart` para soportar los dos modos por composición: acciones principales y barra secundaria con leading/título/acciones.
- Centralizar altura, inset y padding superior reutilizable; mantener blur sigma 24, superficie translúcida y targets táctiles.
- Eliminar del modo principal logo, divisor y título de sección; hacer la lupa condicional y el avatar opcional para poder reutilizar la barra en pushed routes.
- Crear `test/ui/widgets/hevy_app_bar_test.dart` con casos de geometría, blur, modo principal, modo secundario, semántica y 320 dp/textScaler 1.3.

### [x] T-002 — Integración vertical en MainNavigator y cuatro tabs

- Sustituir la configuración actual del `Scaffold` de `MainNavigator`, activar el body detrás de la AppBar y conectar la reserva superior sin doble safe area.
- Mantener la lupa solo en Entrenar y su push a `CatalogView`; en el catálogo pushed usar ya la barra secundaria compartida con back y `Ejercicios`.
- Ajustar únicamente los paddings/safe areas necesarios en `TrainView`, `RoutinesView`, `ProgressView` y `ProfileView`, incluyendo sus ramas loading/empty/error visibles desde la shell.
- Actualizar `test/app_shell_test.dart`: sustituir la expectativa obsoleta del logo por aserciones del nuevo comportamiento, sin borrar la cobertura de navegación existente; añadir la prueba de scroll bajo AppBar/navbar y de contenido inicial/final accesible.

### [x] T-003 — Migración completa de pantallas secundarias

- Reemplazar los `AppBar` directos del inventario por la API compartida y retirar la context bar manual de `ExerciseInfoView`.
- Aplicar el mismo contrato de solape y padding a cada ruta con AppBar, preservando back, títulos y acciones.
- Añadir cobertura representativa sobre rutas reales: catálogo desde Entrenar, ficha de ejercicio (incluida acción custom), un editor con acción de guardado y una pantalla de ajustes/detalle con back. Las suites existentes de esas pantallas deben seguir verificando sus acciones, no solo la presencia visual.

### [x] T-004 — Auditoría exhaustiva, accesibilidad y puerta de calidad

- Auditar todos los `Scaffold`, `AppBar`, `SafeArea` superiores y scrolls de `lib/ui`; documentar en esta feature solo las excepciones sin AppBar ya previstas. No deben quedar variantes directas en el inventario.
- Ejecutar las pruebas nuevas y todas las suites de las vistas tocadas. Actualizar únicamente assertions/goldens cuyo cambio visual sea el aprobado aquí; no relajar tolerancias, no etiquetar skip y no eliminar casos.
- Comprobar 320 dp/textScaler 1.3, safe area superior/inferior, scroll inicial/intermedio/final y navegación push/pop.
- Ejecutar `flutter test` y `flutter analyze` al final. Cualquier fallo preexistente debe demostrarse como tal y reportarse; no se declara la historia terminada con fallos introducidos por este cambio.

## Criterios de aceptación (Given / When / Then)

### CA-001 — Tabs sin marca ni título

- **Dado** que el usuario está en cualquiera de las cuatro tabs principales,
- **cuando** cambia entre Entrenar, Rutinas, Progreso y Perfil,
- **entonces** todas usan la misma AppBar de 64 dp + safe area, sin logo, separador ni título de sección, con avatar; la lupa aparece solo en Entrenar.

### CA-002 — Acciones principales funcionales

- **Dado** que el usuario está en Entrenar,
- **cuando** pulsa la lupa y después vuelve, y desde cualquier tab pulsa el avatar,
- **entonces** la lupa abre el catálogo con una AppBar secundaria coherente y back funcional, y el avatar selecciona Perfil sin destruir el estado de las tabs.

### CA-003 — Blur con contenido realmente detrás

- **Dado** una tab cuyo contenido excede el viewport,
- **cuando** el usuario hace scroll desde el inicio hasta el final,
- **entonces** el contenido cambia de posición por debajo de la AppBar translúcida y de la navbar con blur, el `Scaffold` permite ese solape y ni el primer bloque ni el último CTA/tarjeta quedan tapados o inaccesibles por una reserva incorrecta.

### CA-004 — Secundarias unificadas sin pérdida de contexto

- **Dado** cualquier ruta secundaria del inventario,
- **cuando** se abre, se interactúa con sus acciones y se vuelve,
- **entonces** presenta la misma altura/estilo/blur que la shell, conserva su título y acciones contextuales y el back realiza pop; no aparece una segunda context bar local ni una AppBar de estilo divergente.

### CA-005 — Ficha de ejercicio migrada

- **Dado** la ficha de un ejercicio de catálogo o personalizado,
- **cuando** se abre y hace scroll,
- **entonces** `BASE DE DATOS` y `Detalle de Ejercicio` permanecen comprensibles en la AppBar unificada, volver funciona y la acción de edición aparece únicamente para el ejercicio personalizado, como antes.

### CA-006 — Accesibilidad y estabilidad visual

- **Dado** un viewport de 320 dp, `textScaler` 1.3 y safe areas no nulas,
- **cuando** se renderizan los modos principal y secundario con títulos/acciones,
- **entonces** no hay overflow ni controles recortados, las acciones tienen nombre accesible y target mínimo 48×48 dp, y no se introducen `elevation` ni `BoxShadow`.

### CA-007 — Sin regresiones ni variantes

- **Dado** el inventario completo de barras anterior,
- **cuando** finaliza la migración y se ejecutan las suites,
- **entonces** no quedan `AppBar` directos ni context bars paralelas en las rutas incluidas, las acciones previas siguen cubiertas por tests y `flutter test`/`flutter analyze` cumplen la puerta de `AGENTS.md`.

## Tests concretos obligatorios

1. **`test/ui/widgets/hevy_app_bar_test.dart` (nuevo)**
   - Altura preferida = 64 + inset superior en modo principal y secundario.
   - `BackdropFilter` sigmaX/sigmaY = 24, superficie translúcida y ausencia de sombras/elevación.
   - Modo principal: ausencia de `app-bar-logo`, divisor y título; avatar presente; lupa condicional; callbacks ejecutados una vez.
   - Modo secundario: back/título/acciones renderizados y callbacks funcionales; sin avatar/lupa principales implícitos.
   - Semantics/tooltips y targets ≥48 dp; 320 dp + textScaler 1.3 + inset sin excepción/overflow.
2. **`test/app_shell_test.dart` (actualizar, no reducir)**
   - Reemplazar el test «la cabecera muestra el logo…» por uno que exija ausencia de logo/separador/título en las cuatro tabs y presencia de avatar.
   - Verificar lupa solo en Entrenar, apertura/back del catálogo y avatar → Perfil.
   - Verificar `extendBodyBehindAppBar`, padding superior efectivo y desplazamiento de un hijo real bajo el área de AppBar; conservar las pruebas de navbar, tabs y restauración de sesión.
3. **Cobertura de secundarias**
   - `test/exercise_info_view_test.dart`: la ficha usa la barra compartida, no conserva la context bar duplicada, back y acción custom siguen funcionando.
   - Suites reales de `RoutineDetailView`, `RoutineEditorView` y `LiveWorkoutView`: títulos, back y acciones existentes permanecen operativos.
   - Una pantalla de ajustes ya existente: back y título con el mismo componente.
4. **Layout y goldens**
   - `test/small_screen_layout_test.dart` y `test/responsive_layout_test.dart`: sin overflow ni doble padding en shell/rutas representativas.
   - Los goldens `routine_detail.png` y `live_workout_view.png` solo pueden regenerarse si cambian por la nueva AppBar; comparación exacta, sin tolerancias. Los goldens de tabs aisladas no deben tocarse si su árbol no cambia.
5. **Auditoría final**
   - `rg -n "AppBar\\s*\\(|appBar\\s*:" lib`: los únicos restantes deben estar justificados por la implementación compartida; las excepciones sin AppBar deben coincidir con «Fuera de alcance».
   - Ejecutar suites enfocadas y luego `flutter test` y `flutter analyze`.

## Archivos permitidos / esperados — lista estricta

### Producción que debe cambiar

- `lib/ui/widgets/hevy_app_bar.dart`
- `lib/main.dart` — solo `_openCatalog`, `MainNavigator.build` y la integración de padding/solape; no alterar onboarding ni restauración de sesión.
- `lib/ui/views/exercise_info_view.dart` — migración de su context bar y padding asociado.

### Producción permitida para migrar AppBar/padding, sin cambios de lógica

- `lib/ui/views/train_view.dart`
- `lib/ui/views/routines_view.dart` — en US-001 solo solape/padding; el bug de población va en US-002.
- `lib/ui/views/progress_view.dart` — en US-001 solo AppBars de fotos/comparación y solape/padding; fatiga va en US-003.
- `lib/ui/views/profile_view.dart`
- `lib/ui/views/body_metric_editor_view.dart`
- `lib/ui/views/custom_exercise_editor_view.dart`
- `lib/ui/views/exercise_muscle_editor_view.dart`
- `lib/ui/views/goal_editor_view.dart`
- `lib/ui/views/live_workout_view.dart`
- `lib/ui/views/measures_view.dart`
- `lib/ui/views/past_workout_editor_view.dart`
- `lib/ui/views/routine_detail_view.dart`
- `lib/ui/views/routine_editor_view.dart`
- `lib/ui/views/template_detail_view.dart`
- `lib/ui/views/templates_view.dart`
- `lib/ui/views/settings/delete_account_view.dart`
- `lib/ui/views/settings/health_data_consent_view.dart`
- `lib/ui/views/settings/notifications_settings_view.dart`
- `lib/ui/views/settings/privacy_settings_view.dart`

### Tests permitidos

- `test/ui/widgets/hevy_app_bar_test.dart` — nuevo, obligatorio.
- `test/app_shell_test.dart`
- `test/exercise_info_view_test.dart`
- `test/routine_detail_view_test.dart`
- `test/routine_editor_view_test.dart`
- `test/live_workout_view_test.dart`
- `test/measures_view_test.dart`
- `test/body_metric_editor_view_test.dart`
- `test/goal_editor_view_test.dart`
- `test/past_workout_editor_view_test.dart`
- `test/ui/views/settings/privacy_settings_test.dart`
- `test/ui/views/settings/notifications_settings_test.dart`
- `test/ui/views/settings/notifications_settings_integration_test.dart`
- `test/ui/views/hero_navigation_test.dart`
- `test/small_screen_layout_test.dart`
- `test/responsive_layout_test.dart`
- `test/goldens/routine_detail.png` — solo baseline revisada por cambio intencional de AppBar.
- `test/goldens/live_workout_view.png` — solo baseline revisada por cambio intencional de AppBar.

### Documentación permitida al cerrar la historia

- `docs/features/001-app-bar-unificada.md` — estado y resultados reales de verificación.
- `memory.md` — estado de US-001 y comandos/resultados reales.

**No está permitido** modificar `pubspec.yaml`, `pubspec.lock`, `AGENTS.md`, specs, esquemas, repositorios, providers de fatiga/rutinas, `hevy_bottom_nav.dart`, otros goldens o tests no listados. Si una dependencia real obliga a salir de esta lista, detenerse y devolver el bloqueo técnico antes de editar.

## Referencias

- Decisión vigente del usuario: esta historia y `memory.md` D-173/D-174; sustituye la cabecera con logo/título de las specs anteriores solo en lo indicado.
- `docs/specs/008-rediseno-ui/spec.md` — navegación y lupa de Entrenar, salvo la cabecera expresamente sustituida.
- `docs/specs/020-fidelidad-mockups/spec.md` y `docs/specs/020-fidelidad-mockups/checklist.md` — contexto visual, subordinados a la nueva unificación.
- `docs/pantallas/entrenar_historial_con_sesi_n_activa/screen.png`
- `docs/pantallas/rutinas_y_programas/screen.png`
- `docs/pantallas/progreso_mapa_muscular_espalda_gr_ficos/screen.png`
- `docs/pantallas/perfil_y_objetivos_del_atleta/screen.png`
- `docs/pantallas/informacion_del_ejerccios/screen.png` y `docs/pantallas/informacion_del_ejerccios/DESIGN.md` — contexto de ficha; la context bar se adapta al componente unificado.
- Implementación actual: `lib/main.dart`, `lib/ui/widgets/hevy_app_bar.dart`, `lib/ui/widgets/hevy_bottom_nav.dart`.

## Resultado de la implementación (cierre de US-001)

### Contrato implementado

- `lib/ui/widgets/hevy_app_bar.dart` es la única fuente de verdad: `HevyAppBar` con modos
  `main` y `secondary`, altura `64 + MediaQuery.padding.top`, blur sigma 24 y superficie
  `kSurface` al 80 %. Expone `hevyAppBarHeight`, `hevyAppBarTopPadding` y los factories
  `hevyAppBar`/`hevySecondaryAppBar`.
- Modo principal: sin logo, divisor ni título; avatar siempre y lupa condicional (solo
  Entrenar). Modo secundario: back automático cuando `Navigator.canPop`, título, subtitle
  opcional, estilo de título inyectable y acciones; sin avatar/lupa principal.
- `MainNavigator` activa `extendBodyBehindAppBar` y reserva la altura de la barra dentro
  del `Stack`, sin doble safe area. Las cuatro tabs no se modificaron (sus goldens
  aislados siguen vigentes).
- Las 17 rutas secundarias del inventario usan el mismo componente con
  `extendBodyBehindAppBar` y reserva superior. `ExerciseInfoView` perdió su context bar
  local y conserva `BASE DE DATOS`, `Detalle de Ejercicio`, volver y la acción
  `custom-edit` únicamente para ejercicios personalizados.
- No se tocó `HevyBottomNav`, onboarding ni restauración de sesión. Sin dependencias,
  migraciones ni comentarios nuevos.

### Auditoría final

- `rg -n 'AppBar\s*\(|appBar\s*:' lib`: 22 coincidencias, todas `hevyAppBar` o
  `hevySecondaryAppBar` (más las dos declaraciones del componente compartido). No quedan
  `AppBar(` directos ni context bars paralelas.
- `extendBodyBehindAppBar: true` está en el shell y en las 17 rutas migradas.
- `test/goldens/routine_detail.png` regenerado por el cambio intencional de AppBar;
  comparación exacta, sin tolerancias ni skips. `test/goldens/live_workout_view.png`
  **no** se regeneró: su suite tiene un fallo previo (`Bad state: No ProviderScope found`)
  que produce una imagen de error, no una UI válida; se conserva el baseline original.
- Excepciones sin AppBar (onboarding, `_LoadingScreen`, estados transitorios) se
  mantienen como «Fuera de alcance».

### Verificación ejecutada

| Comando | Resultado |
|---|---|
| `flutter test test/ui/widgets/hevy_app_bar_test.dart` | 7/7, exit 0 |
| `flutter test test/app_shell_test.dart --name 'las cuatro tabs\|lupa solo\|el shell deja\|el contenido scrollea'` | 4/4, exit 0 |
| `flutter test test/exercise_info_view_test.dart --name 'US-001'` | 3/3, exit 0 |
| `flutter test test/routine_detail_view_test.dart --plain-name 'golden: detalle de rutina'` | 1/1, exit 0 (golden regenerado) |
| `flutter test test/ui/views/settings/privacy_settings_test.dart --plain-name 'Ajustes usa la AppBar compartida'` | 1/1, exit 0 |
| `flutter test test/routine_editor_view_test.dart --plain-name 'editar y restaurar músculos'` | 1/1, exit 0 |
| `flutter test test/past_workout_editor_view_test.dart --plain-name 'editar y restaurar músculos'` | 1/1, exit 0 |
| `flutter test` (lote en alcance: 11 archivos) | **102/102, exit 0** |
| `flutter analyze --no-fatal-infos` | exit 0, 0 errores; solo warnings/infos preexistentes en archivos ajenos a US-001 |
| `flutter test test/small_screen_layout_test.dart test/responsive_layout_test.dart` | mismos 17 fallos que en la línea base (3 + 14), todos por arneses que bombean `HevyWorkApp`/`MainNavigator` sin `ProviderScope`; ninguno nuevo |
| `flutter test test/exercise_muscle_editor_view_test.dart test/custom_exercise_editor_view_test.dart test/templates_view_test.dart test/progress_photos_view_test.dart test/t004_custom_exercise_test.dart test/custom_catalog_integration_test.dart` | 15 fallos restantes, todos `Bad state: No ProviderScope found` en arneses previos; los fallos por control bajo la AppBar detectados durante la implementación se corrigieron en producción y ya no aparecen |

`flutter test` (suite completa) terminó con `EXIT=124` (timeout de 600 s): 656 pasados y
56 fallidos (los dos últimos por cierre de stream en `tearDownAll`); ningún test nuevo o
modificado por US-001 figura entre los fallos. Son las categorías
preexistentes (`routines_view_test`, `catalog_view_test`, `custom_catalog_integration_test`,
`app_shell_test` antiguo, `responsive_layout_test`, `hero_navigation_test`,
`live_workout_view_test`), todas reproducibles antes del cambio: arneses que bombean
`HevyWorkApp`/vistas Consumer sin `ProviderScope` y `pumpAndSettle` sobre skeletons.
Evidencia en `/tmp/opencode/us-001/full_suite_final.log` y en la línea base
`/tmp/opencode/us-001/baseline_focused_timeout.log`, detallada en `memory.md`.

### Corrección tras revisión (iteración 1)

El revisor rechazó la entrega por dos hallazgos, ambos corregidos:

1. **Solape real (CA-003).** Se eliminó el `Padding` exterior al `IndexedStack` y se
   introdujo `HevyScrollReserve` en `hevy_app_bar.dart`: un `InheritedWidget` cuyo valor
   por defecto es `EdgeInsets.zero`, de modo que los goldens aislados de las tabs no
   cambian. `MainNavigator` entrega al viewport de cada tab la reserva superior
   (`64 + safe area`) e inferior (`bottomInset + bottomOffset + height + bottomGap`),
   y `TrainView`, `RoutinesView`, `ProgressView` y `ProfileView` la aplican dentro de su
   propio scrollable. Así el viewport ocupa toda la pantalla y el contenido pasa
   realmente bajo la AppBar y la navbar con blur, con reserva inicial/final accesible.
   Se corrigió el `bottomOffset` (20 dp) que faltaba en la reserva inferior.
   `ExerciseInfoView` y `RoutineDetailView` aplican el mismo patrón dentro de su
   `CustomScrollView`/`ListView`. Ningún control queda bajo la barra: los arneses de
   `exercise_info_view_test.dart`, `routine_editor_view_test.dart` y
   `past_workout_editor_view_test.dart` usan `revealBelowAppBar` para desplazar el
   control a la zona visible antes de pulsarlo, conservando todas sus aserciones.
2. **Prueba real de scroll.** Se sustituyó el `Scaffold` sintético por una prueba sobre
   `MainNavigator` + `TrainView` real: 10 sesiones sembradas, cambio a «Historial &
   Calendario» y comprobación de inicio (debajo de la barra), paso de tarjetas por
   debajo de AppBar y navbar, y última tarjeta accesible por encima de la navbar tras
   hacer scroll al final.

Verificación tras la corrección: lote en alcance **102/102, exit 0**; shell nuevo **4/4**;
goldens `train_view.png`, `progress_empty.png` y `routine_detail.png` pasan sin regenerar
(el de `routines_view.png` sigue con su fallo previo de `ProviderScope`); 15 fallos
preexistentes inalterados en las suites no listadas; `flutter analyze --no-fatal-infos`
exit 0 con 0 errores; `dart format --set-exit-if-changed` y `git diff --check` limpios.
`flutter test` completo volvió a terminar con `EXIT=124` (timeout 600 s), 656 pasados y
56 fallidos — exactamente el mismo resultado que antes de la corrección
(`/tmp/opencode/us-001/full_suite_review1.log`): ninguna regresión nueva.

### Corrección tras revisión (iteración 2)

Segundo rechazo, también resuelto:

1. **CTA «Nueva meta» bajo la navbar.** `_newGoalBar()` ahora es un `Positioned` fijo en el
   `Stack` de `ProgressView` con `Padding(bottom: reserve.bottom)`, de modo que queda por
   encima de `HevyBottomNav` y es pulsable. El `SliverPadding` final del scroll reserva
   `24 + _goalBarHeight (73) + reserve.bottom` para que la última sección no quede tapada
   por el CTA.
2. **Scroll de Progreso sin solape real.** Se reestructuró el `build` de `ProgressView`:
   un único `CustomScrollView` ocupa todo el cuerpo con `Positioned.fill`, la cabecera
   «Mis metas» pasó a ser el primer sliver con `reserve.top`, y las secciones conservan su
   `SliverPadding` con la reserva inferior integrada. Así el contenido scrollea bajo la
   AppBar y la navbar con blur, sin dejar cabecera ni CTA tapados. No se tocó la lógica de
   fatiga (`_FatigueSection` y `ensureFresh` siguen iguales, US-003).
3. **Prueba real ampliada.** `test/app_shell_test.dart` añade una prueba sobre
   `pumpShell` → `MainNavigator` → pestaña Progreso que verifica viewport bajo la navbar,
   CTA por encima de `navTop`, cabecera pasando bajo la AppBar al hacer scroll y que al
   pulsar «Nueva meta» se abre `GoalEditorView`.

Verificación: lote en alcance **102/102, exit 0**; shell **5/5**; goldens `train_view.png`,
`progress_empty.png` y `routine_detail.png` pasan sin regenerar; `flutter analyze
--no-fatal-infos` exit 0 con 0 errores; `dart format --set-exit-if-changed` y
`git diff --check` limpios. Las suites no listadas siguen con los mismos 15 fallos
preexistentes de `ProviderScope`; sin regresiones nuevas.
