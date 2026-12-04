I have reviewed the SQL audit context and the core backend publishing pipeline in `SantiagoConectaIA.API` (`Program.cs`, `PublicacionesController.cs`, `NoticiaAutomaticaService.cs`, `EmprendimientoAutomaticoService.cs`, `PublicacionAutomaticaService.cs`, `RegistroPublicacionesService.cs`, `FacebookPublishService.cs`, `GeminiPublicacionService.cs`, and `PublicacionDiariaBackgroundService.cs`). Waiting for the read-only codebase research subagents to finish mapping the PWA template components, Share DTOs, and SQL scripts before reading the remaining files and synthesizing the Plan Maestro.
I have received the PWA and templates research report and read the exact template components (`CardNoticiaPostPreview.razor`, `CardEmprendimientoPostPreview.razor`, `CardEventoPostPreview.razor`), `post-capture.js`, `MainPublicaciones.cs`, and the publishing tabs (`TabNoticiasFacebook`, `TabEmprendimientosFacebook`, `TabEventosFacebook`, `PostProductoEmprendimiento`). Waiting for the backend/SQL research subagent to finish before reading the remaining repository/SQL definitions and drafting the complete Plan Maestro.
# PLAN MAESTRO — Revisión de publicaciones (v1)

- **Folio:** `OFIA-20261203-0026`
- **Versión del Plan:** `v1` (Activa)
- **Proyecto:** `SANTIAGOIA` (`SantiagoConectaIA`)
- **Repositorio analizado:** `D:\Proyectos\SANTIAGOIA`
- **Esquema SQL (auditoría 100% Read-Only):** `[SCIA]`
- **Arquitectura:** Metodología Engrama (`EngramaCoreStandar`) + `PlantillaPWA` (.NET 9 API + Share + Blazor WASM PWA + BackgroundServices)
- **Autores:** Arquitecto Principal Engrama (`agente-santiagoia`) + `agente-estratega-ia`
- **Modalidad:** `PLAN_MAESTRO`
- **Fecha:** 2026-12-03

---

## Requerimiento Original del Patrón

> *"Ahorita se están publicando en facebook una noticia, una publicación de un emprendimiento diario en facebook e instagram a través de make. Pero por ejemplo si yo publico una noticia desde el lado del pwa quiero que el sistema reconozca que esa noticia ya la publiqué para que no se vuelva a publicar en automático, además que las imagenes que se generan con la publicación automática salen básicas y no se generan las plantillas que genero desde el pwa, quiero que resuelvas esta parte."*

---

## 1. Diagnóstico Arquitectónico Actual y Problemas Detectados

Tras auditar en modo solo lectura el esquema `[SCIA]` en SQL Server (43 tablas, 99 Stored Procedures) e inspeccionar las capas reales en `SantiagoConectaIA.Share`, `SantiagoConectaIA.API` y `SantiagoConectaIA.PWA`, se identificaron **6 problemas raíz** que explican exactamente los síntomas reportados y previenen fallos ocultos en producción:

### 1.1. Brecha de Deduplicación: La publicación manual desde PWA NO registra en `SCIA.PublicacionesRegistro`
- En [PublicacionesController.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/Controllers/PublicacionesController.cs#L239-L247), el endpoint `POST api/Publicaciones/PostPublicarFacebook` únicamente invoca `_facebookPublishService.PublicarAsync(postModel)` y **nunca escribe en `[SCIA].[PublicacionesRegistro]`**.
- El contrato [PostPublicarFacebook.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.Share/PostModels/PublicacionesModule/PostPublicarFacebook.cs#L5-L12) solo transporta `Message` e `ImageUrl`; no incluye el tipo de entidad (`NOTICIA`, `EMPRENDIMIENTO`, `EVENTO`, `PRODUCTO`, `MEME`), ni `iIdReferencia`, ni `vchTitulo`.
- En consecuencia, los botones manuales **"Publicar en Facebook"** de [TabNoticiasFacebook.razor.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/TabNoticiasFacebook.razor.cs#L316-L337), [TabEmprendimientosFacebook.razor.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/TabEmprendimientosFacebook.razor.cs#L407-L428), [TabEventosFacebook.razor.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/TabEventosFacebook.razor.cs#L213-L229) y [PostProductoEmprendimiento.razor.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/PostProductoEmprendimiento.razor.cs#L128-L148) **son completamente invisibles** para el motor automático.
- **Resultado:** Cuando [DailyFacebookPublicacionBackgroundService.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/BackgroundServices/DailyFacebookPublicacionBackgroundService.cs#L6-L33) ejecuta [NoticiaAutomaticaService.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/Services/NoticiaAutomaticaService.cs#L194-L246), `_registro.IdsPublicadosAsync("NOTICIA")` no contiene la noticia publicada manualmente y la **vuelve a publicar en automático** (y además tampoco ve la publicación manual en `ResumenHoyAsync`).
- Únicamente el botón auxiliar **"Publicar siguiente"** (`PostPublicarNoticiaGenerada` / `PostPublicarEmprendimientoGenerado`) registra en `SCIA.PublicacionesRegistro`, pero rechaza cualquier noticia o emprendimiento que no sea el siguiente estricto de la cola.

### 1.2. Brecha de Imágenes: Las plantillas 1080×1360 solo existen en el navegador (PWA) con `html2canvas`
- En la PWA, las plantillas con identidad de **Santiago Conecta** viven en componentes Blazor off-screen ([CardNoticiaPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardNoticiaPostPreview.razor), [CardEmprendimientoPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardEmprendimientoPostPreview.razor) y [CardEventoPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardEventoPostPreview.razor)), capturados desde el navegador mediante [post-capture.js](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/wwwroot/js/post-capture.js) (`html2canvas`), usando proxies Base64 (`PostProxyImageBase64` / `PostProxyBatchImagesBase64`) para sortear CORS y luego subiendo el PNG vía `PostGuardarImagenBase64`.
- En cambio, los servicios automáticos en servidor carecen de motor gráfico (`SantiagoConectaIA.API.csproj` no tiene SkiaSharp, ImageSharp ni renderizador server-side):
  - [NoticiaAutomaticaService.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/Services/NoticiaAutomaticaService.cs#L125-L129) envía a Make la URL cruda `noticia.vchImagenPortada`.
  - [EmprendimientoAutomaticoService.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/Services/EmprendimientoAutomaticoService.cs#L221-L225) envía a Make la URL cruda `empresa.vchLogoUrl`.
- **Resultado:** Toda publicación diaria automática sale sin cabecera institucional, sin badge de categoría/alerta, sin título editorial, sin bloque de resumen ni collage de productos del emprendimiento.

### 1.3. Bug Oculto en Rotación de Emprendimientos al Registrar Manuales
- En [PublicacionAutomaticaService.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/Services/PublicacionAutomaticaService.cs#L123-L130), el puntero de rotación se calcula así:
  ```csharp
  var ultima = await _registro.UltimaExitosaAsync(PublicacionesTipos.Emprendimiento, cancellationToken);
  if (ultima != null) estado.iIdSiguienteEmpresa = ultima.iIdReferencia + 1;
  ```
- **Riesgo crítico:** Si hoy la rotación va en el emprendimiento `#8` y el Patrón publica manualmente el `#50` desde la PWA (registrándolo en `PublicacionesRegistro`), al día siguiente el puntero saltaría al `#51` y se **brincaría los emprendimientos `#8` al `#49`** sin publicarlos.

### 1.4. Incompatibilidad Silenciosa de Relación de Aspecto y Formato con Instagram (vía Make)
- Las tarjetas actuales de la PWA miden **`1080 × 1360 px`** (`ratio = 0.7941`) y se guardan en **PNG** (~1.5–2.5 MB).
- La API oficial de Meta/Instagram (usada por Make) exige un `aspect_ratio` entre **`4:5` (`0.8000` = `1080 × 1350 px`)** y `1.91:1`, y prefiere/exige **JPEG sRGB** (< 8 MB). Los 10 px extra de alto (`1360` vs `1350`) provocan recortes del footer `#SantiagoConecta` o rechazos intermitentes de Make en Instagram.

### 1.5. Desfase entre `SCIA.spGetNoticias` (BD real) y `spGetNoticias.cs` (API)
- La entidad [spGetNoticias.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/EngramaLevels/Infrastructure/Entity/NoticiasModule/spGetNoticias.cs#L25-L27) ya define `iIdCategoria`, `vchCategoriaNombre` y `vchCategoriaColorHex`.
- Sin embargo, el SP real desplegado en SQL Server (`SCIA.spGetNoticias`) **no proyecta esas columnas ni hace `LEFT JOIN SCIA.CategoriaNoticia`**. Como resultado, `iIdCategoria` llega `null` y [CardNoticiaPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardNoticiaPostPreview.razor#L120-L133) cae siempre al texto genérico `"Noticias de Santiago"` (con un `switch` hardcodeado del 1 al 6).

### 1.6. Visibilidad Nula en PWA del Historial y Estado Publicado + Interruptor en Disco Local
- Aunque el API expone `POST api/Publicaciones/PostGetPublicacionesRegistro`, **la PWA no lo consume**: en las listas de Noticias y Emprendimientos el usuario no ve cuáles ya fueron publicadas (ni fecha ni si fueron automáticas o manuales), ni existe una pestaña de **Historial / Revisión de Publicaciones**.
- El flag `bActivo` de las publicaciones automáticas sigue guardado en archivos JSON locales (`App_Data/publicacion-automatica*.json` en [PublicacionAutomaticaService.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/Services/PublicacionAutomaticaService.cs#L13-L14)), frágiles ante despliegues/reinicios en Azure App Service, mientras todo lo demás ya reside en `SCIA.Parametros` y `SCIA.PublicacionesRegistro`.

---

## 2. Arquitectura Objetivo y Mejoras Pro (Estratega IA)

```mermaid
flowchart LR
    subgraph PWA["Blazor WASM PWA (PublicacionesArea)"]
        UI_N["TabNoticiasFacebook\n(Badge Ya Publicada + Preview)"]
        UI_E["TabEmprendimientosFacebook\n(Badge + Rotación + Preview)"]
        UI_H["TabHistorialPublicaciones\n(Auditoría + Reintentos)"]
    end

    subgraph API["SantiagoConectaIA.API (.NET 9)"]
        CTRL["PublicacionesController\n(PostPublicarFacebook,\nPostGenerarPlantilla*,\nPostGetPublicacionesRegistro)"]
        WORKER["BackgroundServices\n(Noticias 12:30 / Emprendimientos 13:00)"]
        AUTO["NoticiaAutomaticaService &\nEmprendimientoAutomaticoService"]
        RENDER["IPlantillaImagenService\n(Motor Nativo SkiaSharp 1080x1350 JPEG/PNG\nFuentes Outfit + Logo Embebidos)"]
        REG["IRegistroPublicacionesService\n(Deduplicación + Rotación Segura)"]
        BLOB["IAzureBlobDomain\n(Contenedor: publicaciones)"]
        MAKE["IFacebookPublishService\n(Webhook Make -> FB + IG)"]
    end

    subgraph DB["SQL Server [SCIA]"]
        TBL_REG["SCIA.PublicacionesRegistro\n(UX_Noticia_Exitosa + bEsRepublicacion\n+ bAvanzaRotacion + vchPlantillaModo)"]
        TBL_PAR["SCIA.Parametros\n(bActivo, Horarios, Cooldown, Formato)"]
    end

    UI_N --> CTRL
    UI_E --> CTRL
    UI_H --> CTRL
    WORKER --> AUTO
    CTRL --> RENDER
    AUTO --> RENDER
    RENDER --> BLOB
    CTRL --> MAKE
    AUTO --> MAKE
    CTRL --> REG
    AUTO --> REG
    REG --> TBL_REG
    AUTO --> TBL_PAR
```

### Decisiones Arquitectónicas y Mejoras Pro (`agente-estratega-ia`)

1. **Motor Unificado de Plantillas Server-Side con `SkiaSharp` (Fuente Única de Verdad):**
   - **Por qué `SkiaSharp` y NO Playwright/Chromium ni Gemini Image:**
     - **0% alucinaciones** de texto/URLs/logos (vs. modelos generativos de imagen que deforman español y dominios).
     - **Compatible 100% con Azure App Service Windows y Linux** (`SkiaSharp` + `SkiaSharp.NativeAssets.Win32` + `SkiaSharp.NativeAssets.Linux.NoDependencies`), sin binarios Chromium de ~350 MB ni bloqueos GDI del sandbox de App Service Windows.
     - **Rendimiento:** ~80–250 ms por tarjeta `1080×1350`, costo $0 USD, con fuentes `Outfit` (`.ttf`) y `logo-scia.png` embebidos como `EmbeddedResource` dentro de `SantiagoConectaIA.API`.
   - **Paridad Pixel-Perfect entre PWA y Automático:** El mismo servicio `IPlantillaImagenService` genera las tarjetas **Noticia**, **Emprendimiento** (con hero degradado, olas Bézier reales, logo circular, badges de redes sociales, bloque Sobre Nosotros/Misión/Visión/Ubicación y grid 2×2 de hasta 4 productos con precios y fotos reales) y **Evento**.
   - **PWA mejorada:** `TabNoticiasFacebook`, `TabEmprendimientosFacebook` y `TabEventosFacebook` pasan a solicitar la plantilla renderizada directamente al API (`POST api/Publicaciones/PostGenerarPlantilla*`), eliminando el frágil ciclo `PostProxyBatchImagesBase64` → `Task.Delay(400)` → `html2canvas` → `PostGuardarImagenBase64` (reduciendo tráfico de red en ~80% y garantizando **exactamente la misma imagen** en manual y automático). Si el usuario edita la foto base con `EditorImagenIaDialog`, se envía `vchImagenBaseUrl` al generador server-side para recomponer la tarjeta con esa foto en < 300 ms.

2. **Estándar Meta/Instagram-Ready (`1080 × 1350 px`, Ratio `4:5` Exacto, JPEG sRGB q=92):**
   - Ajuste del lienzo de `1080×1360` a **`1080×1350`** (`aspect_ratio = 0.8000` exacto, límite superior oficial de Instagram Feed).
   - Exportación por defecto en **JPEG sRGB calidad 92** (configurable a PNG vía parámetro `publicaciones.plantilla.formato`), reduciendo peso de ~2 MB a ~260 KB y evitando rechazos de Instagram Graph API en Make.

3. **Deduplicación Blindada (UI + Dominio + SQL Server) con Permiso Consciente de Republicación Manual:**
   - Todo envío manual desde la PWA (`PostPublicarFacebook`) ahora incluye contexto de origen (`vchTipo`, `iIdReferencia`, `vchTitulo`, `vchPlantillaModo`, `bEsRepublicacion`).
   - Al responder éxito Make, el API **registra automáticamente** en `SCIA.PublicacionesRegistro` con `vchOrigen = 'MANUAL'`, `bExitoso = 1`.
   - **Blindaje SQL:** Nueva columna `bEsRepublicacion BIT NOT NULL DEFAULT(0)` con índice único filtrado `UX_PublicacionesRegistro_Noticia_Exitosa` sobre `(iIdReferencia) WHERE bExitoso = 1 AND vchTipo = 'NOTICIA' AND bEsRepublicacion = 0`.
     - El motor automático **siempre** inserta `bEsRepublicacion = 0` y excluye todos los `iIdNoticia` con publicación exitosa previa (`MANUAL`, `AUTOMATICA` o `MIGRACION`) → **imposible repetir una noticia en automático**.
     - En la PWA, las noticias ya publicadas muestran un chip visual verde **"Publicada (Manual/Auto · dd/MM)"**. Si el Patrón intenta publicar de nuevo la misma noticia, aparece un modal de confirmación explícito; solo si confirma, se envía `bEsRepublicacion = true` (quedando auditado en el historial sin romper el índice único).

4. **Rotación Inteligente de Emprendimientos (Sin Saltos ni Repeticiones Recientes):**
   - Nueva columna `bAvanzaRotacion BIT NOT NULL DEFAULT(1)` en `SCIA.PublicacionesRegistro`:
     - Publicación automática y botón "Publicar siguiente": `bAvanzaRotacion = 1` (avanza el puntero de ID).
     - Publicación manual libre de un emprendimiento específico (ej. `#50` por campaña): `bAvanzaRotacion = 0` (queda registrado como publicado, **NO** rompe ni salta la cola `#8..#49`).
   - Adicionalmente, `EmprendimientoAutomaticoService` aplica una **ventana anti-repetición de `N` días** (default **14 días**, parámetro `publicaciones.auto.emprendimientos.dias_cooldown`): si la rotación automática llega al `#50` y el Patrón ya lo publicó manualmente hace 3 días, lo salta automáticamente en esta vuelta para no repetirlo tan pronto.

5. **Política Configurable de Cuota Diaria (`ManualCuentaEnCuotaDiaria`):**
   - Cuando el Patrón publica manualmente una noticia hoy a las 10:00 AM, ¿debe el cron de las 12:30 PM saltarse hoy (comportamiento actual) o publicar otra noticia distinta?
   - Se parametriza en `SCIA.Parametros` (`publicaciones.auto.noticias` `Valor2` = `1` o `0`, o parámetro dedicado `publicaciones.auto.cuota_incluye_manual`, default **`1`** para evitar doble publicación el mismo día) y se refleja explícitamente en el banner de estado de la PWA: *"Hoy ya se publicó 1 noticia (Manual 10:15) — la automática se reanuda mañana a las 12:30"*.

6. **Migración de Interruptor `bActivo` de `App_Data/*.json` a `SCIA.Parametros` + Política de Degradación Segura de Plantillas:**
   - Persistir `bActivo` en `SCIA.Parametros` (`nvchValor2` o parámetros `publicaciones.auto.noticias.activo` / `publicaciones.auto.emprendimientos.activo`) elimina pérdida de estado en despliegues de Azure App Service (manteniendo fallback de lectura inicial del JSON si existiera).
   - En `IPlantillaImagenService`, si falla la descarga de una foto secundaria de producto, se dibuja el placeholder limpio del producto sin abortar toda la tarjeta; si falla el renderizado completo, se registra `vchResultado` detallado y se aplica política configurable (`publicaciones.plantilla.obligatoria`, default `1`: aborta y reintenta en 15 min en lugar de publicar una imagen "básica" sin plantilla, respetando el requerimiento del Patrón).

7. **Observabilidad Operativa (Pestaña "Historial" en PWA + Categorías Reales desde BD):**
   - Nueva 5.ª pestaña **"Historial y Auditoría"** en `PagePublicaciones.razor` conectada a `POST api/Publicaciones/PostGetPublicacionesRegistro` con filtros por tipo, origen (`AUTOMATICA`/`MANUAL`), estatus (`Exitosa`/`Fallida`), rango de fechas, KPIs del día y previsualización de la imagen + copy realmente enviados a Make.
   - Corrección de `SCIA.spGetNoticias` para incluir `n.iIdCategoria`, `c.vchNombre AS vchCategoriaNombre` y `c.vchColorHex AS vchCategoriaColorHex` (ya esperados por `spGetNoticias.cs`).

---

## 3. Reestructura y Diseño de Base de Datos

> **Regla de Solo Lectura (Ecosistema Engrama):** Los agentes **NUNCA** ejecutan escritura DDL/DML contra SQL Server. Durante la ejecución del plan, el script siguiente deberá guardarse en `D:\Proyectos\agentes\scripts-sql-pendientes\SANTIAGOIA\YYYYMMDD_HHMM_revision_publicaciones.sql` y en `D:\Proyectos\SANTIAGOIA\SantiagoConectaIA\database_scripts\07_Publicaciones_Revision_Plantillas.sql` para revisión y ejecución manual del Patrón.

### Resumen de Cambios en `[SCIA]`
1. **`SCIA.PublicacionesRegistro` (evolutivo, sin pérdida de datos):**
   - Agregar `vchPlantillaModo VARCHAR(30) NOT NULL DEFAULT('ORIGINAL')` (`PLANTILLA_SERVER`, `PLANTILLA_PWA`, `ORIGINAL`, `IA_EDITADA`).
   - Agregar `bEsRepublicacion BIT NOT NULL DEFAULT(0)` (permite historial de republicaciones manuales confirmadas sin romper unicidad de noticias automáticas).
   - Agregar `bAvanzaRotacion BIT NOT NULL DEFAULT(1)` (distingue publicación de rotación vs. publicación manual libre de emprendimiento).
   - Agregar `iIdUsuario INT NULL` (trazabilidad de qué administrador publicó manualmente desde la PWA; `NULL` en automático).
   - Ampliar `CK_PublicacionesRegistro_Tipo` a `('NOTICIA', 'EMPRENDIMIENTO', 'EVENTO', 'PRODUCTO', 'MEME')`.
   - Recrear `UX_PublicacionesRegistro_Noticia_Exitosa` con filtro `WHERE bExitoso = 1 AND vchTipo = 'NOTICIA' AND bEsRepublicacion = 0`.
   - Agregar índice `IX_PublicacionesRegistro_Tipo_Ref_Exitoso` para consultas rápidas de deduplicación y rotación.
2. **Stored Procedures actualizados (`CREATE OR ALTER`, 100% retrocompatibles):**
   - `SCIA.spSavePublicacionRegistro`: acepta los nuevos parámetros opcionales con defaults seguros (`@vchPlantillaModo`, `@bEsRepublicacion`, `@bAvanzaRotacion`, `@iIdUsuario`) y retorna `bResult`, `vchMessage`, `iIdPublicacionRegistro`.
   - `SCIA.spGetPublicacionesRegistro`: agrega filtro opcional `@vchOrigen VARCHAR(20) = NULL` y `@iIdReferencia INT = NULL` y proyecta las nuevas columnas.
   - `SCIA.spGetNoticias`: corrige la omisión de `n.iIdCategoria`, `c.vchNombre AS vchCategoriaNombre`, `c.vchColorHex AS vchCategoriaColorHex` (haciendo `LEFT JOIN SCIA.CategoriaNoticia c`).
3. **Vista `SCIA.vwPublicacionesResumenDiario`:** incluye conteo de publicaciones con plantilla vs. originales.
4. **Parámetros nuevos en `SCIA.Parametros` (idempotentes):**
   - `publicaciones.auto.noticias.activo` (`Valor1 = '1'`)
   - `publicaciones.auto.emprendimientos.activo` (`Valor1 = '1'`)
   - `publicaciones.auto.emprendimientos.cooldown` (`Valor1 = '14'` días anti-repetición tras publicación manual)
   - `publicaciones.auto.cuota_incluye_manual` (`Valor1 = '1'`)
   - `publicaciones.plantilla.config` (`Valor1 = 'JPEG'`, `Valor2 = '1'` donde `Valor2 = 1` indica plantilla obligatoria en automático)

### Script SQL Idempotente Completo (`07_Publicaciones_Revision_Plantillas.sql`)

```sql
-- ==========================================================================================
-- 07 - REVISION DE PUBLICACIONES: DEDUPLICACION MANUAL/AUTO + PLANTILLAS SERVER-SIDE
-- Folio: OFIA-20261203-0026 | Esquema: [SCIA]
-- Script 100% idempotente (seguro de ejecutar multiples veces).
-- Ejecutar ANTES de desplegar la nueva version de SantiagoConectaIA.API.
-- ==========================================================================================
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ------------------------------------------------------------------------------------------
-- 1. Evolucion de tabla [SCIA].[PublicacionesRegistro]
-- ------------------------------------------------------------------------------------------
IF COL_LENGTH(N'SCIA.PublicacionesRegistro', N'vchPlantillaModo') IS NULL
BEGIN
    ALTER TABLE [SCIA].[PublicacionesRegistro]
        ADD vchPlantillaModo VARCHAR(30) NOT NULL
            CONSTRAINT DF_PublicacionesRegistro_PlantillaModo DEFAULT ('ORIGINAL');
END
GO

IF COL_LENGTH(N'SCIA.PublicacionesRegistro', N'bEsRepublicacion') IS NULL
BEGIN
    ALTER TABLE [SCIA].[PublicacionesRegistro]
        ADD bEsRepublicacion BIT NOT NULL
            CONSTRAINT DF_PublicacionesRegistro_EsRepublicacion DEFAULT (0);
END
GO

IF COL_LENGTH(N'SCIA.PublicacionesRegistro', N'bAvanzaRotacion') IS NULL
BEGIN
    ALTER TABLE [SCIA].[PublicacionesRegistro]
        ADD bAvanzaRotacion BIT NOT NULL
            CONSTRAINT DF_PublicacionesRegistro_AvanzaRotacion DEFAULT (1);
END
GO

IF COL_LENGTH(N'SCIA.PublicacionesRegistro', N'iIdUsuario') IS NULL
BEGIN
    ALTER TABLE [SCIA].[PublicacionesRegistro]
        ADD iIdUsuario INT NULL;
END
GO

-- Ampliar CHECK de vchTipo para soportar trazabilidad completa desde PWA (EVENTO, PRODUCTO, MEME)
IF EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = N'CK_PublicacionesRegistro_Tipo'
      AND parent_object_id = OBJECT_ID(N'[SCIA].[PublicacionesRegistro]')
)
BEGIN
    ALTER TABLE [SCIA].[PublicacionesRegistro]
        DROP CONSTRAINT CK_PublicacionesRegistro_Tipo;
END
GO

ALTER TABLE [SCIA].[PublicacionesRegistro]
    ADD CONSTRAINT CK_PublicacionesRegistro_Tipo
        CHECK (vchTipo IN ('NOTICIA', 'EMPRENDIMIENTO', 'EVENTO', 'PRODUCTO', 'MEME'));
GO

-- Constraint de modo de plantilla
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = N'CK_PublicacionesRegistro_PlantillaModo'
      AND parent_object_id = OBJECT_ID(N'[SCIA].[PublicacionesRegistro]')
)
BEGIN
    ALTER TABLE [SCIA].[PublicacionesRegistro]
        ADD CONSTRAINT CK_PublicacionesRegistro_PlantillaModo
            CHECK (vchPlantillaModo IN ('PLANTILLA_SERVER', 'PLANTILLA_PWA', 'ORIGINAL', 'IA_EDITADA'));
END
GO

-- Actualizar indice unico filtrado de NOTICIA: impide duplicados automaticos o accidentales,
-- permitiendo unicamente republicacion manual explicita (bEsRepublicacion = 1).
IF EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'UX_PublicacionesRegistro_Noticia_Exitosa'
      AND object_id = OBJECT_ID(N'[SCIA].[PublicacionesRegistro]')
)
BEGIN
    DROP INDEX UX_PublicacionesRegistro_Noticia_Exitosa ON [SCIA].[PublicacionesRegistro];
END
GO

CREATE UNIQUE INDEX UX_PublicacionesRegistro_Noticia_Exitosa
    ON [SCIA].[PublicacionesRegistro] (iIdReferencia)
    WHERE bExitoso = 1 AND vchTipo = 'NOTICIA' AND bEsRepublicacion = 0;
GO

-- Indice de soporte para deduplicacion por referencia, cooldown y puntero de rotacion
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes
    WHERE name = N'IX_PublicacionesRegistro_Tipo_Ref_Exitoso'
      AND object_id = OBJECT_ID(N'[SCIA].[PublicacionesRegistro]')
)
BEGIN
    CREATE INDEX IX_PublicacionesRegistro_Tipo_Ref_Exitoso
        ON [SCIA].[PublicacionesRegistro] (vchTipo, bExitoso, iIdReferencia, dtPublicacion DESC)
        INCLUDE (vchOrigen, bAvanzaRotacion, bEsRepublicacion, vchPlantillaModo);
END
GO

-- ------------------------------------------------------------------------------------------
-- 2. SP: [SCIA].[spSavePublicacionRegistro] (retrocompatible + nuevos campos)
-- ------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [SCIA].[spSavePublicacionRegistro]
(
    @vchTipo          VARCHAR(20),
    @iIdReferencia    INT,
    @vchTitulo        NVARCHAR(300)  = NULL,
    @vchCanal         VARCHAR(30)    = 'FACEBOOK',
    @vchOrigen        VARCHAR(20)    = 'AUTOMATICA',
    @bExitoso         BIT,
    @vchResultado     NVARCHAR(500)  = NULL,
    @nvchMensaje      NVARCHAR(MAX)  = NULL,
    @vchImagenUrl     NVARCHAR(1000) = NULL,
    @dtPublicacion    DATETIME2(0)   = NULL,        -- UTC; NULL = ahora
    @vchPlantillaModo VARCHAR(30)    = 'ORIGINAL',  -- PLANTILLA_SERVER | PLANTILLA_PWA | ORIGINAL | IA_EDITADA
    @bEsRepublicacion BIT            = 0,           -- 1 solo si un admin confirma republicacion manual
    @bAvanzaRotacion  BIT            = 1,           -- 0 para publicaciones manuales libres fuera de cola
    @iIdUsuario       INT            = NULL         -- Usuario admin que publico manualmente
)
AS
/*
** Nombre:    [SCIA].[spSavePublicacionRegistro]
** Proposito: Registra una publicacion (manual o automatica, exitosa o fallida) en redes sociales
**            con trazabilidad de plantilla, deduplicacion y control de rotacion.
*/
BEGIN
    SET NOCOUNT ON;

    DECLARE @Id INT = 0;

    BEGIN TRY
        SET @vchTipo = UPPER(LTRIM(RTRIM(ISNULL(@vchTipo, ''))));
        SET @vchOrigen = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(@vchOrigen, ''), 'AUTOMATICA'))));
        SET @vchCanal = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(@vchCanal, ''), 'FACEBOOK'))));
        SET @vchPlantillaModo = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(@vchPlantillaModo, ''), 'ORIGINAL'))));
        SET @dtPublicacion = ISNULL(@dtPublicacion, CAST(SYSUTCDATETIME() AS DATETIME2(0)));
        SET @bEsRepublicacion = ISNULL(@bEsRepublicacion, 0);
        SET @bAvanzaRotacion = ISNULL(@bAvanzaRotacion, 1);

        IF @vchTipo NOT IN ('NOTICIA', 'EMPRENDIMIENTO', 'EVENTO', 'PRODUCTO', 'MEME')
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult,
                   CAST('El tipo de publicacion no es valido.' AS VARCHAR(500)) AS vchMessage,
                   0 AS iIdPublicacionRegistro;
            RETURN;
        END;

        IF @vchOrigen NOT IN ('AUTOMATICA', 'MANUAL', 'MIGRACION')
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult,
                   CAST('El origen debe ser AUTOMATICA, MANUAL o MIGRACION.' AS VARCHAR(500)) AS vchMessage,
                   0 AS iIdPublicacionRegistro;
            RETURN;
        END;

        IF @vchPlantillaModo NOT IN ('PLANTILLA_SERVER', 'PLANTILLA_PWA', 'ORIGINAL', 'IA_EDITADA')
        BEGIN
            SET @vchPlantillaModo = 'ORIGINAL';
        END;

        IF ISNULL(@iIdReferencia, 0) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult,
                   CAST('Falta el identificador de referencia del contenido publicado.' AS VARCHAR(500)) AS vchMessage,
                   0 AS iIdPublicacionRegistro;
            RETURN;
        END;

        -- Regla blindada: la publicacion AUTOMATICA jamas puede marcarse como republicacion
        IF @vchOrigen = 'AUTOMATICA'
        BEGIN
            SET @bEsRepublicacion = 0;
        END;

        INSERT INTO [SCIA].[PublicacionesRegistro]
            (vchTipo, iIdReferencia, vchTitulo, vchCanal, vchOrigen, bExitoso, vchResultado,
             nvchMensaje, vchImagenUrl, dtPublicacion, dtFechaLocal,
             vchPlantillaModo, bEsRepublicacion, bAvanzaRotacion, iIdUsuario)
        VALUES
            (@vchTipo, @iIdReferencia, ISNULL(@vchTitulo, N''), @vchCanal, @vchOrigen, @bExitoso, @vchResultado,
             @nvchMensaje, @vchImagenUrl, @dtPublicacion,
             CAST((@dtPublicacion AT TIME ZONE 'UTC') AT TIME ZONE 'Central Standard Time (Mexico)' AS DATE),
             @vchPlantillaModo, @bEsRepublicacion, @bAvanzaRotacion, @iIdUsuario);

        SET @Id = CAST(SCOPE_IDENTITY() AS INT);

        SELECT CAST(1 AS BIT) AS bResult,
               CAST('Ok' AS VARCHAR(500)) AS vchMessage,
               @Id AS iIdPublicacionRegistro;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            SELECT CAST(0 AS BIT) AS bResult,
                   CAST('Esta noticia ya cuenta con una publicacion exitosa registrada.' AS VARCHAR(500)) AS vchMessage,
                   0 AS iIdPublicacionRegistro;
        ELSE
            SELECT CAST(0 AS BIT) AS bResult,
                   CAST(LEFT(ERROR_MESSAGE(), 500) AS VARCHAR(500)) AS vchMessage,
                   0 AS iIdPublicacionRegistro;
    END CATCH
END;
GO

-- ------------------------------------------------------------------------------------------
-- 3. SP: [SCIA].[spGetPublicacionesRegistro] (filtros ampliados + nuevos campos)
-- ------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [SCIA].[spGetPublicacionesRegistro]
(
    @vchTipo       VARCHAR(20) = NULL,  -- NOTICIA | EMPRENDIMIENTO | EVENTO | PRODUCTO | MEME | NULL
    @bExitoso      BIT         = NULL,  -- NULL = exitosas y fallidas
    @dtDesde       DATE        = NULL,  -- dia local (Mexico), inclusive
    @dtHasta       DATE        = NULL,  -- dia local (Mexico), inclusive
    @iTop          INT         = 200,
    @vchOrigen     VARCHAR(20) = NULL,  -- AUTOMATICA | MANUAL | MIGRACION | NULL
    @iIdReferencia INT         = NULL   -- Filtro puntual por entidad
)
AS
/*
** Nombre:    [SCIA].[spGetPublicacionesRegistro]
** Proposito: Consulta el historial de publicaciones con filtros de tipo, origen, estado y fecha.
*/
BEGIN
    SET NOCOUNT ON;

    IF @iTop IS NULL OR @iTop < 1 SET @iTop = 200;
    IF @iTop > 5000 SET @iTop = 5000;
    SET @vchTipo   = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@vchTipo, '')))), '');
    SET @vchOrigen = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@vchOrigen, '')))), '');

    SELECT TOP (@iTop)
        CAST(1 AS BIT) AS bResult,
        CAST('' AS VARCHAR(500)) AS vchMessage,
        r.iIdPublicacionRegistro,
        r.vchTipo,
        r.iIdReferencia,
        r.vchTitulo,
        r.vchCanal,
        r.vchOrigen,
        r.bExitoso,
        r.vchResultado,
        r.nvchMensaje,
        r.vchImagenUrl,
        r.dtPublicacion,
        r.dtFechaLocal,
        r.vchPlantillaModo,
        r.bEsRepublicacion,
        r.bAvanzaRotacion,
        r.iIdUsuario
    FROM [SCIA].[PublicacionesRegistro] r WITH (NOLOCK)
    WHERE (@vchTipo IS NULL OR r.vchTipo = @vchTipo)
      AND (@bExitoso IS NULL OR r.bExitoso = @bExitoso)
      AND (@dtDesde IS NULL OR r.dtFechaLocal >= @dtDesde)
      AND (@dtHasta IS NULL OR r.dtFechaLocal <= @dtHasta)
      AND (@vchOrigen IS NULL OR r.vchOrigen = @vchOrigen)
      AND (@iIdReferencia IS NULL OR r.iIdReferencia = @iIdReferencia)
    ORDER BY r.dtPublicacion DESC, r.iIdPublicacionRegistro DESC;
END;
GO

-- ------------------------------------------------------------------------------------------
-- 4. SP: [SCIA].[spGetNoticias] (correccion: proyectar iIdCategoria y CategoriaNoticia)
-- ------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [SCIA].[spGetNoticias]
(
    @bActivo BIT = NULL
)
AS
/*
** Nombre:    [SCIA].[spGetNoticias]
** Proposito: Devuelve noticias activas/todas junto con su categoria real y galeria de imagenes.
**            Sincronizado con spGetNoticias.Result en SantiagoConectaIA.API.
*/
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        CAST('Ok' AS VARCHAR(500)) AS vchMessage,
        n.iIdNoticia,
        n.vchTitulo,
        n.vchTituloEn,
        n.nvchContenido,
        n.nvchContenidoEn,
        n.vchImagenPortada,
        n.dtFechaPublicacion,
        n.bActivo,
        n.iIdCategoria,
        c.vchNombre AS vchCategoriaNombre,
        c.vchColorHex AS vchCategoriaColorHex,
        ni.iIdNoticiaImagen,
        ni.vchUrlImagen
    FROM [SCIA].[Noticias] n WITH (NOLOCK)
    LEFT JOIN [SCIA].[CategoriaNoticia] c WITH (NOLOCK) ON n.iIdCategoria = c.iIdCategoria
    LEFT JOIN [SCIA].[Noticias_Imagenes] ni WITH (NOLOCK) ON n.iIdNoticia = ni.iIdNoticia
    WHERE (@bActivo IS NULL OR n.bActivo = @bActivo)
    ORDER BY n.dtFechaPublicacion DESC, n.iIdNoticia DESC;
END;
GO

-- ------------------------------------------------------------------------------------------
-- 5. Vista: [SCIA].[vwPublicacionesResumenDiario]
-- ------------------------------------------------------------------------------------------
CREATE OR ALTER VIEW [SCIA].[vwPublicacionesResumenDiario]
AS
SELECT
    dtFechaLocal,
    vchTipo,
    SUM(CASE WHEN bExitoso = 1 THEN 1 ELSE 0 END) AS iExitosas,
    SUM(CASE WHEN bExitoso = 0 THEN 1 ELSE 0 END) AS iFallidas,
    SUM(CASE WHEN bExitoso = 1 AND vchOrigen = 'AUTOMATICA' THEN 1 ELSE 0 END) AS iAutomaticas,
    SUM(CASE WHEN bExitoso = 1 AND vchOrigen = 'MANUAL' THEN 1 ELSE 0 END) AS iManuales,
    SUM(CASE WHEN bExitoso = 1 AND vchPlantillaModo IN ('PLANTILLA_SERVER', 'PLANTILLA_PWA') THEN 1 ELSE 0 END) AS iConPlantilla,
    MAX(CASE WHEN bExitoso = 1 THEN dtPublicacion END) AS dtUltimaExitosaUtc
FROM [SCIA].[PublicacionesRegistro]
GROUP BY dtFechaLocal, vchTipo;
GO

-- ------------------------------------------------------------------------------------------
-- 6. Parametros nuevos en [SCIA].[Parametros] (idempotentes)
-- ------------------------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM [SCIA].[Parametros] WHERE nvchAlias = N'publicaciones.auto.noticias.activo')
BEGIN
    INSERT INTO [SCIA].[Parametros]
        (iIdParametroPadre, nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, nvchDescripcionEN, iSecuencia, bTieneValores, nvchValor1, nvchValor2, bHabilitado)
    VALUES
        (NULL, N'publicaciones.auto.noticias.activo', N'Publicación automática noticias activa', N'Auto news publish active',
         N'1 = activa, 0 = inactiva. Sustituye a App_Data/publicacion-automatica.json.', N'1 = active, 0 = inactive.',
         100, 1, N'1', NULL, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM [SCIA].[Parametros] WHERE nvchAlias = N'publicaciones.auto.emprendimientos.activo')
BEGIN
    INSERT INTO [SCIA].[Parametros]
        (iIdParametroPadre, nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, nvchDescripcionEN, iSecuencia, bTieneValores, nvchValor1, nvchValor2, bHabilitado)
    VALUES
        (NULL, N'publicaciones.auto.emprendimientos.activo', N'Publicación automática emprendimientos activa', N'Auto businesses publish active',
         N'1 = activa, 0 = inactiva. Sustituye a App_Data/publicacion-automatica-emprendimientos.json.', N'1 = active, 0 = inactive.',
         101, 1, N'1', NULL, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM [SCIA].[Parametros] WHERE nvchAlias = N'publicaciones.auto.emprendimientos.cooldown')
BEGIN
    INSERT INTO [SCIA].[Parametros]
        (iIdParametroPadre, nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, nvchDescripcionEN, iSecuencia, bTieneValores, nvchValor1, nvchValor2, bHabilitado)
    VALUES
        (NULL, N'publicaciones.auto.emprendimientos.cooldown', N'Días de espera tras publicación manual de emprendimiento', N'Business manual publish cooldown days',
         N'Número de días que la rotación automática omitirá un emprendimiento recién publicado manualmente.', N'Days to skip recently manually published business.',
         102, 1, N'14', NULL, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM [SCIA].[Parametros] WHERE nvchAlias = N'publicaciones.auto.cuota_incluye_manual')
BEGIN
    INSERT INTO [SCIA].[Parametros]
        (iIdParametroPadre, nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, nvchDescripcionEN, iSecuencia, bTieneValores, nvchValor1, nvchValor2, bHabilitado)
    VALUES
        (NULL, N'publicaciones.auto.cuota_incluye_manual', N'Publicación manual cuenta en la cuota diaria', N'Manual publish counts towards daily quota',
         N'Valor1=1: si hoy ya se publicó manualmente, la automática no publica otra hoy. Valor1=0: la automática publica otra distinta.', N'1 = manual counts for today.',
         103, 1, N'1', NULL, 1);
END
GO

IF NOT EXISTS (SELECT 1 FROM [SCIA].[Parametros] WHERE nvchAlias = N'publicaciones.plantilla.config')
BEGIN
    INSERT INTO [SCIA].[Parametros]
        (iIdParametroPadre, nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, nvchDescripcionEN, iSecuencia, bTieneValores, nvchValor1, nvchValor2, bHabilitado)
    VALUES
        (NULL, N'publicaciones.plantilla.config', N'Configuración de plantillas automáticas 1080x1350', N'Server-side template image config',
         N'Valor1 = formato (JPEG o PNG). Valor2 = 1 obliga plantilla en automático (0 permite fallback a imagen original).', N'Valor1 = JPEG|PNG, Valor2 = mandatory flag.',
         104, 1, N'JPEG', N'1', 1);
END
GO
```

> *(Opcional en `SCIA.spSaveParametro` si no existe actualización de parámetros desde API: si `ParametrosService` es solo lectura, añadir `[SCIA].[spSaveParametroValor]` restringido por whitelist de alias de publicación para persistir `bActivo` sin tocar otros parámetros sensibles como JWT o Gemini).*

---

## 4. Contratos en Capa `.Share` (`Objects` y `PostModels`)

Todos los contratos viven en `SantiagoConectaIA.Share` manteniendo **100% retrocompatibilidad** con clientes existentes:

### 4.1. `Objects/PublicacionesModule/PublicacionRegistro.cs` (actualizar)
Agregar propiedades alineadas 1:1 con SQL:
- `public string vchPlantillaModo { get; set; } = "ORIGINAL";` (`PLANTILLA_SERVER`, `PLANTILLA_PWA`, `ORIGINAL`, `IA_EDITADA`)
- `public bool bEsRepublicacion { get; set; }`
- `public bool bAvanzaRotacion { get; set; } = true;`
- `public int? iIdUsuario { get; set; }`

### 4.2. `PostModels/PublicacionesModule/PostPublicarFacebook.cs` (extender sin romper Make)
> **Importante:** `FacebookPublishService` serializará un DTO interno `MakeWebhookPayload { message, image_url }` hacia Make para **nunca alterar el JSON que espera el webhook de Make**. Mientras tanto, `PostPublicarFacebook` (contrato PWA → API) agrega metadatos opcionales de trazabilidad:

```csharp
namespace SantiagoConectaIA.Share.PostModels.PublicacionesModule
{
    /// <summary>Solicitud de publicación manual hacia Make (Facebook/Instagram) con trazabilidad en SCIA.PublicacionesRegistro.</summary>
    public class PostPublicarFacebook
    {
        [JsonPropertyName("message")]
        public string Message { get; set; } = string.Empty;

        [JsonPropertyName("image_url")]
        public string ImageUrl { get; set; } = string.Empty;

        /// <summary>Tipo de entidad origen: NOTICIA, EMPRENDIMIENTO, EVENTO, PRODUCTO o MEME.</summary>
        public string? vchTipo { get; set; }

        /// <summary>ID de la entidad en BD (iIdNoticia, iIdEmpresa, iIdEvento, iIdProducto, iIdMeme).</summary>
        public int? iIdReferencia { get; set; }

        /// <summary>Título o nombre comercial para mostrar en el historial.</summary>
        public string? vchTitulo { get; set; }

        /// <summary>Modo de imagen usada: PLANTILLA_SERVER, PLANTILLA_PWA, ORIGINAL o IA_EDITADA.</summary>
        public string vchPlantillaModo { get; set; } = "ORIGINAL";

        /// <summary>True solo cuando el administrador confirmó conscientemente republicar una noticia ya publicada.</summary>
        public bool bPermitirRepublicacion { get; set; }

        /// <summary>False en publicación manual libre de emprendimientos para no brincar la rotación diaria.</summary>
        public bool bAvanzaRotacion { get; set; } = false;
    }
}
```

### 4.3. `PostModels/PublicacionesModule/PostSavePublicacionRegistro.cs` y `PostGetPublicacionesRegistro.cs` (actualizar)
- En `PostSavePublicacionRegistro`: agregar `vchPlantillaModo`, `bEsRepublicacion`, `bAvanzaRotacion`, `iIdUsuario`.
- En `PostGetPublicacionesRegistro`: agregar `string? vchOrigen` e `int? iIdReferencia`.

### 4.4. Nuevos DTOs para Plantillas Server-Side y Estado de Publicación (`PostModels/PublicacionesModule/`)
- **`PostGenerarPlantillaNoticia.cs`**:
  - `int iIdNoticia`
  - `string? vchImagenOverrideUrl` *(si el usuario eligió otra foto o editó la portada con Gemini IA)*
  - `bool bForzarRegeneracion` *(evita re-renderizar si ya existe en caché/Blob)*
- **`PostGenerarPlantillaEmprendimiento.cs`**:
  - `int iIdEmpresa`
  - `int iIdPropietario`
  - `string? vchLogoOverrideUrl` *(si editó el logo con IA)*
  - `bool bForzarRegeneracion`
- **`PostGenerarPlantillaEvento.cs`**:
  - `int iIdEvento`
  - `string? vchImagenOverrideUrl`
  - `bool bForzarRegeneracion`
- **`ResultadoPlantillaImagen.cs`** (en `Objects/PublicacionesModule/`):
  - `string vchImagenUrl` *(URL pública en Azure Blob Storage)*
  - `string vchFormato` (`"JPEG"` o `"PNG"`)
  - `int iAncho` (`1080`)
  - `int iAlto` (`1350`)
  - `long lTamanoBytes`
  - `string vchPlantillaModo` (`"PLANTILLA_SERVER"`)
- **`EstadoPublicacionReferencia.cs`** (en `Objects/PublicacionesModule/`):
  - `int iIdReferencia`
  - `bool bPublicada`
  - `int iTotalPublicaciones`
  - `DateTime? dtUltimaPublicacionUtc`
  - `string? vchUltimoOrigen` (`AUTOMATICA` | `MANUAL`)
  - `string? vchUltimaImagenUrl`

### 4.5. Constantes Compartidas (`Utilities/PublicacionesConstantes.cs`)
Centralizar en `.Share` (para evitar strings mágicos entre API y PWA):
- Tipos: `NOTICIA`, `EMPRENDIMIENTO`, `EVENTO`, `PRODUCTO`, `MEME`
- Orígenes: `AUTOMATICA`, `MANUAL`, `MIGRACION`
- Modos de plantilla: `PLANTILLA_SERVER`, `PLANTILLA_PWA`, `ORIGINAL`, `IA_EDITADA`

---

## 5. Capa `.API` (Infrastructure, Domain, Servicios de Plantillas SkiaSharp y Controllers `Post...`)

Siguiendo estrictamente Clean Architecture Engrama (`PlantillaPWA`):
- **Infrastructure** inyecta exclusivamente `IDapperManagerHelper` (esquema `"SCIA"`).
- **Domain** usa `MapperHelper` e `IResponseHelper.Validacion`.
- **Controllers** delgados, siempre `[HttpPost("Post{Accion}")]`, devolviendo `Ok(result)` / `BadRequest(result)` y con XML docs completos.

### 5.1. Paquetes NuGet y Assets Embebidos en `SantiagoConectaIA.API.csproj`
Agregar:
- `SkiaSharp` (v3.x o última estable compatible con `.NET 9`)
- `SkiaSharp.NativeAssets.Win32` (desarrollo local Windows + App Service Windows)
- `SkiaSharp.NativeAssets.Linux.NoDependencies` (App Service Linux / contenedores)

Agregar carpeta `SantiagoConectaIA.API\Assets\Plantillas\` marcada como `<EmbeddedResource>` en el `.csproj`:
- `Fonts\Outfit-Regular.ttf`
- `Fonts\Outfit-SemiBold.ttf`
- `Fonts\Outfit-Bold.ttf`
- `Fonts\Outfit-ExtraBold.ttf`
- `Images\logo-scia.png` *(copia exacta del logo oficial de la PWA)*
- `Icons\whatsapp.png`, `facebook.png`, `instagram.png`, `web.png`, `calendar.png`, `location.png`, `alert.png` *(evita problemas de renderizado de emojis Unicode en servidores Linux/Windows headless sin fuentes Emoji color)*

> **Detalle crítico de ingeniería (`agente-estratega-ia`):** En `CardNoticiaPostPreview.razor` y `CardEmprendimientoPostPreview.razor` aparecen emojis (`⚠️`, `📅`, `📸`, `📌`, `ℹ️`, `📍`, `🗂️`, `🏪`, `🌐`). En servidores Windows/Linux sin `Segoe UI Emoji` / `Noto Color Emoji`, SkiaSharp dibuja cuadros vacíos (`□`). Al sustituir esos 8–10 íconos por trazados vectoriales `SKPath` o PNG monocromáticos/de marca embebidos en `Assets/Plantillas/Icons/`, el resultado es **más limpio, corporativo y 100% inmune al sistema operativo del servidor**.

### 5.2. Infrastructure & Domain (`PublicacionesRegistroModule`)
- Actualizar [spSavePublicacionRegistro.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/EngramaLevels/Infrastructure/Entity/PublicacionesRegistroModule/spSavePublicacionRegistro.cs) y [spGetPublicacionesRegistro.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/EngramaLevels/Infrastructure/Entity/PublicacionesRegistroModule/spGetPublicacionesRegistro.cs) con las 4 columnas nuevas (`vchPlantillaModo`, `bEsRepublicacion`, `bAvanzaRotacion`, `iIdUsuario`) y los 2 filtros opcionales (`vchOrigen`, `iIdReferencia`).
- [PublicacionesRegistroRepository.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/EngramaLevels/Infrastructure/Repository/PublicacionesRegistroRepository.cs): mantiene `IDapperManagerHelper` contra esquema `"SCIA"` (cero SQL inline).
- [PublicacionesRegistroDomain.cs](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.API/EngramaLevels/Domain/Core/PublicacionesRegistroDomain.cs): mapear las nuevas propiedades en `SavePublicacionRegistro` y `GetPublicacionesRegistro`.
- Verificar `NoticiasDomain.cs` para asegurar que, al recibir `iIdCategoria`, `vchCategoriaNombre` y `vchCategoriaColorHex` desde el nuevo `SCIA.spGetNoticias`, puebla `Noticia.iIdCategoria` y `Noticia.Categoria`.

### 5.3. Motor de Renderizado Server-Side `IPlantillaImagenService` (`Services/Plantillas/`)
Diseñar bajo principios SOLID (un renderizador enfocado por plantilla + utilidades gráficas compartidas):

1. **`SkiaPlantillaHelpers.cs` (utilidades de dibujo reutilizables):**
   - Carga lazy/singleton thread-safe de `SKTypeface` desde los `.ttf` embebidos (`Outfit` Regular/SemiBold/Bold/ExtraBold) y `SKBitmap` de `logo-scia.png` e íconos.
   - `DrawTextWrapped(...)`: algoritmo de ajuste de línea por medición real de ancho (`SKFont.MeasureText`), soporte de `maxLines` y elipsis `"..."` limpia sin cortar palabras a la mitad.
   - `DrawImageCoverRounded(...)`: descarga por `HttpClient` tipado (timeout 20 s, máx 15 MB, validación de firma con `FormatoArchivo`), aplica recorte proporcional `object-fit: cover` centrado con muestreo `SKSamplingOptions(SKCubicResampler.Mitchell)` y clip `SKRoundRect`.
   - `DrawCircularLogo(...)`: círculo blanco con sombra (`SKImageFilter.CreateDropShadow`), borde 4 px y ajuste `object-fit: contain`.
   - `DrawHeroWave(...)`: exactamente las 2 curvas Bézier cúbicas blancas/translúcidas de `CardEmprendimientoPostPreview` y `CardEventoPostPreview`.
   - `EncodeImage(SKSurface, formato)`: exporta **JPEG calidad 92** (o PNG) en `MemoryStream`.

2. **`NoticiaPlantillaRenderer.cs` (`1080 × 1350 px`):**
   - Replica fielmente [CardNoticiaPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardNoticiaPostPreview.razor):
     - Header blanco institucional (`logo-scia.png` + `"SantiagoConecta"` bicolor `#880E4F`/`#D81B60` + subtítulo `"Más Cerca, Más Rápido, Más Fácil"` + pill de categoría real desde `Noticia.Categoria?.vchNombre` con fallback por mapa de IDs).
     - Tarjeta blanca con borde `#E2E8F0` y sombra suave.
     - Detección `EsAlerta` (`iIdCategoria == 4` o palabras clave `choque|alerta|seguridad|polic`): barra roja `#B91C1C` con `"COMUNICADO DE SEGURIDAD / SECCIÓN POLICIACA"` y badge `"ALERTA INMEDIATA"`; en caso normal, barra degradada `#880E4F -> #D81B60` y `"BOLETÍN INFORMATIVO"`.
     - Fecha en español (`CultureInfo("es-MX")`, ej. `"03 Diciembre, 2026"`).
     - Título en mayúsculas (`40–42px` autoajustable a 36px si excede 3 líneas para no aplastar la foto).
     - Imagen principal de portada (`420px` de alto, `cover`, bordes redondeados `20px`) + pill inferior `"Santiago Papasquiaro, Dgo."`.
     - Bloque `"CONTENIDO PRINCIPAL"` (`#F8FAFC`) con texto limpio (`TextoPublicacion.ATextoPlano`) ajustado a máximo 5 líneas.
     - Footer CTA con punto verde `#10B981`, `"Lee la nota completa en: santiagopapasquiaro.com.mx"` y pill `#SantiagoConecta`.

3. **`EmprendimientoPlantillaRenderer.cs` (`1080 × 1350 px`):**
   - Replica fielmente [CardEmprendimientoPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardEmprendimientoPostPreview.razor):
     - Barra institucional superior + pill `"Negocio Destacado"`.
     - Hero degradado `135deg (#880E4F -> #D81B60 -> #7B1FA2)` + logo circular `130px` + nombre comercial en mayúsculas (`42px`, autoajustable) + slogan en cursiva + hasta 4 chips de redes sociales con íconos oficiales + doble ola curva blanca en la base.
     - Grid 2 columnas (`370px` izq + resto der):
       - Izquierda: tarjeta `"Sobre Nosotros"` (Descripción + cajas con barra lateral azul `#3B82F6` para Misión y verde `#10B981` para Visión) + tarjeta `"Ubicación & Punto de Entrega"` (alias + dirección).
       - Derecha: tarjeta `"Catálogo de Productos y Servicios"` + badge `"N Categoría(s)"` + Grid 2×2 de hasta 4 productos activos descargando sus fotos en paralelo (`Task.WhenAll`, con fallback visual limpio si alguna URL falla), mostrando nombre, descripción corta, precio en `#059669` (o precio con descuento) e ícono WhatsApp + footer `santiagopapasquiaro.com.mx/emprendimientos` y `#ApoyaLoLocal`.

4. **`EventoPlantillaRenderer.cs` (`1080 × 1350 px`):**
   - Replica fielmente [CardEventoPostPreview.razor](file:///D:/Proyectos/SANTIAGOIA/SantiagoConectaIA/SantiagoConectaIA.PWA/Areas/PublicacionesArea/Components/CardEventoPostPreview.razor) (eliminando el texto engañoso `"← Volver al Catálogo de Eventos"` y `"Haz clic para ver el póster completo"` que provenían de una captura del portal web y confunden en Instagram/Facebook; reemplazándolo por un badge limpio `"Evento Oficial"`).

5. **`PlantillaImagenService.cs` (`IPlantillaImagenService`):**
   - Orquesta descarga de datos/imágenes → invocación del renderer correspondiente → subida a Azure Blob (`IAzureBlobDomain.UploadDocument`, contenedor `"publicaciones"`, nombre `plantilla-{tipo}-{id}-{yyyyMMddHHmmss}-{guid}.{jpg|png}`) → retorno de `Response<ResultadoPlantillaImagen>`.
   - Registra el `HttpClient` dedicado en `Program.cs` (`Timeout = 20s`).

### 5.4. Actualización de Servicios de Negocio y Deduplicación

1. **`RegistroPublicacionesService.cs` (`IRegistroPublicacionesService`):**
   - Agregar `Task<PublicacionRegistro?> UltimaDeRotacionAsync(string tipo, CancellationToken ct)` → devuelve la última publicación exitosa donde `bAvanzaRotacion == true` (usada por el puntero de emprendimientos).
   - Agregar `Task<HashSet<int>> IdsPublicadosRecientementeAsync(string tipo, int dias, CancellationToken ct)` → usada por `EmprendimientoAutomaticoService` para el cooldown de 14 días tras publicaciones manuales.
   - Agregar `Task<bool> YaFuePublicadaExitosamenteAsync(string tipo, int idReferencia, CancellationToken ct)` → validación previa antes de publicar manualmente una noticia.
   - Actualizar `ResumenHoyAsync(string tipo, bool incluirManuales)`: lee el parámetro `publicaciones.auto.cuota_incluye_manual` para decidir si `Exitosas` cuenta solo `AUTOMATICA` o `AUTOMATICA + MANUAL`.

2. **`NoticiaAutomaticaService.cs`:**
   - En `PublicarAsync(bool manual)`:
     - Antes de llamar a Make, genera la plantilla oficial con `IPlantillaImagenService.GenerarNoticiaAsync(noticia)`.
     - Si la generación falla y `publicaciones.plantilla.config` (`Valor2 == "1"`) marca plantilla obligatoria → registra fallo automático en `SCIA.PublicacionesRegistro` (`bExitoso = false`, `vchResultado = "Error generando plantilla 1080x1350: ..."`) y aborta (el worker reintenta en 15 min) en lugar de publicar la foto cruda.
     - Al publicar con éxito, registra `vchPlantillaModo = "PLANTILLA_SERVER"`, `bEsRepublicacion = false`, `bAvanzaRotacion = true`, `vchImagenUrl = urlPlantilla`.
   - Nuevo método `PublicarManualAsync(PostPublicarFacebook post, int? idUsuario, CancellationToken ct)` (o servicio unificado `IPublicacionManualService`):
     - Si `vchTipo == "NOTICIA"` y `iIdReferencia > 0`:
       - Verifica si la noticia ya fue publicada exitosamente (`YaFuePublicadaExitosamenteAsync`).
       - Si ya fue publicada y `!post.bPermitirRepublicacion`: retorna `BadResult` claro (`"Esta noticia ya fue publicada anteriormente. Confirma si deseas republicarla."`) sin llamar a Make.
     - Llama a `_facebook.PublicarAsync(...)` enviando solo `{ message, image_url }` a Make.
     - **Inmediatamente después del éxito de Make**, inserta en `SCIA.PublicacionesRegistro` con:
       - `vchTipo`, `iIdReferencia`, `vchTitulo`
       - `vchOrigen = "MANUAL"`
       - `bExitoso = true`
       - `vchPlantillaModo = post.vchPlantillaModo`
       - `bEsRepublicacion = yaPublicada && post.bPermitirRepublicacion`
       - `bAvanzaRotacion = post.bAvanzaRotacion` (`false` en publicación manual libre de emprendimiento; `true` en "Publicar siguiente")
       - `iIdUsuario = idUsuario` (extraído del JWT `ClaimTypes.NameIdentifier`).

3. **`EmprendimientoAutomaticoService.cs`:**
   - En `PublicarAsync(bool manual)`:
     - Usa `UltimaDeRotacionAsync("EMPRENDIMIENTO")` para no desfasar el puntero cuando hubo publicaciones manuales libres.
     - Obtiene `recientes = await _registro.IdsPublicadosRecientementeAsync("EMPRENDIMIENTO", diasCooldown)` y omite empresas recién publicadas manualmente (salvo si todas estuvieron en cooldown, en cuyo caso respeta la rotación normal para no quedarse sin publicar).
     - Obtiene el detalle completo `GetEmprendimientoFullById` (que ya hacía para el texto) y **ahora también se lo pasa a `IPlantillaImagenService.GenerarEmprendimientoAsync(detalle.Data)`** para generar la plantilla 1080×1350 con logo, redes, misión/visión, ubicación y 4 productos.
     - Envía a Make la URL de la plantilla generada y registra `vchPlantillaModo = "PLANTILLA_SERVER"`, `bAvanzaRotacion = true`.

4. **`PublicacionAutomaticaService.cs`:**
   - Leer/guardar `bActivo` en `SCIA.Parametros` (`publicaciones.auto.noticias.activo` / `publicaciones.auto.emprendimientos.activo`) con migración única desde `App_Data/*.json` si existiera, eliminando la dependencia de disco efímero en Azure App Service.
   - En `CompletarEmprendimientosAsync`: usar `UltimaDeRotacionAsync` para calcular `iIdSiguienteEmpresa` y `UltimaExitosaAsync` para informar cuál fue el último publicado (sea manual o automático).

5. **`FacebookPublishService.cs`:**
   - Desacoplar la serialización al webhook de Make en un record interno privado `MakeWebhookPayload([property: JsonPropertyName("message")] string Message, [property: JsonPropertyName("image_url")] string ImageUrl)` para asegurar que el payload enviado a Make permanezca **100% intacto** (`{ "message": "...", "image_url": "..." }`).

### 5.5. Endpoints en `PublicacionesController.cs` (estándar `[HttpPost("Post...")]`)

| Método HTTP y Ruta | DTO Body | Responsabilidad |
|---|---|---|
| `POST api/Publicaciones/PostPublicarFacebook` *(actualizado)* | `PostPublicarFacebook` | Publica en Make y, si viene `vchTipo` + `iIdReferencia`, valida duplicados y registra automáticamente en `SCIA.PublicacionesRegistro` (`vchOrigen = "MANUAL"`, `iIdUsuario` desde JWT). |
| `POST api/Publicaciones/PostGenerarPlantillaNoticia` *(nuevo)* | `PostGenerarPlantillaNoticia` | Renderiza con SkiaSharp (1080×1350) la plantilla oficial de una noticia (con foto original o editada con IA), sube a Blob y retorna `Response<ResultadoPlantillaImagen>`. |
| `POST api/Publicaciones/PostGenerarPlantillaEmprendimiento` *(nuevo)* | `PostGenerarPlantillaEmprendimiento` | Renderiza con SkiaSharp (1080×1350) la plantilla oficial de un emprendimiento (hero + logo + redes + ubicación + 4 productos), sube a Blob y retorna `Response<ResultadoPlantillaImagen>`. |
| `POST api/Publicaciones/PostGenerarPlantillaEvento` *(nuevo)* | `PostGenerarPlantillaEvento` | Renderiza con SkiaSharp (1080×1350) la plantilla oficial de un evento, sube a Blob y retorna `Response<ResultadoPlantillaImagen>`. |
| `POST api/Publicaciones/PostGetPublicacionesRegistro` *(ya existe, ampliado)* | `PostGetPublicacionesRegistro` | Soporta los nuevos filtros `vchOrigen`, `iIdReferencia` y devuelve `vchPlantillaModo`, `bEsRepublicacion`, `bAvanzaRotacion`, `iIdUsuario`. |
| `POST api/Publicaciones/PostGetEstadosPublicacion` *(nuevo)* | `PostGetPublicacionesRegistro` *(solo `vchTipo`)* | Devuelve diccionario/lista liviana `List<EstadoPublicacionReferencia>` (ID → publicada/fecha/origen) para pintar badges instantáneos en las listas de Noticias y Emprendimientos de la PWA sin descargar los textos `nvchMensaje`. |
| `GET api/Publicaciones/Diagnostico` *(ampliado)* | — | Agrega chequeo de salud del motor SkiaSharp (fuentes `Outfit` cargadas, `logo-scia.png` cargado, formato `JPEG`/`PNG`, `cuotaIncluyeManual`, `cooldownDias`). |

> Los endpoints `PostProxyImageBase64`, `PostProxyBatchImagesBase64` y `PostGuardarImagenBase64` se conservan temporalmente como deprecados para no romper sesiones en caché de PWA durante el despliegue, y se pueden retirar en una iteración posterior.

---

## 6. Pantallas y Flujos Blazor PWA / Worker

### 6.1. `MainPublicaciones.cs` (`SantiagoConectaIA.PWA\Areas\PublicacionesArea\Utiles\`)
- Actualizar `PublicarFacebook(PostPublicarFacebook model)` para enviar `vchTipo`, `iIdReferencia`, `vchTitulo`, `vchPlantillaModo`, `bPermitirRepublicacion`, `bAvanzaRotacion`.
- Agregar métodos HTTP:
  - `GenerarPlantillaNoticia(int idNoticia, string? imagenOverrideUrl = null, bool forzar = false)` → `POST api/Publicaciones/PostGenerarPlantillaNoticia`
  - `GenerarPlantillaEmprendimiento(int idEmpresa, int idPropietario, string? logoOverrideUrl = null, bool forzar = false)` → `POST api/Publicaciones/PostGenerarPlantillaEmprendimiento`
  - `GenerarPlantillaEvento(int idEvento, string? imagenOverrideUrl = null, bool forzar = false)` → `POST api/Publicaciones/PostGenerarPlantillaEvento`
  - `GetPublicacionesRegistro(PostGetPublicacionesRegistro filtro)` → `POST api/Publicaciones/PostGetPublicacionesRegistro`
  - `GetEstadosPublicacion(string tipo)` → `POST api/Publicaciones/PostGetEstadosPublicacion`

### 6.2. `TabNoticiasFacebook.razor` y `.razor.cs`
1. **Carga inicial paralela:** Al iniciar, llama en paralelo `Noticias.PostGetNoticias()`, `Publicaciones.GetPublicacionAutomatica()` y `Publicaciones.GetEstadosPublicacion("NOTICIA")` guardando un `Dictionary<int, EstadoPublicacionReferencia> EstadosPublicacion`.
2. **Indicadores visuales y filtro de estado:**
   - Agregar `MudChipSet` / filtro rápido: `Todas` | `Pendientes` | `Publicadas`.
   - En cada tarjeta de la lista izquierda, si la noticia existe en `EstadosPublicacion`:
     - Mostrar `MudChip` verde (`Color.Success`, `Size.Small`): `"Publicada · 03/12 (Manual)"` o `"Publicada · 03/12 (Auto)"`.
   - Al seleccionar una noticia ya publicada, mostrar `MudAlert` informativo arriba del editor: *"Esta noticia ya se publicó en Facebook/Instagram el dd/MM/yyyy HH:mm (Origen). La publicación automática ya la omitirá."*
3. **Generación de plantilla unificada con servidor:**
   - `GenerarCapturaPostAsync()` reemplaza el pipeline `ProxyImageBase64` + `html2canvas` + `GuardarImagenBase64` por una sola llamada a `Publicaciones.GenerarPlantillaNoticia(NoticiaSeleccionada.iIdNoticia, ImagenEditadaOverride)`.
   - Mantiene el switch `UsarCapturaPost` (`"Plantilla Oficial 1080×1350"` vs `"Foto Original"`), el botón `Regenerar` y el botón `Editar con IA` (`EditorImagenIaDialog`): cuando el admin edita la foto con Gemini, se vuelve a llamar `GenerarPlantillaNoticia` con `vchImagenOverrideUrl = editada`.
   - Elimina el contenedor oculto off-screen `left: -9999px` y la espera frágil `Task.Delay(350)`.
4. **Flujo `Publicar()` blindado contra duplicados:**
   - Si `NoticiaSeleccionada` ya está en `EstadosPublicacion`: abre `DialogService.ShowMessageBox("Noticia ya publicada", "Esta noticia ya se publicó el {fecha}. ¿Seguro que deseas republicarla manualmente?", yesText: "Sí, republicar", cancelText: "Cancelar")`.
   - Envía `PostPublicarFacebook` con `vchTipo = "NOTICIA"`, `iIdReferencia = NoticiaSeleccionada.iIdNoticia`, `vchTitulo = NoticiaSeleccionada.vchTitulo`, `vchPlantillaModo = UsarCapturaPost ? "PLANTILLA_SERVER" : (EsImagenEditadaIa ? "IA_EDITADA" : "ORIGINAL")`, `bPermitirRepublicacion = yaPublicada`.
   - Al responder éxito: actualiza inmediatamente `EstadosPublicacion[id]`, refresca `Automatica = await Publicaciones.GetPublicacionAutomatica()` para actualizar el banner superior ("Última publicada...") y muestra Snackbar de éxito.

### 6.3. `TabEmprendimientosFacebook.razor`, `.razor.cs` y `PostProductoEmprendimiento`
1. Carga inicial incluye `Publicaciones.GetEstadosPublicacion("EMPRENDIMIENTO")`.
2. Muestra en cada empresa de la lista el badge `"Última pub: dd/MM (Auto/Manual)"` y destaca con un badge `"Siguiente en cola"` a `Automatica.iIdSiguienteEmpresa`.
3. `GenerarCapturaPostAsync()` llama directamente a `Publicaciones.GenerarPlantillaEmprendimiento(empresa.iIdEmpresa, empresa.iIdPropietario ?? 0, logoOverride)` (eliminando `ProxyBatchImagesBase64` + `html2canvas` + `GuardarImagenBase64`).
4. `Publicar()` envía `vchTipo = "EMPRENDIMIENTO"`, `iIdReferencia = empresa.iIdEmpresa`, `vchTitulo = empresa.vchNombreComercial`, `vchPlantillaModo = ...`, `bAvanzaRotacion = false` (no desordena la rotación diaria, pero queda registrado y entra en cooldown de 14 días).
5. `PostProductoEmprendimiento.Publicar()` envía `vchTipo = "PRODUCTO"`, `iIdReferencia = ProductoSeleccionado.Producto.iIdProducto`, `vchTitulo = $"{empresa} - {producto}"`, `vchPlantillaModo = ...` para quedar en el historial.
6. `TabEventosFacebook.Publicar()` y `TabMemesFacebook.Publicar()` envían `vchTipo = "EVENTO"` / `"MEME"` y sus IDs respectivos para auditoría completa (y `TabEventosFacebook` usa `GenerarPlantillaEvento`).

### 6.4. Nueva Pestaña `TabHistorialPublicaciones.razor` en `PagePublicaciones.razor`
Agregar una 5.ª pestaña `<MudTabPanel Text="Historial" Icon="@Icons.Material.Filled.History">` que consume `PostGetPublicacionesRegistro`:
- **KPIs superiores (tarjetas resumen):** Publicadas hoy (Noticias / Emprendimientos), % con Plantilla Oficial 1080×1350, Fallos automáticos últimos 7 días.
- **Barra de filtros:** Tipo (`Todos`, `NOTICIA`, `EMPRENDIMIENTO`, `EVENTO`, `PRODUCTO`, `MEME`), Origen (`Todos`, `AUTOMATICA`, `MANUAL`), Estatus (`Todos`, `Exitosas`, `Fallidas`), Rango de fechas (`dtDesde`, `dtHasta`), botón `Actualizar`.
- **Tabla (`MudTable`):** Fecha/Hora (hora local México), Tipo (chip), `#ID` + Título, Origen (`Auto` / `Manual`), Plantilla (`1080×1350 Server` / `Original` / `IA`), Estado (check verde / error rojo con tooltip de `vchResultado`), acción **"Ver detalle"** (modal que muestra la imagen exacta publicada y el copy completo enviado a Make).

### 6.5. Flujo de los Background Workers (`DailyFacebookPublicacionBackgroundService` y `DailyEmprendimientoPublicacionBackgroundService`)
1. `PublicacionDiariaBackgroundService.RevisarAsync()`:
   - Sin cambios en su robusto patrón de polling cada 10 min en zona `"America/Mexico_City"`.
   - Consulta `ResumenHoyAsync(TipoRegistro, incluirManuales)` según parámetro `publicaciones.auto.cuota_incluye_manual`.
2. `DailyFacebookPublicacionBackgroundService` → `NoticiaAutomaticaService.PublicarMasRecienteAsync(manual: false)`:
   - Selecciona la noticia activa más reciente (últimos 7 días) con portada que **NO exista** en `SCIA.PublicacionesRegistro` (`bExitoso = 1`, tanto `MANUAL` como `AUTOMATICA` o `MIGRACION`) y tenga `< 3` fallos automáticos.
   - Genera copy con Gemini (`MejorarAsync`).
   - **Genera imagen con plantilla oficial 1080×1350 vía `IPlantillaImagenService.GenerarNoticiaAsync(noticia)`** y la sube a Azure Blob.
   - Envía `{ message, image_url }` al webhook de Make (`FacebookPublishService`).
   - Guarda registro en `SCIA.PublicacionesRegistro` (`vchOrigen = "AUTOMATICA"`, `vchPlantillaModo = "PLANTILLA_SERVER"`, `bExitoso = 1`).
3. `DailyEmprendimientoPublicacionBackgroundService` → `EmprendimientoAutomaticoService.PublicarSiguienteAsync(manual: false)`:
   - Calcula puntero desde `UltimaDeRotacionAsync("EMPRENDIMIENTO")`, filtra empresas en cooldown manual de 14 días, carga `GetEmprendimientoFullById`.
   - Genera copy con Gemini (`MejorarEmprendimientoAsync`).
   - **Genera imagen con plantilla oficial 1080×1350 vía `IPlantillaImagenService.GenerarEmprendimientoAsync(detalle)`** y la sube a Azure Blob.
   - Envía `{ message, image_url }` al webhook de Make.
   - Guarda registro en `SCIA.PublicacionesRegistro` (`vchOrigen = "AUTOMATICA"`, `vchPlantillaModo = "PLANTILLA_SERVER"`, `bAvanzaRotacion = 1`, `bExitoso = 1`).

> **Compatibilidad con flujo del equipo:** Al finalizar la implementación de UI, actualizar `docs/agentes/handoff-ui.md` en `D:\Proyectos\SANTIAGOIA` con rutas, nuevos estados visuales y contratos reales en estado `ui-lista`.

---

## 7. Plan de Pruebas E2E Playwright y Pruebas Unitarias

### 7.1. Pruebas Unitarias / Integración (`SantiagoConectaIA.Test`)
Agregar suite `SantiagoConectaIA.Test\Publicaciones\`:
1. **`NoticiaDeduplicacionTests.cs`:**
   - Publicar una noticia manualmente (`PostPublicarFacebook` con `vchTipo = "NOTICIA"`, `iIdReferencia = 101`) registra fila `vchOrigen = "MANUAL"`, `bExitoso = true`.
   - Invocar `NoticiaAutomaticaService.GetSiguienteAsync()` y `PublicarMasRecienteAsync(manual: false)` después → **omite la noticia `#101`** y elige la `#100` (o informa que no hay nuevas).
   - Intentar republicar manualmente la `#101` con `bPermitirRepublicacion = false` → bloqueado sin llamar a Make.
   - Republicar manualmente la `#101` con `bPermitirRepublicacion = true` → permitido y guardado con `bEsRepublicacion = true`.
2. **`EmprendimientoRotacionTests.cs`:**
   - Rotación actual en `#8`; se publica manualmente `#50` (`bAvanzaRotacion = false`).
   - Verificar que `GetSiguienteAsync` sigue apuntando a `#8` (no salta al `#51`).
   - Verificar que cuando la rotación llega a `#50` dentro de los 14 días de cooldown, lo salta hacia `#51`.
3. **`PlantillaImagenServiceTests.cs`:**
   - Renderizado real con SkiaSharp de `Noticia` normal, `Noticia` tipo Alerta/Policiaca (categoría 4 / título con "choque"), `Noticia` con título muy largo (>140 chars) y HTML sucio en `nvchContenido`.
   - Renderizado real con SkiaSharp de `Emprendimiento` completo (logo + 4 productos + 4 redes + misión/visión/ubicación) y `Emprendimiento` mínimo (sin productos, sin slogan, 1 foto rota que devuelve 404).
   - Aserciones binarias sobre los bytes resultantes: firma válida JPEG (`FF D8 FF`) / PNG (`89 50 4E 47`), dimensiones exactas **`1080 × 1350`** (`ratio == 0.80`), tamaño `< 2 MB`, no imagen en blanco.
4. **`PublicacionAutomaticaConPlantillaTests.cs`:**
   - Verificar que `NoticiaAutomaticaService.PublicarMasRecienteAsync(manual: false)` envía a `IFacebookPublishService` la URL retornada por `IPlantillaImagenService` (y **NO** `noticia.vchImagenPortada`).
   - Verificar que `EmprendimientoAutomaticoService.PublicarSiguienteAsync(manual: false)` envía la URL de `IPlantillaImagenService` (y **NO** `empresa.vchLogoUrl`).
   - Verificar que si `IPlantillaImagenService` falla y `plantillaObligatoria == true`, NO llama a Make y registra fallo automático en `PublicacionesRegistro`.

### 7.2. Suite E2E Playwright (`D:\Proyectos\Test Proyecto\PruebasE2E\santiago\publicaciones-revision.spec.ts`)
Con interceptación controlada (`page.route`) del webhook Make / endpoints de publicación en ambiente de pruebas para no contaminar la página real de Facebook:
1. **E2E-01 — Generación de plantilla server-side en Noticias:** Entrar a `Publicaciones > Noticias`, seleccionar una noticia activa con portada → verificar petición `POST api/Publicaciones/PostGenerarPlantillaNoticia`, verificar que el preview `<img>` carga URL del contenedor `publicaciones` (sin llamada a `PostProxyImageBase64` ni `PostGuardarImagenBase64`) y dimensiones naturales `1080×1350`.
2. **E2E-02 — Publicación manual registra y evita duplicado en automático:** Seleccionar noticia pendiente `#X`, dar clic en `Publicar en Facebook` → validar payload enviado a `PostPublicarFacebook` contiene `vchTipo: "NOTICIA"`, `iIdReferencia: X`, `vchPlantillaModo: "PLANTILLA_SERVER"` → validar que la tarjeta en la lista izquierda cambia inmediatamente al chip verde `"Publicada (Manual)"` → validar que `POST api/Publicaciones/PostGetSiguienteNoticia` **ya no devuelve `#X`**.
3. **E2E-03 — Guardrail de republicación manual:** Seleccionar la noticia `#X` ya publicada → verificar `MudAlert` de aviso → clic en `Publicar en Facebook` → verificar que aparece el diálogo de confirmación antes de enviar → cancelar no dispara `POST`, confirmar envía `bPermitirRepublicacion: true`.
4. **E2E-04 — Generación de plantilla server-side en Emprendimientos y preservación de rotación:** En `Publicaciones > Emprendimientos`, seleccionar empresa fuera de turno (no la marcada como `"Siguiente en cola"`) → verificar `PostGenerarPlantillaEmprendimiento` → publicar manualmente (`bAvanzaRotacion: false`) → verificar que el indicador `"Siguiente: #ID"` en el banner superior **no se brincó**.
5. **E2E-05 — Pestaña Historial y Auditoría:** Abrir `Publicaciones > Historial` → filtrar por `NOTICIA` y origen `MANUAL` → verificar que aparece la publicación recién hecha con badge `"Plantilla 1080×1350"` y que al abrir `"Ver detalle"` se muestra la imagen generada y el texto completo.
6. **E2E-06 — Diagnóstico de salud del motor gráfico:** Consultar `GET api/Publicaciones/Diagnostico` autenticado como admin y validar que el arreglo `problemas` no reporte errores de SkiaSharp, fuentes ni parámetros.

---

## 8. Estrategia de Ejecución por Fases y Checklist

### Fase 1 — Base de Datos (Script Pendiente para Ejecución Humana)
- [ ] Generar el script idempotente `07_Publicaciones_Revision_Plantillas.sql` en `D:\Proyectos\agentes\scripts-sql-pendientes\SANTIAGOIA\` y `D:\Proyectos\SANTIAGOIA\SantiagoConectaIA\database_scripts\`.
- [ ] Entregar al Patrón para revisión y ejecución en SQL Server `[SCIA]` antes del despliegue de API.

### Fase 2 — Capa `.Share` (Contratos y Constantes)
- [ ] Crear `Utilities/PublicacionesConstantes.cs`.
- [ ] Extender `PublicacionRegistro`, `PostPublicarFacebook`, `PostSavePublicacionRegistro` y `PostGetPublicacionesRegistro`.
- [ ] Crear `PostGenerarPlantillaNoticia`, `PostGenerarPlantillaEmprendimiento`, `PostGenerarPlantillaEvento`, `ResultadoPlantillaImagen` y `EstadoPublicacionReferencia`.

### Fase 3 — Motor Gráfico `SkiaSharp` en `.API`
- [ ] Instalar `SkiaSharp`, `SkiaSharp.NativeAssets.Win32` y `SkiaSharp.NativeAssets.Linux.NoDependencies` en `SantiagoConectaIA.API.csproj`.
- [ ] Incorporar fuentes `Outfit-*.ttf`, `logo-scia.png` e íconos embebidos en `Assets/Plantillas/`.
- [ ] Implementar `SkiaPlantillaHelpers`, `NoticiaPlantillaRenderer`, `EmprendimientoPlantillaRenderer`, `EventoPlantillaRenderer` y `PlantillaImagenService` (`1080 × 1350`, JPEG sRGB q=92 / PNG).
- [ ] Registrar DI en `Program.cs` y agregar verificación en `GET api/Publicaciones/Diagnostico`.

### Fase 4 — Deduplicación, Rotación Segura y Integración en BackgroundServices (`.API`)
- [ ] Actualizar `spSavePublicacionRegistro.cs`, `spGetPublicacionesRegistro.cs`, `PublicacionesRegistroDomain.cs` y `NoticiasDomain.cs` (categorías reales).
- [ ] Actualizar `FacebookPublishService` (payload limpio a Make), `RegistroPublicacionesService` (`UltimaDeRotacionAsync`, `IdsPublicadosRecientementeAsync`, `YaFuePublicadaExitosamenteAsync`, `ResumenHoyAsync` configurable) y `PublicacionAutomaticaService` (`bActivo` en `SCIA.Parametros`).
- [ ] Conectar `IPlantillaImagenService` en `NoticiaAutomaticaService` y `EmprendimientoAutomaticoService` (flujo automático + flujo manual).
- [ ] Actualizar `PublicacionesController` (`PostPublicarFacebook` con registro automático, `PostGenerarPlantillaNoticia`, `PostGenerarPlantillaEmprendimiento`, `PostGenerarPlantillaEvento`, `PostGetEstadosPublicacion`).

### Fase 5 — Actualización de PWA (`PublicacionesArea`)
- [ ] Actualizar `MainPublicaciones.cs` con los nuevos endpoints `Post...`.
- [ ] Actualizar `TabNoticiasFacebook`, `TabEmprendimientosFacebook`, `TabEventosFacebook`, `PostProductoEmprendimiento` y `TabMemesFacebook` (badges de ya publicada, confirmación de republicación, envío de contexto a `PostPublicarFacebook`, consumo directo de plantillas server-side `1080×1350`).
- [ ] Crear `TabHistorialPublicaciones.razor` / `.razor.cs` e integrarlo en `PagePublicaciones.razor`.
- [ ] Actualizar `docs/agentes/handoff-ui.md` (`estado: ui-lista`).

### Fase 6 — Verificación, Pruebas y Compilación
- [ ] Implementar pruebas unitarias/integración en `SantiagoConectaIA.Test\Publicaciones\` (deduplicación, rotación, renderizado SkiaSharp `1080×1350`).
- [ ] Ejecutar `dotnet build` y `dotnet test` sobre `SantiagoConectaIA.sln` hasta `0 errores`.
- [ ] Implementar y ejecutar suite E2E Playwright en `Test Proyecto` (`agente-qa-e2e`).

---

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a un plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo.
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-conectanegocios`, `agente-conectalanding` y `agente-qa-e2e` trabajen coordinados simultáneamente).

---
- **Versión del Plan:** `v1` (Activa)
- **Motor de Planeación:** Antigravity CLI

## 3. Reglas y Estructura Real del Repositorio

- Estratega IA: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-estratega-ia.md`
- Skill Plan Maestro: `D:\Proyectos\agentes\plugins\ecosistema-engrama\skills\plan-maestro-engrama\SKILL.md`
- Agente especialista: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-santiagoia.md`
- Molde PlantillaPWA/TemplatePWA: `D:\Proyectos\PlantillaPWA\AGENTS.md`

- Raíz del repositorio: `D:\Proyectos\SANTIAGOIA`
- Carpeta raíz: `BaseDatos`
- Carpeta raíz: `docs`
- Carpeta raíz: `Metodologia`
- Carpeta raíz: `SantiagoConectaIA`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.Test\SantiagoConectaIA.Test.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.Share\SantiagoConectaIA.Share.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.PWA\SantiagoConectaIA.PWA.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.API\SantiagoConectaIA.API.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaFront\SantiagoConectaFront.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConecta.SharedUI\SantiagoConecta.SharedUI.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConecta.Mobile\SantiagoConecta.Mobile.csproj`
- Objetos .Share: `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\DateTimeExtensions.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\EmprendimientoTextoBuilder.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\PromptsImagen.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\TextoPublicacion.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostGetWhatsAppDailyStats.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostGetWhatsAppUsers.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostSaveWhatsAppConversation.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostSaveWhatsAppMessage.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostSaveWhatsAppUser.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\WhatsAppConfig.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\TramitesModule\PostGetRequisitosPorTramite.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\TramitesModule\PostGetTramiteDetalle.cs`
- Páginas / Módulos PWA: `SantiagoConectaIA\SantiagoConectaIA.PWA\App.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\_Imports.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\EmptyLayout.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\MainLayout.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\RedirectToLogin.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Workspace\ToolbarSuperior.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\ConfirmationDialog.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\Loading.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\ModalMenuHub.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\TextAlert.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\Counter.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\FetchData.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\Index.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\Login.razor`
- Controladores API: `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\AnalyticsController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\AuthController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\AzureBlobController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\BuzonCiudadanoController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\CardsNavidadController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\CatalogosController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\ChatController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\CiudadanoController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\EmprendimientosFeedController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\EmpresasController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\EventosController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\FeedController.cs`
- Dominio / Repositorios: `SantiagoConectaIA\SantiagoConectaIA.Test\Oficinas\OficinasDomainTests.cs`, `SantiagoConectaIA\SantiagoConectaIA.Test\CardsNavidad\CardsNavidadDomainTests.cs`
- Scripts SQL: `SantiagoConectaIA\SQL_AddBPrecioCalculado.sql`, `SantiagoConectaIA\SQL_PageVisits.sql`, `SantiagoConectaIA\SQL_RestoreFase.sql`, `SantiagoConectaIA\Scripts\SQL_Auth_Engrama.sql`, `SantiagoConectaIA\Scripts\SQL_CreateInformacionLocal.sql`, `SantiagoConectaIA\Scripts\SQL_Engrama_spGetInformacionLocal.sql`, `SantiagoConectaIA\Scripts\SQL_InsertInformacionLocal.sql`, `SantiagoConectaIA\Scripts\SQL_SocialAuth_Ciudadano.sql`


Script SQL pendiente v1 (no ejecutado, solo para revisión humana): `D:\Proyectos\agentes\scripts-sql-pendientes\SANTIAGOIA\20261203_1355_OFIA-20261203-0026_v1_revisi-n-de-publicaciones.sql`
