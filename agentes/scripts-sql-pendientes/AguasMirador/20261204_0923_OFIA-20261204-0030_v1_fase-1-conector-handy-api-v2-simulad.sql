-- Script SQL propuesto en planeación (NO ejecutado; pendiente de revisión humana)
-- =========================================================================================
-- PROYECTO: AguasMirador (Esquema SQL: AMIA)
-- FOLIO:    OFIA-20261204-0030 — Fase 1: Auth + Conector Handy API v2 + Simulador Demo 12m
-- REGLA:    100% Idempotente. NO ejecutar automáticamente por agentes; ejecutar manualmente.
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'AMIA')
    EXEC(N'CREATE SCHEMA [AMIA]');
GO

-- =========================================================================================
-- BLOQUE 1: EXTENSIONES IDEMPOTENTES A TABLAS EXISTENTES + NUEVA TABLA SyncConfiguracionConector
-- =========================================================================================

-- 1.1 AMIA.Usuarios: columnas de seguridad y restricción única de correo
IF COL_LENGTH(N'AMIA.Usuarios', N'dtUltimoAccesoUTC') IS NULL
    ALTER TABLE [AMIA].[Usuarios] ADD dtUltimoAccesoUTC DATETIME2(0) NULL;
GO

IF COL_LENGTH(N'AMIA.Usuarios', N'bDebeCambiarPassword') IS NULL
    ALTER TABLE [AMIA].[Usuarios] ADD bDebeCambiarPassword BIT NOT NULL CONSTRAINT DF_AMIA_Usu_CambPass DEFAULT (0);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AMIA_Usuarios_Email' AND object_id = OBJECT_ID(N'[AMIA].[Usuarios]'))
    CREATE UNIQUE INDEX UX_AMIA_Usuarios_Email ON [AMIA].[Usuarios](vchEmail);
GO

-- 1.2 AMIA.SyncBitacoraLote: observabilidad de origen, idempotencia hash y duración
IF COL_LENGTH(N'AMIA.SyncBitacoraLote', N'vchOrigenEjecucion') IS NULL
    ALTER TABLE [AMIA].[SyncBitacoraLote] ADD vchOrigenEjecucion VARCHAR(20) NOT NULL CONSTRAINT DF_AMIA_SyncBit_Orig DEFAULT ('WORKER');
GO

IF COL_LENGTH(N'AMIA.SyncBitacoraLote', N'iRegistrosOmitidosHash') IS NULL
    ALTER TABLE [AMIA].[SyncBitacoraLote] ADD iRegistrosOmitidosHash INT NOT NULL CONSTRAINT DF_AMIA_SyncBit_Hash DEFAULT (0);
GO

IF COL_LENGTH(N'AMIA.SyncBitacoraLote', N'iDuracionMs') IS NULL
    ALTER TABLE [AMIA].[SyncBitacoraLote] ADD iDuracionMs INT NOT NULL CONSTRAINT DF_AMIA_SyncBit_Dur DEFAULT (0);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AMIA_SyncBitacora_CliFecha' AND object_id = OBJECT_ID(N'[AMIA].[SyncBitacoraLote]'))
    CREATE INDEX IX_AMIA_SyncBitacora_CliFecha ON [AMIA].[SyncBitacoraLote](iIdCliente, dtInicioUTC DESC)
        INCLUDE (vchEntidad, vchOrigenEjecucion, iRegistrosRecibidos, iRegistrosUpsert, iRegistrosOmitidosHash, iReintentosRateLimit429, bExito, iDuracionMs);
GO

-- 1.3 AMIA.OpeLiquidacionRuta: índice para limpieza rápida y conteo por origen DEMO/HANDY
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AMIA_OpeLiqRuta_Origen' AND object_id = OBJECT_ID(N'[AMIA].[OpeLiquidacionRuta]'))
    CREATE INDEX IX_AMIA_OpeLiqRuta_Origen ON [AMIA].[OpeLiquidacionRuta](iIdCliente, vchOrigenDatos, dtFechaOperativaLocal DESC);
GO

