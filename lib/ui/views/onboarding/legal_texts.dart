// Legal texts for onboarding - sourced from docs/legal/
// These are the full texts that users can read before consenting.

const String kTerminosContent = '''# Términos y Condiciones de Uso — hevywork

> **BORRADOR PENDIENTE DE APROBACIÓN** — No usar en producción hasta aprobación expresa y revisión legal.

**Última actualización**: [PENDIENTE: Fecha]
**Versión**: 1.0 (v2.3.0)

---

## 1. Aceptación de los términos

Al descargar, instalar, registrarte o usar **hevywork** (la "App"), aceptas estos Términos y la **Política de Privacidad** (`docs/legal/privacidad.md`). Si no estás de acuerdo, no uses la App.

La App la proporciona **[PENDIENTE: Nombre/Razón social del titular]** ("nosotros", "el Proveedor"). Datos de contacto en **Datos Legales** (`docs/legal/datos-legales.md` §1).

---

## 2. Descripción del servicio

hevywork es una aplicación de **entrenamiento y seguimiento físico** que permite:

- Crear y seguir **rutinas de entrenamiento** (ejercicios, series, pesos, reps, RIR, descansos).
- Consultar un **catálogo de 1.324+ ejercicios** con datos biomecánicos, GIFs y activación muscular.
- Visualizar un **mapa muscular vectorial** con fatiga en tiempo real (frente/espalda).
- Registrar **peso, medidas corporales, fotos de progreso y composición**.
- Recibir **avisos de fin de descanso** (foreground + background) con sonido y vibración.
- Sincronizar datos entre dispositivos vía **Supabase** (PostgreSQL + Auth + Storage).
- Funcionar **offline-first** (SQLite local con drift, sync en cola al reconectar).

La App **no es un dispositivo médico**, no diagnostica, no prescribe, y no sustituye asesoramiento profesional (médico, fisioterapeuta, entrenador certificado). Ver §6.

---

## 3. Requisitos de acceso

- **Edad mínima**: **16 años** (consentimiento propio, Art. 8 RGPD). Menores de 16: requiere autorización tutor legal.
- **Cuenta**: Registro con email + contraseña o proveedor OAuth (Google, Apple). Eres responsable de la confidencialidad de tus credenciales.
- **Dispositivo compatible**: iOS 15+ / Android 8+ (API 26+). Funciones avanzadas (mapa vectorial, notificaciones background) requieren versiones recientes.
- **Conexión a internet**: Para registro, login, sync inicial, descarga catálogo/imágenes, push notifications. Función offline disponible tras primera sync.

---

## 4. Licencia de uso

Te concedemos una licencia **revocable, no exclusiva, intransferible, no sublicenciable** para:
- Instalar y usar la App en dispositivos de tu propiedad.
- Acceder a tu cuenta y datos desde múltiples dispositivos.

**No puedes**:
- Copiar, modificar, distribuir, vender, alquilar, sublicenciar la App o su código.
- Hacer ingeniería inversa, descompilar, desensamblar (salvo lo que la ley permita expresamente).
- Usar la App para fines ilegales, dañinos, o que violen derechos de terceros.
- Acceder a sistemas, datos o redes no autorizados (ej. scraping, bots, APIs no públicas).
- Eliminar o alterar avisos de propiedad intelectual, marcas, copyright.

---

## 5. Propiedad intelectual

- **App, código, diseño, marca "hevywork", logo**: Propiedad del Proveedor / licenciantes. Todos los derechos reservados.
- **Catálogo de ejercicios (metadatos, GIFs)**: Fuente `exercises-dataset` (licencia propia / CC-BY-SA / dominio público según cada asset). Ver atribución en Ajustes → Legal → Créditos.
- **Tus datos (entrenamientos, medidas, fotos, customs)**: **Eres titular**. Nos das licencia mundial, no exclusiva, royalty-free para **almacenar, procesar, sincronizar, mostrar y hacer backup** de tus datos mientras prestamos el servicio (ver Privacidad §2–4).
- **Feedback / sugerencias**: Si nos envías ideas, reportes, mejoras, nos das licencia irrevocable para usarlas sin compensación.

---

## 6. Exención de responsabilidad médica y de resultados

> **LEE ESTA SECCIÓN CON ATENCIÓN**

**hevywork NO ES:**
- Un dispositivo médico, ni software médico (MDR 2017/745, FDA).
- Un sustituto de consejo médico, fisioterapéutico, nutricional o de entrenamiento certificado.
- Una garantía de resultados (hipertrofia, fuerza, pérdida de peso, prevención de lesiones).

**El usuario:**
- Asume **riesgo total** al realizar ejercicios, cargar pesos, seguir rutinas.
- Debe **consultar a profesional sanitario** antes de iniciar cualquier programa, especialmente si tiene patologías, lesiones, embarazo, medicación, o duda sobre su capacidad.
- Es responsable de **ejecutar los ejercicios con técnica correcta**, progresión adecuada, y detenerse ante dolor agudo, mareo, o síntoma anómalo.
- Los **timers de descanso, mapas de fatiga, sugerencias de peso/reps** son **herramientas informativas**, no prescripciones.

**El Proveedor no responde de:**
- Lesiones, daños físicos, agravamiento de patologías, o muerte derivados del uso de la App.
- Errores en datos del catálogo (pesos sugeridos, activación muscular, GIFs) — son referencias comunitarias.
- Fallos de sincronización, pérdida de datos local no sincronizada, o indisponibilidad del servicio.
- Decisiones del usuario basadas en métricas, gráficas, o avisos de la App.

---

## 7. Notificaciones push (v2.3.0)

La App envía **notificaciones push** para:
1. **Aviso de fin de descanso** — Suena/vibra cuando el timer llega a 0 (foreground + background).
2. **Recordatorios de entrenamiento** (opcional, configurable, futuro).

**Configuración:**
- Android: Canal `rest_timer_v2` — stream **alarma** (`AudioAttributesUsage.ALARM`), volumen independiente, `Importance.HIGH`.
- iOS/macOS: Notificación estándar con sonido sistema.
- Icono: `smallIcon` = logo de la app. No `largeIcon`.
- Sonido: **Sistema** (no asset personalizado).

**Control del usuario:**
- Permiso inicial: Diálogo SO (iOS) / Canal (Android 13+).
- Granular en app: **Ajustes → Notificaciones** (toggles por tipo, sonido, vibración).
- Revocación total: Ajustes del SO → Apps → hevywork → Notificaciones.

Al aceptar estos Términos, **consientes** el envío de notificaciones push con las características descritas. Puedes revocar en cualquier momento.

---

## 8. Datos personales y privacidad

El tratamiento de tus datos se rige por la **Política de Privacidad** (`docs/legal/privacidad.md`) y **Datos Legales** (`docs/legal/datos-legales.md`), que forman parte inseparable de estos Términos.

**Resumen clave:**
- Eres titular de tus datos de entrenamiento, corporales, fotos.
- Datos de salud (medidas, fotos, fatiga) → **consentimiento explícito** (retirable).
- Notificaciones push → **consentimiento** (retirable en app y SO).
- Sync en Supabase (UE/EE.UU. con SCC+DPF). Ver Privacidad §5.
- Derechos RGPD ejercibles en app (Ajustes → Privacidad) o email DPO.

---

## 9. Suscripción, pagos y cancelación (si aplica)

> [PENDIENTE: Completar si hay modelo freemium/suscripción]

- Si la App ofrece **funciones Pro/Premium** vía suscripción in-app: gestionada por **Apple App Store / Google Play**.
- Precios, periodos, renovación automática: los define la tienda. hevywork no gestiona pagos ni datos de tarjeta.
- **Cancelación**: Desde la tienda (App Store / Play Store) → Suscripciones. El acceso Pro continúa hasta fin del periodo pagado.
- **Reembolsos**: Política de la tienda (Apple / Google). hevywork no procesa reembolsos directos.

---

## 10. Conducta del usuario

Te comprometes a **no**:
- Subir contenido ilegal, ofensivo, pornográfico, violento, difamatorio, o que vulnere propiedad intelectual.
- Usar la App para acosar, amenazar, suplantar, o recabar datos de terceros sin consentimiento.
- Intentar acceder a cuentas ajenas, vulnerar auth, inyectar código, o interferir con la infraestructura.
- Compartir tu cuenta o credenciales; eres responsable de todo uso bajo tu cuenta.
- Usar bots, scripts, scrapers, o automatización no autorizada.

Incumplimiento → suspensión/terminación de cuenta (ver §11), sin perjuicio de acciones legales.

---

## 11. Suspensión y terminación

**Nosotros podemos** suspender o terminar tu acceso si:
- Incumples estos Términos (§10) o la Política de Privacidad.
- Detectamos uso fraudulento, automatizado, o que comprometa la seguridad.
- Requerimiento legal / orden judicial / autoridad competente.
- Inactividad prolongada (> 2 años) — previo aviso 30 días.

**Tú puedes** eliminar tu cuenta en cualquier momento: **Ajustes → Privacidad → "Eliminar cuenta y datos"**. Esto borra tus datos (ver Privacidad §7) y revoca acceso. No hay reembolso por periodo no disfrutado si hay suscripción (ver tienda).

Tras terminación: cesan licencias (§4), se aplica supresión per Privacidad §7, y supervivencia de §§5, 6, 8, 12, 13, 14, 15.

---

## 12. Garantías y limitación de responsabilidad

**La App se proporciona "TAL CUAL" y "SEGÚN DISPONIBILIDAD"**, sin garantías de ningún tipo (explícitas o implícitas): comercialización, idoneidad para fin particular, no infracción, disponibilidad ininterrumpida, libre de errores, o corrección de defectos.

**En la máxima medida permitida por ley**, el Proveedor **no responde** por:
- Daños indirectos, incidentales, consecuentes, punitivos, o lucro cesante.
- Pérdida de datos, beneficios, buena voluntad, oportunidad, o uso.
- Fallos de red, servidor, tienda de apps, SO, hardware, o terceros (Supabase, Google, Apple).
- Contenido de terceros (catálogo comunitario, GIFs, templates).

**Responsabilidad total máxima**: Importe pagado por el usuario en los 12 meses previos (o 100 EUR, lo mayor), salvo dolo/negligencia grave, muerte/lesión personal, fraude, o lo que la ley prohíba limitar.

---

## 13. Indemnización

Indemnizarás al Proveedor (directivos, empleados, afiliados) frente a reclamaciones, daños, costes, gastos (incl. honorarios legales razonables) derivados de:
- Tu incumplimiento de estos Términos o la ley.
- Tu contenido subido (fotos custom, ejercicios personalizados).
- Tu uso de la App en violación de derechos de terceros.

---

## 14. Ley aplicable y jurisdicción

- **Ley**: Española (incl. RGPD, LOPD-GDD, LSSI, TRLGDCU).
- **Jurisdicción**: Juzgados y Tribunales de **[PENDIENTE: Ciudad del domicilio social]**, con renuncia expresa a cualquier otro fuero que pudiera corresponder.
- **Consumidores**: Si eres consumidor (persona física, uso no profesional), puedes reclamar ante tus tribunales de domicilio (Art. 52.1 LEC) y te ampara TRLGDCU.

---

## 15. Disposiciones generales

- **Integridad**: Si una cláusula es nula/ineficaz, las demás subsisten. Se sustituirá por una válida de efecto equivalente.
- **No renuncia**: El no ejercer un derecho no implica renuncia al mismo.
- **Cesión**: El Proveedor puede ceder sus derechos/obligaciones (notificación previa 30 días). Tú no puedes ceder los tuyos.
- **Idioma**: Versión en español prevalece. Traducciones son cortesía.
- **Versión vinculante**: La publicada en la App / Ajustes → Legal / repositorio oficial.

---

## 16. Contacto

**Para dudas, ejercer derechos, o notificaciones legales**:
- Email: [PENDIENTE: email DPO / legal]
- Asunto: "hevywork Legal — [Tema]"

---

> ⚠️ **ADVERTENCIA LEGAL**: Borrador técnico. **Requiere revisión de abogado** (derecho digital, consumo, RGPD) antes de publicar. No sustituye asesoramiento profesional.''';

const String kPrivacidadContent = '''# Política de Privacidad — hevywork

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

> ⚠️ **ADVERTENCIA LEGAL**: Este documento es un borrador técnico. **No sustituye asesoramiento jurídico profesional**. Requiere revisión de abogado especializado en RGPD/ePrivacy antes de publicar.''';
