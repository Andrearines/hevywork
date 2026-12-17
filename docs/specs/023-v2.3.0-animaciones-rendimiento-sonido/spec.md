# Spec 023 — v2.3.0: Animaciones fluidas, rendimiento Riverpod, notificaciones descanso, skeleton loaders

## Contexto y objetivo

La **spec 022** (migraciones 014 y 022) está **aplicada y verificada estructuralmente**.
La **spec 016** cubre notificaciones de descanso (RF-1 a RF-4) con canal `rest_timer_v2` de alto volumen (`AudioAttributesUsage.alarm`), pero **Q-007 (sonido personalizado) quedó fuera de alcance**.

El usuario pide **4 mejoras principales** para la versión **2.3.0** (ya en `pubspec.yaml`):

| # | Mejora | Referencia spec anterior |
|---|--------|--------------------------|
| 1 | **Animaciones fluidas (60fps)**: optimizar existentes + añadir nuevas sin jank | Nueva — transversal |
| 2 | **Rendimiento Riverpod**: lazy loading, cache, providers optimizados, métricas arranque | Nueva — transversal |
| 3 | **Notificaciones de descanso**: sonido sistema (alarma) + smallIcon logo.app, foreground + background | Extiende **spec 016** (RF-1..RF-4), corrige Q-007 → **no asset personalizado** |
| 4 | **Skeleton loaders**: placeholders animados en TODAS las pantallas con carga async | Nueva — transversal |

> **No hay pantalla nueva**: esta spec **no genera `DESIGN.md`** nuevo. Los criterios visuales salen de `docs/constitution.md` (minimalismo Apple, sin elevation/BoxShadow) y `docs/designer.md` si existe. Los skeletons deben coincidir con la geometría final de cada vista.

## Usuarios

Atleta que entrena con la app en móvil/tablet:
- Quiere **60fps constantes** en scroll, transiciones, mapa muscular, ficha ejercicio, live workout.
- Quiere **arranque rápido** (time-to-interactive medido) y carga perezoza de providers no críticos.
- Quiere **oir el aviso de descanso siempre** (foreground + background) con sonido de alarma del sistema y vibración, viendo el logo de la app en la barra de estado.
- Quiere **feedback visual inmediato** (skeletons) mientras cargan catálogo, progreso, rutinas, ficha, mapa, live workout — sin "pantallas en blanco" ni saltos de layout.

## Historias de usuario

- **H1**: Como usuario quiero que todas las animaciones (scroll, transiciones, mapa muscular, tarjetas) vayan a **60fps estables** sin tirones ni caídas de frames.
- **H2**: Como usuario quiero que la app **inicie en < 2s** (time-to-interactive) y que los providers pesados (catálogo, sync, fatiga) carguen **bajo demanda** sin bloquear el arranque.
- **H3**: Como usuario quiero **oír el aviso de descanso** (sonido alarma + vibración) **tanto si estoy en la app como en segundo plano**, y ver el logo de hevywork en la barra de notificaciones.
- **H4**: Como usuario quiero ver **placeholders animados (skeletons)** con la forma exacta del contenido mientras cargan datos en catálogo, progreso, rutinas, ficha ejercicio, mapa muscular y live workout.

## Alcance

### Dentro de alcance (spec 023)

1. **Animaciones (60fps)**:
   - Auditoría de jank actual: `PerformanceOverlay`, `flutter analyze`, `devtools` timeline.
   - Optimizar: `ListView`/`GridView` catálogo, `CustomPainter` mapa muscular, transiciones `ExerciseInfoView`, `LiveWorkoutView`, `ProgressView`.
   - Añadir: `AnimatedSwitcher`/`CrossFade` en toggles, `Hero` en navegación miniatura→ficha, `implicit` animations en fatiga pills, `staggered` en listas.
   - Respeto `prefersReducedMotion` (accesibilidad).