-- 1.4 AMIA.SyncConfiguracionConector: fuente única de credenciales cifradas y programación por cliente
IF OBJECT_ID(N'[AMIA].[SyncConfiguracionConector]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[SyncConfiguracionConector]
    (
        iIdSyncConfiguracion       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_SyncConfig PRIMARY KEY,
        iIdCliente                 INT               NOT NULL CONSTRAINT FK_AMIA_SyncCfg_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        vchProveedor               VARCHAR(30)       NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Prov DEFAULT ('HANDY_V2'),
        vchBaseUrlHandy            VARCHAR(250)      NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Url DEFAULT ('https://hub.handy.la/api/v2'),
        nvchApiTokenCifrado        NVARCHAR(1000)    NULL,
        vchTokenMask               VARCHAR(32)       NULL,
        bSyncAutomaticoActivo      BIT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Auto DEFAULT (0),
        iIntervaloMinutos          INT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Int DEFAULT (30),
        iVentanaDiasDeslizante     INT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Vent DEFAULT (7),
        iMaxReqPorMinuto           INT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Rate DEFAULT (300),
        bModoDemoActivo            BIT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Demo DEFAULT (0),
        bConexionValidada          BIT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Val DEFAULT (0),
        dtUltimaPruebaConexionUTC  DATETIME2(0)      NULL,
        iUltimoRateLimitRestante   INT               NULL,
        nvchUltimoMensajePrueba    NVARCHAR(400)     NULL,
        dtActualizacionUTC         DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Upd DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT UQ_AMIA_SyncCfg_CliProv UNIQUE (iIdCliente, vchProveedor)
    );
END
GO

-- =========================================================================================
-- BLOQUE 2: SEMILLAS IDEMPOTENTES (SUPERADMIN + ESTADOS INICIALES DEL CONECTOR)
-- =========================================================================================

-- 2.1 Asegurar cliente ancla Aguas Frescas El Mirador (por si no existiera aún)
IF NOT EXISTS (SELECT 1 FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador')
BEGIN
    INSERT INTO [AMIA].[Clientes] (vchNombreComercial, vchZonaHoraria, vchHoraReporteMatutino, nvchCorreosReporte, bUsaConectorHandy)
    VALUES ('Aguas Frescas El Mirador', 'Central Standard Time (Mexico)', '05:30', N'aguasmirador@outlook.com', 1);
END
GO

-- 2.2 Semilla SuperAdmin (contraseña inicial: MiradorAdmin2026! -> auto-migrada a PBKDF2 en primer login)
DECLARE @iIdClienteAncla INT = (SELECT TOP 1 iIdCliente FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador' ORDER BY iIdCliente);

IF NOT EXISTS (SELECT 1 FROM [AMIA].[Usuarios] WHERE vchEmail = 'admin@aguasmirador.mx')
BEGIN
    DECLARE @vchInitHash VARCHAR(255) = CONCAT('SHA256_INIT:', CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'AMIA_INIT_SALT_2026|MiradorAdmin2026!'), 2));
    INSERT INTO [AMIA].[Usuarios] (iIdCliente, vchNombre, vchEmail, vchPasswordHash, vchRol, bActivo, bDebeCambiarPassword)
    VALUES (@iIdClienteAncla, 'SuperAdmin Aguas El Mirador', 'admin@aguasmirador.mx', @vchInitHash, 'SuperAdmin', 1, 1);
END
GO

-- 2.3 Configuración inicial del conector y las 5 entidades en SyncEstadoConector
DECLARE @iIdCli INT = (SELECT TOP 1 iIdCliente FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador' ORDER BY iIdCliente);

IF @iIdCli IS NOT NULL AND NOT EXISTS (SELECT 1 FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCli AND vchProveedor = 'HANDY_V2')
BEGIN
    INSERT INTO [AMIA].[SyncConfiguracionConector] (iIdCliente, vchProveedor, vchBaseUrlHandy, bSyncAutomaticoActivo, iIntervaloMinutos, iVentanaDiasDeslizante, iMaxReqPorMinuto, bModoDemoActivo)
    VALUES (@iIdCli, 'HANDY_V2', 'https://hub.handy.la/api/v2', 0, 30, 7, 300, 0);
END

IF @iIdCli IS NOT NULL
BEGIN
    ;WITH Entidades AS (
        SELECT 'USER' AS vchEntidad UNION ALL
        SELECT 'PRODUCT' UNION ALL
        SELECT 'CUSTOMER' UNION ALL
        SELECT 'ROUTE_CLOSED' UNION ALL
        SELECT 'ROUTE_OPEN'
    )
    INSERT INTO [AMIA].[SyncEstadoConector] (iIdCliente, vchProveedor, vchEntidad, vchUltimoEstatus, nvchUltimoMensaje)
    SELECT @iIdCli, 'HANDY_V2', e.vchEntidad, 'PENDIENTE', N'Esperando configuración de API Token Handy o carga Demo.'
    FROM Entidades e
    WHERE NOT EXISTS (
        SELECT 1 FROM [AMIA].[SyncEstadoConector] s
        WHERE s.iIdCliente = @iIdCli AND s.vchProveedor = 'HANDY_V2' AND s.vchEntidad = e.vchEntidad
    );
END
GO

-- =========================================================================================
-- BLOQUE 3: USER-DEFINED TABLE TYPES (DT*) PARA UPSERT MASIVO TVP EN [AMIA]
-- =========================================================================================

IF TYPE_ID(N'[AMIA].[DTChoferHandy]') IS NULL
CREATE TYPE [AMIA].[DTChoferHandy] AS TABLE
(
    biIdHandyUsuario     BIGINT        NOT NULL,
    nvchNombreCompleto   NVARCHAR(150) NOT NULL,
    vchEmail             VARCHAR(150)  NULL,
    vchTelefonoWhatsApp  VARCHAR(30)   NULL,
    vchRolOperativo      VARCHAR(30)   NOT NULL,
    bActivo              BIT           NOT NULL
);
GO

IF TYPE_ID(N'[AMIA].[DTProductoHandy]') IS NULL
CREATE TYPE [AMIA].[DTProductoHandy] AS TABLE
(
    biIdHandyExterno      BIGINT        NOT NULL,
    vchCodigoSku          VARCHAR(50)   NOT NULL,
    vchCodigoBarras       VARCHAR(50)   NULL,
    nvchNombre            NVARCHAR(160) NOT NULL,
    vchFamiliaSabor       VARCHAR(40)   NOT NULL,
    iPresentacionMl       INT           NOT NULL,
    bContieneBaseLactea   BIT           NOT NULL,
    iDiasVidaAnaquel      INT           NOT NULL,
    dcCostoProduccionEst  DECIMAL(12,2) NOT NULL,
    dcPrecioBaseVenta     DECIMAL(12,2) NOT NULL,
    bActivo               BIT           NOT NULL
);
GO

IF TYPE_ID(N'[AMIA].[DTClienteRutaHandy]') IS NULL
CREATE TYPE [AMIA].[DTClienteRutaHandy] AS TABLE
(
    biIdHandyCustomer         BIGINT        NOT NULL,
    vchCodigoCliente          VARCHAR(60)   NULL,
    nvchNombreNegocio         NVARCHAR(180) NOT NULL,
    vchCanalComercial         VARCHAR(40)   NOT NULL,
    nvchMunicipio             NVARCHAR(100) NULL,
    dcLatitud                 DECIMAL(9,6)  NULL,
    dcLongitud                DECIMAL(9,6)  NULL,
    vchCodigoZonaHandy        VARCHAR(60)   NULL,
    bTieneRefrigeradorPropio  BIT           NOT NULL,
    bActivo                   BIT           NOT NULL
);
GO

IF TYPE_ID(N'[AMIA].[DTLiquidacionDetalleHandy]') IS NULL
CREATE TYPE [AMIA].[DTLiquidacionDetalleHandy] AS TABLE
(
    biIdHandyProducto          BIGINT        NOT NULL,
    vchCodigoSkuFallback       VARCHAR(50)   NULL,
    nvchNombreProductoFallback NVARCHAR(160) NULL,
    dcCantidadCargada          DECIMAL(12,2) NOT NULL,
    dcCantidadVendida          DECIMAL(12,2) NOT NULL,
    dcCantidadDevueltaAlmacen  DECIMAL(12,2) NOT NULL,
    dcCantidadMermaDeclarada   DECIMAL(12,2) NOT NULL,
    dcMontoVenta               DECIMAL(14,2) NOT NULL,
    dcMontoMermaCosto          DECIMAL(14,2) NOT NULL,
    bQuiebreStockTemprano      BIT           NOT NULL,
    bAlertaRiesgoCadenaFrio    BIT           NOT NULL
);
GO

-- =========================================================================================
-- BLOQUE 4: STORED PROCEDURES DE AUTENTICACIÓN ([AMIA].[Usuarios])
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spGetUsuarioPorEmail]
    @vchEmail VARCHAR(150)
AS
/*
** Propósito: Obtiene usuario activo por correo junto con su hash para validación criptográfica en API Domain.
*/
BEGIN
    SET NOCOUNT ON;

    DECLARE @Result TABLE
    (
        bResult              BIT DEFAULT (1),
        vchMessage           VARCHAR(500) DEFAULT (''),
        iIdUsuario           INT DEFAULT (0),
        iIdCliente           INT NULL,
        vchNombre            VARCHAR(100) DEFAULT (''),
        vchEmail             VARCHAR(150) DEFAULT (''),
        vchPasswordHash      VARCHAR(255) DEFAULT (''),
        vchRol               VARCHAR(40) DEFAULT (''),
        bActivo              BIT DEFAULT (0),
        bDebeCambiarPassword BIT DEFAULT (0),
        vchNombreComercial   VARCHAR(150) DEFAULT ('')
    );

    BEGIN TRY
        INSERT INTO @Result (iIdUsuario, iIdCliente, vchNombre, vchEmail, vchPasswordHash, vchRol, bActivo, bDebeCambiarPassword, vchNombreComercial)
        SELECT TOP 1
            u.iIdUsuario,
            ISNULL(u.iIdCliente, (SELECT TOP 1 c2.iIdCliente FROM [AMIA].[Clientes] c2 WHERE c2.bActivo = 1 ORDER BY c2.iIdCliente)),
            u.vchNombre,
            u.vchEmail,
            u.vchPasswordHash,
            u.vchRol,
            u.bActivo,
            u.bDebeCambiarPassword,
            ISNULL(c.vchNombreComercial, 'Plataforma Global AMIA')
        FROM [AMIA].[Usuarios] u WITH (NOLOCK)
        LEFT JOIN [AMIA].[Clientes] c WITH (NOLOCK) ON c.iIdCliente = u.iIdCliente
        WHERE LOWER(LTRIM(RTRIM(u.vchEmail))) = LOWER(LTRIM(RTRIM(@vchEmail)));

        IF NOT EXISTS (SELECT 1 FROM @Result)
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'Credenciales inválidas.');
    END TRY
    BEGIN CATCH
        INSERT INTO @Result (bResult, vchMessage)
        VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spActualizarLoginUsuario]
    @iIdUsuario           INT,
    @vchNuevoPasswordHash VARCHAR(255) = NULL,
    @bDebeCambiarPassword BIT = NULL
AS
/*
** Propósito: Registra último acceso UTC y actualiza opcionalmente el hash de password (auto-migración PBKDF2 o cambio voluntario).
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iIdUsuario INT DEFAULT(0));

    BEGIN TRY
        UPDATE [AMIA].[Usuarios]
        SET dtUltimoAccesoUTC    = SYSUTCDATETIME(),
            vchPasswordHash      = COALESCE(NULLIF(@vchNuevoPasswordHash, ''), vchPasswordHash),
            bDebeCambiarPassword = COALESCE(@bDebeCambiarPassword, bDebeCambiarPassword)
        WHERE iIdUsuario = @iIdUsuario;

        INSERT INTO @Result (bResult, vchMessage, iIdUsuario) VALUES (1, '', @iIdUsuario);
    END TRY
    BEGIN CATCH
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetClientesActivos]
AS
/*
** Propósito: Lista empresas/tenants activos para selector de contexto de SuperAdmin.
*/
BEGIN
    SET NOCOUNT ON;
    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        iIdCliente,
        vchNombreComercial,
        vchZonaHoraria,
        bUsaConectorHandy,
        bActivo
    FROM [AMIA].[Clientes] WITH (NOLOCK)
    WHERE bActivo = 1
    ORDER BY iIdCliente;
END
GO

-- =========================================================================================
-- BLOQUE 5: STORED PROCEDURES DE CONFIGURACIÓN, MONITOR Y BITÁCORA HANDY SYNC
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spGetConfiguracionHandy]
    @iIdCliente INT
