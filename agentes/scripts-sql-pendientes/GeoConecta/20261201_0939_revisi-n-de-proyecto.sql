-- Script SQL propuesto en planeación (NO ejecutado; pendiente de revisión humana)
IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
GO

-- =========================================================================================
-- GeoConecta — Reestructura Integral Multi-Tenant Esquema [GCIA] (v2.0)
-- Folio: OFIA-20261201-0020
-- Autor: Arquitecto Principal Engrama + agente-estratega-ia
-- Propósito:
--   1. Opcionalmente reiniciar (DROP/TRUNCATE controlado) las tablas obsoletas del esquema [GCIA].
--   2. Crear estructura limpia Tenant-First (Tenants -> Unidades, Operadores, Usuarios,
--      BitacoraIncidencias, BitacoraCombustible, BitacoraMantenimiento, TrackingGPS).
--   3. Crear UDTTs (DT*) y Stored Procedures base con aislamiento estricto por @iIdTenant
--      y contrato Engrama (bResult, vchMessage).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'GCIA')
    EXEC(N'CREATE SCHEMA [GCIA]');
GO

-- =========================================================================================
-- BLOQUE 0: LIMPIEZA CONTROLADA (SOLO SI EL PATRÓN ACTIVA @bEjecutarLimpiezaTotal = 1)
-- =========================================================================================
DECLARE @bEjecutarLimpiezaTotal BIT = 0; -- CAMBIAR A 1 SOLO PARA REINICIO TOTAL EN LIMPIO

IF @bEjecutarLimpiezaTotal = 1
BEGIN
    -- Eliminar FKs del esquema GCIA de forma dinámica
    DECLARE @sqlDropFK NVARCHAR(MAX) = N'';
    SELECT @sqlDropFK += N'ALTER TABLE [GCIA].' + QUOTENAME(OBJECT_NAME(parent_object_id))
                      + N' DROP CONSTRAINT ' + QUOTENAME(name) + N';' + CHAR(13)
    FROM sys.foreign_keys
    WHERE SCHEMA_NAME(schema_id) = N'GCIA';
    EXEC sp_executesql @sqlDropFK;

    -- Eliminar tablas obsoletas o a reestructurar en [GCIA]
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
    DROP TABLE IF EXISTS [GCIA].[Proveedores_Contactos];
    DROP TABLE IF EXISTS [GCIA].[Proveedores_Operadores];
    DROP TABLE IF EXISTS [GCIA].[Proveedores_Unidades_Vehiculares];
    DROP TABLE IF EXISTS [GCIA].[Proveedores];
    DROP TABLE IF EXISTS [GCIA].[Personas];
    DROP TABLE IF EXISTS [GCIA].[Unidades];
    DROP TABLE IF EXISTS [GCIA].[Operadores];
    DROP TABLE IF EXISTS [GCIA].[Usuarios];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Plantillas];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Suscripcion];
    DROP TABLE IF EXISTS [GCIA].[Tenants];
END
GO

-- =========================================================================================
-- BLOQUE 1: TABLAS MAESTRAS Y MULTI-TENANT CORE
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[Tenants]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Tenants] (
        iIdTenant             INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Tenants PRIMARY KEY,
        vchRfc                VARCHAR(20)       NOT NULL CONSTRAINT DF_Tenants_Rfc DEFAULT (''),
        vchRazonSocial        VARCHAR(200)      NOT NULL,
        vchNombreComercial    VARCHAR(200)      NOT NULL,
        vchEmail              VARCHAR(150)      NOT NULL,
        vchEmailAlertas       VARCHAR(150)      NULL,
        vchTelefono           VARCHAR(30)       NULL,
        vchWeb                VARCHAR(200)      NULL,
        vchZonaHoraria        VARCHAR(80)       NOT NULL CONSTRAINT DF_Tenants_TZ DEFAULT ('America/Mexico_City'),
        iLimiteUnidades       INT               NOT NULL CONSTRAINT DF_Tenants_LimUni DEFAULT (25),
        iLimiteUsuarios       INT               NOT NULL CONSTRAINT DF_Tenants_LimUsu DEFAULT (15),
        vchEstatusSuscripcion VARCHAR(30)       NOT NULL CONSTRAINT DF_Tenants_Estatus DEFAULT ('Activa')
            CONSTRAINT CK_GCIA_Tenants_Estatus CHECK (vchEstatusSuscripcion IN ('Activa', 'Prueba', 'Suspendida', 'Cancelada')),
        bActivo               BIT               NOT NULL CONSTRAINT DF_Tenants_Activo DEFAULT (1),
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_Tenants_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta        INT               NULL,
        dtFechaModificaUTC    DATETIME2(0)      NULL,
        iIdUsuarioModifica    INT               NULL
    );
