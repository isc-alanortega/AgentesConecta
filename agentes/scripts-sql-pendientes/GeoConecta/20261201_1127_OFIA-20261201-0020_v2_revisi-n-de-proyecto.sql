-- Script SQL propuesto en planeación y sincronizado con el código v2 (NO ejecutado; pendiente de revisión humana)
-- =========================================================================================
-- GeoConecta — Reestructura Integral Multi-Cliente Esquema [GCIA] (Plan Maestro v2 Completo)
-- Folio: OFIA-20261201-0020
-- Autor: Arquitecto Principal Engrama + agente-estratega-ia + agente-geoconecta
-- Propósito:
--   1. Opcionalmente reiniciar (DROP controlado) tablas y SPs obsoletos (*Tenant*, *Proveedor*, Personas).
--   2. Crear estructura 100% idempotente Cliente-First en [GCIA]:
--      Clientes, Clientes_Suscripcion, Usuarios, Usuarios_RefreshTokens, Grupos, Catalogos,
--      Modulos, Clientes_Modulos, Parametros, Operadores, Unidades, TrackingGPS_UltimaPosicion,
--      TrackingGPS_Historico, TrackingGPS_TramasNoAsignadas, TrackingGPS_Links,
--      ContadorKilometraje, Unidades_Planes_Mantenimiento, BitacoraIncidencias,
--      BitacoraCombustible, BitacoraMantenimiento, ImagenesRegistro e IA_Consumo_Bitacora.
--   3. Crear UDTTs (DT_ModuloAsignacion) y TODOS los Stored Procedures usados por
--      GeoConecta.API, GeoConecta.Worker y GeoConecta.VisorPublico con aislamiento estricto
--      por @iIdCliente + @bEsSuperAdmin y contrato Engrama (bResult, vchMessage).
--   4. Sembrar catálogos, módulos y parámetros base de forma 100% idempotente.
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'GCIA')
    EXEC(N'CREATE SCHEMA [GCIA]');
GO

-- =========================================================================================
-- BLOQUE 0: LIMPIEZA CONTROLADA Y MIGRACIÓN AUTOMÁTICA DE ESQUEMA LEGADO v1 -> v2
--   - Si la BD todavía contiene tablas legadas v1 (GCIA.Tenants o Usuarios sin iIdCliente),
--     se limpia automáticamente en la primera corrida para construir v2 sin conflictos.
--   - En corridas posteriores sobre v2 (@bEjecutarLimpiezaTotal = 0), NO borra tablas ni datos.
-- =========================================================================================
DECLARE @bEjecutarLimpiezaTotal BIT = 0; -- CAMBIAR A 1 SOLO PARA FORZAR REINICIO TOTAL EN LIMPIO
DECLARE @bEsEsquemaLegadoV1 BIT = CASE
    WHEN OBJECT_ID(N'[GCIA].[Tenants]', N'U') IS NOT NULL
      OR (OBJECT_ID(N'[GCIA].[Usuarios]', N'U') IS NOT NULL AND COL_LENGTH(N'[GCIA].[Usuarios]', N'iIdCliente') IS NULL)
    THEN 1 ELSE 0 END;

IF @bEjecutarLimpiezaTotal = 1 OR @bEsEsquemaLegadoV1 = 1
BEGIN
    -- 0.1 Eliminar FKs del esquema GCIA de forma dinámica
    DECLARE @sqlDropFK NVARCHAR(MAX) = N'';
    SELECT @sqlDropFK += N'ALTER TABLE [GCIA].' + QUOTENAME(OBJECT_NAME(parent_object_id))
                      + N' DROP CONSTRAINT ' + QUOTENAME(name) + N';' + CHAR(13)
    FROM sys.foreign_keys
    WHERE SCHEMA_NAME(schema_id) = N'GCIA';
    IF LEN(@sqlDropFK) > 0
        EXEC sp_executesql @sqlDropFK;

    -- 0.2 Eliminar SPs obsoletos con nomenclatura Tenant/Proveedor/Persona/Monitoreo
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTenantsResumen];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTenantUsuarios];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTenant];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTenantEntitlements];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTenantModulosUpdate];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTenantRegistration];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetPlantillasDetalle];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetPlantillasModulosCatalogo];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedor];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedores];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedor];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedores];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedorContacto];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedorContacto];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedorOperador];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedorOperador];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedorOperadorCompleto];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetPersona];
    DROP PROCEDURE IF EXISTS [GCIA].[spSavePersona];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTrackingMonitoreo];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTrackingMonitoreo];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTrackingHistoricoPosiciones];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTrackingLink];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetUnidad];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetUsuarioModulos];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetUsuarioPermisos];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetUsuarioPermisosDetalle];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveUsuarioPermisos];

    -- 0.3 Eliminar tablas obsoletas o a reestructurar en [GCIA]
    DROP TABLE IF EXISTS [GCIA].[TrackingGPS_TramasNoAsignadas];
    DROP TABLE IF EXISTS [GCIA].[TrackingGPS_UltimaPosicion];
    DROP TABLE IF EXISTS [GCIA].[TrackingGPS_Historico];
    DROP TABLE IF EXISTS [GCIA].[TrackingGPS_Links];
    DROP TABLE IF EXISTS [GCIA].[TrackingGPS_Monitoreos];
    DROP TABLE IF EXISTS [GCIA].[BitacoraIncidencias];
    DROP TABLE IF EXISTS [GCIA].[BitacoraCombustible];
    DROP TABLE IF EXISTS [GCIA].[BitacoraMantenimiento];
    DROP TABLE IF EXISTS [GCIA].[Unidades_Planes_Mantenimiento];
    DROP TABLE IF EXISTS [GCIA].[ContadorKilometraje];
    DROP TABLE IF EXISTS [GCIA].[ImagenesRegistro];
    DROP TABLE IF EXISTS [GCIA].[IA_Consumo_Bitacora];
    DROP TABLE IF EXISTS [GCIA].[Usuarios_RefreshTokens];
    DROP TABLE IF EXISTS [GCIA].[Usuarios_Permisos];
    DROP TABLE IF EXISTS [GCIA].[Usuarios_Modulos_Permisos];
    DROP TABLE IF EXISTS [GCIA].[Permisos];
    DROP TABLE IF EXISTS [GCIA].[Proveedores_Contactos];
    DROP TABLE IF EXISTS [GCIA].[Proveedores_Operadores];
    DROP TABLE IF EXISTS [GCIA].[Proveedores_Unidades_Vehiculares];
    DROP TABLE IF EXISTS [GCIA].[Proveedores];
    DROP TABLE IF EXISTS [GCIA].[Personas];
    DROP TABLE IF EXISTS [GCIA].[Unidades];
    DROP TABLE IF EXISTS [GCIA].[Operadores];
    DROP TABLE IF EXISTS [GCIA].[Usuarios];
    DROP TABLE IF EXISTS [GCIA].[Clientes_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Clientes_Suscripcion];
    DROP TABLE IF EXISTS [GCIA].[Clientes];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Plantillas];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Suscripcion];
    DROP TABLE IF EXISTS [GCIA].[Tenants];
    DROP TABLE IF EXISTS [GCIA].[Plantilla_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Plantillas];
    DROP TABLE IF EXISTS [GCIA].[Modulos_Dependencias];
    DROP TABLE IF EXISTS [GCIA].[Modulos_Precios];
END
GO

-- =========================================================================================
-- BLOQUE 1: TABLAS MAESTRAS Y CORE DE CLIENTES (RENOMBRADO DE TENANTS -> CLIENTES)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[Clientes]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Clientes] (
        iIdCliente            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Clientes PRIMARY KEY,
        vchRfc                VARCHAR(20)       NOT NULL CONSTRAINT DF_Clientes_Rfc DEFAULT (''),
        vchRazonSocial        VARCHAR(200)      NOT NULL,
        vchNombreComercial    VARCHAR(200)      NOT NULL,
        vchEmail              VARCHAR(150)      NOT NULL,
        vchEmailAlertas       VARCHAR(150)      NULL,
        vchTelefono           VARCHAR(30)       NULL,
        vchWeb                VARCHAR(200)      NULL,
        vchZonaHoraria        VARCHAR(80)       NOT NULL CONSTRAINT DF_Clientes_TZ DEFAULT ('America/Mexico_City'),
        iLimiteUnidades       INT               NOT NULL CONSTRAINT DF_Clientes_LimUni DEFAULT (25),
        iLimiteUsuarios       INT               NOT NULL CONSTRAINT DF_Clientes_LimUsu DEFAULT (15),
        vchEstatusSuscripcion VARCHAR(30)       NOT NULL CONSTRAINT DF_Clientes_Estatus DEFAULT ('Activa')
            CONSTRAINT CK_GCIA_Clientes_Estatus CHECK (vchEstatusSuscripcion IN ('Activa', 'Prueba', 'Suspendida', 'Cancelada')),
        bActivo               BIT               NOT NULL CONSTRAINT DF_Clientes_Activo DEFAULT (1),
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_Clientes_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta        INT               NULL,
        dtFechaModificaUTC    DATETIME2(0)      NULL,
        iIdUsuarioModifica    INT               NULL
    );
    CREATE INDEX IX_GCIA_Clientes_Activo ON [GCIA].[Clientes](bActivo, vchEstatusSuscripcion);
END
GO

