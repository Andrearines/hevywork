# Spec 024 — v2.3.1: Cierre Rendimiento + Riverpod + E2E Device Farm

## Contexto
- **Versión objetivo**: 2.3.1 (patch sobre 2.3.0 PARCIAL)
- **Spec anterior**: 023-v2.3.0-animaciones-rendimiento-sonido (Fases 0,3,4,5 ✅ | Fases 1,2,6 ❌)
- **Objetivo**: Completar métricas FPS reales en dispositivo, optimizaciones Riverpod graduales, suite E2E en device farm local (ADB WiFi 3 Android + 3 iOS), y cierre documental real.

## Requisitos Funcionales (heredados de Spec 023, pendientes)

| FR | Descripción | Criterio medible |
|----|-------------|------------------|
| FR-1 | p95 ≥ 55fps en 6 áreas (Catálogo, Progreso, Rutinas, Ficha, Mapa, Live) | `integration_test` + `FrameTimingSummarizer` en 3 Android + 3 iOS, 10 runs/área |
| FR-2 | Transiciones Hero/navegación ≤ 300ms sin frames caídos | Medición `flutter drive --profile` device real |
| FR-3 | Mapa muscular repaint ≤ 16ms/frame (p95) | 120 iteraciones fatiga efectiva verificada |
| FR-7 | TTI cold start p95 < 2000ms (10 runs, app killed entre runs) | `StartupMetrics.providerInitMs` desglose por provider crítico |
| FR-8 | Providers no-críticos → `autoDispose` lazy (catálogo, fatiga, sync, templates, analytics) | `ProviderLogger`: no init en arranque, create on demand, dispose tras cacheTime |
| FR-9 | Providers críticos eager combinados < 500ms init | Auditoría `T-PERF-02` + medición real |
| FR-10 | `ref.watch` innecesarios → `ref.select`/`listen` en vistas A-1..A-6 | Rebuild count reducido ≥ 50% (ProviderLogger) |
| FR-11 | `cacheTime`/`staleTime` configurados por provider (tabla plan.md) | Verificación comportamiento cache + refetch |
| FR-12 | `ProviderLogger` debug + `RiverpodDevTools` + memory leak check (0 providers leaked) | Consola muestra CREATE/DISPOSE/INIT_MS; DevTools conectable |
| FR-24 | Skeleton→contenido 200ms AnimatedCrossFade verificado device | `integration_test` 6 áreas × 4 estados |

## Requisitos No Funcionales

| RNF | Descripción |
|-----|-------------|
| RNF-1 | Código: `flutter analyze --no-fatal-infos` = 0 errores, 0 warnings |
| RNF-2 | Tests: `flutter test` completo verde (excluyendo suites preexistentes con timeout) |
| RNF-3 | Coverage ≥ 80% en código nuevo (domain/services, ui/widgets/skeleton, providers) |
| RNF-4 | Sin dependencias nuevas (AGENTS.md §2) |
| RNF-5 | Migraciones Supabase solo si esquema cambia (una por tarea) |
| RNF-6 | **Medición real en dispositivo** (no auditoría estática) — `PerformanceOverlay`, `flutter drive --profile`, `FrameTimingSummarizer` |
| RNF-7 | Dispositivos referencia: Pixel 7a / iPhone 14 (o equivalentes locales) |
| RNF-8 | Trazabilidad FR↔Tarea completa en `tasks.md` |
| RNF-9 | Documentación actualizada: `README.md` specs, `memory.md`, `AGENTS.md` v2.3.1 |

## Criterios de Cierre (Definición de "Hecho")

1. `T-PERF-01`: `PERFORMANCE_BASELINE.md` con p50/p95 fps por área, frame build time, jank frames, memoria — **medidos en 6 devices**
2. `T-PERF-02`: `PROVIDER_AUDIT.md` con providers listados, eager/lazy, init time real, clasificación
3. `T-PERF-03`: `STARTUP_BASELINE.md` con media/p95/p99 TTI, firstFrameMs, desglose providerInitMs
4. `T-RIVER-01..04`: Código migrado, tests verificación lazy/cache/select/ProviderLogger
5. `T-CLOSE-01`: `INTEGRATION_RESULTS.md` con **métricas reales** (no placeholders), todos los casos verdes
6. `T-CLOSE-02`: `flutter test` completo verde + `flutter analyze` 0 + coverage ≥ 80%
7. `T-CLOSE-03`: `docs/specs/README.md` fila 024, `memory.md` entrada final, `AGENTS.md` v2.3.1
8. `T-CLOSE-04`: Revisor → **APROBADO**