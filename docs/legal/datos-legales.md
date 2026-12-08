# Datos Legales — hevywork

> **BORRADOR PENDIENTE DE APROBACIÓN** — No usar en producción hasta aprobación expresa del usuario y revisión legal profesional.

## 1. Titular del tratamiento

| Campo | Valor |
|-------|-------|
| Nombre / Razón social | [PENDIENTE: Nombre o razón social del responsable] |
| Nombre comercial | hevywork |
| NIF / CIF | [PENDIENTE] |
| Domicilio social | [PENDIENTE] |
| Email de contacto (DPO / privacidad) | [PENDIENTE: email para ejercer derechos] |
| Teléfono de contacto | [PENDIENTE] |

## 2. Jurisdicción y público objetivo

- **Jurisdicción principal**: España (UE) — RGPD (Reglamento 2016/679) + LOPD-GDD 3/2018.
- **Público objetivo**: Usuarios mayores de **16 años** (edad mínima para consentimiento propio según RGPD Art. 8; si se dirige a menores, se requiere consentimiento del titular de la patria potestad).
- **Ámbito territorial**: Global, con cumplimiento RGPD para usuarios en EEE.

## 3. Datos tratados (categorías)

| Categoría | Detalle | Base legal | Conservación |
|-----------|---------|------------|--------------|
| **Datos de cuenta** | Email, nombre, foto perfil (opcional), proveedor auth (Google/Apple) | Ejecución contrato (Art. 6.1.b) | Mientras la cuenta exista + 30 días tras baja |
| **Datos de entrenamiento** | Rutinas, ejercicios, series, pesos, reps, RIR, descansos, timestamps | Ejecución contrato + Interés legítimo (mejora servicio) | 5 años desde último entrenamiento (interés legítimo histórico) |
| **Datos corporales** | Peso, medidas, fotos de progreso, composición corporal | Ejecución contrato + Consentimiento explícito (Art. 9.2.a — datos de salud) | 5 años desde última medición |
| **Datos de salud (especial)** | Medidas corporales, fotos progreso, fatiga muscular inferida | **Consentimiento explícito** (Art. 9.2.a RGPD) | 5 años; retirada consentimiento → supresión en 30 días |
| **Datos técnicos / logs** | IP, device ID, versión app, OS, errores, analytics anonimizados | Interés legítimo (seguridad, estabilidad) | 12 meses (logs), 24 meses (analytics agregados) |
| **Preferencias / ajustes** | Tema, unidades (kg/lb), notificaciones, sonido, idioma | Ejecución contrato | Mientras la cuenta exista |
| **Notificaciones push** | Token FCM/APNs, preferencias de aviso (descanso, recordatorios) | Consentimiento (Art. 6.1.a + ePrivacy) | Mientras el usuario no revoque + 30 días |

## 4. Finalidades del tratamiento

1. **Prestación del servicio**: Registro y sincronización de entrenamientos, rutinas, progreso corporal.
2. **Funcionalidad core**: Mapa muscular vectorial con fatiga, catálogo ejercicios, timers de descanso.
3. **Notificaciones push**: Avisos de fin de descanso (foreground + background), recordatorios de entrenamiento (opcional).
   - Canal Android `rest_timer_v2` con `AudioAttributesUsage.alarm` (stream alarma, volumen independiente).
   - iOS/macOS: notificación con sonido por defecto.
   - **El usuario controla** activación/desactivación y sonido desde ajustes.
4. **Analítica y mejora**: Métricas de uso agregadas, rendimiento (arranque, fps), detección de errores (crash logs).
5. **Seguridad y prevención de fraude**: Rate limiting, detección de cuentas comprometidas, integridad de datos.
6. **Cumplimiento legal**: Respuesta a solicitudes de derechos, obligaciones fiscales/contables.

## 5. Destinatarios / Proveedores (subencargados)