IF OBJECT_ID(N'[GCIA].[Clientes_Suscripcion]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Clientes_Suscripcion] (
        iIdClienteSuscripcion INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ClientesSuscripcion PRIMARY KEY,
        iIdCliente            INT               NOT NULL,
        dtFechaInicioPeriodo  DATETIME2(0)      NOT NULL,
        dtFechaFinPeriodo     DATETIME2(0)      NOT NULL,
        mMontoMensual         DECIMAL(18,2)     NOT NULL CONSTRAINT DF_CliSusc_Monto DEFAULT (0),
        vchEstatus            VARCHAR(30)       NOT NULL CONSTRAINT DF_CliSusc_Estatus DEFAULT ('Activa'),
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_CliSusc_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta        INT               NULL,
        dtFechaModificaUTC    DATETIME2(0)      NULL,
        iIdUsuarioModifica    INT               NULL,
        CONSTRAINT FK_GCIA_CliSusc_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_CliSusc_Cliente ON [GCIA].[Clientes_Suscripcion](iIdCliente, iIdClienteSuscripcion DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[Usuarios]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Usuarios] (
        iIdUsuario              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Usuarios PRIMARY KEY,
        iIdCliente              INT               NULL, -- NULL únicamente permitido para SuperAdmin
        vchNombre               VARCHAR(100)      NOT NULL,
        vchApellido             VARCHAR(100)      NOT NULL CONSTRAINT DF_Usuarios_Apellido DEFAULT (''),
        vchEmail                VARCHAR(150)      NOT NULL,
        vchTelefono             VARCHAR(30)       NULL,
        vchPuesto               VARCHAR(100)      NULL,
        vchPasswordHash         VARCHAR(255)      NOT NULL,
        vchRol                  VARCHAR(30)       NOT NULL CONSTRAINT DF_Usuarios_Rol DEFAULT ('Operativo')
            CONSTRAINT CK_GCIA_Usuarios_Rol CHECK (vchRol IN ('SuperAdmin', 'AdminCliente', 'Operativo', 'SoloLectura')),
        bRequiereCambioPassword BIT               NOT NULL CONSTRAINT DF_Usuarios_ReqPass DEFAULT (0),
        bActivo                 BIT               NOT NULL CONSTRAINT DF_Usuarios_Activo DEFAULT (1),
        dtUltimoAccesoUTC       DATETIME2(0)      NULL,
        dtFechaAltaUTC          DATETIME2(0)      NOT NULL CONSTRAINT DF_Usuarios_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta          INT               NULL,
        dtFechaModificaUTC      DATETIME2(0)      NULL,
        iIdUsuarioModifica      INT               NULL,
        CONSTRAINT FK_GCIA_Usuarios_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT CK_GCIA_Usuarios_ClienteObligatorio CHECK (vchRol = 'SuperAdmin' OR iIdCliente IS NOT NULL)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Usuarios_Email ON [GCIA].[Usuarios](vchEmail);
    CREATE INDEX IX_GCIA_Usuarios_Cliente_Activo ON [GCIA].[Usuarios](iIdCliente, bActivo) INCLUDE (vchRol, vchEmail);
END
GO

IF OBJECT_ID(N'[GCIA].[Usuarios_RefreshTokens]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Usuarios_RefreshTokens] (
        iIdRefreshToken     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_RefreshTokens PRIMARY KEY,
        iIdUsuario          INT                  NOT NULL,
        vchTokenHash        VARCHAR(128)         NOT NULL,
        dtExpiraUTC         DATETIME2(0)         NOT NULL,
        dtCreacionUTC       DATETIME2(0)         NOT NULL CONSTRAINT DF_Refresh_Creacion DEFAULT (SYSUTCDATETIME()),
        dtRevocadoUTC       DATETIME2(0)         NULL,
        vchReemplazadoPor   VARCHAR(128)         NULL,
        vchIpOrigen         VARCHAR(64)          NULL,
        CONSTRAINT FK_GCIA_RefreshTokens_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE UNIQUE INDEX UQ_GCIA_RefreshTokens_Hash ON [GCIA].[Usuarios_RefreshTokens](vchTokenHash);
    CREATE INDEX IX_GCIA_RefreshTokens_Usuario ON [GCIA].[Usuarios_RefreshTokens](iIdUsuario, dtRevocadoUTC, dtExpiraUTC);
END
GO

IF OBJECT_ID(N'[GCIA].[Grupos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Grupos] (
        iIdGrupo       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Grupos PRIMARY KEY,
        vchDescripcion VARCHAR(100)      NOT NULL,
        dtFechaAlta    DATETIME2(0)      NOT NULL CONSTRAINT DF_Grupos_Alta DEFAULT (SYSUTCDATETIME()),
        bHabilitado    BIT               NOT NULL CONSTRAINT DF_Grupos_Hab DEFAULT (1)
    );
END
GO

IF OBJECT_ID(N'[GCIA].[Catalogos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Catalogos] (
        iIdCatalogo    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Catalogos PRIMARY KEY,
        iIdGrupo       INT               NOT NULL,
        vchDescripcion VARCHAR(100)      NOT NULL,
        vchValor       VARCHAR(100)      NOT NULL,
        dtFechaAlta    DATETIME2(0)      NOT NULL CONSTRAINT DF_Catalogos_Alta DEFAULT (SYSUTCDATETIME()),
        bHabilitado    BIT               NOT NULL CONSTRAINT DF_Catalogos_Hab DEFAULT (1),
        CONSTRAINT FK_GCIA_Catalogos_Grupos FOREIGN KEY (iIdGrupo) REFERENCES [GCIA].[Grupos](iIdGrupo)
    );
END
GO

IF OBJECT_ID(N'[GCIA].[Modulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Modulos] (
        iIdModulo            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Modulos PRIMARY KEY,
        vchCodigo            VARCHAR(50)       NOT NULL,
        vchNombre            VARCHAR(100)      NOT NULL,
        nvchDescripcion      NVARCHAR(500)     NULL,
        vchRutaMenu          VARCHAR(100)      NULL,
        vchIcono             VARCHAR(100)      NULL,
        iOrden               INT               NOT NULL CONSTRAINT DF_Modulos_Orden DEFAULT (0),
        bActivo              BIT               NOT NULL CONSTRAINT DF_Modulos_Activo DEFAULT (1),
        bExclusivoSuperAdmin BIT               NOT NULL CONSTRAINT DF_Modulos_SA DEFAULT (0)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Modulos_Codigo ON [GCIA].[Modulos](vchCodigo);
END
GO

IF OBJECT_ID(N'[GCIA].[Clientes_Modulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Clientes_Modulos] (
        iIdClienteModulo    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ClientesModulos PRIMARY KEY,
        iIdCliente          INT               NOT NULL,
        iIdModulo           INT               NOT NULL,
        dtFechaContratacion DATETIME2(0)      NOT NULL CONSTRAINT DF_CliMod_Fecha DEFAULT (SYSUTCDATETIME()),
        dtFechaCancelacion  DATETIME2(0)      NULL,
        bActivo             BIT               NOT NULL CONSTRAINT DF_CliMod_Activo DEFAULT (1),
        CONSTRAINT FK_GCIA_CliMod_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_CliMod_Modulos  FOREIGN KEY (iIdModulo)  REFERENCES [GCIA].[Modulos](iIdModulo),
        CONSTRAINT UQ_GCIA_Cliente_Modulo  UNIQUE (iIdCliente, iIdModulo)
    );
END
GO

IF OBJECT_ID(N'[GCIA].[Parametros]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Parametros] (
        iIdParametro      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Parametros PRIMARY KEY,
        iIdParametroPadre INT               NULL,
        nvchAlias         NVARCHAR(200)     NULL,
        nvchNombre        NVARCHAR(200)     NOT NULL,
        nvchNombreEN      NVARCHAR(200)     NOT NULL CONSTRAINT DF_Param_NombreEN DEFAULT (N''),
        nvchDescripcion   NVARCHAR(1000)    NULL,
        nvchDescripcionEN NVARCHAR(1000)    NULL,
        iSecuencia        INT               NOT NULL CONSTRAINT DF_Param_Sec DEFAULT (0),
        bTieneValores     BIT               NOT NULL CONSTRAINT DF_Param_Vals DEFAULT (1),
        nvchValor1        NVARCHAR(MAX)     NULL,
        nvchValor2        NVARCHAR(MAX)     NULL,
        bHabilitado       BIT               NOT NULL CONSTRAINT DF_Param_Hab DEFAULT (1)
    );
    CREATE INDEX IX_GCIA_Parametros_Alias ON [GCIA].[Parametros](nvchAlias) WHERE bHabilitado = 1;
END
GO

-- =========================================================================================
-- BLOQUE 2: OPERACIÓN DIRECTA DEL CLIENTE (OPERADORES Y UNIDADES)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[Operadores]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Operadores] (
        iIdOperador             INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Operadores PRIMARY KEY,
        iIdCliente              INT               NOT NULL,
        iIdUsuario              INT               NULL,
        vchNombreCompleto       VARCHAR(200)      NOT NULL,
        vchTelefono             VARCHAR(30)       NULL,
        vchCurp                 VARCHAR(18)       NULL,
        vchLicenciaNumero       VARCHAR(50)       NOT NULL CONSTRAINT DF_Op_Lic DEFAULT (''),
        vchLicenciaTipo         VARCHAR(30)       NULL,
        dtLicenciaVigencia      DATE              NULL,
        vchTipoSangre           VARCHAR(10)       NULL,
        vchContactoEmergencia   VARCHAR(150)      NULL,
        vchTelefonoEmergencia   VARCHAR(30)       NULL,
        bHabilitado             BIT               NOT NULL CONSTRAINT DF_Op_Hab DEFAULT (1),
        dtFechaAltaUTC          DATETIME2(0)      NOT NULL CONSTRAINT DF_Op_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta          INT               NULL,
        CONSTRAINT FK_GCIA_Operadores_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Operadores_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Operadores_Cliente ON [GCIA].[Operadores](iIdCliente, bHabilitado);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades] (
        iIdUnidad            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Unidades PRIMARY KEY,
        iIdCliente           INT               NOT NULL,
        iIdTipoUnidad        INT               NOT NULL,
        iIdOperadorAsignado  INT               NULL,
        vchNumeroEconomico   VARCHAR(50)       NOT NULL CONSTRAINT DF_Uni_Eco DEFAULT (''),
        vchPlacas            VARCHAR(20)       NOT NULL,
        vchMarca             VARCHAR(100)      NOT NULL,
        vchModelo            VARCHAR(100)      NOT NULL,
        smAnio               SMALLINT          NOT NULL,
        vchColor             VARCHAR(40)       NULL,
        vchVIN               VARCHAR(50)       NULL,
        vchNumeroMotor       VARCHAR(60)       NULL,
        vchIMEI              VARCHAR(50)       NULL,
        vchTelefonoSimGPS    VARCHAR(30)       NULL,
        vchAseguradora       VARCHAR(100)      NULL,
        vchPolizaSeguro      VARCHAR(100)      NULL,
        dtVigenciaPoliza     DATE              NULL,
        vchEstatusOperativo  VARCHAR(25)       NOT NULL CONSTRAINT DF_Uni_Estatus DEFAULT ('Disponible')
            CONSTRAINT CK_GCIA_Unidades_Estatus CHECK (vchEstatusOperativo IN ('Disponible', 'EnRuta', 'EnTaller', 'Baja')),
        bHabilitado          BIT               NOT NULL CONSTRAINT DF_Uni_Hab DEFAULT (1),
        dtFechaAltaUTC       DATETIME2(0)      NOT NULL CONSTRAINT DF_Uni_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta       INT               NULL,
        dtFechaModificaUTC   DATETIME2(0)      NULL,
        iIdUsuarioModifica   INT               NULL,
        CONSTRAINT FK_GCIA_Unidades_Clientes   FOREIGN KEY (iIdCliente)          REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Unidades_TipoUnidad FOREIGN KEY (iIdTipoUnidad)       REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Unidades_Operador   FOREIGN KEY (iIdOperadorAsignado) REFERENCES [GCIA].[Operadores](iIdOperador)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_Cliente_Placas ON [GCIA].[Unidades](iIdCliente, vchPlacas) WHERE bHabilitado = 1;
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_IMEI ON [GCIA].[Unidades](vchIMEI) WHERE vchIMEI IS NOT NULL AND vchIMEI <> '' AND bHabilitado = 1;
    CREATE INDEX IX_GCIA_Unidades_Cliente ON [GCIA].[Unidades](iIdCliente, bHabilitado, vchEstatusOperativo);
END
GO

-- =========================================================================================
-- BLOQUE 3: TELEMETRÍA GPS, SNAPSHOT TORRE DE CONTROL Y CUARENTENA
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[TrackingGPS_UltimaPosicion]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_UltimaPosicion] (
        iIdUnidad           INT           NOT NULL CONSTRAINT PK_GCIA_UltimaPos PRIMARY KEY,
        iIdCliente          INT           NOT NULL,
        iIdUltimoHistorico  BIGINT        NOT NULL,
        flLatitud           FLOAT         NOT NULL,
        flLongitud          FLOAT         NOT NULL,
        flRumbo             FLOAT         NOT NULL CONSTRAINT DF_UltPos_Rumbo DEFAULT (0),
        flVelocidad         FLOAT         NOT NULL CONSTRAINT DF_UltPos_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2) NOT NULL CONSTRAINT DF_UltPos_Comb DEFAULT (0),
        bEstadoMotor        BIT           NOT NULL CONSTRAINT DF_UltPos_Motor DEFAULT (0),
        vchUltimaAlarma     VARCHAR(60)   NULL,
        dtFechaRegistroUTC  DATETIME2(0)  NOT NULL,
        CONSTRAINT FK_GCIA_UltPos_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_UltPos_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_UltPos_Cliente ON [GCIA].[TrackingGPS_UltimaPosicion](iIdCliente, dtFechaRegistroUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[TrackingGPS_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_Historico] (
        iIdHistorico        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TrackHist PRIMARY KEY,
        iIdCliente          INT                  NOT NULL,
        iIdUnidad           INT                  NOT NULL,
        flLatitud           FLOAT                NOT NULL,
        flLongitud          FLOAT                NOT NULL,
        flRumbo             FLOAT                NOT NULL CONSTRAINT DF_Hist_Rumbo DEFAULT (0),
        flVelocidad         FLOAT                NOT NULL CONSTRAINT DF_Hist_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2)        NOT NULL CONSTRAINT DF_Hist_Comb DEFAULT (0),
        bEstadoMotor        BIT                  NOT NULL CONSTRAINT DF_Hist_Motor DEFAULT (0),
        vchAlarma           VARCHAR(60)          NULL,
        flNivelBateria      FLOAT                NULL,
        dtFechaRegistroUTC  DATETIME2(0)         NOT NULL,
        CONSTRAINT FK_GCIA_TrackHist_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_TrackHist_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_TrackHist_Cliente_Unidad_Fecha
        ON [GCIA].[TrackingGPS_Historico](iIdCliente, iIdUnidad, dtFechaRegistroUTC DESC)
        INCLUDE (flLatitud, flLongitud, flRumbo, flVelocidad, bEstadoMotor, mNivelCombustible);
END
GO

IF OBJECT_ID(N'[GCIA].[TrackingGPS_TramasNoAsignadas]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_TramasNoAsignadas] (
        iIdTramaNoAsignada  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TramasNoAsig PRIMARY KEY,
        vchIMEI             VARCHAR(50)       NOT NULL,
        flUltimaLatitud     FLOAT             NOT NULL,
        flUltimaLongitud    FLOAT             NOT NULL,
        flUltimaVelocidad   FLOAT             NOT NULL CONSTRAINT DF_NoAsig_Vel DEFAULT (0),
        iTotalTramas        INT               NOT NULL CONSTRAINT DF_NoAsig_Cnt DEFAULT (1),
        dtPrimeraTramaUTC   DATETIME2(0)      NOT NULL CONSTRAINT DF_NoAsig_Prim DEFAULT (SYSUTCDATETIME()),
        dtUltimaTramaUTC    DATETIME2(0)      NOT NULL CONSTRAINT DF_NoAsig_Ult DEFAULT (SYSUTCDATETIME())
    );
    CREATE UNIQUE INDEX UQ_GCIA_TramasNoAsig_IMEI ON [GCIA].[TrackingGPS_TramasNoAsignadas](vchIMEI);
END
GO

IF OBJECT_ID(N'[GCIA].[TrackingGPS_Links]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_Links] (
        iIdLink          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TrackLinks PRIMARY KEY,
        iIdCliente       INT               NOT NULL,
        iIdUnidad        INT               NOT NULL,
        vchUUID          VARCHAR(50)       NOT NULL,
        vchDestinatario  VARCHAR(150)      NULL,
        dtFechaInicioUTC DATETIME2(0)      NOT NULL,
        dtFechaFinUTC    DATETIME2(0)      NOT NULL,
        bHabilitado      BIT               NOT NULL CONSTRAINT DF_Links_Hab DEFAULT (1),
        dtFechaAltaUTC   DATETIME2(0)      NOT NULL CONSTRAINT DF_Links_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta   INT               NULL,
        CONSTRAINT FK_GCIA_Links_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Links_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Links_UUID ON [GCIA].[TrackingGPS_Links](vchUUID);
    CREATE INDEX IX_GCIA_Links_Cliente ON [GCIA].[TrackingGPS_Links](iIdCliente, bHabilitado);
END
GO

-- =========================================================================================
-- BLOQUE 4: BITÁCORA OPERATIVA (INCIDENCIAS, COMBUSTIBLE, MANTENIMIENTO, ODÓMETRO, FOTOS, IA)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[ContadorKilometraje]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ContadorKilometraje] (
        iIdContadorKilometraje   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ContadorKm PRIMARY KEY,
        iIdCliente               INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        flKilometrajeAcumulado   FLOAT             NOT NULL CONSTRAINT DF_Km_Acum DEFAULT (0),
        vchFuenteActualizacion   VARCHAR(30)       NOT NULL CONSTRAINT DF_Km_Fuente DEFAULT ('GPS'),
        dtUltimaActualizacionUTC DATETIME2(0)      NOT NULL CONSTRAINT DF_Km_Fecha DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_ContadorKm_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_ContadorKm_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT UQ_GCIA_ContadorKm_Unidad   UNIQUE (iIdUnidad)
    );
    CREATE INDEX IX_GCIA_ContadorKm_Cliente ON [GCIA].[ContadorKilometraje](iIdCliente);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades_Planes_Mantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades_Planes_Mantenimiento] (
        iIdPlanMantenimiento     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_PlanesMant PRIMARY KEY,
        iIdCliente               INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        vchNombreServicio        VARCHAR(150)      NOT NULL,
        flIntervaloKm            FLOAT             NOT NULL,
        flKmUltimoServicio       FLOAT             NOT NULL CONSTRAINT DF_Plan_Ult DEFAULT (0),
        flKmProximoServicio      FLOAT             NOT NULL,
        flKmAvisoAnticipado      FLOAT             NOT NULL CONSTRAINT DF_Plan_Aviso DEFAULT (500),
        dtUltimaAlertaEnviadaUTC DATETIME2(0)      NULL,
        vchUltimoEstatusAlertado VARCHAR(20)       NULL,
        bActivo                  BIT               NOT NULL CONSTRAINT DF_Plan_Activo DEFAULT (1),
        dtFechaAltaUTC           DATETIME2(0)      NOT NULL CONSTRAINT DF_Plan_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Planes_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Planes_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE INDEX IX_GCIA_Planes_Cliente_Unidad ON [GCIA].[Unidades_Planes_Mantenimiento](iIdCliente, iIdUnidad, bActivo);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraIncidencias]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraIncidencias] (
        iIdBitacoraIncidencia INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitIncidencias PRIMARY KEY,
        iIdCliente            INT               NOT NULL,
        iIdUnidad             INT               NOT NULL,
        iIdOperador           INT               NULL,
        iIdTipoIncidencia     INT               NOT NULL,
        vchSeveridad          VARCHAR(20)       NOT NULL CONSTRAINT DF_Inc_Sev DEFAULT ('Media')
            CONSTRAINT CK_GCIA_Inc_Severidad CHECK (vchSeveridad IN ('Baja', 'Media', 'Alta', 'Critica')),
        vchEstatus            VARCHAR(20)       NOT NULL CONSTRAINT DF_Inc_Est DEFAULT ('Abierta')
            CONSTRAINT CK_GCIA_Inc_Estatus CHECK (vchEstatus IN ('Abierta', 'EnAtencion', 'Resuelta', 'Cerrada')),
        vchTitulo             VARCHAR(150)      NOT NULL,
        vchDescripcion        VARCHAR(1000)     NOT NULL,
        dtFechaIncidenciaUTC  DATETIME2(0)      NOT NULL CONSTRAINT DF_Inc_Fecha DEFAULT (SYSUTCDATETIME()),
        flKilometraje         FLOAT             NULL,
        flLatitud             FLOAT             NULL,
        flLongitud            FLOAT             NULL,
        mCostoEstimado        DECIMAL(18,2)     NOT NULL CONSTRAINT DF_Inc_Costo DEFAULT (0),
        vchResolucion         VARCHAR(1000)     NULL,
        vchUrlEvidencia       VARCHAR(500)      NULL,
        iIdUsuarioAlta        INT               NOT NULL,
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_Inc_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioCierre      INT               NULL,
        dtFechaCierreUTC      DATETIME2(0)      NULL,
        CONSTRAINT FK_GCIA_Inc_Clientes   FOREIGN KEY (iIdCliente)        REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Inc_Unidades   FOREIGN KEY (iIdUnidad)         REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Inc_Operador   FOREIGN KEY (iIdOperador)       REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Inc_Tipo       FOREIGN KEY (iIdTipoIncidencia) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Inc_UsuAlta    FOREIGN KEY (iIdUsuarioAlta)    REFERENCES [GCIA].[Usuarios](iIdUsuario),
        CONSTRAINT FK_GCIA_Inc_UsuCierre  FOREIGN KEY (iIdUsuarioCierre)  REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Inc_Cliente_Estatus_Fecha
        ON [GCIA].[BitacoraIncidencias](iIdCliente, vchEstatus, dtFechaIncidenciaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraCombustible]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraCombustible] (
        iIdBitacoraCombustible  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitComb PRIMARY KEY,
        iIdCliente              INT               NOT NULL,
        iIdUnidad               INT               NOT NULL,
        iIdOperador             INT               NULL,
        dtFechaCargaUTC         DATETIME2(0)      NOT NULL,
        mCantidadLitros         DECIMAL(12,3)     NOT NULL,
        mCosto                  DECIMAL(18,2)     NOT NULL,
        mPrecioPorLitro         AS (CASE WHEN mCantidadLitros > 0 THEN CAST(mCosto / mCantidadLitros AS DECIMAL(12,2)) ELSE 0 END) PERSISTED,
        flKilometraje           FLOAT             NOT NULL,
        flKmRecorridos          FLOAT             NOT NULL CONSTRAINT DF_Comb_KmRec DEFAULT (0),
        flRendimientoKmPorLitro FLOAT             NOT NULL CONSTRAINT DF_Comb_Rend DEFAULT (0),
        bAnomaliaDetectada      BIT               NOT NULL CONSTRAINT DF_Comb_Anom DEFAULT (0),
        vchEstacion             VARCHAR(150)      NULL,
        vchFolioTicket          VARCHAR(80)       NULL,
        vchUrlComprobante       VARCHAR(500)      NULL,
        vchObservaciones        VARCHAR(500)      NULL,
        iIdUsuarioAlta          INT               NULL,
        dtFechaAltaUTC          DATETIME2(0)      NOT NULL CONSTRAINT DF_Comb_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Comb_Clientes FOREIGN KEY (iIdCliente)     REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Comb_Unidades FOREIGN KEY (iIdUnidad)      REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Comb_Operador FOREIGN KEY (iIdOperador)    REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Comb_UsuAlta  FOREIGN KEY (iIdUsuarioAlta) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Comb_Cliente_Unidad_Fecha
        ON [GCIA].[BitacoraCombustible](iIdCliente, iIdUnidad, dtFechaCargaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraMantenimiento] (
        iIdBitacoraMantenimiento INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitMant PRIMARY KEY,
        iIdCliente               INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        iIdTipoMantenimiento     INT               NOT NULL,
        iIdPlanMantenimiento     INT               NULL,
        vchTallerOProveedor      VARCHAR(150)      NULL,
        vchDescripcion           VARCHAR(1000)     NOT NULL,
        dtFechaMantenimientoUTC  DATETIME2(0)      NOT NULL,
        flKilometraje            FLOAT             NOT NULL,
        mCosto                   DECIMAL(18,2)     NOT NULL CONSTRAINT DF_Mant_Costo DEFAULT (0),
        vchUrlComprobante        VARCHAR(500)      NULL,
        iIdUsuarioAlta           INT               NULL,
        dtFechaAltaUTC           DATETIME2(0)      NOT NULL CONSTRAINT DF_Mant_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Mant_Clientes FOREIGN KEY (iIdCliente)           REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Mant_Unidades FOREIGN KEY (iIdUnidad)            REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Mant_Tipo     FOREIGN KEY (iIdTipoMantenimiento) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Mant_Plan     FOREIGN KEY (iIdPlanMantenimiento) REFERENCES [GCIA].[Unidades_Planes_Mantenimiento](iIdPlanMantenimiento),
        CONSTRAINT FK_GCIA_Mant_UsuAlta  FOREIGN KEY (iIdUsuarioAlta)       REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Mant_Cliente_Unidad_Fecha
        ON [GCIA].[BitacoraMantenimiento](iIdCliente, iIdUnidad, dtFechaMantenimientoUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[ImagenesRegistro]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ImagenesRegistro] (
        iIdImagen       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Imagenes PRIMARY KEY,
        iIdCliente      INT               NOT NULL,
        vchTablaOrigen  VARCHAR(100)      NOT NULL,
        iIdRegistro     INT               NOT NULL,
        vchUrlImagen    NVARCHAR(500)     NOT NULL,
        vchBlobName     NVARCHAR(300)     NULL,
        vchDescripcion  NVARCHAR(200)     NULL,
        iOrden          INT               NOT NULL CONSTRAINT DF_Img_Orden DEFAULT (1),
        bActivo         BIT               NOT NULL CONSTRAINT DF_Img_Activo DEFAULT (1),
        iIdUsuarioAlta  INT               NULL,
        dtFechaAltaUTC  DATETIME2(0)      NOT NULL CONSTRAINT DF_Img_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Img_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_Img_Cliente_Origen ON [GCIA].[ImagenesRegistro](iIdCliente, vchTablaOrigen, iIdRegistro);
END
GO

IF OBJECT_ID(N'[GCIA].[IA_Consumo_Bitacora]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[IA_Consumo_Bitacora] (
        iIdIaConsumo       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_IaConsumo PRIMARY KEY,
        iIdCliente         INT               NOT NULL,
        iIdUsuario         INT               NULL,
        vchTipoOperacion   VARCHAR(30)       NOT NULL,
        vchHashContexto    VARCHAR(64)       NOT NULL,
        vchModelo          VARCHAR(80)       NOT NULL,
        iTokensEntrada     INT               NOT NULL CONSTRAINT DF_Ia_TokIn DEFAULT (0),
        iTokensSalida      INT               NOT NULL CONSTRAINT DF_Ia_TokOut DEFAULT (0),
        iTokensTotal       INT               NOT NULL CONSTRAINT DF_Ia_TokTot DEFAULT (0),
        mCostoRealUSD      DECIMAL(12,6)     NOT NULL CONSTRAINT DF_Ia_Usd DEFAULT (0),
        mCostoCobroMXN     DECIMAL(12,4)     NOT NULL CONSTRAINT DF_Ia_Mxn DEFAULT (0),
        bDesdeCache        BIT               NOT NULL CONSTRAINT DF_Ia_Cache DEFAULT (0),
        nvchPregunta       NVARCHAR(500)     NULL,
        nvchRespuestaCache NVARCHAR(MAX)     NULL,
        dtFechaRegistroUTC DATETIME2(0)      NOT NULL CONSTRAINT DF_Ia_Fecha DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_IaConsumo_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_IaConsumo_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_IaConsumo_Cliente_Hash ON [GCIA].[IA_Consumo_Bitacora](iIdCliente, vchHashContexto, dtFechaRegistroUTC DESC);
END
GO

-- =========================================================================================
-- BLOQUE 5: TIPOS DEFINIDOS POR EL USUARIO (UDTT DT*) PARA TVP ENGRAMA
-- =========================================================================================

IF TYPE_ID(N'[GCIA].[DT_ModuloAsignacion]') IS NULL
BEGIN
    CREATE TYPE [GCIA].[DT_ModuloAsignacion] AS TABLE (
        iIdModulo INT NOT NULL,
        bActivo   BIT NOT NULL
    );
END
GO

-- =========================================================================================
-- BLOQUE 6: STORED PROCEDURES COMPLETOS CON AISLAMIENTO ESTRICTO POR @iIdCliente
-- =========================================================================================

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetLoginData]
-- Propósito: Obtiene datos del usuario y su Cliente (LEFT JOIN para permitir SuperAdmin
--            con iIdCliente NULL) para autenticación JWT.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetLoginData]
(
    @vchEmail VARCHAR(150)
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 1
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUsuario,
        ISNULL(u.iIdCliente, 0) AS iIdCliente,
        u.vchNombre,
        u.vchApellido,
        u.vchEmail,
        u.vchPasswordHash,
        u.vchRol,
        u.bRequiereCambioPassword,
        u.bActivo AS bUsuarioActivo,
        ISNULL(c.vchRazonSocial, 'Plataforma GeoConecta') AS vchRazonSocial,
        ISNULL(c.vchNombreComercial, 'GeoConecta Global') AS vchNombreCliente,
        CASE WHEN u.vchRol = 'SuperAdmin' THEN CAST(1 AS BIT) ELSE ISNULL(c.bActivo, 0) END AS bClienteActivo,
        CASE WHEN u.vchRol = 'SuperAdmin' THEN 'Activa' ELSE ISNULL(c.vchEstatusSuscripcion, 'Inactiva') END AS vchEstatusSuscripcion
    FROM [GCIA].[Usuarios] u WITH(NOLOCK)
    LEFT JOIN [GCIA].[Clientes] c WITH(NOLOCK) ON u.iIdCliente = c.iIdCliente
    WHERE u.vchEmail = LTRIM(RTRIM(@vchEmail));
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveRefreshToken]
-- Propósito: Persiste el hash SHA-256 de un Refresh Token opaco rotativo.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveRefreshToken]
(
    @iIdUsuario   INT,
    @vchTokenHash VARCHAR(128),
    @dtExpiraUTC  DATETIME2(0),
    @vchIpOrigen  VARCHAR(64) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        INSERT INTO [GCIA].[Usuarios_RefreshTokens] (iIdUsuario, vchTokenHash, dtExpiraUTC, vchIpOrigen)
        VALUES (@iIdUsuario, @vchTokenHash, @dtExpiraUTC, @vchIpOrigen);

        UPDATE [GCIA].[Usuarios]
        SET dtUltimoAccesoUTC = SYSUTCDATETIME()
        WHERE iIdUsuario = @iIdUsuario;

        SELECT CAST(1 AS BIT) AS bResult, 'Refresh token registrado.' AS vchMessage,
               CAST(SCOPE_IDENTITY() AS BIGINT) AS iIdRefreshToken;
    END TRY
    BEGIN CATCH
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveRefreshToken: ', ERROR_MESSAGE()) AS vchMessage,
               CAST(-1 AS BIGINT) AS iIdRefreshToken;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spValidateAndRotateRefreshToken]
-- Propósito: Valida el hash del Refresh Token activo, detecta reuso, revoca el anterior
--            e inserta el nuevo hash de manera atómica, devolviendo el email del usuario.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spValidateAndRotateRefreshToken]
(
    @vchTokenHashActual VARCHAR(128),
    @vchNuevoTokenHash  VARCHAR(128),
    @dtNuevaExpiraUTC   DATETIME2(0),
    @vchIpOrigen        VARCHAR(64) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdRefreshToken BIGINT = -1, @iIdUsuario INT = -1, @dtExpiraUTC DATETIME2(0),
            @dtRevocadoUTC DATETIME2(0), @vchEmail VARCHAR(150) = '';

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT TOP 1
            @iIdRefreshToken = rt.iIdRefreshToken,
            @iIdUsuario = rt.iIdUsuario,
            @dtExpiraUTC = rt.dtExpiraUTC,
            @dtRevocadoUTC = rt.dtRevocadoUTC,
            @vchEmail = u.vchEmail
        FROM [GCIA].[Usuarios_RefreshTokens] rt WITH(UPDLOCK, ROWLOCK)
        INNER JOIN [GCIA].[Usuarios] u WITH(NOLOCK) ON u.iIdUsuario = rt.iIdUsuario
        WHERE rt.vchTokenHash = @vchTokenHashActual;

        IF @iIdRefreshToken <= 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS bResult, 'Refresh token inválido o inexistente.' AS vchMessage,
                   -1 AS iIdUsuario, '' AS vchEmail;
            RETURN;
        END

        -- Detección de reuso de token ya revocado: revocar toda la familia de tokens del usuario
        IF @dtRevocadoUTC IS NOT NULL
        BEGIN
            UPDATE [GCIA].[Usuarios_RefreshTokens]
            SET dtRevocadoUTC = SYSUTCDATETIME()
            WHERE iIdUsuario = @iIdUsuario AND dtRevocadoUTC IS NULL;

            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS bResult, 'Refresh token revocado o reutilizado; sesión cerrada por seguridad.' AS vchMessage,
                   -1 AS iIdUsuario, '' AS vchEmail;
            RETURN;
        END

        IF @dtExpiraUTC < SYSUTCDATETIME()
        BEGIN
            UPDATE [GCIA].[Usuarios_RefreshTokens]
            SET dtRevocadoUTC = SYSUTCDATETIME()
            WHERE iIdRefreshToken = @iIdRefreshToken;

            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS bResult, 'El refresh token ha expirado.' AS vchMessage,
                   -1 AS iIdUsuario, '' AS vchEmail;
            RETURN;
        END

        UPDATE [GCIA].[Usuarios_RefreshTokens]
        SET dtRevocadoUTC = SYSUTCDATETIME(),
            vchReemplazadoPor = @vchNuevoTokenHash
        WHERE iIdRefreshToken = @iIdRefreshToken;

        INSERT INTO [GCIA].[Usuarios_RefreshTokens] (iIdUsuario, vchTokenHash, dtExpiraUTC, vchIpOrigen)
        VALUES (@iIdUsuario, @vchNuevoTokenHash, @dtNuevaExpiraUTC, @vchIpOrigen);

        UPDATE [GCIA].[Usuarios]
        SET dtUltimoAccesoUTC = SYSUTCDATETIME()
        WHERE iIdUsuario = @iIdUsuario;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Refresh token rotado exitosamente.' AS vchMessage,
               @iIdUsuario AS iIdUsuario, @vchEmail AS vchEmail;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spValidateAndRotateRefreshToken: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdUsuario, '' AS vchEmail;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spRevokeRefreshToken]
-- Propósito: Revoca un refresh token específico o todos los tokens activos de un usuario.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spRevokeRefreshToken]
(
    @vchTokenHash VARCHAR(128) = '',
    @iIdUsuario   INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE [GCIA].[Usuarios_RefreshTokens]
    SET dtRevocadoUTC = SYSUTCDATETIME()
    WHERE dtRevocadoUTC IS NULL
      AND (
          (@vchTokenHash <> '' AND vchTokenHash = @vchTokenHash)
          OR (@iIdUsuario > 0 AND iIdUsuario = @iIdUsuario)
      );

    SELECT CAST(1 AS BIT) AS bResult, 'Sesión cerrada y tokens revocados.' AS vchMessage;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spCambiarPasswordUsuario]
-- Propósito: Actualiza el hash PBKDF2 del usuario autenticado y limpia bRequiereCambioPassword.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spCambiarPasswordUsuario]
(
    @iIdUsuario      INT,
    @vchPasswordHash VARCHAR(255)
)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WHERE iIdUsuario = @iIdUsuario AND bActivo = 1)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Usuario no encontrado o inactivo.' AS vchMessage;
        RETURN;
    END

    UPDATE [GCIA].[Usuarios] WITH(ROWLOCK)
    SET vchPasswordHash         = @vchPasswordHash,
        bRequiereCambioPassword = 0,
        dtFechaModificaUTC      = SYSUTCDATETIME(),
        iIdUsuarioModifica      = @iIdUsuario
    WHERE iIdUsuario = @iIdUsuario;

    -- Revocar refresh tokens anteriores tras cambio de contraseña
    UPDATE [GCIA].[Usuarios_RefreshTokens]
    SET dtRevocadoUTC = SYSUTCDATETIME()
    WHERE iIdUsuario = @iIdUsuario AND dtRevocadoUTC IS NULL;

    SELECT CAST(1 AS BIT) AS bResult, 'Contraseña actualizada correctamente.' AS vchMessage;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetClientesResumen]