AS
/*
** Propósito: Obtiene configuración del conector Handy API v2 de un cliente (crea registro base si no existe).
*/
BEGIN
    SET NOCOUNT ON;

    DECLARE @Result TABLE
    (
        bResult                   BIT DEFAULT(1),
        vchMessage                VARCHAR(500) DEFAULT(''),
        iIdSyncConfiguracion      INT DEFAULT(0),
        iIdCliente                INT DEFAULT(0),
        vchNombreComercial        VARCHAR(150) DEFAULT(''),
        vchProveedor              VARCHAR(30) DEFAULT('HANDY_V2'),
        vchBaseUrlHandy           VARCHAR(250) DEFAULT('https://hub.handy.la/api/v2'),
        nvchApiTokenCifrado       NVARCHAR(1000) NULL,
        vchTokenMask              VARCHAR(32) NULL,
        bTieneTokenConfigurado    BIT DEFAULT(0),
        bSyncAutomaticoActivo     BIT DEFAULT(0),
        iIntervaloMinutos         INT DEFAULT(30),
        iVentanaDiasDeslizante    INT DEFAULT(7),
        iMaxReqPorMinuto          INT DEFAULT(300),
        bModoDemoActivo           BIT DEFAULT(0),
        bConexionValidada         BIT DEFAULT(0),
        dtUltimaPruebaConexionUTC DATETIME2(0) NULL,
        iUltimoRateLimitRestante  INT NULL,
        nvchUltimoMensajePrueba   NVARCHAR(400) NULL,
        dtActualizacionUTC        DATETIME2(0) NULL
    );

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2')
        BEGIN
            INSERT INTO [AMIA].[SyncConfiguracionConector] (iIdCliente, vchProveedor)
            VALUES (@iIdCliente, 'HANDY_V2');
        END

        INSERT INTO @Result (
            iIdSyncConfiguracion, iIdCliente, vchNombreComercial, vchProveedor, vchBaseUrlHandy,
            nvchApiTokenCifrado, vchTokenMask, bTieneTokenConfigurado, bSyncAutomaticoActivo,
            iIntervaloMinutos, iVentanaDiasDeslizante, iMaxReqPorMinuto, bModoDemoActivo,
            bConexionValidada, dtUltimaPruebaConexionUTC, iUltimoRateLimitRestante,
            nvchUltimoMensajePrueba, dtActualizacionUTC
        )
        SELECT TOP 1
            cfg.iIdSyncConfiguracion,
            cfg.iIdCliente,
            cli.vchNombreComercial,
            cfg.vchProveedor,
            cfg.vchBaseUrlHandy,
            cfg.nvchApiTokenCifrado,
            cfg.vchTokenMask,
            CASE WHEN NULLIF(LTRIM(RTRIM(cfg.nvchApiTokenCifrado)), N'') IS NOT NULL THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END,
            cfg.bSyncAutomaticoActivo,
            cfg.iIntervaloMinutos,
            cfg.iVentanaDiasDeslizante,
            cfg.iMaxReqPorMinuto,
            cfg.bModoDemoActivo,
            cfg.bConexionValidada,
            cfg.dtUltimaPruebaConexionUTC,
            cfg.iUltimoRateLimitRestante,
            cfg.nvchUltimoMensajePrueba,
            cfg.dtActualizacionUTC
        FROM [AMIA].[SyncConfiguracionConector] cfg WITH (NOLOCK)
        INNER JOIN [AMIA].[Clientes] cli WITH (NOLOCK) ON cli.iIdCliente = cfg.iIdCliente
        WHERE cfg.iIdCliente = @iIdCliente
          AND cfg.vchProveedor = 'HANDY_V2';
    END TRY
    BEGIN CATCH
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetEstadoSyncCliente]
    @iIdCliente INT
AS
/*
** Propósito: Devuelve el estado actual de las 5 entidades sincronizadas en AMIA.SyncEstadoConector.
*/
BEGIN
    SET NOCOUNT ON;

    ;WITH Entidades AS (
        SELECT 'USER' AS vchEntidad, 1 AS iOrden UNION ALL
        SELECT 'PRODUCT', 2 UNION ALL
        SELECT 'CUSTOMER', 3 UNION ALL
        SELECT 'ROUTE_CLOSED', 4 UNION ALL
        SELECT 'ROUTE_OPEN', 5
    )
    INSERT INTO [AMIA].[SyncEstadoConector] (iIdCliente, vchProveedor, vchEntidad, vchUltimoEstatus, nvchUltimoMensaje)
    SELECT @iIdCliente, 'HANDY_V2', e.vchEntidad, 'PENDIENTE', N'Sin sincronización previa.'
    FROM Entidades e
    WHERE NOT EXISTS (
        SELECT 1 FROM [AMIA].[SyncEstadoConector] s
        WHERE s.iIdCliente = @iIdCliente AND s.vchProveedor = 'HANDY_V2' AND s.vchEntidad = e.vchEntidad
    );

    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        s.iIdSyncEstado,
        s.iIdCliente,
        s.vchProveedor,
        s.vchEntidad,
        s.dtUltimaMarcaAguaUTC,
        s.iUltimaPaginaProcesada,
        s.vchUltimoEstatus,
        s.dtUltimaEjecucionUTC,
        ISNULL(s.nvchUltimoMensaje, N'') AS nvchUltimoMensaje
    FROM [AMIA].[SyncEstadoConector] s WITH (NOLOCK)
    WHERE s.iIdCliente = @iIdCliente
      AND s.vchProveedor = 'HANDY_V2'
    ORDER BY CASE s.vchEntidad
        WHEN 'USER' THEN 1
        WHEN 'PRODUCT' THEN 2
        WHEN 'CUSTOMER' THEN 3
        WHEN 'ROUTE_CLOSED' THEN 4
        WHEN 'ROUTE_OPEN' THEN 5
        ELSE 99 END;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spSaveConfiguracionHandy]
    @iIdCliente             INT,
    @vchBaseUrlHandy        VARCHAR(250),
    @nvchApiTokenCifrado    NVARCHAR(1000) = NULL,
    @vchTokenMask           VARCHAR(32) = NULL,
    @bConservarTokenActual  BIT = 0,
    @bSyncAutomaticoActivo  BIT = 0,
    @iIntervaloMinutos      INT = 30,
    @iVentanaDiasDeslizante INT = 7,
    @iMaxReqPorMinuto       INT = 300
