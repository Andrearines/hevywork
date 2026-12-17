# Política de Privacidad — hevywork

> **BORRADOR PENDIENTE DE APROBACIÓN** — Versión vinculada a `datos-legales.md`. No publicar sin aprobación expresa y revisión legal.

**Última actualización**: [PENDIENTE: Fecha]
**Versión**: 1.0 (v2.3.0)

---

## 1. Responsable del tratamiento

**hevywork** (en adelante, "la App", "nosotros", "el Responsable")
- Datos de contacto: ver **Datos Legales** (`docs/legal/datos-legales.md` §1)
- Delegado de Protección de Datos (DPO): [PENDIENTE: email]

---

## 2. Qué datos recogemos y por qué

Resumen por categorías (detalle completo en **Datos Legales §3–4**):

| Qué | Para qué | Base legal |
|-----|----------|------------|
| Cuenta (email, nombre, foto, proveedor auth) | Identificarte, sincronizar datos, seguridad | Contrato (Art. 6.1.b) |
| Entrenamientos (rutinas, series, pesos, descansos) | Funcionalidad core: registro, progreso, fatiga | Contrato + Interés legítimo |
| Datos corporales (peso, medidas, fotos, composición) | Seguimiento físico, gráficas, mapa muscular | Contrato + **Consentimiento explícito** (salud, Art. 9.2.a) |
| Preferencias (tema, unidades, notificaciones, sonido) | Personalizar experiencia | Contrato |
| Datos técnicos (IP, device, versión, logs, errores) | Estabilidad, seguridad, rendimiento | Interés legítimo |
| Token push (FCM/APNs) | Enviar notificaciones (descanso, recordatorios) | **Consentimiento** (Art. 6.1.a + ePrivacy) |

**No recogemos**: Datos de contacto de tu agenda, ubicación precisa, micrófono, cámara (salvo que elijas subir foto), datos bancarios, IDFA/GAID, historial de otras apps.

---

## 3. Datos de salud (categoría especial)

Los **datos corporales, fotos de progreso y fatiga muscular inferida** se consideran **datos de salud** (Art. 9 RGPD).

- **Solo los tratamos con tu consentimiento explícito**, que das al activar las funciones correspondientes (ej. añadir medida, subir foto, ver mapa de fatiga).
- Puedes **retirar el consentimiento** en cualquier momento desde **Ajustes → Privacidad → Datos de salud**. La retirada no afecta a la licitud del tratamiento previo.
- Al retirar: los datos se marcan para supresión en 30 días (ver §7).

---

## 4. Notificaciones push (detalle para v2.3.0)

### Qué notificaciones enviamos
1. **Aviso de fin de descanso** — Suena/vibra cuando el timer de descanso llega a 0.
   - **Foreground**: aviso inmediato con sonido + vibración (canal alarma).
   - **Background**: programado con `zonedSchedule` al instante exacto.
2. **Recordatorios de entrenamiento** (opcional, futuro) — Aviso a hora configurada.

### Configuración técnica
- **Android**: Canal `rest_timer_v2` — `Importance.HIGH`, `Priority.HIGH`, `AudioAttributesUsage.ALARM` (stream alarma, volumen independiente del multimedia).
- **iOS/macOS**: Notificación estándar con `presentSound: true` (sonido sistema).
- **Icono**: `smallIcon` = icono de la app (`logo.png`). No se usa `largeIcon`.
- **Sonido**: **Sonido del sistema** (stream alarma / default). **No se usa asset de sonido personalizado**.

### Tu control
- **Al instalar/actualizar**: El SO pide permiso (iOS: diálogo; Android 13+: canal).
- **En la app**: **Ajustes → Notificaciones** — Toggles independientes:
  - Avisos de descanso (on/off)
  - Sonido en avisos (on/off)
  - Vibración (on/off)
  - Recordatorios (futuro, on/off)
- **En el SO**: Ajustes del sistema → Apps → hevywork → Notificaciones (revocación total).

**Base legal**: Consentimiento (Art. 6.1.a RGPD + Directiva ePrivacy). Para datos de salud inferidos en la notificación (fatiga): Art. 9.2.a con consentimiento explícito.

---

## 5. Con quién compartimos tus datos (subencargados)

| Proveedor | Qué hace | Dónde | Garantías |
|-----------|----------|-------|-----------|
| **Supabase** | BD Postgres, Auth, Storage, Realtime, Edge Functions | UE (Frankfurt) / EE.UU. | DPA, SCC, ISO 27001, SOC2 |
| **Google (FCM, Sign-In)** | Push Android, auth opcional | EE.UU. | DPA, DPF |
| **Apple (APNs, Sign in with Apple)** | Push iOS, auth opcional | EE.UU. | DPA, DPF |