-- Propósito: Lista clientes con métricas agregadas (exclusivo SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetClientesResumen]
(
    @iIdCliente       INT = -1,
    @vchTextoBusqueda VARCHAR(150) = ''
)
AS
BEGIN
    SET NOCOUNT ON;

    SET @vchTextoBusqueda = LTRIM(RTRIM(ISNULL(@vchTextoBusqueda, '')));

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        c.iIdCliente,
        c.vchRfc,
        c.vchRazonSocial,
        c.vchNombreComercial,
        c.vchEmail,
        ISNULL(c.vchEmailAlertas, '') AS vchEmailAlertas,
        ISNULL(c.vchTelefono, '') AS vchTelefono,
        ISNULL(c.vchWeb, '') AS vchWeb,
        c.vchZonaHoraria,
        c.iLimiteUnidades,
        c.iLimiteUsuarios,
        c.vchEstatusSuscripcion,
        c.bActivo,
        c.dtFechaAltaUTC,
        (SELECT COUNT(1) FROM [GCIA].[Unidades] u WITH(NOLOCK) WHERE u.iIdCliente = c.iIdCliente AND u.bHabilitado = 1) AS iTotalUnidades,
        (SELECT COUNT(1) FROM [GCIA].[Usuarios] us WITH(NOLOCK) WHERE us.iIdCliente = c.iIdCliente AND us.bActivo = 1) AS iTotalUsuarios,
        (SELECT COUNT(1) FROM [GCIA].[BitacoraIncidencias] inc WITH(NOLOCK) WHERE inc.iIdCliente = c.iIdCliente AND inc.vchEstatus IN ('Abierta', 'EnAtencion')) AS iIncidenciasAbiertas
    FROM [GCIA].[Clientes] c WITH(NOLOCK)
    WHERE (@iIdCliente <= 0 OR c.iIdCliente = @iIdCliente)
      AND (@vchTextoBusqueda = ''
           OR c.vchNombreComercial LIKE '%' + @vchTextoBusqueda + '%'
           OR c.vchRazonSocial LIKE '%' + @vchTextoBusqueda + '%'
           OR c.vchRfc LIKE '%' + @vchTextoBusqueda + '%'
           OR c.vchEmail LIKE '%' + @vchTextoBusqueda + '%')
    ORDER BY c.bActivo DESC, c.vchNombreComercial ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveCliente]
-- Propósito: Inserta o actualiza los datos maestros y límites comerciales de un Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveCliente]
(
    @iIdCliente            INT,
    @vchRfc                VARCHAR(20) = '',
    @vchRazonSocial        VARCHAR(200),
    @vchNombreComercial    VARCHAR(200),
    @vchEmail              VARCHAR(150),
    @vchEmailAlertas       VARCHAR(150) = NULL,
    @vchTelefono           VARCHAR(30) = NULL,
    @vchWeb                VARCHAR(200) = NULL,
    @vchZonaHoraria        VARCHAR(80) = 'America/Mexico_City',
    @iLimiteUnidades       INT = 25,
    @iLimiteUsuarios       INT = 15,
    @vchEstatusSuscripcion VARCHAR(30) = 'Activa',
    @bActivo               BIT = 1,
    @iIdUsuarioOperacion   INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF ISNULL(@iIdCliente, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[Clientes]
                (vchRfc, vchRazonSocial, vchNombreComercial, vchEmail, vchEmailAlertas, vchTelefono, vchWeb,
                 vchZonaHoraria, iLimiteUnidades, iLimiteUsuarios, vchEstatusSuscripcion, bActivo, iIdUsuarioAlta)
            VALUES
                (ISNULL(@vchRfc, ''), @vchRazonSocial, @vchNombreComercial, @vchEmail, COALESCE(NULLIF(@vchEmailAlertas, ''), @vchEmail),
                 @vchTelefono, @vchWeb, ISNULL(NULLIF(@vchZonaHoraria, ''), 'America/Mexico_City'),
                 CASE WHEN @iLimiteUnidades > 0 THEN @iLimiteUnidades ELSE 25 END,
                 CASE WHEN @iLimiteUsuarios > 0 THEN @iLimiteUsuarios ELSE 15 END,
                 ISNULL(NULLIF(@vchEstatusSuscripcion, ''), 'Activa'), @bActivo, @iIdUsuarioOperacion);

            SET @iIdCliente = SCOPE_IDENTITY();

            INSERT INTO [GCIA].[Clientes_Modulos] (iIdCliente, iIdModulo, bActivo)
            SELECT @iIdCliente, iIdModulo, 1
            FROM [GCIA].[Modulos]
            WHERE bActivo = 1 AND bExclusivoSuperAdmin = 0;
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdCliente)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'El cliente especificado no existe.' AS vchMessage, -1 AS iIdCliente;
                RETURN;
            END

            UPDATE [GCIA].[Clientes] WITH(ROWLOCK)
            SET vchRfc                = ISNULL(@vchRfc, ''),
                vchRazonSocial        = @vchRazonSocial,
                vchNombreComercial    = @vchNombreComercial,
                vchEmail              = @vchEmail,
                vchEmailAlertas       = COALESCE(NULLIF(@vchEmailAlertas, ''), @vchEmail),
                vchTelefono           = @vchTelefono,
                vchWeb                = @vchWeb,
                vchZonaHoraria        = ISNULL(NULLIF(@vchZonaHoraria, ''), 'America/Mexico_City'),
                iLimiteUnidades       = CASE WHEN @iLimiteUnidades > 0 THEN @iLimiteUnidades ELSE iLimiteUnidades END,
                iLimiteUsuarios       = CASE WHEN @iLimiteUsuarios > 0 THEN @iLimiteUsuarios ELSE iLimiteUsuarios END,
                vchEstatusSuscripcion = ISNULL(NULLIF(@vchEstatusSuscripcion, ''), vchEstatusSuscripcion),
                bActivo               = @bActivo,
                dtFechaModificaUTC    = SYSUTCDATETIME(),
                iIdUsuarioModifica    = @iIdUsuarioOperacion
            WHERE iIdCliente = @iIdCliente;
        END

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Cliente guardado correctamente.' AS vchMessage, @iIdCliente AS iIdCliente;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveCliente: ', ERROR_MESSAGE()) AS vchMessage, -1 AS iIdCliente;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spCambiarEstatusCliente]
-- Propósito: Cambia el estatus de suscripción (Activa/Prueba/Suspendida/Cancelada) y bActivo.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spCambiarEstatusCliente]
(
    @iIdCliente            INT,
    @vchEstatusSuscripcion VARCHAR(30),
    @bActivo               BIT,
    @iIdUsuarioOperacion   INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdCliente)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'El cliente especificado no existe.' AS vchMessage;
        RETURN;
    END

    UPDATE [GCIA].[Clientes] WITH(ROWLOCK)
    SET vchEstatusSuscripcion = @vchEstatusSuscripcion,
        bActivo               = @bActivo,
        dtFechaModificaUTC    = SYSUTCDATETIME(),
        iIdUsuarioModifica    = @iIdUsuarioOperacion
    WHERE iIdCliente = @iIdCliente;

    -- Si el cliente fue suspendido o cancelado, revocar refresh tokens activos de sus usuarios
    IF @bActivo = 0 OR @vchEstatusSuscripcion IN ('Suspendida', 'Cancelada')
    BEGIN
        UPDATE rt
        SET rt.dtRevocadoUTC = SYSUTCDATETIME()
        FROM [GCIA].[Usuarios_RefreshTokens] rt
        INNER JOIN [GCIA].[Usuarios] u ON u.iIdUsuario = rt.iIdUsuario
        WHERE u.iIdCliente = @iIdCliente AND rt.dtRevocadoUTC IS NULL;
    END

    SELECT CAST(1 AS BIT) AS bResult, 'Estatus del cliente actualizado correctamente.' AS vchMessage;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetClienteUsuarios]
-- Propósito: Lista usuarios pertenecientes a un Cliente específico.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetClienteUsuarios]
(
    @iIdCliente INT
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUsuario,
        u.iIdCliente,
        u.vchNombre,
        u.vchApellido,
        u.vchEmail,
        ISNULL(u.vchTelefono, '') AS vchTelefono,
        ISNULL(u.vchPuesto, '') AS vchPuesto,
        u.vchRol,
        u.bActivo,
        u.dtUltimoAccesoUTC,
        u.dtFechaAltaUTC
    FROM [GCIA].[Usuarios] u WITH(NOLOCK)
    WHERE u.iIdCliente = @iIdCliente
    ORDER BY u.iIdUsuario DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveAltaClienteCompleto]
-- Propósito: Alta atómica de un Cliente + Módulos + Usuario AdminCliente inicial.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveAltaClienteCompleto]
(
    @vchRfc               VARCHAR(20),
    @vchRazonSocial       VARCHAR(200),
    @vchNombreComercial   VARCHAR(200),
    @vchEmailEmpresa      VARCHAR(150),
    @vchTelefono          VARCHAR(30) = NULL,
    @iLimiteUnidades      INT = 25,
    @iLimiteUsuarios      INT = 15,
    @vchAdminNombre       VARCHAR(100),
    @vchAdminApellido     VARCHAR(100),
    @vchAdminEmail        VARCHAR(150),
    @vchAdminPasswordHash VARCHAR(255),
    @iIdUsuarioAlta       INT,
    @LstModulos           [GCIA].[DT_ModuloAsignacion] READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdCliente INT = -1, @iIdUsuarioAdmin INT = -1;

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WITH(NOLOCK) WHERE vchEmail = LTRIM(RTRIM(@vchAdminEmail)))
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Ya existe un usuario registrado con ese correo electrónico.' AS vchMessage,
                   -1 AS iIdCliente, -1 AS iIdUsuarioAdmin;
            RETURN;
        END

        BEGIN TRANSACTION;

        INSERT INTO [GCIA].[Clientes]
            (vchRfc, vchRazonSocial, vchNombreComercial, vchEmail, vchEmailAlertas, vchTelefono,
             iLimiteUnidades, iLimiteUsuarios, vchEstatusSuscripcion, bActivo, iIdUsuarioAlta)
        VALUES
            (ISNULL(@vchRfc, ''), @vchRazonSocial, @vchNombreComercial, @vchEmailEmpresa, @vchEmailEmpresa, @vchTelefono,
             CASE WHEN @iLimiteUnidades > 0 THEN @iLimiteUnidades ELSE 25 END,
             CASE WHEN @iLimiteUsuarios > 0 THEN @iLimiteUsuarios ELSE 15 END,
             'Activa', 1, @iIdUsuarioAlta);

        SET @iIdCliente = SCOPE_IDENTITY();

        INSERT INTO [GCIA].[Usuarios]
            (iIdCliente, vchNombre, vchApellido, vchEmail, vchPasswordHash, vchRol, bRequiereCambioPassword, bActivo, iIdUsuarioAlta)
        VALUES
            (@iIdCliente, @vchAdminNombre, ISNULL(@vchAdminApellido, ''), LTRIM(RTRIM(@vchAdminEmail)),
             @vchAdminPasswordHash, 'AdminCliente', 1, 1, @iIdUsuarioAlta);

        SET @iIdUsuarioAdmin = SCOPE_IDENTITY();

        IF EXISTS (SELECT 1 FROM @LstModulos)
        BEGIN
            INSERT INTO [GCIA].[Clientes_Modulos] (iIdCliente, iIdModulo, bActivo)
            SELECT @iIdCliente, m.iIdModulo, m.bActivo
            FROM @LstModulos m
            INNER JOIN [GCIA].[Modulos] cat ON cat.iIdModulo = m.iIdModulo AND cat.bExclusivoSuperAdmin = 0;
        END
        ELSE
        BEGIN
            INSERT INTO [GCIA].[Clientes_Modulos] (iIdCliente, iIdModulo, bActivo)
            SELECT @iIdCliente, iIdModulo, 1
            FROM [GCIA].[Modulos]
            WHERE bActivo = 1 AND bExclusivoSuperAdmin = 0;
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Cliente dado de alta exitosamente.' AS vchMessage,
               @iIdCliente AS iIdCliente, @iIdUsuarioAdmin AS iIdUsuarioAdmin;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult,
               CONCAT('spSaveAltaClienteCompleto: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdCliente, -1 AS iIdUsuarioAdmin;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetClienteModulos]
-- Propósito: Obtiene los módulos activos contratados por un Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetClienteModulos]
(
    @iIdCliente INT
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        m.iIdModulo,
        m.vchCodigo,
        m.vchNombre,
        ISNULL(cm.bActivo, 0) AS bActivo
    FROM [GCIA].[Modulos] m WITH(NOLOCK)
    LEFT JOIN [GCIA].[Clientes_Modulos] cm WITH(NOLOCK)
        ON cm.iIdModulo = m.iIdModulo AND cm.iIdCliente = @iIdCliente
    WHERE m.bActivo = 1 AND m.bExclusivoSuperAdmin = 0
    ORDER BY m.iOrden ASC, m.vchNombre ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetModulosCatalogo]
-- Propósito: Lista el catálogo oficial de módulos comerciales asignables a Clientes.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetModulosCatalogo]
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        m.iIdModulo,
        m.vchCodigo,
        m.vchNombre,
        ISNULL(m.nvchDescripcion, N'') AS nvchDescripcion,
        ISNULL(m.vchRutaMenu, '') AS vchRutaMenu,
        ISNULL(m.vchIcono, '') AS vchIcono,
        m.iOrden,
        m.bActivo,
        m.bExclusivoSuperAdmin
    FROM [GCIA].[Modulos] m WITH(NOLOCK)
    WHERE m.bActivo = 1 AND m.bExclusivoSuperAdmin = 0
    ORDER BY m.iOrden ASC, m.vchNombre ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveClienteModulos]