AS
/*
** Propósito: Guarda la configuración del conector Handy API v2. Conserva token cifrado si @bConservarTokenActual = 1.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iIdSyncConfiguracion INT DEFAULT(0));

    BEGIN TRY
        IF @iIntervaloMinutos < 5 OR @iIntervaloMinutos > 1440
        BEGIN
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'El intervalo de sincronización debe estar entre 5 y 1440 minutos.');
            SELECT * FROM @Result; RETURN;
        END

        IF @iVentanaDiasDeslizante < 1 OR @iVentanaDiasDeslizante > 30
        BEGIN
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'La ventana deslizante debe estar entre 1 y 30 días.');
            SELECT * FROM @Result; RETURN;
        END

        IF @iMaxReqPorMinuto < 10 OR @iMaxReqPorMinuto > 450
        BEGIN
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'El límite preventivo debe estar entre 10 y 450 req/min (límite oficial Handy: 500).');
            SELECT * FROM @Result; RETURN;
        END

        BEGIN TRANSACTION;

        IF EXISTS (SELECT 1 FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2')
        BEGIN
            UPDATE [AMIA].[SyncConfiguracionConector]
            SET vchBaseUrlHandy        = ISNULL(NULLIF(LTRIM(RTRIM(@vchBaseUrlHandy)), ''), 'https://hub.handy.la/api/v2'),
                nvchApiTokenCifrado    = CASE WHEN @bConservarTokenActual = 1 THEN nvchApiTokenCifrado ELSE @nvchApiTokenCifrado END,
                vchTokenMask           = CASE WHEN @bConservarTokenActual = 1 THEN vchTokenMask ELSE @vchTokenMask END,
                bConexionValidada      = CASE WHEN @bConservarTokenActual = 1 THEN bConexionValidada ELSE 0 END,
                bSyncAutomaticoActivo  = @bSyncAutomaticoActivo,
                iIntervaloMinutos      = @iIntervaloMinutos,
                iVentanaDiasDeslizante = @iVentanaDiasDeslizante,
                iMaxReqPorMinuto       = @iMaxReqPorMinuto,
                dtActualizacionUTC     = SYSUTCDATETIME()
            WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';
        END
        ELSE
        BEGIN
            INSERT INTO [AMIA].[SyncConfiguracionConector]
            (
                iIdCliente, vchProveedor, vchBaseUrlHandy, nvchApiTokenCifrado, vchTokenMask,
                bSyncAutomaticoActivo, iIntervaloMinutos, iVentanaDiasDeslizante, iMaxReqPorMinuto
            )
            VALUES
            (
                @iIdCliente, 'HANDY_V2',
                ISNULL(NULLIF(LTRIM(RTRIM(@vchBaseUrlHandy)), ''), 'https://hub.handy.la/api/v2'),
                @nvchApiTokenCifrado, @vchTokenMask,
                @bSyncAutomaticoActivo, @iIntervaloMinutos, @iVentanaDiasDeslizante, @iMaxReqPorMinuto
            );
        END

        DECLARE @iIdCfg INT = (SELECT iIdSyncConfiguracion FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2');
        COMMIT TRANSACTION;

        INSERT INTO @Result (bResult, vchMessage, iIdSyncConfiguracion)
        VALUES (1, 'Configuración de Handy API v2 guardada correctamente.', @iIdCfg);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spActualizarResultadoPruebaHandy]
    @iIdCliente               INT,
    @bConexionValidada        BIT,
    @iUltimoRateLimitRestante INT = NULL,
    @nvchUltimoMensajePrueba  NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''));

    UPDATE [AMIA].[SyncConfiguracionConector]
    SET bConexionValidada         = @bConexionValidada,
        dtUltimaPruebaConexionUTC = SYSUTCDATETIME(),
        iUltimoRateLimitRestante  = @iUltimoRateLimitRestante,
        nvchUltimoMensajePrueba   = @nvchUltimoMensajePrueba,
        dtActualizacionUTC        = SYSUTCDATETIME()
    WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

    INSERT INTO @Result (bResult, vchMessage) VALUES (1, '');
    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetClientesSyncAutomatico]
AS
/*
** Propósito: Devuelve los clientes elegibles para el ciclo automático del HandyV2SyncHostedService.
*/
BEGIN
    SET NOCOUNT ON;
    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        cfg.iIdCliente,
        cli.vchNombreComercial,
        cfg.vchBaseUrlHandy,
        cfg.nvchApiTokenCifrado,
        cfg.iIntervaloMinutos,
        cfg.iVentanaDiasDeslizante,
        cfg.iMaxReqPorMinuto,
        (SELECT MAX(s.dtUltimaEjecucionUTC) FROM [AMIA].[SyncEstadoConector] s WITH (NOLOCK) WHERE s.iIdCliente = cfg.iIdCliente AND s.vchProveedor = 'HANDY_V2') AS dtUltimaEjecucionGlobalUTC
    FROM [AMIA].[SyncConfiguracionConector] cfg WITH (NOLOCK)
    INNER JOIN [AMIA].[Clientes] cli WITH (NOLOCK) ON cli.iIdCliente = cfg.iIdCliente
    WHERE cli.bActivo = 1
      AND cli.bUsaConectorHandy = 1
      AND cfg.vchProveedor = 'HANDY_V2'
      AND cfg.bSyncAutomaticoActivo = 1
      AND NULLIF(LTRIM(RTRIM(cfg.nvchApiTokenCifrado)), N'') IS NOT NULL;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spActualizarEstadoEntidadSync]
    @iIdCliente             INT,
    @vchEntidad             VARCHAR(40),
    @dtUltimaMarcaAguaUTC   DATETIME2(0) = NULL,
    @iUltimaPaginaProcesada INT = 0,
    @vchUltimoEstatus       VARCHAR(30),
    @nvchUltimoMensaje      NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''));

    MERGE [AMIA].[SyncEstadoConector] AS T
    USING (SELECT @iIdCliente AS iIdCliente, 'HANDY_V2' AS vchProveedor, @vchEntidad AS vchEntidad) AS S
       ON T.iIdCliente = S.iIdCliente AND T.vchProveedor = S.vchProveedor AND T.vchEntidad = S.vchEntidad
    WHEN MATCHED THEN
        UPDATE SET
            dtUltimaMarcaAguaUTC   = COALESCE(@dtUltimaMarcaAguaUTC, T.dtUltimaMarcaAguaUTC),
            iUltimaPaginaProcesada = @iUltimaPaginaProcesada,
            vchUltimoEstatus       = @vchUltimoEstatus,
            dtUltimaEjecucionUTC   = SYSUTCDATETIME(),
            nvchUltimoMensaje      = @nvchUltimoMensaje
    WHEN NOT MATCHED THEN
        INSERT (iIdCliente, vchProveedor, vchEntidad, dtUltimaMarcaAguaUTC, iUltimaPaginaProcesada, vchUltimoEstatus, dtUltimaEjecucionUTC, nvchUltimoMensaje)
        VALUES (@iIdCliente, 'HANDY_V2', @vchEntidad, @dtUltimaMarcaAguaUTC, @iUltimaPaginaProcesada, @vchUltimoEstatus, SYSUTCDATETIME(), @nvchUltimoMensaje);

    INSERT INTO @Result (bResult, vchMessage) VALUES (1, '');
    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spRegistrarBitacoraSync]
    @iIdCliente              INT,
    @vchEntidad              VARCHAR(40),
    @vchOrigenEjecucion      VARCHAR(20),
    @dtInicioUTC             DATETIME2(0),
    @dtFinUTC                DATETIME2(0),
    @iRegistrosRecibidos     INT,
    @iRegistrosUpsert        INT,
    @iRegistrosOmitidosHash  INT,
    @iReintentosRateLimit429 INT,
    @iDuracionMs             INT,
    @bExito                  BIT,
    @nvchDetalleError        NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), biIdSyncLote BIGINT DEFAULT(0));

    INSERT INTO [AMIA].[SyncBitacoraLote]
    (
        iIdCliente, vchEntidad, vchOrigenEjecucion, dtInicioUTC, dtFinUTC,
        iRegistrosRecibidos, iRegistrosUpsert, iRegistrosOmitidosHash,
        iReintentosRateLimit429, iDuracionMs, bExito, nvchDetalleError
    )
    VALUES
    (
        @iIdCliente, @vchEntidad, ISNULL(NULLIF(@vchOrigenEjecucion, ''), 'WORKER'), @dtInicioUTC, @dtFinUTC,
        @iRegistrosRecibidos, @iRegistrosUpsert, @iRegistrosOmitidosHash,
        @iReintentosRateLimit429, @iDuracionMs, @bExito, @nvchDetalleError
    );

    INSERT INTO @Result (bResult, vchMessage, biIdSyncLote) VALUES (1, '', SCOPE_IDENTITY());
    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetBitacoraSync]
    @iIdCliente  INT,
    @vchEntidad  VARCHAR(40) = '',
    @iTop        INT = 50
AS
BEGIN
    SET NOCOUNT ON;
    SET @iTop = CASE WHEN @iTop <= 0 OR @iTop > 200 THEN 50 ELSE @iTop END;

    SELECT TOP (@iTop)
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        biIdSyncLote,
        iIdCliente,
        vchEntidad,
        vchOrigenEjecucion,
        dtInicioUTC,
        dtFinUTC,
        iRegistrosRecibidos,
        iRegistrosUpsert,
        iRegistrosOmitidosHash,
        iReintentosRateLimit429,
        iDuracionMs,
        bExito,
        ISNULL(nvchDetalleError, N'') AS nvchDetalleError
    FROM [AMIA].[SyncBitacoraLote] WITH (NOLOCK)
    WHERE iIdCliente = @iIdCliente
      AND (@vchEntidad = '' OR vchEntidad = @vchEntidad)
    ORDER BY dtInicioUTC DESC, biIdSyncLote DESC;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetResumenOperativoSync]
    @iIdCliente INT
AS
/*
** Propósito: KPIs rápidos de inventario operativo cargado (Handy + Demo) para validar el panel administrativo.
*/
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        (SELECT COUNT(1) FROM [AMIA].[CatChoferes]     WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalChoferes,
        (SELECT COUNT(1) FROM [AMIA].[CatProductos]    WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalProductos,
        (SELECT COUNT(1) FROM [AMIA].[CatRutas]        WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalRutas,
        (SELECT COUNT(1) FROM [AMIA].[CatClientesRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalClientesRuta,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente) AS iTotalLiquidaciones,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'DEMO') AS iLiquidacionesDemo,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'HANDY') AS iLiquidacionesHandy,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND vchEstatusRuta = 'ABIERTA') AS iRutasAbiertasAlerta,
        ISNULL((SELECT SUM(dcTotalVentaBruta) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente), 0) AS dcVentaBrutaAcumulada,
        ISNULL((SELECT SUM(dcTotalMermaCosto) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente), 0) AS dcMermaCostoAcumulada,
        (SELECT MIN(dtFechaOperativaLocal) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente) AS dtPrimeraFechaDatos,
        (SELECT MAX(dtFechaOperativaLocal) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente) AS dtUltimaFechaDatos,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionDetalle] d WITH (NOLOCK)
            INNER JOIN [AMIA].[OpeLiquidacionRuta] r WITH (NOLOCK) ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
            WHERE r.iIdCliente = @iIdCliente AND d.bAlertaRiesgoCadenaFrio = 1) AS iAlertasCadenaFrio,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionDetalle] d WITH (NOLOCK)
            INNER JOIN [AMIA].[OpeLiquidacionRuta] r WITH (NOLOCK) ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
            WHERE r.iIdCliente = @iIdCliente AND d.bQuiebreStockTemprano = 1) AS iEventosQuiebreStock;
END
GO

