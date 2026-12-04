-- =========================================================================================
-- PROYECTO: Conecta Software Oficina (OficinaIA - Esquema OFIA)
-- ARCHIVO: 20261203_2255_agentes_departamentales_front_y_miradorlanding.sql
-- PROPÓSITO:
--   Registrar de forma 100% idempotente en OFIA.AgenteEstado:
--   1) 'agente-miradorlanding' -> Titular de D:\Proyectos\landing-mirador-prod (Depto Aguas Mirador).
--   2) 'agente-santiagoia-front' -> Dupla Frontend SharedUI + MAUI de Santiago Conecta.
--   3) 'agente-conectanegocios-front' -> Dupla Frontend SharedUI + Multi-Cliente + MAUI de Conecta Negocios.
--   4) 'agente-geoconecta-front' -> Dupla Frontend Visor Público de GeoConecta.
-- NOTA: 100% Read-Only para agentes. Ejecutar manualmente por Alan tras revisar.
--       El agente 'agente-aguasmirador' (Backend AMIA) se registrará automáticamente
--       cuando fundes el departamento AguasMirador desde la Incubadora de OficinaIA.
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'OFIA.AgenteEstado', N'U') IS NOT NULL
BEGIN
    -- 1. Agente Landing Aguas Mirador (Oficina 1 - Alan y Oficina 2 - Magdaleno)
    IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 1 AND vchCodigoAgente = 'agente-miradorlanding')
        INSERT INTO OFIA.AgenteEstado
            (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
        VALUES
            (1, 'agente-miradorlanding', N'Esp. Mirador Landing', N'CRO · WhatsApp B2B', '#F27A1A', N'landing-mirador-prod', N'D:\Proyectos\landing-mirador-prod', 'AMIA', 0, 'CUBICULO', 710, 260, 710, 260, 'TYPING', N'Optimizando conversión B2B y sabores de Aguas Frescas El Mirador.', 1, 60, 100, SYSUTCDATETIME());

    IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 2 AND vchCodigoAgente = 'agente-miradorlanding')
        INSERT INTO OFIA.AgenteEstado
            (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
        VALUES
            (2, 'agente-miradorlanding', N'Esp. Mirador Landing', N'CRO · WhatsApp B2B', '#F27A1A', N'ElMiradorLanding', N'C:\AgenteConecta\Conecta\ElMiradorLanding', 'AMIA', 0, 'CUBICULO', 210, 260, 210, 260, 'TYPING', N'Optimizando conversión B2B y sabores de Aguas Frescas El Mirador.', 1, 60, 100, SYSUTCDATETIME());

    -- 2. Duplas Frontend por Departamento en Oficina 1 (Alan)
    IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 1 AND vchCodigoAgente = 'agente-santiagoia-front')
        INSERT INTO OFIA.AgenteEstado
            (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
        VALUES
            (1, 'agente-santiagoia-front', N'Esp. Santiago Front', N'SharedUI · MAUI', '#EC4899', N'SANTIAGOIA', N'D:\Proyectos\SANTIAGOIA', 'SCIA', 0, 'CUBICULO', 760, 320, 760, 320, 'TYPING', N'Coordinado con agente-santiagoia para UI ciudadana Web + MAUI.', 1, 60, 100, SYSUTCDATETIME());

    IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 1 AND vchCodigoAgente = 'agente-conectanegocios-front')
        INSERT INTO OFIA.AgenteEstado
            (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
        VALUES
            (1, 'agente-conectanegocios-front', N'Esp. Negocios Front', N'SharedUI · Multi-App', '#8B5CF6', N'ConectaNegocios', N'D:\Proyectos\ConectaNegocios', 'CNIA', 0, 'CUBICULO', 810, 320, 810, 320, 'TYPING', N'Coordinado con agente-conectanegocios para Client, Propietarios y MAUI.', 1, 60, 100, SYSUTCDATETIME());

    IF NOT EXISTS (SELECT 1 FROM OFIA.AgenteEstado WHERE iIdOficina = 1 AND vchCodigoAgente = 'agente-geoconecta-front')
        INSERT INTO OFIA.AgenteEstado
            (iIdOficina, vchCodigoAgente, nvchNombreMostrar, nvchRolCorto, vchColorAvatar, nvchProyectoObjetivo, nvchRutaRepositorio, vchEsquemaObjetivo, bSoloLectura, vchZonaActual, iCubiculoX, iCubiculoY, iPosX, iPosY, vchEstadoAnimacion, nvchPensamientoActual, bAutonomoActivo, iMinutosIntervaloPatrulla, iMotivacion, dtUltimoLatido)
        VALUES
            (1, 'agente-geoconecta-front', N'Esp. GeoConecta Front', N'Visor GPS · UI', '#10B981', N'GeoConecta', N'D:\Proyectos\GeoConecta', 'GCIA', 0, 'CUBICULO', 860, 320, 860, 320, 'TYPING', N'Coordinado con agente-geoconecta en VisorPublico y mapas en vivo.', 1, 60, 100, SYSUTCDATETIME());
END
GO