-- Propósito: Actualiza los módulos habilitados de un Cliente mediante TVP (SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveClienteModulos]
(
    @iIdCliente INT,
    @LstModulos [GCIA].[DT_ModuloAsignacion] READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdCliente)
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'El cliente especificado no existe.' AS vchMessage;
            RETURN;
        END

        BEGIN TRANSACTION;

        MERGE [GCIA].[Clientes_Modulos] AS tgt
        USING (
            SELECT m.iIdModulo, m.bActivo
            FROM @LstModulos m
            INNER JOIN [GCIA].[Modulos] cat ON cat.iIdModulo = m.iIdModulo AND cat.bExclusivoSuperAdmin = 0
        ) AS src ON tgt.iIdCliente = @iIdCliente AND tgt.iIdModulo = src.iIdModulo
        WHEN MATCHED THEN
            UPDATE SET bActivo = src.bActivo,
                       dtFechaCancelacion = CASE WHEN src.bActivo = 0 THEN SYSUTCDATETIME() ELSE NULL END
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, iIdModulo, bActivo)
            VALUES (@iIdCliente, src.iIdModulo, src.bActivo);

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Módulos del cliente actualizados correctamente.' AS vchMessage;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveClienteModulos: ', ERROR_MESSAGE()) AS vchMessage;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetUsuarios]
-- Propósito: Lista usuarios filtrados estrictamente por Cliente (o global para SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetUsuarios]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUsuario    INT = -1,
    @bSoloActivos  BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido para consultar usuarios.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUsuario,
        ISNULL(u.iIdCliente, 0) AS iIdCliente,
        ISNULL(c.vchNombreComercial, 'Plataforma GeoConecta') AS vchNombreCliente,
        u.vchNombre,
        u.vchApellido,
        u.vchEmail,
        ISNULL(u.vchTelefono, '') AS vchTelefono,
        ISNULL(u.vchPuesto, '') AS vchPuesto,
        u.vchRol,
        u.bRequiereCambioPassword,
        u.bActivo,
        u.dtUltimoAccesoUTC,
        u.dtFechaAltaUTC
    FROM [GCIA].[Usuarios] u WITH(NOLOCK)
    LEFT JOIN [GCIA].[Clientes] c WITH(NOLOCK) ON u.iIdCliente = c.iIdCliente
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente AND u.vchRol <> 'SuperAdmin'))
      AND (@iIdUsuario <= 0 OR u.iIdUsuario = @iIdUsuario)
      AND (@bSoloActivos = 0 OR u.bActivo = 1)
    ORDER BY u.bActivo DESC, u.vchNombre ASC, u.vchApellido ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveUsuario]
-- Propósito: Alta/edición de usuarios con validación de límite por Cliente y anti-escalación.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveUsuario]
(
    @iIdUsuario              INT,
    @iIdCliente              INT,
    @bEsSuperAdmin           BIT = 0,
    @vchNombre               VARCHAR(100),
    @vchApellido             VARCHAR(100) = '',
    @vchEmail                VARCHAR(150),
    @vchTelefono             VARCHAR(30) = NULL,
    @vchPuesto               VARCHAR(100) = NULL,
    @vchPasswordHash         VARCHAR(255) = NULL,
    @vchRol                  VARCHAR(30) = 'Operativo',
    @bRequiereCambioPassword BIT = 0,
    @bActivo                 BIT = 1,
    @iIdUsuarioOperacion     INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @vchEmail = LTRIM(RTRIM(ISNULL(@vchEmail, '')));

    BEGIN TRY
        IF (@bEsSuperAdmin = 0 AND @vchRol = 'SuperAdmin')
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'No tiene permisos para asignar el rol SuperAdmin.' AS vchMessage, -1 AS iIdUsuario;
            RETURN;
        END

        DECLARE @iIdClienteFinal INT = CASE WHEN @vchRol = 'SuperAdmin' THEN NULL ELSE @iIdCliente END;

        IF (@vchRol <> 'SuperAdmin' AND ISNULL(@iIdClienteFinal, 0) <= 0)
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Debe especificar un Cliente válido para el usuario.' AS vchMessage, -1 AS iIdUsuario;
            RETURN;
        END

        BEGIN TRANSACTION;

        IF ISNULL(@iIdUsuario, 0) <= 0
        BEGIN
            IF EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WHERE vchEmail = @vchEmail)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Ya existe un usuario con ese correo electrónico.' AS vchMessage, -1 AS iIdUsuario;
                RETURN;
            END

            IF ISNULL(@vchPasswordHash, '') = ''
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Debe proporcionar una contraseña inicial para el nuevo usuario.' AS vchMessage, -1 AS iIdUsuario;
                RETURN;
            END

            -- Validar límite comercial de usuarios del Cliente
            IF @iIdClienteFinal IS NOT NULL
            BEGIN
                DECLARE @iLimiteUsu INT = 15, @iActualesUsu INT = 0;
                SELECT @iLimiteUsu = iLimiteUsuarios FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdClienteFinal;
                SELECT @iActualesUsu = COUNT(1) FROM [GCIA].[Usuarios] WHERE iIdCliente = @iIdClienteFinal AND bActivo = 1;

                IF (@iActualesUsu >= @iLimiteUsu)
                BEGIN
                    ROLLBACK TRANSACTION;
                    SELECT CAST(0 AS BIT) AS bResult,
                           CONCAT('Ha alcanzado el límite contratado de ', @iLimiteUsu, ' usuarios activos.') AS vchMessage,
                           -1 AS iIdUsuario;
                    RETURN;
                END
            END

            INSERT INTO [GCIA].[Usuarios]
                (iIdCliente, vchNombre, vchApellido, vchEmail, vchTelefono, vchPuesto,
                 vchPasswordHash, vchRol, bRequiereCambioPassword, bActivo, iIdUsuarioAlta)
            VALUES
                (@iIdClienteFinal, @vchNombre, ISNULL(@vchApellido, ''), @vchEmail, @vchTelefono, @vchPuesto,
                 @vchPasswordHash, @vchRol, @bRequiereCambioPassword, @bActivo, @iIdUsuarioOperacion);

            SET @iIdUsuario = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (
                SELECT 1 FROM [GCIA].[Usuarios]
                WHERE iIdUsuario = @iIdUsuario
                  AND (@bEsSuperAdmin = 1 OR (iIdCliente = @iIdCliente AND vchRol <> 'SuperAdmin'))
            )
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el usuario no pertenece a su cliente.' AS vchMessage, -1 AS iIdUsuario;
                RETURN;
            END

            IF EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WHERE vchEmail = @vchEmail AND iIdUsuario <> @iIdUsuario)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'El correo electrónico ya está en uso por otro usuario.' AS vchMessage, -1 AS iIdUsuario;
                RETURN;
            END

            UPDATE [GCIA].[Usuarios] WITH(ROWLOCK)
            SET iIdCliente              = CASE WHEN @bEsSuperAdmin = 1 THEN @iIdClienteFinal ELSE iIdCliente END,
                vchNombre               = @vchNombre,
                vchApellido             = ISNULL(@vchApellido, ''),
                vchEmail                = @vchEmail,
                vchTelefono             = @vchTelefono,
                vchPuesto               = @vchPuesto,
                vchPasswordHash         = CASE WHEN ISNULL(@vchPasswordHash, '') <> '' THEN @vchPasswordHash ELSE vchPasswordHash END,
                vchRol                  = @vchRol,
                bRequiereCambioPassword = @bRequiereCambioPassword,
                bActivo                 = @bActivo,
                dtFechaModificaUTC      = SYSUTCDATETIME(),
                iIdUsuarioModifica      = @iIdUsuarioOperacion
            WHERE iIdUsuario = @iIdUsuario
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

            IF @bActivo = 0
            BEGIN
                UPDATE [GCIA].[Usuarios_RefreshTokens]
                SET dtRevocadoUTC = SYSUTCDATETIME()
                WHERE iIdUsuario = @iIdUsuario AND dtRevocadoUTC IS NULL;
            END
        END

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Usuario guardado correctamente.' AS vchMessage, @iIdUsuario AS iIdUsuario;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveUsuario: ', ERROR_MESSAGE()) AS vchMessage, -1 AS iIdUsuario;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spResetPasswordUsuario]
-- Propósito: Restablece la contraseña de un usuario dentro del mismo Cliente (o SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spResetPasswordUsuario]
(
    @iIdUsuario          INT,
    @iIdCliente          INT,
    @bEsSuperAdmin       BIT = 0,
    @vchPasswordHash     VARCHAR(255),
    @iIdUsuarioOperacion INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (
        SELECT 1 FROM [GCIA].[Usuarios]
        WHERE iIdUsuario = @iIdUsuario
          AND (@bEsSuperAdmin = 1 OR (iIdCliente = @iIdCliente AND vchRol <> 'SuperAdmin'))
    )
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el usuario no pertenece a su cliente.' AS vchMessage;
        RETURN;
    END

    UPDATE [GCIA].[Usuarios] WITH(ROWLOCK)
    SET vchPasswordHash         = @vchPasswordHash,
        bRequiereCambioPassword = 1,
        dtFechaModificaUTC      = SYSUTCDATETIME(),
        iIdUsuarioModifica      = @iIdUsuarioOperacion
    WHERE iIdUsuario = @iIdUsuario;

    UPDATE [GCIA].[Usuarios_RefreshTokens]
    SET dtRevocadoUTC = SYSUTCDATETIME()
    WHERE iIdUsuario = @iIdUsuario AND dtRevocadoUTC IS NULL;

    SELECT CAST(1 AS BIT) AS bResult, 'Contraseña restablecida correctamente.' AS vchMessage;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetOperadores]
-- Propósito: Lista operadores/choferes aislados por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetOperadores]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdOperador   INT = -1,
    @bSoloActivos  BIT = 1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido para consultar operadores.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        op.iIdOperador,
        op.iIdCliente,
        cl.vchNombreComercial AS vchNombreCliente,
        op.iIdUsuario,
        op.vchNombreCompleto,
        ISNULL(op.vchTelefono, '') AS vchTelefono,
        ISNULL(op.vchCurp, '') AS vchCurp,
        op.vchLicenciaNumero,
        ISNULL(op.vchLicenciaTipo, '') AS vchLicenciaTipo,
        op.dtLicenciaVigencia,
        ISNULL(op.vchTipoSangre, '') AS vchTipoSangre,
        ISNULL(op.vchContactoEmergencia, '') AS vchContactoEmergencia,
        ISNULL(op.vchTelefonoEmergencia, '') AS vchTelefonoEmergencia,
        op.bHabilitado,
        op.dtFechaAltaUTC
    FROM [GCIA].[Operadores] op WITH(NOLOCK)
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON op.iIdCliente = cl.iIdCliente
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR op.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND op.iIdCliente = @iIdCliente))
      AND (@iIdOperador <= 0 OR op.iIdOperador = @iIdOperador)
      AND (@bSoloActivos = 0 OR op.bHabilitado = 1)
    ORDER BY op.bHabilitado DESC, op.vchNombreCompleto ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveOperador]
-- Propósito: Inserta o actualiza un operador/chofer con guardia estricta por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveOperador]
(
    @iIdOperador           INT,
    @iIdCliente            INT,
    @bEsSuperAdmin         BIT = 0,
    @iIdUsuario            INT = NULL,
    @vchNombreCompleto     VARCHAR(200),
    @vchTelefono           VARCHAR(30) = NULL,
    @vchCurp               VARCHAR(18) = NULL,
    @vchLicenciaNumero     VARCHAR(50) = '',
    @vchLicenciaTipo       VARCHAR(30) = NULL,
    @dtLicenciaVigencia    DATE = NULL,
    @vchTipoSangre         VARCHAR(10) = NULL,
    @vchContactoEmergencia VARCHAR(150) = NULL,
    @vchTelefonoEmergencia VARCHAR(30) = NULL,
    @bHabilitado           BIT = 1,
    @iIdUsuarioOperacion   INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF ISNULL(@iIdCliente, 0) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage, -1 AS iIdOperador;
            RETURN;
        END

        IF (@iIdUsuario IS NOT NULL AND @iIdUsuario > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WHERE iIdUsuario = @iIdUsuario AND iIdCliente = @iIdCliente)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El usuario vinculado no pertenece a su cliente.' AS vchMessage, -1 AS iIdOperador;
                RETURN;
            END
        END
        ELSE SET @iIdUsuario = NULL;

        BEGIN TRANSACTION;

        IF ISNULL(@iIdOperador, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[Operadores]
                (iIdCliente, iIdUsuario, vchNombreCompleto, vchTelefono, vchCurp, vchLicenciaNumero,
                 vchLicenciaTipo, dtLicenciaVigencia, vchTipoSangre, vchContactoEmergencia, vchTelefonoEmergencia,
                 bHabilitado, iIdUsuarioAlta)
            VALUES
                (@iIdCliente, @iIdUsuario, LTRIM(RTRIM(@vchNombreCompleto)), @vchTelefono, UPPER(NULLIF(LTRIM(RTRIM(@vchCurp)), '')),
                 ISNULL(@vchLicenciaNumero, ''), @vchLicenciaTipo, @dtLicenciaVigencia, @vchTipoSangre,
                 @vchContactoEmergencia, @vchTelefonoEmergencia, @bHabilitado, @iIdUsuarioOperacion);

            SET @iIdOperador = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperador AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el operador no pertenece a su cliente.' AS vchMessage, -1 AS iIdOperador;
                RETURN;
            END

            UPDATE [GCIA].[Operadores] WITH(ROWLOCK)
            SET iIdUsuario            = @iIdUsuario,
                vchNombreCompleto     = LTRIM(RTRIM(@vchNombreCompleto)),
                vchTelefono           = @vchTelefono,
                vchCurp               = UPPER(NULLIF(LTRIM(RTRIM(@vchCurp)), '')),
                vchLicenciaNumero     = ISNULL(@vchLicenciaNumero, ''),
                vchLicenciaTipo       = @vchLicenciaTipo,
                dtLicenciaVigencia    = @dtLicenciaVigencia,
                vchTipoSangre         = @vchTipoSangre,
                vchContactoEmergencia = @vchContactoEmergencia,
                vchTelefonoEmergencia = @vchTelefonoEmergencia,
                bHabilitado           = @bHabilitado
            WHERE iIdOperador = @iIdOperador
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);
        END

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Operador guardado correctamente.' AS vchMessage, @iIdOperador AS iIdOperador;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveOperador: ', ERROR_MESSAGE()) AS vchMessage, -1 AS iIdOperador;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetUnidades]
-- Propósito: Lista unidades vehiculares con aislamiento estricto por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetUnidades]
(
    @iIdCliente          INT,
    @bEsSuperAdmin       BIT = 0,
    @iIdUnidad           INT = -1,
    @vchEstatusOperativo VARCHAR(25) = '',
    @bSoloActivas        BIT = 1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido para consultar unidades.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUnidad,
        u.iIdCliente,
        cl.vchNombreComercial AS vchNombreCliente,
        u.iIdTipoUnidad,
        ISNULL(c.vchDescripcion, '') AS vchTipoUnidad,
        u.iIdOperadorAsignado,
        ISNULL(op.vchNombreCompleto, '') AS vchNombreOperador,
        u.vchNumeroEconomico,
        u.vchPlacas,
        u.vchMarca,
        u.vchModelo,
        u.smAnio,
        ISNULL(u.vchColor, '') AS vchColor,
        ISNULL(u.vchVIN, '') AS vchVIN,
        ISNULL(u.vchNumeroMotor, '') AS vchNumeroMotor,
        ISNULL(u.vchIMEI, '') AS vchIMEI,
        ISNULL(u.vchTelefonoSimGPS, '') AS vchTelefonoSimGPS,
        ISNULL(u.vchAseguradora, '') AS vchAseguradora,
        ISNULL(u.vchPolizaSeguro, '') AS vchPolizaSeguro,
        u.dtVigenciaPoliza,
        u.vchEstatusOperativo,
        u.bHabilitado,
        u.dtFechaAltaUTC,
        ISNULL(ck.flKilometrajeAcumulado, 0) AS flKilometrajeActual,
        CASE WHEN up.dtFechaRegistroUTC IS NOT NULL AND DATEDIFF(MINUTE, up.dtFechaRegistroUTC, SYSUTCDATETIME()) <= 10
             THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS bEnLinea
    FROM [GCIA].[Unidades] u WITH(NOLOCK)
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
    LEFT JOIN [GCIA].[Catalogos] c WITH(NOLOCK) ON u.iIdTipoUnidad = c.iIdCatalogo
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdCliente = u.iIdCliente
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR u.iIdUnidad = @iIdUnidad)
      AND (@vchEstatusOperativo = '' OR u.vchEstatusOperativo = @vchEstatusOperativo)
      AND (@bSoloActivas = 0 OR u.bHabilitado = 1)
    ORDER BY u.vchNumeroEconomico ASC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveUnidad]
-- Propósito: Inserta/actualiza una unidad validando límite de unidades del Cliente,
--            pertenencia al cliente, operador del mismo cliente y unicidad placas/IMEI.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveUnidad]
(
    @iIdUnidad           INT,
    @iIdCliente          INT,
    @bEsSuperAdmin       BIT = 0,
    @iIdTipoUnidad       INT,
    @iIdOperadorAsignado INT = NULL,
    @vchNumeroEconomico  VARCHAR(50) = '',
    @vchPlacas           VARCHAR(20),
    @vchMarca            VARCHAR(100),
    @vchModelo           VARCHAR(100),
    @smAnio              SMALLINT,
    @vchColor            VARCHAR(40) = NULL,
    @vchVIN              VARCHAR(50) = NULL,
    @vchNumeroMotor      VARCHAR(60) = NULL,
    @vchIMEI             VARCHAR(50) = NULL,
    @vchTelefonoSimGPS   VARCHAR(30) = NULL,
    @vchAseguradora      VARCHAR(100) = NULL,
    @vchPolizaSeguro     VARCHAR(100) = NULL,
    @dtVigenciaPoliza    DATE = NULL,
    @vchEstatusOperativo VARCHAR(25) = 'Disponible',
    @bHabilitado         BIT = 1,
    @iIdUsuarioOperacion INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF ISNULL(@iIdCliente, 0) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage, -1 AS iIdUnidad;
            RETURN;
        END

        IF (@iIdOperadorAsignado IS NOT NULL AND @iIdOperadorAsignado > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperadorAsignado AND iIdCliente = @iIdCliente)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su cliente.' AS vchMessage, -1 AS iIdUnidad;
                RETURN;
            END
        END
        ELSE SET @iIdOperadorAsignado = NULL;

        SET @vchIMEI = NULLIF(LTRIM(RTRIM(@vchIMEI)), '');

        BEGIN TRANSACTION;

        IF ISNULL(@iIdUnidad, 0) <= 0
        BEGIN
            DECLARE @iLimite INT = 25, @iActuales INT = 0;
            SELECT @iLimite = iLimiteUnidades FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdCliente;
            SELECT @iActuales = COUNT(1) FROM [GCIA].[Unidades] WHERE iIdCliente = @iIdCliente AND bHabilitado = 1;

            IF (@iActuales >= @iLimite)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult,
                       CONCAT('Ha alcanzado el límite contratado de ', @iLimite, ' unidades. Contacte a soporte para ampliar su plan.') AS vchMessage,
                       -1 AS iIdUnidad;
                RETURN;
            END

            INSERT INTO [GCIA].[Unidades]
                (iIdCliente, iIdTipoUnidad, iIdOperadorAsignado, vchNumeroEconomico, vchPlacas, vchMarca, vchModelo,
                 smAnio, vchColor, vchVIN, vchNumeroMotor, vchIMEI, vchTelefonoSimGPS, vchAseguradora, vchPolizaSeguro,
                 dtVigenciaPoliza, vchEstatusOperativo, bHabilitado, iIdUsuarioAlta)
            VALUES
                (@iIdCliente, @iIdTipoUnidad, @iIdOperadorAsignado, ISNULL(@vchNumeroEconomico, ''), UPPER(LTRIM(RTRIM(@vchPlacas))),
                 @vchMarca, @vchModelo, @smAnio, @vchColor, @vchVIN, @vchNumeroMotor, @vchIMEI, @vchTelefonoSimGPS,
                 @vchAseguradora, @vchPolizaSeguro, @dtVigenciaPoliza, ISNULL(NULLIF(@vchEstatusOperativo, ''), 'Disponible'),
                 @bHabilitado, @iIdUsuarioOperacion);

            SET @iIdUnidad = SCOPE_IDENTITY();

            INSERT INTO [GCIA].[ContadorKilometraje] (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdCliente, @iIdUnidad, 0, 'Inicial');

            IF @vchIMEI IS NOT NULL
                DELETE FROM [GCIA].[TrackingGPS_TramasNoAsignadas] WHERE vchIMEI = @vchIMEI;
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage, -1 AS iIdUnidad;
                RETURN;
            END

            UPDATE [GCIA].[Unidades] WITH(ROWLOCK)
            SET iIdTipoUnidad       = @iIdTipoUnidad,
                iIdOperadorAsignado = @iIdOperadorAsignado,
                vchNumeroEconomico  = ISNULL(@vchNumeroEconomico, ''),
                vchPlacas           = UPPER(LTRIM(RTRIM(@vchPlacas))),
                vchMarca            = @vchMarca,
                vchModelo           = @vchModelo,
                smAnio              = @smAnio,
                vchColor            = @vchColor,
                vchVIN              = @vchVIN,
                vchNumeroMotor      = @vchNumeroMotor,
                vchIMEI             = @vchIMEI,
                vchTelefonoSimGPS   = @vchTelefonoSimGPS,
                vchAseguradora      = @vchAseguradora,
                vchPolizaSeguro     = @vchPolizaSeguro,
                dtVigenciaPoliza    = @dtVigenciaPoliza,
                vchEstatusOperativo = ISNULL(NULLIF(@vchEstatusOperativo, ''), vchEstatusOperativo),
                bHabilitado         = @bHabilitado,
                dtFechaModificaUTC  = SYSUTCDATETIME(),
                iIdUsuarioModifica  = @iIdUsuarioOperacion
            WHERE iIdUnidad = @iIdUnidad
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

            IF @vchIMEI IS NOT NULL
                DELETE FROM [GCIA].[TrackingGPS_TramasNoAsignadas] WHERE vchIMEI = @vchIMEI;
        END

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Unidad guardada correctamente.' AS vchMessage, @iIdUnidad AS iIdUnidad;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult,
               CASE WHEN ERROR_NUMBER() IN (2601, 2627)
                    THEN 'Ya existe una unidad activa con las mismas placas o el mismo IMEI GPS.'
                    ELSE CONCAT('spSaveUnidad: ', ERROR_MESSAGE()) END AS vchMessage,
               -1 AS iIdUnidad;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveTrackingData]
