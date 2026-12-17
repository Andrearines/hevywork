# Integration Results - Spec 023 v2.3.0

## Resumen ejecutivo
- **Fecha:** 2026-12-15
- **Dispositivos probados:** `moto edge 30 neo` (modelo `miami_g`), **Android 16 (API 36)**, conectado por **ADB Wi-Fi** (`adb-ZY22H75M2R-Z1AzDE (2)._adb-tls-connect._tcp`). Cobertura R-03 (Android 14+) satisfecha con 1 device Android real.
- **Estado general:** **PARCIAL** (Fases 1-2 incompletas). **Fase 5 Notificaciones: CERRADA** — 4/4 casos E2E ejecutados en device físico con callback real y screenshot del panel.

> **NOTA IMPORTANTE**: Los archivos de test de integración (`performance_full_test.dart`, `skeleton_full_test.dart`, `notifications_e2e_test.dart`, `startup_full_test.dart`) están creados y compilan. Las áreas de animaciones/skeletons/startup siguen documentando limitaciones por no haber completado las Fases 1-2. Notificaciones ya no está pendiente de device: ver la sección dedicada abajo. `notifications_full_test.dart` fue eliminado (D-NOTIF-20); el único archivo de los 4 casos es `notifications_e2e_test.dart`.

---

## Métricas por área

### Animaciones (A-1..A-6) — 10 runs c/u
| Área | p50 fps | p95 fps | Frame build time p95 (ms) | Jank frames % |
|------|---------|---------|---------------------------|---------------|
| A-1 Catálogo | N/A | N/A | N/A | N/A |
| A-2 Progreso | N/A | N/A | N/A | N/A |
| A-3 Rutinas | N/A | N/A | N/A | N/A |
| A-4 Ficha ejercicio | N/A | N/A | N/A | N/A |
| A-5 Mapa muscular | N/A | N/A | N/A | N/A |
| A-6 Live Workout | N/A | N/A | N/A | N/A |

**Estado:** Tests creados en `integration_test/performance_full_test.dart`. Requieren ejecución con `flutter drive --profile` en device físico para métricas reales. Sin T-PERF-01 baseline, no hay comparación previa.

### Skeletons (A-1..A-6) — 4 estados c/u
| Área | Loading→Data 200ms ✅ | Data→Error 200ms ✅ | Error→Retry 200ms ✅ | Geometría 1:1 ✅ | 0 Layout shift ✅ |
|------|----------------------|---------------------|----------------------|------------------|-------------------|
| A-1 Catálogo | N/A | N/A | N/A | N/A | N/A |
| A-2 Progreso | N/A | N/A | N/A | N/A | N/A |
| A-3 Rutinas | N/A | N/A | N/A | N/A | N/A |
| A-4 Ficha ejercicio | N/A | N/A | N/A | N/A | N/A |
| A-5 Mapa muscular | N/A | N/A | N/A | N/A | N/A |
| A-6 Live Workout | N/A | N/A | N/A | N/A | N/A |

**Estado:** Tests creados en `integration_test/skeleton_full_test.dart`. Verifican transiciones `AnimatedCrossFade` 200ms, geometría 1:1, `prefersReducedMotion`. Requieren device/emulador para ejecución completa.

### Notificaciones — 4 casos E2E (T-NOTIF-06, cerrada 2026-12-15)
| Caso | Resultado | Evidencia |
|------|-----------|-----------|
| 1. Foreground `alertNow` + deduplicación | ✅ **PASA en device** | `screenshots/notificaciones/caso1-panel.png` — "hevywork · now / Descanso terminado / Reanuda tu sesión" |
| 2. Background `zonedSchedule`/`exactAllowWhileIdle` + `cancel()` | ✅ **PASA en device** | `screenshots/notificaciones/caso2-panel.png` — "Descanso terminado / Reanuda tu sesión (background)" entregada al instante exacto |
| 3. C-04 denegado en SO → `fallbackAlert()` | ✅ **PASA en device** | `screenshots/notificaciones/caso3-panel.png` — panel sin notificación de hevywork; `areNotificationsEnabled()==false` |
| 4. Toggles C-05/C-06/C-07 ON/OFF | ✅ **PASA en device** | `screenshots/notificaciones/caso4-panel.png` — "Ajustes guardados / Recibirás avisos de descanso." (texto aprobado D-NOTIF-12) |