| Proveedor | Finalidad | Ubicación | Garantías |
|-----------|-----------|-----------|-----------|
| **Supabase (Postgres, Auth, Storage, Realtime, Edge Functions)** | Backend principal, auth, BD, storage fotos, sync | UE (Frankfurt) / EE.UU. (cláusulas tipo SCC) | DPA firmado, certificación ISO 27001, SOC2 |
| **Google (Firebase Cloud Messaging / Google Sign-In)** | Push notifications Android, auth opcional | EE.UU. (SCC + certificación DPF) | DPA, DPF |
| **Apple (APNs / Sign in with Apple)** | Push notifications iOS, auth opcional | EE.UU. (SCC + certificación DPF) | DPA, DPF |
| **Servidor de logs / errores (ej. Sentry, opcional)** | Monitorización errores, rendimiento | UE / EE.UU. (SCC) | DPA si aplica |

> **Nota**: No se venden ni ceden datos a terceros para publicidad. No hay redes publicitarias ni tracking cross-app.

## 6. Transferencias internacionales

- Supabase, Google, Apple pueden procesar datos en EE.UU.
- Mecanismo: **Cláusulas Contractuales Tipo (SCC) 2021/914** + **Data Privacy Framework (DPF)** donde aplica.
- El usuario puede solicitar copia de las garantías.

## 7. Plazos de conservación y supresión

| Dato | Plazo | Acción tras plazo |
|------|-------|-------------------|
| Cuenta + entrenamiento + corporal | 5 años inactividad | Anonimización (separar identificación) o supresión |
| Fotos progreso / custom exercise images | 5 años / hasta que usuario borre | Supresión física de Storage + referencia BD |
| Logs técnicos / errores | 12 meses | Purga automática |
| Analytics agregados | 24 meses | Agregación irreversible (no reversible a individuo) |
| Tokens push | Hasta revocación + 30 días | Invalidación token + borrado BD |
| Consentimientos (registro) | 5 años desde última interacción | Archivo bloqueado para prueba de consentimiento |

**Derecho al olvido**: El usuario puede solicitar supresión total en cualquier momento (Art. 17 RGPD). La app incluye opción "Eliminar cuenta y datos" en Ajustes → Privacidad.

## 8. Medidas de seguridad (Art. 32 RGPD)

- **Cifrado en tránsito**: TLS 1.2+ (Supabase, FCM, APNs).
- **Cifrado en reposo**: Supabase (AES-256), drift local (SQLCipher opcional, no activado por defecto).
- **Autenticación**: Supabase Auth (JWT, refresh tokens, MFA opcional).
- **RLS (Row Level Security)**: Todas las tablas Postgres con políticas por `user_id`.
- **Drift local**: Cada tabla con `local_user_id`; sync solo de datos del usuario autenticado.
- **Minimización**: Solo se sincronizan datos del usuario activo; no hay datos de terceros.
- **Acceso a datos**: Solo personal autorizado (desarrollo/ops) con MFA y principio de menor privilegio.
- **Plan de respuesta a incidentes**: Documentado, notificación a AEPD en 72h si procede.

## 9. Derechos del usuario (Arts. 15–22 RGPD)

| Derecho | Cómo ejercerlo en la app |
|---------|--------------------------|
| Acceso | Ajustes → Privacidad → "Descargar mis datos" (JSON + CSV) |
| Rectificación | Editar perfil, peso, medidas directamente en la app |
| Supresión / Olvido | Ajustes → Privacidad → "Eliminar cuenta y datos" |
| Limitación | Desactivar sync / notificaciones / analytics desde Ajustes |
| Portabilidad | "Descargar mis datos" genera formato estructurado (JSON) |
| Oposición | Revocar consentimientos (salud, notificaciones, analytics) en Ajustes |
| No decisiones automatizadas | No hay profiling ni decisiones automáticas con efectos jurídicos |

**Contacto DPO / Privacidad**: [PENDIENTE: email] — Respuesta en ≤ 30 días.

## 10. Cookies / Almacenamiento local / Tracking

