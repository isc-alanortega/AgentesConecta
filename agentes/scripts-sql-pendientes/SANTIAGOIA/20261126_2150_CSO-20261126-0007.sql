/*
===============================================================================
  Folio:       CSO-20261126-0007
  Proyecto:    SANTIAGOIA (SantiagoConectaIA)
  Esquema:     [SCIA]
  Categoría:   SQL_TUNING / ALTA
  Objetivo:    Crear índices no agrupados faltantes en columnas Foreign Key
               para acelerar JOINs y evitar escaneos/bloqueos en actualizaciones
               o eliminaciones sobre tablas padre.
  Índices:     1. [SCIA].[Catalogos].[IX_Catalogos_Id_Grupo] ([Id_Grupo])
               2. [SCIA].[CategoriaCatalogo].[IX_CategoriaCatalogo_iIdEmpresa] ([iIdEmpresa])
               3. [SCIA].[ConfiguracionVisual].[IX_ConfiguracionVisual_iIdEmpresa] ([iIdEmpresa])
  Autor:       agente-santiagoia
  Fecha:       2026-11-26 21:50
  Nota:        Script 100% idempotente (verifica existencia de tabla, columna,
               nombre de índice e índice equivalente por columna líder).
               NO ejecutado automáticamente (BD solo lectura para agentes).
===============================================================================
*/

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

/* ----------------------------------------------------------------------------
   1. [SCIA].[Catalogos] ([Id_Grupo])
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'[SCIA].[Catalogos]', N'U') IS NOT NULL
   AND COL_LENGTH(N'[SCIA].[Catalogos]', N'Id_Grupo') IS NOT NULL
   AND NOT EXISTS (
       SELECT 1
       FROM sys.indexes AS i
       WHERE i.object_id = OBJECT_ID(N'[SCIA].[Catalogos]')
         AND i.name = N'IX_Catalogos_Id_Grupo'
   )
   AND NOT EXISTS (
       SELECT 1
       FROM sys.indexes AS i
       INNER JOIN sys.index_columns AS ic
           ON i.object_id = ic.object_id AND i.index_id = ic.index_id
       INNER JOIN sys.columns AS c
           ON ic.object_id = c.object_id AND ic.column_id = c.column_id
       WHERE i.object_id = OBJECT_ID(N'[SCIA].[Catalogos]')
         AND ic.key_ordinal = 1
         AND ic.is_included_column = 0
         AND c.name = N'Id_Grupo'
   )
BEGIN
    CREATE NONCLUSTERED INDEX [IX_Catalogos_Id_Grupo]
        ON [SCIA].[Catalogos] ([Id_Grupo] ASC);

    PRINT N'Índice [IX_Catalogos_Id_Grupo] creado en [SCIA].[Catalogos].';
END
ELSE
BEGIN
    PRINT N'Índice [IX_Catalogos_Id_Grupo] omitido (ya existe índice equivalente o tabla/columna no encontrada).';
END
GO

/* ----------------------------------------------------------------------------
   2. [SCIA].[CategoriaCatalogo] ([iIdEmpresa])
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'[SCIA].[CategoriaCatalogo]', N'U') IS NOT NULL
   AND COL_LENGTH(N'[SCIA].[CategoriaCatalogo]', N'iIdEmpresa') IS NOT NULL
   AND NOT EXISTS (
       SELECT 1
       FROM sys.indexes AS i
       WHERE i.object_id = OBJECT_ID(N'[SCIA].[CategoriaCatalogo]')
         AND i.name = N'IX_CategoriaCatalogo_iIdEmpresa'
   )
   AND NOT EXISTS (
       SELECT 1
       FROM sys.indexes AS i
       INNER JOIN sys.index_columns AS ic
           ON i.object_id = ic.object_id AND i.index_id = ic.index_id
       INNER JOIN sys.columns AS c
           ON ic.object_id = c.object_id AND ic.column_id = c.column_id
       WHERE i.object_id = OBJECT_ID(N'[SCIA].[CategoriaCatalogo]')
         AND ic.key_ordinal = 1
         AND ic.is_included_column = 0
         AND c.name = N'iIdEmpresa'
   )
BEGIN
    CREATE NONCLUSTERED INDEX [IX_CategoriaCatalogo_iIdEmpresa]
        ON [SCIA].[CategoriaCatalogo] ([iIdEmpresa] ASC);

    PRINT N'Índice [IX_CategoriaCatalogo_iIdEmpresa] creado en [SCIA].[CategoriaCatalogo].';
END
ELSE
BEGIN
    PRINT N'Índice [IX_CategoriaCatalogo_iIdEmpresa] omitido (ya existe índice equivalente o tabla/columna no encontrada).';
END
GO

/* ----------------------------------------------------------------------------
   3. [SCIA].[ConfiguracionVisual] ([iIdEmpresa])
   ---------------------------------------------------------------------------- */
IF OBJECT_ID(N'[SCIA].[ConfiguracionVisual]', N'U') IS NOT NULL
   AND COL_LENGTH(N'[SCIA].[ConfiguracionVisual]', N'iIdEmpresa') IS NOT NULL
   AND NOT EXISTS (
       SELECT 1
       FROM sys.indexes AS i
       WHERE i.object_id = OBJECT_ID(N'[SCIA].[ConfiguracionVisual]')
         AND i.name = N'IX_ConfiguracionVisual_iIdEmpresa'
   )
   AND NOT EXISTS (
       SELECT 1
       FROM sys.indexes AS i
       INNER JOIN sys.index_columns AS ic
           ON i.object_id = ic.object_id AND i.index_id = ic.index_id
       INNER JOIN sys.columns AS c
           ON ic.object_id = c.object_id AND ic.column_id = c.column_id
       WHERE i.object_id = OBJECT_ID(N'[SCIA].[ConfiguracionVisual]')
         AND ic.key_ordinal = 1
         AND ic.is_included_column = 0
         AND c.name = N'iIdEmpresa'
   )
BEGIN
    CREATE NONCLUSTERED INDEX [IX_ConfiguracionVisual_iIdEmpresa]
        ON [SCIA].[ConfiguracionVisual] ([iIdEmpresa] ASC);

    PRINT N'Índice [IX_ConfiguracionVisual_iIdEmpresa] creado en [SCIA].[ConfiguracionVisual].';
END
ELSE
BEGIN
    PRINT N'Índice [IX_ConfiguracionVisual_iIdEmpresa] omitido (ya existe índice equivalente o tabla/columna no encontrada).';
END
GO

/* ----------------------------------------------------------------------------
   Verificación post-ejecución (solo lectura):
   SELECT s.name AS Esquema, t.name AS Tabla, i.name AS Indice, i.type_desc
   FROM sys.indexes AS i
   INNER JOIN sys.tables AS t ON i.object_id = t.object_id
   INNER JOIN sys.schemas AS s ON t.schema_id = s.schema_id
   WHERE s.name = N'SCIA'
     AND i.name IN (
         N'IX_Catalogos_Id_Grupo',
         N'IX_CategoriaCatalogo_iIdEmpresa',
         N'IX_ConfiguracionVisual_iIdEmpresa'
     )
   ORDER BY t.name, i.name;
   ---------------------------------------------------------------------------- */
