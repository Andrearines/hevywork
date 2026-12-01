# Investigación de mapas outdoor con MapLibre

Investigación para futura planificación, no spec aprobada ni dependencias instaladas.

Fuentes consultadas 2026-11-28.

MapLibre es una opción exploratoria elegida por el usuario, no una decisión normativa del proyecto ni una implementación aprobada. Este documento no aprueba, prescribe ni instala nada: no se ha añadido ninguna dependencia, no se ha modificado ninguna spec, ningún esquema, ningún archivo de código ni la configuración del proyecto. Todo lo descrito es material de estudio para una eventual planificación futura.

**Contexto del proyecto (para que este documento sea autocontenido).** La aplicación es una app de entrenamiento en Flutter. El usuario registra entrenamientos (rutinas, objetivos, peso, medidas corporales) y visualiza un mapa muscular vectorial que se enroja en los músculos fatigados. Funciona sin conexión: SQLite local con drift como réplica de trabajo, Supabase Postgres como única fuente de verdad y sincronización por cola (outbox). El catálogo de ejercicios es local. La convención de estilo es minimalismo tipo Apple: superficies planas, sin elevación ni sombras, jerarquía por tipografía y espacio; los pesos se guardan en kg y se convierten a lb solo al mostrar; el código y los identificadores van en inglés y los mensajes al usuario y la documentación en español. Cualquier noción de «mapa» en este documento es un concepto nuevo y ajeno al mapa muscular ya existente, y se plantea siempre desacoplado de la arquitectura de datos descrita.

**Cómo leer este documento.** Las veinte secciones están numeradas. Donde se citan condiciones de servicios, precios, licencias o límites, se recogen tal como aparecen publicados en las fuentes oficiales consultadas en la fecha indicada y deben revalidarse antes de cualquier decisión. No hay conclusiones legales, no hay cifras inventadas, no hay comandos de instalación y no hay identificadores de decisiones, preguntas o tareas.

---

## 1. Propósito y estado

El propósito es reunir, en un único documento, la información necesaria para decidir *en el futuro* si tendría sentido incorporar algún tipo de cartografía para actividad outdoor, y qué implicaciones tendría en datos, coste, licencias, offline, arquitectura y privacidad. No es una spec, no es un plan de entrega y no sustituye a ninguna de las specs activas del proyecto.

Estado actual:

- **Exploratorio.** Se estudian opciones; no hay elección cerrada.
- **Sin implantación.** Ningún paquete, clave, servicio, esquema ni tabla asociada a mapas existe en el proyecto.
- **Sin compromiso.** Nada de lo aquí escrito autoriza a tocar código, dependencias, migraciones ni el catálogo.
- **Sin decisión normativa.** La preferencia del usuario por MapLibre se trata como hipótesis de trabajo, no como regla.

El resultado esperado de esta investigación es únicamente claridad sobre preguntas, riesgos y variables a medir en una eventual fase de viabilidad.

## 2. Actividades outdoor consideradas

Se estudian cuatro actividades, solo para caracterizar qué exigiría un mapa si algún día se decidiera soportarlas. Ninguna está hoy en el alcance de la app.

- **Correr.** Interés principal: dibujar el recorrido registrado sobre una base cartográfica legible, con bajo consumo de batería y una capa de track simple. Sugiere estilos sobrios, alto contraste y poca densidad de etiquetas.
- **Caminar / senderismo.** Interés principal: senderos, caminos y puntos de interés; el relieve cobra más importancia que en ciudad. Sugiere la posible inclusión de curvas de nivel o sombreado de relieve como elemento *visual*.
- **Ciclismo.** Interés principal: red de vías, carriles y rutas largas; mayor extensión geográfica por sesión y, por tanto, mayor peso potencial de cualquier paquete de datos.
- **Montaña.** Interés principal: relieve, desnivel y orientación; es el caso que más tensiona el tamaño de los datos, la legibilidad del estilo y el consumo de GPS en background.

En todos los casos el mapa sería, como mucho, una superficie de *visualización* del track ya persistido localmente. No se plantea que el mapa genere, corrija ni sea fuente de verdad de los datos de entrenamiento.

## 3. Por qué MapLibre como opción exploratoria

MapLibre se examina porque reúne varias características que encajan con las restricciones del proyecto, sin que eso lo convierta en obligatorio:

- Es un motor de renderizado de código abierto, derivado de la especificación de estilos vectoriales, sin un proveedor de teselas impuesto.
- Consume **StyleJSON**, un formato declarativo que separa el *estilo* de los *datos*, lo que permitiría cambiar de proveedor de teselas sin reescribir la capa de presentación.
- No exige, por sí mismo, una clave de API ni un registro para funcionar: la clave, si aparece, vendría del proveedor de teselas elegido, no del motor.
- Existe un paquete para Flutter (`maplibre` en pub.dev) y un repositorio oficial `flutter-maplibre`, lo que lo hace evaluable en el stack actual del proyecto.
- Encaja con la convención estética del proyecto: al controlar el StyleJSON se podría mantener una estética plana, sin sombras ni elevación, con jerarquía por tipografía.

Estas razones son argumentos de evaluación, no una resolución. Cualquier adopción futura requeriría revalidar madurez del paquete Flutter, compatibilidad de versiones, licencias y coste total. La sección 16 compara alternativas.

## 4. Mapa de capas: motor, datos, teselas, estilo, hosting y formatos

La siguiente tabla separa las decisiones por capa para dejar claro que son independientes entre sí.

| Capa | Qué decide | Opciones candidatas estudiadas | Notas |
| --- | --- | --- | --- |
| Motor de renderizado | Dibuja el mapa en pantalla | MapLibre GL vía `flutter-maplibre`; alternativas en §16 | Es la única capa que «pinta»; no aporta datos por sí sola |
| Datos base | Contenido geográfico | OpenStreetMap (OSM), esquema OpenMapTiles | OSM es la fuente; el esquema define qué atributos llegan a la tesela |
| Formato de tesela | Cómo se empaquetan los datos | Vector tiles; PMTiles; MBTiles | Vector permite reestilizar sin regenerar; raster fija el aspecto |
| Estilo | Aspecto visual | StyleJSON, con `sources`, `layers`, `glyphs` y `sprite` | Independiente del proveedor de teselas |
| Recursos del estilo | Tipografías e iconos | Glyphs (fuentes), sprites (iconos), DEM para relieve | Deben estar disponibles también offline si el mapa debe funcionar sin red |
| Hosting / servicio | De dónde llegan las teselas | OpenFreeMap, `tile.openstreetmap.org`, self-host, archivo local | Cada uno con políticas y licencias distintas (§6, §9) |
| Formato offline | Cómo se guarda el paquete | PMTiles (archivo único direccionable por rangos) o MBTiles (SQLite) | La elección condiciona actualización, integridad y compatibilidad (§7) |
| Relieve (visual) | Colinas / curvas de nivel | DEM raster → hillshade / contornos | Solo visual en esta investigación; no navegación ni análisis (§15) |

Punto clave: la tabla muestra que **motor ≠ datos ≠ hosting ≠ estilo**. Elegir MapLibre no decide de dónde vienen las teselas ni si el mapa funcionará sin conexión.

## 5. Coste inicial 0 € frente a «gratis e ilimitado», y costes ocultos

Es posible que un prototipo con motor open-source y teselas públicas tenga un **coste inicial de 0 €**: no hay licencia de motor, no hay clave de pago y no hay factura de arranque. Eso **no equivale a «gratis e ilimitado»**. El coste inicial cero describe solo el momento de empezar, no el coste de operar ni de escalar.

Costes que no aparecen en la factura de arranque y que habría que considerar en una viabilidad:

- **Generación de teselas:** cómputo y tiempo para producir paquetes a partir de un extracto OSM, y para regenerarlos cuando los datos cambien.
- **Almacenamiento y distribución:** espacio donde vive el archivo, CDN o ancho de banda, y tráfico de salida (egress) si se sirve desde infraestructura propia.
- **Almacenamiento en el dispositivo:** el paquete offline ocupa espacio del usuario y compite con el resto de la app.
- **Batería y radio:** GPS en background y descargas consumen energía; es un coste de experiencia, no monetario.
- **Mantenimiento:** actualizaciones del motor, del paquete Flutter, del esquema de teselas y de las políticas de los proveedores.
- **Ausencia de SLA:** un servicio sin acuerdo de nivel implica coste de riesgo y de mitigación, no un ahorro garantizado.
- **Cumplimiento:** atribución, revisión de licencias y, llegado el caso, asesoramiento legal (§9).
- **Soporte y operación:** monitorización, incidencias y trabajo de ingeniería que no factura el proveedor de teselas.

Conclusión de esta sección: el «0 €» es una propiedad del punto de partida; el coste real es una variable a medir, no una cifra a suponer. No se afirma aquí ningún importe.

