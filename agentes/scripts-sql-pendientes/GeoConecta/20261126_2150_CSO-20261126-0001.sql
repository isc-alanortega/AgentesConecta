-- ============================================================================
-- Folio:       CSO-20261126-0001
-- Proyecto:    GeoConecta
-- Esquema:     [GCIA]
-- Archivo:     20261126_2150_CSO-20261126-0001.sql
-- Autor:       agente-geoconecta (validado con agente-estratega-ia)
-- Fecha:       2026-11-26
-- Propósito:   Crear índices no agrupados (NONCLUSTERED INDEX) faltantes en
--              columnas Foreign Key de las tablas de bitácoras en [GCIA] para
--              acelerar JOINs, filtros por unidad/tipo y reducir bloqueos en
--              operaciones UPDATE/DELETE sobre tablas referenciadas.
--
-- Tablas / Columnas cubiertas:
--   1. [GCIA].[BitacoraCombustible]   ([iId_Unidad_Vehicular])
--   2. [GCIA].[BitacoraMantenimiento] ([iId_Unidad_Vehicular])
--   3. [GCIA].[BitacoraMantenimiento] ([iIdTipoMantenimiento])
--
-- Nota operativa:
--   - Script 100% idempotente (verifica existencia de tabla, columna, nombre
--     de índice e índice existente con la misma columna clave inicial).
--   - Compatible con SQL Server (Express/Standard/Enterprise) y Azure SQL DB.
--   - Pendiente de revisión y ejecución manual por el Patrón / DBA.
-- ============================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

-- ----------------------------------------------------------------------------
-- 1. Índice FK: [GCIA].[BitacoraCombustible] ([iId_Unidad_Vehicular])
-- ----------------------------------------------------------------------------
IF OBJECT_ID(N'[GCIA].[BitacoraCombustible]', N'U') IS NOT NULL
   AND COL_LENGTH(N'[GCIA].[BitacoraCombustible]', N'iId_Unidad_Vehicular') IS NOT NULL
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'[GCIA].[BitacoraCombustible]')
          AND name = N'IX_GCIA_BitacoraCombustible_iId_Unidad_Vehicular'
    )
    AND NOT EXISTS (
        SELECT 1
        FROM sys.indexes i
        INNER JOIN sys.index_columns ic
            ON i.object_id = ic.object_id
           AND i.index_id = ic.index_id
        INNER JOIN sys.columns c
            ON ic.object_id = c.object_id
           AND ic.column_id = c.column_id
        WHERE i.object_id = OBJECT_ID(N'[GCIA].[BitacoraCombustible]')
          AND i.is_hypothetical = 0
          AND ic.key_ordinal = 1
          AND ic.is_included_column = 0
          AND c.name = N'iId_Unidad_Vehicular'
    )
    BEGIN
        CREATE NONCLUSTERED INDEX [IX_GCIA_BitacoraCombustible_iId_Unidad_Vehicular]
            ON [GCIA].[BitacoraCombustible] ([iId_Unidad_Vehicular] ASC);

        PRINT N'[OK] Índice [IX_GCIA_BitacoraCombustible_iId_Unidad_Vehicular] creado.';
    END
    ELSE
    BEGIN
        PRINT N'[SKIP] Ya existe un índice sobre [GCIA].[BitacoraCombustible]([iId_Unidad_Vehicular]).';
    END
END
ELSE
BEGIN
    PRINT N'[WARN] Tabla [GCIA].[BitacoraCombustible] o columna [iId_Unidad_Vehicular] no encontrada.';
END
GO

-- ----------------------------------------------------------------------------
-- 2. Índice FK: [GCIA].[BitacoraMantenimiento] ([iId_Unidad_Vehicular])
-- ----------------------------------------------------------------------------
IF OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]', N'U') IS NOT NULL
   AND COL_LENGTH(N'[GCIA].[BitacoraMantenimiento]', N'iId_Unidad_Vehicular') IS NOT NULL
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]')
          AND name = N'IX_GCIA_BitacoraMantenimiento_iId_Unidad_Vehicular'
    )
    AND NOT EXISTS (
        SELECT 1
        FROM sys.indexes i
        INNER JOIN sys.index_columns ic
            ON i.object_id = ic.object_id
           AND i.index_id = ic.index_id
        INNER JOIN sys.columns c
            ON ic.object_id = c.object_id
           AND ic.column_id = c.column_id
        WHERE i.object_id = OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]')
          AND i.is_hypothetical = 0
          AND ic.key_ordinal = 1
          AND ic.is_included_column = 0
          AND c.name = N'iId_Unidad_Vehicular'
    )
    BEGIN
        CREATE NONCLUSTERED INDEX [IX_GCIA_BitacoraMantenimiento_iId_Unidad_Vehicular]
            ON [GCIA].[BitacoraMantenimiento] ([iId_Unidad_Vehicular] ASC);

        PRINT N'[OK] Índice [IX_GCIA_BitacoraMantenimiento_iId_Unidad_Vehicular] creado.';
    END
    ELSE
    BEGIN
        PRINT N'[SKIP] Ya existe un índice sobre [GCIA].[BitacoraMantenimiento]([iId_Unidad_Vehicular]).';
    END
END
ELSE
BEGIN
    PRINT N'[WARN] Tabla [GCIA].[BitacoraMantenimiento] o columna [iId_Unidad_Vehicular] no encontrada.';
END
GO

-- ----------------------------------------------------------------------------
-- 3. Índice FK: [GCIA].[BitacoraMantenimiento] ([iIdTipoMantenimiento])
-- ----------------------------------------------------------------------------
IF OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]', N'U') IS NOT NULL
   AND COL_LENGTH(N'[GCIA].[BitacoraMantenimiento]', N'iIdTipoMantenimiento') IS NOT NULL
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM sys.indexes
        WHERE object_id = OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]')
          AND name = N'IX_GCIA_BitacoraMantenimiento_iIdTipoMantenimiento'
    )
    AND NOT EXISTS (
        SELECT 1
        FROM sys.indexes i
        INNER JOIN sys.index_columns ic
            ON i.object_id = ic.object_id
           AND i.index_id = ic.index_id
        INNER JOIN sys.columns c
            ON ic.object_id = c.object_id
           AND ic.column_id = c.column_id
        WHERE i.object_id = OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]')
          AND i.is_hypothetical = 0
          AND ic.key_ordinal = 1
          AND ic.is_included_column = 0
          AND c.name = N'iIdTipoMantenimiento'
    )
    BEGIN
        CREATE NONCLUSTERED INDEX [IX_GCIA_BitacoraMantenimiento_iIdTipoMantenimiento]
            ON [GCIA].[BitacoraMantenimiento] ([iIdTipoMantenimiento] ASC);

        PRINT N'[OK] Índice [IX_GCIA_BitacoraMantenimiento_iIdTipoMantenimiento] creado.';
    END
    ELSE
    BEGIN
        PRINT N'[SKIP] Ya existe un índice sobre [GCIA].[BitacoraMantenimiento]([iIdTipoMantenimiento]).';
    END
END
ELSE
BEGIN
    PRINT N'[WARN] Tabla [GCIA].[BitacoraMantenimiento] o columna [iIdTipoMantenimiento] no encontrada.';
END
GO

-- ----------------------------------------------------------------------------
-- 4. Verificación (solo lectura) de índices activos en tablas objetivo
-- ----------------------------------------------------------------------------
SELECT
    s.name  AS Esquema,
    t.name  AS Tabla,
    i.name  AS Indice,
    i.type_desc AS TipoIndice,
    c.name  AS ColumnaClave,
    ic.key_ordinal AS OrdenClave
FROM sys.indexes i
INNER JOIN sys.tables t
    ON i.object_id = t.object_id
INNER JOIN sys.schemas s
    ON t.schema_id = s.schema_id
INNER JOIN sys.index_columns ic
    ON i.object_id = ic.object_id
   AND i.index_id = ic.index_id
INNER JOIN sys.columns c
    ON ic.object_id = c.object_id
   AND ic.column_id = c.column_id
WHERE s.name = N'GCIA'
  AND t.name IN (N'BitacoraCombustible', N'BitacoraMantenimiento')
  AND ic.is_included_column = 0
ORDER BY t.name, i.name, ic.key_ordinal;
GO

/* ============================================================================
-- ROLLBACK MANUAL (solo en caso de requerir reversión)
-- ============================================================================
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'[GCIA].[BitacoraCombustible]') AND name = N'IX_GCIA_BitacoraCombustible_iId_Unidad_Vehicular')
    DROP INDEX [IX_GCIA_BitacoraCombustible_iId_Unidad_Vehicular] ON [GCIA].[BitacoraCombustible];
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]') AND name = N'IX_GCIA_BitacoraMantenimiento_iId_Unidad_Vehicular')
    DROP INDEX [IX_GCIA_BitacoraMantenimiento_iId_Unidad_Vehicular] ON [GCIA].[BitacoraMantenimiento];
GO
IF EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]') AND name = N'IX_GCIA_BitacoraMantenimiento_iIdTipoMantenimiento')
    DROP INDEX [IX_GCIA_BitacoraMantenimiento_iIdTipoMantenimiento] ON [GCIA].[BitacoraMantenimiento];
GO
============================================================================ */
