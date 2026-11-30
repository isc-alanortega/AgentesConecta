/*
===============================================================================
Proyecto:       SantiagoConectaIA (SANTIAGOIA)
Esquema:        SCIA
Folio:          OFIA-20261128-0019
Módulo:         CardsNavidadModule — Nuevas cards de navidad
Fecha:          2026-11-28
Autor:          agente-santiagoia
Descripción:    Script idempotente para crear la tabla SCIA.CardsNavidad y los
                Stored Procedures SCIA.spGetCardsNavidad y SCIA.spSaveCardNavidad
                siguiendo la Metodología Engrama (bResult, vchMessage).
Nota:           SCRIPT PENDIENTE DE REVISIÓN Y EJECUCIÓN MANUAL POR EL PATRÓN.
===============================================================================
*/

SET NOCOUNT ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'SCIA')
BEGIN
    EXEC(N'CREATE SCHEMA [SCIA]');
END
GO

IF OBJECT_ID(N'SCIA.CardsNavidad', N'U') IS NULL
BEGIN
    CREATE TABLE SCIA.CardsNavidad
    (
        iIdCardNavidad        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_SCIA_CardsNavidad PRIMARY KEY,
        vchTitulo             NVARCHAR(150)     NOT NULL,
        nvchDescripcion       NVARCHAR(600)     NOT NULL,
        vchImagenUrl          NVARCHAR(500)     NULL,
        vchEtiqueta           NVARCHAR(60)      NULL,
        vchTextoBoton         NVARCHAR(80)      NULL,
        vchEnlaceUrl          NVARCHAR(500)     NULL,
        vchTemaVisual         NVARCHAR(30)      NOT NULL CONSTRAINT DF_SCIA_CardsNavidad_TemaVisual DEFAULT (N'rojo-dorado'),
        iOrden                INT               NOT NULL CONSTRAINT DF_SCIA_CardsNavidad_Orden DEFAULT (1),
        dtFechaInicio         DATETIME          NULL,
        dtFechaFin            DATETIME          NULL,
        bActivo               BIT               NOT NULL CONSTRAINT DF_SCIA_CardsNavidad_Activo DEFAULT (1),
        dtFechaCreacion       DATETIME          NOT NULL CONSTRAINT DF_SCIA_CardsNavidad_FechaCreacion DEFAULT (GETDATE()),
        dtFechaActualizacion  DATETIME          NULL
    );

    CREATE NONCLUSTERED INDEX IX_SCIA_CardsNavidad_ActivoOrden
        ON SCIA.CardsNavidad (bActivo, iOrden, dtFechaCreacion DESC);
END
GO

/* ============================================================================
 * Nombre:      SCIA.spGetCardsNavidad
 * Autor:       agente-santiagoia
 * Fecha:       2026-11-28
 * Folio:       OFIA-20261128-0019
 * Descripción: Consulta el catálogo de Cards de Navidad con filtros opcionales
 *              de estado activo, vigencia por fecha y búsqueda por texto.
 * ============================================================================ */
CREATE OR ALTER PROCEDURE SCIA.spGetCardsNavidad
    @bSoloActivas   BIT = NULL,
    @vchBusqueda    NVARCHAR(150) = NULL,
    @bSoloVigentes  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @vchBusquedaLimpia NVARCHAR(150) = NULLIF(LTRIM(RTRIM(@vchBusqueda)), N'');
    DECLARE @dtAhora DATETIME = GETDATE();

    SELECT
        CAST(1 AS BIT)              AS bResult,
        N'Ok'                       AS vchMessage,
        c.iIdCardNavidad,
        c.vchTitulo,
        c.nvchDescripcion,
        ISNULL(c.vchImagenUrl, N'') AS vchImagenUrl,
        ISNULL(c.vchEtiqueta, N'')  AS vchEtiqueta,
        ISNULL(c.vchTextoBoton, N'') AS vchTextoBoton,
        ISNULL(c.vchEnlaceUrl, N'') AS vchEnlaceUrl,
        c.vchTemaVisual,
        c.iOrden,
        c.dtFechaInicio,
        c.dtFechaFin,
        c.bActivo,
        c.dtFechaCreacion,
        c.dtFechaActualizacion
    FROM SCIA.CardsNavidad AS c
    WHERE (@bSoloActivas IS NULL OR c.bActivo = @bSoloActivas)
      AND (
            @vchBusquedaLimpia IS NULL
            OR c.vchTitulo LIKE N'%' + @vchBusquedaLimpia + N'%'
            OR c.nvchDescripcion LIKE N'%' + @vchBusquedaLimpia + N'%'
            OR c.vchEtiqueta LIKE N'%' + @vchBusquedaLimpia + N'%'
          )
      AND (
            ISNULL(@bSoloVigentes, 0) = 0
            OR (
                (c.dtFechaInicio IS NULL OR c.dtFechaInicio <= @dtAhora)
                AND (c.dtFechaFin IS NULL OR c.dtFechaFin >= @dtAhora)
               )
          )
    ORDER BY c.iOrden ASC, c.dtFechaCreacion DESC;
END
GO

/* ============================================================================
 * Nombre:      SCIA.spSaveCardNavidad
 * Autor:       agente-santiagoia
 * Fecha:       2026-11-28
 * Folio:       OFIA-20261128-0019
 * Descripción: Inserta (iIdCardNavidad = 0) o actualiza (iIdCardNavidad > 0)
 *              una Card de Navidad validando datos obligatorios y vigencia.
 * ============================================================================ */