## 6. Proveedores de teselas: OpenFreeMap y tile.openstreetmap.org

Ambos se estudian como servicios públicos. Las condiciones se recogen **según lo publicado en las fuentes oficiales consultadas el 2026-11-28 y deben revalidarse**, porque este tipo de políticas cambia.

### OpenFreeMap

- No requiere **clave (key)** ni **registro** para su uso.
- Permite **uso comercial**.
- No declara **límites de vistas** (no publica un tope de visualizaciones o peticiones de mapa).
- Para la descarga offline publicada: **máximo de 3.000 teselas / 50 MB por descarga** y **4 descargas paralelas**.
- Requiere un **User-Agent** identificable en las peticiones.
- Las **descargas adicionales** deben ser **iniciadas por el usuario** (no automatizadas en background a espaldas de la persona).
- **Sin SLA**: no hay acuerdo de nivel de servicio ni garantía de disponibilidad.

Lectura para el proyecto: encaja con la idea de un mapa online sin clave, pero el tope por descarga y la condición de «iniciado por el usuario» limitan cualquier estrategia de paquetes offline grandes y obligan a diseñar la descarga como acción explícita y fragmentada. La ausencia de SLA es un riesgo a considerar (§18).

### tile.openstreetmap.org

- Pensado para **uso online ligero** bajo su política de uso; no es un servicio para consumo masivo.
- **Prohibido** el **bulk download**, el **prefetch** y la creación de **paquetes offline** a partir de sus teselas.
- Exige **atribución** OSM, un **User-Agent** válido y el respeto de las directivas de **caché**.

Lectura para el proyecto: sirve, como mucho, para un mapa online de baja intensidad y siempre respetando la política. **No es una fuente válida para generar paquetes offline**; para offline habría que acudir a otros datos o a un proveedor que lo permita (§7, §13).

## 7. PMTiles / MBTiles: empaquetado offline dentro de la app o descargado

Si algún día se quisiera mapa sin conexión, el paquete de teselas tendría que estar físicamente en el dispositivo. Se estudian dos vías, sin decidir ninguna:

**A. Incluido en la app (asset del paquete de aplicación).**

- Ventaja: disponible desde la primera ejecución, sin red.
- Consecuencias: aumenta el tamaño de distribución de la app; los datos solo se actualizan con una nueva versión de la aplicación; cualquier región o zoom añadido engorda el binario para todos los usuarios.

**B. Descargado a almacenamiento privado de la app.**

- Ventaja: el usuario elige región y el tamaño del binario no crece; permite versionar paquetes.
- Consecuencias: requiere red en el momento de la descarga; exige que la descarga sea una acción iniciada por el usuario (coherente con §6); obliga a gestionar permisos, cuotas y estado.

Aspectos que quedan **a validar** en ambos casos, y que hoy no están resueltos:

- **Actualización:** cómo se detecta una versión nueva, cómo se sustituye un paquete sin dejar el mapa inconsistente y con qué cadencia.
- **Integridad:** verificación de que el archivo descargado está completo y no corrupto (por ejemplo, mediante comprobaciones de suma/hash y validación de rangos antes de usarlo).
- **Borrado:** liberación de espacio, limpieza de paquetes obsoletos y borrado cuando el usuario lo solicite, en línea con las políticas de retención (§12).
- **Compatibilidad:** que la versión del motor, del esquema de teselas y del StyleJSON sean compatibles con el archivo; PMTiles y MBTiles no son intercambiables y cada uno tiene su propio modelo de acceso.
- **Recursos auxiliares:** glyphs, sprites y DEM también deben estar presentes localmente; un paquete de teselas sin ellos no produce un mapa completo (§8).

No se afirma aquí qué formato es mejor ni se dan tamaños.

## 8. StyleJSON, recursos y tabla offline frente a red

Un **StyleJSON** es un documento declarativo que describe `sources` (de dónde vienen las teselas), `layers` (qué se pinta y con qué colores o grosores), `glyphs` (fuentes para las etiquetas) y `sprite` (iconos). Para el relieve visual se añadiría una fuente **DEM** raster de la que derivar hillshade o curvas de nivel; en esta investigación el DEM es **solo visual**, no navegación ni análisis de elevación (§15). La separación entre estilo y datos es lo que permite reestilizar sin regenerar teselas (§10).

La tabla siguiente distingue qué funciona **sin red** y qué **requiere red**, asumiendo que el proyecto mantiene su arquitectura actual (drift local + outbox + Supabase):