2. **Rendimiento Riverpod**:
   - Auditoría completa de providers (`ProviderScope`, `ref.read`/`watch`, `autoDispose`, `family`, `future`/`stream`).
   - Convertir providers **eager → lazy** donde no sean críticos al arranque (`autoDispose` + `keepAlive` selectivo).
   - Cache con `AsyncValue` + `cacheTime` / `staleTime` apropiados.
   - Métricas: `timeToInteractive`, `firstFrameRasterized`, `providerInitTime` por provider clave.
   - Eliminar `ref.watch` innecesarios en build (usar `select`, `listen`).

3. **Notificaciones descanso (extiende spec 016)**:
   - **Sonido**: Mantener **sonido del sistema** en stream alarma (`AudioAttributesUsage.alarm` Android / default iOS). **No asset personalizado** (Q-007 cerrado → no).
   - **Icono**: `smallIcon` = `assets/images/logo.png` (app icon). **No `largeIcon`**.
   - **Foreground**: `plugin.show()` con canal `rest_timer_v2` (ya creado en 016) → sonido + vibración 1x por descanso.
   - **Background**: `zonedSchedule` con mismo canal/detalles → suena en background.
   - **Permisos**: Integrar consentimientos **C-04, C-05, C-06, C-07** de `docs/legal/consentimientos.md`.
   - **Fallback**: `SystemSound` + `HapticFeedback` si plugin/no permiso (RF-4 spec 016).

4. **Skeleton Loaders**:
   - Componente base `SkeletonLoader` (shimmer animado, `prefersReducedMotion` → estático).
   - Variantes: `SkeletonList`, `SkeletonGrid`, `SkeletonCard`, `SkeletonChart`, `SkeletonMap`, `SkeletonTable`.
   - Pantallas objetivo (todas):
     - **Catálogo ejercicios** (lista/grid + filtros)
     - **Progreso** (gráficas fatiga, tabla zonas, volume chart)
     - **Rutinas** (lista, detalle, editor)
     - **Ficha ejercicio** (KPIs, gráfico, biomecánica, activación, historial)
     - **Mapa muscular** (vectorial + datos fatiga)
     - **Live Workout** (tarjetas ejercicios, series, fatiga pills, mapa)
   - Geometría 1:1 con contenido real (evitar layout shift).

### Fuera de alcance (023)

- Sonido personalizado (asset .mp3/.wav) para notificación descanso — **Q-007 spec 016 cerrada: no**.
- `largeIcon` en notificación (heads-up expandida) — usuario eligió `smallIcon` solo.
- Migraciones drift/Postgres — no hay cambios de esquema.
- Nuevas dependencias — **AGENTS.md principio 2: lista cerrada**.
- Rediseño visual de pantallas — solo skeletons + animaciones performance.
- Spec 011 (dispositivos/HRV), 013, 022 ya cerradas.
- Pantallas nuevas, favoritos, tier, "Filtrar"/"Más opciones" ficha (fuera 015/016).

## Áreas de UI afectadas (A-xxx)

| Área | Ficheros principales | Mejoras |
|------|---------------------|---------|
| A-1 · Catálogo ejercicios | `lib/ui/views/catalog_view.dart`, `lib/ui/widgets/exercise_list.dart`, `exercise_grid.dart` | 1, 2, 4 |
| A-2 · Progreso / Fatiga | `lib/ui/views/progress_view.dart`, `lib/ui/widgets/live_fatigue_section.dart`, `zone_volume_chart.dart`, `muscle_map.dart` | 1, 2, 4 |
| A-3 · Rutinas | `lib/ui/views/routine_list_view.dart`, `routine_detail_view.dart`, `routine_editor_view.dart` | 1, 2, 4 |
| A-4 · Ficha ejercicio | `lib/ui/views/exercise_info_view.dart`, `lib/ui/widgets/exercise_kpi_grid.dart`, `exercise_chart.dart`, `exercise_history.dart` | 1, 2, 4 |
| A-5 · Mapa muscular | `lib/ui/widgets/muscle_map.dart`, `lib/ui/widgets/muscle_fatigue_painter.dart` | 1, 4 |
| A-6 · Live Workout | `lib/ui/views/live_workout_view.dart`, `_ExerciseCard`, `_EditableSetRow`, `_restPill`, `LiveFatigueSection` | 1, 2, 3, 4 |
| A-7 · Notificaciones descanso | `lib/domain/services/rest_notifier.dart`, `lib/domain/services/notification_service.dart` (nuevo), `lib/ui/views/settings/notifications_settings_view.dart` (nuevo) | 3 |
| A-8 · Riverpod providers | `lib/domain/providers/*.dart`, `lib/data/providers/*.dart`, `lib/main.dart` (ProviderScope) | 2 |
| A-9 · Skeleton components | `lib/ui/widgets/skeleton/` (nuevo directorio) | 4 |
| A-10 · Consentimientos | `lib/domain/services/consent_service.dart` (nuevo), `lib/ui/views/settings/privacy_settings_view.dart`, onboarding | 3 (legal) |

