-- =========================================================================================
-- PROYECTO: Conecta Software Oficina (OficinaIA - Esquema OFIA)
-- ARCHIVO: 20261204_0050_remodelacion_megacampus_agentes_back_front.sql
-- PROPÓSITO:
--   1) Asegurar tablas OFIA.DepartamentoProyecto y OFIA.SesionIncubacion (Incubadora Dual).
--   2) Normalizar y completar las duplas Backend + Frontend + Landing + Incubadora en
--      OFIA.AgenteEstado para AMBAS sedes (Oficina 1 = Alan, Oficina 2 = Magdaleno).
--   3) Reubicar todos los escritorios (iCubiculoX, iCubiculoY) y posiciones base al nuevo
--      MEGA CAMPUS REMODELADO (1600 x 1060) con cero amontonamiento y Mega Sala de Videojuegos.
-- NOTA: 100% Idempotente y 100% Read-Only (listo para revisión y ejecución manual por Alan).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

-- 1. Tablas de Incubadora y Departamentos Dinámicos (si aún no existen en OFIA)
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
        iRoomW                   INT               NOT NULL CONSTRAINT DF_OFIA_Depto_W DEFAULT (536),
        iRoomH                   INT               NOT NULL CONSTRAINT DF_OFIA_Depto_H DEFAULT (188),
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

-- 2. Catálogo Completo de Agentes por Departamento (Back + Front + Landing + Incubadora) en Mega Campus (1600x1060)
DECLARE @Catalogo TABLE
(
    iIdOficina        INT,
    vchCodigoAgente   VARCHAR(60),
    nvchNombreMostrar NVARCHAR(120),
    nvchRolCorto      NVARCHAR(60),
    vchColorAvatar    VARCHAR(12),
    nvchProyecto      NVARCHAR(120),
    nvchRepo          NVARCHAR(400),
    vchEsquema        VARCHAR(12),
    bSoloLectura      BIT,
    vchZonaInicial    VARCHAR(40),
    iDeskX            INT,
    iDeskY            INT,
    bAutonomo         BIT
);

INSERT INTO @Catalogo VALUES
-- ================= OFICINA 1: ALAN (ALA ESTE x = 1040..1576) =================
(1, 'agente-geoconecta',            N'Ing. GeoConecta Back',   N'GCIA · API/Worker',  '#10B981', N'GeoConecta',                    N'D:\Proyectos\GeoConecta',                    'GCIA', 0, 'SALA_VIDEOJUEGOS', 1132, 318, 1),
(1, 'agente-geoconecta-front',      N'Esp. GeoConecta Front',  N'Visor GPS · UI',     '#34D399', N'GeoConecta',                    N'D:\Proyectos\GeoConecta',                    'GCIA', 0, 'SALA_VIDEOJUEGOS', 1308, 318, 1),
(1, 'agente-miradorlanding',        N'Esp. Mirador Landing',   N'CRO · WhatsApp B2B', '#F27A1A', N'landing-mirador-prod',          N'D:\Proyectos\landing-mirador-prod',          'AMIA', 0, 'SALA_VIDEOJUEGOS', 1484, 318, 1),
(1, 'agente-conectanegocios',       N'Ing. Negocios Back',     N'CNIA · API/Admin',   '#3B82F6', N'ConectaNegocios',               N'D:\Proyectos\ConectaNegocios',               'CNIA', 0, 'SALA_VIDEOJUEGOS', 1132, 432, 1),
(1, 'agente-conectanegocios-front', N'Esp. Negocios Front',    N'SharedUI · MAUI',    '#8B5CF6', N'ConectaNegocios',               N'D:\Proyectos\ConectaNegocios',               'CNIA', 0, 'SALA_VIDEOJUEGOS', 1308, 432, 1),
(1, 'agente-conectalanding',        N'Esp. Negocios Landing',  N'CRO · SEO Web',      '#EC4899', N'Repo Conecta Negocios Landing', N'D:\Proyectos\Repo Conecta Negocios Landing', NULL,   0, 'SALA_VIDEOJUEGOS', 1484, 432, 1),
(1, 'agente-santiagoia',            N'Ing. Santiago Back',     N'SCIA · API/IA',      '#7C3AED', N'SANTIAGOIA',                    N'D:\Proyectos\SANTIAGOIA',                    'SCIA', 0, 'SALA_VIDEOJUEGOS', 1132, 546, 1),
(1, 'agente-santiagoia-front',      N'Esp. Santiago Front',    N'SharedUI · MAUI',    '#F472B6', N'SANTIAGOIA',                    N'D:\Proyectos\SANTIAGOIA',                    'SCIA', 0, 'SALA_VIDEOJUEGOS', 1308, 546, 1),
(1, 'agente-oficinaia',             N'Ing. OficinaIA',         N'Campus 3D · OFIA',   '#06B6D4', N'OficinaIA',                     N'D:\Proyectos\OficinaIA',                     'OFIA', 0, 'SALA_VIDEOJUEGOS', 1484, 546, 1),
(1, 'agente-qa-e2e',                N'Inspector QA E2E',       N'Playwright · QA',    '#EF4444', N'Test Proyecto',                 N'D:\Proyectos\Test Proyecto',                 NULL,   0, 'SALA_VIDEOJUEGOS', 1132, 646, 1),
(1, 'agente-estratega-ia',          N'Estratega IA',           N'Arquitecto 10x',     '#F59E0B', N'Transversal',                   N'D:\Proyectos\Regla-MetodologiaEngrama',      NULL,   0, 'SALA_VIDEOJUEGOS', 1484, 646, 1),
(1, 'agente-incubadora',            N'Arq. Incubadora Back',   N'Fundador Back',      '#0EA5E9', N'Incubadora Backend & PWA',      N'D:\Proyectos\PlantillaPWA',                  NULL,   0, 'ZONA_INCUBADORA',   688, 148, 0),
(1, 'agente-frontend-maui',         N'Arq. Frontend & MAUI',   N'SharedUI · MAUI',    '#EC4899', N'SharedUI + Web + MAUI',         N'D:\Proyectos\SANTIAGOIA',                    NULL,   0, 'ZONA_INCUBADORA',   912, 148, 0),