**No vendemos datos**. No hay redes publicitarias, brokers de datos, ni tracking cross-app.

Ver **Datos Legales §5–6** para detalle de transferencias internacionales (SCC 2021/914 + DPF).

---

## 6. Cuánto conservamos tus datos

| Dato | Plazo | Qué pasa después |
|------|-------|------------------|
| Cuenta + entrenamientos + corporales | 5 años inactividad | Anonimización o supresión |
| Fotos progreso / imágenes custom | 5 años / hasta que borres | Supresión Storage + BD |
| Logs técnicos / errores | 12 meses | Purga automática |
| Analytics agregados | 24 meses | Agregación irreversible |
| Token push | Hasta revocar + 30 días | Invalidación + borrado |
| Consentimientos (registro) | 5 años | Archivo bloqueado (prueba) |

Ver **Datos Legales §7** para tabla completa.

---

## 7. Tus derechos (RGPD Arts. 15–22)

| Derecho | En la app | Por email |
|---------|-----------|-----------|
| **Acceso** | Ajustes → Privacidad → "Descargar mis datos" (JSON/CSV) | [PENDIENTE: email DPO] |
| **Rectificación** | Edita perfil, peso, medidas directamente | — |
| **Supresión / Olvido** | Ajustes → Privacidad → "Eliminar cuenta y datos" | — |
| **Limitación** | Desactiva sync, notificaciones, analytics | — |
| **Portabilidad** | "Descargar mis datos" → formato estructurado | — |
| **Oposición** | Revoca consentimientos (salud, notifs, analytics) | — |
| **No decisiones automatizadas** | No hay profiling ni decisiones automáticas con efectos jurídicos | — |

**Plazo de respuesta**: ≤ 30 días (prorrogable 2 meses si complejidad).

---

## 8. Seguridad (Art. 32 RGPD)

- **Cifrado en tránsito**: TLS 1.2+ en todas las comunicaciones (Supabase, FCM, APNs).
- **Cifrado en reposo**: Supabase (AES-256). Local: SQLite (drift) — opcional SQLCipher.
- **Autenticación**: Supabase Auth (JWT, refresh tokens, MFA opcional).
- **Aislamiento de datos**: **RLS en Postgres** (políticas por `user_id`). **Drift local** con `local_user_id` por tabla.
- **Minimización**: Solo sincronizamos datos del usuario autenticado.
- **Acceso interno**: Solo personal autorizado, MFA, menor privilegio.
- **Plan de incidentes**: Documentado, notificación AEPD en 72h si procede.

---

## 9. Transferencias internacionales

Supabase, Google y Apple pueden procesar datos en EE.UU.
- Mecanismo: **Cláusulas Contractuales Tipo (SCC) 2021/914** + **EU-U.S. Data Privacy Framework (DPF)**.
- Puedes solicitar copia de las garantías al DPO.

---

## 10. Cookies, almacenamiento local y tracking

- **No hay cookies** (app nativa).
- **Almacenamiento local**: Drift (SQLite) + SharedPreferences (Android) / Keychain (iOS) para tokens y preferencias.
- **Analytics**: Eventos **anonimizados** (sin ID personal). Opt-out en Ajustes → Privacidad.
- **Identificadores de dispositivo**: Solo token FCM/APNs para push. **No** se recogen IDFA (iOS) ni GAID (Android).

---

## 11. Compras / Suscripciones

> [PENDIENTE: Confirmar modelo de negocio]
- Si hay compras in-app: Apple App Store / Google Play gestionan el pago. hevywork solo valida receipt.
- No almacenamos datos de tarjeta.
- Facturación: responsabilidad de la tienda.

---

## 12. Edad mínima

**16 años** (Art. 8 RGPD: consentimiento propio).
- Si detectamos menor de 16: bloqueo de cuenta hasta verificación tutor legal.
- No dirigimos la app a menores de 13 años (COPPA no aplica directamente, pero seguimos principio de precaución).

---

## 13. Cambios en esta política

- Notificación en app (banner) + email (si hay cuenta) con **30 días de antelación** a cambios materiales.
- Versión histórica accesible en **Ajustes → Legal → Historial de privacidad**.
- El uso continuado tras notificación implica aceptación de la nueva versión.

---

## 14. Contacto

**Delegado de Protección de Datos (DPO)**: [PENDIENTE: email]
**Autoridad de control**: AEPD (España) — `https://www.aepd.es` — C/ Jorge Juan 6, 28001 Madrid.

---

> ⚠️ **ADVERTENCIA LEGAL**: Este documento es un borrador técnico. **No sustituye asesoramiento jurídico profesional**. Requiere revisión de abogado especializado en RGPD/ePrivacy antes de publicar.