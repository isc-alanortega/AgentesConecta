-- =========================================================================================
-- PROYECTO: GeoConecta (Esquema GCIA)
-- ARCHIVO: 20261201_1440_seed_superadmin_geoconecta.sql
-- FOLIO RELACIONADO: OFIA-20261201-0020 (Reestructura Multi-Cliente)
-- PROPÓSITO:
--   Sembrar de forma idempotente el usuario #1 SuperAdmin global (iIdCliente = NULL)
--   con hash criptográfico PBKDF2-HMAC-SHA256 (100,000 iteraciones, formato PBKDF2$v1$)
--   compatible con Pbkdf2PasswordHasherService.cs para poder iniciar sesión en el portal,
--   dar de alta Cliente 1 y Cliente 2 con el Wizard de Alta de Clientes y crear sus usuarios.
--
-- CREDENCIALES DE ACCESO INICIAL (SUPERADMIN):
--   Correo:      alan@alan.com
--   Contraseña:  123456
--   Rol:         SuperAdmin (acceso global + Modo Soporte + Alta de Clientes)
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @vchEmailSuperAdmin VARCHAR(150) = 'alan@alan.com';
    -- Hash PBKDF2$v1$ (salt 16 bytes + 100,000 iteraciones HMAC-SHA256) para la contraseña: 123456
    DECLARE @vchHashPbkdf2 VARCHAR(255) = 'PBKDF2$v1$R2VvQ29uZWN0YVNlZWQyNg==$ilURJUDV6blhiqYOUDInR1Di1HmuyRAwBDz6bv3WCjM=';

    IF NOT EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WHERE vchEmail = @vchEmailSuperAdmin)
    BEGIN
        INSERT INTO [GCIA].[Usuarios]
        (
            [iIdCliente],
            [vchNombre],
            [vchApellido],
            [vchEmail],
            [vchTelefono],
            [vchPuesto],
            [vchPasswordHash],
            [vchRol],
            [bRequiereCambioPassword],
            [bActivo],
            [dtFechaAltaUTC]
        )
        VALUES
        (
            NULL,                       -- SuperAdmin global no pertenece a un cliente específico
            'Alan',
            'Ortega',
            @vchEmailSuperAdmin,
            NULL,
            'Dirección General / SuperAdmin',
            @vchHashPbkdf2,
            'SuperAdmin',
            0,                          -- 0 = entra directo sin forzar cambio; cámbialo a 1 si deseas rotarla al primer login
            1,
            SYSUTCDATETIME()
        );
    END
    ELSE
    BEGIN
        UPDATE [GCIA].[Usuarios]
        SET [iIdCliente]              = NULL,
            [vchRol]                  = 'SuperAdmin',
            [vchPasswordHash]         = @vchHashPbkdf2,
            [bRequiereCambioPassword] = 0,
            [bActivo]                 = 1,
            [dtFechaModificaUTC]      = SYSUTCDATETIME()
        WHERE vchEmail = @vchEmailSuperAdmin;
    END

    COMMIT TRANSACTION;

    -- Verificación inmediata del usuario SuperAdmin listo para iniciar sesión
    SELECT
        iIdUsuario,
        iIdCliente,
        vchNombre,
        vchApellido,
        vchEmail,
        vchRol,
        bActivo,
        bRequiereCambioPassword,
        LEFT(vchPasswordHash, 24) + '...' AS FormatoHashVerificado,
        dtFechaAltaUTC
    FROM [GCIA].[Usuarios] WITH(NOLOCK)
    WHERE vchEmail = @vchEmailSuperAdmin;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