- **No hay cookies** (app nativa, no web).
- **Almacenamiento local**: Drift (SQLite) + SharedPreferences / Keychain (tokens, preferencias).
- **Analytics**: Solo eventos anonimizados (sin ID personal), opt-out en Ajustes.
- **Identificadores de dispositivo**: FCM/APNs token solo para push; IDFA/GAID **no** se recogen.

## 11. Compras / Suscripciones (si aplica)

> [PENDIENTE: Confirmar si la app tiene compras in-app, suscripciones o es gratuita]
- Si hay compras: Apple/Google gestionan pago; hevywork solo recibe receipt válido.
- No se almacenan datos de tarjeta.
- Facturación: responsibility de la tienda (Apple/Google).

## 12. Edad mínima

- **16 años** (consentimiento propio según RGPD Art. 8).
- Si se detecta usuario menor: bloqueo de cuenta hasta verificación tutor legal.

## 13. Notificaciones push — Detalle técnico y consentimiento

### Canales y sonido
- **Android**: Canal `rest_timer_v2` — `Importance.HIGH`, `Priority.HIGH`, `playSound: true`, `enableVibration: true`, `audioAttributesUsage: AudioAttributesUsage.ALARM`.
- **iOS/macOS**: `UNNotificationCategory` con `presentSound: true` (sonido sistema).
- **Icono**: `smallIcon` = `assets/images/logo.png` (app icon). No `largeIcon`.

### Consentimiento (ePrivacy + RGPD)
- **Primer lanzamiento**: Diálogo nativo del SO (iOS) / canal notificación (Android 13+).
- **Ajustes en app**: Pantalla "Notificaciones" con toggles granulares:
  - ☐ Avisos de descanso (foreground + background)
  - ☐ Recordatorios de entrenamiento (opcional, futuro)
  - ☐ Sonido en avisos de descanso
  - ☐ Vibración
- **Revocar**: En cualquier momento desde Ajustes → Notificaciones o ajustes del SO.
- **Base legal**: Consentimiento Art. 6.1.a RGPD + Art. 9.2.a para datos de salud inferidos (fatiga).

### Background execution
- Flutter isolate / `flutter_local_notifications` `zonedSchedule` para programar aviso en background.
- No se usa `background_fetch` ni `workmanager` para otros fines.
- El token push se registra solo si el usuario acepta notificaciones.

## 14. Cambios en esta política

- Notificación en app (banner) + email si hay cuenta, con **30 días de antelación** a cambios materiales.
- Versión histórica accesible desde Ajustes → Legal.

---

## 📋 CHECKLIST DE APROBACIÓN (usuario → marcar)

- [ ] Titular / datos de contacto completados (sección 1)
- [ ] Jurisdicción y edad mínima confirmados (sección 2)
- [ ] Categorías de datos y bases legales revisadas (sección 3)
- [ ] Finalidades completas y exactas (sección 4)
- [ ] Proveedores / subencargados confirmados (sección 5)
- [ ] Transferencias internacionales y SCC/DPF aceptados (sección 6)
- [ ] Plazos de conservación y supresión aprobados (sección 7)
- [ ] Medidas de seguridad suficientes (sección 8)
- [ ] Derechos del usuario implementados en app (sección 9)
- [ ] Cookies / tracking / compras confirmados (secciones 10–11)
- [ ] **Notificaciones push: consentimiento, canal, sonido, icono, background** (sección 13) — **CRÍTICO PARA SPEC 023**
- [ ] Edad mínima 16 años confirmada (sección 12)
- [ ] Procedimiento de cambios aceptado (sección 14)

> ⚠️ **ADVERTENCIA LEGAL**: Este documento es un borrador técnico para desarrollo. **No sustituye asesoramiento jurídico profesional**. Antes de publicar, un abogado especializado en RGPD/ePrivacy debe revisar y validar el texto final, cláusulas contractuales con proveedores (DPA), y el flujo de consentimiento en la app.