## Requisitos funcionales (EARS)

### Animaciones fluidas (60fps) — Mejora 1

- **FR-1**: CUANDO el usuario hace scroll en catálogo (lista/grid), progreso, rutinas, historial, EL SISTEMA mantiene **≥ 55fps** (p95) en dispositivos de gama media (Snapdragon 7xx / A13+), medido con `PerformanceOverlay` y `devtools` timeline.
- **FR-2**: CUANDO el usuario navega entre pantallas (catálogo → ficha, live → progreso, rutinas → editor), EL SISTEMA completa la transición en **≤ 300ms** sin frames caídos (`flutter drive` / `integration_test`).
- **FR-3**: CUANDO el mapa muscular se renderiza/actualiza (cambio frente/espalda, actualización fatiga), EL `CustomPainter` repinta en **≤ 16ms/frame** (60fps) usando `RepaintBoundary` y cache de paths.
- **FR-4**: CUANDO la fatiga pill en live workout cambia de estado (countdown → LISTO → color), LA ANIMACIÓN (color + scale) dura **150–200ms** con `Curves.easeOutCubic` y no provoca rebuild del padre.
- **FR-5**: CUANDO el usuario alterna pestañas (frente/espalda en mapa, métricas en ficha), LA TRANSICIÓN usa `AnimatedSwitcher`/`CrossFade` **≤ 200ms** sin parpadeo.
- **FR-6**: EL SISTEMA respeta `MediaQuery.of(context).disableAnimations` / `prefersReducedMotion`: todas las animaciones no esenciales se desactivan (duración 0 / estado final inmediato).

### Rendimiento Riverpod — Mejora 2

- **FR-7**: AL INICIAR la app (cold start), EL **time-to-interactive** (primer frame interactivo + providers críticos listos) es **< 2000ms** en dispositivo de referencia (medido con `WidgetsBinding.instance.addTimingsCallback` + custom metric).
- **FR-8**: LOS PROVIDERS no críticos (catálogo completo, sync engine, fatiga histórica, analytics) se inicializan **bajo demanda (lazy)** con `autoDispose` y **no bloquean** el arranque.
- **FR-9**: LOS PROVIDERS críticos (auth, userId, localDb, theme, settings) se inicializan **eager** pero en **< 500ms** combinados.
- **FR-10**: EL SISTEMA usa `ref.select((p) => p.value)` / `ref.listen` en lugar de `ref.watch` donde solo se necesita un campo, para evitar rebuilds innecesarios.
- **FR-11**: LOS PROVIDERS `FutureProvider`/`StreamProvider` tienen `cacheTime` / `staleTime` configurados: catálogo 10min, fatiga 5min, sync status 30s, user prefs 30min.
- **FR-12**: EL SISTEMA expone métricas de arranque (`providerInitTime`, `firstBuildTime`, `timeToInteractive`) en `debugPrint` (modo debug) y opcionalmente en analytics (consent C-08).

### Notificaciones descanso (extiende spec 016) — Mejora 3

