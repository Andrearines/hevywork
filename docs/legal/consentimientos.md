# Consentimientos y Flujos de Consentimiento — hevywork

> **APROBADO POR EL USUARIO** — Especifica los consentimientos que la app debe recoger, cuándo, cómo, y qué implica cada uno. Base para implementación en v2.3.0.

**Versión**: 1.0 (v2.3.0)
**Estado**: Aprobado (registro en `memory.md`, spec 023)

---

## 1. Mapa de consentimientos requeridos

| ID | Consentimiento | Base legal | Categoría datos | Obligatorio para | Revocable | Dónde se gestiona |
|----|----------------|------------|-----------------|------------------|-----------|-------------------|
| C-01 | **Términos y Condiciones** | Art. 6.1.b (contrato) | Cuenta, uso general | Registro / primer uso | No (baja = eliminación cuenta) | Onboarding → checkbox obligatorio |
| C-02 | **Política de Privacidad** | Art. 6.1.b (contrato) + Art. 13 (info) | Todos | Registro / primer uso | No (baja = eliminación cuenta) | Onboarding → checkbox obligatorio (junto a C-01) |
| C-03 | **Datos de salud (medidas, fotos, fatiga)** | **Art. 9.2.a (explícito)** | Peso, medidas, fotos progreso, fatiga muscular | Primera vez que se usa función corporal/foto/mapa fatiga | **Sí** (Ajustes → Privacidad → Datos de salud) | Modal contextual al usar función |
| C-04 | **Notificaciones push (general)** | Art. 6.1.a + ePrivacy | Token FCM/APNs, preferencias notif | Primer lanzamiento (diálogo SO) | **Sí** (Ajustes → Notificaciones + SO) | Diálogo nativo SO + Ajustes app |
| C-05 | **Notificaciones: avisos de descanso** | Art. 6.1.a + ePrivacy | Token, timestamp descanso | Activar toggle "Avisos de descanso" | **Sí** (Ajustes → Notificaciones) | Toggle en Ajustes → Notificaciones |
| C-06 | **Notificaciones: sonido en avisos** | Art. 6.1.a + ePrivacy | Preferencia sonido | Activar toggle "Sonido en avisos" | **Sí** (Ajustes → Notificaciones) | Toggle en Ajustes → Notificaciones |
| C-07 | **Notificaciones: vibración** | Art. 6.1.a + ePrivacy | Preferencia vibración | Activar toggle "Vibración" | **Sí** (Ajustes → Notificaciones) | Toggle en Ajustes → Notificaciones |
| C-08 | **Analytics anonimizados** | Art. 6.1.a (consentimiento) | Eventos uso (sin ID personal) | Onboarding (opcional, default OFF) | **Sí** (Ajustes → Privacidad → Analytics) | Toggle en Ajustes → Privacidad |
| C-09 | **Sincronización en la nube (Supabase)** | Art. 6.1.b (contrato) | Todos los datos de cuenta | Login / registro | No (baja = eliminación cuenta / desactivar sync) | Onboarding + Ajustes → Cuenta → Sync |
| C-10 | **Fotos de progreso / custom exercises en Storage** | Art. 6.1.b + 9.2.a | Imágenes subidas | Primera subida foto / custom exercise | **Sí** (borrar foto/ejercicio) | Modal al subir + galería gestión |

---

## 2. Flujos de consentimiento (User Journey)

### 2.1 Onboarding — Primer lanzamiento (usuario nuevo)

```
PANTALLA 1: Bienvenida + Value Prop
  ↓
PANTALLA 2: Términos y Privacidad (C-01 + C-02)
  ├─ Checkbox "Acepto Términos y Condiciones" [REQUERIDO]
  ├─ Checkbox "He leído y acepto la Política de Privacidad" [REQUERIDO]
  ├─ Enlace "Leer Términos" → terminos.md
  ├─ Enlace "Leer Privacidad" → privacidad.md
  └─ Botón "Continuar" → habilitado solo si ambos checked
  ↓
PANTALLA 3: Permiso Notificaciones (C-04) — Diálogo NATIVO del SO
  ├─ iOS: "hevywork quiere enviarte notificaciones" → Permitir / No permitir
  ├─ Android 13+: Canal "rest_timer_v2" → Permitir / No permitir
  └─ Si DENEGA: se omite C-05/C-06/C-07; usuario puede activar luego en Ajustes
  ↓
PANTALLA 4: Analytics (C-08) — OPCIONAL, default OFF
  ├─ "¿Nos ayudas a mejorar? Enviamos datos de uso anonimizados"
  ├─ Toggle ON/OFF (default OFF)
  └─ Enlace "Más info" → privacidad.md §10
  ↓
PANTALLA 5: Registro / Login (C-09 implícito)
  ├─ Email + contraseña / Google / Apple
  └─ Al crear cuenta → C-09 aceptado implícitamente (sync necesario para servicio)
  ↓
PANTALLA 6: (Opcional) Datos iniciales — Peso, altura, objetivo
  └─ Si introduce datos → activa C-03 (modal contextual)
```

### 2.2 Primer uso de funciones con datos de salud (C-03)

**Trigger**: Usuario accede a:
- Añadir/editar peso o medida corporal
- Subir foto de progreso
- Ver mapa muscular con fatiga (calcula fatiga inferida → dato salud)

**Modal contextual**:
```
┌─────────────────────────────────────┐
│  Datos de salud                     │
│                                     │
│  Para guardar tu peso, medidas,     │
│  fotos de progreso y mostrar el     │
│  mapa de fatiga muscular, necesitamos│
│  tratar estos datos como "datos de  │
│  salud" (Art. 9 RGPD).              │
│                                     │
│  ✓ Entiendo y doy mi consentimiento │
│    explícito para el tratamiento    │
│    de mis datos corporales, fotos   │
│    y fatiga muscular inferida.      │
│                                     │
│  [Leer más en Política de Privacidad]│
│                                     │
│  [Cancelar]      [Aceptar y continuar]│
└─────────────────────────────────────┘
```
- **Cancelar**: No guarda el dato, vuelve a pantalla anterior.
- **Aceptar**: Guarda preferencia `health_data_consent = true` + timestamp. Permite la acción.

### 2.3 Configuración de notificaciones (C-05, C-06, C-07)

**Pantalla**: Ajustes → Notificaciones

```
┌─────────────────────────────────────┐
│  Notificaciones                     │
│                                     │
│  ☐ Avisos de descanso (C-05)        │
│     └─ ☐ Sonido (C-06)              │
│     └─ ☐ Vibración (C-07)           │
│                                     │
│  ☐ Recordatorios de entrenamiento   │
│     (próximamente)                  │
│                                     │
│  [Gestionar en ajustes del sistema] │
└─────────────────────────────────────┘
```

**Lógica**:
- Si SO denegó permiso (C-04): toggles deshabilitados + texto "Activa permisos en ajustes del sistema".
- Cambio toggle → guarda preferencia local + actualiza canal notificación (flutter_local_notifications).
- **Sonido**: Usa stream alarma (Android) / sonido sistema (iOS). **No asset personalizado**.
- **Icono**: `smallIcon` = logo app. No `largeIcon`.

### 2.4 Gestión de datos de salud (Revocar C-03)

**Pantalla**: Ajustes → Privacidad → Datos de salud

```
┌─────────────────────────────────────┐
│  Datos de salud y consentimiento    │
│                                     │
│  Estado: ✓ Consentimiento activo    │
│  Otorgado: 15/01/2026 10:30         │
│                                     │
│  Datos almacenados:                 │
│  • 47 registros de peso/medidas     │
│  • 12 fotos de progreso             │
│  • Mapa de fatiga (cálculo local)   │
│                                     │
│  [Retirar consentimiento]           │
│  → Los datos se marcarán para       │
│    supresión en 30 días.            │
│    El mapa de fatiga se desactivará.│
│                                     │
│  [Descargar mis datos corporales]   │
└─────────────────────────────────────┘
```

**Al retirar**:
1. `health_data_consent = false` + timestamp revocación.
2. Marcar todos los datos corporales/fotos para supresión (cola sync + drift local).
3. Desactivar mapa de fatiga (mostrar estado "Consentimiento requerido").
4. Notificación push: "Tu consentimiento de datos de salud ha sido retirado. Los datos se eliminarán en 30 días."

### 2.5 Eliminación de cuenta (Revoca todo)

**Pantalla**: Ajustes → Privacidad → Eliminar cuenta

```
┌─────────────────────────────────────┐
│  Eliminar cuenta y todos los datos  │
│                                     │
│  ⚠️ Esta acción es IRREVERSIBLE.    │
│                                     │
│  Se borrarán PERMANENTEMENTE:       │
│  • Tu cuenta y credenciales         │
│  • Todos tus entrenamientos         │
│  • Peso, medidas, fotos progreso    │
│  • Ejercicios personalizados        │
│  • Preferencias y ajustes           │
│  • Historial de notificaciones      │
│                                     │
│  Escribe "ELIMINAR" para confirmar: │
│  [________________________]         │
│                                     │
│  [Cancelar]      [Eliminar todo]    │
└─────────────────────────────────────┘
```

**Ejecución**: Llama RPC `delete_account_and_data()` (Supabase Edge Function) → borra auth user + cascada RLS + Storage + revoca tokens push + analytics.

---

## 3. Implementación técnica (para v2.3.0)

### 3.1 Estado de consentimientos (local + remoto)

**Tabla drift/local**: `user_consents`
```sql
CREATE TABLE user_consents (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  consent_id TEXT NOT NULL UNIQUE,  -- 'C-01', 'C-03', 'C-05', etc.
  granted INTEGER NOT NULL DEFAULT 0,  -- 0=no, 1=sí
  granted_at INTEGER,  -- unix ms
  revoked_at INTEGER,  -- unix ms, null si activo
  version TEXT NOT NULL,  -- versión del texto legal aceptado
  local_user_id TEXT NOT NULL,
  synced INTEGER NOT NULL DEFAULT 0
);
```

**Tabla Supabase**: `user_consents` (mirror con `user_id` FK auth, RLS).

### 3.2 Gates en código (ejemplos)

```dart
// Antes de guardar peso/medida/foto
if (!consentService.has(ConsentId.healthData)) {
  return await showHealthConsentModal(); // C-03
}

// Antes de programar notificación descanso
if (!consentService.has(ConsentId.restNotification)) {
  return; // Silencioso, no programa
}

// Antes de enviar evento analytics
if (!consentService.has(ConsentId.analytics)) {
  return; // No envía
}
```

### 3.3 Sincronización de consentimientos

- Cola `sync_consents` (outbox pattern) → Edge Function `upsert_user_consents`.
- Timestamp `granted_at` / `revoked_at` inmutable (append-only).
- Versión del texto legal (`version`) para auditoría: ej. `privacidad-v1.0`, `terminos-v1.0`.

### 3.4 Notificaciones push — Integración v2.3.0

**Archivos clave**:
- `lib/domain/services/rest_notifier.dart` — Ya existe (spec 016). Canal `rest_timer_v2`.
- `lib/domain/services/notification_service.dart` — Nuevo: gestiona permisos, toggles, canal.
- `lib/ui/views/settings/notifications_settings_view.dart` — Nueva: UI toggles C-05/C-06/C-07.

**Permisos Android 13+**:
```dart
// En notification_service.dart
final granted = await flutterLocalNotificationsPlugin
    .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
    ?.requestNotificationsPermission(); // POST_NOTIFICATIONS
```

**Canal `rest_timer_v2` (ya en spec 016)**:
```dart
AndroidNotificationChannel(
  'rest_timer_v2',
  'Avisos de descanso',
  description: 'Suena cuando el timer de descanso llega a 0',
  importance: Importance.high,
  priority: Priority.high,
  playSound: true,
  enableVibration: true,
  audioAttributesUsage: AudioAttributesUsage.alarm, // Stream alarma
);
```

**iOS**: `UNUserNotificationCenter.current().requestAuthorization([.alert, .sound, .badge])`

---

## 4. Textos legales vinculados (versiones)

| Documento | Versión | Hash (SHA-256) | Fecha |
|-----------|---------|----------------|-------|
| `terminos.md` | 1.0 | [PENDIENTE] | [PENDIENTE] |
| `privacidad.md` | 1.0 | [PENDIENTE] | [PENDIENTE] |
| `datos-legales.md` | 1.0 | [PENDIENTE] | [PENDIENTE] |

> Al aprobar, se calculan hashes y se registran aquí. Cualquier cambio → nueva versión + notificación 30 días.

---

## 5. Checklist de implementación v2.3.0 (consentimientos)

- [ ] Tabla `user_consents` en drift + migración `schemaVersion`
- [ ] Tabla `user_consents` en Supabase + RLS + migración
- [ ] `ConsentService` (Riverpod provider) con `has()`, `grant()`, `revoke()`, `watch()`
- [ ] Onboarding: Pantallas C-01, C-02 (checkboxes obligatorios), C-04 (diálogo SO), C-08 (toggle OFF default)
- [ ] Modal contextual C-03 (datos salud) en: añadir medida, subir foto, mapa fatiga
- [ ] Ajustes → Notificaciones: toggles C-05, C-06, C-07 + enlace ajustes SO
- [ ] Ajustes → Privacidad → Datos de salud: estado C-03 + botón retirar + descargar
- [ ] Ajustes → Privacidad → Analytics: toggle C-08
- [ ] Ajustes → Privacidad → Eliminar cuenta: flujo C-ALL + RPC Supabase
- [ ] Sync de consentimientos (outbox + Edge Function)
- [ ] Tests: consent gates, revocación, sync, onboarding flow
- [ ] `flutter test` verde + `flutter analyze` limpio

---

## 6. Aprobación del usuario

> **Marca cada ítem tras revisar los borradores `terminos.md`, `privacidad.md`, `datos-legales.md`, `consentimientos.md`**

- [ ] **Datos Legales** (`datos-legales.md`) — Secciones 1–14 completas y correctas
- [ ] **Política de Privacidad** (`privacidad.md`) — Coherente con Datos Legales
- [ ] **Términos y Condiciones** (`terminos.md`) — Coherente, cláusulas médicas (§6) y notificaciones (§7) correctas
- [ ] **Consentimientos** (`consentimientos.md`) — Flujos C-01 a C-10 cubiertos, UI especificada, implementación técnica clara
- [ ] **Notificaciones push v2.3.0** — Canal `rest_timer_v2`, sonido sistema, smallIcon logo, consentimiento granular (C-05/C-06/C-07) **APROBADO**
- [ ] **Edad mínima 16 años** — Confirmado
- [ ] **Jurisdicción España (RGPD/LOPD-GDD)** — Confirmado
- [ ] **Titular / contacto DPO** — [PENDIENTE: completar en datos-legales.md §1]
- [ ] **Revisión legal profesional** — Entendido que borradores requieren abogado antes de publicar

**Firma / Aprobación**: _________________________   **Fecha**: _______________

> ⚠️ **ADVERTENCIA**: Estos son borradores técnicos para desarrollo. **No sustituyen asesoramiento jurídico**. Un abogado especializado debe revisar y validar antes de publicar en producción.