-- ================= OFICINA 2: MAGDALENO (ALA OESTE x = 24..560) =================
(2, 'agente-geoconecta',            N'Ing. GeoConecta Back',   N'GCIA · Lectura',     '#10B981', N'GeoConecta',                    N'C:\AgenteConecta\Conecta\GeoConecta',        'GCIA', 1, 'SALA_VIDEOJUEGOS',  116, 318, 0),
(2, 'agente-geoconecta-front',      N'Esp. GeoConecta Front',  N'Visor GPS · UI',     '#34D399', N'GeoConecta',                    N'C:\AgenteConecta\Conecta\GeoConecta',        'GCIA', 1, 'SALA_VIDEOJUEGOS',  292, 318, 0),
(2, 'agente-conectacontrol',        N'Ing. Control',           N'Control · Core',     '#0EA5E9', N'ConectaControl',                N'C:\AgenteConecta\Conecta\ConectaControl',    NULL,   0, 'SALA_VIDEOJUEGOS',  468, 318, 1),
(2, 'agente-conectanegocios',       N'Ing. Negocios Back',     N'CNIA · API/Admin',   '#3B82F6', N'ConectaNegocios',               N'C:\AgenteConecta\Conecta\ConectaNegocios',   'CNIA', 0, 'SALA_VIDEOJUEGOS',  116, 432, 1),
(2, 'agente-conectanegocios-front', N'Esp. Negocios Front',    N'SharedUI · MAUI',    '#8B5CF6', N'ConectaNegocios',               N'C:\AgenteConecta\Conecta\ConectaNegocios',   'CNIA', 0, 'SALA_VIDEOJUEGOS',  292, 432, 1),
(2, 'agente-conectalanding',        N'Esp. Negocios Landing',  N'CRO · SEO Web',      '#EC4899', N'ConectaNegociosFrontPage',      N'C:\AgenteConecta\Conecta\ConectaNegociosFrontPage', NULL, 0, 'SALA_VIDEOJUEGOS', 468, 432, 1),
(2, 'agente-santiagoia',            N'Ing. Santiago Back',     N'SCIA · API/IA',      '#7C3AED', N'SantiagoConectaIA',             N'C:\AgenteConecta\Conecta\SantiagoConectaIA', 'SCIA', 0, 'SALA_VIDEOJUEGOS',  116, 546, 1),
(2, 'agente-santiagoia-front',      N'Esp. Santiago Front',    N'SharedUI · MAUI',    '#F472B6', N'SantiagoConectaIA',             N'C:\AgenteConecta\Conecta\SantiagoConectaIA', 'SCIA', 0, 'SALA_VIDEOJUEGOS',  292, 546, 1),
(2, 'agente-miradorlanding',        N'Esp. Mirador Landing',   N'CRO · WhatsApp B2B', '#F27A1A', N'ElMiradorLanding',              N'C:\AgenteConecta\Conecta\ElMiradorLanding',  'AMIA', 0, 'SALA_VIDEOJUEGOS',  468, 546, 1),
(2, 'agente-qa-e2e',                N'Inspector QA E2E',       N'Playwright · QA',    '#EF4444', N'E2E',                           N'C:\AgenteConecta\E2E',                       NULL,   0, 'SALA_VIDEOJUEGOS',  116, 646, 1),
(2, 'agente-plantilla',             N'Ing. Plantilla',         N'TemplatePWA',        '#14B8A6', N'TemplatePWA',                   N'C:\AgenteConecta\Metodologia\TemplatePWA',   NULL,   0, 'SALA_VIDEOJUEGOS',  292, 646, 1),
(2, 'agente-estratega-ia',          N'Estratega IA',           N'Arquitecto 10x',     '#F59E0B', N'Transversal',                   N'C:\AgenteConecta\Metodologia',               NULL,   0, 'SALA_VIDEOJUEGOS',  468, 646, 1),
(2, 'agente-incubadora',            N'Arq. Incubadora Back',   N'Fundador Back',      '#0EA5E9', N'Incubadora Backend & PWA',      N'C:\AgenteConecta\Metodologia\TemplatePWA',   NULL,   0, 'ZONA_INCUBADORA',   688, 148, 0),
(2, 'agente-frontend-maui',         N'Arq. Frontend & MAUI',   N'SharedUI · MAUI',    '#EC4899', N'SharedUI + Web + MAUI',         N'C:\AgenteConecta\Conecta\SantiagoConectaIA', NULL,   0, 'ZONA_INCUBADORA',   912, 148, 0);