-- =========================================================================================
-- BLOQUE 6: STORED PROCEDURES DE UPSERT MASIVO E IDEMPOTENCIA HASH (HANDY API v2)
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spUpsertChoferesHandy]
    @iIdCliente INT,
    @Items      [AMIA].[DTChoferHandy] READONLY
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iRegistrosUpsert INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;
        MERGE [AMIA].[CatChoferes] AS T
        USING @Items AS S
           ON T.iIdCliente = @iIdCliente AND T.biIdHandyUsuario = S.biIdHandyUsuario
        WHEN MATCHED THEN
            UPDATE SET
                nvchNombreCompleto  = S.nvchNombreCompleto,
                vchEmail            = S.vchEmail,
                vchTelefonoWhatsApp = COALESCE(S.vchTelefonoWhatsApp, T.vchTelefonoWhatsApp),
                vchRolOperativo     = S.vchRolOperativo,
                bActivo             = S.bActivo
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, biIdHandyUsuario, nvchNombreCompleto, vchEmail, vchTelefonoWhatsApp, vchRolOperativo, bActivo)
            VALUES (@iIdCliente, S.biIdHandyUsuario, S.nvchNombreCompleto, S.vchEmail, S.vchTelefonoWhatsApp, S.vchRolOperativo, S.bActivo);

        DECLARE @iRows INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iRegistrosUpsert) VALUES (1, '', @iRows);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spUpsertProductosHandy]
    @iIdCliente INT,
    @Items      [AMIA].[DTProductoHandy] READONLY
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iRegistrosUpsert INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;
        MERGE [AMIA].[CatProductos] AS T
        USING @Items AS S
           ON T.iIdCliente = @iIdCliente AND T.biIdHandyExterno = S.biIdHandyExterno
        WHEN MATCHED THEN
            UPDATE SET
                vchCodigoSku         = S.vchCodigoSku,
                vchCodigoBarras      = COALESCE(S.vchCodigoBarras, T.vchCodigoBarras),
                nvchNombre           = S.nvchNombre,
                vchFamiliaSabor      = S.vchFamiliaSabor,
                iPresentacionMl      = S.iPresentacionMl,
                bContieneBaseLactea  = S.bContieneBaseLactea,
                dcPrecioBaseVenta    = S.dcPrecioBaseVenta,
                dcCostoProduccionEst = CASE WHEN T.dcCostoProduccionEst > 0 THEN T.dcCostoProduccionEst ELSE S.dcCostoProduccionEst END,
                bActivo              = S.bActivo,
                dtActualizacionUTC   = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, biIdHandyExterno, vchCodigoSku, vchCodigoBarras, nvchNombre, vchFamiliaSabor, iPresentacionMl, bContieneBaseLactea, iDiasVidaAnaquel, dcCostoProduccionEst, dcPrecioBaseVenta, bActivo, dtActualizacionUTC)
            VALUES (@iIdCliente, S.biIdHandyExterno, S.vchCodigoSku, S.vchCodigoBarras, S.nvchNombre, S.vchFamiliaSabor, S.iPresentacionMl, S.bContieneBaseLactea, S.iDiasVidaAnaquel, S.dcCostoProduccionEst, S.dcPrecioBaseVenta, S.bActivo, SYSUTCDATETIME());

        DECLARE @iRows INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iRegistrosUpsert) VALUES (1, '', @iRows);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spUpsertClientesRutaHandy]
    @iIdCliente INT,
    @Items      [AMIA].[DTClienteRutaHandy] READONLY
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iRegistrosUpsert INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Auto-crear rutas detectadas por vchCodigoZonaHandy si aún no existen
        INSERT INTO [AMIA].[CatRutas] (iIdCliente, vchCodigoZonaHandy, nvchNombreRuta, nvchMunicipioBase)
        SELECT DISTINCT @iIdCliente, S.vchCodigoZonaHandy, CONCAT(N'Ruta ', S.vchCodigoZonaHandy), ISNULL(NULLIF(S.nvchMunicipio, N''), N'Santiago Papasquiaro')
        FROM @Items S
        WHERE NULLIF(LTRIM(RTRIM(S.vchCodigoZonaHandy)), '') IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM [AMIA].[CatRutas] r
              WHERE r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy = S.vchCodigoZonaHandy
          );

        MERGE [AMIA].[CatClientesRuta] AS T
        USING (
            SELECT S.*, r.iIdRuta AS iIdRutaResuelta
            FROM @Items S
            LEFT JOIN [AMIA].[CatRutas] r
              ON r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy = S.vchCodigoZonaHandy
        ) AS Src
           ON T.iIdCliente = @iIdCliente AND T.biIdHandyCustomer = Src.biIdHandyCustomer
        WHEN MATCHED THEN
            UPDATE SET
                vchCodigoCliente  = COALESCE(Src.vchCodigoCliente, T.vchCodigoCliente),
                nvchNombreNegocio = Src.nvchNombreNegocio,
                vchCanalComercial = Src.vchCanalComercial,
                nvchMunicipio     = COALESCE(Src.nvchMunicipio, T.nvchMunicipio),
                dcLatitud         = COALESCE(Src.dcLatitud, T.dcLatitud),
                dcLongitud        = COALESCE(Src.dcLongitud, T.dcLongitud),
                iIdRutaAsignada   = COALESCE(Src.iIdRutaResuelta, T.iIdRutaAsignada),
                bActivo           = Src.bActivo
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, biIdHandyCustomer, vchCodigoCliente, nvchNombreNegocio, vchCanalComercial, nvchMunicipio, dcLatitud, dcLongitud, iIdRutaAsignada, bTieneRefrigeradorPropio, bActivo)
            VALUES (@iIdCliente, Src.biIdHandyCustomer, Src.vchCodigoCliente, Src.nvchNombreNegocio, Src.vchCanalComercial, Src.nvchMunicipio, Src.dcLatitud, Src.dcLongitud, Src.iIdRutaResuelta, Src.bTieneRefrigeradorPropio, Src.bActivo);

        DECLARE @iRows INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iRegistrosUpsert) VALUES (1, '', @iRows);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spSaveLiquidacionRutaHandy]
    @iIdCliente            INT,
    @biIdHandyRoute        BIGINT,
    @vchCodigoZonaHandy    VARCHAR(60),
    @nvchNombreRuta        NVARCHAR(140),
    @biIdHandyUsuario      BIGINT = NULL,
    @dtFechaOperativaLocal DATETIME,
    @dtAperturaUTC         DATETIME = NULL,
    @dtCierreUTC           DATETIME = NULL,
    @vchEstatusRuta        VARCHAR(25),
    @dcTotalVentaBruta     DECIMAL(14,2),
    @dcTotalDevolucionSana DECIMAL(14,2),
    @dcTotalMermaCosto     DECIMAL(14,2),
    @vchHashPayload        CHAR(64),
    @Detalles              [AMIA].[DTLiquidacionDetalleHandy] READONLY