CREATE OR ALTER PROCEDURE SCIA.spSaveCardNavidad
    @iIdCardNavidad     INT = 0,
    @vchTitulo          NVARCHAR(150),
    @nvchDescripcion    NVARCHAR(600),
    @vchImagenUrl       NVARCHAR(500) = NULL,
    @vchEtiqueta        NVARCHAR(60)  = NULL,
    @vchTextoBoton      NVARCHAR(80)  = NULL,
    @vchEnlaceUrl       NVARCHAR(500) = NULL,
    @vchTemaVisual      NVARCHAR(30)  = N'rojo-dorado',
    @iOrden             INT           = 1,
    @dtFechaInicio      DATETIME      = NULL,
    @dtFechaFin         DATETIME      = NULL,
    @bActivo            BIT           = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @bResult BIT = 0;
    DECLARE @vchMessage NVARCHAR(400) = N'';
    DECLARE @iIdFinal INT = ISNULL(@iIdCardNavidad, 0);

    SET @vchTitulo = LTRIM(RTRIM(ISNULL(@vchTitulo, N'')));
    SET @nvchDescripcion = LTRIM(RTRIM(ISNULL(@nvchDescripcion, N'')));
    SET @vchTemaVisual = ISNULL(NULLIF(LTRIM(RTRIM(@vchTemaVisual)), N''), N'rojo-dorado');

    IF @vchTitulo = N''
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, N'El título de la card de navidad es obligatorio.' AS vchMessage, 0 AS iIdCardNavidad;
        RETURN;
    END

    IF @nvchDescripcion = N''
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, N'La descripción de la card de navidad es obligatoria.' AS vchMessage, 0 AS iIdCardNavidad;
        RETURN;
    END

    IF @dtFechaInicio IS NOT NULL AND @dtFechaFin IS NOT NULL AND @dtFechaFin < @dtFechaInicio
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, N'La fecha de fin no puede ser menor a la fecha de inicio.' AS vchMessage, 0 AS iIdCardNavidad;
        RETURN;
    END

    BEGIN TRY
        IF @iIdFinal = 0
        BEGIN
            INSERT INTO SCIA.CardsNavidad
            (
                vchTitulo,
                nvchDescripcion,
                vchImagenUrl,
                vchEtiqueta,
                vchTextoBoton,
                vchEnlaceUrl,
                vchTemaVisual,
                iOrden,
                dtFechaInicio,
                dtFechaFin,
                bActivo,
                dtFechaCreacion
            )
            VALUES
            (
                @vchTitulo,
                @nvchDescripcion,
                NULLIF(LTRIM(RTRIM(ISNULL(@vchImagenUrl, N''))), N''),
                NULLIF(LTRIM(RTRIM(ISNULL(@vchEtiqueta, N''))), N''),
                NULLIF(LTRIM(RTRIM(ISNULL(@vchTextoBoton, N''))), N''),
                NULLIF(LTRIM(RTRIM(ISNULL(@vchEnlaceUrl, N''))), N''),
                @vchTemaVisual,
                CASE WHEN ISNULL(@iOrden, 1) < 1 THEN 1 ELSE @iOrden END,
                @dtFechaInicio,
                @dtFechaFin,
                ISNULL(@bActivo, 1),
                GETDATE()
            );

            SET @iIdFinal = CAST(SCOPE_IDENTITY() AS INT);
            SET @bResult = 1;
            SET @vchMessage = N'Card de navidad creada correctamente.';
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM SCIA.CardsNavidad WHERE iIdCardNavidad = @iIdFinal)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, N'La card de navidad solicitada no existe.' AS vchMessage, @iIdFinal AS iIdCardNavidad;
                RETURN;
            END

            UPDATE SCIA.CardsNavidad
            SET
                vchTitulo            = @vchTitulo,
                nvchDescripcion      = @nvchDescripcion,
                vchImagenUrl         = NULLIF(LTRIM(RTRIM(ISNULL(@vchImagenUrl, N''))), N''),
                vchEtiqueta          = NULLIF(LTRIM(RTRIM(ISNULL(@vchEtiqueta, N''))), N''),
                vchTextoBoton        = NULLIF(LTRIM(RTRIM(ISNULL(@vchTextoBoton, N''))), N''),
                vchEnlaceUrl         = NULLIF(LTRIM(RTRIM(ISNULL(@vchEnlaceUrl, N''))), N''),
                vchTemaVisual        = @vchTemaVisual,
                iOrden               = CASE WHEN ISNULL(@iOrden, 1) < 1 THEN 1 ELSE @iOrden END,
                dtFechaInicio        = @dtFechaInicio,
                dtFechaFin           = @dtFechaFin,
                bActivo              = ISNULL(@bActivo, 1),
                dtFechaActualizacion = GETDATE()
            WHERE iIdCardNavidad = @iIdFinal;

            SET @bResult = 1;
            SET @vchMessage = N'Card de navidad actualizada correctamente.';
        END

        SELECT
            @bResult                      AS bResult,
            @vchMessage                   AS vchMessage,
            c.iIdCardNavidad,
            c.vchTitulo,
            c.nvchDescripcion,
            ISNULL(c.vchImagenUrl, N'')   AS vchImagenUrl,
            ISNULL(c.vchEtiqueta, N'')    AS vchEtiqueta,
            ISNULL(c.vchTextoBoton, N'')  AS vchTextoBoton,
            ISNULL(c.vchEnlaceUrl, N'')   AS vchEnlaceUrl,
            c.vchTemaVisual,
            c.iOrden,
            c.dtFechaInicio,
            c.dtFechaFin,
            c.bActivo,
            c.dtFechaCreacion,
            c.dtFechaActualizacion
        FROM SCIA.CardsNavidad AS c
        WHERE c.iIdCardNavidad = @iIdFinal;
    END TRY
    BEGIN CATCH
        SELECT
            CAST(0 AS BIT)  AS bResult,
            ERROR_MESSAGE() AS vchMessage,
            @iIdFinal       AS iIdCardNavidad;
    END CATCH
END
GO
