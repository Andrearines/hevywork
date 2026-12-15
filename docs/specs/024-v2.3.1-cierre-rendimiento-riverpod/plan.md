# Plan 024 — v2.3.1 Cierre Rendimiento + Riverpod

## Arquitectura
- No cambia arquitectura: extiende spec 023 existente
- Riverpod ya en `pubspec.yaml` ^2.6.1 (T-RIVER-01 pendiente migración)
- `flutter_local_notifications` 22.3.3, `muscle_mapper` 1.2.0 sin cambios

## Datos
- Sin migraciones de esquema (Fases 1-2 no tocan BD)
- `user_consents` tabla ya existe (Fase 0 spec 023)

## Contratos
- `ProviderLogger` interface: CREATE/DISPOSE/INIT_MS events
- `StartupMetrics` provider ya implementado (T-ANIM-01 spec 023) — usar para T-PERF-03
- `FrameTimingSummarizer` para métricas FPS en integration_test

## Fases y Orden Obligatorio

### Fase 1 — Auditoría Real en Dispositivo (secuencial)
1. **T-PERF-01**: Medición FPS 6 áreas × 10 runs en 3 Android + 3 iOS
   - Input: devices ADB WiFi, `integration_test/performance_full_test.dart` (ya existe, actualizar para métricas reales)
   - Output: `PERFORMANCE_BASELINE.md` con datos reales
2. **T-PERF-02**: Auditoría Riverpod con ProviderLogger
   - Input: código actual, ProviderLogger implementado (T-RIVER-04 paralelo)
   - Output: `PROVIDER_AUDIT.md`
3. **T-PERF-03**: Medición cold start 10 runs con StartupMetrics
   - Input: T-PERF-02 completada, StartupMetrics provider
   - Output: `STARTUP_BASELINE.md`

### Fase 2 — Riverpod Gradual (secuencial, depende Fase 1)
4. **T-RIVER-01**: Providers no-críticos → `autoDispose` lazy
   - Archivos: `catalog_providers.dart`, `fatigue_providers.dart`, `sync_providers.dart`, `template_providers.dart`, `analytics_providers.dart`, `data/providers/` equivalentes
5. **T-RIVER-02**: `cacheTime`/`staleTime` por provider (tabla plan.md spec 023)
6. **T-RIVER-03**: `ref.watch` → `ref.select`/`listen` en vistas A-1..A-6
   - Archivos: `catalog_view.dart`, `progress_view.dart`, `routine_list_view.dart`, `exercise_info_view.dart`, `live_workout_view.dart`, `muscle_map.dart`
7. **T-RIVER-04**: `ProviderLogger` + `RiverpodDevTools` + memory leak check
   - Puede iniciar en paralelo con T-PERF-02
   - Archivos: `main.dart`, `provider_logger.dart`, tests

### Fase 3 — Cierre Real (secuencial, depende Fases 1-2 + 023 completadas)
8. **T-CLOSE-01**: Suite E2E device farm completa
   - `performance_full_test.dart` (animaciones 6 áreas)
   - `startup_full_test.dart` (cold start 20 runs)
   - `skeleton_full_test.dart` (6 áreas × 4 estados)
   - `notifications_full_test.dart` (4 casos E2E)
   - Output: `INTEGRATION_RESULTS.md` con métricas reales
9. **T-CLOSE-02**: `flutter test` completo + `flutter analyze` 0 + coverage ≥ 80%
10. **T-CLOSE-03**: Docs actualizadas (`README.md`, `memory.md`, `AGENTS.md` v2.3.1)
11. **T-CLOSE-04**: Revisión final independiente → APROBADO

## Riesgos y Mitigación

| Riesgo | Probabilidad | Impacto | Mitigación |
|--------|--------------|---------|------------|
| Device farm inestable (ADB WiFi) | Media | Alto | Tests reejecutables individualmente; fallback USB cable |
| ProviderLogger rompe tests existentes | Baja | Medio | Aislar en `kDebugMode`; tests mock para verificación |
| Métricas FPS no alcanzan p95 ≥ 55 | Media | Alto | Documentar baseline real; optimizaciones adicionales en spec futura |
| Timeout suite completa persiste | Alta (preexistente) | Medio | Excluir suites problemáticas (documentado Q-LEGAL-05-03) |

## Comandos de Verificación por Tarea

```bash
# T-PERF-01
flutter drive --profile --target=integration_test/performance_full_test.dart -d <device-id>  # ×6 devices

# T-PERF-02
flutter run --debug  # ProviderLogger en consola
flutter test test/domain/providers/provider_audit_test.dart

# T-PERF-03
flutter drive --profile --target=integration_test/startup_full_test.dart -d <device-id>  # 10 runs

# T-RIVER-01..03
flutter test test/domain/providers/*_lazy_test.dart
flutter test test/domain/providers/cache_behavior_test.dart
flutter test test/ui/views/*_rebuild_test.dart

# T-RIVER-04
flutter run --debug  # Ver CREATE/DISPOSE/INIT_MS en consola
flutter test test/core/logging/provider_logger_test.dart

# T-CLOSE-01
flutter test integration_test/  # en device farm

# T-CLOSE-02
flutter test --coverage --exclude-tags=golden --exclude=test/app_shell_test.dart --exclude=test/t006_consumers_test.dart
flutter analyze --no-fatal-infos
```