- **FR-13**: CUANDO el timer de descanso alcanza `done` con app en **foreground**, EL SISTEMA invoca `RestNotifier.alertNow()` **exactamente una vez** por descanso, usando canal `rest_timer_v2` (spec 016 RF-1).
- **FR-14**: EL CANAL `rest_timer_v2` usa **sonido del sistema** en stream alarma: Android `AudioAttributesUsage.ALARM` + `Importance.HIGH` + `Priority.HIGH` + `playSound: true` + `enableVibration: true`; iOS `presentSound: true` (default). **No asset personalizado** (Q-007 cerrada).
- **FR-15**: LA NOTIFICACIÓN muestra **`smallIcon` = `@drawable/ic_stat_logo`** (vectorial monocromo blanco, constante `NotificationService.restSmallIcon`; corrige el literal inicial `assets/images/logo.png` según D-NOTIF-10 / Q-NOTIF-01, validado en T-NOTIF-03). En iOS usa la plantilla del app icon. **No `largeIcon`**.
- **FR-16**: CUANDO la app pasa a **background** con descanso en curso, EL SISTEMA programa `zonedSchedule` al instante exacto con los mismos `NotificationDetails` (canal `rest_timer_v2`), y lo cancela al reanudar (spec 016 RF-3).
- **FR-17**: SI el plugin no está disponible / permiso denegado / plataforma sin soporte, EL AVISO degrada a `SystemSound.play(SystemSoundType.alert)` + `HapticFeedback.heavyImpact()` sin excepciones ni romper el descanso (spec 016 RF-4).
- **FR-18**: LOS TOGGLES en **Ajustes → Notificaciones** (C-05, C-06, C-07) controlan: avisos on/off, sonido on/off, vibración on/off. Cambio inmediato → actualiza canal/pending notifications.
- **FR-19**: EL PERMISO de notificaciones (C-04) se solicita en onboarding (diálogo nativo SO) y es requisito para C-05/C-06/C-07. Si denegado: toggles deshabilitados + enlace a ajustes SO.

### Skeleton Loaders — Mejora 4

- **FR-20**: MIENTRAS un provider `AsyncValue` está en `loading`, LA PANTALLA muestra **skeleton(s) con geometría 1:1** al contenido final (misma altura, ancho, bordes, spacing, tipografía aproximada).
- **FR-21**: EL COMPONENTE base `SkeletonLoader` usa **shimmer animado** (gradiente moving left→right, 1500ms loop, `Curves.easeInOut`) sobre superficie `surface-low` (`#1B1B1F`).
- **FR-22**: SI `prefersReducedMotion` = true, EL SHIMMER se desactiva → color sólido `surface-low` sin animación.
- **FR-23**: VARIANTES implementadas y usadas:
  - `SkeletonList` / `SkeletonGrid` — catálogo, rutinas, historial
  - `SkeletonCard` — ficha ejercicio (KPIs, biomecánica, activación)
  - `SkeletonChart` — gráficas progreso, volume chart
  - `SkeletonMap` — mapa muscular (silhueta gris + pills fatiga)
  - `SkeletonTable` — tabla fatiga live/progreso, series live
  - `SkeletonLiveWorkout` — tarjeta ejercicio + sets + fatiga pills + mapa miniatura
- **FR-24**: TRANSICIÓN skeleton → contenido real: `AnimatedCrossFade` **200ms** (`crossFadeState` driven por `AsyncValue.when(data:..., loading:..., error:...)`), sin layout shift.
- **FR-25**: ESTADO ERROR: si provider falla, muestra `ErrorPlaceholder` (icono + mensaje + botón "Reintentar") en lugar de skeleton, mismo espacio reservado.

## Requisitos no funcionales