-- Propósito: Ingesta GPS desde Worker (Traccar/SinoTrack). Resuelve Unidad + Cliente por
--            IMEI, envía IMEIs desconocidos a cuarentena (NUNCA a Unidad #1), actualiza
--            snapshot de Torre de Control, acumula odómetro y evalúa alertas preventivas.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveTrackingData]
(
    @vchIMEI            VARCHAR(50),
    @flLatitud          FLOAT,
    @flLongitud         FLOAT,
    @flRumbo            FLOAT = 0,
    @flVelocidad        FLOAT = 0,
    @flDistanciaMetros  FLOAT = 0,
    @mNivelCombustible  DECIMAL(10,2) = 0,
    @bEstadoMotor       BIT = 0,
    @vchAlarma          VARCHAR(60) = NULL,
    @flNivelBateria     FLOAT = NULL,
    @dtFechaRegistroUTC DATETIME2(0) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaRegistroUTC IS NULL SET @dtFechaRegistroUTC = SYSUTCDATETIME();
    SET @vchIMEI = LTRIM(RTRIM(ISNULL(@vchIMEI, '')));

    DECLARE @iIdUnidad INT = -1, @iIdCliente INT = -1, @vchPlacas VARCHAR(20) = '',
            @vchEmailAlertas VARCHAR(150) = '', @iIdHistorico BIGINT = -1,
            @flKmAcumulado FLOAT = 0, @bAlertaMant BIT = 0, @vchDetalleAlerta VARCHAR(500) = '';

    BEGIN TRY
        SELECT TOP 1
            @iIdUnidad = u.iIdUnidad,
            @iIdCliente = u.iIdCliente,
            @vchPlacas = u.vchPlacas,
            @vchEmailAlertas = COALESCE(NULLIF(cl.vchEmailAlertas, ''), cl.vchEmail, '')
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
        WHERE u.vchIMEI = @vchIMEI
          AND u.bHabilitado = 1
          AND cl.bActivo = 1;

        IF @iIdUnidad <= 0
        BEGIN
            IF @vchIMEI <> ''
            BEGIN
                MERGE [GCIA].[TrackingGPS_TramasNoAsignadas] AS tgt
                USING (SELECT @vchIMEI AS vchIMEI) AS src ON tgt.vchIMEI = src.vchIMEI
                WHEN MATCHED THEN
                    UPDATE SET flUltimaLatitud = @flLatitud, flUltimaLongitud = @flLongitud,
                               flUltimaVelocidad = @flVelocidad, iTotalTramas = tgt.iTotalTramas + 1,
                               dtUltimaTramaUTC = @dtFechaRegistroUTC
                WHEN NOT MATCHED THEN
                    INSERT (vchIMEI, flUltimaLatitud, flUltimaLongitud, flUltimaVelocidad, iTotalTramas, dtPrimeraTramaUTC, dtUltimaTramaUTC)
                    VALUES (@vchIMEI, @flLatitud, @flLongitud, @flVelocidad, 1, @dtFechaRegistroUTC, @dtFechaRegistroUTC);
            END

            SELECT CAST(0 AS BIT) AS bResult, 'IMEI no asignado; trama enviada a cuarentena.' AS vchMessage,
                   CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdCliente,
                   CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
                   '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
            RETURN;
        END

        BEGIN TRANSACTION;

        INSERT INTO [GCIA].[TrackingGPS_Historico]
            (iIdCliente, iIdUnidad, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchAlarma, flNivelBateria, dtFechaRegistroUTC)
        VALUES
            (@iIdCliente, @iIdUnidad, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @flNivelBateria, @dtFechaRegistroUTC);

        SET @iIdHistorico = SCOPE_IDENTITY();

        MERGE [GCIA].[TrackingGPS_UltimaPosicion] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED AND @dtFechaRegistroUTC >= tgt.dtFechaRegistroUTC THEN
            UPDATE SET iIdCliente = @iIdCliente, iIdUltimoHistorico = @iIdHistorico,
                       flLatitud = @flLatitud, flLongitud = @flLongitud, flRumbo = @flRumbo,
                       flVelocidad = @flVelocidad, mNivelCombustible = @mNivelCombustible,
                       bEstadoMotor = @bEstadoMotor, vchUltimaAlarma = @vchAlarma,
                       dtFechaRegistroUTC = @dtFechaRegistroUTC
        WHEN NOT MATCHED THEN
            INSERT (iIdUnidad, iIdCliente, iIdUltimoHistorico, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchUltimaAlarma, dtFechaRegistroUTC)
            VALUES (@iIdUnidad, @iIdCliente, @iIdHistorico, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @dtFechaRegistroUTC);

        DECLARE @flDeltaKm FLOAT = CASE WHEN @flDistanciaMetros > 0 AND @flDistanciaMetros <= 50000 THEN (@flDistanciaMetros / 1000.0) ELSE 0 END;

        MERGE [GCIA].[ContadorKilometraje] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED THEN
            UPDATE SET flKilometrajeAcumulado = tgt.flKilometrajeAcumulado + @flDeltaKm,
                       vchFuenteActualizacion = 'GPS',
                       dtUltimaActualizacionUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdCliente, @iIdUnidad, @flDeltaKm, 'GPS');

        SELECT @flKmAcumulado = flKilometrajeAcumulado FROM [GCIA].[ContadorKilometraje] WHERE iIdUnidad = @iIdUnidad;

        SELECT TOP 1
            @bAlertaMant = 1,
            @vchDetalleAlerta = CONCAT(vchNombreServicio, ' (',
                CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END,
                ': ', CAST(ROUND(@flKmAcumulado, 1) AS VARCHAR(20)), ' / ', CAST(ROUND(flKmProximoServicio, 1) AS VARCHAR(20)), ' km)')
        FROM [GCIA].[Unidades_Planes_Mantenimiento]
        WHERE iIdUnidad = @iIdUnidad AND iIdCliente = @iIdCliente AND bActivo = 1
          AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado)
          AND (dtUltimaAlertaEnviadaUTC IS NULL OR DATEDIFF(HOUR, dtUltimaAlertaEnviadaUTC, SYSUTCDATETIME()) >= 24);

        IF @bAlertaMant = 1
        BEGIN
            UPDATE [GCIA].[Unidades_Planes_Mantenimiento]
            SET dtUltimaAlertaEnviadaUTC = SYSUTCDATETIME(),
                vchUltimoEstatusAlertado = CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END
            WHERE iIdUnidad = @iIdUnidad AND iIdCliente = @iIdCliente AND bActivo = 1
              AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Trama GPS procesada.' AS vchMessage,
               @iIdHistorico AS iIdHistorico, @iIdUnidad AS iIdUnidad, @iIdCliente AS iIdCliente,
               @flKmAcumulado AS flKilometrajeAcumulado, @bAlertaMant AS bAlertaMantenimiento,
               @vchDetalleAlerta AS vchDetalleAlerta, @vchEmailAlertas AS vchEmailAlertas, @vchPlacas AS vchPlacas;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveTrackingData: ', ERROR_MESSAGE()) AS vchMessage,
               CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdCliente,
               CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
               '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTorreControlUltimasPosiciones]
-- Propósito: Consulta ultrarrápida desde snapshot UltimaPosicion, 100% aislada por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTorreControlUltimasPosiciones]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        ISNULL(up.iIdUltimoHistorico, 0) AS iIdHistorico,
        u.iIdUnidad,
        u.iIdCliente,
        cl.vchNombreComercial AS vchNombreCliente,
        u.vchNumeroEconomico,
        u.vchPlacas,
        u.vchMarca,
        u.vchModelo,
        u.smAnio,
        ISNULL(u.vchIMEI, '') AS vchIMEI,
        u.vchEstatusOperativo,
        ISNULL(op.vchNombreCompleto, 'Sin asignar') AS vchNombreOperador,
        ISNULL(up.flLatitud, 0) AS flLatitud,
        ISNULL(up.flLongitud, 0) AS flLongitud,
        ISNULL(up.flRumbo, 0) AS flRumbo,
        ISNULL(up.flVelocidad, 0) AS flVelocidad,
        ISNULL(up.mNivelCombustible, 0) AS mNivelCombustible,
        ISNULL(up.bEstadoMotor, 0) AS bEstadoMotor,
        up.dtFechaRegistroUTC,
        ISNULL(ck.flKilometrajeAcumulado, 0) AS flKilometrajeActual,
        CASE WHEN up.dtFechaRegistroUTC IS NOT NULL AND DATEDIFF(MINUTE, up.dtFechaRegistroUTC, SYSUTCDATETIME()) <= 10
             THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS bEnLinea,
        ISNULL(DATEDIFF(MINUTE, up.dtFechaRegistroUTC, SYSUTCDATETIME()), 9999) AS iMinutosSinReporte
    FROM [GCIA].[Unidades] u WITH(NOLOCK)
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdCliente = u.iIdCliente
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    WHERE u.bHabilitado = 1
      AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))
    ORDER BY bEnLinea DESC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTrackingHistoricoRuta]
-- Propósito: Consulta recorrido histórico por fechas o últimas N posiciones con guardia Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTrackingHistoricoRuta]
(
    @iIdCliente        INT,
    @bEsSuperAdmin     BIT = 0,
    @iIdUnidad         INT,
    @dtFechaInicioUTC  DATETIME2(0) = NULL,
    @dtFechaFinUTC     DATETIME2(0) = NULL,
    @iTop              INT = 500
)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (
        SELECT 1 FROM [GCIA].[Unidades] WITH(NOLOCK)
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente)
    )
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage;
        RETURN;
    END

    IF ISNULL(@iTop, 0) <= 0 OR @iTop > 2000 SET @iTop = 500;

    ;WITH Puntos AS (
        SELECT TOP (@iTop)
            h.iIdHistorico,
            h.iIdUnidad,
            h.flLatitud,
            h.flLongitud,
            h.flRumbo,
            h.flVelocidad,
            h.mNivelCombustible,
            h.bEstadoMotor,
            ISNULL(h.vchAlarma, '') AS vchAlarma,
            h.dtFechaRegistroUTC
        FROM [GCIA].[TrackingGPS_Historico] h WITH(NOLOCK)
        WHERE h.iIdUnidad = @iIdUnidad
          AND (@bEsSuperAdmin = 1 OR h.iIdCliente = @iIdCliente)
          AND (@dtFechaInicioUTC IS NULL OR h.dtFechaRegistroUTC >= @dtFechaInicioUTC)
          AND (@dtFechaFinUTC IS NULL OR h.dtFechaRegistroUTC <= @dtFechaFinUTC)
        ORDER BY h.dtFechaRegistroUTC DESC, h.iIdHistorico DESC
    )
    SELECT CAST(1 AS BIT) AS bResult, '' AS vchMessage, *
    FROM Puntos
    ORDER BY dtFechaRegistroUTC ASC, iIdHistorico ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTrackingLinks]
-- Propósito: Lista enlaces temporales de rastreo por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTrackingLinks]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        l.iIdLink,
        l.iIdCliente,
        l.iIdUnidad,
        l.vchUUID,
        ISNULL(l.vchDestinatario, '') AS vchDestinatario,
        l.dtFechaInicioUTC,
        l.dtFechaFinUTC,
        l.bHabilitado,
        l.dtFechaAltaUTC,
        u.vchPlacas,
        u.vchMarca,
        u.vchModelo,
        cl.vchNombreComercial AS vchNombreCliente
    FROM [GCIA].[TrackingGPS_Links] l WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON l.iIdUnidad = u.iIdUnidad
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON l.iIdCliente = cl.iIdCliente
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR l.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND l.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR l.iIdUnidad = @iIdUnidad)
    ORDER BY l.dtFechaAltaUTC DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveTrackingLink]
-- Propósito: Crea o actualiza un enlace temporal de rastreo validando pertenencia de unidad.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveTrackingLink]
(
    @iIdLink             INT,
    @iIdCliente          INT,
    @bEsSuperAdmin       BIT = 0,
    @iIdUnidad           INT,
    @vchUUID             VARCHAR(50) = '',
    @vchDestinatario     VARCHAR(150) = NULL,
    @dtFechaInicioUTC    DATETIME2(0),
    @dtFechaFinUTC       DATETIME2(0),
    @bHabilitado         BIT = 1,
    @iIdUsuarioOperacion INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdClienteUnidad INT = -1;

    BEGIN TRY
        SELECT @iIdClienteUnidad = iIdCliente
        FROM [GCIA].[Unidades] WITH(NOLOCK)
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

        IF ISNULL(@iIdClienteUnidad, -1) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
                   -1 AS iIdLink, '' AS vchUUID;
            RETURN;
        END

        IF ISNULL(LTRIM(RTRIM(@vchUUID)), '') = ''
            SET @vchUUID = LOWER(CONVERT(VARCHAR(50), NEWID()));

        BEGIN TRANSACTION;

        IF ISNULL(@iIdLink, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[TrackingGPS_Links]
                (iIdCliente, iIdUnidad, vchUUID, vchDestinatario, dtFechaInicioUTC, dtFechaFinUTC, bHabilitado, iIdUsuarioAlta)
            VALUES
                (@iIdClienteUnidad, @iIdUnidad, @vchUUID, @vchDestinatario, @dtFechaInicioUTC, @dtFechaFinUTC, @bHabilitado, @iIdUsuarioOperacion);

            SET @iIdLink = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[TrackingGPS_Links] WHERE iIdLink = @iIdLink AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el enlace no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdLink, '' AS vchUUID;
                RETURN;
            END

            UPDATE [GCIA].[TrackingGPS_Links] WITH(ROWLOCK)
            SET iIdUnidad        = @iIdUnidad,
                vchDestinatario  = @vchDestinatario,
                dtFechaInicioUTC = @dtFechaInicioUTC,
                dtFechaFinUTC    = @dtFechaFinUTC,
                bHabilitado      = @bHabilitado
            WHERE iIdLink = @iIdLink
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

            SELECT @vchUUID = vchUUID FROM [GCIA].[TrackingGPS_Links] WHERE iIdLink = @iIdLink;
        END

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Enlace de rastreo guardado correctamente.' AS vchMessage,
               @iIdLink AS iIdLink, @vchUUID AS vchUUID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveTrackingLink: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdLink, '' AS vchUUID;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spDeleteTrackingLink]
-- Propósito: Elimina/revoca un enlace temporal de rastreo con guardia anti-IDOR por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spDeleteTrackingLink]
(
    @iIdLink       INT,
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM [GCIA].[TrackingGPS_Links] WHERE iIdLink = @iIdLink AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el enlace no pertenece a su cliente.' AS vchMessage;
        RETURN;
    END

    DELETE FROM [GCIA].[TrackingGPS_Links]
    WHERE iIdLink = @iIdLink
      AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

    SELECT CAST(1 AS BIT) AS bResult, 'Enlace de rastreo eliminado correctamente.' AS vchMessage;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTrackingGPSLinkByUUID]
-- Propósito: Visor Público por UUID (compatible con GeoConecta.VisorPublico y API).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTrackingGPSLinkByUUID]
(
    @vchUUID VARCHAR(50)
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @iIdUnidad INT = 0, @dtFechaInicio DATETIME2(0), @dtFechaFin DATETIME2(0), @bHabilitado BIT = 0,
            @vchNombreCliente VARCHAR(200) = '', @vchPlacas VARCHAR(50) = '', @vchMarca VARCHAR(100) = '',
            @vchModelo VARCHAR(100) = '', @iAnio INT = 0, @vchIMEI VARCHAR(50) = '', @vchDestinatario VARCHAR(150) = '';

    SELECT TOP 1
        @iIdUnidad = l.iIdUnidad,
        @dtFechaInicio = l.dtFechaInicioUTC,
        @dtFechaFin = l.dtFechaFinUTC,
        @bHabilitado = l.bHabilitado,
        @vchDestinatario = ISNULL(l.vchDestinatario, ''),
        @vchNombreCliente = ISNULL(c.vchNombreComercial, ISNULL(c.vchRazonSocial, 'GeoConecta')),
        @vchPlacas = ISNULL(u.vchPlacas, ''),
        @vchMarca = ISNULL(u.vchMarca, ''),
        @vchModelo = ISNULL(u.vchModelo, ''),
        @iAnio = ISNULL(u.smAnio, 0),
        @vchIMEI = ISNULL(u.vchIMEI, '')
    FROM [GCIA].[TrackingGPS_Links] l WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON l.iIdUnidad = u.iIdUnidad
    INNER JOIN [GCIA].[Clientes] c WITH(NOLOCK) ON l.iIdCliente = c.iIdCliente
    WHERE l.vchUUID = LTRIM(RTRIM(@vchUUID));

    IF (@iIdUnidad <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'El enlace de rastreo no existe o el código UUID es inválido.' AS vchMessage,
               'NoEncontrado' AS vchEstadoLink, @vchUUID AS vchUUID, 0 AS iIdUnidad,
               '' AS vchPlacas, '' AS vchMarca, '' AS vchModelo, 0 AS iAnio, '' AS vchIMEI,
               '' AS vchNombreCliente, '' AS vchDestinatario,
               CAST(0.0 AS FLOAT) AS flLatitud, CAST(0.0 AS FLOAT) AS flLongitud, CAST(0.0 AS FLOAT) AS flVelocidad,
               CAST(0.0 AS FLOAT) AS flRumbo, CAST(0 AS BIT) AS bEstadoMotor, CAST(0.0 AS DECIMAL(18,2)) AS mNivelCombustible,
               SYSUTCDATETIME() AS dtFechaRegistroUTC, 0 AS bEnLinea, 9999 AS iMinutosSinReporte;
        RETURN;
    END

    IF (@bHabilitado = 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Este enlace de rastreo ha sido suspendido por el administrador.' AS vchMessage,
               'Deshabilitado' AS vchEstadoLink, @vchUUID AS vchUUID, @iIdUnidad AS iIdUnidad,
               @vchPlacas AS vchPlacas, @vchMarca AS vchMarca, @vchModelo AS vchModelo, @iAnio AS iAnio, @vchIMEI AS vchIMEI,
               @vchNombreCliente AS vchNombreCliente, @vchDestinatario AS vchDestinatario,
               CAST(0.0 AS FLOAT) AS flLatitud, CAST(0.0 AS FLOAT) AS flLongitud, CAST(0.0 AS FLOAT) AS flVelocidad,
               CAST(0.0 AS FLOAT) AS flRumbo, CAST(0 AS BIT) AS bEstadoMotor, CAST(0.0 AS DECIMAL(18,2)) AS mNivelCombustible,
               SYSUTCDATETIME() AS dtFechaRegistroUTC, 0 AS bEnLinea, 9999 AS iMinutosSinReporte;
        RETURN;
    END

    IF (SYSUTCDATETIME() < @dtFechaInicio)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'El enlace aún no inicia su periodo de vigencia programado.' AS vchMessage,
               'Programado' AS vchEstadoLink, @vchUUID AS vchUUID, @iIdUnidad AS iIdUnidad,
               @vchPlacas AS vchPlacas, @vchMarca AS vchMarca, @vchModelo AS vchModelo, @iAnio AS iAnio, @vchIMEI AS vchIMEI,
               @vchNombreCliente AS vchNombreCliente, @vchDestinatario AS vchDestinatario,
               CAST(0.0 AS FLOAT) AS flLatitud, CAST(0.0 AS FLOAT) AS flLongitud, CAST(0.0 AS FLOAT) AS flVelocidad,
               CAST(0.0 AS FLOAT) AS flRumbo, CAST(0 AS BIT) AS bEstadoMotor, CAST(0.0 AS DECIMAL(18,2)) AS mNivelCombustible,
               SYSUTCDATETIME() AS dtFechaRegistroUTC, 0 AS bEnLinea, 9999 AS iMinutosSinReporte;
        RETURN;
    END

    IF (SYSUTCDATETIME() > @dtFechaFin)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'El enlace de rastreo ha expirado.' AS vchMessage,
               'Expirado' AS vchEstadoLink, @vchUUID AS vchUUID, @iIdUnidad AS iIdUnidad,
               @vchPlacas AS vchPlacas, @vchMarca AS vchMarca, @vchModelo AS vchModelo, @iAnio AS iAnio, @vchIMEI AS vchIMEI,
               @vchNombreCliente AS vchNombreCliente, @vchDestinatario AS vchDestinatario,
               CAST(0.0 AS FLOAT) AS flLatitud, CAST(0.0 AS FLOAT) AS flLongitud, CAST(0.0 AS FLOAT) AS flVelocidad,
               CAST(0.0 AS FLOAT) AS flRumbo, CAST(0 AS BIT) AS bEstadoMotor, CAST(0.0 AS DECIMAL(18,2)) AS mNivelCombustible,
               SYSUTCDATETIME() AS dtFechaRegistroUTC, 0 AS bEnLinea, 9999 AS iMinutosSinReporte;
        RETURN;
    END

    SELECT TOP 1
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        'Activo' AS vchEstadoLink,
        @vchUUID AS vchUUID,
        @iIdUnidad AS iIdUnidad,
        @vchPlacas AS vchPlacas,
        @vchMarca AS vchMarca,
        @vchModelo AS vchModelo,
        @iAnio AS iAnio,
        @vchIMEI AS vchIMEI,
        @vchNombreCliente AS vchNombreCliente,
        @vchDestinatario AS vchDestinatario,
        ISNULL(up.flLatitud, 25.0502) AS flLatitud,
        ISNULL(up.flLongitud, -105.4212) AS flLongitud,
        ISNULL(up.flVelocidad, 0) AS flVelocidad,
        ISNULL(up.flRumbo, 0) AS flRumbo,
        ISNULL(up.bEstadoMotor, CAST(0 AS BIT)) AS bEstadoMotor,
        CAST(ISNULL(up.mNivelCombustible, 0) AS DECIMAL(18,2)) AS mNivelCombustible,
        ISNULL(up.dtFechaRegistroUTC, SYSUTCDATETIME()) AS dtFechaRegistroUTC,
        CASE WHEN up.dtFechaRegistroUTC IS NOT NULL AND DATEDIFF(MINUTE, up.dtFechaRegistroUTC, SYSUTCDATETIME()) <= 10 THEN 1 ELSE 0 END AS bEnLinea,
        ISNULL(DATEDIFF(MINUTE, up.dtFechaRegistroUTC, SYSUTCDATETIME()), 9999) AS iMinutosSinReporte
    FROM [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK)
    WHERE up.iIdUnidad = @iIdUnidad;

    IF (@@ROWCOUNT = 0)
    BEGIN
        SELECT CAST(1 AS BIT) AS bResult, 'La unidad aún no ha transmitido su primera posición telemétrica.' AS vchMessage,
               'Activo' AS vchEstadoLink, @vchUUID AS vchUUID, @iIdUnidad AS iIdUnidad,
               @vchPlacas AS vchPlacas, @vchMarca AS vchMarca, @vchModelo AS vchModelo, @iAnio AS iAnio, @vchIMEI AS vchIMEI,
               @vchNombreCliente AS vchNombreCliente, @vchDestinatario AS vchDestinatario,
               CAST(25.0502 AS FLOAT) AS flLatitud, CAST(-105.4212 AS FLOAT) AS flLongitud, CAST(0.0 AS FLOAT) AS flVelocidad,
               CAST(0.0 AS FLOAT) AS flRumbo, CAST(0 AS BIT) AS bEstadoMotor, CAST(0.0 AS DECIMAL(18,2)) AS mNivelCombustible,
               SYSUTCDATETIME() AS dtFechaRegistroUTC, 0 AS bEnLinea, 9999 AS iMinutosSinReporte;
    END
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTramasNoAsignadas]
-- Propósito: Lista dispositivos GPS (IMEIs) en cuarentena sin unidad vinculada (SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTramasNoAsignadas]
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        iIdTramaNoAsignada,
        vchIMEI,
        flUltimaLatitud,
        flUltimaLongitud,
        flUltimaVelocidad,
        iTotalTramas,
        dtPrimeraTramaUTC,
        dtUltimaTramaUTC
    FROM [GCIA].[TrackingGPS_TramasNoAsignadas] WITH(NOLOCK)
    ORDER BY dtUltimaTramaUTC DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveBitacoraIncidencia]
-- Propósito: Registra o actualiza incidencias operativas diarias con aislamiento por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveBitacoraIncidencia]
(
    @iIdBitacoraIncidencia INT,
    @iIdCliente            INT,
    @bEsSuperAdmin         BIT = 0,
    @iIdUnidad             INT,
    @iIdOperador           INT = NULL,
    @iIdTipoIncidencia     INT,
    @vchSeveridad          VARCHAR(20),
    @vchEstatus            VARCHAR(20) = 'Abierta',
    @vchTitulo             VARCHAR(150),
    @vchDescripcion        VARCHAR(1000),
    @dtFechaIncidenciaUTC  DATETIME2(0) = NULL,
    @flKilometraje         FLOAT = NULL,
    @flLatitud             FLOAT = NULL,
    @flLongitud            FLOAT = NULL,
    @mCostoEstimado        DECIMAL(18,2) = 0,
    @vchResolucion         VARCHAR(1000) = NULL,
    @vchUrlEvidencia       VARCHAR(500) = NULL,
    @iIdUsuarioOperacion   INT
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaIncidenciaUTC IS NULL SET @dtFechaIncidenciaUTC = SYSUTCDATETIME();
    DECLARE @iIdClienteUnidad INT = -1;

    BEGIN TRY
        SELECT @iIdClienteUnidad = iIdCliente
        FROM [GCIA].[Unidades]
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

        IF ISNULL(@iIdClienteUnidad, -1) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
                   -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas, '' AS vchNombreCliente;
            RETURN;
        END

        IF (@iIdOperador IS NOT NULL AND @iIdOperador > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperador AND iIdCliente = @iIdClienteUnidad)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas, '' AS vchNombreCliente;
                RETURN;
            END
        END
        ELSE SET @iIdOperador = NULL;

        BEGIN TRANSACTION;

        IF ISNULL(@iIdBitacoraIncidencia, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[BitacoraIncidencias]
                (iIdCliente, iIdUnidad, iIdOperador, iIdTipoIncidencia, vchSeveridad, vchEstatus,
                 vchTitulo, vchDescripcion, dtFechaIncidenciaUTC, flKilometraje, flLatitud, flLongitud,
                 mCostoEstimado, vchUrlEvidencia, iIdUsuarioAlta)
            VALUES
                (@iIdClienteUnidad, @iIdUnidad, @iIdOperador, @iIdTipoIncidencia, @vchSeveridad, 'Abierta',
                 @vchTitulo, @vchDescripcion, @dtFechaIncidenciaUTC, @flKilometraje, @flLatitud, @flLongitud,
                 @mCostoEstimado, @vchUrlEvidencia, @iIdUsuarioOperacion);

            SET @iIdBitacoraIncidencia = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[BitacoraIncidencias] WHERE iIdBitacoraIncidencia = @iIdBitacoraIncidencia AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la incidencia no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas, '' AS vchNombreCliente;
                RETURN;
            END

            UPDATE [GCIA].[BitacoraIncidencias] WITH(ROWLOCK)
            SET iIdTipoIncidencia = @iIdTipoIncidencia,
                iIdOperador       = @iIdOperador,
                vchSeveridad      = @vchSeveridad,
                vchEstatus        = @vchEstatus,
                vchTitulo         = @vchTitulo,
                vchDescripcion    = @vchDescripcion,
                mCostoEstimado    = @mCostoEstimado,
                vchResolucion     = @vchResolucion,
                vchUrlEvidencia   = COALESCE(NULLIF(@vchUrlEvidencia, ''), vchUrlEvidencia),
                iIdUsuarioCierre  = CASE WHEN @vchEstatus IN ('Resuelta', 'Cerrada') THEN @iIdUsuarioOperacion ELSE iIdUsuarioCierre END,
                dtFechaCierreUTC  = CASE WHEN @vchEstatus IN ('Resuelta', 'Cerrada') AND dtFechaCierreUTC IS NULL THEN SYSUTCDATETIME() ELSE dtFechaCierreUTC END
            WHERE iIdBitacoraIncidencia = @iIdBitacoraIncidencia
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Incidencia guardada correctamente.' AS vchMessage,
               @iIdBitacoraIncidencia AS iIdBitacoraIncidencia,
               COALESCE(NULLIF(cl.vchEmailAlertas, ''), cl.vchEmail, '') AS vchEmailAlertas,
               u.vchPlacas AS vchPlacas,
               cl.vchNombreComercial AS vchNombreCliente
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
        WHERE u.iIdUnidad = @iIdUnidad;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveBitacoraIncidencia: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas, '' AS vchNombreCliente;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetBitacoraIncidencias]
-- Propósito: Consulta incidencias filtradas por Cliente, unidad, estatus y severidad.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetBitacoraIncidencias]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1,
    @vchEstatus    VARCHAR(20) = '',
    @vchSeveridad  VARCHAR(20) = ''
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        i.iIdBitacoraIncidencia,
        i.iIdCliente,
        i.iIdUnidad,
        u.vchPlacas,
        CONCAT(u.vchMarca, ' ', u.vchModelo) AS vchMarcaModelo,
        i.iIdOperador,
        ISNULL(op.vchNombreCompleto, '') AS vchNombreOperador,
        i.iIdTipoIncidencia,
        ISNULL(c.vchDescripcion, '') AS vchTipoIncidencia,
        i.vchSeveridad,
        i.vchEstatus,
        i.vchTitulo,
        i.vchDescripcion,
        i.dtFechaIncidenciaUTC,
        i.flKilometraje,
        i.flLatitud,
        i.flLongitud,
        i.mCostoEstimado,
        ISNULL(i.vchResolucion, '') AS vchResolucion,
        ISNULL(i.vchUrlEvidencia, '') AS vchUrlEvidencia,
        CONCAT(us.vchNombre, ' ', us.vchApellido) AS vchReportadoPor,
        i.dtFechaAltaUTC,
        i.dtFechaCierreUTC
    FROM [GCIA].[BitacoraIncidencias] i WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON i.iIdUnidad = u.iIdUnidad
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON i.iIdOperador = op.iIdOperador
    LEFT JOIN [GCIA].[Catalogos] c WITH(NOLOCK) ON i.iIdTipoIncidencia = c.iIdCatalogo
    INNER JOIN [GCIA].[Usuarios] us WITH(NOLOCK) ON i.iIdUsuarioAlta = us.iIdUsuario
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR i.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND i.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR i.iIdUnidad = @iIdUnidad)
      AND (@vchEstatus = '' OR i.vchEstatus = @vchEstatus)
      AND (@vchSeveridad = '' OR i.vchSeveridad = @vchSeveridad)
    ORDER BY i.dtFechaIncidenciaUTC DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetBitacoraCombustible]
-- Propósito: Consulta cargas de combustible aisladas por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetBitacoraCombustible]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        bc.iIdBitacoraCombustible,
        bc.iIdCliente,
        bc.iIdUnidad,
        u.vchPlacas,
        CONCAT(u.vchMarca, ' ', u.vchModelo) AS vchMarcaModelo,
        bc.iIdOperador,
        ISNULL(op.vchNombreCompleto, '') AS vchNombreOperador,
        bc.dtFechaCargaUTC,
        bc.mCantidadLitros,
        bc.mCosto,
        bc.mPrecioPorLitro,
        bc.flKilometraje,
        bc.flKmRecorridos,
        bc.flRendimientoKmPorLitro,
        bc.bAnomaliaDetectada,
        ISNULL(bc.vchEstacion, '') AS vchEstacion,
        ISNULL(bc.vchFolioTicket, '') AS vchFolioTicket,
        ISNULL(bc.vchUrlComprobante, '') AS vchUrlComprobante,
        ISNULL(bc.vchObservaciones, '') AS vchObservaciones,
        bc.dtFechaAltaUTC
    FROM [GCIA].[BitacoraCombustible] bc WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON bc.iIdUnidad = u.iIdUnidad
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON bc.iIdOperador = op.iIdOperador
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR bc.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND bc.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR bc.iIdUnidad = @iIdUnidad)
    ORDER BY bc.dtFechaCargaUTC DESC, bc.iIdBitacoraCombustible DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveBitacoraCombustible]
-- Propósito: Guarda carga de combustible calculando km recorridos, rendimiento km/L,
--            anomalía y actualizando odómetro, con guardia estricta por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveBitacoraCombustible]
(
    @iIdBitacoraCombustible INT,
    @iIdCliente             INT,
    @bEsSuperAdmin          BIT = 0,
    @iIdUnidad              INT,
    @iIdOperador            INT = NULL,
    @dtFechaCargaUTC        DATETIME2(0) = NULL,
    @mCantidadLitros        DECIMAL(12,3),
    @mCosto                 DECIMAL(18,2),
    @flKilometraje          FLOAT,
    @vchEstacion            VARCHAR(150) = NULL,
    @vchFolioTicket         VARCHAR(80) = NULL,
    @vchUrlComprobante      VARCHAR(500) = NULL,
    @vchObservaciones       VARCHAR(500) = NULL,
    @iIdUsuarioOperacion    INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaCargaUTC IS NULL SET @dtFechaCargaUTC = SYSUTCDATETIME();
    DECLARE @iIdClienteUnidad INT = -1, @flKmAnterior FLOAT = 0, @flKmRecorridos FLOAT = 0,
            @flRendimiento FLOAT = 0, @bAnomalia BIT = 0, @flPromedioHist FLOAT = 0;

    BEGIN TRY
        SELECT @iIdClienteUnidad = iIdCliente
        FROM [GCIA].[Unidades]
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

        IF ISNULL(@iIdClienteUnidad, -1) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
                   -1 AS iIdBitacoraCombustible, CAST(0 AS FLOAT) AS flKmRecorridos,
                   CAST(0 AS FLOAT) AS flRendimientoKmPorLitro, CAST(0 AS BIT) AS bAnomaliaDetectada,
                   '' AS vchEmailAlertas, '' AS vchNombreCliente, '' AS vchPlacas, '' AS vchMarcaModelo;
            RETURN;
        END

        IF (@iIdOperador IS NOT NULL AND @iIdOperador > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperador AND iIdCliente = @iIdClienteUnidad)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraCombustible, CAST(0 AS FLOAT) AS flKmRecorridos,
                       CAST(0 AS FLOAT) AS flRendimientoKmPorLitro, CAST(0 AS BIT) AS bAnomaliaDetectada,
                       '' AS vchEmailAlertas, '' AS vchNombreCliente, '' AS vchPlacas, '' AS vchMarcaModelo;
                RETURN;
            END
        END
        ELSE SET @iIdOperador = NULL;

        -- Calcular km recorridos y rendimiento vs carga anterior
        SELECT TOP 1 @flKmAnterior = flKilometraje
        FROM [GCIA].[BitacoraCombustible] WITH(NOLOCK)
        WHERE iIdUnidad = @iIdUnidad AND iIdCliente = @iIdClienteUnidad
          AND (@iIdBitacoraCombustible <= 0 OR iIdBitacoraCombustible <> @iIdBitacoraCombustible)
          AND dtFechaCargaUTC <= @dtFechaCargaUTC
        ORDER BY dtFechaCargaUTC DESC, iIdBitacoraCombustible DESC;

        IF @flKmAnterior > 0 AND @flKilometraje > @flKmAnterior AND @mCantidadLitros > 0
        BEGIN
            SET @flKmRecorridos = ROUND(@flKilometraje - @flKmAnterior, 2);
            SET @flRendimiento = ROUND(@flKmRecorridos / CAST(@mCantidadLitros AS FLOAT), 2);
        END

        SELECT @flPromedioHist = AVG(flRendimientoKmPorLitro)
        FROM [GCIA].[BitacoraCombustible] WITH(NOLOCK)
        WHERE iIdUnidad = @iIdUnidad AND iIdCliente = @iIdClienteUnidad AND flRendimientoKmPorLitro > 0;

        IF (@flKmAnterior > 0 AND @flKilometraje < @flKmAnterior)
           OR (@flPromedioHist > 0 AND @flRendimiento > 0 AND (@flRendimiento < (@flPromedioHist * 0.65) OR @flRendimiento > (@flPromedioHist * 1.6)))
            SET @bAnomalia = 1;

        BEGIN TRANSACTION;

        IF ISNULL(@iIdBitacoraCombustible, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[BitacoraCombustible]
                (iIdCliente, iIdUnidad, iIdOperador, dtFechaCargaUTC, mCantidadLitros, mCosto,
                 flKilometraje, flKmRecorridos, flRendimientoKmPorLitro, bAnomaliaDetectada,
                 vchEstacion, vchFolioTicket, vchUrlComprobante, vchObservaciones, iIdUsuarioAlta)
            VALUES
                (@iIdClienteUnidad, @iIdUnidad, @iIdOperador, @dtFechaCargaUTC, @mCantidadLitros, @mCosto,
                 @flKilometraje, @flKmRecorridos, @flRendimiento, @bAnomalia,
                 @vchEstacion, @vchFolioTicket, @vchUrlComprobante, @vchObservaciones, @iIdUsuarioOperacion);

            SET @iIdBitacoraCombustible = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[BitacoraCombustible] WHERE iIdBitacoraCombustible = @iIdBitacoraCombustible AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el registro de combustible no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraCombustible, CAST(0 AS FLOAT) AS flKmRecorridos,
                       CAST(0 AS FLOAT) AS flRendimientoKmPorLitro, CAST(0 AS BIT) AS bAnomaliaDetectada,
                       '' AS vchEmailAlertas, '' AS vchNombreCliente, '' AS vchPlacas, '' AS vchMarcaModelo;
                RETURN;
            END

            UPDATE [GCIA].[BitacoraCombustible] WITH(ROWLOCK)
            SET iIdOperador             = @iIdOperador,
                dtFechaCargaUTC         = @dtFechaCargaUTC,
                mCantidadLitros         = @mCantidadLitros,
                mCosto                  = @mCosto,
                flKilometraje           = @flKilometraje,
                flKmRecorridos          = @flKmRecorridos,
                flRendimientoKmPorLitro = @flRendimiento,
                bAnomaliaDetectada      = @bAnomalia,
                vchEstacion             = @vchEstacion,
                vchFolioTicket          = @vchFolioTicket,
                vchUrlComprobante       = COALESCE(NULLIF(@vchUrlComprobante, ''), vchUrlComprobante),
                vchObservaciones        = @vchObservaciones
            WHERE iIdBitacoraCombustible = @iIdBitacoraCombustible
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);
        END

        -- Sincronizar odómetro si el kilometraje capturado supera al acumulado actual
        MERGE [GCIA].[ContadorKilometraje] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED AND @flKilometraje > tgt.flKilometrajeAcumulado THEN
            UPDATE SET flKilometrajeAcumulado = @flKilometraje,
                       vchFuenteActualizacion = 'Combustible',
                       dtUltimaActualizacionUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdClienteUnidad, @iIdUnidad, @flKilometraje, 'Combustible');

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Carga de combustible guardada correctamente.' AS vchMessage,
               @iIdBitacoraCombustible AS iIdBitacoraCombustible,
               @flKmRecorridos AS flKmRecorridos,
               @flRendimiento AS flRendimientoKmPorLitro,
               @bAnomalia AS bAnomaliaDetectada,
               COALESCE(NULLIF(cl.vchEmailAlertas, ''), cl.vchEmail, '') AS vchEmailAlertas,
               cl.vchNombreComercial AS vchNombreCliente,
               u.vchPlacas,
               CONCAT(u.vchMarca, ' ', u.vchModelo) AS vchMarcaModelo
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
        WHERE u.iIdUnidad = @iIdUnidad;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveBitacoraCombustible: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdBitacoraCombustible, CAST(0 AS FLOAT) AS flKmRecorridos,
               CAST(0 AS FLOAT) AS flRendimientoKmPorLitro, CAST(0 AS BIT) AS bAnomaliaDetectada,
               '' AS vchEmailAlertas, '' AS vchNombreCliente, '' AS vchPlacas, '' AS vchMarcaModelo;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetBitacoraMantenimiento]
