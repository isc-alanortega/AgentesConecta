-- =========================================================================================
-- PROYECTO: AguasMirador (Departamento Aguas Mirador — Esquema SQL: AMIA)
-- ARCHIVO: 20261203_2255_arquitectura_amia_handy_ia_modulos.sql
-- PROPÓSITO:
--   Arquitectura de Base de Datos Empresarial bajo Metodología Engrama:
--   1) SaaS Multi-Empresa y Cobranza por Módulos (CatModulos, EmpresaModulos, SuscripcionFacturas).
--   2) Anti-Corruption Layer de Sincronización Handy API v2 (SyncEstadoConector, SyncBitacoraLote).
--   3) Modelo Operativo Canónico independiente de Handy (CatProductos, CatChoferes, CatRutas,
--      CatClientesRuta, OpeLiquidacionRuta, OpeLiquidacionDetalle) -> permite apagar Handy en Fase 3.
--   4) Motor IA Anti-Mermas + Clima + Reporte PDF Matutino (OpeClimaPronostico,
--      OpePrediccionCargaRuta, OpeReporteMatutinoLog).
--   5) UDTTs (DT*) y Stored Procedures base (spGet* / spSave* con bResult y vchMessage).
-- NOTA: 100% Idempotente y 100% Read-Only (NO ejecutado por el agente; listo para revisión de Alan).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'AMIA')
    EXEC(N'CREATE SCHEMA [AMIA]');
GO

-- =========================================================================================
-- BLOQUE 1: MULTI-EMPRESA SaaS Y SISTEMA DE COBRANZA POR MÓDULOS
-- =========================================================================================