| ID | Requisito |
|----|-----------|
| **RNF-1** | `pubspec.yaml` **sin dependencias nuevas** (AGENTS.md §2). Solo: `flutter`, `supabase_flutter`, `drift`, `flutter_local_notifications`, `timezone`, `riverpod`, `cached_network_image`, `muscle_mapper`, `share_plus`, `image_picker`, `google_sign_in`, `uuid`, `path_provider`, `flutter_launcher_icons`. |
| **RNF-2** | **Sin migraciones** drift ni Postgres. No hay cambios de esquema. |
| **RNF-3** | **Sin `elevation` ni `BoxShadow`**. Jerarquía por tipografía, espacio, bordes hairline, superficies (constitution.md §1). |
| **RNF-4** | Código e identificadores en **inglés**; mensajes al usuario y docs en **español**. |
| **RNF-5** | Cierre obligatorio de **cada tarea**: `flutter test` verde + `flutter analyze` sin incidencias (AGENTS.md §Al terminar). |
| **RNF-6** | **60fps** medido: `PerformanceOverlay.allEnabled()`, `flutter drive --profile`, `integration_test` con `FrameTimingSummarizer`. |
| **RNF-7** | **Accesibilidad**: `prefersReducedMotion` respetado (FR-6, FR-22), semantic labels en skeletons, contrast AA, touch targets ≥ 48dp. |
| **RNF-8** | **Legal**: Consentimientos C-04..C-07 implementados según `docs/legal/consentimientos.md`. Textos legales aprobados (usuario: "Sí, apruebo los 4 borradores"). |
| **RNF-9** | **Sin regresiones** specs 001–022: tests existentes en verde. |
| **RNF-10** | **Trazabilidad**: Cada FR → ≥1 tarea T-xxx en `tasks.md` con criterios Given/When/Then. |

## Casos límite

| Caso | Comportamiento esperado |
|------|------------------------|
| Dispositivo gama baja (Snapdragon 4xx, 2GB RAM) | Animaciones simplificadas (duración 0 o reducida), skeletons más simples, providers lazy agresivo |
| `prefersReducedMotion` ON | Sin shimmer, sin transiciones animadas, skeleton estático, fatiga pill cambio inmediato |
| Permiso notificaciones DENEGADO (SO) | Toggles C-05/C-06/C-07 deshabilitados, texto "Activa en ajustes del sistema", fallback FR-17 solo en foreground |
| App killed en background con descanso activo | `zonedSchedule` ya programado → SO dispara notificación; al reabrir, estado consistente |
| Múltiples descansos consecutivos | Un solo aviso por descanso (bandera `restId`), id notificación reutilizado/limpiado (spec 016) |
| Sync falla / red lenta | Skeletons persisten hasta `data` o `error`; botón "Reintentar" en error placeholder |
| Catálogo vacío (primer uso sin sync) | `SkeletonGrid` → `EmptyState` "Sin ejercicios. Pulsa para sincronizar" |
| Tablet / horizontal / 640dp max-width | Skeletons y animaciones respetan breakpoints (spec 016 RF-11/RF-12) |
| Fonte escala 2.0 (accesibilidad) | Skeletons escalan con `textScaler.clamp(1.0, 1.3)` (spec 016 RF-12) |

## Supuestos y preguntas abiertas (resueltas por usuario)

| ID | Pregunta | Respuesta usuario | Estado |
|----|----------|-------------------|--------|
| Q-001 | ¿Qué animaciones optimizar/añadir? | **Ambas**: optimizar existentes + nuevas en pantallas con jank | Cerrada |
| Q-002 | ¿Providers lentos al arranque? | **Análisis completo + métricas** (time-to-interactive) | Cerrada |
| Q-003 | ¿Sonido personalizado (asset) para descanso? | **No**, mantener sonido sistema (alarma) — Q-007 spec 016 cerrada | Cerrada |
| Q-004 | ¿Logo notificación: app icon o específico? | **Icono app actual** (`assets/images/logo.png`) | Cerrada |
| Q-005 | ¿`largeIcon` (heads-up) o `smallIcon` solo? | **smallIcon solo** (barra de estado) | Cerrada |
| Q-006 | ¿Legal notificaciones background? | **Revisar/actualizar términos** → borradores creados y **aprobados** | Cerrada |
| Q-007 | ¿Skeletons en qué pantallas? | **Todas**: catálogo, progreso, rutinas, ficha, mapa, live workout | Cerrada |

## Decisiones (cerradas)

| ID | Decisión |
|----|----------|
| **D-001** | Spec **nueva 023** (no ampliar 016/022): 4 mejoras transversales con métricas de performance y requisitos legales de notificaciones. |
| **D-002** | **Animaciones**: Auditoría → optimizar `RepaintBoundary`, `ListView.builder` con `cacheExtent`, `CustomPainter` path cache, `Hero` en miniatura→ficha, `AnimatedSwitcher` en toggles, `implicit` en fatiga pills. Respeto `prefersReducedMotion`. |
| **D-003** | **Riverpod**: Auditoría completa → `ProviderLogger`/`RiverpodDevTools` en debug. Providers no críticos → `autoDispose` + lazy. Críticos (auth, userId, localDb, theme, settings) → eager < 500ms. `cacheTime`/`staleTime` por provider. Métricas `timeToInteractive` expuestas. |
| **D-004** | **Notificaciones descanso**: Extiende spec 016. Canal `rest_timer_v2` ya existe. **Sonido sistema (alarma)**, no asset. `smallIcon = logo.png`. No `largeIcon`. Consentimientos C-04..C-07 integrados. Fallback `SystemSound` + `HapticFeedback`. |
| **D-005** | **Skeletons**: Directorio `lib/ui/widgets/skeleton/` con base `SkeletonLoader` (shimmer 1500ms, `prefersReducedMotion` → estático). 6 variantes. `AnimatedCrossFade` 200ms skeleton↔contenido. Geometría 1:1. |
| **D-006** | **Legal**: 4 borradores en `docs/legal/` aprobados por usuario. Requisitos C-04..C-10 integrados en tareas. No bloquean implementación técnica. |
| **D-007** | **Métricas 60fps**: Dispositivo referencia = Pixel 7a / iPhone 14 (gama media 2023). Herramientas: `PerformanceOverlay`, `devtools` timeline, `integration_test` con `FrameTimingSummarizer` (p95 ≥ 55fps). |
| **D-008** | **Time-to-interactive target**: < 2000ms cold start (incl. providers críticos). Medición: `WidgetsBinding.instance.addTimingsCallback` + custom `StartupMetrics` provider. |

## Criterios de finalización

- [ ] **Animaciones**: Auditoría completada, jank identificado y corregido. `integration_test` en 6 dispositivos (3 Android, 3 iOS) → p95 ≥ 55fps en scroll, transiciones ≤ 300ms, mapa ≤ 16ms/frame. `prefersReducedMotion` verificado.
- [ ] **Riverpod**: Auditoría completada. Providers clasificados eager/lazy. `timeToInteractive` < 2000ms cold start (medido 10 runs). `cacheTime`/`staleTime` configurados. `ref.select`/`listen` usados donde aplica. `flutter analyze` 0.
- [ ] **Notificaciones descanso**: Foreground + background suenan con canal `rest_timer_v2` (sonido alarma + vibración). `smallIcon = logo.png`. Toggles C-05/C-06/C-07 funcionales en Ajustes. Permiso C-04 en onboarding. Fallback FR-17 verificado. Consentimientos sincronizados (Supabase).
- [ ] **Skeletons**: 6 variantes implementadas y usadas en 6 áreas (A-1..A-6). Geometría 1:1 verificada visualmente. Shimmer 1500ms + `prefersReducedMotion`. `AnimatedCrossFade` 200ms. Error placeholder funcional.
- [ ] **Legal**: `docs/legal/` borradores aprobados. Consentimientos C-01..C-10 implementados. `flutter test` + `flutter analyze` verdes.
- [ ] **Docs**: `docs/specs/README.md` y `memory.md` actualizados con fila 023. `AGENTS.md` actualizado si cambia algo (versión, principios).
- [ ] **Tests**: `flutter test` completo verde. `integration_test` para animaciones, notificaciones, skeletons, arranque. Sin regresiones specs 001–022.

---

> **Nota**: Esta spec extiende la **spec 016** en notificaciones (FR-13..FR-19) y cierra su **Q-007** (no asset personalizado). No duplica RF-1..RF-4 de la 016; los da por implementados y añade lo faltante (icono, consentimientos, toggles UI, fallback verificado).