-- Propósito: Consulta mantenimientos aislados por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetBitacoraMantenimiento]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        bm.iIdBitacoraMantenimiento,
        bm.iIdCliente,
        bm.iIdUnidad,
        u.vchPlacas,
        CONCAT(u.vchMarca, ' ', u.vchModelo) AS vchMarcaModelo,
        bm.iIdTipoMantenimiento,
        ISNULL(c.vchDescripcion, '') AS vchTipoMantenimiento,
        bm.iIdPlanMantenimiento,
        ISNULL(pm.vchNombreServicio, '') AS vchNombrePlan,
        ISNULL(bm.vchTallerOProveedor, '') AS vchTallerOProveedor,
        bm.vchDescripcion,
        bm.dtFechaMantenimientoUTC,
        bm.flKilometraje,
        bm.mCosto,
        ISNULL(bm.vchUrlComprobante, '') AS vchUrlComprobante,
        bm.dtFechaAltaUTC
    FROM [GCIA].[BitacoraMantenimiento] bm WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON bm.iIdUnidad = u.iIdUnidad
    LEFT JOIN [GCIA].[Catalogos] c WITH(NOLOCK) ON bm.iIdTipoMantenimiento = c.iIdCatalogo
    LEFT JOIN [GCIA].[Unidades_Planes_Mantenimiento] pm WITH(NOLOCK) ON bm.iIdPlanMantenimiento = pm.iIdPlanMantenimiento
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR bm.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND bm.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR bm.iIdUnidad = @iIdUnidad)
    ORDER BY bm.dtFechaMantenimientoUTC DESC, bm.iIdBitacoraMantenimiento DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveBitacoraMantenimiento]
-- Propósito: Guarda mantenimiento y si viene ligado a @iIdPlanMantenimiento reinicia el
--            ciclo preventivo automáticamente y sincroniza odómetro.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveBitacoraMantenimiento]
(
    @iIdBitacoraMantenimiento INT,
    @iIdCliente               INT,
    @bEsSuperAdmin            BIT = 0,
    @iIdUnidad                INT,
    @iIdTipoMantenimiento     INT,
    @iIdPlanMantenimiento     INT = NULL,
    @vchTallerOProveedor      VARCHAR(150) = NULL,
    @vchDescripcion           VARCHAR(1000),
    @dtFechaMantenimientoUTC  DATETIME2(0) = NULL,
    @flKilometraje            FLOAT,
    @mCosto                   DECIMAL(18,2) = 0,
    @vchUrlComprobante        VARCHAR(500) = NULL,
    @iIdUsuarioOperacion      INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaMantenimientoUTC IS NULL SET @dtFechaMantenimientoUTC = SYSUTCDATETIME();
    DECLARE @iIdClienteUnidad INT = -1;

    BEGIN TRY
        SELECT @iIdClienteUnidad = iIdCliente
        FROM [GCIA].[Unidades]
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

        IF ISNULL(@iIdClienteUnidad, -1) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
                   -1 AS iIdBitacoraMantenimiento;
            RETURN;
        END

        IF (@iIdPlanMantenimiento IS NOT NULL AND @iIdPlanMantenimiento > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades_Planes_Mantenimiento] WHERE iIdPlanMantenimiento = @iIdPlanMantenimiento AND iIdUnidad = @iIdUnidad AND iIdCliente = @iIdClienteUnidad)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El plan preventivo seleccionado no corresponde a la unidad o cliente.' AS vchMessage,
                       -1 AS iIdBitacoraMantenimiento;
                RETURN;
            END
        END
        ELSE SET @iIdPlanMantenimiento = NULL;

        BEGIN TRANSACTION;

        IF ISNULL(@iIdBitacoraMantenimiento, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[BitacoraMantenimiento]
                (iIdCliente, iIdUnidad, iIdTipoMantenimiento, iIdPlanMantenimiento, vchTallerOProveedor,
                 vchDescripcion, dtFechaMantenimientoUTC, flKilometraje, mCosto, vchUrlComprobante, iIdUsuarioAlta)
            VALUES
                (@iIdClienteUnidad, @iIdUnidad, @iIdTipoMantenimiento, @iIdPlanMantenimiento, @vchTallerOProveedor,
                 @vchDescripcion, @dtFechaMantenimientoUTC, @flKilometraje, @mCosto, @vchUrlComprobante, @iIdUsuarioOperacion);

            SET @iIdBitacoraMantenimiento = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[BitacoraMantenimiento] WHERE iIdBitacoraMantenimiento = @iIdBitacoraMantenimiento AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el mantenimiento no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraMantenimiento;
                RETURN;
            END

            UPDATE [GCIA].[BitacoraMantenimiento] WITH(ROWLOCK)
            SET iIdTipoMantenimiento    = @iIdTipoMantenimiento,
                iIdPlanMantenimiento    = @iIdPlanMantenimiento,
                vchTallerOProveedor     = @vchTallerOProveedor,
                vchDescripcion          = @vchDescripcion,
                dtFechaMantenimientoUTC = @dtFechaMantenimientoUTC,
                flKilometraje           = @flKilometraje,
                mCosto                  = @mCosto,
                vchUrlComprobante       = COALESCE(NULLIF(@vchUrlComprobante, ''), vchUrlComprobante)
            WHERE iIdBitacoraMantenimiento = @iIdBitacoraMantenimiento
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);
        END

        -- Reiniciar ciclo del plan preventivo si aplica
        IF @iIdPlanMantenimiento IS NOT NULL
        BEGIN
            UPDATE [GCIA].[Unidades_Planes_Mantenimiento] WITH(ROWLOCK)
            SET flKmUltimoServicio       = @flKilometraje,
                flKmProximoServicio      = @flKilometraje + flIntervaloKm,
                dtUltimaAlertaEnviadaUTC = NULL,
                vchUltimoEstatusAlertado = 'OK'
            WHERE iIdPlanMantenimiento = @iIdPlanMantenimiento
              AND iIdCliente = @iIdClienteUnidad;
        END

        -- Sincronizar odómetro si aplica
        MERGE [GCIA].[ContadorKilometraje] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED AND @flKilometraje > tgt.flKilometrajeAcumulado THEN
            UPDATE SET flKilometrajeAcumulado = @flKilometraje,
                       vchFuenteActualizacion = 'Mantenimiento',
                       dtUltimaActualizacionUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdClienteUnidad, @iIdUnidad, @flKilometraje, 'Mantenimiento');

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Mantenimiento guardado correctamente.' AS vchMessage,
               @iIdBitacoraMantenimiento AS iIdBitacoraMantenimiento;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveBitacoraMantenimiento: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdBitacoraMantenimiento;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetPlanesMantenimiento]
-- Propósito: Consulta planes preventivos con semáforo OK / PROXIMO / VENCIDO por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetPlanesMantenimiento]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        pm.iIdPlanMantenimiento,
        pm.iIdCliente,
        pm.iIdUnidad,
        u.vchPlacas,
        CONCAT(u.vchMarca, ' ', u.vchModelo) AS vchMarcaModelo,
        cl.vchNombreComercial AS vchNombreCliente,
        pm.vchNombreServicio,
        pm.flIntervaloKm,
        pm.flKmUltimoServicio,
        pm.flKmProximoServicio,
        pm.flKmAvisoAnticipado,
        ISNULL(ck.flKilometrajeAcumulado, 0) AS flKmActual,
        ROUND(pm.flKmProximoServicio - ISNULL(ck.flKilometrajeAcumulado, 0), 2) AS flKmRestantes,
        CASE
            WHEN ISNULL(ck.flKilometrajeAcumulado, 0) >= pm.flKmProximoServicio THEN 'VENCIDO'
            WHEN ISNULL(ck.flKilometrajeAcumulado, 0) >= (pm.flKmProximoServicio - pm.flKmAvisoAnticipado) THEN 'PROXIMO'
            ELSE 'OK'
        END AS vchEstatusAlerta,
        pm.bActivo
    FROM [GCIA].[Unidades_Planes_Mantenimiento] pm WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON pm.iIdUnidad = u.iIdUnidad
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON pm.iIdCliente = cl.iIdCliente
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON pm.iIdUnidad = ck.iIdUnidad
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR pm.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND pm.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR pm.iIdUnidad = @iIdUnidad)
      AND pm.bActivo = 1
    ORDER BY (pm.flKmProximoServicio - ISNULL(ck.flKilometrajeAcumulado, 0)) ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSavePlanMantenimiento]
-- Propósito: Crea o actualiza un plan de mantenimiento preventivo con guardia por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSavePlanMantenimiento]
(
    @iIdPlanMantenimiento INT,
    @iIdCliente           INT,
    @bEsSuperAdmin        BIT = 0,
    @iIdUnidad            INT,
    @vchNombreServicio    VARCHAR(150),
    @flIntervaloKm        FLOAT,
    @flKmUltimoServicio   FLOAT,
    @flKmAvisoAnticipado  FLOAT = 500,
    @bActivo              BIT = 1
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdClienteUnidad INT = -1;
    DECLARE @flProximo FLOAT = @flKmUltimoServicio + @flIntervaloKm;

    BEGIN TRY
        SELECT @iIdClienteUnidad = iIdCliente
        FROM [GCIA].[Unidades]
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

        IF ISNULL(@iIdClienteUnidad, -1) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
                   -1 AS iIdPlanMantenimiento;
            RETURN;
        END

        BEGIN TRANSACTION;

        IF ISNULL(@iIdPlanMantenimiento, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[Unidades_Planes_Mantenimiento]
                (iIdCliente, iIdUnidad, vchNombreServicio, flIntervaloKm, flKmUltimoServicio, flKmProximoServicio, flKmAvisoAnticipado, bActivo)
            VALUES
                (@iIdClienteUnidad, @iIdUnidad, @vchNombreServicio, @flIntervaloKm, @flKmUltimoServicio, @flProximo, @flKmAvisoAnticipado, @bActivo);

            SET @iIdPlanMantenimiento = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades_Planes_Mantenimiento] WHERE iIdPlanMantenimiento = @iIdPlanMantenimiento AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: el plan no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdPlanMantenimiento;
                RETURN;
            END

            UPDATE [GCIA].[Unidades_Planes_Mantenimiento] WITH(ROWLOCK)
            SET vchNombreServicio   = @vchNombreServicio,
                flIntervaloKm       = @flIntervaloKm,
                flKmUltimoServicio  = @flKmUltimoServicio,
                flKmProximoServicio = @flProximo,
                flKmAvisoAnticipado = @flKmAvisoAnticipado,
                bActivo             = @bActivo
            WHERE iIdPlanMantenimiento = @iIdPlanMantenimiento
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);
        END

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS bResult, 'Plan de mantenimiento guardado correctamente.' AS vchMessage,
               @iIdPlanMantenimiento AS iIdPlanMantenimiento;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSavePlanMantenimiento: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdPlanMantenimiento;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spEvaluarAlertasMantenimientoUnidad]
-- Propósito: Evalúa planes preventivos vencidos o próximos para una unidad y marca aviso.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spEvaluarAlertasMantenimientoUnidad]
(
    @iIdUnidad INT
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @KmActual FLOAT = 0;
    SELECT TOP 1 @KmActual = ISNULL(flKilometrajeAcumulado, 0)
    FROM [GCIA].[ContadorKilometraje] WITH(NOLOCK)
    WHERE iIdUnidad = @iIdUnidad;

    DECLARE @Alertas TABLE (
        bResult BIT DEFAULT(1),
        vchMessage VARCHAR(500) DEFAULT(''),
        iIdPlanMantenimiento INT,
        vchNombreServicio VARCHAR(150),
        vchEstatusAlerta VARCHAR(20),
        flKmActual FLOAT,
        flKmProximoServicio FLOAT,
        flKmRestantes FLOAT,
        vchPlacas VARCHAR(50),
        vchMarcaModelo VARCHAR(150),
        vchNombreCliente VARCHAR(200),
        vchEmailAlertas VARCHAR(150)
    );

    INSERT INTO @Alertas (
        iIdPlanMantenimiento, vchNombreServicio, vchEstatusAlerta,
        flKmActual, flKmProximoServicio, flKmRestantes,
        vchPlacas, vchMarcaModelo, vchNombreCliente, vchEmailAlertas
    )
    SELECT
        pm.iIdPlanMantenimiento,
        pm.vchNombreServicio,
        CASE WHEN @KmActual >= pm.flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END,
        ROUND(@KmActual, 2),
        pm.flKmProximoServicio,
        ROUND(pm.flKmProximoServicio - @KmActual, 2),
        ISNULL(u.vchPlacas, ''),
        CONCAT(ISNULL(u.vchMarca, ''), ' ', ISNULL(u.vchModelo, ''), ' (', u.smAnio, ')'),
        cl.vchNombreComercial,
        COALESCE(NULLIF(cl.vchEmailAlertas, ''), cl.vchEmail, '')
    FROM [GCIA].[Unidades_Planes_Mantenimiento] pm WITH(NOLOCK)
    INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON pm.iIdUnidad = u.iIdUnidad
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON pm.iIdCliente = cl.iIdCliente
    WHERE pm.iIdUnidad = @iIdUnidad
      AND pm.bActivo = 1
      AND @KmActual >= (pm.flKmProximoServicio - pm.flKmAvisoAnticipado)
      AND (
          pm.vchUltimoEstatusAlertado IS NULL
          OR pm.vchUltimoEstatusAlertado <> (CASE WHEN @KmActual >= pm.flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END)
          OR pm.dtUltimaAlertaEnviadaUTC IS NULL
          OR DATEDIFF(HOUR, pm.dtUltimaAlertaEnviadaUTC, SYSUTCDATETIME()) >= 24
      );

    UPDATE pm
    SET pm.dtUltimaAlertaEnviadaUTC = SYSUTCDATETIME(),
        pm.vchUltimoEstatusAlertado = a.vchEstatusAlerta
    FROM [GCIA].[Unidades_Planes_Mantenimiento] pm
    INNER JOIN @Alertas a ON pm.iIdPlanMantenimiento = a.iIdPlanMantenimiento;

    SELECT * FROM @Alertas;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetContadorKilometraje]
-- Propósito: Consulta odómetro de las unidades del Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetContadorKilometraje]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        ISNULL(ck.iIdContadorKilometraje, 0) AS iIdContadorKilometraje,
        u.iIdCliente,
        u.iIdUnidad,
        u.vchPlacas,
        u.vchMarca,
        u.vchModelo,
        cl.vchNombreComercial AS vchNombreCliente,
        ISNULL(ck.flKilometrajeAcumulado, 0) AS flKilometrajeAcumulado,
        ISNULL(ck.vchFuenteActualizacion, 'Inicial') AS vchFuenteActualizacion,
        ISNULL(ck.dtUltimaActualizacionUTC, u.dtFechaAltaUTC) AS dtUltimaActualizacionUTC
    FROM [GCIA].[Unidades] u WITH(NOLOCK)
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    WHERE u.bHabilitado = 1
      AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR u.iIdUnidad = @iIdUnidad)
    ORDER BY u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveContadorKilometraje]
-- Propósito: Calibra manualmente el odómetro de una unidad validando pertenencia al Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveContadorKilometraje]
(
    @iIdCliente             INT,
    @bEsSuperAdmin          BIT = 0,
    @iIdUnidad              INT,
    @flKilometrajeAcumulado FLOAT
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdClienteUnidad INT = -1;

    SELECT @iIdClienteUnidad = iIdCliente
    FROM [GCIA].[Unidades]
    WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

    IF ISNULL(@iIdClienteUnidad, -1) <= 0
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
               -1 AS iIdContadorKilometraje;
        RETURN;
    END

    MERGE [GCIA].[ContadorKilometraje] AS tgt
    USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
    WHEN MATCHED THEN
        UPDATE SET flKilometrajeAcumulado   = @flKilometrajeAcumulado,
                   vchFuenteActualizacion   = 'Manual',
                   dtUltimaActualizacionUTC = SYSUTCDATETIME()
    WHEN NOT MATCHED THEN
        INSERT (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
        VALUES (@iIdClienteUnidad, @iIdUnidad, @flKilometrajeAcumulado, 'Manual');

    DECLARE @iIdContador INT = 0;
    SELECT @iIdContador = iIdContadorKilometraje FROM [GCIA].[ContadorKilometraje] WHERE iIdUnidad = @iIdUnidad;

    SELECT CAST(1 AS BIT) AS bResult, 'Odómetro actualizado correctamente.' AS vchMessage,
           @iIdContador AS iIdContadorKilometraje;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetDashboardResumenCliente]
-- Propósito: Retorna KPIs ejecutivos consolidados en una sola consulta para el Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetDashboardResumenCliente]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    DECLARE @InicioMes DATETIME2(0) = DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1);

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        CASE WHEN @bEsSuperAdmin = 1 AND @iIdCliente <= 0 THEN 0 ELSE @iIdCliente END AS iIdCliente,
        (SELECT COUNT(1) FROM [GCIA].[Unidades] u WITH(NOLOCK)
         WHERE u.bHabilitado = 1 AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))) AS iTotalUnidades,
        (SELECT COUNT(1) FROM [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK)
         INNER JOIN [GCIA].[Unidades] u WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad AND u.bHabilitado = 1
         WHERE DATEDIFF(MINUTE, up.dtFechaRegistroUTC, SYSUTCDATETIME()) <= 10
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR up.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND up.iIdCliente = @iIdCliente))) AS iUnidadesEnLinea,
        (SELECT COUNT(1) FROM [GCIA].[Unidades] u WITH(NOLOCK)
         WHERE u.bHabilitado = 1 AND u.vchEstatusOperativo = 'EnTaller'
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))) AS iUnidadesEnTaller,
        (SELECT COUNT(1) FROM [GCIA].[BitacoraIncidencias] i WITH(NOLOCK)
         WHERE i.vchEstatus IN ('Abierta', 'EnAtencion')
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR i.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND i.iIdCliente = @iIdCliente))) AS iIncidenciasAbiertas,
        (SELECT COUNT(1) FROM [GCIA].[BitacoraIncidencias] i WITH(NOLOCK)
         WHERE i.vchEstatus IN ('Abierta', 'EnAtencion') AND i.vchSeveridad IN ('Alta', 'Critica')
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR i.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND i.iIdCliente = @iIdCliente))) AS iIncidenciasCriticas,
        (SELECT COUNT(1) FROM [GCIA].[Unidades_Planes_Mantenimiento] pm WITH(NOLOCK)
         LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON ck.iIdUnidad = pm.iIdUnidad
         WHERE pm.bActivo = 1 AND ISNULL(ck.flKilometrajeAcumulado, 0) >= pm.flKmProximoServicio
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR pm.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND pm.iIdCliente = @iIdCliente))) AS iAlertasMantenimientoVencidas,
        (SELECT COUNT(1) FROM [GCIA].[Unidades_Planes_Mantenimiento] pm WITH(NOLOCK)
         LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON ck.iIdUnidad = pm.iIdUnidad
         WHERE pm.bActivo = 1
           AND ISNULL(ck.flKilometrajeAcumulado, 0) >= (pm.flKmProximoServicio - pm.flKmAvisoAnticipado)
           AND ISNULL(ck.flKilometrajeAcumulado, 0) < pm.flKmProximoServicio
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR pm.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND pm.iIdCliente = @iIdCliente))) AS iAlertasMantenimientoProximas,
        ISNULL((SELECT SUM(bc.mCosto) FROM [GCIA].[BitacoraCombustible] bc WITH(NOLOCK)
         WHERE bc.dtFechaCargaUTC >= @InicioMes
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR bc.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND bc.iIdCliente = @iIdCliente))), 0) AS mGastoCombustibleMes,
        ISNULL((SELECT SUM(bm.mCosto) FROM [GCIA].[BitacoraMantenimiento] bm WITH(NOLOCK)
         WHERE bm.dtFechaMantenimientoUTC >= @InicioMes
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR bm.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND bm.iIdCliente = @iIdCliente))), 0) AS mGastoMantenimientoMes,
        ISNULL((SELECT ROUND(AVG(bc.flRendimientoKmPorLitro), 2) FROM [GCIA].[BitacoraCombustible] bc WITH(NOLOCK)
         WHERE bc.flRendimientoKmPorLitro > 0
           AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR bc.iIdCliente = @iIdCliente)) OR (@bEsSuperAdmin = 0 AND bc.iIdCliente = @iIdCliente))), 0) AS flRendimientoPromedioKmL;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveImagenRegistro]
