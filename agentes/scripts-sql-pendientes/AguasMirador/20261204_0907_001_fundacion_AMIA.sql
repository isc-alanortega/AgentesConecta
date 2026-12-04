-- =========================================================================================
-- PROYECTO FUNDADO EN INCUBADORA: AguasMirador (Esquema [AMIA])
-- ARCHIVO: 20261204_0907_001_fundacion_AMIA.sql (Depurado sin tablas dummy)
-- PROPÓSITO:
--   Crear únicamente [AMIA].[Usuarios] para autenticación administrativa sobre el esquema
--   profesional [AMIA] (cuyas 13 tablas de negocio, Handy Sync, IA y Módulos ya existen).
-- =========================================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF OBJECT_ID(N'[AMIA].[Usuarios]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[Usuarios]
    (
        iIdUsuario      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_Usuarios PRIMARY KEY,
        iIdCliente      INT               NULL CONSTRAINT FK_AMIA_Usu_Cliente REFERENCES [AMIA].[Clientes](iIdCliente),
        vchNombre       VARCHAR(100)      NOT NULL,
        vchEmail        VARCHAR(150)      NOT NULL CONSTRAINT UQ_AMIA_Usu_Email UNIQUE,
        vchPasswordHash VARCHAR(255)      NOT NULL,
        vchRol          VARCHAR(40)       NOT NULL CONSTRAINT DF_AMIA_Usu_Rol DEFAULT ('SuperAdmin'),
        bActivo         BIT               NOT NULL CONSTRAINT DF_AMIA_Usu_Activo DEFAULT (1),
        dtFechaAltaUTC  DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_Usu_Alta DEFAULT (SYSUTCDATETIME())
    );
END
GO