IF OBJECT_ID(N'[AMIA].[Clientes]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[Clientes]
    (
        iIdCliente               INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_Clientes PRIMARY KEY,
        vchNombreComercial       VARCHAR(150)      NOT NULL,
        vchRfc                   VARCHAR(20)       NULL,
        vchZonaHoraria           VARCHAR(80)       NOT NULL CONSTRAINT DF_AMIA_Cli_TZ DEFAULT ('Central Standard Time (Mexico)'),
        vchHoraReporteMatutino   VARCHAR(5)        NOT NULL CONSTRAINT DF_AMIA_Cli_HoraRep DEFAULT ('05:30'),
        nvchCorreosReporte       NVARCHAR(500)     NOT NULL CONSTRAINT DF_AMIA_Cli_Correos DEFAULT (N'aguasmirador@outlook.com'),
        bUsaConectorHandy        BIT               NOT NULL CONSTRAINT DF_AMIA_Cli_UsaHandy DEFAULT (1),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_AMIA_Cli_Activo DEFAULT (1),
        dtFechaAltaUTC           DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_Cli_Alta DEFAULT (SYSUTCDATETIME())
    );
END
GO

IF OBJECT_ID(N'[AMIA].[CatModulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[CatModulos]
    (
        iIdModulo                INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_CatModulos PRIMARY KEY,
        vchCodigoModulo          VARCHAR(40)       NOT NULL CONSTRAINT UQ_AMIA_CatMod_Codigo UNIQUE,
        nvchNombre               NVARCHAR(120)     NOT NULL,
        nvchDescripcionValor     NVARCHAR(400)     NOT NULL,
        dcPrecioMensualBase      DECIMAL(12,2)     NOT NULL CONSTRAINT DF_AMIA_CatMod_Precio DEFAULT (0),
        iFaseRoadmap             INT               NOT NULL CONSTRAINT DF_AMIA_CatMod_Fase DEFAULT (1),
        bEsCore                  BIT               NOT NULL CONSTRAINT DF_AMIA_CatMod_Core DEFAULT (0),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_AMIA_CatMod_Act DEFAULT (1)
    );
END
GO

IF OBJECT_ID(N'[AMIA].[EmpresaModulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[EmpresaModulos]
    (
        iIdEmpresaModulo         INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_EmpresaModulos PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_EmpMod_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        iIdModulo                INT               NOT NULL CONSTRAINT FK_AMIA_EmpMod_Mod REFERENCES [AMIA].[CatModulos](iIdModulo),
        vchEstadoLicencia        VARCHAR(20)       NOT NULL CONSTRAINT DF_AMIA_EmpMod_Est DEFAULT ('ACTIVA'), -- ACTIVA | PRUEBA | GRACIA | SUSPENDIDA
        dcPrecioMensualAcordado  DECIMAL(12,2)     NOT NULL CONSTRAINT DF_AMIA_EmpMod_Precio DEFAULT (0),
        iLimiteRutasActivas      INT               NOT NULL CONSTRAINT DF_AMIA_EmpMod_Lim DEFAULT (25),
        dtFechaInicioUTC         DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_EmpMod_Ini DEFAULT (SYSUTCDATETIME()),
        dtFechaVencimientoUTC    DATETIME2(0)      NULL,
        CONSTRAINT UQ_AMIA_EmpMod UNIQUE (iIdCliente, iIdModulo)
    );
END
GO

IF OBJECT_ID(N'[AMIA].[SuscripcionFacturas]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[SuscripcionFacturas]
    (
        iIdSuscripcionFactura    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_SuscripcionFacturas PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_SusFac_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        iAnio                    INT               NOT NULL,
        iMes                     INT               NOT NULL,
        dcSubtotal               DECIMAL(12,2)     NOT NULL,
        dcImpuestos              DECIMAL(12,2)     NOT NULL,
        dcTotal                  DECIMAL(12,2)     NOT NULL,
        vchEstatusPago           VARCHAR(20)       NOT NULL CONSTRAINT DF_AMIA_SusFac_Est DEFAULT ('PENDIENTE'), -- PENDIENTE | PAGADO | VENCIDO
        dtFechaLimitePago        DATE              NOT NULL,
        dtFechaPagoUTC           DATETIME2(0)      NULL,
        nvchReferenciaPago       NVARCHAR(150)     NULL
    );
END
GO

-- =========================================================================================
-- BLOQUE 2: CONECTOR ESPEJO HANDY API v2 (https://hub.handy.la/api/v2)
-- =========================================================================================

IF OBJECT_ID(N'[AMIA].[SyncEstadoConector]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[SyncEstadoConector]
    (
        iIdSyncEstado            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_SyncEstado PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_SyncEst_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        vchProveedor             VARCHAR(30)       NOT NULL CONSTRAINT DF_AMIA_SyncEst_Prov DEFAULT ('HANDY_V2'),
        vchEntidad               VARCHAR(40)       NOT NULL, -- USER | PRODUCT | CUSTOMER | ROUTE_CLOSED | ROUTE_OPEN
        nvchApiTokenCifrado      NVARCHAR(500)     NULL,
        dtUltimaMarcaAguaUTC     DATETIME2(0)      NULL,
        iUltimaPaginaProcesada   INT               NOT NULL CONSTRAINT DF_AMIA_SyncEst_Pag DEFAULT (0),
        vchUltimoEstatus         VARCHAR(30)       NOT NULL CONSTRAINT DF_AMIA_SyncEst_Est DEFAULT ('PENDIENTE'),
        dtUltimaEjecucionUTC     DATETIME2(0)      NULL,
        nvchUltimoMensaje        NVARCHAR(400)     NULL,
        CONSTRAINT UQ_AMIA_SyncEst_CliEnt UNIQUE (iIdCliente, vchProveedor, vchEntidad)
    );
END
GO

IF OBJECT_ID(N'[AMIA].[SyncBitacoraLote]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[SyncBitacoraLote]
    (
        biIdSyncLote             BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_SyncBitacora PRIMARY KEY,
        iIdCliente               INT                  NOT NULL CONSTRAINT FK_AMIA_SyncBit_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        vchEntidad               VARCHAR(40)          NOT NULL,
        dtInicioUTC              DATETIME2(0)         NOT NULL CONSTRAINT DF_AMIA_SyncBit_Ini DEFAULT (SYSUTCDATETIME()),
        dtFinUTC                 DATETIME2(0)         NULL,
        iRegistrosRecibidos      INT                  NOT NULL CONSTRAINT DF_AMIA_SyncBit_Rec DEFAULT (0),
        iRegistrosUpsert         INT                  NOT NULL CONSTRAINT DF_AMIA_SyncBit_Ups DEFAULT (0),
        iReintentosRateLimit429  INT                  NOT NULL CONSTRAINT DF_AMIA_SyncBit_429 DEFAULT (0),
        bExito                   BIT                  NOT NULL CONSTRAINT DF_AMIA_SyncBit_Ok DEFAULT (1),
        nvchDetalleError         NVARCHAR(1000)       NULL
    );
END
GO

-- =========================================================================================
-- BLOQUE 3: MODELO OPERATIVO CANÓNICO (DESACOPLADO DE HANDY)
-- =========================================================================================

IF OBJECT_ID(N'[AMIA].[CatProductos]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[CatProductos]
    (
        iIdProducto              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_CatProductos PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_Prod_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        biIdHandyExterno         BIGINT            NULL,
        vchCodigoSku             VARCHAR(50)       NOT NULL,
        vchCodigoBarras          VARCHAR(50)       NULL,
        nvchNombre               NVARCHAR(160)     NOT NULL,
        vchFamiliaSabor          VARCHAR(40)       NOT NULL CONSTRAINT DF_AMIA_Prod_Sabor DEFAULT ('FRUTAL'), -- HORCHATA | JAMAICA | LIMON_CHIA | ROMPOPE | OTRO
        iPresentacionMl          INT               NOT NULL CONSTRAINT DF_AMIA_Prod_Ml DEFAULT (1000),        -- 500 | 1000
        bContieneBaseLactea      BIT               NOT NULL CONSTRAINT DF_AMIA_Prod_Lac DEFAULT (0),          -- Alto riesgo térmico si >30°C
        iDiasVidaAnaquel         INT               NOT NULL CONSTRAINT DF_AMIA_Prod_Vida DEFAULT (7),
        dcCostoProduccionEst     DECIMAL(12,2)     NOT NULL CONSTRAINT DF_AMIA_Prod_Costo DEFAULT (0),
        dcPrecioBaseVenta        DECIMAL(12,2)     NOT NULL CONSTRAINT DF_AMIA_Prod_Precio DEFAULT (0),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_AMIA_Prod_Act DEFAULT (1),
        dtActualizacionUTC       DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_Prod_Upd DEFAULT (SYSUTCDATETIME())
    );
    CREATE UNIQUE INDEX UX_AMIA_CatProductos_Handy ON [AMIA].[CatProductos](iIdCliente, biIdHandyExterno) WHERE biIdHandyExterno IS NOT NULL;
END
GO

IF OBJECT_ID(N'[AMIA].[CatChoferes]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[CatChoferes]
    (
        iIdChofer                INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_CatChoferes PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_Chof_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        biIdHandyUsuario         BIGINT            NULL,
        nvchNombreCompleto       NVARCHAR(150)     NOT NULL,
        vchEmail                 VARCHAR(150)      NULL,
        vchTelefonoWhatsApp      VARCHAR(30)       NULL,
        vchRolOperativo          VARCHAR(30)       NOT NULL CONSTRAINT DF_AMIA_Chof_Rol DEFAULT ('REPARTIDOR'),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_AMIA_Chof_Act DEFAULT (1)
    );
    CREATE UNIQUE INDEX UX_AMIA_CatChoferes_Handy ON [AMIA].[CatChoferes](iIdCliente, biIdHandyUsuario) WHERE biIdHandyUsuario IS NOT NULL;
END
GO

IF OBJECT_ID(N'[AMIA].[CatRutas]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[CatRutas]
    (
        iIdRuta                  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_CatRutas PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_Ruta_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        vchCodigoZonaHandy       VARCHAR(60)       NULL,
        nvchNombreRuta           NVARCHAR(140)     NOT NULL,
        nvchMunicipioBase        NVARCHAR(100)     NOT NULL CONSTRAINT DF_AMIA_Ruta_Mun DEFAULT (N'Santiago Papasquiaro'),
        dcLatitudClima           DECIMAL(9,6)      NOT NULL CONSTRAINT DF_AMIA_Ruta_Lat DEFAULT (25.043900),
        dcLongitudClima          DECIMAL(9,6)      NOT NULL CONSTRAINT DF_AMIA_Ruta_Lon DEFAULT (-105.419200),
        iIdChoferTitular         INT               NULL CONSTRAINT FK_AMIA_Ruta_Chof REFERENCES [AMIA].[CatChoferes](iIdChofer),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_AMIA_Ruta_Act DEFAULT (1)
    );
END
GO

IF OBJECT_ID(N'[AMIA].[CatClientesRuta]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[CatClientesRuta]
    (
        iIdClienteRuta           INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_CatClientesRuta PRIMARY KEY,
        iIdCliente               INT               NOT NULL CONSTRAINT FK_AMIA_CliRuta_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        biIdHandyCustomer        BIGINT            NULL,
        vchCodigoCliente         VARCHAR(60)       NULL,
        nvchNombreNegocio        NVARCHAR(180)     NOT NULL,
        vchCanalComercial        VARCHAR(40)       NOT NULL CONSTRAINT DF_AMIA_CliRuta_Canal DEFAULT ('MISCELANEA'), -- MISCELANEA | RESTAURANTE | EVENTO
        nvchMunicipio            NVARCHAR(100)     NULL,
        dcLatitud                DECIMAL(9,6)      NULL,
        dcLongitud               DECIMAL(9,6)      NULL,
        iIdRutaAsignada          INT               NULL CONSTRAINT FK_AMIA_CliRuta_Ruta REFERENCES [AMIA].[CatRutas](iIdRuta),
        bTieneRefrigeradorPropio BIT               NOT NULL CONSTRAINT DF_AMIA_CliRuta_Refri DEFAULT (1),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_AMIA_CliRuta_Act DEFAULT (1)
    );
    CREATE UNIQUE INDEX UX_AMIA_CatClientesRuta_Handy ON [AMIA].[CatClientesRuta](iIdCliente, biIdHandyCustomer) WHERE biIdHandyCustomer IS NOT NULL;
END
GO

IF OBJECT_ID(N'[AMIA].[OpeLiquidacionRuta]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[OpeLiquidacionRuta]
    (
        biIdLiquidacionRuta      BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_OpeLiquidacionRuta PRIMARY KEY,
        iIdCliente               INT                  NOT NULL CONSTRAINT FK_AMIA_Liq_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        biIdHandyRoute           BIGINT               NULL,
        vchOrigenDatos           VARCHAR(20)          NOT NULL CONSTRAINT DF_AMIA_Liq_Orig DEFAULT ('HANDY'), -- HANDY | NATIVO
        iIdRuta                  INT                  NOT NULL CONSTRAINT FK_AMIA_Liq_Ruta REFERENCES [AMIA].[CatRutas](iIdRuta),
        iIdChofer                INT                  NULL CONSTRAINT FK_AMIA_Liq_Chof REFERENCES [AMIA].[CatChoferes](iIdChofer),
        dtFechaOperativaLocal    DATE                 NOT NULL,
        dtAperturaUTC            DATETIME2(0)         NULL,
        dtCierreUTC              DATETIME2(0)         NULL,
        vchEstatusRuta           VARCHAR(25)          NOT NULL CONSTRAINT DF_AMIA_Liq_Est DEFAULT ('CERRADA'), -- ABIERTA | CERRADA | RECONCILIADA
        dcTotalVentaBruta        DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_Liq_Venta DEFAULT (0),
        dcTotalDevolucionSana    DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_Liq_Dev DEFAULT (0),
        dcTotalMermaCosto        DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_Liq_Merma DEFAULT (0),
        vchHashPayload           CHAR(64)             NULL,
        dtSincronizacionUTC      DATETIME2(0)         NOT NULL CONSTRAINT DF_AMIA_Liq_Sync DEFAULT (SYSUTCDATETIME())
    );
    CREATE UNIQUE INDEX UX_AMIA_OpeLiqRuta_Handy ON [AMIA].[OpeLiquidacionRuta](iIdCliente, biIdHandyRoute) WHERE biIdHandyRoute IS NOT NULL;
    CREATE INDEX IX_AMIA_OpeLiqRuta_Fecha ON [AMIA].[OpeLiquidacionRuta](iIdCliente, dtFechaOperativaLocal, iIdRuta)
        INCLUDE (dcTotalVentaBruta, dcTotalMermaCosto, vchEstatusRuta);
END
GO

IF OBJECT_ID(N'[AMIA].[OpeLiquidacionDetalle]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[OpeLiquidacionDetalle]
    (
        biIdLiquidacionDetalle   BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_OpeLiquidacionDetalle PRIMARY KEY,
        biIdLiquidacionRuta      BIGINT               NOT NULL CONSTRAINT FK_AMIA_LiqDet_Cab REFERENCES [AMIA].[OpeLiquidacionRuta](biIdLiquidacionRuta),
        iIdProducto              INT                  NOT NULL CONSTRAINT FK_AMIA_LiqDet_Prod REFERENCES [AMIA].[CatProductos](iIdProducto),
        dcCantidadCargada        DECIMAL(12,2)        NOT NULL CONSTRAINT DF_AMIA_LiqDet_Car DEFAULT (0),
        dcCantidadVendida        DECIMAL(12,2)        NOT NULL CONSTRAINT DF_AMIA_LiqDet_Ven DEFAULT (0),
        dcCantidadDevueltaAlmacen DECIMAL(12,2)       NOT NULL CONSTRAINT DF_AMIA_LiqDet_Dev DEFAULT (0),
        dcCantidadMermaDeclarada DECIMAL(12,2)        NOT NULL CONSTRAINT DF_AMIA_LiqDet_Mer DEFAULT (0),
        dcMontoVenta             DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_LiqDet_MVen DEFAULT (0),
        dcMontoMermaCosto        DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_LiqDet_MMer DEFAULT (0),
        bQuiebreStockTemprano    BIT                  NOT NULL CONSTRAINT DF_AMIA_LiqDet_Quiebre DEFAULT (0),
        bAlertaRiesgoCadenaFrio  BIT                  NOT NULL CONSTRAINT DF_AMIA_LiqDet_Frio DEFAULT (0),
        CONSTRAINT UQ_AMIA_LiqDet_RutaProd UNIQUE (biIdLiquidacionRuta, iIdProducto)
    );
END
GO

-- =========================================================================================
-- BLOQUE 4: CLIMA, MOTOR PREDICTIVO IA ANTI-MERMAS Y REPORTE PDF MATUTINO
-- =========================================================================================

IF OBJECT_ID(N'[AMIA].[OpeClimaPronostico]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[OpeClimaPronostico]
    (
        iIdClimaPronostico       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_OpeClima PRIMARY KEY,
        nvchMunicipioZona        NVARCHAR(100)     NOT NULL,
        dtFechaPronostico        DATE              NOT NULL,
        dcTempMaxC               DECIMAL(5,2)      NOT NULL,
        dcTempMinC               DECIMAL(5,2)      NOT NULL,
        iProbabilidadLluviaPct   INT               NOT NULL CONSTRAINT DF_AMIA_Clima_Llu DEFAULT (0),
        vchCondicionClima        VARCHAR(40)       NOT NULL CONSTRAINT DF_AMIA_Clima_Cond DEFAULT ('TEMPLADO'), -- CALOR_ALTO | TEMPLADO | FRENTE_FRIO | LLUVIA
        dtConsultaUTC            DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_Clima_UTC DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT UQ_AMIA_Clima_MunFecha UNIQUE (nvchMunicipioZona, dtFechaPronostico)
    );
END
GO

IF OBJECT_ID(N'[AMIA].[OpePrediccionCargaRuta]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[OpePrediccionCargaRuta]
    (
        biIdPrediccionCarga      BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_OpePrediccion PRIMARY KEY,
        iIdCliente               INT                  NOT NULL CONSTRAINT FK_AMIA_Pred_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        dtFechaObjetivo          DATE                 NOT NULL,
        iIdRuta                  INT                  NOT NULL CONSTRAINT FK_AMIA_Pred_Ruta REFERENCES [AMIA].[CatRutas](iIdRuta),
        iIdProducto              INT                  NOT NULL CONSTRAINT FK_AMIA_Pred_Prod REFERENCES [AMIA].[CatProductos](iIdProducto),
        dcPromedio4Semanas       DECIMAL(12,2)        NOT NULL,
        dcComparativoAnioPasado  DECIMAL(12,2)        NULL,
        dcFactorClimaAplicado    DECIMAL(6,3)         NOT NULL CONSTRAINT DF_AMIA_Pred_FCli DEFAULT (1.000),
        dcFactorTemporadaAplicado DECIMAL(6,3)        NOT NULL CONSTRAINT DF_AMIA_Pred_FTemp DEFAULT (1.000),
        iCantidadCargaSugerida   INT                  NOT NULL,
        iDiferenciaVsCargaHabitual INT                NOT NULL CONSTRAINT DF_AMIA_Pred_Dif DEFAULT (0),
        dcAhorroMermaEstimado    DECIMAL(12,2)        NOT NULL CONSTRAINT DF_AMIA_Pred_Aho DEFAULT (0),
        nvchRecomendacionIA      NVARCHAR(500)        NOT NULL,
        dtGeneracionUTC          DATETIME2(0)         NOT NULL CONSTRAINT DF_AMIA_Pred_UTC DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT UQ_AMIA_Pred_FechaRutaProd UNIQUE (iIdCliente, dtFechaObjetivo, iIdRuta, iIdProducto)
    );
END
GO

IF OBJECT_ID(N'[AMIA].[OpeReporteMatutinoLog]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[OpeReporteMatutinoLog]
    (
        biIdReporteLog           BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_OpeReporteLog PRIMARY KEY,
        iIdCliente               INT                  NOT NULL CONSTRAINT FK_AMIA_RepLog_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        dtFechaOperativa         DATE                 NOT NULL,
        nvchRutaPdfGenerado      NVARCHAR(400)        NOT NULL,
        nvchDestinatariosCorreo  NVARCHAR(500)        NOT NULL,
        iRutasPendientesCerrar   INT                  NOT NULL CONSTRAINT DF_AMIA_RepLog_Pend DEFAULT (0),
        dcMermaAyerCosto         DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_RepLog_Mer DEFAULT (0),
        dcAhorroHoyProyectado    DECIMAL(14,2)        NOT NULL CONSTRAINT DF_AMIA_RepLog_Aho DEFAULT (0),
        nvchResumenEjecutivoIA   NVARCHAR(2000)       NOT NULL,
        bCorreoEnviado           BIT                  NOT NULL CONSTRAINT DF_AMIA_RepLog_Env DEFAULT (0),
        dtEnvioUTC               DATETIME2(0)         NULL
    );
END
GO

-- =========================================================================================
-- BLOQUE 5: SEMILLAS INICIALES DE CATÁLOGO DE MÓDULOS Y CLIENTE ANCLA (AGUAS EL MIRADOR)
-- =========================================================================================

IF NOT EXISTS (SELECT 1 FROM [AMIA].[CatModulos] WHERE vchCodigoModulo = 'MOD_CORE_SYNC')
BEGIN
    INSERT INTO [AMIA].[CatModulos] (vchCodigoModulo, nvchNombre, nvchDescripcionValor, dcPrecioMensualBase, iFaseRoadmap, bEsCore)
    VALUES
        ('MOD_CORE_SYNC',   N'Core Administrativo & Espejo Handy', N'Sincronización automática Handy API v2, catálogos homologados y monitor de rutas.', 1490.00, 1, 1),
        ('MOD_IA_MERMA',    N'Inteligencia IA Anti-Mermas + Reporte Matutino PDF', N'Predicción estacional/climática por sabor, hoja de carga óptima por chofer y correo diario con PDF.', 1990.00, 1, 0),
        ('MOD_CADENA_FRIO', N'Control de Lotes, Cámara Fría y Caducidades', N'Trazabilidad FEFO por lote de producción natural y alertas sanitarias de retorno en ruta.', 1290.00, 2, 0),
        ('MOD_B2B_LEADS',   N'Captación B2B Web & Recompra WhatsApp', N'Conexión directa desde Landing Page y recordatorios automáticos de resurtido a misceláneas/restaurantes.', 990.00, 2, 0),
        ('MOD_RUTA_NATIVA', N'Rutas, Preventa y Liquidación Nativa (Reemplazo Handy)', N'App móvil propia Offline-First para choferes con lector de código de barras. Permite cancelar Handy.', 2990.00, 3, 0);
END
GO

IF NOT EXISTS (SELECT 1 FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador')
BEGIN
    INSERT INTO [AMIA].[Clientes] (vchNombreComercial, vchZonaHoraria, vchHoraReporteMatutino, nvchCorreosReporte, bUsaConectorHandy)
    VALUES ('Aguas Frescas El Mirador', 'Central Standard Time (Mexico)', '05:30', N'aguasmirador@outlook.com', 1);

    INSERT INTO [AMIA].[EmpresaModulos] (iIdCliente, iIdModulo, vchEstadoLicencia, dcPrecioMensualAcordado, iLimiteRutasActivas)
    SELECT c.iIdCliente, m.iIdModulo,
           CASE WHEN m.vchCodigoModulo IN ('MOD_CORE_SYNC', 'MOD_IA_MERMA') THEN 'ACTIVA' ELSE 'SUSPENDIDA' END,
           m.dcPrecioMensualBase,
           25
    FROM [AMIA].[Clientes] c
    CROSS JOIN [AMIA].[CatModulos] m
    WHERE c.vchNombreComercial = 'Aguas Frescas El Mirador';
END
GO

-- =========================================================================================
-- BLOQUE 6: STORED PROCEDURES BASE ENGRAMA (bResult + vchMessage)
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spGetModulosCliente]
    @iIdCliente INT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        m.iIdModulo,
        m.vchCodigoModulo,
        m.nvchNombre,
        m.nvchDescripcionValor,
        m.iFaseRoadmap,
        m.bEsCore,
        ISNULL(em.vchEstadoLicencia, 'SUSPENDIDA') AS vchEstadoLicencia,
        ISNULL(em.dcPrecioMensualAcordado, m.dcPrecioMensualBase) AS dcPrecioMensualAcordado,
        em.dtFechaVencimientoUTC
    FROM [AMIA].[CatModulos] m
    LEFT JOIN [AMIA].[EmpresaModulos] em
        ON em.iIdModulo = m.iIdModulo AND em.iIdCliente = @iIdCliente
    WHERE m.bActivo = 1
    ORDER BY m.iFaseRoadmap, m.iIdModulo;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetDashboardAntiMerma]
    @iIdCliente      INT,
    @dtFechaObjetivo DATE
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        r.iIdRuta,
        r.nvchNombreRuta,
        r.nvchMunicipioBase,
        p.iIdProducto,
        p.nvchNombre AS nvchProducto,
        p.vchFamiliaSabor,
        p.iPresentacionMl,
        pr.dcPromedio4Semanas,
        pr.dcComparativoAnioPasado,
        pr.dcFactorClimaAplicado,
        pr.dcFactorTemporadaAplicado,
        pr.iCantidadCargaSugerida,
        pr.iDiferenciaVsCargaHabitual,
        pr.dcAhorroMermaEstimado,
        pr.nvchRecomendacionIA,
        cl.dcTempMaxC,
        cl.dcTempMinC,
        cl.vchCondicionClima
    FROM [AMIA].[OpePrediccionCargaRuta] pr
    INNER JOIN [AMIA].[CatRutas] r ON r.iIdRuta = pr.iIdRuta
    INNER JOIN [AMIA].[CatProductos] p ON p.iIdProducto = pr.iIdProducto
    LEFT JOIN [AMIA].[OpeClimaPronostico] cl
        ON cl.nvchMunicipioZona = r.nvchMunicipioBase
       AND cl.dtFechaPronostico = pr.dtFechaObjetivo
    WHERE pr.iIdCliente = @iIdCliente
      AND pr.dtFechaObjetivo = @dtFechaObjetivo
    ORDER BY r.nvchNombreRuta, p.nvchNombre;
END
GO