| Elemento | Sin red (offline) | Con red |
| --- | --- | --- |
| GPS / posición del dispositivo | Funciona (sensor local) | Funciona |
| Persistencia local en drift | Funciona (réplica de trabajo) | Funciona |
| Cola de sincronización (outbox) | Se acumula localmente, pendiente de envío | Se vacía al sincronizar |
| Track / recorrido registrado | Se guarda localmente | Se guarda y puede sincronizarse |
| GPX local (lectura/escritura de archivo, si existiera) | Funciona sobre archivo local | Funciona |
| Pintado del mapa | **Solo si el paquete completo está disponible localmente** (teselas + glyphs + sprites + DEM + estilo); si no, no hay base que dibujar | Funciona si el proveedor de teselas responde |
| Descarga de paquetes de mapa | No aplica (requiere red) | Requiere red y acción iniciada por el usuario |
| Sincronización con Supabase (fuente de verdad) | No disponible; queda diferida en el outbox | Requiere red |
| Routing / servicios online | No disponible | Requiere red (además, fuera del MVP, §15) |

Lectura clave: el mapa **no es** la parte que garantiza el funcionamiento offline del proyecto; el funcionamiento offline ya lo aportan GPS, drift, outbox y track locales. El mapa solo funciona offline **si** se ha resuelto por completo el paquete local de la sección 7. A la inversa, todo lo que implique descarga, Supabase o servicios online necesita red.

## 9. Atribución y licencias (sin conclusión legal)

Esta sección enumera obligaciones y fuentes de licencia **a revisar**; **no emite ninguna conclusión legal** y no sustituye a un asesoramiento cualificado. Antes de cualquier decisión habría que validar cada punto con las fuentes oficiales y, si procede, con asesoría legal.

- **OSM / ODbL:** los datos de OpenStreetMap se distribuyen bajo ODbL, con obligaciones de **atribución** y de *share-alike* sobre obras derivadas de la base de datos. La página de copyright de OSM es la referencia oficial del texto de atribución.
- **Atribución visible:** cualquier mapa basado en OSM debe mostrar la atribución correspondiente de forma legible, incluso en offline y aunque el estilo se haya personalizado.
- **OpenMapTiles:** el esquema y las herramientas tienen sus propias condiciones; hay que distinguir entre la licencia del esquema, la de las teselas generadas y la de los datos OSM subyacentes.
- **Estilos:** un StyleJSON propio, uno derivado de un estilo de terceros y los estilos de un proveedor pueden tener licencias distintas.
- **Fuentes (glyphs) e iconos (sprites):** tipografías e iconos son obras con licencia propia; su redistribución dentro de un paquete offline es un punto específico a comprobar.
- **DEM / relieve:** los datos de elevación provienen de fuentes diversas con licencias y requisitos de atribución heterogéneos; no se puede asumir que todo DEM es reutilizable sin condiciones.
- **Proveedores de teselas:** las políticas de uso (§6) son condiciones de servicio adicionales, independientes de la licencia de los datos.

Sin conclusión: no se afirma que una combinación concreta sea legal, compatible o suficiente. Es una lista de verificación, no un dictamen.

## 10. Personalización del estilo y cuándo regenerar datos

**Herramientas y capas.**

- **StyleJSON:** se puede editar de forma declarativa para ajustar colores, grosores, visibilidad por zoom y etiquetado, manteniendo la estética plana del proyecto.
- **Maputnik:** editor visual de estilos que permite iterar sobre un StyleJSON sin recompilar la app; útil como herramienta de diseño, no como dependencia del proyecto.
- **Capas en Flutter:** el track del usuario, los marcadores o cualquier énfasis se dibujarían como capas superpuestas del propio motor o con `CustomPainter`, sin mezclarlos con los datos base.

**Dos estilos hipotéticos (solo como ejercicio de diseño).**

- **Entrenamiento:** sobrio, alto contraste, pocas etiquetas, sin relieve, pensado para correr o ciclismo urbano y coherente con el minimalismo tipo Apple del proyecto.
- **Montaña:** mismo esquema cromático con relieve suave (hillshade) y curvas de nivel, pensado para senderismo; sigue siendo visual, no analítico.

**Cuándo regenerar datos y cuándo no.**

- **Solo reestilizar** (cambiar colores, grosores, etiquetas, activar o desactivar capas ya presentes en la tesela): **no** requiere regenerar teselas; basta con un StyleJSON nuevo.
- **Regenerar** (cambiar la región cubierta, ampliar el rango de zoom, añadir atributos al esquema, incorporar DEM, actualizar el extracto OSM o cambiar de vector a raster): **sí** requiere volver a pasar por el pipeline de la sección 13 y, por tanto, revalidar integridad, tamaño y compatibilidad (§7, §14).

Distinguir ambos casos evita confundir un cambio de diseño con un coste de generación de datos.

## 11. Arquitectura de datos y desacoplamiento del mapa

La arquitectura actual del proyecto, que este documento **no modifica**, puede resumirse así:

`geolocator → tracking → drift/outbox → Supabase`

- **geolocator:** obtiene la posición del dispositivo.
- **tracking:** construye el recorrido o sesión a partir de las posiciones.
- **drift/outbox:** persiste localmente en la réplica de trabajo y encola los cambios pendientes.
- **Supabase:** recibe los cambios por la cola y actúa como única fuente de verdad.

**El mapa queda desacoplado.** Si algún día existiera, sería un **consumidor de solo lectura** del track ya guardado y una superficie de visualización alimentada por teselas; no participaría en la captura, no escribiría en drift, no alimentaría el outbox y no sería fuente de verdad. Consecuencias de este desacoplamiento:

- El mapa puede añadirse, cambiarse o retirarse sin tocar el pipeline de sincronización ni el esquema de Supabase.
- Un fallo del proveedor de teselas o la falta de red **no** debe impedir registrar un entrenamiento: el registro depende de GPS + drift, no del mapa (§8).
- No se necesita ninguna tabla nueva, ni `user_id` nuevo en Postgres, ni `local_user_id` nuevo en drift para *pintar* un mapa; cualquier persistencia de paquetes o preferencias sería una decisión posterior y separada.

Esta separación es la razón principal por la que la investigación puede hacerse sin tocar código ni specs.

## 12. GPS en background, batería, interrupciones, privacidad y RLS

Si en el futuro se registraran recorridos outdoor, el GPS tendría que seguir activo con la app en segundo plano. Puntos a estudiar, sin implantar nada:

- **Android:** el acceso a ubicación en background tiene requisitos de permisos propios y, para sesiones continuas, un servicio en primer plano con notificación visible. La documentación oficial de permisos de ubicación de Android es la referencia (§20).
- **iOS:** Core Location contempla modos de ejecución en background y autorización de tipo «Always» para actualizaciones continuas; la documentación oficial de Apple sobre actualizaciones de ubicación en background es la referencia (§20). El sistema puede suspender o reanudar la app.
- **Batería:** el muestreo continuo de GPS es intensivo; obligaría a estudiar cadencia, precisión y estrategias de suspensión, así como su impacto real en dispositivos.
- **Interrupciones:** el sistema operativo puede matar el proceso, revocar permisos, activar ahorro de energía o perder señal; el diseño debería tolerar huecos en el track sin corromper la sesión.
- **Privacidad:** la ubicación es un dato especialmente sensible. Habría que definir qué se recoge, con qué finalidad, durante cuánto tiempo y cómo se informa a la persona, antes de guardar nada.
- **Retención y borrado:** debe existir una política explícita de conservación y una forma de borrar los datos de ubicación del usuario, tanto locales como sincronizados, coherente con el borrado de paquetes offline (§7).
- **RLS:** cualquier dato de ubicación que llegara a Supabase tendría que cumplir la regla del proyecto: RLS por `user_id`, de modo que cada persona solo vea lo suyo, y en drift el equivalente con `local_user_id`.

Ninguno de estos puntos está resuelto; son condicionantes de viabilidad. Esta sección no concluye sobre permisos concretos ni sobre la legalidad del tratamiento de datos.

## 13. Pipeline de generación de teselas (candidatos)

Si se optara por producir paquetes propios (por ejemplo, para un offline permitido, §6), el flujo lógico sería:

**extracto OSM → transformación → teselas → PMTiles/MBTiles → validación**

Herramientas **candidatas** a evaluar, cada una en su papel (ninguna instalada ni aprobada):

| Herramienta | Papel en el pipeline | Repositorio oficial (§20) |
| --- | --- | --- |
| Osmium | Recortar o filtrar un extracto OSM (PBF) a la región deseada | osmcode/osmium-tool |
| GDAL | Procesar datos raster, en particular DEM para relieve | gdal.org |
| OpenMapTiles | Definir el esquema de capas y atributos de las teselas vectoriales | openmaptiles/openmaptiles |
| Planetiler | Generar teselas vectoriales a partir de OSM de forma eficiente | onthegomap/planetiler |
| tilemaker | Generar teselas vectoriales o MBTiles desde OSM con reglas configurables | systemed/tilemaker |
| PMTiles / MBTiles | Empaquetar la salida en archivo único o en SQLite | documentación de Protomaps / especificación MBTiles |

**Validación** (paso final, imprescindible antes de dar un paquete por bueno): comprobar que el mapa se renderiza, que la región y el rango de zoom son los esperados, que la atribución está presente, que el estilo encuentra sus glyphs, sprites y DEM, que el archivo está íntegro (§7) y que el tamaño es aceptable (§14). Todo el pipeline es una hipótesis de trabajo: no hay extractos, no hay reglas de transformación y no hay artefactos generados.

## 14. Variables que determinan el tamaño (sin cifras inventadas)

**En esta sección no se afirma ninguna cifra**: ni tamaños, ni costes, ni umbrales, ni ratios. Cualquier magnitud deberá **medirse** en una fase de viabilidad con datos reales. Lo que sí se puede enumerar son las variables de las que depende el resultado:

- **Extensión de la región:** un área mayor implica más teselas, con crecimiento fuertemente no lineal al subir de zoom.
- **Rango de zoom:** el zoom máximo suele dominar el volumen; cada nivel adicional multiplica el número de teselas.
- **Vector frente a raster:** vector permite reestilizar y suele ser más compacto para el mismo detalle; raster fija el aspecto y puede pesar más a zoom alto.
- **Esquema y densidad de atributos:** cuántas capas y cuántos atributos por entidad se conservan en cada tesela.
- **Compresión:** el algoritmo y nivel de compresión de las teselas afectan al tamaño en disco y al coste de CPU al leer.
- **Inclusión de DEM / relieve:** añadir hillshade o curvas de nivel incorpora datos raster adicionales.
- **Recursos auxiliares:** glyphs, sprites y estilos también ocupan espacio y cuentan en el paquete completo.
- **Formato de contenedor:** PMTiles frente a MBTiles tiene implicaciones de acceso por rangos, actualización y compatibilidad (§7).
- **Almacenamiento disponible en el dispositivo:** condiciona cuántas regiones pueden coexistir y cuándo hay que borrar (§7, §12).

La conclusión de esta sección es metodológica: el tamaño es una función de estas variables, no un dato que pueda suponerse aquí.

## 15. GPX futuro y elementos fuera del MVP

- **GPX:** la importación o exportación de recorridos en formato GPX es una idea **futura** para interoperar con otras apps y dispositivos. La referencia oficial del formato es topografix.com/gpx.asp (§20). Un archivo GPX local encajaría en la columna «sin red» de la tabla de la sección 8, pero hoy no existe en el proyecto.
- **Fuera del MVP**, de forma explícita, en esta investigación:
  - **Routing** (cálculo de rutas).
  - **Navegación** o indicaciones giro a giro.
  - **Perfil de elevación** y **análisis de desnivel** como función analítica (el DEM de §8 es solo sombreado visual).
  - Motores de instrucciones, búsqueda de puntos de interés y cualquier servicio online de terceros para estas funciones.

Mencionarlos sirve para **delimitar el alcance**, no para planificarlos. Nada de esto está aprobado ni tiene fecha.

## 16. Comparativa de motores y alternativas (todo a revalidar)

Condiciones recogidas **según lo publicado el 2026-11-28; todo debe revalidarse** antes de cualquier decisión, pues precios, planes y licencias cambian.

| Opción | Licencia / modelo | Datos y hosting | Límites y coste (según lo publicado) | Notas |
| --- | --- | --- | --- | --- |
| **MapLibre + flutter-maplibre** | Open-source; StyleJSON | **No incluye datos ni hosting**: hay que aportar teselas | Sin coste de motor ni clave obligatoria; el coste viene del proveedor de teselas | Opción exploratoria del usuario; sin SLA propio |
| **Mapbox (demo / capa gratuita)** | Plan de demostración | Incluye datos y hosting de Mapbox | **100 MAU** sin tarjeta; **bloqueo al llegar al límite** | «MAU» = usuarios activos mensuales; el bloqueo actúa como tope duro |
| **Mapbox (estándar)** | Plan de pago | Incluye datos y hosting | **25.000 MAU** con pago; **exceso facturable** y **sin hard cap** | Sin tope duro: el sobreconsumo se factura, con riesgo de coste no acotado |
| **flutter_map** | **BSD** | **Sin datos ni hosting incluidos**: aporta el widget, no el mapa | Sin coste de librería; el coste es de las teselas que se elijan | Alternativa de widget; documentación en docs.fleaflet.dev |
| **flutter_map + FMTC** (cache/offline) | **GPL-3.0 o licencia comercial** (proprietary licensing) | Sistema de cacheo de teselas, no fuente de datos | La elección de licencia condiciona el uso en producto cerrado | La vía comercial se consulta en fmtc.jaffaketchup.dev/proprietary-licensing |

Lectura: la comparativa separa **coste de motor**, **coste de datos/hosting** y **condiciones de licencia**. Que una librería sea BSD o gratuita no implica que el mapa completo lo sea, porque los datos y su distribución son otra capa (§4, §5). Ninguna fila constituye una recomendación.

## 17. Fases de estudio (no es un roadmap)

Las fases siguientes son solo una forma de **ordenar las preguntas**, no un roadmap aprobado, no un calendario y no un compromiso de entrega. Se enumeran para clarificar qué tipo de trabajo correspondería a cada nivel de certeza.

1. **Viabilidad / spike de medición.** Revalidar fuentes, revisar licencias con criterio experto, medir tamaños reales con un extracto pequeño, confirmar políticas de descarga y estimar costes. Sin código de producto, sin dependencias.
2. **MVP hipotético.** Si la viabilidad lo aconsejara: mapa de solo lectura, online, un único estilo, sin paquetes offline, estrictamente desacoplado del pipeline de datos (§11).
3. **Outdoor.** Si hiciera falta: paquetes offline descargables, superposición del track y gestión de actualización, integridad y borrado (§7).
4. **Avanzado.** Solo como horizonte lejano: GPX, relieve más rico y, fuera del MVP, routing, navegación y análisis de elevación (§15).

Cada fase depende de que la anterior haya resuelto sus incógnitas; ninguna está iniciada.

## 18. Riesgos

- **Licencias y atribución:** incumplir ODbL, las licencias de estilos, fuentes o DEM, o las condiciones del proveedor (§9). Riesgo no resuelto y sin conclusión legal en este documento.
- **Cambio de políticas:** OpenFreeMap y tile.openstreetmap.org pueden modificar condiciones; la **ausencia de SLA** agrava la dependencia (§6).
- **Coste no acotado:** planes con exceso facturable y sin hard cap, egress, generación y mantenimiento (§5, §16).
- **Offline incompleto:** un paquete de teselas sin glyphs, sprites, DEM o estilo no produce un mapa utilizable; actualización e integridad sin validar (§7, §8).
- **Tamaño y UX:** paquetes grandes, consumo de almacenamiento y descargas fragmentadas condicionadas a «iniciadas por el usuario» (§6, §14).
- **GPS en background:** batería, suspensión del proceso, revocación de permisos y huecos en el track (§12).
- **Privacidad y retención:** dato de ubicación sensible; políticas de conservación y borrado por definir; una RLS mal configurada expondría datos entre usuarios (§12).
- **Madurez del stack Flutter:** compatibilidad entre el paquete, el motor y el esquema de teselas sin validar (§3, §7).
- **Deriva de alcance:** que una investigación exploratoria se confunda con una decisión aprobada o con permiso para instalar dependencias. Este riesgo se mitiga explícitamente en el encabezado y en la sección 1.

## 19. Preguntas para el futuro (sin identificadores)

- ¿Se quiere realmente algún mapa en el producto, o esta investigación sirve solo para descartar la idea?
- ¿Qué actividades se priorizarían y qué regiones geográficas cubriría un primer paquete?
- ¿Qué rango de zoom sería aceptable y cómo se mediría su impacto en tamaño?
- ¿Paquete incluido en la app o descargado a almacenamiento privado, y quién inicia cada descarga?
- ¿Quién genera, aloja y actualiza las teselas, y con qué presupuesto para egress y mantenimiento?
- ¿Qué combinación de estilo, fuentes, iconos y DEM es compatible con las licencias, previa revisión experta?
- ¿Se exigiría funcionamiento plenamente offline o basta con mapa online y track local?
- ¿Qué política de permisos, información al usuario, retención y borrado se aplicaría a la ubicación?
- ¿Cómo se garantizaría el RLS por usuario si los datos de recorrido llegaran a Supabase?
- ¿Qué plataformas y versiones mínimas de Android e iOS se soportarían para GPS en background?
- ¿Tiene sentido GPX en algún momento, y routing y navegación quedarían definitivamente fuera?
- ¿Qué criterio objetivo marcaría que la fase de viabilidad está completa antes de escribir una sola línea de código?

