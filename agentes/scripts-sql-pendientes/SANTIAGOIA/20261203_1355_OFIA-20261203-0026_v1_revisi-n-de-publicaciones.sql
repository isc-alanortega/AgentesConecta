-- Script SQL propuesto en planeación (NO ejecutado; pendiente de revisión humana)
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


-- ------------------------------------------------------------------------------------------
-- 7. SP: [SCIA].[spSaveParametroValor] (whitelist estricta para interruptores de publicaciones)
-- ------------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [SCIA].[spSaveParametroValor]
(
    @vchAlias   NVARCHAR(200),
    @nvchValor1 NVARCHAR(MAX) = NULL,
    @nvchValor2 NVARCHAR(MAX) = NULL
)
AS
/*
** Nombre:    [SCIA].[spSaveParametroValor]
** Proposito: Actualiza nvchValor1 / nvchValor2 solo para alias permitidos de publicacion automatica,
**            evitando modificar parametros sensibles (JWT, Gemini, Blob, Make).
*/
BEGIN
    SET NOCOUNT ON;

    SET @vchAlias = LOWER(LTRIM(RTRIM(ISNULL(@vchAlias, N''))));

    IF @vchAlias NOT IN (
        N'publicaciones.auto.noticias.activo',
        N'publicaciones.auto.emprendimientos.activo'
    )
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult,
               CAST('El parametro indicado no esta autorizado para actualizacion desde el API.' AS VARCHAR(500)) AS vchMessage;
        RETURN;
    END;

    IF NOT EXISTS (SELECT 1 FROM [SCIA].[Parametros] WHERE LOWER(nvchAlias) = @vchAlias)
    BEGIN
        INSERT INTO [SCIA].[Parametros]
            (iIdParametroPadre, nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, nvchDescripcionEN, iSecuencia, bTieneValores, nvchValor1, nvchValor2, bHabilitado)
        VALUES
            (NULL, @vchAlias, @vchAlias, @vchAlias,
             N'Interruptor de publicacion automatica administrado desde PWA.', N'Auto publish toggle.',
             100, 1, @nvchValor1, @nvchValor2, 1);
    END
    ELSE
    BEGIN
        UPDATE [SCIA].[Parametros]
        SET nvchValor1 = @nvchValor1,
            nvchValor2 = ISNULL(@nvchValor2, nvchValor2),
            bHabilitado = 1
        WHERE LOWER(nvchAlias) = @vchAlias;
    END;

    SELECT CAST(1 AS BIT) AS bResult,
           CAST('Ok' AS VARCHAR(500)) AS vchMessage;
END;
GO
