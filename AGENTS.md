# AGENTS.md — hevywork v2.3.0

## Proyecto
App de entrenamiento en Flutter. El usuario registra entrenamientos
(rutinas, objetivos, peso, medidas corporales) y ve un mapa muscular
vectorial que se enroja en los músculos fatigados. Funciona sin conexión:
SQLite local (drift) como réplica de trabajo, Supabase Postgres como única
fuente de verdad, sincronización por cola. El catálogo de 1.324 ejercicios
es local y viene del asset de metadatos.

**Versión actual: 2.3.0** (spec 023: Animaciones, Riverpod, Notificaciones, Skeletons — PARCIAL, Fases 1-2 pendientes)

## Comandos
- Ejecutar: `flutter run`
- Tests: `flutter test`
- Análisis: `flutter analyze`
- Regenerar drift tras tocar una tabla: `dart run build_runner build --delete-conflicting-outputs`
- Regenerar el asset del catálogo tras actualizar el clon de `exercises-dataset/`: `dart run tool/build_catalog_asset.dart`

## Estilo y convenciones
- Minimalismo tipo Apple: superficies planas, sin `elevation` ni `BoxShadow`.
  Jerarquía por tipografía y espacio.
- El mapa de músculos se dibuja con vectores (`CustomPainter`), nunca con
  imágenes. La escala de fatiga va de frío a rojo.
- Código e identificadores en inglés; mensajes al usuario y docs en español.
- Pesos en kg en la base; conversión a lb solo al mostrar.

## Reglas
- Lee `docs/constitucion.md` y la spec activa en `docs/specs/` antes de tocar
  código. La spec manda.
- No añadas dependencias: la lista vigente está en el principio 2.

## Principio 2 — Dependencias aprobadas (v2.3.0, `pubspec.yaml`)
**Producción:**
- `flutter` (SDK)
- `supabase_flutter: ^2.17.2`
- `google_sign_in: ^6.2.1`
- `uuid: ^4.3.3`
- `drift: ^2.35.1`
- `drift_flutter: ^0.3.1`
- `path_provider: ^2.1.6`
- `cached_network_image: ^4.0.4`
- `flutter_local_notifications: ^22.3.1`
- `timezone: ^0.11.1`
- `muscle_mapper: ^1.2.0`
- `share_plus: ^11.0.0`
- `image_picker: ^1.2.4`
- `riverpod: ^2.6.1`
- `flutter_riverpod: ^2.6.1`

**Desarrollo:**
- `flutter_test` (SDK)
- `integration_test` (SDK)
- `flutter_lints: ^6.0.0`
- `drift_dev: ^2.35.1`
- `build_runner: ^2.16.1`
- `flutter_launcher_icons: ^0.14.4`

**Sin cambios respecto a v2.2.0** — `riverpod`/`flutter_riverpod` añadidos en spec 023 (T-RIVER-01 pendiente de migración).
- El esquema remoto solo cambia por migración en `supabase/migrations/`, una
  por tarea. El local, por la `schemaVersion` de drift.
- Toda tabla de Postgres necesita RLS y `user_id`; toda tabla de drift
  necesita `local_user_id`.
- No toques lo que no te pide, ni introduzcas comentarios.
- No commitees nada sin que te lo pidan.

## Al terminar cualquier tarea
- `flutter test` en verde y `flutter analyze` sin incidencias. Si no pasa,
  la tarea no está terminada.