-- Propósito: Persiste evidencia/archivo en ImagenesRegistro con aislamiento por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveImagenRegistro]
(
    @iIdCliente     INT,
    @vchTablaOrigen VARCHAR(100),
    @iIdRegistro    INT,
    @vchUrlImagen   NVARCHAR(500),
    @vchBlobName    NVARCHAR(300) = NULL,
    @vchDescripcion NVARCHAR(200) = NULL,
    @iOrden         INT = 1,
    @iIdUsuarioAlta INT = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        INSERT INTO [GCIA].[ImagenesRegistro]
            (iIdCliente, vchTablaOrigen, iIdRegistro, vchUrlImagen, vchBlobName, vchDescripcion, iOrden, bActivo, iIdUsuarioAlta)
        VALUES
            (@iIdCliente, @vchTablaOrigen, @iIdRegistro, @vchUrlImagen, @vchBlobName, @vchDescripcion, @iOrden, 1, @iIdUsuarioAlta);

        SELECT CAST(1 AS BIT) AS bResult, 'Imagen guardada con éxito.' AS vchMessage,
               CAST(SCOPE_IDENTITY() AS INT) AS iIdImagen;
    END TRY
    BEGIN CATCH
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveImagenRegistro: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdImagen;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SPs FinOps IA: [GCIA].[spGetIaCachePorHash], [GCIA].[spSaveIaConsumo], [GCIA].[spGetResumenConsumoIA]
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetIaCachePorHash]
(
    @iIdCliente       INT,
    @vchTipoOperacion VARCHAR(30),
    @vchHashContexto  VARCHAR(64),
    @iHorasVigencia   INT = 12
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 1
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        iIdIaConsumo,
        nvchRespuestaCache,
        iTokensTotal AS iTokensAhorrados,
        dtFechaRegistroUTC
    FROM [GCIA].[IA_Consumo_Bitacora] WITH(NOLOCK)
    WHERE iIdCliente = @iIdCliente
      AND vchTipoOperacion = @vchTipoOperacion
      AND vchHashContexto = @vchHashContexto
      AND bDesdeCache = 0
      AND nvchRespuestaCache IS NOT NULL
      AND LEN(nvchRespuestaCache) > 0
      AND DATEDIFF(HOUR, dtFechaRegistroUTC, SYSUTCDATETIME()) <= @iHorasVigencia
    ORDER BY dtFechaRegistroUTC DESC, iIdIaConsumo DESC;
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spSaveIaConsumo]
(
    @iIdCliente         INT,
    @iIdUsuario         INT = NULL,
    @vchTipoOperacion   VARCHAR(30),
    @vchHashContexto    VARCHAR(64),
    @vchModelo          VARCHAR(80) = '',
    @iTokensEntrada     INT = 0,
    @iTokensSalida      INT = 0,
    @iTokensTotal       INT = 0,
    @mCostoRealUSD      DECIMAL(12,6) = 0,
    @mCostoCobroMXN     DECIMAL(12,4) = 0,
    @bDesdeCache        BIT = 0,
    @nvchPregunta       NVARCHAR(500) = NULL,
    @nvchRespuestaCache NVARCHAR(MAX) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO [GCIA].[IA_Consumo_Bitacora]
        (iIdCliente, iIdUsuario, vchTipoOperacion, vchHashContexto, vchModelo,
         iTokensEntrada, iTokensSalida, iTokensTotal, mCostoRealUSD, mCostoCobroMXN,
         bDesdeCache, nvchPregunta, nvchRespuestaCache)
    VALUES
        (@iIdCliente, NULLIF(@iIdUsuario, 0), @vchTipoOperacion, @vchHashContexto, @vchModelo,
         @iTokensEntrada, @iTokensSalida, @iTokensTotal, @mCostoRealUSD, @mCostoCobroMXN,
         @bDesdeCache, @nvchPregunta, @nvchRespuestaCache);

    SELECT CAST(1 AS BIT) AS bResult, '' AS vchMessage, CAST(SCOPE_IDENTITY() AS INT) AS iIdIaConsumo;
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spGetResumenConsumoIA]
(
    @iIdCliente    INT = -1,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @InicioMes DATETIME2(0) = DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1);

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        COUNT(1) AS iTotalPeticionesMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 0 THEN 1 ELSE 0 END), 0) AS iPeticionesRealesMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 1 THEN 1 ELSE 0 END), 0) AS iPeticionesCacheMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 0 THEN iTokensEntrada ELSE 0 END), 0) AS iTokensEntradaMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 0 THEN iTokensSalida ELSE 0 END), 0) AS iTokensSalidaMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 0 THEN iTokensTotal ELSE 0 END), 0) AS iTokensTotalMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 0 THEN mCostoRealUSD ELSE 0 END), 0) AS mCostoRealUSDMes,
        ISNULL(SUM(CASE WHEN bDesdeCache = 0 THEN mCostoCobroMXN ELSE 0 END), 0) AS mImporteFacturableMXN
    FROM [GCIA].[IA_Consumo_Bitacora] WITH(NOLOCK)
    WHERE dtFechaRegistroUTC >= @InicioMes
      AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND iIdCliente = @iIdCliente));
END
GO

-- -----------------------------------------------------------------------------------------
-- SPs Catálogos y Parámetros Globales
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetGrupos]
(
    @iIdGrupo INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        iIdGrupo,
        vchDescripcion,
        dtFechaAlta,
        bHabilitado
    FROM [GCIA].[Grupos] WITH(NOLOCK)
    WHERE (@iIdGrupo <= 0 OR iIdGrupo = @iIdGrupo)
    ORDER BY iIdGrupo ASC;
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spSaveGrupos]
(
    @iIdGrupo       INT,
    @vchDescripcion VARCHAR(100),
    @bHabilitado    BIT = 1,
    @dtFechaAlta    DATETIME2(0) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF ISNULL(@iIdGrupo, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[Grupos] (vchDescripcion, dtFechaAlta, bHabilitado)
            VALUES (@vchDescripcion, SYSUTCDATETIME(), @bHabilitado);
            SET @iIdGrupo = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE [GCIA].[Grupos] WITH(ROWLOCK)
            SET vchDescripcion = @vchDescripcion,
                bHabilitado    = @bHabilitado
            WHERE iIdGrupo = @iIdGrupo;
        END

        SELECT CAST(1 AS BIT) AS bResult, '' AS vchMessage, @iIdGrupo AS iIdGrupo;
    END TRY
    BEGIN CATCH
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveGrupos: ', ERROR_MESSAGE()) AS vchMessage, -1 AS iIdGrupo;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spGetCatalogos]
(
    @iIdCatalogo INT = -1,
    @iIdGrupo    INT = -1
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        iIdCatalogo,
        iIdGrupo,
        vchDescripcion,
        vchValor,
        dtFechaAlta,
        bHabilitado
    FROM [GCIA].[Catalogos] WITH(NOLOCK)
    WHERE (@iIdCatalogo <= 0 OR iIdCatalogo = @iIdCatalogo)
      AND (@iIdGrupo <= 0 OR iIdGrupo = @iIdGrupo)
    ORDER BY iIdGrupo ASC, vchDescripcion ASC;
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spSaveCatalogo]
(
    @iIdCatalogo    INT,
    @iIdGrupo       INT,
    @vchDescripcion VARCHAR(100),
    @vchValor       VARCHAR(100),
    @bHabilitado    BIT = 1,
    @dtFechaAlta    DATETIME2(0) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF ISNULL(@iIdCatalogo, 0) <= 0
        BEGIN
            INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, dtFechaAlta, bHabilitado)
            VALUES (@iIdGrupo, @vchDescripcion, @vchValor, SYSUTCDATETIME(), @bHabilitado);
            SET @iIdCatalogo = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE [GCIA].[Catalogos] WITH(ROWLOCK)
            SET iIdGrupo       = @iIdGrupo,
                vchDescripcion = @vchDescripcion,
                vchValor       = @vchValor,
                bHabilitado    = @bHabilitado
            WHERE iIdCatalogo = @iIdCatalogo;
        END

        SELECT CAST(1 AS BIT) AS bResult, '' AS vchMessage, @iIdCatalogo AS iIdCatalogo;
    END TRY
    BEGIN CATCH
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveCatalogo: ', ERROR_MESSAGE()) AS vchMessage, -1 AS iIdCatalogo;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spGetParametroPorAlias]
(
    @nvchAlias NVARCHAR(200)
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 1
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        iIdParametro,
        iIdParametroPadre,
        nvchAlias,
        nvchNombre,
        nvchNombreEN,
        nvchDescripcion,
        nvchDescripcionEN,
        iSecuencia,
        bTieneValores,
        nvchValor1,
        nvchValor2,
        bHabilitado
    FROM [GCIA].[Parametros] WITH(NOLOCK)
    WHERE nvchAlias = @nvchAlias
      AND bHabilitado = 1;
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spGetParametrosSmtp]
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @vchHost NVARCHAR(250) = N'smtp-relay.brevo.com';
    DECLARE @iPort INT = 587;
    DECLARE @vchUser NVARCHAR(250) = N'';
    DECLARE @vchPassword NVARCHAR(500) = N'';
    DECLARE @vchFromEmail NVARCHAR(250) = N'';
    DECLARE @vchFromName NVARCHAR(250) = N'GeoConecta';

    SELECT TOP 1
        @vchHost = ISNULL(NULLIF(LTRIM(RTRIM(nvchValor1)), N''), N'smtp-relay.brevo.com'),
        @iPort = TRY_CAST(nvchValor2 AS INT)
    FROM [GCIA].[Parametros] WITH(NOLOCK)
    WHERE nvchAlias = N'smtp.brevo.host' AND bHabilitado = 1;

    IF @iPort IS NULL OR @iPort <= 0 SET @iPort = 587;

    SELECT TOP 1
        @vchUser = ISNULL(LTRIM(RTRIM(nvchValor1)), N''),
        @vchPassword = ISNULL(LTRIM(RTRIM(nvchValor2)), N'')
    FROM [GCIA].[Parametros] WITH(NOLOCK)
    WHERE nvchAlias = N'smtp.brevo.credenciales' AND bHabilitado = 1;

    SELECT TOP 1
        @vchFromEmail = ISNULL(LTRIM(RTRIM(nvchValor1)), N''),
        @vchFromName = ISNULL(NULLIF(LTRIM(RTRIM(nvchValor2)), N''), N'GeoConecta')
    FROM [GCIA].[Parametros] WITH(NOLOCK)
    WHERE nvchAlias = N'smtp.brevo.remitente' AND bHabilitado = 1;

    SELECT
        CAST(1 AS BIT) AS bResult,
        N'' AS vchMessage,
        @vchHost AS vchHost,
        @iPort AS iPort,
        @vchUser AS vchUser,
        @vchPassword AS vchPassword,
        @vchFromEmail AS vchFromEmail,
        @vchFromName AS vchFromName;
END
GO

CREATE OR ALTER PROCEDURE [GCIA].[spGetParametroGemini]
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @vchModelo NVARCHAR(150) = N'gemini-2.5-flash';
    DECLARE @vchApiKey NVARCHAR(500) = N'';

    SELECT TOP 1
        @vchModelo = ISNULL(NULLIF(LTRIM(RTRIM(nvchValor1)), N''), N'gemini-2.5-flash'),
        @vchApiKey = ISNULL(LTRIM(RTRIM(nvchValor2)), N'')
    FROM [GCIA].[Parametros] WITH(NOLOCK)
    WHERE nvchAlias = N'ia.gemini.config' AND bHabilitado = 1;

    SELECT
        CAST(1 AS BIT) AS bResult,
        N'' AS vchMessage,
        @vchModelo AS vchModelo,
        @vchApiKey AS vchApiKey;
END
GO

-- =========================================================================================
-- BLOQUE 7: SEMILLAS IDEMPOTENTES (MÓDULOS, GRUPOS, CATÁLOGOS Y PARÁMETROS BASE)
-- =========================================================================================

-- 7.1 Módulos base
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Modulos] WHERE vchCodigo = 'MOD_TRACKING')
    INSERT INTO [GCIA].[Modulos] (vchCodigo, vchNombre, nvchDescripcion, vchRutaMenu, vchIcono, iOrden, bActivo, bExclusivoSuperAdmin)
    VALUES ('MOD_TRACKING', 'Torre de Control GPS', N'Rastreo GPS en tiempo real, historial y enlaces temporales', '/tracking', 'GpsFixed', 1, 1, 0);

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Modulos] WHERE vchCodigo = 'MOD_UNIDADES')
    INSERT INTO [GCIA].[Modulos] (vchCodigo, vchNombre, nvchDescripcion, vchRutaMenu, vchIcono, iOrden, bActivo, bExclusivoSuperAdmin)
    VALUES ('MOD_UNIDADES', 'Mi Flotilla (Unidades y Operadores)', N'Padrón de unidades vehiculares, IMEIs y choferes', '/unidades', 'DirectionsCar', 2, 1, 0);

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Modulos] WHERE vchCodigo = 'MOD_BITACORA')
    INSERT INTO [GCIA].[Modulos] (vchCodigo, vchNombre, nvchDescripcion, vchRutaMenu, vchIcono, iOrden, bActivo, bExclusivoSuperAdmin)
    VALUES ('MOD_BITACORA', 'Bitácora Operativa', N'Incidencias diarias, combustible, mantenimientos, odómetro y Copiloto IA', '/bitacora', 'ReceiptLong', 3, 1, 0);

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Modulos] WHERE vchCodigo = 'MOD_CATALOGOS')
    INSERT INTO [GCIA].[Modulos] (vchCodigo, vchNombre, nvchDescripcion, vchRutaMenu, vchIcono, iOrden, bActivo, bExclusivoSuperAdmin)
    VALUES ('MOD_CATALOGOS', 'Catálogos Globales', N'Administración global de catálogos del sistema', '/catalogos', 'Category', 99, 1, 1);

-- Desactivar módulo legado MOD_PROVEEDORES si existía en esquema previo
UPDATE [GCIA].[Modulos]
SET bActivo = 0
WHERE vchCodigo = 'MOD_PROVEEDORES' AND bActivo = 1;
GO

-- 7.2 Grupos y Catálogos base
DECLARE @iIdGrupoUnidades INT, @iIdGrupoMantenimiento INT, @iIdGrupoIncidencias INT;

SELECT @iIdGrupoUnidades = iIdGrupo FROM [GCIA].[Grupos] WHERE vchDescripcion = 'Tipos de Unidad';
IF @iIdGrupoUnidades IS NULL
BEGIN
    INSERT INTO [GCIA].[Grupos] (vchDescripcion, bHabilitado) VALUES ('Tipos de Unidad', 1);
    SET @iIdGrupoUnidades = SCOPE_IDENTITY();
END

SELECT @iIdGrupoMantenimiento = iIdGrupo FROM [GCIA].[Grupos] WHERE vchDescripcion = 'Tipos de Mantenimiento';
IF @iIdGrupoMantenimiento IS NULL
BEGIN
    INSERT INTO [GCIA].[Grupos] (vchDescripcion, bHabilitado) VALUES ('Tipos de Mantenimiento', 1);
    SET @iIdGrupoMantenimiento = SCOPE_IDENTITY();
END

SELECT @iIdGrupoIncidencias = iIdGrupo FROM [GCIA].[Grupos] WHERE vchDescripcion = 'Tipos de Incidencia';
IF @iIdGrupoIncidencias IS NULL
BEGIN
    INSERT INTO [GCIA].[Grupos] (vchDescripcion, bHabilitado) VALUES ('Tipos de Incidencia', 1);
    SET @iIdGrupoIncidencias = SCOPE_IDENTITY();
END

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoUnidades AND vchDescripcion = 'Camioneta Pickup')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoUnidades, 'Camioneta Pickup', 'PICKUP', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoUnidades AND vchDescripcion = 'Camión 3.5 Ton')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoUnidades, 'Camión 3.5 Ton', 'CAMION_35', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoUnidades AND vchDescripcion = 'Tractocamión')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoUnidades, 'Tractocamión', 'TRACTO', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoUnidades AND vchDescripcion = 'Automóvil / Utilitario')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoUnidades, 'Automóvil / Utilitario', 'AUTO', 1);

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoMantenimiento AND vchDescripcion = 'Servicio Preventivo / Afinación')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoMantenimiento, 'Servicio Preventivo / Afinación', 'PREVENTIVO', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoMantenimiento AND vchDescripcion = 'Cambio de Aceite y Filtros')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoMantenimiento, 'Cambio de Aceite y Filtros', 'ACEITE', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoMantenimiento AND vchDescripcion = 'Frenos y Suspensión')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoMantenimiento, 'Frenos y Suspensión', 'FRENOS', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoMantenimiento AND vchDescripcion = 'Llantas y Alineación')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoMantenimiento, 'Llantas y Alineación', 'LLANTAS', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoMantenimiento AND vchDescripcion = 'Reparación Correctiva')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoMantenimiento, 'Reparación Correctiva', 'CORRECTIVO', 1);

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoIncidencias AND vchDescripcion = 'Falla Mecánica en Ruta')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoIncidencias, 'Falla Mecánica en Ruta', 'FALLA_MECANICA', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoIncidencias AND vchDescripcion = 'Ponchadura / Llanta')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoIncidencias, 'Ponchadura / Llanta', 'LLANTA', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoIncidencias AND vchDescripcion = 'Siniestro / Choque')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoIncidencias, 'Siniestro / Choque', 'SINIESTRO', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoIncidencias AND vchDescripcion = 'Retraso / Tráfico / Bloqueo')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoIncidencias, 'Retraso / Tráfico / Bloqueo', 'RETRASO', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoIncidencias AND vchDescripcion = 'Infracción / Tránsito')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoIncidencias, 'Infracción / Tránsito', 'INFRACCION', 1);
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Catalogos] WHERE iIdGrupo = @iIdGrupoIncidencias AND vchDescripcion = 'Otro Reporte Operativo')
    INSERT INTO [GCIA].[Catalogos] (iIdGrupo, vchDescripcion, vchValor, bHabilitado) VALUES (@iIdGrupoIncidencias, 'Otro Reporte Operativo', 'OTRO', 1);
GO

-- 7.3 Parámetros base del sistema
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Parametros] WHERE nvchAlias = N'seguimiento.posiciones')
    INSERT INTO [GCIA].[Parametros] (nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, iSecuencia, bTieneValores, nvchValor1, bHabilitado)
    VALUES (N'seguimiento.posiciones', N'Máximo posiciones historial GPS', N'Max GPS History Points', N'Cantidad máxima de puntos en consulta histórica', 1, 1, N'500', 1);

IF NOT EXISTS (SELECT 1 FROM [GCIA].[Parametros] WHERE nvchAlias = N'link.tracker.online')
    INSERT INTO [GCIA].[Parametros] (nvchAlias, nvchNombre, nvchNombreEN, nvchDescripcion, iSecuencia, bTieneValores, nvchValor1, bHabilitado)
    VALUES (N'link.tracker.online', N'URL base visor público', N'Public Tracker Base URL', N'URL base para enlaces compartibles por UUID', 2, 1, N'https://tracking.geoconecta.com/', 1);
GO
