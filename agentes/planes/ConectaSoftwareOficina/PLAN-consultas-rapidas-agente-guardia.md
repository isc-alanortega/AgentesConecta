# PLAN MAESTRO — Chat Multimodal con Adjuntos de Imágenes y Consultas sin Reprogramar (Estilo Antigravity)

- **Proyecto:** `Conecta Software Oficina` (`D:\Proyectos\OficinaIA`)
- **Esquema SQL:** `OFIA` (Cero-DDL sobre `OFIA.Mensaje` + Almacenamiento Físico Seguro `_adjuntos/{folio}/` + Relay Cross-Office `[ATT1|...]`)
- **Agentes Involucrados:** `agente-oficinaia` + `agente-estratega-ia`
- **Modalidad:** `MODO_TURBO` (Plan + Programación Full-Stack + Compilación 0 Errores)
- **Fecha:** 2026-12-01

---

## 1. Objetivo Ejecutivo y Elevación Profesional (`agente-estratega-ia`)

Convertir todas las cajas de comunicación de Dirección en `OficinaIA` (**1. Consultar Duda sin Reprogramar**, **2. Reportar Error / Devolver a Programar**, **3. Iterar Versión de Plan Maestro** y **4. Nueva Solicitud / Orden Directa**) en una experiencia **Multimodal idéntica a chatear con Antigravity**:

1. **Captura Instantánea en 3 Vías (Cero Emojis, Estética Apple iOS 18 Glassmorphism)**:
   - **Pegado directo `Ctrl+V`** de recortes de pantalla (`Win+Shift+S`) dentro de cualquier caja de texto sin bloquear el pegado normal de texto/SQL.
   - **Arrastrar y soltar (`Drag & Drop`)** imágenes sobre el compositor con indicador luminoso traslúcido.
   - **Botón `Adjuntar Captura`** con selector de archivos (`PNG`, `JPEG`, `WEBP`, hasta 4 capturas por mensaje).
2. **Compresión Inteligente en Cliente (`ofiaAttachments.js`)**:
   - Escala proporcionalmente en `<canvas>` a máx `1500px` (`WebP/JPEG` calidad `0.84`, `~50–160 KB`), conservando nitidez total para leer errores de consola, grids, código o capturas de BD sin inflar payloads HTTP.
3. **Visión Multimodal Real en `agy.exe` (Oficina Alan) y `cursor-agent` (Oficina Magdaleno)**:
   - En **Oficina 1 (Alan)**: Se inyecta `--add-dir "{carpetaAdjuntos}"` y la instrucción obligatoria de usar `read_file` sobre cada imagen adjunta para analizar píxel por píxel el error, tabla o pantalla enviada por Dirección.
   - En **Oficina 2 (Magdaleno)**: Se espejea efímeramente en `{worktree}\.ofia-adjuntos\{folio}\` (excluido en `.git/info/exclude` sin ensuciar `git status`) para garantizar acceso visual dentro del workspace de `cursor-agent`.
4. **Visor Lightbox Ejecutivo**:
   - Miniaturas interactivas en cada burbuja del hilo de consultas, notas de incidencia y tarjetas de solicitud, con visor Lightbox a pantalla completa (`ESC` o clic exterior para cerrar).

---

## 2. Seguridad, Transporte y Sincronización Dual-Office Cero-DDL

1. **Validación Criptográfica de Magic Bytes (`OfiaAdjuntoService.cs`)**:
   - Verifica firmas binarias reales (`PNG: 89 50 4E 47`, `JPEG: FF D8 FF`, `WEBP: RIFF....WEBP`). Rechaza `SVG`, `HTML` o binarios renombrados.
   - Endpoint `GET /api/Propuesta/ArchivoAdjunto/{folio}/{archivo}` protegido por Regex estricta anti-Path Traversal + cabeceras `X-Content-Type-Options: nosniff` y `Content-Security-Policy: default-src 'none'; img-src 'self'`.
2. **Marcador Ligero + Relay Cross-Office sin DDL**:
   - Etiqueta `[OFIA_ADJ:att_20261201_xxxxxx.webp,...]` embebida al final del texto persistido y parseada limpiamente al hidratar `OfiaConsultaPropuesta` y `OfiaPropuesta`.
   - Respaldo asíncrono `[ATT1|{archivo}|{parte}/{total}]` en `OFIA.Mensaje` (`bLeido = 1`, excluido de `HuellaAsync` que filtra solo `[QA1|%`) para materializar bajo demanda las capturas cuando viajan entre la PC de Alan y la de Magdaleno.

---

## 3. Capas y Archivos Impactados

1. **`OficinaIA.Share`**:
   - `OfiaModels.cs`: `OfiaAdjuntoInput`, `ArchivosAdjuntos` en `OfiaConsultaPropuesta`, `OfiaPropuesta` y `OfiaPropuestaPlanVersion`.
   - `OfiaDtos.cs`: `List<OfiaAdjuntoInput> Adjuntos` en `DtoPreguntarAgentePropuesta`, `DtoResolverPruebasPatron`, `DtoSolicitarIteracionPlan` y `DtoOrdenDirectaPatron`.
2. **`OficinaIA.API` / `cursor/api` / Runners**:
   - Nuevo `cursor/api/OfiaAdjuntoService.cs` (validación Magic Bytes, guardado en `_adjuntos/{folio}`, espejo `.git/info/exclude`, relay `[ATT1|...]` y bloque de prompt multimodal).
   - `OfiaConsultaAgenteService.cs`, `OfiaPlanMaestro.cs`, `OfiaPlanVersionStore.cs`, `OfiaCampusStore.cs`, `CursorOficinaDomain.cs`, `OfiaEjecucionQaHostedService.cs`, `PropuestaController.cs` (`[HttpGet("ArchivoAdjunto/{folio}/{archivo}")]`), `OficinaController.cs` (`[RequestSizeLimit]`).
   - `ejecutar_orden_agy.py` y `ejecutar_orden_cursor.py`: soporte `--adjuntos-dir` e instrucción visual multimodal cuando hay capturas en el folio.
3. **`OficinaIA.PWA`**:
   - Nuevo `wwwroot/js/ofiaAttachments.js` (pegado `Ctrl+V`, `dragover`/`drop`, compresión Canvas `1500px`).
   - `Index.razor`, `AprobacionPatron.razor`, `wwwroot/css/app.css` y `wwwroot/index.html` (`?v=ios8`): compositores multimodales en las 4 cajas + miniaturas + Lightbox iOS 18.

---

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a un plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo.
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-conectanegocios`, `agente-conectalanding` y `agente-qa-e2e` trabajen coordinados simultáneamente).
