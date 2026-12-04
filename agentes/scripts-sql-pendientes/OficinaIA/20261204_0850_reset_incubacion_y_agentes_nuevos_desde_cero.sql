-- =========================================================================================
-- PROYECTO: Conecta Software Oficina (OficinaIA - Esquema OFIA)
-- ARCHIVO: 20261204_0850_reset_incubacion_y_agentes_nuevos_desde_cero.sql
-- PROPÓSITO:
--   Limpiar en orden estricto de llaves foráneas los registros de sesiones de incubación,
--   departamentos creados y agentes nuevos para volver a lanzar todo limpio desde cero.
-- NOTA: 100% Read-Only (listo para revisión y ejecución manual por Alan en SQL Server).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRANSACTION;

-- =========================================================================================
-- BLOQUE 1: LIMPIAR TODAS LAS SESIONES DE INCUBACIÓN Y DEPARTAMENTO AGUASMIRADOR PREVIO
-- =========================================================================================
IF OBJECT_ID(N'OFIA.SesionIncubacion', N'U') IS NOT NULL
BEGIN
    DELETE FROM OFIA.SesionIncubacion;
END

IF OBJECT_ID(N'OFIA.DepartamentoProyecto', N'U') IS NOT NULL
BEGIN
    DELETE FROM OFIA.DepartamentoProyecto
    WHERE vchSlug IN ('aguasmirador', 'conectanuevo');
END

-- =========================================================================================
-- BLOQUE 2: BORRAR REGISTROS Y ÓRDENES PREVIAS DE LOS AGENTES NUEVOS PARA EMPEZAR DESDE 0
--   (Conserva intactos tus agentes originales: geoconecta, conectanegocios, conectalanding,
--    santiagoia, qa-e2e, estratega-ia, oficinaia, y a la dupla de la Incubadora).
-- =========================================================================================
DECLARE @AgentesLimpiar TABLE (iIdAgente INT PRIMARY KEY);

INSERT INTO @AgentesLimpiar (iIdAgente)
SELECT iIdAgente
FROM OFIA.AgenteEstado
WHERE vchCodigoAgente IN (
    'agente-aguasmirador',
    'agente-aguasmirador-front',
    'agente-miradorlanding',
    'agente-santiagoia-front',
    'agente-conectanegocios-front',
    'agente-geoconecta-front'
);

-- 2.1 Limpiar dependencias de Propuestas emitidas a esos agentes (si hubiera alguna)
DELETE tc
FROM OFIA.TokenCorreo tc
INNER JOIN OFIA.Propuesta p ON p.iIdPropuesta = tc.iIdPropuesta
WHERE p.iIdAgenteAutor IN (SELECT iIdAgente FROM @AgentesLimpiar);

IF OBJECT_ID(N'OFIA.PropuestaPlanVersion', N'U') IS NOT NULL
BEGIN
    DELETE pv
    FROM OFIA.PropuestaPlanVersion pv
    INNER JOIN OFIA.Propuesta p ON p.iIdPropuesta = pv.iIdPropuesta
    WHERE p.iIdAgenteAutor IN (SELECT iIdAgente FROM @AgentesLimpiar);
END

DELETE m
FROM OFIA.Mensaje m
WHERE m.iIdAgenteOrigen IN (SELECT iIdAgente FROM @AgentesLimpiar)
   OR m.iIdAgenteDestino IN (SELECT iIdAgente FROM @AgentesLimpiar)
   OR m.iIdPropuesta IN (SELECT iIdPropuesta FROM OFIA.Propuesta WHERE iIdAgenteAutor IN (SELECT iIdAgente FROM @AgentesLimpiar));

DELETE be
FROM OFIA.BitacoraEvento be
WHERE be.iIdAgente IN (SELECT iIdAgente FROM @AgentesLimpiar)
   OR be.iIdPropuesta IN (SELECT iIdPropuesta FROM OFIA.Propuesta WHERE iIdAgenteAutor IN (SELECT iIdAgente FROM @AgentesLimpiar));

DELETE p
FROM OFIA.Propuesta p
WHERE p.iIdAgenteAutor IN (SELECT iIdAgente FROM @AgentesLimpiar);

-- 2.2 Borrar finalmente los registros de esos agentes en OFIA.AgenteEstado
DELETE a
FROM OFIA.AgenteEstado a
INNER JOIN @AgentesLimpiar x ON x.iIdAgente = a.iIdAgente;

COMMIT TRANSACTION;
GO

-- =========================================================================================
-- NOTA: Si después de limpiar quieres volver a dar de alta a 'agente-miradorlanding' y tus
--       agentes '-front' en el Mega Campus, solo vuelve a correr:
--       D:\Proyectos\agentes\scripts-sql-pendientes\OficinaIA\20261204_0050_remodelacion_megacampus_agentes_back_front.sql
--       Y a 'agente-aguasmirador' lo dará de alta automáticamente la Incubadora al pulsar
--       "Fundar Proyecto y Construir Departamento".
-- =========================================================================================