## 20. Fuentes oficiales consultadas (2026-11-28) y revalidación

Todas las fuentes siguientes se consultaron el **2026-11-28**. Las condiciones de servicio, precios, planes y licencias cambian con el tiempo: **cada enlace debe revalidarse antes de cualquier decisión**, y este documento queda obsoleto en cuanto cualquiera de ellos varíe.

| Fuente | Enlace | Uso en este documento | Revalidación |
| --- | --- | --- | --- |
| MapLibre Style Spec | https://maplibre.org/maplibre-style-spec/ | StyleJSON, sources, layers, glyphs, sprite (§3, §8, §10) | Pendiente antes de decidir |
| pub.dev — paquete `maplibre` | https://pub.dev/packages/maplibre | Existencia del paquete Flutter (§3, §16) | Versiones y mantenimiento |
| flutter-maplibre (repositorio oficial) | https://github.com/maplibre/flutter-maplibre | Motor en Flutter (§3, §4, §16) | Compatibilidad de versiones |
| OpenFreeMap | https://openfreemap.org/ | Condiciones de servicio, offline, User-Agent, sin SLA (§6) | Política de uso y límites de descarga |
| OSMF Tile Usage Policy | https://operations.osmfoundation.org/policies/tiles/ | Prohibición de bulk, prefetch y offline; atribución, UA, caché (§6) | Política de tiles |
| OpenStreetMap Copyright | https://www.openstreetmap.org/copyright | Atribución y ODbL (§9) | Texto de atribución vigente |
| Protomaps — PMTiles | https://docs.protomaps.com/pmtiles/ | Formato PMTiles, acceso por rangos (§4, §7, §13) | Especificación del formato |
| MBTiles spec (mapbox) | https://github.com/mapbox/mbtiles-spec | Formato MBTiles / SQLite (§4, §7, §13) | Especificación del formato |
| Maputnik | https://maputnik.github.io/ | Editor visual de estilos (§10) | Herramienta de diseño |
| Mapbox Pricing | https://www.mapbox.com/pricing/ | Planes demo y estándar, MAU, exceso facturable (§16) | Precios y umbrales |
| Mapbox Signup / cuentas | https://docs.mapbox.com/accounts/guides/signup/ | Alta, tarjeta y condiciones de cuenta (§16) | Condiciones de registro |
| flutter_map docs | https://docs.fleaflet.dev/ | Widget y licencia BSD (§16) | Documentación vigente |
| FMTC docs | https://fmtc.jaffaketchup.dev/ | Cache y offline para flutter_map (§16) | Comportamiento de cacheo |
| FMTC proprietary licensing | https://fmtc.jaffaketchup.dev/proprietary-licensing | GPL-3.0 frente a licencia comercial (§16) | Condiciones de licencia |
| Planetiler (repositorio oficial) | https://github.com/onthegomap/planetiler | Generación de teselas (§13) | Uso en pipeline |
| tilemaker (repositorio oficial) | https://github.com/systemed/tilemaker | Generación de teselas / MBTiles (§13) | Uso en pipeline |
| OpenMapTiles (repositorio oficial) | https://github.com/openmaptiles/openmaptiles | Esquema de teselas (§4, §13) | Esquema y licencia |
| Osmium (repositorio oficial) | https://github.com/osmcode/osmium-tool | Extracción y filtrado OSM (§13) | Uso en pipeline |
| GDAL (documentación oficial) | https://gdal.org/ | Procesamiento raster y DEM (§13) | Uso en pipeline |
| Android — permisos de ubicación | https://developer.android.com/develop/sensors-and-location/location/permissions | Permisos y background en Android (§12) | Requisitos por versión de Android |
| Apple — Core Location / background | https://developer.apple.com/documentation/corelocation/ | Modos background y autorización en iOS (§12) | Requisitos por versión de iOS |
| GPX — Topografix | https://www.topografix.com/gpx.asp | Especificación GPX, importación y exportación futuras (§15) | Formato y esquema |

**Nota final de revalidación.** Este documento es una instantánea fechada, no una fuente de verdad. Antes de convertir cualquiera de estas notas en una spec, en una decisión o en una dependencia, hay que volver a consultar cada enlace, confirmar licencias con criterio experto y medir tamaños y costes con datos reales.