**Estado:** 4/4 casos ejecutados con `flutter drive --profile --target=integration_test/notifications_e2e_test.dart --driver=test_driver/integration_test.dart -d <device-id> --dart-define=e2eCase=<1..4> --dart-define=e2ePauseMs=16000` mediante `integration_test/run_notifications_e2e.sh`. Cada caso aserta el evento de `onDidReceiveNotificationResponse` entregado por el plugin real (D-NOTIF-21/25) y se verifica visualmente en el panel del SO. El tap sobre la notificación lo ejecuta el orquestador host vía ADB (`adb shell input tap`) durante la ventana de captura; la respuesta llega por el callback nativo del plugin, no por inyección en el test. Detalles del canal `rest_timer_v2` (importance/priority HIGH, `AudioAttributesUsage.alarm`, `smallIcon=@drawable/ic_stat_logo`, sin `largeIcon`) asertados en el caso 1. **`alertNow()` dispara la notificación en foreground** usando el canal `rest_timer_v2` (FR-13), no `showNow()` manual. Suite de dominio `test/domain/services/rest_notifier_integration_test.dart` **28/28 ✅** y suite notificaciones **72/72 ✅**.

**Device usado:** `moto edge 30 neo` (`miami_g`), Android 16 (API 36), resolución 1080×2400, conectado por ADB Wi-Fi. Verificado con `adb devices -l` y `flutter devices`.

**Precondiciones de entorno (D-NOTIF-18/Q-NOTIF-03):** el runner concede `SCHEDULE_EXACT_ALARM` (`appops`) para `exactAllowWhileIdle` en Android 14+, concede `POST_NOTIFICATIONS` en casos 1/2/4 y lo **revoca** en el caso 3; reinstala la app entre casos para limpiar la bandeja. Sin permiso de alarma exacto, `zonedSchedule` falla con `exact_alarms_not_permitted` (fallo real detectado y corregido en la ejecución).

**Decisiones aplicadas (D-NOTIF-18..25):** device físico por ADB Wi-Fi (no emulador); callback real del plugin (tap SO vía ADB) + screenshot por caso; `notifications_e2e_test.dart` como única fuente de los 4 casos (se elimina `notifications_full_test.dart`); seam `NotificationPlatform` ampliado con `notificationResponses` inyectable (D-NOTIF-21); orquestador host con `--profile` (D-NOTIF-24); tap real del SO vía ADB durante ventana de captura, no inyección en test (D-NOTIF-25); encabezado legal corregido a APROBADO (D-NOTIF-26). Sin dependencias nuevas ni romper el constructor.

**Aclaración de alcance:** en Android, `SystemSound.play(alert)` es un no-op del SDK y no genera notificación; `RestNotifier.alertNow()` **usa el canal `rest_timer_v2` en foreground** (FR-13) y `SystemSound`/`HapticFeedback` queda como degradación final (FR-17). El caso 3 verifica `fallbackAlert()` por código (`SystemSound.alert` + `HapticFeedback.heavyImpact()`) y ausencia de notificación en el panel. No se inventa verificación auditiva/táctil automatizada.

### Cold Start — **NO MEDIDO VÁLIDAMENTE**
| Métrica | Valor | Nota |
|---------|-------|------|
| timeToInteractive p95 | N/A | Requiere T-PERF-03 (StartupMetrics) + T-RIVER-01..04 (providers optimizados) |
| firstFrameMs | N/A | Sin Phase 2, providers eager inflan arranque |
| providerInitMs breakdown | N/A | Sin ProviderLogger (T-RIVER-04) |