END
GO

IF OBJECT_ID(N'[GCIA].[Usuarios]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Usuarios] (
        iIdUsuario              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Usuarios PRIMARY KEY,
        iIdTenant               INT               NULL, -- NULL únicamente permitido para SuperAdmin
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
        CONSTRAINT FK_GCIA_Usuarios_Tenants FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT CK_GCIA_Usuarios_TenantObligatorio CHECK (vchRol = 'SuperAdmin' OR iIdTenant IS NOT NULL)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Usuarios_Email ON [GCIA].[Usuarios](vchEmail);
    CREATE INDEX IX_GCIA_Usuarios_Tenant_Activo ON [GCIA].[Usuarios](iIdTenant, bActivo) INCLUDE (vchRol, vchEmail);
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

-- Catálogos globales (si no existen)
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

IF OBJECT_ID(N'[GCIA].[Tenant_Modulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Tenant_Modulos] (
        iIdTenantModulo     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TenantModulos PRIMARY KEY,
        iIdTenant           INT               NOT NULL,
        iIdModulo           INT               NOT NULL,
        dtFechaContratacion DATETIME2(0)      NOT NULL CONSTRAINT DF_TenMod_Fecha DEFAULT (SYSUTCDATETIME()),
        dtFechaCancelacion  DATETIME2(0)      NULL,
        bActivo             BIT               NOT NULL CONSTRAINT DF_TenMod_Activo DEFAULT (1),
        CONSTRAINT FK_GCIA_TenMod_Tenants FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_TenMod_Modulos FOREIGN KEY (iIdModulo) REFERENCES [GCIA].[Modulos](iIdModulo),
        CONSTRAINT UQ_GCIA_Tenant_Modulo UNIQUE (iIdTenant, iIdModulo)
    );
END
GO

-- =========================================================================================
-- BLOQUE 2: OPERACIÓN DIRECTA DEL CLIENTE (OPERADORES Y UNIDADES)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[Operadores]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Operadores] (
        iIdOperador             INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Operadores PRIMARY KEY,
        iIdTenant               INT               NOT NULL,
        iIdUsuario              INT               NULL, -- Opcional si el chofer entra al portal móvil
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
        CONSTRAINT FK_GCIA_Operadores_Tenants  FOREIGN KEY (iIdTenant)  REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Operadores_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Operadores_Tenant ON [GCIA].[Operadores](iIdTenant, bHabilitado);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades] (
        iIdUnidad            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Unidades PRIMARY KEY,
        iIdTenant            INT               NOT NULL,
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
        vchIMEI              VARCHAR(50)       NULL, -- Identificador único del GPS (SinoTrack / Traccar)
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
        CONSTRAINT FK_GCIA_Unidades_Tenants    FOREIGN KEY (iIdTenant)           REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Unidades_TipoUnidad FOREIGN KEY (iIdTipoUnidad)       REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Unidades_Operador   FOREIGN KEY (iIdOperadorAsignado) REFERENCES [GCIA].[Operadores](iIdOperador)
    );
    -- Placas únicas por cliente (permite que distintos clientes no choquen, y evita duplicados dentro del mismo cliente)
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_Tenant_Placas ON [GCIA].[Unidades](iIdTenant, vchPlacas) WHERE bHabilitado = 1;
    -- IMEI único a nivel global en toda la plataforma (un GPS físico solo puede estar en 1 unidad activa)
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_IMEI ON [GCIA].[Unidades](vchIMEI) WHERE vchIMEI IS NOT NULL AND vchIMEI <> '' AND bHabilitado = 1;
    CREATE INDEX IX_GCIA_Unidades_Tenant ON [GCIA].[Unidades](iIdTenant, bHabilitado, vchEstatusOperativo);
END
GO

-- =========================================================================================
-- BLOQUE 3: TELEMETRÍA GPS, SNAPSHOT TORRE DE CONTROL Y CUARENTENA
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[TrackingGPS_UltimaPosicion]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_UltimaPosicion] (
        iIdUnidad           INT           NOT NULL CONSTRAINT PK_GCIA_UltimaPos PRIMARY KEY,
        iIdTenant           INT           NOT NULL,
        iIdUltimoHistorico  BIGINT        NOT NULL,
        flLatitud           FLOAT         NOT NULL,
        flLongitud          FLOAT         NOT NULL,
        flRumbo             FLOAT         NOT NULL CONSTRAINT DF_UltPos_Rumbo DEFAULT (0),
        flVelocidad         FLOAT         NOT NULL CONSTRAINT DF_UltPos_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2) NOT NULL CONSTRAINT DF_UltPos_Comb DEFAULT (0),
        bEstadoMotor        BIT           NOT NULL CONSTRAINT DF_UltPos_Motor DEFAULT (0),
        vchUltimaAlarma     VARCHAR(60)   NULL,
        dtFechaRegistroUTC  DATETIME2(0)  NOT NULL,
        CONSTRAINT FK_GCIA_UltPos_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_UltPos_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant)
    );
    CREATE INDEX IX_GCIA_UltPos_Tenant ON [GCIA].[TrackingGPS_UltimaPosicion](iIdTenant, dtFechaRegistroUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[TrackingGPS_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_Historico] (
        iIdHistorico        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TrackHist PRIMARY KEY,
        iIdTenant           INT                  NOT NULL,
        iIdUnidad           INT                  NOT NULL,
        flLatitud           FLOAT                NOT NULL,
        flLongitud          FLOAT                NOT NULL,
        flRumbo             FLOAT                NOT NULL CONSTRAINT DF_Hist_Rumbo DEFAULT (0),
        flVelocidad         FLOAT                NOT NULL CONSTRAINT DF_Hist_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2)        NOT NULL CONSTRAINT DF_Hist_Comb DEFAULT (0),
        bEstadoMotor        BIT                  NOT NULL CONSTRAINT DF_Hist_Motor DEFAULT (0),
        vchAlarma           VARCHAR(60)          NULL,
        dtFechaRegistroUTC  DATETIME2(0)         NOT NULL,
        CONSTRAINT FK_GCIA_TrackHist_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_TrackHist_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant)
    );
    CREATE INDEX IX_GCIA_TrackHist_Tenant_Unidad_Fecha
        ON [GCIA].[TrackingGPS_Historico](iIdTenant, iIdUnidad, dtFechaRegistroUTC DESC)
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
        iIdTenant        INT               NOT NULL,
        iIdUnidad        INT               NOT NULL,
        vchUUID          VARCHAR(50)       NOT NULL,
        vchDestinatario  VARCHAR(150)      NULL,
        dtFechaInicioUTC DATETIME2(0)      NOT NULL,
        dtFechaFinUTC    DATETIME2(0)      NOT NULL,
        bHabilitado      BIT               NOT NULL CONSTRAINT DF_Links_Hab DEFAULT (1),
        dtFechaAltaUTC   DATETIME2(0)      NOT NULL CONSTRAINT DF_Links_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta   INT               NULL,
        CONSTRAINT FK_GCIA_Links_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Links_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Links_UUID ON [GCIA].[TrackingGPS_Links](vchUUID);
    CREATE INDEX IX_GCIA_Links_Tenant ON [GCIA].[TrackingGPS_Links](iIdTenant, bHabilitado);
END
GO

-- =========================================================================================
-- BLOQUE 4: BITÁCORA OPERATIVA (INCIDENCIAS, COMBUSTIBLE, MANTENIMIENTO, ODÓMETRO, FOTOS)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[ContadorKilometraje]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ContadorKilometraje] (
        iIdContadorKilometraje   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ContadorKm PRIMARY KEY,
        iIdTenant                INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        flKilometrajeAcumulado   FLOAT             NOT NULL CONSTRAINT DF_Km_Acum DEFAULT (0),
        vchFuenteActualizacion   VARCHAR(30)       NOT NULL CONSTRAINT DF_Km_Fuente DEFAULT ('GPS'),
        dtUltimaActualizacionUTC DATETIME2(0)      NOT NULL CONSTRAINT DF_Km_Fecha DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_ContadorKm_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_ContadorKm_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT UQ_GCIA_ContadorKm_Unidad   UNIQUE (iIdUnidad)
    );
    CREATE INDEX IX_GCIA_ContadorKm_Tenant ON [GCIA].[ContadorKilometraje](iIdTenant);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades_Planes_Mantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades_Planes_Mantenimiento] (
        iIdPlanMantenimiento     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_PlanesMant PRIMARY KEY,
        iIdTenant                INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Planes_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Planes_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE INDEX IX_GCIA_Planes_Tenant_Unidad ON [GCIA].[Unidades_Planes_Mantenimiento](iIdTenant, iIdUnidad, bActivo);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraIncidencias]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraIncidencias] (
        iIdBitacoraIncidencia INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitIncidencias PRIMARY KEY,
        iIdTenant             INT               NOT NULL,
        iIdUnidad             INT               NOT NULL,
        iIdOperador           INT               NULL,
        iIdTipoIncidencia     INT               NOT NULL, -- Catálogo grupo 'Tipos de Incidencia'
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
        CONSTRAINT FK_GCIA_Inc_Tenants    FOREIGN KEY (iIdTenant)         REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Inc_Unidades   FOREIGN KEY (iIdUnidad)         REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Inc_Operador   FOREIGN KEY (iIdOperador)       REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Inc_Tipo       FOREIGN KEY (iIdTipoIncidencia) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Inc_UsuAlta    FOREIGN KEY (iIdUsuarioAlta)    REFERENCES [GCIA].[Usuarios](iIdUsuario),
        CONSTRAINT FK_GCIA_Inc_UsuCierre  FOREIGN KEY (iIdUsuarioCierre)  REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Inc_Tenant_Estatus_Fecha
        ON [GCIA].[BitacoraIncidencias](iIdTenant, vchEstatus, dtFechaIncidenciaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraCombustible]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraCombustible] (
        iIdBitacoraCombustible  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitComb PRIMARY KEY,
        iIdTenant               INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Comb_Tenants  FOREIGN KEY (iIdTenant)      REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Comb_Unidades FOREIGN KEY (iIdUnidad)      REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Comb_Operador FOREIGN KEY (iIdOperador)    REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Comb_UsuAlta  FOREIGN KEY (iIdUsuarioAlta) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Comb_Tenant_Unidad_Fecha
        ON [GCIA].[BitacoraCombustible](iIdTenant, iIdUnidad, dtFechaCargaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraMantenimiento] (
        iIdBitacoraMantenimiento INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitMant PRIMARY KEY,
        iIdTenant                INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        iIdTipoMantenimiento     INT               NOT NULL,
        iIdPlanMantenimiento     INT               NULL, -- Si se liga a un plan, reinicia el ciclo preventivo
        vchTallerOProveedor      VARCHAR(150)      NULL,
        vchDescripcion           VARCHAR(1000)     NOT NULL,
        dtFechaMantenimientoUTC  DATETIME2(0)      NOT NULL,
        flKilometraje            FLOAT             NOT NULL,
        mCosto                   DECIMAL(18,2)     NOT NULL CONSTRAINT DF_Mant_Costo DEFAULT (0),
        vchUrlComprobante        VARCHAR(500)      NULL,
        iIdUsuarioAlta           INT               NULL,
        dtFechaAltaUTC           DATETIME2(0)      NOT NULL CONSTRAINT DF_Mant_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Mant_Tenants  FOREIGN KEY (iIdTenant)            REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Mant_Unidades FOREIGN KEY (iIdUnidad)            REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Mant_Tipo     FOREIGN KEY (iIdTipoMantenimiento) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Mant_Plan     FOREIGN KEY (iIdPlanMantenimiento) REFERENCES [GCIA].[Unidades_Planes_Mantenimiento](iIdPlanMantenimiento),
        CONSTRAINT FK_GCIA_Mant_UsuAlta  FOREIGN KEY (iIdUsuarioAlta)       REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Mant_Tenant_Unidad_Fecha
        ON [GCIA].[BitacoraMantenimiento](iIdTenant, iIdUnidad, dtFechaMantenimientoUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[ImagenesRegistro]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ImagenesRegistro] (
        iIdImagen       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Imagenes PRIMARY KEY,
        iIdTenant       INT               NOT NULL,
        vchTablaOrigen  VARCHAR(100)      NOT NULL,
        iIdRegistro     INT               NOT NULL,
        vchUrlImagen    NVARCHAR(500)     NOT NULL,
        vchBlobName     NVARCHAR(300)     NULL,
        vchDescripcion  NVARCHAR(200)     NULL,
        iOrden          INT               NOT NULL CONSTRAINT DF_Img_Orden DEFAULT (1),
        bActivo         BIT               NOT NULL CONSTRAINT DF_Img_Activo DEFAULT (1),
        iIdUsuarioAlta  INT               NULL,
        dtFechaAltaUTC  DATETIME2(0)      NOT NULL CONSTRAINT DF_Img_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Img_Tenants FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant)
    );
    CREATE INDEX IX_GCIA_Img_Tenant_Origen ON [GCIA].[ImagenesRegistro](iIdTenant, vchTablaOrigen, iIdRegistro);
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
-- BLOQUE 6: STORED PROCEDURES CLAVE CON AISLAMIENTO ESTRICTO MULTI-TENANT
-- =========================================================================================

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveAltaClienteCompleto]
-- Propósito: Alta atómica de un Cliente (Tenant) + Módulos + Usuario AdminCliente inicial
--            (exclusivo SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveAltaClienteCompleto]
(
    @vchRfc              VARCHAR(20),
    @vchRazonSocial      VARCHAR(200),
    @vchNombreComercial  VARCHAR(200),
    @vchEmailEmpresa     VARCHAR(150),
    @vchTelefono         VARCHAR(30) = NULL,
    @iLimiteUnidades     INT = 25,
    @iLimiteUsuarios     INT = 15,
    @vchAdminNombre      VARCHAR(100),
    @vchAdminApellido    VARCHAR(100),
    @vchAdminEmail       VARCHAR(150),
    @vchAdminPasswordHash VARCHAR(255),
    @iIdUsuarioAlta      INT,
    @LstModulos          [GCIA].[DT_ModuloAsignacion] READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdTenant INT = -1, @iIdUsuarioAdmin INT = -1;

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WITH(NOLOCK) WHERE vchEmail = @vchAdminEmail)
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Ya existe un usuario registrado con ese correo electrónico.' AS vchMessage,
                   -1 AS iIdTenant, -1 AS iIdUsuarioAdmin;
            RETURN;
        END

        BEGIN TRANSACTION;

        INSERT INTO [GCIA].[Tenants]
            (vchRfc, vchRazonSocial, vchNombreComercial, vchEmail, vchEmailAlertas, vchTelefono,
             iLimiteUnidades, iLimiteUsuarios, vchEstatusSuscripcion, bActivo, iIdUsuarioAlta)
        VALUES
            (@vchRfc, @vchRazonSocial, @vchNombreComercial, @vchEmailEmpresa, @vchEmailEmpresa, @vchTelefono,
             @iLimiteUnidades, @iLimiteUsuarios, 'Activa', 1, @iIdUsuarioAlta);

        SET @iIdTenant = SCOPE_IDENTITY();

        INSERT INTO [GCIA].[Usuarios]
            (iIdTenant, vchNombre, vchApellido, vchEmail, vchPasswordHash, vchRol, bRequiereCambioPassword, bActivo, iIdUsuarioAlta)
        VALUES
            (@iIdTenant, @vchAdminNombre, @vchAdminApellido, @vchAdminEmail, @vchAdminPasswordHash, 'AdminCliente', 1, 1, @iIdUsuarioAlta);

        SET @iIdUsuarioAdmin = SCOPE_IDENTITY();

        IF EXISTS (SELECT 1 FROM @LstModulos)
        BEGIN
            INSERT INTO [GCIA].[Tenant_Modulos] (iIdTenant, iIdModulo, bActivo)
            SELECT @iIdTenant, m.iIdModulo, m.bActivo
            FROM @LstModulos m
            INNER JOIN [GCIA].[Modulos] cat ON cat.iIdModulo = m.iIdModulo AND cat.bExclusivoSuperAdmin = 0;
        END
        ELSE
        BEGIN
            -- Por defecto habilitar todos los módulos comerciales activos
            INSERT INTO [GCIA].[Tenant_Modulos] (iIdTenant, iIdModulo, bActivo)
            SELECT @iIdTenant, iIdModulo, 1
            FROM [GCIA].[Modulos]
            WHERE bActivo = 1 AND bExclusivoSuperAdmin = 0;
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Cliente dado de alta exitosamente.' AS vchMessage,
               @iIdTenant AS iIdTenant, @iIdUsuarioAdmin AS iIdUsuarioAdmin;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult,
               CONCAT('spSaveAltaClienteCompleto: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdTenant, -1 AS iIdUsuarioAdmin;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetUnidades]
-- Propósito: Lista unidades vehiculares con aislamiento estricto por @iIdTenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetUnidades]
(
    @iIdTenant           INT,
    @bEsSuperAdmin       BIT = 0,
    @iIdUnidad           INT = -1,
    @vchEstatusOperativo VARCHAR(25) = '',
    @bSoloActivas        BIT = 1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdTenant, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido para consultar unidades.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUnidad,
        u.iIdTenant,
        t.vchNombreComercial AS vchNombreTenant,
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
    INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
    LEFT JOIN [GCIA].[Catalogos] c WITH(NOLOCK) ON u.iIdTipoUnidad = c.iIdCatalogo
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdTenant = u.iIdTenant
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdTenant <= 0 OR u.iIdTenant = @iIdTenant))
           OR (@bEsSuperAdmin = 0 AND u.iIdTenant = @iIdTenant))
      AND (@iIdUnidad <= 0 OR u.iIdUnidad = @iIdUnidad)
      AND (@vchEstatusOperativo = '' OR u.vchEstatusOperativo = @vchEstatusOperativo)
      AND (@bSoloActivas = 0 OR u.bHabilitado = 1)
    ORDER BY u.vchNumeroEconomico ASC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveUnidad]
-- Propósito: Inserta/actualiza una unidad validando límite de unidades, pertenencia al
--            tenant, operador del mismo tenant y unicidad de placas/IMEI.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveUnidad]
(
    @iIdUnidad           INT,
    @iIdTenant           INT,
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
        IF ISNULL(@iIdTenant, 0) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido.' AS vchMessage, -1 AS iIdUnidad;
            RETURN;
        END

        -- Validar que el operador asignado pertenezca al mismo Tenant
        IF (@iIdOperadorAsignado IS NOT NULL AND @iIdOperadorAsignado > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperadorAsignado AND iIdTenant = @iIdTenant)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su empresa.' AS vchMessage, -1 AS iIdUnidad;
                RETURN;
            END
        END
        ELSE SET @iIdOperadorAsignado = NULL;

        SET @vchIMEI = NULLIF(LTRIM(RTRIM(@vchIMEI)), '');

        BEGIN TRANSACTION;

        IF (@iIdUnidad <= 0)
        BEGIN
            -- Validar límite comercial de unidades del Tenant
            DECLARE @iLimite INT, @iActuales INT;
            SELECT @iLimite = iLimiteUnidades FROM [GCIA].[Tenants] WHERE iIdTenant = @iIdTenant;
            SELECT @iActuales = COUNT(1) FROM [GCIA].[Unidades] WHERE iIdTenant = @iIdTenant AND bHabilitado = 1;

            IF (@iActuales >= @iLimite)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult,
                       CONCAT('Ha alcanzado el límite contratado de ', @iLimite, ' unidades. Contacte a soporte para ampliar su plan.') AS vchMessage,
                       -1 AS iIdUnidad;
                RETURN;
            END

            INSERT INTO [GCIA].[Unidades]
                (iIdTenant, iIdTipoUnidad, iIdOperadorAsignado, vchNumeroEconomico, vchPlacas, vchMarca, vchModelo,
                 smAnio, vchColor, vchVIN, vchNumeroMotor, vchIMEI, vchTelefonoSimGPS, vchAseguradora, vchPolizaSeguro,
                 dtVigenciaPoliza, vchEstatusOperativo, bHabilitado, iIdUsuarioAlta)
            VALUES
                (@iIdTenant, @iIdTipoUnidad, @iIdOperadorAsignado, @vchNumeroEconomico, UPPER(LTRIM(RTRIM(@vchPlacas))),
                 @vchMarca, @vchModelo, @smAnio, @vchColor, @vchVIN, @vchNumeroMotor, @vchIMEI, @vchTelefonoSimGPS,
                 @vchAseguradora, @vchPolizaSeguro, @dtVigenciaPoliza, @vchEstatusOperativo, @bHabilitado, @iIdUsuarioOperacion);

            SET @iIdUnidad = SCOPE_IDENTITY();

            -- Inicializar odómetro en 0
            INSERT INTO [GCIA].[ContadorKilometraje] (iIdTenant, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdTenant, @iIdUnidad, 0, 'Inicial');

            -- Si el IMEI estaba en cuarentena, retirarlo de cuarentena
            IF @vchIMEI IS NOT NULL
                DELETE FROM [GCIA].[TrackingGPS_TramasNoAsignadas] WHERE vchIMEI = @vchIMEI;
        END
        ELSE
        BEGIN
            -- Guardia anti-IDOR: verificar que la unidad pertenezca al Tenant
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su empresa.' AS vchMessage, -1 AS iIdUnidad;
                RETURN;
            END

            UPDATE [GCIA].[Unidades] WITH(ROWLOCK)
            SET iIdTipoUnidad       = @iIdTipoUnidad,
                iIdOperadorAsignado = @iIdOperadorAsignado,
                vchNumeroEconomico  = @vchNumeroEconomico,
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
                vchEstatusOperativo = @vchEstatusOperativo,
                bHabilitado         = @bHabilitado,
                dtFechaModificaUTC  = SYSUTCDATETIME(),
                iIdUsuarioModifica  = @iIdUsuarioOperacion
            WHERE iIdUnidad = @iIdUnidad
              AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant);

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
-- Propósito: Ingesta GPS desde Worker (Traccar/SinoTrack). Resuelve Unidad + Tenant por IMEI,
--            envía IMEIs desconocidos a cuarentena (NUNCA a Unidad #1), actualiza snapshot
--            de Torre de Control, acumula odómetro y evalúa alertas de mantenimiento.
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
    @dtFechaRegistroUTC DATETIME2(0) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaRegistroUTC IS NULL SET @dtFechaRegistroUTC = SYSUTCDATETIME();
    SET @vchIMEI = LTRIM(RTRIM(ISNULL(@vchIMEI, '')));

    DECLARE @iIdUnidad INT = -1, @iIdTenant INT = -1, @vchPlacas VARCHAR(20) = '',
            @vchEmailAlertas VARCHAR(150) = '', @iIdHistorico BIGINT = -1,
            @flKmAcumulado FLOAT = 0, @bAlertaMant BIT = 0, @vchDetalleAlerta VARCHAR(500) = '';

    BEGIN TRY
        SELECT TOP 1
            @iIdUnidad = u.iIdUnidad,
            @iIdTenant = u.iIdTenant,
            @vchPlacas = u.vchPlacas,
            @vchEmailAlertas = COALESCE(NULLIF(t.vchEmailAlertas, ''), t.vchEmail, '')
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
        WHERE u.vchIMEI = @vchIMEI
          AND u.bHabilitado = 1
          AND t.bActivo = 1;

        -- IMEI no registrado: registrar en cuarentena y NO contaminar ninguna unidad
        IF @iIdUnidad <= 0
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

            SELECT CAST(0 AS BIT) AS bResult, 'IMEI no asignado; trama enviada a cuarentena.' AS vchMessage,
                   CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdTenant,
                   CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
                   '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
            RETURN;
        END

        BEGIN TRANSACTION;

        -- 1. Insertar en histórico particionable por tenant
        INSERT INTO [GCIA].[TrackingGPS_Historico]
            (iIdTenant, iIdUnidad, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchAlarma, dtFechaRegistroUTC)
        VALUES
            (@iIdTenant, @iIdUnidad, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @dtFechaRegistroUTC);

        SET @iIdHistorico = SCOPE_IDENTITY();

        -- 2. Actualizar Snapshot de Última Posición (Torre de Control < 5ms)
        MERGE [GCIA].[TrackingGPS_UltimaPosicion] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED AND @dtFechaRegistroUTC >= tgt.dtFechaRegistroUTC THEN
            UPDATE SET iIdTenant = @iIdTenant, iIdUltimoHistorico = @iIdHistorico,
                       flLatitud = @flLatitud, flLongitud = @flLongitud, flRumbo = @flRumbo,
                       flVelocidad = @flVelocidad, mNivelCombustible = @mNivelCombustible,
                       bEstadoMotor = @bEstadoMotor, vchUltimaAlarma = @vchAlarma,
                       dtFechaRegistroUTC = @dtFechaRegistroUTC
        WHEN NOT MATCHED THEN
            INSERT (iIdUnidad, iIdTenant, iIdUltimoHistorico, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchUltimaAlarma, dtFechaRegistroUTC)
            VALUES (@iIdUnidad, @iIdTenant, @iIdHistorico, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @dtFechaRegistroUTC);

        -- 3. Acumular odómetro GPS (ignorar saltos absurdos > 50 km en una sola trama)
        DECLARE @flDeltaKm FLOAT = CASE WHEN @flDistanciaMetros > 0 AND @flDistanciaMetros <= 50000 THEN (@flDistanciaMetros / 1000.0) ELSE 0 END;

        MERGE [GCIA].[ContadorKilometraje] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED THEN
            UPDATE SET flKilometrajeAcumulado = tgt.flKilometrajeAcumulado + @flDeltaKm,
                       vchFuenteActualizacion = 'GPS',
                       dtUltimaActualizacionUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdTenant, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdTenant, @iIdUnidad, @flDeltaKm, 'GPS');

        SELECT @flKmAcumulado = flKilometrajeAcumulado FROM [GCIA].[ContadorKilometraje] WHERE iIdUnidad = @iIdUnidad;

        -- 4. Evaluar si se disparó una nueva alerta de mantenimiento preventivo
        SELECT TOP 1
            @bAlertaMant = 1,
            @vchDetalleAlerta = CONCAT(vchNombreServicio, ' (',
                CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END,
                ': ', CAST(ROUND(@flKmAcumulado, 1) AS VARCHAR(20)), ' / ', CAST(ROUND(flKmProximoServicio, 1) AS VARCHAR(20)), ' km)')
        FROM [GCIA].[Unidades_Planes_Mantenimiento]
        WHERE iIdUnidad = @iIdUnidad AND iIdTenant = @iIdTenant AND bActivo = 1
          AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado)
          AND (dtUltimaAlertaEnviadaUTC IS NULL OR DATEDIFF(HOUR, dtUltimaAlertaEnviadaUTC, SYSUTCDATETIME()) >= 24);

        IF @bAlertaMant = 1
        BEGIN
            UPDATE [GCIA].[Unidades_Planes_Mantenimiento]
            SET dtUltimaAlertaEnviadaUTC = SYSUTCDATETIME(),
                vchUltimoEstatusAlertado = CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END
            WHERE iIdUnidad = @iIdUnidad AND iIdTenant = @iIdTenant AND bActivo = 1
              AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Trama GPS procesada.' AS vchMessage,
               @iIdHistorico AS iIdHistorico, @iIdUnidad AS iIdUnidad, @iIdTenant AS iIdTenant,
               @flKmAcumulado AS flKilometrajeAcumulado, @bAlertaMant AS bAlertaMantenimiento,
               @vchDetalleAlerta AS vchDetalleAlerta, @vchEmailAlertas AS vchEmailAlertas, @vchPlacas AS vchPlacas;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveTrackingData: ', ERROR_MESSAGE()) AS vchMessage,
               CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdTenant,
               CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
               '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTorreControlUltimasPosiciones]
-- Propósito: Consulta ultrarrápida desde snapshot UltimaPosicion, 100% aislada por Tenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTorreControlUltimasPosiciones]
(
    @iIdTenant     INT,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdTenant, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        ISNULL(up.iIdUltimoHistorico, 0) AS iIdHistorico,
        u.iIdUnidad,
        u.iIdTenant,
        t.vchNombreComercial AS vchNombreTenant,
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
    INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdTenant = u.iIdTenant
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    WHERE u.bHabilitado = 1
      AND ((@bEsSuperAdmin = 1 AND (@iIdTenant <= 0 OR u.iIdTenant = @iIdTenant))
           OR (@bEsSuperAdmin = 0 AND u.iIdTenant = @iIdTenant))
    ORDER BY bEnLinea DESC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTrackingHistoricoRuta]
-- Propósito: Consulta recorrido histórico por fechas o últimas N posiciones con guardia Tenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTrackingHistoricoRuta]
(
    @iIdTenant         INT,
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
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant)
    )
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su empresa.' AS vchMessage;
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
          AND (@bEsSuperAdmin = 1 OR h.iIdTenant = @iIdTenant)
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
-- SP: [GCIA].[spSaveBitacoraIncidencia]
-- Propósito: Registra o actualiza incidencias operativas diarias con aislamiento por Tenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveBitacoraIncidencia]
(
    @iIdBitacoraIncidencia INT,
    @iIdTenant             INT,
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

    BEGIN TRY
        -- Validar pertenencia de la unidad al Tenant
        IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su empresa.' AS vchMessage, -1 AS iIdBitacoraIncidencia;
            RETURN;
        END

        BEGIN TRANSACTION;

        IF @iIdBitacoraIncidencia <= 0
        BEGIN
            INSERT INTO [GCIA].[BitacoraIncidencias]
                (iIdTenant, iIdUnidad, iIdOperador, iIdTipoIncidencia, vchSeveridad, vchEstatus,
                 vchTitulo, vchDescripcion, dtFechaIncidenciaUTC, flKilometraje, flLatitud, flLongitud,
                 mCostoEstimado, vchUrlEvidencia, iIdUsuarioAlta)
            VALUES
                (@iIdTenant, @iIdUnidad, NULLIF(@iIdOperador, 0), @iIdTipoIncidencia, @vchSeveridad, 'Abierta',
                 @vchTitulo, @vchDescripcion, @dtFechaIncidenciaUTC, @flKilometraje, @flLatitud, @flLongitud,
                 @mCostoEstimado, @vchUrlEvidencia, @iIdUsuarioOperacion);

            SET @iIdBitacoraIncidencia = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[BitacoraIncidencias] WHERE iIdBitacoraIncidencia = @iIdBitacoraIncidencia AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la incidencia no pertenece a su empresa.' AS vchMessage, -1 AS iIdBitacoraIncidencia;
                RETURN;
            END

            UPDATE [GCIA].[BitacoraIncidencias] WITH(ROWLOCK)
            SET iIdTipoIncidencia = @iIdTipoIncidencia,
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
              AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Incidencia guardada correctamente.' AS vchMessage,
               @iIdBitacoraIncidencia AS iIdBitacoraIncidencia,
               t.vchEmailAlertas AS vchEmailAlertas,
               u.vchPlacas AS vchPlacas
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
        WHERE u.iIdUnidad = @iIdUnidad;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveBitacoraIncidencia: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetBitacoraIncidencias]
-- Propósito: Consulta incidencias filtradas por Tenant, unidad, estatus y severidad.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetBitacoraIncidencias]
(
    @iIdTenant    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad    INT = -1,
    @vchEstatus   VARCHAR(20) = '',
    @vchSeveridad VARCHAR(20) = ''
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdTenant, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        i.iIdBitacoraIncidencia,
        i.iIdTenant,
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
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdTenant <= 0 OR i.iIdTenant = @iIdTenant))
           OR (@bEsSuperAdmin = 0 AND i.iIdTenant = @iIdTenant))
      AND (@iIdUnidad <= 0 OR i.iIdUnidad = @iIdUnidad)
      AND (@vchEstatus = '' OR i.vchEstatus = @vchEstatus)
      AND (@vchSeveridad = '' OR i.vchSeveridad = @vchSeveridad)
    ORDER BY i.dtFechaIncidenciaUTC DESC;
END
GO
GO