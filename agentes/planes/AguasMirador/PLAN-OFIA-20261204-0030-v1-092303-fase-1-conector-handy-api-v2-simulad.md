# PLAN MAESTRO — Fase 1: Conector Handy API v2 + Simulador Demo + Panel Admin (v1)

- **Folio:** `OFIA-20261204-0030`
- **Versión:** `v1`
- **Proyecto:** `AguasMirador` (`D:\Proyectos\AguasMirador`)
- **Esquema SQL:** `[AMIA]` (Base de datos `Engrama`, modo auditoría 100% Read-Only)
- **Responsables:** `agente-aguasmirador` (Backend SQL / API / Worker / PWA Admin) + `agente-estratega-ia` (Arquitectura & Elevación Pro)
- **Modalidad:** `PLAN_MAESTRO` (Listo para ejecución en Modo Turbo una vez aprobado)
- **Plan Padre:** [PLAN-MAESTRO-001-ecosistema-aguas-mirador-handy-ia-modulos.md](file:///D:/Proyectos/agentes/planes/AguasMirador/PLAN-MAESTRO-001-ecosistema-aguas-mirador-handy-ia-modulos.md)

---

## 1. Diagnóstico Arquitectónico Actual y Problemas Detectados

Tras auditar en modo solo lectura las **16 tablas**, **21 Foreign Keys** y **2 Stored Procedures** existentes en el esquema `[AMIA]`, así como la solución real en [AguasMirador.API.csproj](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.API/AguasMirador.API.csproj), [AguasMirador.PWA.csproj](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/AguasMirador.PWA.csproj), [AguasMirador.Share.csproj](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.Share/AguasMirador.Share.csproj) y [DapperMangerHelper.cs](file:///D:/Proyectos/AguasMirador/EngramaCoreStandar/EngramaCoreStandar/Dapper/DapperMangerHelper.cs), se detectaron **9 hallazgos críticos** que deben resolverse desde la Fase 1 para evitar bloqueos y defectos de seguridad o ejecución:

| # | Hallazgo Técnico Real | Evidencia en Código / BD | Impacto si no se corrige | Solución en Fase 1 |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **Desalineación de URL entre PWA y API** | [AguasMirador.API/Properties/launchSettings.json](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.API/Properties/launchSettings.json) expone `http://localhost:5320` (solo HTTP), mientras [AguasMirador.PWA/Program.cs](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/Program.cs#L17) tiene hardcodeado `https://localhost:7196/`. | Toda llamada de la PWA falla con error de red/CORS al arrancar localmente. | Mover `ApiBaseUrl` a `AguasMirador.PWA/wwwroot/appsettings.json` (`http://localhost:5320/`) y condicionar `app.UseHttpsRedirection()` en `API/Program.cs` fuera de `Development`. |
| **3** | **Fuga de secretos en logs de `DapperMangerHelper`** | [DapperMangerHelper.cs](file:///D:/Proyectos/AguasMirador/EngramaCoreStandar/EngramaCoreStandar/Dapper/DapperMangerHelper.cs#L599-L608) registra `LoggerHelper.Info(excecutableString)` con el valor literal de TODOS los parámetros SQL. | Si se envía un API Token de Handy o password en texto plano a un SP, queda expuesto en logs en texto claro. | Cifrar SIEMPRE el API Token en `.API/Domain` con `IDataProtectionProvider` antes de llamar al Repository, y verificar hashes de password únicamente en C# (el SP solo lee `vchPasswordHash` por email). |
| **4** | **Parámetro `shema` (con typo histórico) y tipos soportados en `IDapperManagerHelper`** | [IDapperManagerHelper.cs](file:///D:/Proyectos/AguasMirador/EngramaCoreStandar/EngramaCoreStandar/Dapper/IDapperManagerHelper.cs#L17-L31) define `string shema = "dbo"`. Además `DbTypeMap` NO mapea `DateOnly`/`TimeOnly`. | Si se omite `shema: "AMIA"` ejecuta sobre `[dbo]`. Si se usa `DateOnly` en un `SpRequest`, Dapper lanza excepción. | Pasar explícitamente `shema: "AMIA"` en todos los repositorios del proyecto y usar `DateTime` / `DateTime?` sanitizado con `Defaults.SqlMinDate()` (`>= 1900-01-01`). |
| **5** | **Timeout de 30s en `GetWithListAsync` / TVP** | [DapperMangerHelper.cs](file:///D:/Proyectos/AguasMirador/EngramaCoreStandar/EngramaCoreStandar/Dapper/DapperMangerHelper.cs#L300) crea `new SqlCommand(...)` sin establecer `CommandTimeout` (default 30s), a diferencia de `DapperManager` (250s). | Enviar un lote masivo de 12 meses (~12,000 filas detalle) vía TVP en una sola llamada puede provocar timeout o payload HTTP gigante. | Ejecutar la generación de 12 meses Demo con lógica **set-based en SQL (`[AMIA].[spSeedHistorialDemoMirador]`)** (< 2 segundos) y enviar TVPs de Handy en lotes por ruta/página (máx. 50 rutas/lote). |
| **6** | **Token Handy duplicado por entidad en `AMIA.SyncEstadoConector`** | `AMIA.SyncEstadoConector` guarda `nvchApiTokenCifrado` por cada fila `(iIdCliente, vchProveedor, vchEntidad)` (5 filas por tenant) y carece de configuración global del worker (intervalo, ventana de días, límite req/min, modo demo). | Rotar el token exige actualizar 5 filas y no existe un lugar único para encender/apagar el worker o modo demo por cliente. | Crear tabla complementaria idempotente `[AMIA].[SyncConfiguracionConector]` (1 fila por tenant/proveedor) manteniendo `[AMIA].[SyncEstadoConector]` intacta para marcas de agua y estado por entidad. |
| **7** | **`AMIA.Usuarios` sin restricción UNIQUE en email ni semilla SuperAdmin** | La auditoría del esquema `[AMIA]` confirma 16 tablas creadas pero 0 usuarios sembrados y ningún `UNIQUE INDEX` en `AMIA.Usuarios(vchEmail)`. | Posibilidad de emails duplicados e imposibilidad de autenticar el primer SuperAdmin al desplegar. | Agregar `UX_AMIA_Usuarios_Email`, columnas de auditoría opcionales (`dtUltimoAccesoUTC`, `bDebeCambiarPassword`) y semilla idempotente `SuperAdmin` con auto-migración a PBKDF2-HMAC-SHA256 en primer login. |
| **8** | **Sin columna de origen de ejecución ni conteo de omitidos por hash en `AMIA.SyncBitacoraLote`** | `AMIA.SyncBitacoraLote` solo registra `iRegistrosRecibidos`, `iRegistrosUpsert` e `iReintentosRateLimit429`. | Imposible auditar en el monitor cuántas rutas se omitieron por idempotencia SHA-256 ni distinguir ejecuciones `WORKER`, `MANUAL` o `DEMO`. | Añadir idempotentemente (`IF COL_LENGTH IS NULL`) `vchOrigenEjecucion`, `iRegistrosOmitidosHash` e `iDuracionMs`. |
| **9** | **Branding plantilla y `<Loading />` desconectado en `MainLayout.razor`** | [MainLayout.razor](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/Shared/MainLayout.razor) muestra título `"Engrama Template"`, color `#A50A3A` y **no monta** `<Loading />` aunque [Loading.razor](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/Shared/Common/Loading.razor) existe y los componentes llaman `Loading.Show()`. | El spinner global jamás se renderiza y la identidad visual no corresponde a Aguas Frescas El Mirador. | Montar `<Loading />` en `MainLayout.razor`, aplicar identidad Aguas El Mirador (`#F27A1A` / `#1B4332` / `#F59E0B`) y actualizar [index.html](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/wwwroot/index.html) + [app.css](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/wwwroot/css/app.css). |

---

## 2. Arquitectura Objetivo y Mejoras Pro (Estratega IA)

### 2.1 Visión Arquitectónica End-to-End

Respetando estrictamente la dirección de dependencias de **Clean Architecture Engrama** (`.NET 10.0` + `EngramaCoreStandar` + `MudBlazor 9.5.0`):

```mermaid
flowchart LR
    subgraph PWA["AguasMirador.PWA (Blazor WASM + MudBlazor 9)"]
        UI_Login["Login.razor (/login)"]
        UI_Handy["PageHandySync.razor (/handy-sync)"]
        MainMod["MainAuth / MainHandySync (IHttpService + ValidadionServicio)"]
        UI_Login --> MainMod
        UI_Handy --> MainMod
        MainMod --> AuthHandler
    end

    subgraph API["AguasMirador.API (.NET 10)"]
        Ctrl["AuthController + HandySyncController (POST Post*)"]
        Dom["AuthDomain + HandySyncDomain (MapperHelper + IResponseHelper + IDataProtector)"]
        Orch["IHandySyncOrchestrator (SemaphoreSlim por Tenant + RateLimiter 300/min)"]
        Worker["HandyV2SyncHostedService (BackgroundService 1 min tick)"]
        HttpHandy["HandyV2ApiClient (Typed HttpClient + Polly/Backoff 429)"]
        Repo["AuthRepository + HandySyncRepository (IDapperManagerHelper shema: AMIA)"]

        Ctrl --> Dom
        Dom --> Repo
        Dom --> Orch
        Worker --> Orch
        Orch --> HttpHandy
        Orch --> Repo
    end

    subgraph EXT["Externo & Datos"]
        HandyAPI["Handy API v2 (https://hub.handy.la/api/v2)"]
        SQL["SQL Server — Esquema [AMIA] (SPs + TVPs + Demo 12m)"]
    end

    AuthHandler -->|"HTTPS/HTTP POST JSON + JWT"| Ctrl
    Repo -->|"EXEC [AMIA].[sp*]"| SQL
```

### 2.2 Mejoras Pro Integradas (`agente-estratega-ia`)

| Dimensión | Mejora Pro Incluida en Fase 1 | Valor de Negocio / Riesgo Evitado |
| :--- | :--- | :--- |
| **Cero Riesgo al Pasar de Demo a Producción** | Aislamiento estricto por `vchOrigenDatos = 'DEMO'` en liquidaciones y marca de registros sintéticos (prefijo SKU `DEMO-` / `bModoDemoActivo = 1` en `SyncConfiguracionConector`), con botón dedicado **"Limpiar Datos Demo (Listo para Handy Real)"**. | Cuando el dueño de Aguas El Mirador entregue su API Token real de Handy, se purgan únicamente los datos sintéticos con 1 clic sin contaminar ventas ni mermas reales. |
| **Token Masking + Data Protection Persistente** | El token se cifra con `IDataProtectionProvider` (`AguasMirador.HandyToken.v1`) y se almacena junto con `vchTokenMask` (`••••••••a8f2`). El frontend **nunca** recibe el token descifrado; al guardar otros parámetros (ej. intervalo) con campo token vacío, se conserva el token cifrado previo. | Cumplimiento de seguridad SaaS y prevención de fugas por red, DevTools o logs de Dapper. |
| **Control de Concurrencia Single-Flight por Tenant** | `IHandySyncOrchestrator` mantiene un `ConcurrentDictionary<int, SemaphoreSlim>` por `iIdCliente`. Si el `HandyV2SyncHostedService` ya está sincronizando al cliente `1`, un clic en **"Sincronizar Ahora"** devuelve un aviso controlado en lugar de duplicar peticiones contra Handy. | Evita race conditions en marcas de agua, deadlocks en SQL Server y consumo doble del rate limit. |
| **Heurística Inteligente de Sabores & Cadena de Frío** | Al importar `/api/v2/product` desde Handy, un clasificador determinista detecta `vchFamiliaSabor` (`HORCHATA`, `JAMAICA`, `LIMON_CHIA`, `ROMPOPE`, `OTRO`), `iPresentacionMl` (`500` / `1000` por regex `500\s?ml|medio|1\s?l|litro`) y `bContieneBaseLactea` (`1` para Horchata/Rompope). | Deja los datos listos desde Fase 1 para que el Motor IA Anti-Mermas de Fase 2 calcule elasticidad térmica sin recatalogación manual. |
| **Simulador 12 Meses con Estacionalidad Real de Durango** | El SP `spSeedHistorialDemoMirador` genera 365 días × 5 rutas reales de Durango × 8 SKUs (~1,560 liquidaciones, ~12,480 detalles + clima histórico en `OpeClimaPronostico`), modelando calor extremo Abr–Ago (+35% cítricos, alertas de cadena de frío en lácteos), frentes fríos Nov–Feb (merma elevada en Limón c/chía, auge de Rompope en dic), quincenas y 2 rutas `ABIERTA` del día anterior. | Permite hacer demos comerciales de alto impacto inmediato y probar dashboards/IA sin esperar meses de historial. |
| **Auto-Migración de Contraseña Semilla** | La semilla SQL genera `SHA256_INIT:<HEX>` verificable y reproducible; en el primer login exitoso, `AuthDomain` la migra transparentemente a `PasswordHasher<object>` (PBKDF2-HMAC-SHA256, 100k iteraciones) y sugiere cambio de clave (`bDebeCambiarPassword = 1`). | Cero hashes base64 rotos al copiar el script SQL y criptografía estándar de ASP.NET Core en producción. |
| **Resumen Operativo Post-Sync / Post-Demo** | Tarjeta de verificación inmediata con conteo real de Catálogos (Productos, Choferes, Rutas, Clientes), Liquidaciones, Venta Bruta 12m, Merma Acumulada ($) y Alertas de Cadena de Frío / Quiebre de Stock. | Confirma visualmente en 2 segundos que tanto el Conector Handy como el Simulador Demo escribieron datos íntegros en `[AMIA]`. |

---

## 3. Reestructura y Diseño de Base de Datos

### 3.1 Resumen de Objetos SQL Nuevos / Ajustados en `[AMIA]`

> **Regla Read-Only:** Este script NO se ejecuta automáticamente; durante la ejecución se depositará en `D:\Proyectos\agentes\scripts-sql-pendientes\AguasMirador\<YYYYMMDD_HHMM>_fase1_auth_handysync_demo.sql` para revisión y ejecución manual por Alan en SQL Server.

1. **Ajustes Idempotentes a Tablas Existentes:**
   - `[AMIA].[Usuarios]`: `UX_AMIA_Usuarios_Email` (único por email), columnas `dtUltimoAccesoUTC DATETIME2(0) NULL`, `bDebeCambiarPassword BIT NOT NULL DEFAULT (0)`.
   - `[AMIA].[SyncBitacoraLote]`: columnas `vchOrigenEjecucion VARCHAR(20) NOT NULL DEFAULT ('WORKER')`, `iRegistrosOmitidosHash INT NOT NULL DEFAULT (0)`, `iDuracionMs INT NOT NULL DEFAULT (0)`, e índice `IX_AMIA_SyncBitacora_CliFecha`.
   - `[AMIA].[OpeLiquidacionRuta]`: índice `IX_AMIA_OpeLiqRuta_Origen` en `(iIdCliente, vchOrigenDatos)` para purga instantánea del modo Demo sin escaneo completo.
2. **Nueva Tabla Maestra de Configuración del Conector:**
   - `[AMIA].[SyncConfiguracionConector]`: 1 fila por `(iIdCliente, vchProveedor)` con `nvchApiTokenCifrado`, `vchTokenMask`, `vchBaseUrlHandy`, `bSyncAutomaticoActivo`, `iIntervaloMinutos`, `iVentanaDiasDeslizante`, `iMaxReqPorMinuto`, `bModoDemoActivo`, `bConexionValidada`, `dtUltimaPruebaConexionUTC`, `iUltimoRateLimitRestante`, `dtActualizacionUTC`.
3. **UDTTs (Table-Valued Parameters `DT*`) en `[AMIA]`:**
   - `[AMIA].[DTChoferHandy]`
   - `[AMIA].[DTProductoHandy]`
   - `[AMIA].[DTClienteRutaHandy]`
   - `[AMIA].[DTLiquidacionDetalleHandy]`
4. **Stored Procedures Engrama (`bResult` + `vchMessage`) en `[AMIA]`:**
   - **Auth:** `spGetUsuarioPorEmail`, `spActualizarLoginUsuario`, `spSaveUsuario`, `spGetClientesActivos`
   - **Configuración & Estado:** `spGetConfiguracionHandy`, `spGetEstadoSyncCliente`, `spSaveConfiguracionHandy`, `spActualizarResultadoPruebaHandy`, `spGetClientesSyncAutomatico`, `spActualizarEstadoEntidadSync`, `spRegistrarBitacoraSync`, `spGetBitacoraSync`, `spGetResumenOperativoSync`
   - **Upsert Masivo / Idempotente Handy:** `spUpsertChoferesHandy`, `spUpsertProductosHandy`, `spUpsertClientesRutaHandy`, `spSaveLiquidacionRutaHandy`
   - **Simulador Demo 12 Meses:** `spSeedHistorialDemoMirador`, `spLimpiarHistorialDemoMirador`

### 3.2 Script SQL Completo e Idempotente (Listo para Revisión Humana)

```sql
-- =========================================================================================
-- PROYECTO: AguasMirador (Esquema SQL: AMIA)
-- FOLIO:    OFIA-20261204-0030 — Fase 1: Auth + Conector Handy API v2 + Simulador Demo 12m
-- REGLA:    100% Idempotente. NO ejecutar automáticamente por agentes; ejecutar manualmente.
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'AMIA')
    EXEC(N'CREATE SCHEMA [AMIA]');
GO

-- =========================================================================================
-- BLOQUE 1: EXTENSIONES IDEMPOTENTES A TABLAS EXISTENTES + NUEVA TABLA SyncConfiguracionConector
-- =========================================================================================

-- 1.1 AMIA.Usuarios: columnas de seguridad y restricción única de correo
IF COL_LENGTH(N'AMIA.Usuarios', N'dtUltimoAccesoUTC') IS NULL
    ALTER TABLE [AMIA].[Usuarios] ADD dtUltimoAccesoUTC DATETIME2(0) NULL;
GO

IF COL_LENGTH(N'AMIA.Usuarios', N'bDebeCambiarPassword') IS NULL
    ALTER TABLE [AMIA].[Usuarios] ADD bDebeCambiarPassword BIT NOT NULL CONSTRAINT DF_AMIA_Usu_CambPass DEFAULT (0);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UX_AMIA_Usuarios_Email' AND object_id = OBJECT_ID(N'[AMIA].[Usuarios]'))
    CREATE UNIQUE INDEX UX_AMIA_Usuarios_Email ON [AMIA].[Usuarios](vchEmail);
GO

-- 1.2 AMIA.SyncBitacoraLote: observabilidad de origen, idempotencia hash y duración
IF COL_LENGTH(N'AMIA.SyncBitacoraLote', N'vchOrigenEjecucion') IS NULL
    ALTER TABLE [AMIA].[SyncBitacoraLote] ADD vchOrigenEjecucion VARCHAR(20) NOT NULL CONSTRAINT DF_AMIA_SyncBit_Orig DEFAULT ('WORKER');
GO

IF COL_LENGTH(N'AMIA.SyncBitacoraLote', N'iRegistrosOmitidosHash') IS NULL
    ALTER TABLE [AMIA].[SyncBitacoraLote] ADD iRegistrosOmitidosHash INT NOT NULL CONSTRAINT DF_AMIA_SyncBit_Hash DEFAULT (0);
GO

IF COL_LENGTH(N'AMIA.SyncBitacoraLote', N'iDuracionMs') IS NULL
    ALTER TABLE [AMIA].[SyncBitacoraLote] ADD iDuracionMs INT NOT NULL CONSTRAINT DF_AMIA_SyncBit_Dur DEFAULT (0);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AMIA_SyncBitacora_CliFecha' AND object_id = OBJECT_ID(N'[AMIA].[SyncBitacoraLote]'))
    CREATE INDEX IX_AMIA_SyncBitacora_CliFecha ON [AMIA].[SyncBitacoraLote](iIdCliente, dtInicioUTC DESC)
        INCLUDE (vchEntidad, vchOrigenEjecucion, iRegistrosRecibidos, iRegistrosUpsert, iRegistrosOmitidosHash, iReintentosRateLimit429, bExito, iDuracionMs);
GO

-- 1.3 AMIA.OpeLiquidacionRuta: índice para limpieza rápida y conteo por origen DEMO/HANDY
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AMIA_OpeLiqRuta_Origen' AND object_id = OBJECT_ID(N'[AMIA].[OpeLiquidacionRuta]'))
    CREATE INDEX IX_AMIA_OpeLiqRuta_Origen ON [AMIA].[OpeLiquidacionRuta](iIdCliente, vchOrigenDatos, dtFechaOperativaLocal DESC);
GO

-- 1.4 AMIA.SyncConfiguracionConector: fuente única de credenciales cifradas y programación por cliente
IF OBJECT_ID(N'[AMIA].[SyncConfiguracionConector]', N'U') IS NULL
BEGIN
    CREATE TABLE [AMIA].[SyncConfiguracionConector]
    (
        iIdSyncConfiguracion       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AMIA_SyncConfig PRIMARY KEY,
        iIdCliente                 INT               NOT NULL CONSTRAINT FK_AMIA_SyncCfg_Cli REFERENCES [AMIA].[Clientes](iIdCliente),
        vchProveedor               VARCHAR(30)       NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Prov DEFAULT ('HANDY_V2'),
        vchBaseUrlHandy            VARCHAR(250)      NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Url DEFAULT ('https://hub.handy.la/api/v2'),
        nvchApiTokenCifrado        NVARCHAR(1000)    NULL,
        vchTokenMask               VARCHAR(32)       NULL,
        bSyncAutomaticoActivo      BIT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Auto DEFAULT (0),
        iIntervaloMinutos          INT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Int DEFAULT (30),
        iVentanaDiasDeslizante     INT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Vent DEFAULT (7),
        iMaxReqPorMinuto           INT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Rate DEFAULT (300),
        bModoDemoActivo            BIT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Demo DEFAULT (0),
        bConexionValidada          BIT               NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Val DEFAULT (0),
        dtUltimaPruebaConexionUTC  DATETIME2(0)      NULL,
        iUltimoRateLimitRestante   INT               NULL,
        nvchUltimoMensajePrueba    NVARCHAR(400)     NULL,
        dtActualizacionUTC         DATETIME2(0)      NOT NULL CONSTRAINT DF_AMIA_SyncCfg_Upd DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT UQ_AMIA_SyncCfg_CliProv UNIQUE (iIdCliente, vchProveedor)
    );
END
GO

-- =========================================================================================
-- BLOQUE 2: SEMILLAS IDEMPOTENTES (SUPERADMIN + ESTADOS INICIALES DEL CONECTOR)
-- =========================================================================================

-- 2.1 Asegurar cliente ancla Aguas Frescas El Mirador (por si no existiera aún)
IF NOT EXISTS (SELECT 1 FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador')
BEGIN
    INSERT INTO [AMIA].[Clientes] (vchNombreComercial, vchZonaHoraria, vchHoraReporteMatutino, nvchCorreosReporte, bUsaConectorHandy)
    VALUES ('Aguas Frescas El Mirador', 'Central Standard Time (Mexico)', '05:30', N'aguasmirador@outlook.com', 1);
END
GO

-- 2.2 Semilla SuperAdmin (contraseña inicial: MiradorAdmin2026! -> auto-migrada a PBKDF2 en primer login)
DECLARE @iIdClienteAncla INT = (SELECT TOP 1 iIdCliente FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador' ORDER BY iIdCliente);

IF NOT EXISTS (SELECT 1 FROM [AMIA].[Usuarios] WHERE vchEmail = 'admin@aguasmirador.mx')
BEGIN
    DECLARE @vchInitHash VARCHAR(255) = CONCAT('SHA256_INIT:', CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', N'AMIA_INIT_SALT_2026|MiradorAdmin2026!'), 2));
    INSERT INTO [AMIA].[Usuarios] (iIdCliente, vchNombre, vchEmail, vchPasswordHash, vchRol, bActivo, bDebeCambiarPassword)
    VALUES (@iIdClienteAncla, 'SuperAdmin Aguas El Mirador', 'admin@aguasmirador.mx', @vchInitHash, 'SuperAdmin', 1, 1);
END
GO

-- 2.3 Configuración inicial del conector y las 5 entidades en SyncEstadoConector
DECLARE @iIdCli INT = (SELECT TOP 1 iIdCliente FROM [AMIA].[Clientes] WHERE vchNombreComercial = 'Aguas Frescas El Mirador' ORDER BY iIdCliente);

IF @iIdCli IS NOT NULL AND NOT EXISTS (SELECT 1 FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCli AND vchProveedor = 'HANDY_V2')
BEGIN
    INSERT INTO [AMIA].[SyncConfiguracionConector] (iIdCliente, vchProveedor, vchBaseUrlHandy, bSyncAutomaticoActivo, iIntervaloMinutos, iVentanaDiasDeslizante, iMaxReqPorMinuto, bModoDemoActivo)
    VALUES (@iIdCli, 'HANDY_V2', 'https://hub.handy.la/api/v2', 0, 30, 7, 300, 0);
END

IF @iIdCli IS NOT NULL
BEGIN
    ;WITH Entidades AS (
        SELECT 'USER' AS vchEntidad UNION ALL
        SELECT 'PRODUCT' UNION ALL
        SELECT 'CUSTOMER' UNION ALL
        SELECT 'ROUTE_CLOSED' UNION ALL
        SELECT 'ROUTE_OPEN'
    )
    INSERT INTO [AMIA].[SyncEstadoConector] (iIdCliente, vchProveedor, vchEntidad, vchUltimoEstatus, nvchUltimoMensaje)
    SELECT @iIdCli, 'HANDY_V2', e.vchEntidad, 'PENDIENTE', N'Esperando configuración de API Token Handy o carga Demo.'
    FROM Entidades e
    WHERE NOT EXISTS (
        SELECT 1 FROM [AMIA].[SyncEstadoConector] s
        WHERE s.iIdCliente = @iIdCli AND s.vchProveedor = 'HANDY_V2' AND s.vchEntidad = e.vchEntidad
    );
END
GO

-- =========================================================================================
-- BLOQUE 3: USER-DEFINED TABLE TYPES (DT*) PARA UPSERT MASIVO TVP EN [AMIA]
-- =========================================================================================

IF TYPE_ID(N'[AMIA].[DTChoferHandy]') IS NULL
CREATE TYPE [AMIA].[DTChoferHandy] AS TABLE
(
    biIdHandyUsuario     BIGINT        NOT NULL,
    nvchNombreCompleto   NVARCHAR(150) NOT NULL,
    vchEmail             VARCHAR(150)  NULL,
    vchTelefonoWhatsApp  VARCHAR(30)   NULL,
    vchRolOperativo      VARCHAR(30)   NOT NULL,
    bActivo              BIT           NOT NULL
);
GO

IF TYPE_ID(N'[AMIA].[DTProductoHandy]') IS NULL
CREATE TYPE [AMIA].[DTProductoHandy] AS TABLE
(
    biIdHandyExterno      BIGINT        NOT NULL,
    vchCodigoSku          VARCHAR(50)   NOT NULL,
    vchCodigoBarras       VARCHAR(50)   NULL,
    nvchNombre            NVARCHAR(160) NOT NULL,
    vchFamiliaSabor       VARCHAR(40)   NOT NULL,
    iPresentacionMl       INT           NOT NULL,
    bContieneBaseLactea   BIT           NOT NULL,
    iDiasVidaAnaquel      INT           NOT NULL,
    dcCostoProduccionEst  DECIMAL(12,2) NOT NULL,
    dcPrecioBaseVenta     DECIMAL(12,2) NOT NULL,
    bActivo               BIT           NOT NULL
);
GO

IF TYPE_ID(N'[AMIA].[DTClienteRutaHandy]') IS NULL
CREATE TYPE [AMIA].[DTClienteRutaHandy] AS TABLE
(
    biIdHandyCustomer         BIGINT        NOT NULL,
    vchCodigoCliente          VARCHAR(60)   NULL,
    nvchNombreNegocio         NVARCHAR(180) NOT NULL,
    vchCanalComercial         VARCHAR(40)   NOT NULL,
    nvchMunicipio             NVARCHAR(100) NULL,
    dcLatitud                 DECIMAL(9,6)  NULL,
    dcLongitud                DECIMAL(9,6)  NULL,
    vchCodigoZonaHandy        VARCHAR(60)   NULL,
    bTieneRefrigeradorPropio  BIT           NOT NULL,
    bActivo                   BIT           NOT NULL
);
GO

IF TYPE_ID(N'[AMIA].[DTLiquidacionDetalleHandy]') IS NULL
CREATE TYPE [AMIA].[DTLiquidacionDetalleHandy] AS TABLE
(
    biIdHandyProducto          BIGINT        NOT NULL,
    vchCodigoSkuFallback       VARCHAR(50)   NULL,
    nvchNombreProductoFallback NVARCHAR(160) NULL,
    dcCantidadCargada          DECIMAL(12,2) NOT NULL,
    dcCantidadVendida          DECIMAL(12,2) NOT NULL,
    dcCantidadDevueltaAlmacen  DECIMAL(12,2) NOT NULL,
    dcCantidadMermaDeclarada   DECIMAL(12,2) NOT NULL,
    dcMontoVenta               DECIMAL(14,2) NOT NULL,
    dcMontoMermaCosto          DECIMAL(14,2) NOT NULL,
    bQuiebreStockTemprano      BIT           NOT NULL,
    bAlertaRiesgoCadenaFrio    BIT           NOT NULL
);
GO

-- =========================================================================================
-- BLOQUE 4: STORED PROCEDURES DE AUTENTICACIÓN ([AMIA].[Usuarios])
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spGetUsuarioPorEmail]
    @vchEmail VARCHAR(150)
AS
/*
** Propósito: Obtiene usuario activo por correo junto con su hash para validación criptográfica en API Domain.
*/
BEGIN
    SET NOCOUNT ON;

    DECLARE @Result TABLE
    (
        bResult              BIT DEFAULT (1),
        vchMessage           VARCHAR(500) DEFAULT (''),
        iIdUsuario           INT DEFAULT (0),
        iIdCliente           INT NULL,
        vchNombre            VARCHAR(100) DEFAULT (''),
        vchEmail             VARCHAR(150) DEFAULT (''),
        vchPasswordHash      VARCHAR(255) DEFAULT (''),
        vchRol               VARCHAR(40) DEFAULT (''),
        bActivo              BIT DEFAULT (0),
        bDebeCambiarPassword BIT DEFAULT (0),
        vchNombreComercial   VARCHAR(150) DEFAULT ('')
    );

    BEGIN TRY
        INSERT INTO @Result (iIdUsuario, iIdCliente, vchNombre, vchEmail, vchPasswordHash, vchRol, bActivo, bDebeCambiarPassword, vchNombreComercial)
        SELECT TOP 1
            u.iIdUsuario,
            ISNULL(u.iIdCliente, (SELECT TOP 1 c2.iIdCliente FROM [AMIA].[Clientes] c2 WHERE c2.bActivo = 1 ORDER BY c2.iIdCliente)),
            u.vchNombre,
            u.vchEmail,
            u.vchPasswordHash,
            u.vchRol,
            u.bActivo,
            u.bDebeCambiarPassword,
            ISNULL(c.vchNombreComercial, 'Plataforma Global AMIA')
        FROM [AMIA].[Usuarios] u WITH (NOLOCK)
        LEFT JOIN [AMIA].[Clientes] c WITH (NOLOCK) ON c.iIdCliente = u.iIdCliente
        WHERE LOWER(LTRIM(RTRIM(u.vchEmail))) = LOWER(LTRIM(RTRIM(@vchEmail)));

        IF NOT EXISTS (SELECT 1 FROM @Result)
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'Credenciales inválidas.');
    END TRY
    BEGIN CATCH
        INSERT INTO @Result (bResult, vchMessage)
        VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spActualizarLoginUsuario]
    @iIdUsuario           INT,
    @vchNuevoPasswordHash VARCHAR(255) = NULL,
    @bDebeCambiarPassword BIT = NULL
AS
/*
** Propósito: Registra último acceso UTC y actualiza opcionalmente el hash de password (auto-migración PBKDF2 o cambio voluntario).
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iIdUsuario INT DEFAULT(0));

    BEGIN TRY
        UPDATE [AMIA].[Usuarios]
        SET dtUltimoAccesoUTC    = SYSUTCDATETIME(),
            vchPasswordHash      = COALESCE(NULLIF(@vchNuevoPasswordHash, ''), vchPasswordHash),
            bDebeCambiarPassword = COALESCE(@bDebeCambiarPassword, bDebeCambiarPassword)
        WHERE iIdUsuario = @iIdUsuario;

        INSERT INTO @Result (bResult, vchMessage, iIdUsuario) VALUES (1, '', @iIdUsuario);
    END TRY
    BEGIN CATCH
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetClientesActivos]
AS
/*
** Propósito: Lista empresas/tenants activos para selector de contexto de SuperAdmin.
*/
BEGIN
    SET NOCOUNT ON;
    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        iIdCliente,
        vchNombreComercial,
        vchZonaHoraria,
        bUsaConectorHandy,
        bActivo
    FROM [AMIA].[Clientes] WITH (NOLOCK)
    WHERE bActivo = 1
    ORDER BY iIdCliente;
END
GO

-- =========================================================================================
-- BLOQUE 5: STORED PROCEDURES DE CONFIGURACIÓN, MONITOR Y BITÁCORA HANDY SYNC
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spGetConfiguracionHandy]
    @iIdCliente INT
AS
/*
** Propósito: Obtiene configuración del conector Handy API v2 de un cliente (crea registro base si no existe).
*/
BEGIN
    SET NOCOUNT ON;

    DECLARE @Result TABLE
    (
        bResult                   BIT DEFAULT(1),
        vchMessage                VARCHAR(500) DEFAULT(''),
        iIdSyncConfiguracion      INT DEFAULT(0),
        iIdCliente                INT DEFAULT(0),
        vchNombreComercial        VARCHAR(150) DEFAULT(''),
        vchProveedor              VARCHAR(30) DEFAULT('HANDY_V2'),
        vchBaseUrlHandy           VARCHAR(250) DEFAULT('https://hub.handy.la/api/v2'),
        nvchApiTokenCifrado       NVARCHAR(1000) NULL,
        vchTokenMask              VARCHAR(32) NULL,
        bTieneTokenConfigurado    BIT DEFAULT(0),
        bSyncAutomaticoActivo     BIT DEFAULT(0),
        iIntervaloMinutos         INT DEFAULT(30),
        iVentanaDiasDeslizante    INT DEFAULT(7),
        iMaxReqPorMinuto          INT DEFAULT(300),
        bModoDemoActivo           BIT DEFAULT(0),
        bConexionValidada         BIT DEFAULT(0),
        dtUltimaPruebaConexionUTC DATETIME2(0) NULL,
        iUltimoRateLimitRestante  INT NULL,
        nvchUltimoMensajePrueba   NVARCHAR(400) NULL,
        dtActualizacionUTC        DATETIME2(0) NULL
    );

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2')
        BEGIN
            INSERT INTO [AMIA].[SyncConfiguracionConector] (iIdCliente, vchProveedor)
            VALUES (@iIdCliente, 'HANDY_V2');
        END

        INSERT INTO @Result (
            iIdSyncConfiguracion, iIdCliente, vchNombreComercial, vchProveedor, vchBaseUrlHandy,
            nvchApiTokenCifrado, vchTokenMask, bTieneTokenConfigurado, bSyncAutomaticoActivo,
            iIntervaloMinutos, iVentanaDiasDeslizante, iMaxReqPorMinuto, bModoDemoActivo,
            bConexionValidada, dtUltimaPruebaConexionUTC, iUltimoRateLimitRestante,
            nvchUltimoMensajePrueba, dtActualizacionUTC
        )
        SELECT TOP 1
            cfg.iIdSyncConfiguracion,
            cfg.iIdCliente,
            cli.vchNombreComercial,
            cfg.vchProveedor,
            cfg.vchBaseUrlHandy,
            cfg.nvchApiTokenCifrado,
            cfg.vchTokenMask,
            CASE WHEN NULLIF(LTRIM(RTRIM(cfg.nvchApiTokenCifrado)), N'') IS NOT NULL THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END,
            cfg.bSyncAutomaticoActivo,
            cfg.iIntervaloMinutos,
            cfg.iVentanaDiasDeslizante,
            cfg.iMaxReqPorMinuto,
            cfg.bModoDemoActivo,
            cfg.bConexionValidada,
            cfg.dtUltimaPruebaConexionUTC,
            cfg.iUltimoRateLimitRestante,
            cfg.nvchUltimoMensajePrueba,
            cfg.dtActualizacionUTC
        FROM [AMIA].[SyncConfiguracionConector] cfg WITH (NOLOCK)
        INNER JOIN [AMIA].[Clientes] cli WITH (NOLOCK) ON cli.iIdCliente = cfg.iIdCliente
        WHERE cfg.iIdCliente = @iIdCliente
          AND cfg.vchProveedor = 'HANDY_V2';
    END TRY
    BEGIN CATCH
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetEstadoSyncCliente]
    @iIdCliente INT
AS
/*
** Propósito: Devuelve el estado actual de las 5 entidades sincronizadas en AMIA.SyncEstadoConector.
*/
BEGIN
    SET NOCOUNT ON;

    ;WITH Entidades AS (
        SELECT 'USER' AS vchEntidad, 1 AS iOrden UNION ALL
        SELECT 'PRODUCT', 2 UNION ALL
        SELECT 'CUSTOMER', 3 UNION ALL
        SELECT 'ROUTE_CLOSED', 4 UNION ALL
        SELECT 'ROUTE_OPEN', 5
    )
    INSERT INTO [AMIA].[SyncEstadoConector] (iIdCliente, vchProveedor, vchEntidad, vchUltimoEstatus, nvchUltimoMensaje)
    SELECT @iIdCliente, 'HANDY_V2', e.vchEntidad, 'PENDIENTE', N'Sin sincronización previa.'
    FROM Entidades e
    WHERE NOT EXISTS (
        SELECT 1 FROM [AMIA].[SyncEstadoConector] s
        WHERE s.iIdCliente = @iIdCliente AND s.vchProveedor = 'HANDY_V2' AND s.vchEntidad = e.vchEntidad
    );

    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        s.iIdSyncEstado,
        s.iIdCliente,
        s.vchProveedor,
        s.vchEntidad,
        s.dtUltimaMarcaAguaUTC,
        s.iUltimaPaginaProcesada,
        s.vchUltimoEstatus,
        s.dtUltimaEjecucionUTC,
        ISNULL(s.nvchUltimoMensaje, N'') AS nvchUltimoMensaje
    FROM [AMIA].[SyncEstadoConector] s WITH (NOLOCK)
    WHERE s.iIdCliente = @iIdCliente
      AND s.vchProveedor = 'HANDY_V2'
    ORDER BY CASE s.vchEntidad
        WHEN 'USER' THEN 1
        WHEN 'PRODUCT' THEN 2
        WHEN 'CUSTOMER' THEN 3
        WHEN 'ROUTE_CLOSED' THEN 4
        WHEN 'ROUTE_OPEN' THEN 5
        ELSE 99 END;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spSaveConfiguracionHandy]
    @iIdCliente             INT,
    @vchBaseUrlHandy        VARCHAR(250),
    @nvchApiTokenCifrado    NVARCHAR(1000) = NULL,
    @vchTokenMask           VARCHAR(32) = NULL,
    @bConservarTokenActual  BIT = 0,
    @bSyncAutomaticoActivo  BIT = 0,
    @iIntervaloMinutos      INT = 30,
    @iVentanaDiasDeslizante INT = 7,
    @iMaxReqPorMinuto       INT = 300
AS
/*
** Propósito: Guarda la configuración del conector Handy API v2. Conserva token cifrado si @bConservarTokenActual = 1.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iIdSyncConfiguracion INT DEFAULT(0));

    BEGIN TRY
        IF @iIntervaloMinutos < 5 OR @iIntervaloMinutos > 1440
        BEGIN
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'El intervalo de sincronización debe estar entre 5 y 1440 minutos.');
            SELECT * FROM @Result; RETURN;
        END

        IF @iVentanaDiasDeslizante < 1 OR @iVentanaDiasDeslizante > 30
        BEGIN
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'La ventana deslizante debe estar entre 1 y 30 días.');
            SELECT * FROM @Result; RETURN;
        END

        IF @iMaxReqPorMinuto < 10 OR @iMaxReqPorMinuto > 450
        BEGIN
            INSERT INTO @Result (bResult, vchMessage) VALUES (0, 'El límite preventivo debe estar entre 10 y 450 req/min (límite oficial Handy: 500).');
            SELECT * FROM @Result; RETURN;
        END

        BEGIN TRANSACTION;

        IF EXISTS (SELECT 1 FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2')
        BEGIN
            UPDATE [AMIA].[SyncConfiguracionConector]
            SET vchBaseUrlHandy        = ISNULL(NULLIF(LTRIM(RTRIM(@vchBaseUrlHandy)), ''), 'https://hub.handy.la/api/v2'),
                nvchApiTokenCifrado    = CASE WHEN @bConservarTokenActual = 1 THEN nvchApiTokenCifrado ELSE @nvchApiTokenCifrado END,
                vchTokenMask           = CASE WHEN @bConservarTokenActual = 1 THEN vchTokenMask ELSE @vchTokenMask END,
                bConexionValidada      = CASE WHEN @bConservarTokenActual = 1 THEN bConexionValidada ELSE 0 END,
                bSyncAutomaticoActivo  = @bSyncAutomaticoActivo,
                iIntervaloMinutos      = @iIntervaloMinutos,
                iVentanaDiasDeslizante = @iVentanaDiasDeslizante,
                iMaxReqPorMinuto       = @iMaxReqPorMinuto,
                dtActualizacionUTC     = SYSUTCDATETIME()
            WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';
        END
        ELSE
        BEGIN
            INSERT INTO [AMIA].[SyncConfiguracionConector]
            (
                iIdCliente, vchProveedor, vchBaseUrlHandy, nvchApiTokenCifrado, vchTokenMask,
                bSyncAutomaticoActivo, iIntervaloMinutos, iVentanaDiasDeslizante, iMaxReqPorMinuto
            )
            VALUES
            (
                @iIdCliente, 'HANDY_V2',
                ISNULL(NULLIF(LTRIM(RTRIM(@vchBaseUrlHandy)), ''), 'https://hub.handy.la/api/v2'),
                @nvchApiTokenCifrado, @vchTokenMask,
                @bSyncAutomaticoActivo, @iIntervaloMinutos, @iVentanaDiasDeslizante, @iMaxReqPorMinuto
            );
        END

        DECLARE @iIdCfg INT = (SELECT iIdSyncConfiguracion FROM [AMIA].[SyncConfiguracionConector] WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2');
        COMMIT TRANSACTION;

        INSERT INTO @Result (bResult, vchMessage, iIdSyncConfiguracion)
        VALUES (1, 'Configuración de Handy API v2 guardada correctamente.', @iIdCfg);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spActualizarResultadoPruebaHandy]
    @iIdCliente               INT,
    @bConexionValidada        BIT,
    @iUltimoRateLimitRestante INT = NULL,
    @nvchUltimoMensajePrueba  NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''));

    UPDATE [AMIA].[SyncConfiguracionConector]
    SET bConexionValidada         = @bConexionValidada,
        dtUltimaPruebaConexionUTC = SYSUTCDATETIME(),
        iUltimoRateLimitRestante  = @iUltimoRateLimitRestante,
        nvchUltimoMensajePrueba   = @nvchUltimoMensajePrueba,
        dtActualizacionUTC        = SYSUTCDATETIME()
    WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

    INSERT INTO @Result (bResult, vchMessage) VALUES (1, '');
    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetClientesSyncAutomatico]
AS
/*
** Propósito: Devuelve los clientes elegibles para el ciclo automático del HandyV2SyncHostedService.
*/
BEGIN
    SET NOCOUNT ON;
    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        cfg.iIdCliente,
        cli.vchNombreComercial,
        cfg.vchBaseUrlHandy,
        cfg.nvchApiTokenCifrado,
        cfg.iIntervaloMinutos,
        cfg.iVentanaDiasDeslizante,
        cfg.iMaxReqPorMinuto,
        (SELECT MAX(s.dtUltimaEjecucionUTC) FROM [AMIA].[SyncEstadoConector] s WITH (NOLOCK) WHERE s.iIdCliente = cfg.iIdCliente AND s.vchProveedor = 'HANDY_V2') AS dtUltimaEjecucionGlobalUTC
    FROM [AMIA].[SyncConfiguracionConector] cfg WITH (NOLOCK)
    INNER JOIN [AMIA].[Clientes] cli WITH (NOLOCK) ON cli.iIdCliente = cfg.iIdCliente
    WHERE cli.bActivo = 1
      AND cli.bUsaConectorHandy = 1
      AND cfg.vchProveedor = 'HANDY_V2'
      AND cfg.bSyncAutomaticoActivo = 1
      AND NULLIF(LTRIM(RTRIM(cfg.nvchApiTokenCifrado)), N'') IS NOT NULL;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spActualizarEstadoEntidadSync]
    @iIdCliente             INT,
    @vchEntidad             VARCHAR(40),
    @dtUltimaMarcaAguaUTC   DATETIME2(0) = NULL,
    @iUltimaPaginaProcesada INT = 0,
    @vchUltimoEstatus       VARCHAR(30),
    @nvchUltimoMensaje      NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''));

    MERGE [AMIA].[SyncEstadoConector] AS T
    USING (SELECT @iIdCliente AS iIdCliente, 'HANDY_V2' AS vchProveedor, @vchEntidad AS vchEntidad) AS S
       ON T.iIdCliente = S.iIdCliente AND T.vchProveedor = S.vchProveedor AND T.vchEntidad = S.vchEntidad
    WHEN MATCHED THEN
        UPDATE SET
            dtUltimaMarcaAguaUTC   = COALESCE(@dtUltimaMarcaAguaUTC, T.dtUltimaMarcaAguaUTC),
            iUltimaPaginaProcesada = @iUltimaPaginaProcesada,
            vchUltimoEstatus       = @vchUltimoEstatus,
            dtUltimaEjecucionUTC   = SYSUTCDATETIME(),
            nvchUltimoMensaje      = @nvchUltimoMensaje
    WHEN NOT MATCHED THEN
        INSERT (iIdCliente, vchProveedor, vchEntidad, dtUltimaMarcaAguaUTC, iUltimaPaginaProcesada, vchUltimoEstatus, dtUltimaEjecucionUTC, nvchUltimoMensaje)
        VALUES (@iIdCliente, 'HANDY_V2', @vchEntidad, @dtUltimaMarcaAguaUTC, @iUltimaPaginaProcesada, @vchUltimoEstatus, SYSUTCDATETIME(), @nvchUltimoMensaje);

    INSERT INTO @Result (bResult, vchMessage) VALUES (1, '');
    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spRegistrarBitacoraSync]
    @iIdCliente              INT,
    @vchEntidad              VARCHAR(40),
    @vchOrigenEjecucion      VARCHAR(20),
    @dtInicioUTC             DATETIME2(0),
    @dtFinUTC                DATETIME2(0),
    @iRegistrosRecibidos     INT,
    @iRegistrosUpsert        INT,
    @iRegistrosOmitidosHash  INT,
    @iReintentosRateLimit429 INT,
    @iDuracionMs             INT,
    @bExito                  BIT,
    @nvchDetalleError        NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), biIdSyncLote BIGINT DEFAULT(0));

    INSERT INTO [AMIA].[SyncBitacoraLote]
    (
        iIdCliente, vchEntidad, vchOrigenEjecucion, dtInicioUTC, dtFinUTC,
        iRegistrosRecibidos, iRegistrosUpsert, iRegistrosOmitidosHash,
        iReintentosRateLimit429, iDuracionMs, bExito, nvchDetalleError
    )
    VALUES
    (
        @iIdCliente, @vchEntidad, ISNULL(NULLIF(@vchOrigenEjecucion, ''), 'WORKER'), @dtInicioUTC, @dtFinUTC,
        @iRegistrosRecibidos, @iRegistrosUpsert, @iRegistrosOmitidosHash,
        @iReintentosRateLimit429, @iDuracionMs, @bExito, @nvchDetalleError
    );

    INSERT INTO @Result (bResult, vchMessage, biIdSyncLote) VALUES (1, '', SCOPE_IDENTITY());
    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetBitacoraSync]
    @iIdCliente  INT,
    @vchEntidad  VARCHAR(40) = '',
    @iTop        INT = 50
AS
BEGIN
    SET NOCOUNT ON;
    SET @iTop = CASE WHEN @iTop <= 0 OR @iTop > 200 THEN 50 ELSE @iTop END;

    SELECT TOP (@iTop)
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        biIdSyncLote,
        iIdCliente,
        vchEntidad,
        vchOrigenEjecucion,
        dtInicioUTC,
        dtFinUTC,
        iRegistrosRecibidos,
        iRegistrosUpsert,
        iRegistrosOmitidosHash,
        iReintentosRateLimit429,
        iDuracionMs,
        bExito,
        ISNULL(nvchDetalleError, N'') AS nvchDetalleError
    FROM [AMIA].[SyncBitacoraLote] WITH (NOLOCK)
    WHERE iIdCliente = @iIdCliente
      AND (@vchEntidad = '' OR vchEntidad = @vchEntidad)
    ORDER BY dtInicioUTC DESC, biIdSyncLote DESC;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spGetResumenOperativoSync]
    @iIdCliente INT
AS
/*
** Propósito: KPIs rápidos de inventario operativo cargado (Handy + Demo) para validar el panel administrativo.
*/
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        ''             AS vchMessage,
        (SELECT COUNT(1) FROM [AMIA].[CatChoferes]     WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalChoferes,
        (SELECT COUNT(1) FROM [AMIA].[CatProductos]    WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalProductos,
        (SELECT COUNT(1) FROM [AMIA].[CatRutas]        WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalRutas,
        (SELECT COUNT(1) FROM [AMIA].[CatClientesRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND bActivo = 1) AS iTotalClientesRuta,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente) AS iTotalLiquidaciones,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'DEMO') AS iLiquidacionesDemo,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'HANDY') AS iLiquidacionesHandy,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente AND vchEstatusRuta = 'ABIERTA') AS iRutasAbiertasAlerta,
        ISNULL((SELECT SUM(dcTotalVentaBruta) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente), 0) AS dcVentaBrutaAcumulada,
        ISNULL((SELECT SUM(dcTotalMermaCosto) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente), 0) AS dcMermaCostoAcumulada,
        (SELECT MIN(dtFechaOperativaLocal) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente) AS dtPrimeraFechaDatos,
        (SELECT MAX(dtFechaOperativaLocal) FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK) WHERE iIdCliente = @iIdCliente) AS dtUltimaFechaDatos,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionDetalle] d WITH (NOLOCK)
            INNER JOIN [AMIA].[OpeLiquidacionRuta] r WITH (NOLOCK) ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
            WHERE r.iIdCliente = @iIdCliente AND d.bAlertaRiesgoCadenaFrio = 1) AS iAlertasCadenaFrio,
        (SELECT COUNT(1) FROM [AMIA].[OpeLiquidacionDetalle] d WITH (NOLOCK)
            INNER JOIN [AMIA].[OpeLiquidacionRuta] r WITH (NOLOCK) ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
            WHERE r.iIdCliente = @iIdCliente AND d.bQuiebreStockTemprano = 1) AS iEventosQuiebreStock;
END
GO

-- =========================================================================================
-- BLOQUE 6: STORED PROCEDURES DE UPSERT MASIVO E IDEMPOTENCIA HASH (HANDY API v2)
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spUpsertChoferesHandy]
    @iIdCliente INT,
    @Items      [AMIA].[DTChoferHandy] READONLY
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iRegistrosUpsert INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;
        MERGE [AMIA].[CatChoferes] AS T
        USING @Items AS S
           ON T.iIdCliente = @iIdCliente AND T.biIdHandyUsuario = S.biIdHandyUsuario
        WHEN MATCHED THEN
            UPDATE SET
                nvchNombreCompleto  = S.nvchNombreCompleto,
                vchEmail            = S.vchEmail,
                vchTelefonoWhatsApp = COALESCE(S.vchTelefonoWhatsApp, T.vchTelefonoWhatsApp),
                vchRolOperativo     = S.vchRolOperativo,
                bActivo             = S.bActivo
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, biIdHandyUsuario, nvchNombreCompleto, vchEmail, vchTelefonoWhatsApp, vchRolOperativo, bActivo)
            VALUES (@iIdCliente, S.biIdHandyUsuario, S.nvchNombreCompleto, S.vchEmail, S.vchTelefonoWhatsApp, S.vchRolOperativo, S.bActivo);

        DECLARE @iRows INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iRegistrosUpsert) VALUES (1, '', @iRows);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spUpsertProductosHandy]
    @iIdCliente INT,
    @Items      [AMIA].[DTProductoHandy] READONLY
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iRegistrosUpsert INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;
        MERGE [AMIA].[CatProductos] AS T
        USING @Items AS S
           ON T.iIdCliente = @iIdCliente AND T.biIdHandyExterno = S.biIdHandyExterno
        WHEN MATCHED THEN
            UPDATE SET
                vchCodigoSku         = S.vchCodigoSku,
                vchCodigoBarras      = COALESCE(S.vchCodigoBarras, T.vchCodigoBarras),
                nvchNombre           = S.nvchNombre,
                vchFamiliaSabor      = S.vchFamiliaSabor,
                iPresentacionMl      = S.iPresentacionMl,
                bContieneBaseLactea  = S.bContieneBaseLactea,
                dcPrecioBaseVenta    = S.dcPrecioBaseVenta,
                dcCostoProduccionEst = CASE WHEN T.dcCostoProduccionEst > 0 THEN T.dcCostoProduccionEst ELSE S.dcCostoProduccionEst END,
                bActivo              = S.bActivo,
                dtActualizacionUTC   = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, biIdHandyExterno, vchCodigoSku, vchCodigoBarras, nvchNombre, vchFamiliaSabor, iPresentacionMl, bContieneBaseLactea, iDiasVidaAnaquel, dcCostoProduccionEst, dcPrecioBaseVenta, bActivo, dtActualizacionUTC)
            VALUES (@iIdCliente, S.biIdHandyExterno, S.vchCodigoSku, S.vchCodigoBarras, S.nvchNombre, S.vchFamiliaSabor, S.iPresentacionMl, S.bContieneBaseLactea, S.iDiasVidaAnaquel, S.dcCostoProduccionEst, S.dcPrecioBaseVenta, S.bActivo, SYSUTCDATETIME());

        DECLARE @iRows INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iRegistrosUpsert) VALUES (1, '', @iRows);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spUpsertClientesRutaHandy]
    @iIdCliente INT,
    @Items      [AMIA].[DTClienteRutaHandy] READONLY
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iRegistrosUpsert INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Auto-crear rutas detectadas por vchCodigoZonaHandy si aún no existen
        INSERT INTO [AMIA].[CatRutas] (iIdCliente, vchCodigoZonaHandy, nvchNombreRuta, nvchMunicipioBase)
        SELECT DISTINCT @iIdCliente, S.vchCodigoZonaHandy, CONCAT(N'Ruta ', S.vchCodigoZonaHandy), ISNULL(NULLIF(S.nvchMunicipio, N''), N'Santiago Papasquiaro')
        FROM @Items S
        WHERE NULLIF(LTRIM(RTRIM(S.vchCodigoZonaHandy)), '') IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM [AMIA].[CatRutas] r
              WHERE r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy = S.vchCodigoZonaHandy
          );

        MERGE [AMIA].[CatClientesRuta] AS T
        USING (
            SELECT S.*, r.iIdRuta AS iIdRutaResuelta
            FROM @Items S
            LEFT JOIN [AMIA].[CatRutas] r
              ON r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy = S.vchCodigoZonaHandy
        ) AS Src
           ON T.iIdCliente = @iIdCliente AND T.biIdHandyCustomer = Src.biIdHandyCustomer
        WHEN MATCHED THEN
            UPDATE SET
                vchCodigoCliente  = COALESCE(Src.vchCodigoCliente, T.vchCodigoCliente),
                nvchNombreNegocio = Src.nvchNombreNegocio,
                vchCanalComercial = Src.vchCanalComercial,
                nvchMunicipio     = COALESCE(Src.nvchMunicipio, T.nvchMunicipio),
                dcLatitud         = COALESCE(Src.dcLatitud, T.dcLatitud),
                dcLongitud        = COALESCE(Src.dcLongitud, T.dcLongitud),
                iIdRutaAsignada   = COALESCE(Src.iIdRutaResuelta, T.iIdRutaAsignada),
                bActivo           = Src.bActivo
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, biIdHandyCustomer, vchCodigoCliente, nvchNombreNegocio, vchCanalComercial, nvchMunicipio, dcLatitud, dcLongitud, iIdRutaAsignada, bTieneRefrigeradorPropio, bActivo)
            VALUES (@iIdCliente, Src.biIdHandyCustomer, Src.vchCodigoCliente, Src.nvchNombreNegocio, Src.vchCanalComercial, Src.nvchMunicipio, Src.dcLatitud, Src.dcLongitud, Src.iIdRutaResuelta, Src.bTieneRefrigeradorPropio, Src.bActivo);

        DECLARE @iRows INT = @@ROWCOUNT;
        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iRegistrosUpsert) VALUES (1, '', @iRows);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spSaveLiquidacionRutaHandy]
    @iIdCliente            INT,
    @biIdHandyRoute        BIGINT,
    @vchCodigoZonaHandy    VARCHAR(60),
    @nvchNombreRuta        NVARCHAR(140),
    @biIdHandyUsuario      BIGINT = NULL,
    @dtFechaOperativaLocal DATETIME,
    @dtAperturaUTC         DATETIME = NULL,
    @dtCierreUTC           DATETIME = NULL,
    @vchEstatusRuta        VARCHAR(25),
    @dcTotalVentaBruta     DECIMAL(14,2),
    @dcTotalDevolucionSana DECIMAL(14,2),
    @dcTotalMermaCosto     DECIMAL(14,2),
    @vchHashPayload        CHAR(64),
    @Detalles              [AMIA].[DTLiquidacionDetalleHandy] READONLY
AS
/*
** Propósito: Upsert atómico e idempotente por SHA-256 (vchHashPayload) de cabecera y detalle de ruta Handy.
**            Si la ruta ya existe con el mismo hash, retorna bOmitidoPorHash = 1 sin reescribir detalle.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE
    (
        bResult             BIT DEFAULT(1),
        vchMessage          VARCHAR(500) DEFAULT(''),
        biIdLiquidacionRuta BIGINT DEFAULT(0),
        bOmitidoPorHash     BIT DEFAULT(0)
    );

    BEGIN TRY
        DECLARE @biExistente BIGINT, @vchHashActual CHAR(64);
        SELECT @biExistente = biIdLiquidacionRuta, @vchHashActual = vchHashPayload
        FROM [AMIA].[OpeLiquidacionRuta] WITH (NOLOCK)
        WHERE iIdCliente = @iIdCliente AND biIdHandyRoute = @biIdHandyRoute;

        IF @biExistente IS NOT NULL AND @vchHashActual = @vchHashPayload
        BEGIN
            INSERT INTO @Result (bResult, vchMessage, biIdLiquidacionRuta, bOmitidoPorHash)
            VALUES (1, 'Sin cambios (hash SHA-256 idéntico).', @biExistente, 1);
            SELECT * FROM @Result; RETURN;
        END

        BEGIN TRANSACTION;

        -- Resolver o crear ruta canónica
        DECLARE @iIdRuta INT = (SELECT TOP 1 iIdRuta FROM [AMIA].[CatRutas] WHERE iIdCliente = @iIdCliente AND vchCodigoZonaHandy = @vchCodigoZonaHandy);
        IF @iIdRuta IS NULL
        BEGIN
            INSERT INTO [AMIA].[CatRutas] (iIdCliente, vchCodigoZonaHandy, nvchNombreRuta)
            VALUES (@iIdCliente, ISNULL(NULLIF(@vchCodigoZonaHandy, ''), CONCAT('HANDY-RUTA-', @biIdHandyRoute)), ISNULL(NULLIF(@nvchNombreRuta, N''), CONCAT(N'Ruta Handy ', @biIdHandyRoute)));
            SET @iIdRuta = SCOPE_IDENTITY();
        END

        -- Resolver chofer si viene mapeado
        DECLARE @iIdChofer INT = NULL;
        IF @biIdHandyUsuario IS NOT NULL
            SELECT TOP 1 @iIdChofer = iIdChofer FROM [AMIA].[CatChoferes] WHERE iIdCliente = @iIdCliente AND biIdHandyUsuario = @biIdHandyUsuario;

        IF @biExistente IS NULL
        BEGIN
            INSERT INTO [AMIA].[OpeLiquidacionRuta]
            (
                iIdCliente, biIdHandyRoute, vchOrigenDatos, iIdRuta, iIdChofer,
                dtFechaOperativaLocal, dtAperturaUTC, dtCierreUTC, vchEstatusRuta,
                dcTotalVentaBruta, dcTotalDevolucionSana, dcTotalMermaCosto, vchHashPayload, dtSincronizacionUTC
            )
            VALUES
            (
                @iIdCliente, @biIdHandyRoute, 'HANDY', @iIdRuta, @iIdChofer,
                CAST(@dtFechaOperativaLocal AS DATE), @dtAperturaUTC, @dtCierreUTC, @vchEstatusRuta,
                @dcTotalVentaBruta, @dcTotalDevolucionSana, @dcTotalMermaCosto, @vchHashPayload, SYSUTCDATETIME()
            );
            SET @biExistente = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            UPDATE [AMIA].[OpeLiquidacionRuta]
            SET iIdRuta               = @iIdRuta,
                iIdChofer             = COALESCE(@iIdChofer, iIdChofer),
                dtFechaOperativaLocal = CAST(@dtFechaOperativaLocal AS DATE),
                dtAperturaUTC         = COALESCE(@dtAperturaUTC, dtAperturaUTC),
                dtCierreUTC           = COALESCE(@dtCierreUTC, dtCierreUTC),
                vchEstatusRuta        = @vchEstatusRuta,
                dcTotalVentaBruta     = @dcTotalVentaBruta,
                dcTotalDevolucionSana = @dcTotalDevolucionSana,
                dcTotalMermaCosto     = @dcTotalMermaCosto,
                vchHashPayload        = @vchHashPayload,
                dtSincronizacionUTC   = SYSUTCDATETIME()
            WHERE biIdLiquidacionRuta = @biExistente;

            DELETE FROM [AMIA].[OpeLiquidacionDetalle] WHERE biIdLiquidacionRuta = @biExistente;
        END

        -- Asegurar existencia de productos faltantes antes de insertar detalle
        INSERT INTO [AMIA].[CatProductos] (iIdCliente, biIdHandyExterno, vchCodigoSku, nvchNombre)
        SELECT DISTINCT @iIdCliente, d.biIdHandyProducto,
               ISNULL(NULLIF(d.vchCodigoSkuFallback, ''), CONCAT('HDY-', d.biIdHandyProducto)),
               ISNULL(NULLIF(d.nvchNombreProductoFallback, N''), CONCAT(N'Producto Handy #', d.biIdHandyProducto))
        FROM @Detalles d
        WHERE NOT EXISTS (
            SELECT 1 FROM [AMIA].[CatProductos] p
            WHERE p.iIdCliente = @iIdCliente AND p.biIdHandyExterno = d.biIdHandyProducto
        );

        INSERT INTO [AMIA].[OpeLiquidacionDetalle]
        (
            biIdLiquidacionRuta, iIdProducto, dcCantidadCargada, dcCantidadVendida,
            dcCantidadDevueltaAlmacen, dcCantidadMermaDeclarada, dcMontoVenta,
            dcMontoMermaCosto, bQuiebreStockTemprano, bAlertaRiesgoCadenaFrio
        )
        SELECT
            @biExistente, p.iIdProducto,
            SUM(d.dcCantidadCargada), SUM(d.dcCantidadVendida),
            SUM(d.dcCantidadDevueltaAlmacen), SUM(d.dcCantidadMermaDeclarada),
            SUM(d.dcMontoVenta), SUM(d.dcMontoMermaCosto),
            MAX(CAST(d.bQuiebreStockTemprano AS INT)),
            MAX(CAST(d.bAlertaRiesgoCadenaFrio AS INT))
        FROM @Detalles d
        INNER JOIN [AMIA].[CatProductos] p
           ON p.iIdCliente = @iIdCliente AND p.biIdHandyExterno = d.biIdHandyProducto
        GROUP BY p.iIdProducto;

        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, biIdLiquidacionRuta, bOmitidoPorHash)
        VALUES (1, '', @biExistente, 0);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

-- =========================================================================================
-- BLOQUE 7: SIMULADOR DEMO 12 MESES AGUAS EL MIRADOR (SET-BASED, IDEMPOTENTE, <2s)
-- =========================================================================================

CREATE OR ALTER PROCEDURE [AMIA].[spLimpiarHistorialDemoMirador]
    @iIdCliente INT
AS
/*
** Propósito: Elimina únicamente los datos sintéticos vchOrigenDatos = 'DEMO' sin tocar datos reales 'HANDY' ni 'NATIVO'.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @Result TABLE (bResult BIT DEFAULT(1), vchMessage VARCHAR(500) DEFAULT(''), iLiquidacionesEliminadas INT DEFAULT(0));

    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE d
        FROM [AMIA].[OpeLiquidacionDetalle] d
        INNER JOIN [AMIA].[OpeLiquidacionRuta] r ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
        WHERE r.iIdCliente = @iIdCliente AND r.vchOrigenDatos = 'DEMO';

        DELETE FROM [AMIA].[OpeLiquidacionRuta]
        WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'DEMO';
        DECLARE @iElim INT = @@ROWCOUNT;

        -- Desactivar marca de modo demo en configuración
        UPDATE [AMIA].[SyncConfiguracionConector]
        SET bModoDemoActivo = 0, dtActualizacionUTC = SYSUTCDATETIME()
        WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

        COMMIT TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage, iLiquidacionesEliminadas)
        VALUES (1, CONCAT('Datos Demo eliminados correctamente (', @iElim, ' liquidaciones). Sistema listo para Handy real.'), @iElim);
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO

CREATE OR ALTER PROCEDURE [AMIA].[spSeedHistorialDemoMirador]
    @iIdCliente        INT,
    @iMesesAtras       INT = 12,
    @bSobrescribirDemo BIT = 1
AS
/*
** Propósito: Pobla 12 meses realistas de Aguas Frescas El Mirador (Durango):
**   - 8 SKUs (Horchata, Jamaica, Limón con chía, Rompope en 500 ml y 1 L)
**   - 5 Choferes y 5 Rutas reales de Durango (Santiago Papasquiaro, Nuevo Ideal, Tepehuanes, Canatlán)
**   - 25 Clientes (Misceláneas, Restaurantes, Eventos)
**   - 365 días de clima sintético coherente + liquidaciones con estacionalidad verano/invierno,
**     picos de quincena, mermas reales, quiebres de stock y alertas de cadena de frío.
*/
BEGIN
    SET NOCOUNT ON;
    DECLARE @dtIni DATETIME2(0) = SYSUTCDATETIME();
    DECLARE @Result TABLE
    (
        bResult              BIT DEFAULT(1),
        vchMessage           VARCHAR(500) DEFAULT(''),
        iProductosCreados    INT DEFAULT(0),
        iRutasCreadas        INT DEFAULT(0),
        iClientesCreados     INT DEFAULT(0),
        iLiquidacionesCreadas INT DEFAULT(0),
        iDetallesCreados     INT DEFAULT(0)
    );

    BEGIN TRY
        IF @iMesesAtras < 1 OR @iMesesAtras > 24 SET @iMesesAtras = 12;

        BEGIN TRANSACTION;

        IF @bSobrescribirDemo = 1
        BEGIN
            DELETE d
            FROM [AMIA].[OpeLiquidacionDetalle] d
            INNER JOIN [AMIA].[OpeLiquidacionRuta] r ON r.biIdLiquidacionRuta = d.biIdLiquidacionRuta
            WHERE r.iIdCliente = @iIdCliente AND r.vchOrigenDatos = 'DEMO';

            DELETE FROM [AMIA].[OpeLiquidacionRuta]
            WHERE iIdCliente = @iIdCliente AND vchOrigenDatos = 'DEMO';
        END

        -- 1) 8 SKUs Aguas Frescas El Mirador (500 ml y 1 L)
        DECLARE @ProductosSeed TABLE (
            vchCodigoSku VARCHAR(50), nvchNombre NVARCHAR(160), vchFamiliaSabor VARCHAR(40),
            iPresentacionMl INT, bContieneBaseLactea BIT, iDiasVidaAnaquel INT,
            dcCosto DECIMAL(12,2), dcPrecio DECIMAL(12,2), iCargaBase INT
        );
        INSERT INTO @ProductosSeed VALUES
            ('MIR-HOR-500',  N'Agua de Horchata Natural 500 ml',      'HORCHATA',   500,  1, 5,  9.50, 18.00, 48),
            ('MIR-HOR-1000', N'Agua de Horchata Natural 1 L',         'HORCHATA',   1000, 1, 5, 16.00, 32.00, 36),
            ('MIR-JAM-500',  N'Agua de Jamaica Natural 500 ml',       'JAMAICA',    500,  0, 8,  7.50, 16.00, 44),
            ('MIR-JAM-1000', N'Agua de Jamaica Natural 1 L',          'JAMAICA',    1000, 0, 8, 13.00, 28.00, 32),
            ('MIR-LIM-500',  N'Agua de Limón con Chía 500 ml',        'LIMON_CHIA', 500,  0, 6,  8.00, 17.00, 40),
            ('MIR-LIM-1000', N'Agua de Limón con Chía 1 L',           'LIMON_CHIA', 1000, 0, 6, 14.00, 30.00, 28),
            ('MIR-ROM-500',  N'Agua de Rompope Artesanal 500 ml',     'ROMPOPE',    500,  1, 5, 11.50, 22.00, 24),
            ('MIR-ROM-1000', N'Agua de Rompope Artesanal 1 L',        'ROMPOPE',    1000, 1, 5, 19.50, 38.00, 20);

        INSERT INTO [AMIA].[CatProductos] (iIdCliente, vchCodigoSku, vchCodigoBarras, nvchNombre, vchFamiliaSabor, iPresentacionMl, bContieneBaseLactea, iDiasVidaAnaquel, dcCostoProduccionEst, dcPrecioBaseVenta, bActivo)
        SELECT @iIdCliente, s.vchCodigoSku, CONCAT('750900', RIGHT(CONCAT('0000', ROW_NUMBER() OVER (ORDER BY s.vchCodigoSku)), 4)),
               s.nvchNombre, s.vchFamiliaSabor, s.iPresentacionMl, s.bContieneBaseLactea, s.iDiasVidaAnaquel, s.dcCosto, s.dcPrecio, 1
        FROM @ProductosSeed s
        WHERE NOT EXISTS (SELECT 1 FROM [AMIA].[CatProductos] p WHERE p.iIdCliente = @iIdCliente AND p.vchCodigoSku = s.vchCodigoSku);

        -- 2) 5 Choferes y 5 Rutas de Durango
        DECLARE @ChoferesSeed TABLE (vchEmail VARCHAR(150), nvchNombre NVARCHAR(150), vchTel VARCHAR(30), vchZona VARCHAR(60), nvchRuta NVARCHAR(140), nvchMun NVARCHAR(100), dcLat DECIMAL(9,6), dcLon DECIMAL(9,6));
        INSERT INTO @ChoferesSeed VALUES
            ('carlos.mendoza@demo.mirador.mx',  N'Carlos Mendoza Rivera',   '6741001001', 'DEMO-SP-CENTRO', N'Santiago Papasquiaro Centro & Mercado',    N'Santiago Papasquiaro', 25.043900, -105.419200),
            ('luis.corral@demo.mirador.mx',     N'Luis Ángel Corral Díaz',  '6741001002', 'DEMO-SP-PERIF',  N'Santiago Papasquiaro Periferia & Escuelas',N'Santiago Papasquiaro', 25.052100, -105.405800),
            ('javier.quinones@demo.mirador.mx', N'Javier Quiñones Soto',    '6771001003', 'DEMO-NI-CORR',   N'Nuevo Ideal — Corredor Comercial',         N'Nuevo Ideal',          24.885600, -105.075300),
            ('miguel.nevarez@demo.mirador.mx',  N'Miguel Ángel Nevárez',    '6741001004', 'DEMO-TEP-SIER',  N'Tepehuanes & Sierra Alta',                 N'Tepehuanes',           25.339700, -105.724400),
            ('roberto.herrera@demo.mirador.mx', N'Roberto Herrera Castro',  '6771001005', 'DEMO-CAN-DGO',   N'Canatlán — Durango Norte',                 N'Canatlán',             24.525600, -104.776400);

        INSERT INTO [AMIA].[CatChoferes] (iIdCliente, nvchNombreCompleto, vchEmail, vchTelefonoWhatsApp, vchRolOperativo, bActivo)
        SELECT @iIdCliente, c.nvchNombre, c.vchEmail, c.vchTel, 'REPARTIDOR', 1
        FROM @ChoferesSeed c
        WHERE NOT EXISTS (SELECT 1 FROM [AMIA].[CatChoferes] ch WHERE ch.iIdCliente = @iIdCliente AND ch.vchEmail = c.vchEmail);

        INSERT INTO [AMIA].[CatRutas] (iIdCliente, vchCodigoZonaHandy, nvchNombreRuta, nvchMunicipioBase, dcLatitudClima, dcLongitudClima, iIdChoferTitular, bActivo)
        SELECT @iIdCliente, c.vchZona, c.nvchRuta, c.nvchMun, c.dcLat, c.dcLon, ch.iIdChofer, 1
        FROM @ChoferesSeed c
        INNER JOIN [AMIA].[CatChoferes] ch ON ch.iIdCliente = @iIdCliente AND ch.vchEmail = c.vchEmail
        WHERE NOT EXISTS (SELECT 1 FROM [AMIA].[CatRutas] r WHERE r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy = c.vchZona);

        -- 3) 25 Clientes en Ruta (5 por ruta)
        ;WITH Nums AS (SELECT 1 AS n UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5)
        INSERT INTO [AMIA].[CatClientesRuta] (iIdCliente, vchCodigoCliente, nvchNombreNegocio, vchCanalComercial, nvchMunicipio, dcLatitud, dcLongitud, iIdRutaAsignada, bTieneRefrigeradorPropio, bActivo)
        SELECT
            @iIdCliente,
            CONCAT(r.vchCodigoZonaHandy, '-C', n.n),
            CASE n.n
                WHEN 1 THEN CONCAT(N'Abarrotes La Esperanza — ', r.nvchMunicipioBase)
                WHEN 2 THEN CONCAT(N'Miscelánea El Crucero — ', r.nvchMunicipioBase)
                WHEN 3 THEN CONCAT(N'Restaurante Los Portales — ', r.nvchMunicipioBase)
                WHEN 4 THEN CONCAT(N'Lonchería La Sierra — ', r.nvchMunicipioBase)
                ELSE        CONCAT(N'Salón & Eventos Mirador — ', r.nvchMunicipioBase)
            END,
            CASE WHEN n.n IN (1, 2) THEN 'MISCELANEA' WHEN n.n IN (3, 4) THEN 'RESTAURANTE' ELSE 'EVENTO' END,
            r.nvchMunicipioBase,
            r.dcLatitudClima + (n.n * 0.0015),
            r.dcLongitudClima - (n.n * 0.0012),
            r.iIdRuta,
            CASE WHEN n.n = 2 THEN 0 ELSE 1 END,
            1
        FROM [AMIA].[CatRutas] r
        CROSS JOIN Nums n
        WHERE r.iIdCliente = @iIdCliente
          AND r.vchCodigoZonaHandy LIKE 'DEMO-%'
          AND NOT EXISTS (
              SELECT 1 FROM [AMIA].[CatClientesRuta] cr
              WHERE cr.iIdCliente = @iIdCliente AND cr.vchCodigoCliente = CONCAT(r.vchCodigoZonaHandy, '-C', n.n)
          );

        -- 4) Calendario de 12 meses (Lunes a Sábado; excluye domingos)
        DECLARE @dtFin DATE = CAST(DATEADD(DAY, -1, GETDATE()) AS DATE);
        DECLARE @dtInicio DATE = DATEADD(MONTH, -@iMesesAtras, @dtFin);

        ;WITH E1(N) AS (SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1 UNION ALL SELECT 1),
              E2(N) AS (SELECT 1 FROM E1 a CROSS JOIN E1 b),
              E3(N) AS (SELECT 1 FROM E2 a CROSS JOIN E1 b),
              Fechas AS (
                  SELECT DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, @dtInicio) AS dtFecha
                  FROM E3
              )
        SELECT dtFecha,
               MONTH(dtFecha) AS iMes,
               DAY(dtFecha)   AS iDia,
               DATEPART(WEEKDAY, dtFecha) AS iDiaSem,
               -- Temperatura máxima estacional Durango (calor May-Jul ~33C, frío Dic-Ene ~13C)
               CAST(CASE
                   WHEN MONTH(dtFecha) IN (5, 6, 7) THEN 31.0 + (ABS(CHECKSUM(dtFecha)) % 6)
                   WHEN MONTH(dtFecha) IN (4, 8, 9) THEN 26.0 + (ABS(CHECKSUM(dtFecha)) % 6)
                   WHEN MONTH(dtFecha) IN (3, 10)   THEN 22.0 + (ABS(CHECKSUM(dtFecha)) % 5)
                   ELSE 12.0 + (ABS(CHECKSUM(dtFecha)) % 7)
               END AS DECIMAL(5,2)) AS dcTempMax
        INTO #CalendarioDemo
        FROM Fechas
        WHERE dtFecha <= @dtFin
          AND ((DATEDIFF(DAY, '19000107', dtFecha) % 7) <> 0); -- Excluir domingo independientemente de DATEFIRST

        -- 4.1 Sembrar clima sintético en OpeClimaPronostico para los municipios de Durango
        MERGE [AMIA].[OpeClimaPronostico] AS T
        USING (
            SELECT DISTINCT r.nvchMunicipioBase AS nvchMunicipioZona, c.dtFecha AS dtFechaPronostico,
                   c.dcTempMax AS dcTempMaxC,
                   CAST(c.dcTempMax - 12.0 AS DECIMAL(5,2)) AS dcTempMinC,
                   CASE WHEN c.iMes IN (7, 8, 9) AND (c.iDia % 3 = 0) THEN 65 ELSE 10 END AS iProbabilidadLluviaPct,
                   CASE
                       WHEN c.dcTempMax >= 31.0 THEN 'CALOR_ALTO'
                       WHEN c.iMes IN (7, 8, 9) AND (c.iDia % 3 = 0) THEN 'LLUVIA'
                       WHEN c.dcTempMax <= 16.0 THEN 'FRENTE_FRIO'
                       ELSE 'TEMPLADO'
                   END AS vchCondicionClima
            FROM #CalendarioDemo c
            CROSS JOIN (SELECT DISTINCT nvchMunicipioBase FROM [AMIA].[CatRutas] WHERE iIdCliente = @iIdCliente AND vchCodigoZonaHandy LIKE 'DEMO-%') r
        ) AS S
           ON T.nvchMunicipioZona = S.nvchMunicipioZona AND T.dtFechaPronostico = S.dtFechaPronostico
        WHEN NOT MATCHED THEN
            INSERT (nvchMunicipioZona, dtFechaPronostico, dcTempMaxC, dcTempMinC, iProbabilidadLluviaPct, vchCondicionClima)
            VALUES (S.nvchMunicipioZona, S.dtFechaPronostico, S.dcTempMaxC, S.dcTempMinC, S.iProbabilidadLluviaPct, S.vchCondicionClima);

        -- 5) Generar Cabeceras de Liquidación (5 rutas x ~312 días hábiles = ~1,560 liquidaciones)
        INSERT INTO [AMIA].[OpeLiquidacionRuta]
        (
            iIdCliente, biIdHandyRoute, vchOrigenDatos, iIdRuta, iIdChofer,
            dtFechaOperativaLocal, dtAperturaUTC, dtCierreUTC, vchEstatusRuta,
            dcTotalVentaBruta, dcTotalDevolucionSana, dcTotalMermaCosto, vchHashPayload, dtSincronizacionUTC
        )
        SELECT
            @iIdCliente,
            NULL,
            'DEMO',
            r.iIdRuta,
            r.iIdChoferTitular,
            c.dtFecha,
            DATEADD(HOUR, 12, CAST(c.dtFecha AS DATETIME2(0))), -- 06:00 AM Durango = 12:00 UTC
            CASE WHEN c.dtFecha = @dtFin AND r.vchCodigoZonaHandy IN ('DEMO-TEP-SIER', 'DEMO-CAN-DGO')
                 THEN NULL
                 ELSE DATEADD(HOUR, 23, CAST(c.dtFecha AS DATETIME2(0))) END,
            CASE WHEN c.dtFecha = @dtFin AND r.vchCodigoZonaHandy IN ('DEMO-TEP-SIER', 'DEMO-CAN-DGO')
                 THEN 'ABIERTA' ELSE 'CERRADA' END,
            0, 0, 0,
            CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT('DEMO|', @iIdCliente, '|', r.iIdRuta, '|', CONVERT(VARCHAR(10), c.dtFecha, 120))), 2),
            SYSUTCDATETIME()
        FROM #CalendarioDemo c
        INNER JOIN [AMIA].[CatRutas] r ON r.iIdCliente = @iIdCliente AND r.vchCodigoZonaHandy LIKE 'DEMO-%';

        DECLARE @iLiqCreadas INT = @@ROWCOUNT;

        -- 6) Generar Detalles por Sabor con estacionalidad real, quincenas, mermas y alertas
        ;WITH BaseCalc AS (
            SELECT
                lr.biIdLiquidacionRuta,
                p.iIdProducto,
                p.vchFamiliaSabor,
                p.bContieneBaseLactea,
                p.dcCostoProduccionEst,
                p.dcPrecioBaseVenta,
                cal.dcTempMax,
                ps.iCargaBase,
                -- Factor demanda estacional + quincena + variación determinista por ruta/fecha
                CAST(
                    ps.iCargaBase
                    * CASE
                        WHEN p.vchFamiliaSabor IN ('JAMAICA', 'LIMON_CHIA') AND cal.dcTempMax >= 30.0 THEN 1.32
                        WHEN p.vchFamiliaSabor IN ('JAMAICA', 'LIMON_CHIA') AND cal.dcTempMax <= 17.0 THEN 0.66
                        WHEN p.vchFamiliaSabor = 'ROMPOPE' AND cal.iMes IN (11, 12, 1) THEN 1.38
                        WHEN p.vchFamiliaSabor = 'HORCHATA' AND cal.dcTempMax >= 30.0 THEN 1.15
                        ELSE 1.00
                      END
                    * CASE WHEN cal.iDia IN (14, 15, 16, 29, 30, 31) THEN 1.18 ELSE 1.00 END
                    * (0.88 + ((ABS(CHECKSUM(lr.biIdLiquidacionRuta, p.iIdProducto)) % 25) / 100.0))
                AS INT) AS iDemandaReal,
                -- Carga habitual histórica (tiende a sobre-cargar en invierno y quedar corta en olas de calor)
                CAST(ps.iCargaBase * (0.95 + ((ABS(CHECKSUM(lr.iIdRuta, p.iIdProducto, cal.iMes)) % 15) / 100.0)) AS INT) AS iCargada
            FROM [AMIA].[OpeLiquidacionRuta] lr
            INNER JOIN #CalendarioDemo cal ON cal.dtFecha = lr.dtFechaOperativaLocal
            INNER JOIN [AMIA].[CatProductos] p ON p.iIdCliente = @iIdCliente AND p.vchCodigoSku LIKE 'MIR-%'
            INNER JOIN @ProductosSeed ps ON ps.vchCodigoSku = p.vchCodigoSku
            WHERE lr.iIdCliente = @iIdCliente AND lr.vchOrigenDatos = 'DEMO'
        ),
        Movimientos AS (
            SELECT
                biIdLiquidacionRuta,
                iIdProducto,
                bContieneBaseLactea,
                dcCostoProduccionEst,
                dcPrecioBaseVenta,
                dcTempMax,
                CAST(iCargada AS DECIMAL(12,2)) AS dcCargada,
                CAST(CASE WHEN iDemandaReal >= iCargada THEN iCargada ELSE iDemandaReal END AS DECIMAL(12,2)) AS dcVendida,
                CASE WHEN iDemandaReal > iCargada + 2 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END AS bQuiebre,
                CAST(CASE WHEN iCargada > iDemandaReal THEN iCargada - iDemandaReal ELSE 0 END AS DECIMAL(12,2)) AS dcSobrante
            FROM BaseCalc
        )
        INSERT INTO [AMIA].[OpeLiquidacionDetalle]
        (
            biIdLiquidacionRuta, iIdProducto, dcCantidadCargada, dcCantidadVendida,
            dcCantidadDevueltaAlmacen, dcCantidadMermaDeclarada, dcMontoVenta,
            dcMontoMermaCosto, bQuiebreStockTemprano, bAlertaRiesgoCadenaFrio
        )
        SELECT
            m.biIdLiquidacionRuta,
            m.iIdProducto,
            m.dcCargada,
            m.dcVendida,
            -- Sobrante sano que vuelve a cámara fría vs merma (mayor merma en lácteos con calor >30C)
            CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 THEN FLOOR(m.dcSobrante * 0.25) ELSE FLOOR(m.dcSobrante * 0.55) END,
            CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 THEN CEILING(m.dcSobrante * 0.75) ELSE CEILING(m.dcSobrante * 0.45) END,
            m.dcVendida * m.dcPrecioBaseVenta,
            (CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 THEN CEILING(m.dcSobrante * 0.75) ELSE CEILING(m.dcSobrante * 0.45) END) * m.dcCostoProduccionEst,
            m.bQuiebre,
            CASE WHEN m.bContieneBaseLactea = 1 AND m.dcTempMax >= 30.0 AND m.dcSobrante > 0 THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END
        FROM Movimientos m;

        DECLARE @iDetCreados INT = @@ROWCOUNT;

        -- 7) Recalcular totales en cabecera OpeLiquidacionRuta
        UPDATE lr
        SET dcTotalVentaBruta     = agg.SumVenta,
            dcTotalDevolucionSana = agg.SumDevSana,
            dcTotalMermaCosto     = agg.SumMermaCosto
        FROM [AMIA].[OpeLiquidacionRuta] lr
        INNER JOIN (
            SELECT d.biIdLiquidacionRuta,
                   SUM(d.dcMontoVenta) AS SumVenta,
                   SUM(d.dcCantidadDevueltaAlmacen * p.dcCostoProduccionEst) AS SumDevSana,
                   SUM(d.dcMontoMermaCosto) AS SumMermaCosto
            FROM [AMIA].[OpeLiquidacionDetalle] d
            INNER JOIN [AMIA].[CatProductos] p ON p.iIdProducto = d.iIdProducto
            GROUP BY d.biIdLiquidacionRuta
        ) agg ON agg.biIdLiquidacionRuta = lr.biIdLiquidacionRuta
        WHERE lr.iIdCliente = @iIdCliente AND lr.vchOrigenDatos = 'DEMO';

        -- 8) Marcar Modo Demo activo y registrar bitácora de auditoría
        UPDATE [AMIA].[SyncConfiguracionConector]
        SET bModoDemoActivo = 1, dtActualizacionUTC = SYSUTCDATETIME()
        WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

        UPDATE [AMIA].[SyncEstadoConector]
        SET dtUltimaMarcaAguaUTC = SYSUTCDATETIME(),
            vchUltimoEstatus     = 'DEMO_CARGADO',
            dtUltimaEjecucionUTC = SYSUTCDATETIME(),
            nvchUltimoMensaje    = CONCAT(N'Simulación 12 meses activa (', @iLiqCreadas, N' liquidaciones, ', @iDetCreados, N' líneas de sabor).')
        WHERE iIdCliente = @iIdCliente AND vchProveedor = 'HANDY_V2';

        INSERT INTO [AMIA].[SyncBitacoraLote]
        (
            iIdCliente, vchEntidad, vchOrigenEjecucion, dtInicioUTC, dtFinUTC,
            iRegistrosRecibidos, iRegistrosUpsert, iRegistrosOmitidosHash,
            iReintentosRateLimit429, iDuracionMs, bExito, nvchDetalleError
        )
        VALUES
        (
            @iIdCliente, 'DEMO_12_MESES', 'DEMO', @dtIni, SYSUTCDATETIME(),
            @iDetCreados, @iLiqCreadas, 0, 0,
            DATEDIFF(MILLISECOND, @dtIni, SYSUTCDATETIME()), 1, NULL
        );

        DROP TABLE #CalendarioDemo;
        COMMIT TRANSACTION;

        INSERT INTO @Result (bResult, vchMessage, iProductosCreados, iRutasCreadas, iClientesCreados, iLiquidacionesCreadas, iDetallesCreados)
        VALUES (
            1,
            CONCAT('Historial Demo Aguas El Mirador (', @iMesesAtras, ' meses) cargado con éxito: ', @iLiqCreadas, ' liquidaciones y ', @iDetCreados, ' registros de venta/merma.'),
            8, 5, 25, @iLiqCreadas, @iDetCreados
        );
    END TRY
    BEGIN CATCH
        IF OBJECT_ID('tempdb..#CalendarioDemo') IS NOT NULL DROP TABLE #CalendarioDemo;
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO @Result (bResult, vchMessage) VALUES (0, CONCAT(ERROR_PROCEDURE(), ': ', ERROR_MESSAGE()));
    END CATCH;

    SELECT * FROM @Result;
END
GO
```

---

## 4. Contratos en Capa `.Share` (`Objects` y `DtoModels`)

Todos los modelos viven en `AguasMirador.Share` siguiendo la convención exacta de `PlantillaPWA` (`Objects/<Modulo>/` para modelos de lectura/dominio y `DtoModels/<Modulo>/` para payloads de petición `POST`).

### 4.1 `AuthModule`

| Ruta en `AguasMirador.Share` | Clase | Propiedades Clave |
| :--- | :--- | :--- |
| `Objects/AuthModule/UsuarioSesion.cs` | `UsuarioSesion` | `iIdUsuario`, `iIdCliente`, `vchNombre`, `vchEmail`, `vchRol`, `vchNombreComercial`, `bDebeCambiarPassword`, `vchTokenJwt`, `dtExpiracionUTC` |
| `Objects/AuthModule/ClienteResumen.cs` | `ClienteResumen` | `iIdCliente`, `vchNombreComercial`, `vchZonaHoraria`, `bUsaConectorHandy`, `bActivo` |
| `DtoModels/AuthModule/DtoLogin.cs` | `DtoLogin` | `vchEmail`, `vchPassword` |
| `DtoModels/AuthModule/DtoCambiarPassword.cs` | `DtoCambiarPassword` | `vchPasswordActual`, `vchPasswordNuevo` |
| `DtoModels/AuthModule/DtoGetClientes.cs` | `DtoGetClientes` | `bSoloActivos` (default `true`) |

### 4.2 `HandySyncModule`

| Ruta en `AguasMirador.Share` | Clase | Propiedades Clave |
| :--- | :--- | :--- |
| `Objects/HandySyncModule/ConfiguracionHandy.cs` | `ConfiguracionHandy` | `iIdSyncConfiguracion`, `iIdCliente`, `vchNombreComercial`, `vchProveedor`, `vchBaseUrlHandy`, `vchTokenMask`, `bTieneTokenConfigurado`, `bSyncAutomaticoActivo`, `iIntervaloMinutos`, `iVentanaDiasDeslizante`, `iMaxReqPorMinuto`, `bModoDemoActivo`, `bConexionValidada`, `dtUltimaPruebaConexionUTC`, `iUltimoRateLimitRestante`, `nvchUltimoMensajePrueba`, `dtActualizacionUTC` *(nota: jamás expone `nvchApiTokenCifrado`)* |
| `Objects/HandySyncModule/EstadoEntidadSync.cs` | `EstadoEntidadSync` | `iIdSyncEstado`, `iIdCliente`, `vchProveedor`, `vchEntidad`, `dtUltimaMarcaAguaUTC`, `iUltimaPaginaProcesada`, `vchUltimoEstatus`, `dtUltimaEjecucionUTC`, `nvchUltimoMensaje` |
| `Objects/HandySyncModule/BitacoraSyncLote.cs` | `BitacoraSyncLote` | `biIdSyncLote`, `iIdCliente`, `vchEntidad`, `vchOrigenEjecucion`, `dtInicioUTC`, `dtFinUTC`, `iRegistrosRecibidos`, `iRegistrosUpsert`, `iRegistrosOmitidosHash`, `iReintentosRateLimit429`, `iDuracionMs`, `bExito`, `nvchDetalleError` |
| `Objects/HandySyncModule/ResumenOperativoSync.cs` | `ResumenOperativoSync` | `iTotalChoferes`, `iTotalProductos`, `iTotalRutas`, `iTotalClientesRuta`, `iTotalLiquidaciones`, `iLiquidacionesDemo`, `iLiquidacionesHandy`, `iRutasAbiertasAlerta`, `dcVentaBrutaAcumulada`, `dcMermaCostoAcumulada`, `dtPrimeraFechaDatos`, `dtUltimaFechaDatos`, `iAlertasCadenaFrio`, `iEventosQuiebreStock` |
| `Objects/HandySyncModule/EstadoSyncCompleto.cs` | `EstadoSyncCompleto` | `Configuracion` (`ConfiguracionHandy`), `Entidades` (`List<EstadoEntidadSync>`), `UltimosLotes` (`List<BitacoraSyncLote>`), `ResumenOperativo` (`ResumenOperativoSync`), `bSincronizacionEnCurso` |
| `Objects/HandySyncModule/ResultadoPruebaHandy.cs` | `ResultadoPruebaHandy` | `bConexionExitosa`, `iCodigoHttp`, `iLatenciaMs`, `iRateLimitRemaining`, `vchRateLimitReset`, `vchMensaje` |
| `Objects/HandySyncModule/ResultadoSyncManual.cs` | `ResultadoSyncManual` | `bEjecutado`, `iTotalRecibidos`, `iTotalUpsert`, `iTotalOmitidosHash`, `iTotalReintentos429`, `iDuracionTotalMs`, `vchResumen`, `DetalleEntidades` (`List<BitacoraSyncLote>`) |
| `Objects/HandySyncModule/ResultadoCargaDemo.cs` | `ResultadoCargaDemo` | `iProductosCreados`, `iRutasCreadas`, `iClientesCreados`, `iLiquidacionesCreadas`, `iDetallesCreados`, `vchMensaje` |
| `DtoModels/HandySyncModule/DtoGetEstadoSync.cs` | `DtoGetEstadoSync` | `iIdCliente` *(opcional; solo respetado si el JWT tiene rol `SuperAdmin`)*, `iTopBitacora` (default `30`), `vchFiltroEntidad` |
| `DtoModels/HandySyncModule/DtoGuardarConfiguracionHandy.cs` | `DtoGuardarConfiguracionHandy` | `iIdCliente`, `vchBaseUrlHandy`, `vchApiTokenPlano` *(opcional: si viene vacío con `bConservarTokenActual = true`, no pisa el secreto)*, `bConservarTokenActual`, `bSyncAutomaticoActivo`, `iIntervaloMinutos`, `iVentanaDiasDeslizante`, `iMaxReqPorMinuto` |
| `DtoModels/HandySyncModule/DtoEjecutarSyncManual.cs` | `DtoEjecutarSyncManual` | `iIdCliente`, `vchEntidadObjetivo` (`"ALL"` \| `"USER"` \| `"PRODUCT"` \| `"CUSTOMER"` \| `"ROUTE_CLOSED"` \| `"ROUTE_OPEN"`), `iDiasVentanaOverride` (`int?`, default usa la configuración de 7 días) |
| `DtoModels/HandySyncModule/DtoProbarConexionHandy.cs` | `DtoProbarConexionHandy` | `iIdCliente`, `vchBaseUrlHandy`, `vchApiTokenPlanoTemporal` *(permite probar un token recién pegado antes de guardarlo, o probar el token ya guardado si viene vacío)* |
| `DtoModels/HandySyncModule/DtoCargarHistorialDemo.cs` | `DtoCargarHistorialDemo` | `iIdCliente`, `iMesesAtras` (default `12`), `bSobrescribirDemo` (default `true`) |

---

## 5. Capa `.API` (Infrastructure Repository, Domain, Mapper, Worker y Controllers `Post*`)

### 5.1 Paquetes NuGet y Configuración en `AguasMirador.API`

- Agregar `Microsoft.AspNetCore.Authentication.JwtBearer` (`10.x` alineado con `net10.0`).
- Usar `Microsoft.AspNetCore.DataProtection` (incluido en `Microsoft.AspNetCore.App`) con `PersistKeysToFileSystem(...)` configurable en `appsettings.json` (`Security:DataProtectionKeysPath`).
- Usar `System.Threading.RateLimiting` (incluido en .NET 10) para el `TokenBucketRateLimiter` sin dependencias externas innecesarias.
- En [AguasMirador.API/appsettings.json](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.API/appsettings.json): añadir secciones `Jwt` (`Issuer`, `Audience`, `SigningKey` cargable vía User Secrets / Env en prod, `ExpirationMinutes: 720`), `HandyWorker` (`Enabled: true`, `PollingIntervalSeconds: 60`, `DefaultBaseUrl: "https://hub.handy.la/api/v2"`, `HttpTimeoutSeconds: 45`).

### 5.2 Capa Infrastructure (`EngramaLevels/Infrastructure/`)

Regla inviolable: **toda llamada a `IDapperManagerHelper` pasa explícitamente `shema: "AMIA"`** (nunca `"dbo"`).

| Archivo | Responsabilidad y Helper Engrama |
| :--- | :--- |
| `Entity/Auth/spGetUsuarioPorEmail.cs`, `spActualizarLoginUsuario.cs`, `spGetClientesActivos.cs` | Contratos `SpRequest` / `DbResult` 1:1 con SQL. |
| `Entity/HandySync/DTChoferHandy.cs`, `DTProductoHandy.cs`, `DTClienteRutaHandy.cs`, `DTLiquidacionDetalleHandy.cs` | Espejo columna-a-columna y en el mismo orden exacto que los `CREATE TYPE [AMIA].[DT*]`. |
| `Entity/HandySync/spGetConfiguracionHandy.cs`, `spGetEstadoSyncCliente.cs`, `spSaveConfiguracionHandy.cs`, `spActualizarResultadoPruebaHandy.cs`, `spGetClientesSyncAutomatico.cs`, `spActualizarEstadoEntidadSync.cs`, `spRegistrarBitacoraSync.cs`, `spGetBitacoraSync.cs`, `spGetResumenOperativoSync.cs` | Entidades escalares (`GetAsync` / `GetAllAsync` con `shema: "AMIA"`). |
| `Entity/HandySync/spUpsertChoferesHandy.cs`, `spUpsertProductosHandy.cs`, `spUpsertClientesRutaHandy.cs`, `spSaveLiquidacionRutaHandy.cs` | Entidades TVP (`GetWithListAsync` con `shema: "AMIA"`, asignando siempre colecciones no nulas). |
| `Entity/HandySync/spSeedHistorialDemoMirador.cs`, `spLimpiarHistorialDemoMirador.cs` | Entidades para carga/limpieza set-based del historial Demo 12 meses (`GetAsync` con `shema: "AMIA"`). |
| `Interfaces/IAuthRepository.cs` + `Repository/AuthRepository.cs` | Inyecta exclusivamente `IDapperManagerHelper`. |
| `Interfaces/IHandySyncRepository.cs` + `Repository/HandySyncRepository.cs` | Inyecta exclusivamente `IDapperManagerHelper`. Helper privado `const string Schema = "AMIA";`. |

### 5.3 Servicios Técnicos de Infraestructura (`Services/Security/` y `Services/Handy/`)

1. **`ITokenCryptoService` / `DataProtectionTokenCryptoService`**:
   - Envuelve `IDataProtectionProvider.CreateProtector("AguasMirador.HandyToken.v1")`.
   - Métodos: `Protect(string plainToken)`, `Unprotect(string cipherToken)`, `Mask(string plainToken)` → `"••••••••" + last4`.
2. **`IPasswordHashService` / `AspNetPasswordHashService`**:
   - Usa `PasswordHasher<object>` (PBKDF2-HMAC-SHA256).
   - Detecta prefijo `SHA256_INIT:` de la semilla SQL, valida contra `SHA256("AMIA_INIT_SALT_2026|" + plainPassword)` en tiempo constante (`CryptographicOperations.FixedTimeEquals`) y devuelve `(IsValid: true, NeedsRehash: true)` para migración automática a PBKDF2.
3. **`IJwtTokenService` / `JwtTokenService`**:
   - Emite JWT HMAC-SHA256 con claims `sub` (`iIdUsuario`), `email`, `name`, `role` (`SuperAdmin`/`AdminCliente`/`Operativo`), `iIdCliente`, `vchNombreComercial`.
4. **`IHandyV2ApiClient` / `HandyV2ApiClient`** (registrado con `AddHttpClient<IHandyV2ApiClient, HandyV2ApiClient>`):
   - Implementa `TokenBucketRateLimiter` preventivo (configurable hasta `300 req/min` por defecto) + `SemaphoreSlim` de enfriamiento si `X-RateLimit-Remaining <= 10`.
   - Reintentos exponenciales con jitter ante `HTTP 429` (respetando `Retry-After` / `X-RateLimit-Reset`) y `5xx` (máx. 4 reintentos), devolviendo en cada llamada un `HandyApiCallMetrics { PagesFetched, Retry429Count, RateLimitRemaining }`.
   - Métodos tipados contra `https://hub.handy.la/api/v2`:
     - `TestConnectionAsync(baseUrl, bearerToken, ct)` → `GET /user?max=1`
     - `GetUsersPagedAsync(baseUrl, bearerToken, ct)` → `GET /user?enabled=true&page={p}&max=100`
     - `GetProductsPagedAsync(baseUrl, bearerToken, ct)` → `GET /product?enabled=true&page={p}&max=100`
     - `GetCustomersPagedAsync(baseUrl, bearerToken, ct)` → `GET /customer?enabled=true&page={p}&max=100`
     - `GetClosedRoutesWindowAsync(baseUrl, bearerToken, startUtc, endUtc, ct)` → `GET /route?includeSalesOrders=true&filterWithDate=dateClosed&start={iso}&end={iso}&page={p}&max=50`
     - `GetOpenRoutesAsync(baseUrl, bearerToken, ct)` → `GET /route?includeSalesOrders=false&status=OPEN&page={p}&max=50`
   - **Cálculo de Hash Idempotente (`ComputeRoutePayloadHash`)**: serializa canónicamente (`routeId`, `dateClosed`, `status`, `salesOrders` y `returnOrders` ordenados por `id` y `productId`) y aplica `SHA256.HashData` → `Convert.ToHexString(...)` (64 chars uppercase exacto para `CHAR(64)`).
   - **Clasificador Automático de Sabores (`HandyProductClassifier`)**: extrae `vchFamiliaSabor`, `iPresentacionMl` (`500` o `1000`), `bContieneBaseLactea` (`HORCHATA`/`ROMPOPE` → `true`) y `iDiasVidaAnaquel` (`5` lácteo, `6` limón/chía, `8` jamaica/frutal).
5. **`IHandySyncOrchestrator` / `HandySyncOrchestrator`**:
   - Orquesta las 5 entidades en orden referencial (`USER` → `PRODUCT` → `CUSTOMER` → `ROUTE_CLOSED` → `ROUTE_OPEN`).
   - Aplica **ventana deslizante de 7 días** (`start = (dtUltimaMarcaAguaUTC ?? DateTime.UtcNow.AddDays(-30)).AddDays(-iVentanaDiasDeslizante)`), fragmentando en bloques de 7 días si la brecha es mayor para respetar los límites de Handy.
   - Protege por cliente con `ConcurrentDictionary<int, SemaphoreSlim>` (single-flight) y expone `IsRunning(int iIdCliente)` para reflejarlo en el monitor PWA.
   - Registra inicio/fin, duración ms, recibidos, upserts, omitidos por hash y reintentos 429 en `[AMIA].[SyncBitacoraLote]` y actualiza `[AMIA].[SyncEstadoConector]`.
6. **`HandyV2SyncHostedService : BackgroundService`**:
   - Ejecuta un `PeriodicTimer(TimeSpan.FromSeconds(60))`.
   - En cada tick crea un `AsyncServiceScope`, consulta `spGetClientesSyncAutomatico` y dispara `orchestrator.ExecuteSyncForClientAsync(cli.iIdCliente, "ALL", "WORKER", ct)` únicamente para los tenants cuyo tiempo transcurrido desde `dtUltimaEjecucionGlobalUTC` sea `>= iIntervaloMinutos`.
   - Aislado por `try/catch` por cliente para que un token vencido de un tenant jamás detenga el worker ni afecte a los demás clientes SaaS.

### 5.4 Capa Domain (`EngramaLevels/Domain/`)

- **`IAuthDomain` / `AuthDomain`**:
  - `Login(DtoLogin)` → consulta `spGetUsuarioPorEmail`, valida `bActivo`, verifica hash con `IPasswordHashService`, si `NeedsRehash` actualiza a PBKDF2 vía `spActualizarLoginUsuario`, emite JWT y retorna `Response<UsuarioSesion>`.
  - `CambiarPassword(int iIdUsuario, string vchEmail, DtoCambiarPassword)` → valida clave actual, guarda nuevo hash PBKDF2 y limpia `bDebeCambiarPassword = 0`.
  - `GetClientesActivos()` → retorna `Response<IEnumerable<ClienteResumen>>`.
- **`IHandySyncDomain` / `HandySyncDomain`**:
  - `GetEstadoSync(int iIdClienteEfectivo, DtoGetEstadoSync)` → agrega configuración (sin token cifrado!), estado de las 5 entidades, bitácora, resumen operativo y bandera `orchestrator.IsRunning(iIdClienteEfectivo)`.
  - `GuardarConfiguracionHandy(int iIdClienteEfectivo, DtoGuardarConfiguracionHandy)` → valida URL HTTPS de Handy, cifra `vchApiTokenPlano` con `ITokenCryptoService` si no se conserva el actual, llama `spSaveConfiguracionHandy` y retorna `Response<ConfiguracionHandy>`.
  - `ProbarConexionHandy(int iIdClienteEfectivo, DtoProbarConexionHandy)` → resuelve token temporal o descifra token guardado, llama `IHandyV2ApiClient.TestConnectionAsync`, persiste resultado con `spActualizarResultadoPruebaHandy` y retorna `Response<ResultadoPruebaHandy>`.
  - `EjecutarSyncManual(int iIdClienteEfectivo, DtoEjecutarSyncManual)` → valida existencia de token cifrado, delega en `IHandySyncOrchestrator.ExecuteSyncForClientAsync(..., origen: "MANUAL")` y retorna `Response<ResultadoSyncManual>`.
  - `CargarHistorialDemo(int iIdClienteEfectivo, DtoCargarHistorialDemo)` → invoca `spSeedHistorialDemoMirador` y retorna `Response<ResultadoCargaDemo>`.
  - `LimpiarHistorialDemo(int iIdClienteEfectivo)` → invoca `spLimpiarHistorialDemoMirador` y retorna `Response<ResultadoCargaDemo>`.

### 5.5 Capa Controllers (`Controllers/`) — Convención Estricta `[HttpPost("Post...")]`

> **Regla de Seguridad Multi-Tenant:** Todos los controladores administrativos llevan `[Authorize]`. El helper privado `ResolveClienteId(int? requestedId)` devuelve el `iIdCliente` del claim JWT para `AdminCliente`/`Operativo`, y solo permite cambiar de `iIdCliente` al rol `SuperAdmin`.

| Controlador | Ruta Exacta (`POST`) | Auth / Roles | DTO Body | Respuesta |
| :--- | :--- | :--- | :--- | :--- |
| `AuthController` | `POST api/Auth/PostLogin` | `[AllowAnonymous]` | `DtoLogin` | `Response<UsuarioSesion>` |
| `AuthController` | `POST api/Auth/PostCambiarPassword` | `[Authorize]` | `DtoCambiarPassword` | `Response<bool>` |
| `AuthController` | `POST api/Auth/PostGetClientes` | `[Authorize(Roles="SuperAdmin")]` | `DtoGetClientes` | `Response<IEnumerable<ClienteResumen>>` |
| `HandySyncController` | `POST api/HandySync/PostGetEstadoSync` | `[Authorize(Roles="SuperAdmin,AdminCliente")]` | `DtoGetEstadoSync` | `Response<EstadoSyncCompleto>` |
| `HandySyncController` | `POST api/HandySync/PostGuardarConfiguracionHandy` | `[Authorize(Roles="SuperAdmin,AdminCliente")]` | `DtoGuardarConfiguracionHandy` | `Response<ConfiguracionHandy>` |
| `HandySyncController` | `POST api/HandySync/PostProbarConexionHandy` | `[Authorize(Roles="SuperAdmin,AdminCliente")]` | `DtoProbarConexionHandy` | `Response<ResultadoPruebaHandy>` |
| `HandySyncController` | `POST api/HandySync/PostEjecutarSyncManual` | `[Authorize(Roles="SuperAdmin,AdminCliente")]` | `DtoEjecutarSyncManual` | `Response<ResultadoSyncManual>` |
| `HandySyncController` | `POST api/HandySync/PostCargarHistorialDemo` | `[Authorize(Roles="SuperAdmin,AdminCliente")]` | `DtoCargarHistorialDemo` | `Response<ResultadoCargaDemo>` |
| `HandySyncController` | `POST api/HandySync/PostLimpiarHistorialDemo` | `[Authorize(Roles="SuperAdmin,AdminCliente")]` | `DtoCargarHistorialDemo` | `Response<ResultadoCargaDemo>` |

---

## 6. Pantallas y Flujos Blazor PWA / Worker

### 6.1 Ajustes Estructurales en `AguasMirador.PWA`

1. **`wwwroot/appsettings.json`**:
   - Definir `{ "ApiBaseUrl": "http://localhost:5320/" }` y leerlo en [AguasMirador.PWA/Program.cs](file:///D:/Proyectos/AguasMirador/AguasMirador/AguasMirador.PWA/Program.cs) en lugar del URL hardcodeado `https://localhost:7196/`.
2. **Infraestructura Auth Cliente (`Helpers/Auth/`)**:
   - `SessionStorageService` (wrapper limpio sobre `localStorage` para `amia_jwt` y `amia_session`).
   - `AmiaAuthStateProvider : AuthenticationStateProvider` (añadir `Microsoft.AspNetCore.Components.Authorization` `10.x` en `AguasMirador.PWA.csproj`).
3. **Branding y Layout (`Shared/MainLayout.razor`, `wwwroot/index.html`, `wwwroot/css/app.css`)**:
   - Título: **Aguas El Mirador — Plataforma Inteligente**.
   - Paleta MudBlazor: Primary `#F27A1A` (Naranja Mirador), Secondary `#1B4332` (Verde Fresco), Appbar `#C2410C` / degradado cálido, Warning `#F59E0B`, Success `#10B981`.
   - Montar `<Loading />` dentro de `MainLayout.razor` para que `Loading.Show()`/`Hide()` funcione en todos los módulos.
   - Navegación superior protegida: `Inicio`, `Conector Handy & Demo` (`/handy-sync`), selector de cliente (visible solo a `SuperAdmin`), badge de usuario + menú `Cambiar contraseña` / `Cerrar sesión`.
   - Actualizar `IsDocsRoute` / routing en `MainLayout.razor` para permitir rutas administrativas directas (`/login`, `/handy-sync`) además del modelo de pestañas `WorkspaceTab` desde `Index.razor`.

### 6.2 Módulo `AuthModule` en PWA (`Modules/AuthModule/`)

- **`Utiles/MainAuth.cs`**: Consume `api/Auth/PostLogin`, `api/Auth/PostCambiarPassword` y `api/Auth/PostGetClientes` usando `IHttpService` + `IValidaServicioService.ValidadionServicio`.
- **`PageLogin.razor` (`@page "/login"`)**:
  - Layout limpio centrado tipo glass-card con logo/identidad Aguas El Mirador.
  - Campos `Correo electrónico` y `Contraseña` (con toggle de visibilidad), validación preventiva, estado de carga y snackbar de error claro.
  - Si `bDebeCambiarPassword == true`, muestra banner superior no bloqueante invitando a actualizar la contraseña inicial.

### 6.3 Módulo `HandySyncModule` en PWA (`Modules/HandySyncModule/`)

- **`Utiles/MainHandySync.cs`**:
  - Mantiene estado reactivo (`EstadoActual`, `ConfigForm`, `FiltroEntidad`, `UltimaPrueba`, `UltimoResultadoSync`).
  - Métodos: `PostGetEstadoSync`, `PostGuardarConfiguracionHandy`, `PostProbarConexionHandy`, `PostEjecutarSyncManual`, `PostCargarHistorialDemo`, `PostLimpiarHistorialDemo`.
- **`PageHandySync.razor` (`@page "/handy-sync"`, heredando `EngramaPage` + también invocable como `WorkspaceTab` desde `Index.razor`)**:
  - **Cabecera Ejecutiva + Estado del Entorno**:
    - `MudChip` de estado global: `PRODUCCIÓN HANDY CONECTADO` (verde), `MODO DEMO 12 MESES ACTIVO` (ámbar) o `PENDIENTE DE CONFIGURAR` (gris/rojo).
    - Botón rápido **"Actualizar Monitor"** y **"Sincronizar Todo Ahora"** (con spinner si `bSincronizacionEnCurso == true`).
  - **Fila de 5 KPI Cards (Resumen Operativo Real de `[AMIA]`)**:
    1. **Catálogos Sincronizados:** Productos / Choferes / Rutas / Clientes.
    2. **Liquidaciones en BD:** Total + desglose (`Handy` vs `Demo`) + rango de fechas (`dtPrimeraFechaDatos` – `dtUltimaFechaDatos`).
    3. **Venta vs Merma Acumulada:** `$ Venta Bruta` y `$ Merma Costo` (`% merma`).
    4. **Alertas Operativas:** Rutas `ABIERTA` sin liquidar + Alertas de Cadena de Frío + Quiebres de Stock.
    5. **Salud API Handy:** Último `X-RateLimit-Remaining` y reintentos `429` recientes.
  - **3 Secciones en `MudTabs` internos (con `data-testid` estables para E2E):**
    - **Pestaña 1 — `ConfiguracionHandyCard.razor` (Configuración Handy API v2):**
      - Formulario validado: `URL Base` (default `https://hub.handy.la/api/v2`), `API Token Bearer` (campo `InputType.Password` con placeholder de `vchTokenMask` si ya hay token guardado y toggle `"Reemplazar token actual"`), `Switch Sincronización Automática`, `Intervalo (min)`, `Ventana Deslizante (días, default 7)`, `Límite Preventivo (req/min, default 300)`.
      - Panel instructivo colapsable: *"¿Cómo obtener tu API Token en Handy?"* (Configuración → Editar usuario → botón verde *"Crear token de API personal"*).
      - Acciones: **"Probar Conexión"** (muestra chip de resultado HTTP + latencia ms + cupo disponible) y **"Guardar Configuración"**.
    - **Pestaña 2 — `MonitorSyncHandy.razor` (Monitor por Entidad + Bitácora de Lotes):**
      - `MudTable` de las 5 entidades (`USER`, `PRODUCT`, `CUSTOMER`, `ROUTE_CLOSED`, `ROUTE_OPEN`) con última marca de agua (convertida a hora local Durango), estatus semántico, último mensaje y botón individual **"Sync"** por entidad.
      - `MudTable` de `SyncBitacoraLote` con filtro por entidad/origen (`WORKER`/`MANUAL`/`DEMO`), columnas: Fecha, Entidad, Origen, Recibidos, Upsert, Omitidos Hash, 429, Duración (ms), Estatus y diálogo para ver `nvchDetalleError`.
      - Empty state amigable cuando aún no hay corridas.
    - **Pestaña 3 — `SimuladorDemoMiradorCard.razor` (Simulador Demo 12 Meses):**
      - Descripción transparente de los datos que genera (Horchata, Jamaica, Limón con chía, Rompope en 500 ml y 1 L; 5 rutas de Durango; 25 clientes; 12 meses de estacionalidad y mermas).
      - Botón principal **"Cargar Historial Demo Aguas El Mirador (12 meses)"** (`data-testid="btn-cargar-demo"`) con diálogo de confirmación si ya existen datos demo.
      - Botón secundario con alerta segura **"Limpiar Datos Demo (Cambiar a Producción Handy)"** (`data-testid="btn-limpiar-demo"`), habilitado solo cuando `iLiquidacionesDemo > 0`, asegurando explícitamente que jamás borra registros con origen `HANDY`.

### 6.4 Ciclo Operativo del Worker `HandyV2SyncHostedService`

1. Al iniciar `AguasMirador.API`, el hosted service espera 15 segundos de calentamiento y entra en un ciclo cada 60 segundos (`PeriodicTimer`).
2. Consulta `[AMIA].[spGetClientesSyncAutomatico]`.
3. Para cada cliente cuyo `dtUltimaEjecucionGlobalUTC` sea nulo o haya superado `iIntervaloMinutos`:
   - Adquiere el `SemaphoreSlim` del cliente (si ya está corriendo una corrida manual, la omite limpiamente).
   - Descifra `nvchApiTokenCifrado` en memoria sin loguearlo.
   - Ejecuta secuencialmente `USER` → `PRODUCT` → `CUSTOMER` → `ROUTE_CLOSED` (ventana deslizante 7 días + hash SHA-256) → `ROUTE_OPEN`.
   - Respeta `TokenBucketRateLimiter` (máx. `iMaxReqPorMinuto`, default `300 req/min`) y reintenta ante `429` con backoff exponencial.
   - Escribe métricas exactas en `AMIA.SyncBitacoraLote` y actualiza `AMIA.SyncEstadoConector`.

---

## 7. Plan de Pruebas E2E Playwright

Suite destinada al proyecto `Test Proyecto` (`agente-qa-e2e`) sobre `http://localhost:5321` (PWA) y `http://localhost:5320` (API):

| ID Escenario | Flujo Automatizado Playwright | Aserciones Clave |
| :--- | :--- | :--- |
| **E2E-AMIA-01** | **Guardia de Autenticación & Login SuperAdmin** | Visitar `/handy-sync` sin sesión redirige a `/login`. Login con contraseña inválida muestra snackbar de error. Login con `admin@aguasmirador.mx` autentica, guarda JWT, muestra nombre/rol en navbar y habilita acceso a `/handy-sync`. |
| **E2E-AMIA-02** | **Guardar Configuración Handy + Enmascaramiento de Token** | Ingresar un token de prueba (`test_handy_token_9876`), intervalo `30`, ventana `7`, límite `300`, hacer clic en **Guardar Configuración**. Recargar página (`page.reload()`) y verificar que la UI muestra `••••••••9876`, **nunca** devuelve el token plano en la respuesta JSON de `PostGetEstadoSync` y persiste los parámetros. |
| **E2E-AMIA-03** | **Prueba de Conexión Handy (Mock / Error Controlado)** | Hacer clic en **Probar Conexión** con token inválido y verificar que la UI muestra feedback controlado (HTTP 401/error amigable sin crashear Blazor ni mostrar stacktrace) y actualiza la marca de última prueba. |
| **E2E-AMIA-04** | **Carga del Historial Demo 12 Meses + Idempotencia** | Hacer clic en `[data-testid="btn-cargar-demo"]` → confirmar diálogo → verificar snackbar de éxito, cambio de badge a `MODO DEMO 12 MESES ACTIVO`, KPIs poblados (`8` productos, `5` rutas, `25` clientes, `>1,400` liquidaciones, venta > `$0`, merma > `$0`, `2` rutas abiertas). Volver a pulsar el botón y verificar que el conteo total de liquidaciones **no se duplica**. |
| **E2E-AMIA-05** | **Auditoría en Bitácora de Lotes** | Abrir pestaña **Monitor de Sincronización**, filtrar por `DEMO_12_MESES`, validar presencia de la fila con `Origen = DEMO`, `bExito = true` y duración en `ms`. |
| **E2E-AMIA-06** | **Limpieza Segura de Datos Demo (Preparación Producción)** | Hacer clic en `[data-testid="btn-limpiar-demo"]` → confirmar → verificar que `iLiquidacionesDemo` regresa a `0` y el badge de modo demo se desactiva sin errores. |
| **E2E-AMIA-07** | **Idempotencia SHA-256 en Sync Handy (API/Mock Server)** | Contra un stub HTTP local que emula `https://hub.handy.la/api/v2` (`/user`, `/product`, `/customer`, `/route`), ejecutar `POST api/HandySync/PostEjecutarSyncManual` dos veces seguidas: primera corrida reporta `iRegistrosUpsert > 0` e `iRegistrosOmitidosHash == 0`; segunda corrida idéntica reporta `iRegistrosOmitidosHash == iRegistrosRecibidos` y `0` duplicados en `[AMIA].[OpeLiquidacionRuta]`. |
| **E2E-AMIA-08** | **Simulación HTTP 429 (Rate Limit Backoff)** | Stub devuelve `HTTP 429` con `Retry-After: 1` en la primera petición y `200 OK` en la segunda: verificar que el conector reintenta automáticamente, termina con `bExito = true` y registra `iReintentosRateLimit429 >= 1` en `SyncBitacoraLote`. |

---

## 8. Estrategia de Ejecución por Fases y Checklist

### Orden Recomendado de Implementación (Modo Turbo)

| Etapa | Entregable Exacto | Criterio de Terminado (`DoD`) |
| :---: | :--- | :--- |
| **Etapa 1** | **Script SQL Pendiente (Read-Only)** | Guardar el script completo e idempotente de la Sección 3.2 en `D:\Proyectos\agentes\scripts-sql-pendientes\AguasMirador\<YYYYMMDD_HHMM>_fase1_auth_handysync_demo.sql` (y copia de referencia en `D:\Proyectos\AguasMirador\BaseDatos\`). Avisar a Alan para ejecución manual en SQL Server. |
| **Etapa 2** | **Contratos `.Share` (`AuthModule` + `HandySyncModule`)** | Crear todos los `Objects/` y `DtoModels/` de la Sección 4 con XML docs (`///`) y compilar `AguasMirador.Share.csproj` con 0 errores. |
| **Etapa 4** | **Worker & Cliente HTTP Handy API v2** | Implementar `HandyV2ApiClient` (Rate Limiter 300 req/min, retry 429, paginación, clasificación de sabores y hash SHA-256), `HandySyncOrchestrator` (single-flight + ventana deslizante 7 días) y `HandyV2SyncHostedService`. |
| **Etapa 5** | **PWA Administrativa (`AguasMirador.PWA`)** | Corregir `wwwroot/appsettings.json` (`http://localhost:5320/`), montar `<Loading />` y branding Aguas El Mirador en `MainLayout.razor`, implementar `AuthHeaderHandler` + `PageLogin.razor` + `PageHandySync.razor` (Configuración + Monitor + Simulador Demo 12m). |
| **Etapa 6** | **Compilación Limpia + Handoff UI + Verificación** | Ejecutar `dotnet build` de la solución completa (`Share`, `API`, `PWA`) con **0 errores**, actualizar `docs/agentes/handoff-ui.md` con estado `ui-lista` y dejar lista la batería de pruebas para `agente-qa-e2e`. |

### Checklist Rápido de Validación Pre-Entrega

- [ ] Script SQL idempotente guardado en `scripts-sql-pendientes/AguasMirador/` (sin ejecutar escrituras en BD).
- [ ] Todos los repositorios usan `IDapperManagerHelper` con `shema: "AMIA"` explícito y fechas `DateTime` sanitizadas (`>= 1900-01-01`).
- [ ] El API Token de Handy se cifra con `IDataProtectionProvider` antes de salir de Domain y jamás aparece en logs de Dapper ni en respuestas JSON a la PWA.
- [ ] Todos los endpoints respetan `POST api/{Controller}/Post{Action}` y aíslan `iIdCliente` desde los claims del JWT.
- [ ] `HandyV2SyncHostedService` aplica ventana deslizante de 7 días, límite preventivo de `300 req/min`, reintentos exponenciales ante `429`, lock single-flight por tenant e idempotencia por `SHA-256`.
- [ ] Botón **"Cargar Historial Demo Aguas El Mirador (12 meses)"** y **"Limpiar Datos Demo"** operativos e idempotentes sin afectar registros `HANDY`.
- [ ] `AguasMirador.PWA` apunta a `http://localhost:5320/` vía `wwwroot/appsettings.json`, monta `<Loading />` y muestra la identidad visual de Aguas Frescas El Mirador.
- [ ] `dotnet build` en verde (0 errores) y `docs/agentes/handoff-ui.md` actualizado.

---

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a este plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo (o dime directo *"Ejecútalo en modo Turbo"*).
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-aguasmirador`, `agente-miradorlanding` y `agente-qa-e2e` trabajen coordinados simultáneamente).

---
- **Versión del Plan:** `v1` (Activa)
- **Motor de Planeación:** Antigravity CLI

## 3. Reglas y Estructura Real del Repositorio

- Estratega IA: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-estratega-ia.md`
- Skill Plan Maestro: `D:\Proyectos\agentes\plugins\ecosistema-engrama\skills\plan-maestro-engrama\SKILL.md`
- Agente especialista: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-aguasmirador.md`
- Molde PlantillaPWA/TemplatePWA: `D:\Proyectos\PlantillaPWA\AGENTS.md`

- Raíz del repositorio: `D:\Proyectos\AguasMirador`
- Carpeta raíz: `AguasMirador`
- Carpeta raíz: `docs`
- Carpeta raíz: `EngramaCoreStandar`
- Proyecto .NET: `EngramaCoreStandar\EngramaCoreStandar\EngramaCoreStandar.csproj`
- Proyecto .NET: `AguasMirador\AguasMirador.Share\AguasMirador.Share.csproj`
- Proyecto .NET: `AguasMirador\AguasMirador.PWA\AguasMirador.PWA.csproj`
- Proyecto .NET: `AguasMirador\AguasMirador.API\AguasMirador.API.csproj`
- Objetos .Share: `AguasMirador\AguasMirador.Share\Objects\TestModule\Test_Table.cs`, `AguasMirador\AguasMirador.Share\DtoModels\TestModule\DtoaveTest_Table.cs`, `AguasMirador\AguasMirador.Share\DtoModels\TestModule\DtoGetTestTableDataType.cs`, `AguasMirador\AguasMirador.Share\DtoModels\TestModule\DtoTestTable.cs`
- Páginas / Módulos PWA: `AguasMirador\AguasMirador.PWA\App.razor`, `AguasMirador\AguasMirador.PWA\_Imports.razor`, `AguasMirador\AguasMirador.PWA\Shared\MainLayout.razor`, `AguasMirador\AguasMirador.PWA\Shared\Workspace\ToolbarSuperior.razor`, `AguasMirador\AguasMirador.PWA\Shared\Common\Loading.razor`, `AguasMirador\AguasMirador.PWA\Pages\GuiaEngramaCore.razor`, `AguasMirador\AguasMirador.PWA\Pages\Index.razor`, `AguasMirador\AguasMirador.PWA\Modules\TestModule\PageTest.razor`, `AguasMirador\AguasMirador.PWA\Modules\TestModule\Components\FormTestTable.razor`, `AguasMirador\AguasMirador.PWA\Modules\TestModule\Components\GridTestTable.razor`
- Controladores API: `AguasMirador\AguasMirador.API\Controllers\TestController.cs`
- Dominio / Repositorios: `AguasMirador\AguasMirador.API\EngramaLevels\Infrastructure\Repository\TestRepository.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Infrastructure\Interfaces\ITestRepository.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Infrastructure\Entity\DTParameterType.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Infrastructure\Entity\spGetTestTable.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Infrastructure\Entity\spGetTestTableDataType.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Infrastructure\Entity\spSaveTest_Table.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Domain\Interfaces\ITestDomain.cs`, `AguasMirador\AguasMirador.API\EngramaLevels\Domain\Core\TestDomain.cs`


Script SQL pendiente v1 (no ejecutado, solo para revisión humana): `D:\Proyectos\agentes\scripts-sql-pendientes\AguasMirador\20261204_0923_OFIA-20261204-0030_v1_fase-1-conector-handy-api-v2-simulad.sql`