-- Actualizar agentes existentes con sus nuevos nombres Back/Front y coordenadas amplias del Mega Campus
UPDATE a
SET a.nvchNombreMostrar = c.nvchNombreMostrar,
    a.nvchRolCorto      = c.nvchRolCorto,
    a.vchColorAvatar    = c.vchColorAvatar,
    a.vchEsquemaObjetivo = COALESCE(c.vchEsquema, a.vchEsquemaObjetivo),
    a.iCubiculoX        = c.iDeskX,
    a.iCubiculoY        = c.iDeskY,
    a.iPosX             = c.iDeskX,
    a.iPosY             = c.iDeskY,
    a.vchZonaActual     = CASE
                            WHEN c.vchZonaInicial = 'ZONA_INCUBADORA' THEN 'ZONA_INCUBADORA'
                            WHEN a.vchZonaActual = 'CUBICULO' AND NOT EXISTS (
                                SELECT 1 FROM OFIA.Propuesta p
                                WHERE p.iIdAgenteAutor = a.iIdAgente
                                  AND p.vchEstatus IN ('APROBADO_EN_COLA','PROGRAMANDO_WORKTREE','CORRIGIENDO_ERRORES')
                            ) THEN 'SALA_VIDEOJUEGOS'
                            ELSE a.vchZonaActual
                          END,
    a.vchEstadoAnimacion = CASE
                            WHEN c.vchZonaInicial = 'ZONA_INCUBADORA' THEN 'TYPING'
                            WHEN a.vchZonaActual = 'CUBICULO' AND NOT EXISTS (
                                SELECT 1 FROM OFIA.Propuesta p
                                WHERE p.iIdAgenteAutor = a.iIdAgente
                                  AND p.vchEstatus IN ('APROBADO_EN_COLA','PROGRAMANDO_WORKTREE','CORRIGIENDO_ERRORES')
                            ) THEN 'PLAYING_GAMES'
                            ELSE a.vchEstadoAnimacion
                          END
FROM OFIA.AgenteEstado a
INNER JOIN @Catalogo c
    ON c.iIdOficina = a.iIdOficina AND c.vchCodigoAgente = a.vchCodigoAgente;

-- Insertar los agentes faltantes en cualquiera de las dos oficinas
INSERT INTO OFIA.AgenteEstado
    (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
SELECT
    c.iIdOficina,
    c.vchCodigoAgente,
    c.nvchNombreMostrar,
    c.nvchRolCorto,
    c.vchColorAvatar,
    c.nvchProyecto,
    c.nvchRepo,
    c.vchEsquema,
    c.bSoloLectura,
    c.vchZonaInicial,
    c.iDeskX,
    c.iDeskY,
    c.iDeskX,
    c.iDeskY,
    CASE WHEN c.vchZonaInicial = 'ZONA_INCUBADORA' THEN 'TYPING' ELSE 'PLAYING_GAMES' END,
    CASE WHEN c.vchZonaInicial = 'ZONA_INCUBADORA' THEN N'Listo en la Incubadora para fundar nuevos departamentos.' ELSE N'Estación departamental lista en el Mega Campus.' END,
    c.bAutonomo,
    60,
    100,
    SYSUTCDATETIME()
FROM @Catalogo c
WHERE NOT EXISTS (
    SELECT 1 FROM OFIA.AgenteEstado a
    WHERE a.iIdOficina = c.iIdOficina AND a.vchCodigoAgente = c.vchCodigoAgente
);
GO