AS
/*
** Propósito: Upsert atómico e idempotente por SHA-256 (vchHashPayload) de cabecera y detalle de ruta Handy.
**            Si la ruta ya existe con el mismo hash, retorna bOmitidoPorHash = 1 sin reescribir detalle.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE
    (
        bResult             BIT DEFAULT(1),
        vchMessage          VARCHAR(500) DEFAULT(''),
        biIdLiquidacionRuta BIGINT DEFAULT(0),
        bOmitidoPorHash     BIT DEFAULT(0)
    );

    BEGIN TRY
        DECLARE @biExistente BIGINT, @vchHashActual CHAR(64);
        SELECT @biExistente = biIdLiquidacionRuta, @vchHashActual = vchHashPayload
        FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK)
        WHERE iIdCliente = @iIdCliente AND biIdHandyRoute = @biIdHandyRoute;

        IF @biExistente IS NOT NULL AND @vchHashActual = @vchHashPayload
        BEGIN
            INSERT INTO @Result (bResult, vchMessage, biIdLiquidacionRuta, bOmitidoPorHash)
            VALUES (1, 'Sin cambios (hash SHA-256 idéntico).', @biExistente, 1);
            SELECT * FROM @Result; RETURN;
        END

        BEGIN TRANSACTION;

        -- Resolver o crear ruta canónica
        DECLARE @iIdRuta INT = (SELECT TOP 1 iIdRuta FROM [AMIA].[CatRutas] WHERE iIdCliente = @iIdCliente AND vchCodigoZonaHandy = @vchCodigoZonaHandy);
        IF @iIdRuta IS NULL
        BEGIN
            INSERT INTO [AMIA].[CatRutas] (iIdCliente, vchCodigoZonaHandy, nvchNombreRuta)
            VALUES (@iIdCliente, ISNULL(NULLIF(@vchCodigoZonaHandy, ''), CONCAT('HANDY-RUTA-', @biIdHandyRoute)), ISNULL(NULLIF(@nvchNombreRuta, N''), CONCAT(N'Ruta Handy ', @biIdHandyRoute)));
            SET @iIdRuta = SCOPE_IDENTITY();
        END

        -- Resolver chofer si viene mapeado
        DECLARE @iIdChofer INT = NULL;
        IF @biIdHandyUsuario IS NOT NULL
            SELECT TOP 1 @iIdChofer = iIdChofer FROM [AMIA].[CatChoferes] WHERE iIdCliente = @iIdCliente AND biIdHandyUsuario = @biIdHandyUsuario;

        IF @biExistente IS NULL
        BEGIN
            INSERT INTO [AMIA].[OpeLiquidacionRuta]
            (
                iIdCliente, biIdHandyRoute, vchOrigenDatos, iIdRuta, iIdChofer,
                dtFechaOperativaLocal, dtAperturaUTC, dtCierreUTC, vchEstatusRuta,
                dcTotalVentaBruta, dcTotalDevolucionSana, dcTotalMermaCosto, vchHashPayload, dtSincronizacionUTC
            )
            VALUES
            (
                @iIdCliente, @biIdHandyRoute, 'HANDY', @iIdRuta, @iIdChofer,
                CAST(@dtFechaOperativaLocal AS DATE), @dtAperturaUTC, @dtCierreUTC, @vchEstatusRuta,
                @dcTotalVentaBruta, @dcTotalDevolucionSana, @dcTotalMermaCosto, @vchHashPayload, SYSUTCDATETIME()
            );
            SET @biExistente = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE [AMIA].[OpeLiquidacionRuta]
            SET iIdRuta               = @iIdRuta,
                iIdChofer             = COALESCE(@iIdChofer, iIdChofer),
                dtFechaOperativaLocal = CAST(@dtFechaOperativaLocal AS DATE),
                dtAperturaUTC         = COALESCE(@dtAperturaUTC, dtAperturaUTC),
                dtCierreUTC           = COALESCE(@dtCierreUTC, dtCierreUTC),
                vchEstatusRuta        = @vchEstatusRuta,
                dcTotalVentaBruta     = @dcTotalVentaBruta,
                dcTotalDevolucionSana = @dcTotalDevolucionSana,
                dcTotalMermaCosto     = @dcTotalMermaCosto,
                vchHashPayload        = @vchHashPayload,
                dtSincronizacionUTC   = SYSUTCDATETIME()
            WHERE biIdLiquidacionRuta = @biExistente;

            DELETE FROM [AMIA].[OpeLiquidacionDetalle] WHERE biIdLiquidacionRuta = @biExistente;
        END

        -- Asegurar existencia de productos faltantes antes de insertar detalle
        INSERT INTO [AMIA].[CatProductos] (iIdCliente, biIdHandyExterno, vchCodigoSku, nvchNombre)
        SELECT DISTINCT @iIdCliente, d.biIdHandyProducto,
               ISNULL(NULLIF(d.vchCodigoSkuFallback, ''), CONCAT('HDY-', d.biIdHandyProducto)),
               ISNULL(NULLIF(d.nvchNombreProductoFallback, N''), CONCAT(N'Producto Handy #', d.biIdHandyProducto))
        FROM @Detalles d
        WHERE NOT EXISTS (
            SELECT 1 FROM [AMIA].[CatProductos] p
            WHERE p.iIdCliente = @iIdCliente AND p.biIdHandyExterno = d.biIdHandyProducto
        );

        INSERT INTO [AMIA].[OpeLiquidacionDetalle]
        (
            biIdLiquidacionRuta, iIdProducto, dcCantidadCargada, dcCantidadVendida,
            dcCantidadDevueltaAlmacen, dcCantidadMermaDeclarada, dcMontoVenta,
            dcMontoMermaCosto, bQuiebreStockTemprano, bAlertaRiesgoCadenaFrio
        )
        SELECT
            @biExistente, p.iIdProducto,
            SUM(d.dcCantidadCargada), SUM(d.dcCantidadVendida),
            SUM(d.dcCantidadDevueltaAlmacen), SUM(d.dcCantidadMermaDeclarada),
            SUM(d.dcMontoVenta), SUM(d.dcMontoMermaCosto),
            MAX(CAST(d.bQuiebreStockTemprano AS INT)),
            MAX(CAST(d.bAlertaRiesgoCadenaFrio AS INT))
        FROM @Detalles d
        INNER JOIN [AMIA].[CatProductos] p
           ON p.iIdCliente = @iIdCliente AND p.biIdHandyExterno = d.biIdHandyProducto
        GROUP BY p.iIdProducto;

        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, biIdLiquidacionRuta, bOmitidoPorHash)
        VALUES (1, '', @biExistente, 0);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

-- =========================================================================================
-- BLOQUE 7: SIMULADOR DEMO 12 MESES AGUAS EL MIRADOR (SET-BASED, IDEMPOTENTE, <2s)
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spLimpiarHistorialDemoMirador]
    @iIdCliente INT
AS
/*
** Propósito: Elimina únicamente los datos sintéticos vchOrigenDatos = 'DEMO' sin tocar datos reales 'HANDY' ni 'NATIVO'.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iLiquidacionesEliminadas INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE d
        FROM [AMIA].[OpeLiquidacionDetalle] d
        INNER JOIN [AMIA].[OpeLiquidacionRuta] r ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
        WHERE r.iIdCliente = @iIdCliente AND r.vchOrigenDatos = 'DEMO';

        DELETE FROM [AMIA].[OpeLiquidacionRuta]
        WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'DEMO';
        DECLARE @iElim INT = @@ROWCOUNT;

        -- Desactivar marca de modo demo en configuración
        UPDATE [AMIA].[SyncConfiguracionConector]
        SET bModoDemoActivo = 0, dtActualizacionUTC = SYSUTCDATETIME()
        WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iLiquidacionesEliminadas)
        VALUES (1, CONCAT('Datos Demo eliminados correctamente (', @iElim, ' liquidaciones). Sistema listo para Handy real.'), @iElim);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spSeedHistorialDemoMirador]
    @iIdCliente        INT,
    @iMesesAtras       INT = 12,
    @bSobrescribirDemo BIT = 1
AS
/*
** Propósito: Pobla 12 meses realistas de Aguas Frescas El Mirador (Durango):
**   - 8 SKUs (Horchata, Jamaica, Limón con chía, Rompope en 500 ml y 1 L)
**   - 5 Choferes y 5 Rutas reales de Durango (Santiago Papasquiaro, Nuevo Ideal, Tepehuanes, Canatlán)
**   - 25 Clientes (Misceláneas, Restaurantes, Eventos)
**   - 365 días de clima sintético coherente + liquidaciones con estacionalidad verano/invierno,
**     picos de quincena, mermas reales, quiebres de stock y alertas de cadena de frío.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @dtIni DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Result TABLE
    (
        bResult              BIT DEFAULT(1),
        vchMessage           VARCHAR(500) DEFAULT(''),
        iProductosCreados    INT DEFAULT(0),
        iRutasCreadas        INT DEFAULT(0),
        iClientesCreados     INT DEFAULT(0),
        iLiquidacionesCreadas INT DEFAULT(0),
        iDetallesCreados     INT DEFAULT(0)
    );

    BEGIN TRY
        IF @iMesesAtras < 1 OR @iMesesAtras > 24 SET @iMesesAtras = 12;

        BEGIN TRANSACTION;

        IF @bSobrescribirDemo = 1
        BEGIN
            DELETE d
            FROM [AMIA].[OpeLiquidacionDetalle] d
            INNER JOIN [AMIA].[OpeLiquidacionRuta] r ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
            WHERE r.iIdCliente = @iIdCliente AND r.vchOrigenDatos = 'DEMO';

            DELETE FROM [AMIA].[OpeLiquidacionRuta]
            WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'DEMO';
        END

        -- 1) 8 SKUs Aguas Frescas El Mirador (500 ml y 1 L)
        DECLARE @ProductosSeed TABLE (
            vchCodigoSku VARCHAR(50), nvchNombre NVARCHAR(160), vchFamiliaSabor VARCHAR(40),
            iPresentacionMl INT, bContieneBaseLactea BIT, iDiasVidaAnaquel INT,
            dcCosto DECIMAL(12,2), dcPrecio DECIMAL(12,2), iCargaBase INT
        );
        INSERT INTO @ProductosSeed VALUES
            ('MIR-HOR-500',  N'Agua de Horchata Natural 500 ml',      'HORCHATA',   500,  1, 5,  9.50, 18.00, 48),
            ('MIR-HOR-1000', N'Agua de Horchata Natural 1 L',         'HORCHATA',   1000, 1, 5, 16.00, 32.00, 36),
            ('MIR-JAM-500',  N'Agua de Jamaica Natural 500 ml',       'JAMAICA',    500,  0, 8,  7.50, 16.00, 44),
            ('MIR-JAM-1000', N'Agua de Jamaica Natural 1 L',          'JAMAICA',    1000, 0, 8, 13.00, 28.00, 32),
            ('MIR-LIM-500',  N'Agua de Limón con Chía 500 ml',        'LIMON_CHIA', 500,  0, 6,  8.00, 17.00, 40),
            ('MIR-LIM-1000', N'Agua de Limón con Chía 1 L',           'LIMON_CHIA', 1000, 0, 6, 14.00, 30.00, 28),
            ('MIR-ROM-500',  N'Agua de Rompope Artesanal 500 ml',     'ROMPOPE',    500,  1, 5, 11.50, 22.00, 24),
            ('MIR-ROM-1000', N'Agua de Rompope Artesanal 1 L',        'ROMPOPE',    1000, 1, 5, 19.50, 38.00, 20);

        INSERT INTO [AMIA].[CatProductos] (iIdCliente, vchCodigoSku, vchCodigoBarras, nvchNombre, vchFamiliaSabor, iPresentacionMl, bContieneBaseLactea, iDiasVidaAnaquel, dcCostoProduccionEst, dcPrecioBaseVenta, bActivo)
        SELECT @iIdCliente, s.vchCodigoSku, CONCAT('750900', RIGHT(CONCAT('0000', ROW_NUMBER() OVER (ORDER BY s.vchCodigoSku)), 4)),
               s.nvchNombre, s.vchFamiliaSabor, s.iPresentacionMl, s.bContieneBaseLactea, s.iDiasVidaAnaquel, s.dcCosto, s.dcPrecio, 1
        FROM @ProductosSeed s
        WHERE NOT EXISTS (SELECT 1 FROM [AMIA].[CatProductos] p WHERE p.iIdCliente = @iIdCliente AND p.vchCodigoSku = s.vchCodigoSku);

        -- 2) 5 Choferes y 5 Rutas de Durango
        DECLARE @ChoferesSeed TABLE (vchEmail VARCHAR(150), nvchNombre NVARCHAR(150), vchTel VARCHAR(30), vchZona VARCHAR(60), nvchRuta NVARCHAR(140), nvchMun NVARCHAR(100), dcLat DECIMAL(9,6), dcLon DECIMAL(9,6));
        INSERT INTO @ChoferesSeed VALUES
            ('carlos.mendoza@demo.mirador.mx',  N'Carlos Mendoza Rivera',   '6741001001', 'DEMO-SP-CENTRO', N'Santiago Papasquiaro Centro & Mercado',    N'Santiago Papasquiaro', 25.043900, -105.419200),
            ('luis.corral@demo.mirador.mx',     N'Luis Ángel Corral Díaz',  '6741001002', 'DEMO-SP-PERIF',  N'Santiago Papasquiaro Periferia & Escuelas',N'Santiago Papasquiaro', 25.052100, -105.405800),
            ('javier.quinones@demo.mirador.mx', N'Javier Quiñones Soto',    '6771001003', 'DEMO-NI-CORR',   N'Nuevo Ideal — Corredor Comercial',         N'Nuevo Ideal',          24.885600, -105.075300),
            ('miguel.nevarez@demo.mirador.mx',  N'Miguel Ángel Nevárez',    '6741001004', 'DEMO-TEP-SIER',  N'Tepehuanes & Sierra Alta',                 N'Tepehuanes',           25.339700, -105.724400),
            ('roberto.herrera@demo.mirador.mx', N'Roberto Herrera Castro',  '6771001005', 'DEMO-CAN-DGO',   N'Canatlán — Durango Norte',                 N'Canatlán',             24.525600, -104.776400);

        INSERT INTO [AMIA].[CatChoferes] (iIdCliente, nvchNombreCompleto, vchEmail, vchTelefonoWhatsApp, vchRolOperativo, bActivo)
        SELECT @iIdCliente, c.nvchNombre, c.vchEmail, c.vchTel, 'REPARTIDOR', 1
        FROM @ChoferesSeed c
        WHERE NOT EXISTS (SELECT 1 FROM [AMIA].[CatChoferes] ch WHERE ch.iIdCliente = @iIdCliente AND ch.vchEmail = c.vchEmail);

        INSERT INTO [AMIA].[CatRutas] (iIdCliente, vchCodigoZonaHandy, nvchNombreRuta, nvchMunicipioBase, dcLatitudClima, dcLongitudClima, iIdChoferTitular, bActivo)
        SELECT @iIdCliente, c.vchZona, c.nvchRuta, c.nvchMun, c.dcLat, c.dcLon, ch.iIdChofer, 1
        FROM @ChoferesSeed c
        INNER JOIN [AMIA].[CatChoferes] ch ON ch.iIdCliente = @iIdCliente AND ch.vchEmail = c.vchEmail
        WHERE NOT EXISTS (SELECT 1 FROM [AMIA].[CatRutas] r WHERE r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy = c.vchZona);

        -- 3) 25 Clientes en Ruta (5 por ruta)
        ;WITH Nums AS (SELECT 1 AS n UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5)
        INSERT INTO [AMIA].[CatClientesRuta] (iIdCliente, vchCodigoCliente, nvchNombreNegocio, vchCanalComercial, nvchMunicipio, dcLatitud, dcLongitud, iIdRutaAsignada, bTieneRefrigeradorPropio, bActivo)
        SELECT
            @iIdCliente,
            CONCAT(r.vchCodigoZonaHandy, '-C', n.n),
            CASE n.n
                WHEN 1 THEN CONCAT(N'Abarrotes La Esperanza — ', r.nvchMunicipioBase)
                WHEN 2 THEN CONCAT(N'Miscelánea El Crucero — ', r.nvchMunicipioBase)
                WHEN 3 THEN CONCAT(N'Restaurante Los Portales — ', r.nvchMunicipioBase)
                WHEN 4 THEN CONCAT(N'Lonchería La Sierra — ', r.nvchMunicipioBase)
                ELSE        CONCAT(N'Salón & Eventos Mirador — ', r.nvchMunicipioBase)
            END,
            CASE WHEN n.n IN (1, 2) THEN 'MISCELANEA' WHEN n.n IN (3, 4) THEN 'RESTAURANTE' ELSE 'EVENTO' END,
            r.nvchMunicipioBase,
            r.dcLatitudClima + (n.n * 0.0015),
            r.dcLongitudClima - (n.n * 0.0012),
            r.iIdRuta,
            CASE WHEN n.n = 2 THEN 0 ELSE 1 END,
            1
        FROM [AMIA].[CatRutas] r
        CROSS JOIN Nums n
        WHERE r.iIdCliente = @iIdCliente
          AND r.vchCodigoZonaHandy LIKE 'DEMO-%'
          AND NOT EXISTS (
              SELECT 1 FROM [AMIA].[CatClientesRuta] cr
              WHERE cr.iIdCliente = @iIdCliente AND cr.vchCodigoCliente = CONCAT(r.vchCodigoZonaHandy, '-C', n.n)
          );

        -- 4) Calendario de 12 meses (Lunes a Sábado; excluye domingos)
        DECLARE @dtFin DATE = CAST(DATEADD(DAY, -1, GETDATE()) AS DATE);
        DECLARE @dtInicio DATE = DATEADD(MONTH, -@iMesesAtras, @dtFin);

        ;WITH E1(N) AS (SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1),
              E2(N) AS (SELECT 1 FROM E1 a CROSS JOIN E1 b),
              E3(N) AS (SELECT 1 FROM E2 a CROSS JOIN E1 b),
              Fechas AS (
                  SELECT DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, @dtInicio) AS dtFecha
                  FROM E3
              )
        SELECT dtFecha,
               MONTH(dtFecha) AS iMes,
               DAY(dtFecha)   AS iDia,
               DATEPART(WEEKDAY, dtFecha) AS iDiaSem,
               -- Temperatura máxima estacional Durango (calor May-Jul ~33C, frío Dic-Ene ~13C)
               CAST(CASE
                   WHEN MONTH(dtFecha) IN (5, 6, 7) THEN 31.0 + (ABS(CHECKSUM(dtFecha)) % 6)
                   WHEN MONTH(dtFecha) IN (4, 8, 9) THEN 26.0 + (ABS(CHECKSUM(dtFecha)) % 6)
                   WHEN MONTH(dtFecha) IN (3, 10)   THEN 22.0 + (ABS(CHECKSUM(dtFecha)) % 5)
                   ELSE 12.0 + (ABS(CHECKSUM(dtFecha)) % 7)
               END AS DECIMAL(5,2)) AS dcTempMax
        INTO #CalendarioDemo
        FROM Fechas
        WHERE dtFecha <= @dtFin
          AND ((DATEDIFF(DAY, '19000107', dtFecha) % 7) <> 0); -- Excluir domingo independientemente de DATEFIRST

        -- 4.1 Sembrar clima sintético en OpeClimaPronostico para los municipios de Durango
        MERGE [AMIA].[OpeClimaPronostico] AS T
        USING (
            SELECT DISTINCT r.nvchMunicipioBase AS nvchMunicipioZona, c.dtFecha AS dtFechaPronostico,
                   c.dcTempMax AS dcTempMaxC,
                   CAST(c.dcTempMax - 12.0 AS DECIMAL(5,2)) AS dcTempMinC,
                   CASE WHEN c.iMes IN (7, 8, 9) AND (c.iDia % 3 = 0) THEN 65 ELSE 10 END AS iProbabilidadLluviaPct,
                   CASE
                       WHEN c.dcTempMax >= 31.0 THEN 'CALOR_ALTO'
                       WHEN c.iMes IN (7, 8, 9) AND (c.iDia % 3 = 0) THEN 'LLUVIA'
                       WHEN c.dcTempMax <= 16.0 THEN 'FRENTE_FRIO'
                       ELSE 'TEMPLADO'
                   END AS vchCondicionClima
            FROM #CalendarioDemo c
            CROSS JOIN (SELECT DISTINCT nvchMunicipioBase FROM [AMIA].[CatRutas] WHERE iIdCliente = @iIdCliente AND vchCodigoZonaHandy LIKE 'DEMO-%') r
        ) AS S
           ON T.nvchMunicipioZona = S.nvchMunicipioZona AND T.dtFechaPronostico = S.dtFechaPronostico
        WHEN NOT MATCHED THEN
            INSERT (nvchMunicipioZona, dtFechaPronostico, dcTempMaxC, dcTempMinC, iProbabilidadLluviaPct, vchCondicionClima)
            VALUES (S.nvchMunicipioZona, S.dtFechaPronostico, S.dcTempMaxC, S.dcTempMinC, S.iProbabilidadLluviaPct, S.vchCondicionClima);

        -- 5) Generar Cabeceras de Liquidación (5 rutas x ~312 días hábiles = ~1,560 liquidaciones)
        INSERT INTO [AMIA].[OpeLiquidacionRuta]
        (
            iIdCliente, biIdHandyRoute, vchOrigenDatos, iIdRuta, iIdChofer,
            dtFechaOperativaLocal, dtAperturaUTC, dtCierreUTC, vchEstatusRuta,
            dcTotalVentaBruta, dcTotalDevolucionSana, dcTotalMermaCosto, vchHashPayload, dtSincronizacionUTC
        )
        SELECT
            @iIdCliente,
            NULL,
            'DEMO',
            r.iIdRuta,
            r.iIdChoferTitular,
            c.dtFecha,
            DATEADD(HOUR, 12, CAST(c.dtFecha AS DATETIME2(0))), -- 06:00 AM Durango = 12:00 UTC
            CASE WHEN c.dtFecha = @dtFin AND r.vchCodigoZonaHandy IN ('DEMO-TEP-SIER', 'DEMO-CAN-DGO')
                 THEN NULL
                 ELSE DATEADD(HOUR, 23, CAST(c.dtFecha AS DATETIME2(0))) END,
            CASE WHEN c.dtFecha = @dtFin AND r.vchCodigoZonaHandy IN ('DEMO-TEP-SIER', 'DEMO-CAN-DGO')
                 THEN 'ABIERTA' ELSE 'CERRADA' END,
            0, 0, 0,
            CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT('DEMO|', @iIdCliente, '|', r.iIdRuta, '|', CONVERT(VARCHAR(10), c.dtFecha, 120))), 2),
            SYSUTCDATETIME()
        FROM #CalendarioDemo c
        INNER JOIN [AMIA].[CatRutas] r ON r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy LIKE 'DEMO-%';

        DECLARE @iLiqCreadas INT = @@ROWCOUNT;

        -- 6) Generar Detalles por Sabor con estacionalidad real, quincenas, mermas y alertas
        ;WITH BaseCalc AS (
            SELECT
                lr.biIdLiquidacionRuta,
                p.iIdProducto,
                p.vchFamiliaSabor,
                p.bContieneBaseLactea,
                p.dcCostoProduccionEst,
                p.dcPrecioBaseVenta,
                cal.dcTempMax,
                ps.iCargaBase,
                -- Factor demanda estacional + quincena + variación determinista por ruta/fecha
                CAST(
                    ps.iCargaBase
                    * CASE
                        WHEN p.vchFamiliaSabor IN ('JAMAICA', 'LIMON_CHIA') AND cal.dcTempMax >= 30.0 THEN 1.32
                        WHEN p.vchFamiliaSabor IN ('JAMAICA', 'LIMON_CHIA') AND cal.dcTempMax <= 17.0 THEN 0.66
                        WHEN p.vchFamiliaSabor = 'ROMPOPE' AND cal.iMes IN (11, 12, 1) THEN 1.38
                        WHEN p.vchFamiliaSabor = 'HORCHATA' AND cal.dcTempMax >= 30.0 THEN 1.15
                        ELSE 1.00
                      END
                    * CASE WHEN cal.iDia IN (14, 15, 16, 29, 30, 31) THEN 1.18 ELSE 1.00 END
                    * (0.88 + ((ABS(CHECKSUM(lr.biIdLiquidacionRuta, p.iIdProducto)) % 25) / 100.0))
                AS INT) AS iDemandaReal,
                -- Carga habitual histórica (tiende a sobre-cargar en invierno y quedar corta en olas de calor)
                CAST(ps.iCargaBase * (0.95 + ((ABS(CHECKSUM(lr.iIdRuta, p.iIdProducto, cal.iMes)) % 15) / 100.0)) AS INT) AS iCargada
            FROM [AMIA].[OpeLiquidacionRuta] lr
            INNER JOIN #CalendarioDemo cal ON cal.dtFecha = lr.dtFechaOperativaLocal
            INNER JOIN [AMIA].[CatProductos] p ON p.iIdCliente = @iIdCliente AND p.vchCodigoSku LIKE 'MIR-%'
            INNER JOIN @ProductosSeed ps ON ps.vchCodigoSku = p.vchCodigoSku
            WHERE lr.iIdCliente = @iIdCliente AND lr.vchOrigenDatos = 'DEMO'
        ),
        Movimientos AS (
            SELECT
                biIdLiquidacionRuta,
                iIdProducto,
                bContieneBaseLactea,
                dcCostoProduccionEst,
                dcPrecioBaseVenta,
                dcTempMax,
                CAST(iCargada AS DECIMAL(12,2)) AS dcCargada,
                CAST(CASE WHEN iDemandaReal >= iCargada THEN iCargada ELSE iDemandaReal END AS DECIMAL(12,2)) AS dcVendida,
                CASE WHEN iDemandaReal > iCargada + 2 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS bQuiebre,
                CAST(CASE WHEN iCargada > iDemandaReal THEN iCargada - iDemandaReal ELSE 0 END AS DECIMAL(12,2)) AS dcSobrante
            FROM BaseCalc
        )
        INSERT INTO [AMIA].[OpeLiquidacionDetalle]
        (
            biIdLiquidacionRuta, iIdProducto, dcCantidadCargada, dcCantidadVendida,
            dcCantidadDevueltaAlmacen, dcCantidadMermaDeclarada, dcMontoVenta,
            dcMontoMermaCosto, bQuiebreStockTemprano, bAlertaRiesgoCadenaFrio
        )
        SELECT
            m.biIdLiquidacionRuta,
            m.iIdProducto,
            m.dcCargada,
            m.dcVendida,
            -- Sobrante sano que vuelve a cámara fría vs merma (mayor merma en lácteos con calor >30C)
            CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 THEN FLOOR(m.dcSobrante * 0.25) ELSE FLOOR(m.dcSobrante * 0.55) END,
            CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 THEN CEILING(m.dcSobrante * 0.75) ELSE CEILING(m.dcSobrante * 0.45) END,
            m.dcVendida * m.dcPrecioBaseVenta,
            (CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 THEN CEILING(m.dcSobrante * 0.75) ELSE CEILING(m.dcSobrante * 0.45) END) * m.dcCostoProduccionEst,
            m.bQuiebre,
            CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 AND m.dcSobrante > 0 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END
        FROM Movimientos m;

        DECLARE @iDetCreados INT = @@ROWCOUNT;

        -- 7) Recalcular totales en cabecera OpeLiquidacionRuta
        UPDATE lr
        SET dcTotalVentaBruta     = agg.SumVenta,
            dcTotalDevolucionSana = agg.SumDevSana,
            dcTotalMermaCosto     = agg.SumMermaCosto
        FROM [AMIA].[OpeLiquidacionRuta] lr
        INNER JOIN (
            SELECT d.biIdLiquidacionRuta,
                   SUM(d.dcMontoVenta) AS SumVenta,
                   SUM(d.dcCantidadDevueltaAlmacen * p.dcCostoProduccionEst) AS SumDevSana,
                   SUM(d.dcMontoMermaCosto) AS SumMermaCosto
            FROM [AMIA].[OpeLiquidacionDetalle] d
            INNER JOIN [AMIA].[CatProductos] p ON p.iIdProducto = d.iIdProducto
            GROUP BY d.biIdLiquidacionRuta
        ) agg ON agg.biIdLiquidacionRuta = lr.biIdLiquidacionRuta
        WHERE lr.iIdCliente = @iIdCliente AND lr.vchOrigenDatos = 'DEMO';

        -- 8) Marcar Modo Demo activo y registrar bitácora de auditoría
        UPDATE [AMIA].[SyncConfiguracionConector]
        SET bModoDemoActivo = 1, dtActualizacionUTC = SYSUTCDATETIME()
        WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

        UPDATE [AMIA].[SyncEstadoConector]
        SET dtUltimaMarcaAguaUTC = SYSUTCDATETIME(),
            vchUltimoEstatus     = 'DEMO_CARGADO',
            dtUltimaEjecucionUTC = SYSUTCDATETIME(),
            nvchUltimoMensaje    = CONCAT(N'Simulación 12 meses activa (', @iLiqCreadas, N' liquidaciones, ', @iDetCreados, N' líneas de sabor).')
        WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

        INSERT INTO [AMIA].[SyncBitacoraLote]
        (
            iIdCliente, vchEntidad, vchOrigenEjecucion, dtInicioUTC, dtFinUTC,
            iRegistrosRecibidos, iRegistrosUpsert, iRegistrosOmitidosHash,
            iReintentosRateLimit429, iDuracionMs, bExito, nvchDetalleError
        )
        VALUES
        (
            @iIdCliente, 'DEMO_12_MESES', 'DEMO', @dtIni, SYSUTCDATETIME(),
            @iDetCreados, @iLiqCreadas, 0, 0,
            DATEDIFF(MILLISECOND, @dtIni, SYSUTCDATETIME()), 1, NULL
        );

        DROP TABLE #CalendarioDemo;
        COMMIT TRANSACTION;

        INSERT INTO @Result (bResult, vchMessage, iProductosCreados, iRutasCreadas, iClientesCreados, iLiquidacionesCreadas, iDetallesCreados)
        VALUES (
            1,
            CONCAT('Historial Demo Aguas El Mirador (', @iMesesAtras, ' meses) cargado con éxito: ', @iLiqCreadas, ' liquidaciones y ', @iDetCreados, ' registros de venta/merma.'),
            8, 5, 25, @iLiqCreadas, @iDetCreados
        );
    END TRY
    BEGIN CATCH
        IF OBJECT_ID('tempdb..#CalendarioDemo') IS NOT NULL DROP TABLE #CalendarioDemo;
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO