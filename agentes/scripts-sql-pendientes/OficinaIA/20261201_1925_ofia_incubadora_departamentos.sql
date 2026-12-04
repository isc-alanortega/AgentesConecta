-- =========================================================================================
-- PROYECTO: Conecta Software Oficina (OficinaIA - Esquema OFIA)
-- ARCHIVO: 20261201_1925_ofia_incubadora_departamentos.sql (Actualizado v2 Dual-Agent)
-- PROPÓSITO:
--   Soporte persistente para el Departamento de Incubación Dual ('ZONA_INCUBADORA'):
--   1) OFIA.DepartamentoProyecto: cuartos/suites departamentales dinámicos 3D/2D (soporta
--      1 agente Backend/Admin o Suite Doble de 2 agentes: Backend/Admin + Frontend SharedUI/MAUI).
--   2) OFIA.SesionIncubacion: entrevistas paso a paso con el Acta Constitutiva en vivo.
--   3) Semilla idempotente de 'agente-incubadora' y 'agente-frontend-maui' en ambas oficinas.
-- NOTA: Script NO ejecutado automáticamente (100% Read-Only para agentes; cuenta además
--       con respaldo automático en Sidecar JSON local para funcionar de inmediato).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'OFIA.DepartamentoProyecto', N'U') IS NULL
BEGIN
    CREATE TABLE OFIA.DepartamentoProyecto
    (
        iIdDepartamento          INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_OFIA_DepartamentoProyecto PRIMARY KEY,
        vchCodigoZona            VARCHAR(60)       NOT NULL CONSTRAINT UQ_OFIA_Depto_CodigoZona UNIQUE,
        vchSlug                  VARCHAR(40)       NOT NULL CONSTRAINT UQ_OFIA_Depto_Slug UNIQUE,
        vchCodigoAgenteBack      VARCHAR(60)       NOT NULL,
        vchCodigoAgenteFront     VARCHAR(60)       NOT NULL CONSTRAINT DF_OFIA_Depto_AgFront DEFAULT (''),
        nvchNombreProyecto       NVARCHAR(120)     NOT NULL,
        nvchNombreDepartamento   NVARCHAR(140)     NOT NULL,
        vchEsquemaSql            VARCHAR(12)       NOT NULL,
        vchColorHex              VARCHAR(12)       NOT NULL CONSTRAINT DF_OFIA_Depto_Color DEFAULT ('#0EA5E9'),
        bIncluyeFrontendMaui     BIT               NOT NULL CONSTRAINT DF_OFIA_Depto_FrontMaui DEFAULT (1),
        iIdOficinaSede           INT               NOT NULL CONSTRAINT DF_OFIA_Depto_Oficina DEFAULT (1),
        iOrdenAla                INT               NOT NULL CONSTRAINT DF_OFIA_Depto_Orden DEFAULT (0),
        iRoomX                   INT               NOT NULL,
        iRoomY                   INT               NOT NULL,
        iRoomW                   INT               NOT NULL CONSTRAINT DF_OFIA_Depto_W DEFAULT (196),
        iRoomH                   INT               NOT NULL CONSTRAINT DF_OFIA_Depto_H DEFAULT (178),
        iDeskBackX               INT               NOT NULL,
        iDeskBackY               INT               NOT NULL,
        iDeskFrontX              INT               NOT NULL CONSTRAINT DF_OFIA_Depto_DFX DEFAULT (0),
        iDeskFrontY              INT               NOT NULL CONSTRAINT DF_OFIA_Depto_DFY DEFAULT (0),
        iPuertoApi               INT               NOT NULL CONSTRAINT DF_OFIA_Depto_PuertoApi DEFAULT (5310),
        iPuertoPwaAdmin          INT               NOT NULL CONSTRAINT DF_OFIA_Depto_PuertoPwa DEFAULT (5311),
        iPuertoClientWeb         INT               NOT NULL CONSTRAINT DF_OFIA_Depto_PuertoCli DEFAULT (5312),
        nvchRutaRepoAlan         NVARCHAR(400)     NOT NULL CONSTRAINT DF_OFIA_Depto_RepoAlan DEFAULT (N''),
        nvchRutaRepoMagdaleno    NVARCHAR(400)     NOT NULL CONSTRAINT DF_OFIA_Depto_RepoMag DEFAULT (N''),
        bTieneWorker             BIT               NOT NULL CONSTRAINT DF_OFIA_Depto_Worker DEFAULT (0),
        bActivo                  BIT               NOT NULL CONSTRAINT DF_OFIA_Depto_Activo DEFAULT (1),
        dtCreacion               DATETIME2(0)      NOT NULL CONSTRAINT DF_OFIA_Depto_Fecha DEFAULT (SYSUTCDATETIME())
    );
END
GO

IF OBJECT_ID(N'OFIA.SesionIncubacion', N'U') IS NULL
BEGIN
    CREATE TABLE OFIA.SesionIncubacion
    (
        iIdSesion              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_OFIA_SesionIncubacion PRIMARY KEY,
        vchFolioIncubacion     VARCHAR(32)       NOT NULL CONSTRAINT UQ_OFIA_SesionInc_Folio UNIQUE,
        iIdOficinaSolicitante  INT               NOT NULL CONSTRAINT DF_OFIA_SesionInc_Ofi DEFAULT (1),
        nvchTituloIdea         NVARCHAR(200)     NOT NULL,
        vchEstatus             VARCHAR(30)       NOT NULL CONSTRAINT DF_OFIA_SesionInc_Est DEFAULT ('ENTREVISTA_ACTIVA'),
        iEtapaActual           INT               NOT NULL CONSTRAINT DF_OFIA_SesionInc_Etapa DEFAULT (1),
        nvchMensajesJson       NVARCHAR(MAX)     NOT NULL CONSTRAINT DF_OFIA_SesionInc_Msgs DEFAULT (N'[]'),
        nvchActaDecisionesJson NVARCHAR(MAX)     NOT NULL CONSTRAINT DF_OFIA_SesionInc_Acta DEFAULT (N'{}'),
        iIdDepartamentoCreado  INT               NULL CONSTRAINT FK_OFIA_SesionInc_Depto REFERENCES OFIA.DepartamentoProyecto(iIdDepartamento),
        dtCreacion             DATETIME2(0)      NOT NULL CONSTRAINT DF_OFIA_SesionInc_Creacion DEFAULT (SYSUTCDATETIME()),
        dtActualizacion        DATETIME2(0)      NOT NULL CONSTRAINT DF_OFIA_SesionInc_Act DEFAULT (SYSUTCDATETIME())
    );
END
GO

-- Semillas idempotentes del Dúo de Incubación ('agente-incubadora' y 'agente-frontend-maui')
IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 1 AND vchCodigoAgente = 'agente-incubadora')
    INSERT INTO OFIA.AgenteEstado
        (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
    VALUES
        (1, 'agente-incubadora', N'Arq. Incubadora Back', N'Fundador Back', '#0EA5E9', N'Incubadora Backend & PWA', N'D:\Proyectos\PlantillaPWA', '', 0, 'ZONA_INCUBADORA', 498, 82, 498, 82, 'TYPING', N'Listo en la Incubadora para diseñar Backend, SQL y Admin PWA de nuevos proyectos.', 0, 60, 100, SYSUTCDATETIME());

IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 1 AND vchCodigoAgente = 'agente-frontend-maui')
    INSERT INTO OFIA.AgenteEstado
        (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
    VALUES
        (1, 'agente-frontend-maui', N'Arq. Frontend & MAUI', N'SharedUI MAUI', '#EC4899', N'SharedUI + Web + MAUI', N'D:\Proyectos\SANTIAGOIA', '', 0, 'ZONA_INCUBADORA', 602, 82, 602, 82, 'TYPING', N'Listo para crear o modificar Frontends SharedUI + Web + App Móvil MAUI.', 0, 60, 100, SYSUTCDATETIME());

IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 2 AND vchCodigoAgente = 'agente-incubadora')
    INSERT INTO OFIA.AgenteEstado
        (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
    VALUES
        (2, 'agente-incubadora', N'Arq. Incubadora Back', N'Fundador Back', '#0EA5E9', N'Incubadora Backend & PWA', N'C:\AgenteConecta\Metodologia\TemplatePWA', '', 0, 'ZONA_INCUBADORA', 498, 82, 498, 82, 'TYPING', N'Listo en la Incubadora para diseñar Backend, SQL y Admin PWA de nuevos proyectos.', 0, 60, 100, SYSUTCDATETIME());

IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 2 AND vchCodigoAgente = 'agente-frontend-maui')
    INSERT INTO OFIA.AgenteEstado
        (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
    VALUES
        (2, 'agente-frontend-maui', N'Arq. Frontend & MAUI', N'SharedUI MAUI', '#EC4899', N'SharedUI + Web + MAUI', N'C:\AgenteConecta\Conecta\SantiagoConectaIA', '', 0, 'ZONA_INCUBADORA', 602, 82, 602, 82, 'TYPING', N'Listo para crear o modificar Frontends SharedUI + Web + App Móvil MAUI.', 0, 60, 100, SYSUTCDATETIME());
GO