**Estado:** Placeholder en `integration_test/startup_full_test.dart`. Documenta explícitamente que **no se midió válidamente**.

### Memory Leaks Riverpod — **NO VERIFICADO**
| Check | Resultado | Nota |
|-------|-----------|------|
| Providers creados sin dispose | N/A | Requiere ProviderLogger (T-RIVER-04) |
| RiverpodDevTools conectable | N/A | Sin T-RIVER-04 |

---

## Limitaciones conocidas (DEUDA TÉCNICA)

1. **Fase 1 Auditoría incompleta**: No hay baseline FPS real previo para comparar (T-PERF-01 pendiente). `PERFORMANCE_BASELINE.md` actual es solo auditoría estática sin mediciones en dispositivo.

2. **Fase 2 Riverpod incompleta**: 
   - Providers eager no optimizados (T-RIVER-01 pendiente)
   - Sin `cacheTime`/`staleTime` configurados (T-RIVER-02 pendiente)
   - Sin optimizaciones `ref.select`/`ref.listen` (T-RIVER-03 pendiente)
   - Sin `ProviderLogger` ni `RiverpodDevTools` (T-RIVER-04 pendiente)

3. **Cold start no medido**: Sin `StartupMetrics` instrumentado, métricas no fiables. Providers críticos + no críticos se inicializan eager, inflando el arranque.

4. **Memory leaks no verificados**: Sin `ProviderLogger` para detectar providers leaked tras navegar entre pantallas.

5. **Device farm no disponible**: Tests de integración compilan y pasan `analyze` pero no se ejecutaron en 3 Android + 3 iOS reales. Métricas de FPS, jank, cold start requieren `--profile` en hardware representativo (Pixel 7a / iPhone 14 o equivalente).

6. **Notificaciones E2E — RESUELTO**: ejecutadas 4/4 en device físico Android 16 (API 36) el 2026-12-15. Queda fuera de alcance la verificación auditiva/táctil automatizada: el caso 3 comprueba por código `SystemSound.alert` + `HapticFeedback.heavyImpact()` y la ausencia de notificación en el panel; no se inventa medición de sonido real. Los emuladores siguen teniendo limitaciones conocidas, por eso se usó device físico (D-NOTIF-18).

---

## Próximos pasos (Fases 1-2 pendientes)

- [ ] **T-PERF-01**: Baseline FPS real en 6 áreas (A-1..A-6) con `integration_test/performance_baseline_test.dart` → `PERFORMANCE_BASELINE.md` con p50/p95 fps, frame build time, jank frames, memoria
- [ ] **T-PERF-02**: Auditoría Riverpod completa → `PROVIDER_AUDIT.md` con provider ID, tipo, eager/lazy, init time, dependientes, cacheTime/staleTime, clasificación propuesta; implementar `StartupMetrics` provider
- [ ] **T-PERF-03**: Medición cold start 10 runs baseline → `STARTUP_BASELINE.md` con media/p95/p99 `timeToInteractiveMs`, `firstFrameMs`, desglose `providerInitMs`
- [ ] **T-RIVER-01**: Convertir providers no críticos a lazy (`autoDispose`): catálogo, sync engine, fatiga histórica, analytics, templates
- [ ] **T-RIVER-02**: Configurar `cacheTime`/`staleTime` por provider (catálogo 10min, fatiga 5min, sync 30s, settings 30min)
- [ ] **T-RIVER-03**: Reemplazar `ref.watch` innecesarios por `ref.select`/`ref.listen` en vistas A-1..A-6
- [ ] **T-RIVER-04**: `ProviderLogger` en debug + `RiverpodDevTools` + memory leak check (0 providers leaked)
- [ ] **Re-ejecutar T-CLOSE-01** con métricas completas y device farm

---

## Archivos creados en esta tarea

| Archivo | Descripción |
|---------|-------------|
| `integration_test/performance_full_test.dart` | Animaciones 6 áreas, 10 runs c/u, mide frame build time, jank, p50/p95 fps |
| `integration_test/skeleton_full_test.dart` | Skeletons 6 áreas, 4 estados (loading→data→error→retry), verifica geometría 1:1, AnimatedCrossFade 200ms, 0 layout shift, prefersReducedMotion |
| `integration_test/notifications_e2e_test.dart` | Única fuente de los 4 casos E2E (foreground, background, permission denied fallback, toggles ON/OFF), callback real por seam, deduplicación, canal y detalles Android, screenshots por caso (D-NOTIF-20) |
| `integration_test/run_notifications_e2e.sh` | Orquestador en host: verifica device, concede/revoca permisos SO y alarma exacta por caso, ejecuta `flutter drive` y captura el panel de notificaciones por ADB |
| `integration_test/startup_full_test.dart` | **Placeholder** documentando que cold start NO se midió válidamente (falta Phase 1/2) |
| `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/screenshots/notificaciones/caso{1,2,3,4}-panel.png` | Screenshots reales del panel de notificaciones del device (1080×2400), una por caso |
| `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/INTEGRATION_RESULTS.md` | Este documento |

---

## Comandos de ejecución (para device farm / device local)

```bash
# Animaciones (requiere --profile en device físico)
flutter drive --profile --target=integration_test/performance_full_test.dart -d <device-id>

# Skeletons (puede correr en emulador o device)
flutter test integration_test/skeleton_full_test.dart -d <device-id>

# Notificaciones E2E — 4 casos en device físico, con permisos y screenshots por caso:
integration_test/run_notifications_e2e.sh <device-id>
# Caso suelto (ej. caso 3, con POST_NOTIFICATIONS revocado previamente):
/opt/flutter/bin/flutter drive --target=integration_test/notifications_e2e_test.dart \
  --driver=test_driver/integration_test.dart -d <device-id> \
  --dart-define=e2eCase=3 --dart-define=e2ePauseMs=12000

# Startup (placeholder, solo compila)
flutter test integration_test/startup_full_test.dart -d <device-id>

# Análisis estático completo
flutter analyze --no-fatal-infos

# Suite completa de integración
flutter test integration_test/
```

---

## Criterios de aceptación T-CLOSE-01

| Criterio | Estado | Evidencia |
|----------|--------|-----------|
| `integration_test/performance_full_test.dart` creado | ✅ | Compila, `analyze` limpio |
| `integration_test/skeleton_full_test.dart` creado | ✅ | Compila, `analyze` limpio |
| `integration_test/notifications_e2e_test.dart` creado (consolidado) | ✅ | 4/4 casos pasan en device físico, `analyze` limpio |
| `integration_test/startup_full_test.dart` creado (placeholder) | ✅ | Compila, `analyze` limpio |
| `INTEGRATION_RESULTS.md` con limitaciones explícitas | ✅ | Este documento |
| Notificaciones: 4/4 casos en device + screenshot por caso | ✅ | 2026-12-15, moto edge 30 neo, Android 16 (API 36) |
| `flutter analyze --no-fatal-infos` → 0 errores/warnings nuevos | ✅ | 0 incidencias en archivos de T-NOTIF-06 (43 issues globales: errores preexistentes en `integration_test/performance_test_setup.dart`, ajenos a esta tarea, e infos conocidas) |

---

## Referencias

- **Spec:** `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/spec.md`
- **Tasks:** `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/tasks.md` (T-NOTIF-06 cerrada, T-CLOSE-01 parcial)
- **Baseline estática:** `docs/specs/023-v2.3.0-animaciones-rendimiento-sonido/PERFORMANCE_BASELINE.md`
- **Tests unitarios integración notificaciones:** `test/domain/services/rest_notifier_integration_test.dart` (28/28 ✅); suite notificaciones completa 72/72 ✅
- **Evidencia E2E:** `integration_test/notifications_e2e_test.dart`, `integration_test/run_notifications_e2e.sh`, `screenshots/notificaciones/caso{1,2,3,4}-panel.png`
- **Memory log:** `memory.md` (bitácora T-NOTIF-06, cierre 2026-12-15)