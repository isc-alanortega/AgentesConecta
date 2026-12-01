# PLAN MAESTRO — Revisión de proyecto (v2)

- **Folio:** `OFIA-20261201-0020`
- **Versión del Plan:** `v2` *(evoluciona y sustituye íntegramente a `v1`)*
- **Proyecto:** `GeoConecta` (`D:\Proyectos\GeoConecta`)
- **Esquema SQL Oficial:** `[GCIA]`
- **Modalidad:** `PLAN_MAESTRO` (Arquitecto Principal Engrama + `agente-estratega-ia`)
- **Fecha:** 2026-12-01
- **Objetivo de Negocio:** Reestructurar GeoConecta desde sus cimientos (Base de Datos, Seguridad, API, Worker GPS y Blazor PWA) bajo un modelo limpio centrado en **`Clientes`** (eliminando por completo la terminología `Tenants` y la jerarquía confusa `Tenants → Proveedores → Contactos/Operadores`), para comercializarlo inmediatamente a **2 clientes independientes** (y escalar a decenas), eliminando las fugas de datos entre clientes e incorporando el flujo operativo diario real (unidades, operadores/choferes, contactos operativos, incidencias diarias, combustible, mantenimientos preventivos/correctivos y rastreo GPS en vivo e histórico).

---

## 0. Resumen de Cambios en Versión v2 (Respecto a v1)

En atención al mandato prioritario de Dirección para erradicar de raíz la confusión terminológica entre *Tenant*, *Proveedor* y *Cliente*, esta versión **`v2`** aplica el renombrado integral y estandarizado de **todo lo relacionado con `Tenants` / `Tenant` → `Clientes` / `Cliente`** en todas las capas del sistema:

- **Base de Datos `[GCIA]` (Tablas, Claves Foráneas e Índices):** Se renombran las tablas objetivo `GCIA.Tenants` → **`GCIA.Clientes`** (PK `iIdCliente`), `GCIA.Tenant_Modulos` → **`GCIA.Clientes_Modulos`** (PK `iIdClienteModulo`) y `GCIA.Tenant_Suscripcion` → **`GCIA.Clientes_Suscripcion`** (PK `iIdClienteSuscripcion`). Asimismo, la columna de aislamiento en **todas las tablas operativas y de telemetría** cambia de `iIdTenant` → **`iIdCliente`** (`Usuarios`, `Operadores`, `Unidades`, `TrackingGPS_UltimaPosicion`, `TrackingGPS_Historico`, `TrackingGPS_Links`, `ContadorKilometraje`, `Unidades_Planes_Mantenimiento`, `BitacoraIncidencias`, `BitacoraCombustible`, `BitacoraMantenimiento`, `ImagenesRegistro` e `IA_Consumo_Bitacora`). En el bloque de limpieza controlada (`@bEjecutarLimpiezaTotal = 1`) se agrega también el borrado limpio de las tablas y SPs legados `*Tenant*`.
- **Stored Procedures `[GCIA]`:** Todos los procedimientos almacenados adoptan el parámetro obligatorio **`@iIdCliente INT`** (junto con `@bEsSuperAdmin BIT = 0`) y proyectan `iIdCliente`, `vchNombreCliente` y `bClienteActivo`. Se renombran los SPs maestros: `spGetTenantsResumen` → **`spGetClientesResumen`**, `spGetTenantUsuarios` → **`spGetClienteUsuarios`**, `spSaveTenant` → **`spSaveCliente`**, `spGetTenantEntitlements` → **`spGetClienteModulos`** y `spSaveTenantModulosUpdate` → **`spSaveClienteModulos`**. Además se incorpora explícitamente **`spGetLoginData`** actualizado con `LEFT JOIN [GCIA].[Clientes]` para soportar correctamente a `SuperAdmin` (`iIdCliente IS NULL`) sin romperse.
- **Contratos `.Share` (`Objects` y `DtoModels`):** El módulo `TenantsModulo` se renombra a **`ClientesModulo`** (`ClienteResumen`, `ClienteUsuario`, `DtoGetClientes`, `DtoSaveCliente`, `DtoSaveAltaClienteCompleto`, `DtoGetClienteUsuarios`, `DtoSaveClienteModulos`, `DtoCambiarEstatusCliente`). Todas las entidades y DTOs de `AuthModulo`, `UnidadesModulo`, `OperadoresModulo`, `UsuariosModulo`, `BitacoraModulo`, `TrackingModulo` y `DashboardModulo` reemplazan `iIdTenant`/`vchNombreTenant` por **`iIdCliente`**/**`vchNombreCliente`**.
- **Capa `.API` y Seguridad JWT:** `ITenantContext`/`TenantContext` pasa a **`IClienteContext`/`ClienteContext`** (`RequireClienteId()`, `ResolveTargetClienteId()`), los claims del JWT cambian de `tenant_id` / `tenant_name` / `tenant_status` a **`cliente_id`** / **`cliente_name`** / **`cliente_status`**, `ModuleGateMiddleware` valida `cliente_status`, las rutas de Blob Storage cambian a `cliente-{ClienteId}/{modulo}/{guid}{ext}` y `TenantsController` / `ITenantsDomain` / `ITenantsRepository` se renombran a **`ClientesController` (`api/Clientes/Post...`)**, **`IClientesDomain`** e **`IClientesRepository`**.
- **Worker GPS (`GeoConecta.Worker`), Blazor PWA (`GeoConecta.PWA`) y E2E Playwright:** Los grupos de SignalR en `TrackingHub` y `GpsIngestionController` cambian de `tenant_{id}` a **`cliente_{id}`** (y `"superadmin_global"`). En la PWA se renombran `Modules/TenantsModulo` → **`Modules/ClientesModulo`** (`MainClientes`, `GridClientes`, `FormCliente`, `WizardAltaCliente`), `CustomAuthenticationStateProvider` expone `ClienteId`, `ClienteName`, `ClienteStatus`, y `WorkspaceService` / `MainLayout.razor` migran `RequestTenants` / `AbrirTenantsEnTab` a **`RequestClientes`** / **`AbrirClientesEnTab`**. Los escenarios Playwright se actualizan para validar aislamiento y anti-IDOR sobre `api/Clientes/...` y `iIdCliente`.

---

## 1. Diagnóstico Arquitectónico Actual y Problemas Detectados

Tras auditar las **30 tablas**, **31 Foreign Keys** y **58 Stored Procedures** actuales del esquema `[GCIA]`, junto con el código fuente real de `GeoConecta.API`, `GeoConecta.Worker`, `GeoConecta.Share` y `GeoConecta.PWA`, se identificaron **la causa raíz conceptual** y **14 defectos críticos** que explican exactamente por qué el sistema *"hace cosas raras"* y resulta confuso de operar.

### 1.1 Causa Raíz Conceptual: Confusión de Modelo de Dominio (4 niveles acoplados + choque de nombres)
El sistema nació como un portal para un *broker logístico* que administraba **Proveedores de transporte** (`GCIA.Proveedores`) y posteriormente se le sobrepuso una capa SaaS con terminología inglesa (`GCIA.Tenants`, `Tenant_Modulos`, `Plantillas`, `Tenant_Suscripcion`). Esto dejó una cadena artificial, confusa y contradictoria:

```
Tenants (Empresas / Clientes) ──▶ Proveedores ──▶ Proveedores_Unidades_Vehiculares
                                              ├──▶ Proveedores_Contactos ──▶ Personas + Usuarios
                                              └──▶ Proveedores_Operadores ──▶ Personas
```

- **Consecuencia operativa y cognitiva:** Además de la confusión de llamar `Tenants` a lo que en negocio son **Clientes**, para que un cliente dé de alta una simple camioneta o un chofer el modelo lo obliga a tener un `iIdProveedor` (`FK_Unidades_Proveedores`, `FK_ProveedoresOperadores_Proveedores`). Un mismo ser humano queda fragmentado en tres tablas: `GCIA.Personas` (sin filtro de cliente), `GCIA.Proveedores_Contactos` y `GCIA.Usuarios` (que carga `iIdTenant` y `iIdProveedor` nullable).
- **Bug latente de `SuperAdmin` en login:** En el actual `GCIA.spGetLoginData`, la consulta hace `INNER JOIN [GCIA].[Tenants] t ON u.iIdTenant = t.iIdTenant`, lo que obliga incluso al `SuperAdmin` a pertenecer a un cliente ficticio en lugar de operar por encima de todos los clientes (`iIdCliente IS NULL`).
- **Módulo faltante clave:** Dirección requiere que los contactos operativos reporten **incidencias diarias** además de combustible y mantenimiento, pero en `[GCIA]` **no existe ninguna tabla ni controlador de incidencias**.

### 1.2 Fugas Críticas de Aislamiento Entre Clientes (Un cliente ve o altera datos de otro)

| # | Severidad | Componente / Archivo Real | Evidencia Exacta del Defecto | Impacto Real entre Cliente A y Cliente B |
|---|---|---|---|---|
| **1** | **CRÍTICA** | [GpsIngestionController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.Worker/Controllers/GpsIngestionController.cs#L162) + [TrackingHub.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.Worker/Hubs/TrackingHub.cs#L10-L26) + [MainTracking.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Modules/TrackingModulo/Utiles/MainTracking.cs#L68-L103) | El Worker hace broadcast global con `_hubContext.Clients.All.SendAsync("ReceiveTrackingUpdate", signalRPayload)` sin autenticación ni grupos por cliente. Y `MainTracking.cs` (líneas 84-102), al recibir una trama de una unidad que no está en `LstTorreControl`, **la inserta dinámicamente como `"Unidad X"` en la lista y mapa del cliente conectado**. | **Fuga en vivo inmediata:** Cada ping GPS del Cliente B aparece en tiempo real en la Torre de Control del Cliente A. |
| **2** | **CRÍTICA** | [07_SPs_Tracking_UTC_TorreControl.sql](file:///D:/Proyectos/GeoConecta/BaseDatos/07_SPs_Tracking_UTC_TorreControl.sql#L49-L51) (`GCIA.spSaveTrackingData`) | `IF (@iId_Unidad_Vehicular <= 0) SET @iId_Unidad_Vehicular = 1;` | Cualquier rastreador GPS cuyo IMEI no coincida o tenga un error de captura **sobrescribe la ubicación, ruta y odómetro de la Unidad #1 del Cliente 1**. |
| **3** | **CRÍTICA** | [ClaimsPrincipalExtensions.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Helpers/ClaimsPrincipalExtensions.cs#L14-L30) | `GetTenantId()` hace **fail-open** devolviendo `return 1;` cuando `user == null` o cuando falta/es inválido el claim `tenant_id`. | Cualquier fallo de token o claim mal formado expone o escribe registros directamente en el **Cliente #1 (Cliente A)**. |
| **4** | **CRÍTICA** | [PersonasController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/PersonasController.cs#L10-L61) + tabla `GCIA.Personas` | **Sin atributo `[Authorize]`** y sin columna de cliente en `GCIA.Personas` ni en `GCIA.Proveedores_Operadores`. | Acceso anónimo total a personas y choferes de **todos los clientes** sin login ni filtro de pertenencia. |
| **5** | **CRÍTICA** | [TrackingController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/TrackingController.cs#L66-L115) | `PostGetTrackingGPS_Monitoreos`, `PostSaveTrackingGPS_Monitoreos` y `PostGetTrackingHistoricoPosiciones` **no inyectan ni validan el cliente del usuario**. `spGetTrackingHistoricoPosiciones` solo recibe `@iId_Unidad_Vehicular`. | Un usuario del Cliente A puede consultar el historial GPS completo de cualquier unidad del Cliente B cambiando el ID en el JSON (IDOR). |
| **6** | **CRÍTICA** | [ProveedoresContactosController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/ProveedoresContactosController.cs#L22-L71) | `PostGetProveedorContacto` y `PostSaveProveedorContacto` nunca validan que `iIdProveedor` pertenezca al cliente autenticado. | Un administrador del Cliente A puede leer y modificar contactos del Cliente B. |
| **7** | **CRÍTICA** | [UsuariosController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/UsuariosController.cs#L15-L89) | Solo tiene `[Authorize]` genérico (cualquier rol operativo entra). `PostGetUsuarioModulos`, `PostGetUsuarioPermisosDetalle` y `PostSaveUsuarioPermisos` no validan pertenencia al cliente; `PostSaveUsuario` no impide escalar `vchRol = "SuperAdmin"`. | Escalación de privilegios y alteración de permisos de usuarios de otros clientes. |
| **8** | **CRÍTICA** | [EntitlementsController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/EntitlementsController.cs#L38-L63) | `PostSaveTenantRegistration` es `[AllowAnonymous]`; `PostGetTenantEntitlements` y `PostSaveTenantModulosUpdate` no validan pertenencia al cliente ni rol `SuperAdmin`. | Cualquier desconocido puede crear cuentas y cualquier cliente puede activar módulos pagos o desactivar módulos de otro cliente. |
| **9** | **ALTA** | [BitacoraController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/BitacoraController.cs#L70-L102) | `PostSaveContadorKilometraje` no valida pertenencia de la unidad al cliente. `PostEnviarCorreoPrueba` no está restringido a `SuperAdmin`. `ContadorKilometraje` e `ImagenesRegistro` carecen de columna de cliente. | Alteración cruzada de odómetros y abuso de relé SMTP. |

### 1.3 Vulnerabilidades de Seguridad y Fallas Técnicas Graves

| # | Severidad | Archivo Real | Defecto Detectado |
|---|---|---|---|
| **10** | **CRÍTICA (Auth Bypass)** | [AuthController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/AuthController.cs#L33-L72) | `PostRefreshToken` es `[AllowAnonymous]` y lee el correo con `handler.ReadJwtToken(token)` **sin verificar firma criptográfica**. Cualquiera puede fabricar un JWT falso con `email: "superadmin@..."` y recibir un JWT válido firmado por el servidor. |
| **11** | **CRÍTICA** | [AzureBlobController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/AzureBlobController.cs#L14-L66) | Sin `[Authorize]`, sin validación de extensión/MIME ni límite de tamaño; permite subida anónima ilimitada al contenedor `geoconecta`. |
| **12** | **ALTA** | [AuthDomain.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/EngramaLevels/Domain/Core/AuthDomain.cs#L219-L225), [TenantsDomain.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/EngramaLevels/Domain/Core/TenantsDomain.cs#L73-L79), [Program.cs (API)](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Program.cs#L58) | Contraseñas hasheadas con **SHA-256 sin salt** duplicado en 3 clases (`AuthDomain`, `TenantsDomain`, `ProveedoresContactosDomain`), mientras `UsuariosDomain.SaveUsuario` **ni siquiera hashea la contraseña**. Además `Jwt:Key` tiene un secreto hardcodeado de respaldo en `Program.cs` y `AuthDomain.cs`. |
| **13** | **ALTA (Rendimiento)** | `GCIA.spGetTorreControlUltimasPosiciones` | Calcula `ROW_NUMBER() OVER (PARTITION BY iId_Unidad_Vehicular ORDER BY dtFechaRegistro DESC)` escaneando **todo** `TrackingGPS_Historico` en cada petición. Sin tabla snapshot de última posición ni índices compuestos con `iIdCliente`, degradará el servidor al crecer la telemetría. |
| **14** | **MEDIA (Desalineación Engrama / UX)** | [Program.cs (PWA)](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Program.cs#L23), [MainTracking.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Modules/TrackingModulo/Utiles/MainTracking.cs#L61), [MainLayout.razor](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Shared/MainLayout.razor#L69-L104), [EntitlementsController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/EntitlementsController.cs#L20-L36), [Program.cs (Worker)](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.Worker/Program.cs#L35-L39) | URLs hardcodeadas (`https://localhost:7196/` y `http://47.88.77.183:5054/hubs/tracking` en HTTP plano); `MainLayout` muestra botones públicos de `/registro-tenant`, carrito "Mi Suscripción", permite `PuedeAccederModulo` sin login y tiene mojibake (`MÃ³dulos`, `SesiÃ³n`); `EntitlementsController` usa `[HttpGet]` violando `POST api/{Controller}/Post...`; `PageTracking` instancia `new MenuItemModel` violando `BaseMenuCommands + MenuItemsFactory`; `Worker` pone `UseAuthorization()` sin `AddAuthentication()`; scripts en `BaseDatos/` aún referencian esquema `[dbo]` en vez de `[GCIA]`. |

---

## 2. Arquitectura Objetivo y Mejoras Pro (Estratega IA)

### 2.1 Nuevo Modelo Mental Centrado en `Clientes` (Simple, Comercial y Escalable)
Se elimina por completo el término `Tenants` y la indirección artificial de `Proveedores` obligatorios, adoptando una **arquitectura Cliente-First de 2 niveles claros** (multi-cliente con aislamiento estricto por `iIdCliente`):

```mermaid
flowchart TD
    SA["Patrón / SuperAdmin (Plataforma GeoConecta)"]
    SA -->|"Da de alta y gestiona"| C1["Cliente A (iIdCliente = 1)"]
    SA -->|"Da de alta y gestiona"| C2["Cliente B (iIdCliente = 2)"]
    SA -->|"Cuarentena GPS"| Q["Tramas GPS sin asignar (IMEIs nuevos)"]

    subgraph ClienteA ["Espacio Aislado Cliente A (iIdCliente = 1)"]
        U1["Unidades / Flotilla (IMEI + Placas)"]
        O1["Choferes / Operadores"]
        US1["Contactos Operativos y Admins (Usuarios)"]
        B1["Bitácora Diaria: Incidencias, Combustible, Mantenimientos"]
        G1["Torre de Control GPS + Historial + Links"]
    end

    subgraph ClienteB ["Espacio Aislado Cliente B (iIdCliente = 2)"]
        U2["Unidades / Flotilla (IMEI + Placas)"]
        O2["Choferes / Operadores"]
        US2["Contactos Operativos y Admins (Usuarios)"]
        B2["Bitácora Diaria: Incidencias, Combustible, Mantenimientos"]
        G2["Torre de Control GPS + Historial + Links"]
    end

    C1 --> ClienteA
    C2 --> ClienteB
```

- **¿Qué pasa con `Tenants` y `Proveedores`?**
  - `Tenants`, `Tenant_Modulos`, `Tenant_Suscripcion` y `Tenant_Plantillas` se reemplazan definitivamente por **`GCIA.Clientes`**, **`GCIA.Clientes_Modulos`** y **`GCIA.Clientes_Suscripcion`**.
  - `Proveedores`, `Proveedores_Contactos`, `Proveedores_Operadores` y `Personas` se retiran del flujo operativo obligatorio y se reemplazan por **entidades directas del Cliente**: `GCIA.Unidades`, `GCIA.Operadores` (choferes), `GCIA.Usuarios` (administradores y contactos operativos) y un campo opcional `vchTallerOProveedor` en mantenimientos (para registrar en qué taller se reparó la unidad sin crear burocracia).
- **Truncado / reinicio limpio autorizado:** El script SQL de la Sección 3 incluye una sección controlada de reinicio limpio (`@bEjecutarLimpiezaTotal`) que elimina tablas/SPs legados (`*Tenant*` y `*Proveedor*`) para arrancar con el esquema `[GCIA]` inmaculado y sembrar el `SuperAdmin`, catálogos base y los 2 primeros clientes.

### 2.2 Matriz de Roles y Permisos Cerrados (RBAC Multi-Cliente)

| Rol (`vchRol`) | Alcance (`iIdCliente`) | Puede hacer | NO puede hacer |
|---|---|---|---|
| **`SuperAdmin`** | Global (`NULL` en BD / `-1` en consultas; elige cliente en UI) | Alta/edición/suspensión de **Clientes**, límites de unidades/usuarios, asignar módulos por cliente, gestionar catálogos globales y parámetros SMTP/Gemini, asignar IMEIs en cuarentena, soporte cross-cliente. | Operación rutinaria mezclada sin filtro explícito (la UI muestra un banner visible cuando entra en modo soporte de un cliente). |
| **`AdminCliente`** | Estricto a su `iIdCliente` | Alta/edición/baja de **sus Unidades** (hasta `iLimiteUnidades`), **sus Choferes/Operadores**, **sus Contactos Operativos (`Operativo` / `SoloLectura`)**, planes de mantenimiento preventivo, links GPS, incidencias, combustible, mantenimientos, Torre de Control e IA de su flotilla. | Ver o tocar datos de otro Cliente; crear `SuperAdmin`; cambiar su propio plan o límite de unidades; modificar catálogos globales. |
| **`Operativo`** *(Contacto Operativo)* | Estricto a su `iIdCliente` | **Reportar incidencias diarias** (con foto), **registrar cargas de combustible** (con ticket), **registrar mantenimientos**, consultar **Torre de Control GPS** e historial de sus unidades. | Crear/editar usuarios; eliminar unidades; cambiar configuración del cliente; ver costos de consumo IA/suscripción. |
| **`SoloLectura`** | Estricto a su `iIdCliente` | Consultar Dashboard, Torre de Control GPS, historial de rutas y reportes/bitácoras (solo lectura). | Cualquier escritura (`PostSave*` / `PostDelete*`). |

### 2.3 Defensa en Profundidad: 5 Capas de Aislamiento Entre Clientes
1. **Capa 1 — Autenticación JWT Hardened + Refresh Token Rotativo:**
   - Eliminar el bypass de `PostRefreshToken`: emitir **Access Token JWT corto (60 min)** + **Refresh Token opaco criptográfico (32 bytes, guardado con SHA-256 en `GCIA.Usuarios_RefreshTokens`, rotativo y revocable)**.
   - Claims obligatorios en JWT: `sub` (`iIdUsuario`), `cliente_id` (`iIdCliente`, `0` o ausente solo para `SuperAdmin`), `role` (`SuperAdmin | AdminCliente | Operativo | SoloLectura`), `cliente_status`, `cliente_name`, `modulos` (multi-claim), `jti`.
   - Hashing de contraseñas centralizado en `IPasswordHasherService` usando **PBKDF2-HMAC-SHA256** (salt aleatorio de 16 bytes + 100,000 iteraciones, formato `PBKDF2$v1$<salt>$<hash>`).
   - `Jwt:Key` obligatorio por configuración (falla al arrancar si falta o mide < 32 caracteres; cero secretos hardcodeados).
2. **Capa 2 — `IClienteContext` Fail-Closed (Fin del `return 1`):**
   - Servicio scoped `ClienteContext` poblado desde `HttpContext.User`. Si el usuario autenticado no es `SuperAdmin` y `cliente_id <= 0`, la petición se rechaza inmediatamente con **HTTP 401/403**.
   - `ModuleGateMiddleware` verifica el claim `cliente_status` y rechaza con HTTP 403 si la cuenta del cliente está `Suspendida`, `Cancelada` o `Inactiva`.
3. **Capa 3 — Controladores y Domain con Verificación de Rol + Cliente:**
   - Todos los controladores llevan `[Authorize]` (salvo `Auth/PostLogin`, `Auth/PostRefreshToken`, y el visor público de links por UUID con endpoint dedicado).
   - Para usuarios no `SuperAdmin`, el controlador **siempre sobrescribe** `postModel.iIdCliente = _clienteContext.RequireClienteId()` y nunca confía en el `iIdCliente` recibido en el JSON.
4. **Capa 4 — Stored Procedures con Guardia de Pertenencia (`@iIdCliente` + `@bEsSuperAdmin`):**
   - **Todo SP** de consulta o guardado recibe `@iIdCliente INT` y `@bEsSuperAdmin BIT = 0`.
   - En `spSave*` sobre entidades hijas (combustible, incidencia, mantenimiento, plan, link, odómetro), el SP ejecuta primero:
     ```sql
     IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
     ```
     Si no coincide, aborta con `bResult = 0` y `vchMessage = 'Acceso denegado: la unidad no pertenece a su cliente.'` (protección absoluta contra IDOR).
5. **Capa 5 — Worker GPS & SignalR Aislado por Grupos de Cliente:**
   - En `TrackingHub.OnConnectedAsync()`, el servidor inscribe la conexión únicamente en **`cliente_{clienteId}`** (o `"superadmin_global"` si el rol es `SuperAdmin`).
   - En `GpsIngestionController`, el webhook de Traccar exige header `X-Webhook-Secret` (validado en tiempo constante con `CryptographicOperations.FixedTimeEquals`). Al guardar en `spSaveTrackingData`, el SP devuelve `iIdCliente` resuelto por `vchIMEI` y el Worker emite **exclusivamente** a `_hubContext.Clients.Groups($"cliente_{data.iIdCliente}", "superadmin_global")`.
   - En `MainTracking.cs` (PWA), si llegara un payload con `iIdCliente != AuthStateProvider.ClienteId` (no SuperAdmin), **se descarta en cliente** y jamás se agregan unidades desconocidas al mapa.

### 2.4 Mejoras Pro (Estratega IA) — Nivel SaaS Empresarial
1. **Tabla Snapshot `GCIA.TrackingGPS_UltimaPosicion`**: Actualizada atómicamente en `spSaveTrackingData` para que la Torre de Control cargue en `< 5 ms` incluso con millones de puntos históricos.
2. **Cuarentena de Dispositivos GPS (`GCIA.TrackingGPS_TramasNoAsignadas`)**: Reemplaza el bug de `iId_Unidad_Vehicular = 1`. Si llega un IMEI nuevo de Traccar, se registra en cuarentena con su última coordenada y contador de tramas para que el `SuperAdmin` lo vincule a la unidad y cliente correcto con 1 clic.
3. **Módulo de Incidencias Operativas con Flujo de Vida (`Abierta → EnAtencion → Resuelta → Cerrada`)**: Con severidad, fotos de evidencia, notificación automática por correo al `vchEmailAlertas` del Cliente cuando la severidad es `Alta` o `Critica`, y KPI de incidencias abiertas en el Dashboard.
4. **Cierre Automático de Ciclo Preventivo**: Al registrar un mantenimiento en `spSaveBitacoraMantenimiento` ligado a un `iIdPlanMantenimiento`, el SP actualiza automáticamente `flKmUltimoServicio` y recalcula `flKmProximoServicio = flKmUltimoServicio + flIntervaloKm`, reiniciando el semáforo de alerta (`OK`) sin pasos manuales dobles.
5. **Validaciones Inteligentes en Combustible**: Detección de odómetro regresivo (bandera `bAnomaliaDetectada = 1` si el kilometraje capturado es menor al último registrado) y cálculo automático de `mPrecioPorLitro`, `flKmRecorridos` y `flRendimientoKmPorLitro`.
6. **Historial de Recorridos por Rango de Fechas con Resumen de Viaje**: Además de las últimas N posiciones, el cliente puede elegir *Hoy*, *Ayer*, *Últimos 7 días* o rango personalizado y ver distancia recorrida, velocidad máxima, paradas detectadas y timeline interactivo.
7. **Alertas de Vencimiento Documental**: Semáforo en Unidades y Operadores para `dtVigenciaPoliza` (seguro vehicular) y `dtLicenciaVigencia` (licencia de conducir) próximos a vencer (< 30 días).
8. **Onboarding de Cliente en 1 Paso (Wizard SuperAdmin)**: El Patrón crea un nuevo Cliente (razón social, nombre comercial, RFC, correo, límite de unidades/usuarios, módulos habilitados y usuario `AdminCliente` inicial con contraseña temporal) en una sola transacción atómica (`spSaveAltaClienteCompleto`).
9. **Auditoría y Trazabilidad Completa**: Todas las bitácoras y entidades clave registran `iIdUsuarioAlta`, `dtFechaAltaUTC`, `iIdUsuarioModifica`, `dtFechaModificaUTC`.

---

## 3. Reestructura y Diseño de Base de Datos

### 3.1 Mapa de Migración de Tablas (`[GCIA]` Actual → `[GCIA]` Reestructurado Centrado en `Clientes`)

| Tabla Actual (`GCIA`) | Decisión | Tabla Objetivo (`GCIA`) | Cambios Clave |
|---|---|---|---|
| `Tenants` | **Renombrar y enriquecer** | **`GCIA.Clientes`** | PK `iIdCliente`; agrega `iLimiteUnidades`, `iLimiteUsuarios`, `vchZonaHoraria` (`America/Mexico_City`), `vchEmailAlertas`, `vchEstatusSuscripcion`, fechas UTC. |
| `Tenant_Modulos` | **Renombrar y blindar** | **`GCIA.Clientes_Modulos`** | PK `iIdClienteModulo`, FK `iIdCliente` → `GCIA.Clientes`, índice único `(iIdCliente, iIdModulo)`. |
| `Tenant_Suscripcion` | **Renombrar y conservar** | **`GCIA.Clientes_Suscripcion`** | PK `iIdClienteSuscripcion`, FK `iIdCliente` → `GCIA.Clientes`, fechas UTC para histórico de facturación/periodos. |
| `Tenant_Plantillas`, `Plantillas`, `Plantilla_Modulos` | **Deprecar** | *(Retiradas del flujo core)* | La asignación de módulos se controla directamente en `GCIA.Clientes_Modulos` desde la Consola `SuperAdmin`. |
| `Proveedores`, `Proveedores_Contactos`, `Proveedores_Operadores`, `Personas` | **Deprecar / Retirar del flujo core** | Reemplazadas por **`GCIA.Operadores`** + **`GCIA.Usuarios`** | Se elimina la indirección confusa. Todo cuelga directo de `iIdCliente`. |
| `Usuarios` | **Reestructurar** | **`GCIA.Usuarios`** | Reemplaza `iIdTenant` → **`iIdCliente`** (`NULL` solo para `SuperAdmin`); quita `iIdProveedor`; agrega `vchTelefono`, `vchPuesto`, `bRequiereCambioPassword`, `dtUltimoAccesoUTC`; `CHECK` estricto de `vchRol`. |
| *(Nueva)* | **Crear** | **`GCIA.Usuarios_RefreshTokens`** | Refresh tokens rotativos con hash SHA-256, expiración y revocación. |
| `Proveedores_Unidades_Vehiculares` | **Reestructurar y renombrar** | **`GCIA.Unidades`** | PK `iIdUnidad`, directa a **`iIdCliente`** (`FK_GCIA_Unidades_Clientes`), `iIdOperadorAsignado`, `vchNumeroEconomico`, `vchIMEI` (`UNIQUE` filtrado global), `dtVigenciaPoliza`, `vchEstatusOperativo`. |
| *(Nueva)* | **Crear** | **`GCIA.Operadores`** | Choferes propios del Cliente (`iIdCliente`), licencia, vigencia, tipo sangre, contacto emergencia, `iIdUsuario` opcional. |
| *(Nueva)* | **Crear** | **`GCIA.BitacoraIncidencias`** | Incidencias diarias reportadas por contactos operativos: `iIdCliente`, tipo, severidad, estatus, ubicación, costo estimado, cierre. |
| `BitacoraCombustible` | **Enriquecer** | **`GCIA.BitacoraCombustible`** | Usa **`iIdCliente`** e `iIdUnidad`; agrega `iIdOperador`, `iIdUsuarioAlta`, `mPrecioPorLitro` (calculada persistida), `vchEstacion`, `vchFolioTicket`, `vchUrlComprobante`, `vchObservaciones`, `bAnomaliaDetectada`. |
| `BitacoraMantenimiento` | **Enriquecer** | **`GCIA.BitacoraMantenimiento`** | Usa **`iIdCliente`** e `iIdUnidad`; agrega `iIdPlanMantenimiento` (reinicio automático), `vchTallerOProveedor`, `vchUrlComprobante`, `iIdUsuarioAlta`. |
| `Unidades_Planes_Mantenimiento` | **Conservar y blindar** | **`GCIA.Unidades_Planes_Mantenimiento`** | Usa **`iIdCliente`** e `iIdUnidad`, FK explícita a `Clientes` y `Unidades`, índice por `iIdCliente`. |
| `ContadorKilometraje` | **Enriquecer** | **`GCIA.ContadorKilometraje`** | Agrega **`iIdCliente`**, `vchFuenteActualizacion` (`GPS`/`Manual`/`Combustible`/`Inicial`), `dtUltimaActualizacionUTC`, `UNIQUE (iIdUnidad)`. |
| *(Nueva)* | **Crear** | **`GCIA.TrackingGPS_UltimaPosicion`** | Snapshot 1:1 por unidad con **`iIdCliente`** para Torre de Control `< 5 ms`. |
| *(Nueva)* | **Crear** | **`GCIA.TrackingGPS_TramasNoAsignadas`** | Cuarentena de IMEIs no registrados (fin de corrupción en Unidad #1). |
| `TrackingGPS_Historico` | **Enriquecer e indexar** | **`GCIA.TrackingGPS_Historico`** | Agrega **`iIdCliente`**, `vchAlarma`, `flNivelBateria`, índice `(iIdCliente, iIdUnidad, dtFechaRegistroUTC DESC)`. |
| `TrackingGPS_Links` | **Conservar y blindar** | **`GCIA.TrackingGPS_Links`** | Usa **`iIdCliente`** e `iIdUnidad`; agrega `vchDestinatario`, `iIdUsuarioAlta`. |
| `ImagenesRegistro` | **Enriquecer** | **`GCIA.ImagenesRegistro`** | Agrega **`iIdCliente`** obligatorio, `vchBlobName`, `iIdUsuarioAlta`. |
| `IA_Consumo_Bitacora` | **Enriquecer** | **`GCIA.IA_Consumo_Bitacora`** | Reemplaza `iIdTenant` → **`iIdCliente`**, retira `iIdProveedor`, mantiene métricas de tokens/costos y caché por hash. |
| `Modulos`, `Grupos`, `Catalogos`, `Parametros` | **Conservar** | Mismo nombre en `[GCIA]` | Catálogos y configuración global con semillas limpias y FKs consistentes. |

### 3.2 Script SQL Idempotente Completo v2 (Para Revisión y Ejecución Humana)
> **Ubicación sugerida al aprobar ejecución:** `D:\Proyectos\agentes\scripts-sql-pendientes\GeoConecta\20261201_01_Reestructura_Clientes_GCIA_v2.sql`  
> **Nota de seguridad:** El bloque de limpieza total viene protegido con `@bEjecutarLimpiezaTotal = 0` por defecto. Cambiar a `1` **únicamente** cuando Dirección confirme el reinicio en limpio de las tablas y SPs legados del esquema `[GCIA]`.

```sql
-- =========================================================================================
-- GeoConecta — Reestructura Integral Multi-Cliente Esquema [GCIA] (Plan Maestro v2)
-- Folio: OFIA-20261201-0020
-- Autor: Arquitecto Principal Engrama + agente-estratega-ia
-- Propósito:
--   1. Opcionalmente reiniciar (DROP controlado) tablas y SPs obsoletos (*Tenant*, *Proveedor*).
--   2. Crear estructura limpia Cliente-First:
--      Clientes -> Clientes_Modulos, Clientes_Suscripcion, Usuarios, Usuarios_RefreshTokens,
--      Operadores, Unidades, BitacoraIncidencias, BitacoraCombustible, BitacoraMantenimiento,
--      Unidades_Planes_Mantenimiento, ContadorKilometraje, ImagenesRegistro,
--      IA_Consumo_Bitacora y TrackingGPS (UltimaPosicion, Historico, TramasNoAsignadas, Links).
--   3. Crear UDTTs (DT*) y Stored Procedures clave con aislamiento estricto por @iIdCliente
--      y contrato Engrama (bResult, vchMessage).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'GCIA')
    EXEC(N'CREATE SCHEMA [GCIA]');
GO

-- =========================================================================================
-- BLOQUE 0: LIMPIEZA CONTROLADA (SOLO SI DIRECCIÓN ACTIVA @bEjecutarLimpiezaTotal = 1)
-- =========================================================================================
DECLARE @bEjecutarLimpiezaTotal BIT = 0; -- CAMBIAR A 1 SOLO PARA REINICIO TOTAL EN LIMPIO

IF @bEjecutarLimpiezaTotal = 1
BEGIN
    -- 0.1 Eliminar FKs del esquema GCIA de forma dinámica
    DECLARE @sqlDropFK NVARCHAR(MAX) = N'';
    SELECT @sqlDropFK += N'ALTER TABLE [GCIA].' + QUOTENAME(OBJECT_NAME(parent_object_id))
                      + N' DROP CONSTRAINT ' + QUOTENAME(name) + N';' + CHAR(13)
    FROM sys.foreign_keys
    WHERE SCHEMA_NAME(schema_id) = N'GCIA';
    EXEC sp_executesql @sqlDropFK;

    -- 0.2 Eliminar SPs obsoletos con nomenclatura Tenant/Proveedor/Persona
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTenantsResumen];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTenantUsuarios];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTenant];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetTenantEntitlements];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTenantModulosUpdate];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveTenantRegistration];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetPlantillasDetalle];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetPlantillasModulosCatalogo];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedor];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedores];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedor];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedores];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedorContacto];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedorContacto];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetProveedorOperador];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedorOperador];
    DROP PROCEDURE IF EXISTS [GCIA].[spSaveProveedorOperadorCompleto];
    DROP PROCEDURE IF EXISTS [GCIA].[spGetPersona];
    DROP PROCEDURE IF EXISTS [GCIA].[spSavePersona];

    -- 0.3 Eliminar tablas obsoletas o a reestructurar en [GCIA]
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
    DROP TABLE IF EXISTS [GCIA].[Clientes_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Clientes_Suscripcion];
    DROP TABLE IF EXISTS [GCIA].[Clientes];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Plantillas];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Suscripcion];
    DROP TABLE IF EXISTS [GCIA].[Tenants];
    DROP TABLE IF EXISTS [GCIA].[Plantilla_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Plantillas];
    DROP TABLE IF EXISTS [GCIA].[Modulos_Dependencias];
    DROP TABLE IF EXISTS [GCIA].[Modulos_Precios];
END
GO

-- =========================================================================================
-- BLOQUE 1: TABLAS MAESTRAS Y CORE DE CLIENTES (RENOMBRADO DE TENANTS -> CLIENTES)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[Clientes]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Clientes] (
        iIdCliente            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Clientes PRIMARY KEY,
        vchRfc                VARCHAR(20)       NOT NULL CONSTRAINT DF_Clientes_Rfc DEFAULT (''),
        vchRazonSocial        VARCHAR(200)      NOT NULL,
        vchNombreComercial    VARCHAR(200)      NOT NULL,
        vchEmail              VARCHAR(150)      NOT NULL,
        vchEmailAlertas       VARCHAR(150)      NULL,
        vchTelefono           VARCHAR(30)       NULL,
        vchWeb                VARCHAR(200)      NULL,
        vchZonaHoraria        VARCHAR(80)       NOT NULL CONSTRAINT DF_Clientes_TZ DEFAULT ('America/Mexico_City'),
        iLimiteUnidades       INT               NOT NULL CONSTRAINT DF_Clientes_LimUni DEFAULT (25),
        iLimiteUsuarios       INT               NOT NULL CONSTRAINT DF_Clientes_LimUsu DEFAULT (15),
        vchEstatusSuscripcion VARCHAR(30)       NOT NULL CONSTRAINT DF_Clientes_Estatus DEFAULT ('Activa')
            CONSTRAINT CK_GCIA_Clientes_Estatus CHECK (vchEstatusSuscripcion IN ('Activa', 'Prueba', 'Suspendida', 'Cancelada')),
        bActivo               BIT               NOT NULL CONSTRAINT DF_Clientes_Activo DEFAULT (1),
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_Clientes_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta        INT               NULL,
        dtFechaModificaUTC    DATETIME2(0)      NULL,
        iIdUsuarioModifica    INT               NULL
    );
    CREATE INDEX IX_GCIA_Clientes_Activo ON [GCIA].[Clientes](bActivo, vchEstatusSuscripcion);
END
GO

IF OBJECT_ID(N'[GCIA].[Clientes_Suscripcion]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Clientes_Suscripcion] (
        iIdClienteSuscripcion INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ClientesSuscripcion PRIMARY KEY,
        iIdCliente            INT               NOT NULL,
        dtFechaInicioPeriodo  DATETIME2(0)      NOT NULL,
        dtFechaFinPeriodo     DATETIME2(0)      NOT NULL,
        mMontoMensual         DECIMAL(18,2)     NOT NULL CONSTRAINT DF_CliSusc_Monto DEFAULT (0),
        vchEstatus            VARCHAR(30)       NOT NULL CONSTRAINT DF_CliSusc_Estatus DEFAULT ('Activa'),
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_CliSusc_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta        INT               NULL,
        dtFechaModificaUTC    DATETIME2(0)      NULL,
        iIdUsuarioModifica    INT               NULL,
        CONSTRAINT FK_GCIA_CliSusc_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_CliSusc_Cliente ON [GCIA].[Clientes_Suscripcion](iIdCliente, iIdClienteSuscripcion DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[Usuarios]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Usuarios] (
        iIdUsuario              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Usuarios PRIMARY KEY,
        iIdCliente              INT               NULL, -- NULL únicamente permitido para SuperAdmin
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
        CONSTRAINT FK_GCIA_Usuarios_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT CK_GCIA_Usuarios_ClienteObligatorio CHECK (vchRol = 'SuperAdmin' OR iIdCliente IS NOT NULL)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Usuarios_Email ON [GCIA].[Usuarios](vchEmail);
    CREATE INDEX IX_GCIA_Usuarios_Cliente_Activo ON [GCIA].[Usuarios](iIdCliente, bActivo) INCLUDE (vchRol, vchEmail);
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

-- Catálogos globales y parámetros (si no existen)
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

IF OBJECT_ID(N'[GCIA].[Clientes_Modulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Clientes_Modulos] (
        iIdClienteModulo    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ClientesModulos PRIMARY KEY,
        iIdCliente          INT               NOT NULL,
        iIdModulo           INT               NOT NULL,
        dtFechaContratacion DATETIME2(0)      NOT NULL CONSTRAINT DF_CliMod_Fecha DEFAULT (SYSUTCDATETIME()),
        dtFechaCancelacion  DATETIME2(0)      NULL,
        bActivo             BIT               NOT NULL CONSTRAINT DF_CliMod_Activo DEFAULT (1),
        CONSTRAINT FK_GCIA_CliMod_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_CliMod_Modulos  FOREIGN KEY (iIdModulo)  REFERENCES [GCIA].[Modulos](iIdModulo),
        CONSTRAINT UQ_GCIA_Cliente_Modulo  UNIQUE (iIdCliente, iIdModulo)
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
        iIdCliente              INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Operadores_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Operadores_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Operadores_Cliente ON [GCIA].[Operadores](iIdCliente, bHabilitado);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades] (
        iIdUnidad            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Unidades PRIMARY KEY,
        iIdCliente           INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Unidades_Clientes   FOREIGN KEY (iIdCliente)          REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Unidades_TipoUnidad FOREIGN KEY (iIdTipoUnidad)       REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Unidades_Operador   FOREIGN KEY (iIdOperadorAsignado) REFERENCES [GCIA].[Operadores](iIdOperador)
    );
    -- Placas únicas por cliente activo
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_Cliente_Placas ON [GCIA].[Unidades](iIdCliente, vchPlacas) WHERE bHabilitado = 1;
    -- IMEI único global en toda la plataforma (un GPS físico solo puede pertenecer a 1 unidad activa)
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_IMEI ON [GCIA].[Unidades](vchIMEI) WHERE vchIMEI IS NOT NULL AND vchIMEI <> '' AND bHabilitado = 1;
    CREATE INDEX IX_GCIA_Unidades_Cliente ON [GCIA].[Unidades](iIdCliente, bHabilitado, vchEstatusOperativo);
END
GO

-- =========================================================================================
-- BLOQUE 3: TELEMETRÍA GPS, SNAPSHOT TORRE DE CONTROL Y CUARENTENA
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[TrackingGPS_UltimaPosicion]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_UltimaPosicion] (
        iIdUnidad           INT           NOT NULL CONSTRAINT PK_GCIA_UltimaPos PRIMARY KEY,
        iIdCliente          INT           NOT NULL,
        iIdUltimoHistorico  BIGINT        NOT NULL,
        flLatitud           FLOAT         NOT NULL,
        flLongitud          FLOAT         NOT NULL,
        flRumbo             FLOAT         NOT NULL CONSTRAINT DF_UltPos_Rumbo DEFAULT (0),
        flVelocidad         FLOAT         NOT NULL CONSTRAINT DF_UltPos_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2) NOT NULL CONSTRAINT DF_UltPos_Comb DEFAULT (0),
        bEstadoMotor        BIT           NOT NULL CONSTRAINT DF_UltPos_Motor DEFAULT (0),
        vchUltimaAlarma     VARCHAR(60)   NULL,
        dtFechaRegistroUTC  DATETIME2(0)  NOT NULL,
        CONSTRAINT FK_GCIA_UltPos_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_UltPos_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_UltPos_Cliente ON [GCIA].[TrackingGPS_UltimaPosicion](iIdCliente, dtFechaRegistroUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[TrackingGPS_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_Historico] (
        iIdHistorico        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TrackHist PRIMARY KEY,
        iIdCliente          INT                  NOT NULL,
        iIdUnidad           INT                  NOT NULL,
        flLatitud           FLOAT                NOT NULL,
        flLongitud          FLOAT                NOT NULL,
        flRumbo             FLOAT                NOT NULL CONSTRAINT DF_Hist_Rumbo DEFAULT (0),
        flVelocidad         FLOAT                NOT NULL CONSTRAINT DF_Hist_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2)        NOT NULL CONSTRAINT DF_Hist_Comb DEFAULT (0),
        bEstadoMotor        BIT                  NOT NULL CONSTRAINT DF_Hist_Motor DEFAULT (0),
        vchAlarma           VARCHAR(60)          NULL,
        flNivelBateria      FLOAT                NULL,
        dtFechaRegistroUTC  DATETIME2(0)         NOT NULL,
        CONSTRAINT FK_GCIA_TrackHist_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_TrackHist_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_TrackHist_Cliente_Unidad_Fecha
        ON [GCIA].[TrackingGPS_Historico](iIdCliente, iIdUnidad, dtFechaRegistroUTC DESC)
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
        iIdCliente       INT               NOT NULL,
        iIdUnidad        INT               NOT NULL,
        vchUUID          VARCHAR(50)       NOT NULL,
        vchDestinatario  VARCHAR(150)      NULL,
        dtFechaInicioUTC DATETIME2(0)      NOT NULL,
        dtFechaFinUTC    DATETIME2(0)      NOT NULL,
        bHabilitado      BIT               NOT NULL CONSTRAINT DF_Links_Hab DEFAULT (1),
        dtFechaAltaUTC   DATETIME2(0)      NOT NULL CONSTRAINT DF_Links_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta   INT               NULL,
        CONSTRAINT FK_GCIA_Links_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Links_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Links_UUID ON [GCIA].[TrackingGPS_Links](vchUUID);
    CREATE INDEX IX_GCIA_Links_Cliente ON [GCIA].[TrackingGPS_Links](iIdCliente, bHabilitado);
END
GO

-- =========================================================================================
-- BLOQUE 4: BITÁCORA OPERATIVA (INCIDENCIAS, COMBUSTIBLE, MANTENIMIENTO, ODÓMETRO, FOTOS, IA)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[ContadorKilometraje]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ContadorKilometraje] (
        iIdContadorKilometraje   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ContadorKm PRIMARY KEY,
        iIdCliente               INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        flKilometrajeAcumulado   FLOAT             NOT NULL CONSTRAINT DF_Km_Acum DEFAULT (0),
        vchFuenteActualizacion   VARCHAR(30)       NOT NULL CONSTRAINT DF_Km_Fuente DEFAULT ('GPS'),
        dtUltimaActualizacionUTC DATETIME2(0)      NOT NULL CONSTRAINT DF_Km_Fecha DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_ContadorKm_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_ContadorKm_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT UQ_GCIA_ContadorKm_Unidad   UNIQUE (iIdUnidad)
    );
    CREATE INDEX IX_GCIA_ContadorKm_Cliente ON [GCIA].[ContadorKilometraje](iIdCliente);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades_Planes_Mantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades_Planes_Mantenimiento] (
        iIdPlanMantenimiento     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_PlanesMant PRIMARY KEY,
        iIdCliente               INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Planes_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Planes_Unidades FOREIGN KEY (iIdUnidad)  REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE INDEX IX_GCIA_Planes_Cliente_Unidad ON [GCIA].[Unidades_Planes_Mantenimiento](iIdCliente, iIdUnidad, bActivo);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraIncidencias]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraIncidencias] (
        iIdBitacoraIncidencia INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitIncidencias PRIMARY KEY,
        iIdCliente            INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Inc_Clientes   FOREIGN KEY (iIdCliente)        REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Inc_Unidades   FOREIGN KEY (iIdUnidad)         REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Inc_Operador   FOREIGN KEY (iIdOperador)       REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Inc_Tipo       FOREIGN KEY (iIdTipoIncidencia) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Inc_UsuAlta    FOREIGN KEY (iIdUsuarioAlta)    REFERENCES [GCIA].[Usuarios](iIdUsuario),
        CONSTRAINT FK_GCIA_Inc_UsuCierre  FOREIGN KEY (iIdUsuarioCierre)  REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Inc_Cliente_Estatus_Fecha
        ON [GCIA].[BitacoraIncidencias](iIdCliente, vchEstatus, dtFechaIncidenciaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraCombustible]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraCombustible] (
        iIdBitacoraCombustible  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitComb PRIMARY KEY,
        iIdCliente              INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Comb_Clientes FOREIGN KEY (iIdCliente)     REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Comb_Unidades FOREIGN KEY (iIdUnidad)      REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Comb_Operador FOREIGN KEY (iIdOperador)    REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Comb_UsuAlta  FOREIGN KEY (iIdUsuarioAlta) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Comb_Cliente_Unidad_Fecha
        ON [GCIA].[BitacoraCombustible](iIdCliente, iIdUnidad, dtFechaCargaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraMantenimiento] (
        iIdBitacoraMantenimiento INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitMant PRIMARY KEY,
        iIdCliente               INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Mant_Clientes FOREIGN KEY (iIdCliente)           REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_Mant_Unidades FOREIGN KEY (iIdUnidad)            REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Mant_Tipo     FOREIGN KEY (iIdTipoMantenimiento) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Mant_Plan     FOREIGN KEY (iIdPlanMantenimiento) REFERENCES [GCIA].[Unidades_Planes_Mantenimiento](iIdPlanMantenimiento),
        CONSTRAINT FK_GCIA_Mant_UsuAlta  FOREIGN KEY (iIdUsuarioAlta)       REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Mant_Cliente_Unidad_Fecha
        ON [GCIA].[BitacoraMantenimiento](iIdCliente, iIdUnidad, dtFechaMantenimientoUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[ImagenesRegistro]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ImagenesRegistro] (
        iIdImagen       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Imagenes PRIMARY KEY,
        iIdCliente      INT               NOT NULL,
        vchTablaOrigen  VARCHAR(100)      NOT NULL,
        iIdRegistro     INT               NOT NULL,
        vchUrlImagen    NVARCHAR(500)     NOT NULL,
        vchBlobName     NVARCHAR(300)     NULL,
        vchDescripcion  NVARCHAR(200)     NULL,
        iOrden          INT               NOT NULL CONSTRAINT DF_Img_Orden DEFAULT (1),
        bActivo         BIT               NOT NULL CONSTRAINT DF_Img_Activo DEFAULT (1),
        iIdUsuarioAlta  INT               NULL,
        dtFechaAltaUTC  DATETIME2(0)      NOT NULL CONSTRAINT DF_Img_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Img_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente)
    );
    CREATE INDEX IX_GCIA_Img_Cliente_Origen ON [GCIA].[ImagenesRegistro](iIdCliente, vchTablaOrigen, iIdRegistro);
END
GO

IF OBJECT_ID(N'[GCIA].[IA_Consumo_Bitacora]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[IA_Consumo_Bitacora] (
        iIdIaConsumo       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_IaConsumo PRIMARY KEY,
        iIdCliente         INT               NOT NULL,
        iIdUsuario         INT               NULL,
        vchTipoOperacion   VARCHAR(30)       NOT NULL,
        vchHashContexto    VARCHAR(64)       NOT NULL,
        vchModelo          VARCHAR(80)       NOT NULL,
        iTokensEntrada     INT               NOT NULL CONSTRAINT DF_Ia_TokIn DEFAULT (0),
        iTokensSalida      INT               NOT NULL CONSTRAINT DF_Ia_TokOut DEFAULT (0),
        iTokensTotal       INT               NOT NULL CONSTRAINT DF_Ia_TokTot DEFAULT (0),
        mCostoRealUSD      DECIMAL(12,6)     NOT NULL CONSTRAINT DF_Ia_Usd DEFAULT (0),
        mCostoCobroMXN     DECIMAL(12,4)     NOT NULL CONSTRAINT DF_Ia_Mxn DEFAULT (0),
        bDesdeCache        BIT               NOT NULL CONSTRAINT DF_Ia_Cache DEFAULT (0),
        nvchPregunta       NVARCHAR(500)     NULL,
        nvchRespuestaCache NVARCHAR(MAX)     NULL,
        dtFechaRegistroUTC DATETIME2(0)      NOT NULL CONSTRAINT DF_Ia_Fecha DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_IaConsumo_Clientes FOREIGN KEY (iIdCliente) REFERENCES [GCIA].[Clientes](iIdCliente),
        CONSTRAINT FK_GCIA_IaConsumo_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_IaConsumo_Cliente_Hash ON [GCIA].[IA_Consumo_Bitacora](iIdCliente, vchHashContexto, dtFechaRegistroUTC DESC);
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
-- BLOQUE 6: STORED PROCEDURES CLAVE CON AISLAMIENTO ESTRICTO POR @iIdCliente
-- =========================================================================================

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetLoginData]
-- Propósito: Obtiene datos del usuario y su Cliente (LEFT JOIN para permitir SuperAdmin
--            con iIdCliente NULL) para autenticación JWT.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetLoginData]
(
    @vchEmail VARCHAR(150)
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TOP 1
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUsuario,
        ISNULL(u.iIdCliente, 0) AS iIdCliente,
        u.vchNombre,
        u.vchApellido,
        u.vchEmail,
        u.vchPasswordHash,
        u.vchRol,
        u.bRequiereCambioPassword,
        u.bActivo AS bUsuarioActivo,
        ISNULL(c.vchRazonSocial, 'Plataforma GeoConecta') AS vchRazonSocial,
        ISNULL(c.vchNombreComercial, 'GeoConecta Global') AS vchNombreCliente,
        CASE WHEN u.vchRol = 'SuperAdmin' THEN CAST(1 AS BIT) ELSE ISNULL(c.bActivo, 0) END AS bClienteActivo,
        CASE WHEN u.vchRol = 'SuperAdmin' THEN 'Activa' ELSE ISNULL(c.vchEstatusSuscripcion, 'Inactiva') END AS vchEstatusSuscripcion
    FROM [GCIA].[Usuarios] u WITH(NOLOCK)
    LEFT JOIN [GCIA].[Clientes] c WITH(NOLOCK) ON u.iIdCliente = c.iIdCliente
    WHERE u.vchEmail = LTRIM(RTRIM(@vchEmail));
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetClientesResumen]
-- Propósito: Lista clientes con métricas agregadas de unidades, usuarios e incidencias
--            abiertas (exclusivo SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetClientesResumen]
(
    @iIdCliente       INT = -1,
    @vchTextoBusqueda VARCHAR(150) = ''
)
AS
BEGIN
    SET NOCOUNT ON;

    SET @vchTextoBusqueda = LTRIM(RTRIM(ISNULL(@vchTextoBusqueda, '')));

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        c.iIdCliente,
        c.vchRfc,
        c.vchRazonSocial,
        c.vchNombreComercial,
        c.vchEmail,
        ISNULL(c.vchEmailAlertas, '') AS vchEmailAlertas,
        ISNULL(c.vchTelefono, '') AS vchTelefono,
        ISNULL(c.vchWeb, '') AS vchWeb,
        c.vchZonaHoraria,
        c.iLimiteUnidades,
        c.iLimiteUsuarios,
        c.vchEstatusSuscripcion,
        c.bActivo,
        c.dtFechaAltaUTC,
        (SELECT COUNT(1) FROM [GCIA].[Unidades] u WITH(NOLOCK) WHERE u.iIdCliente = c.iIdCliente AND u.bHabilitado = 1) AS iTotalUnidades,
        (SELECT COUNT(1) FROM [GCIA].[Usuarios] us WITH(NOLOCK) WHERE us.iIdCliente = c.iIdCliente AND us.bActivo = 1) AS iTotalUsuarios,
        (SELECT COUNT(1) FROM [GCIA].[BitacoraIncidencias] inc WITH(NOLOCK) WHERE inc.iIdCliente = c.iIdCliente AND inc.vchEstatus IN ('Abierta', 'EnAtencion')) AS iIncidenciasAbiertas
    FROM [GCIA].[Clientes] c WITH(NOLOCK)
    WHERE (@iIdCliente <= 0 OR c.iIdCliente = @iIdCliente)
      AND (@vchTextoBusqueda = ''
           OR c.vchNombreComercial LIKE '%' + @vchTextoBusqueda + '%'
           OR c.vchRazonSocial LIKE '%' + @vchTextoBusqueda + '%'
           OR c.vchRfc LIKE '%' + @vchTextoBusqueda + '%'
           OR c.vchEmail LIKE '%' + @vchTextoBusqueda + '%')
    ORDER BY c.bActivo DESC, c.vchNombreComercial ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetClienteUsuarios]
-- Propósito: Lista usuarios pertenecientes a un Cliente específico.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetClienteUsuarios]
(
    @iIdCliente INT
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUsuario,
        u.iIdCliente,
        u.vchNombre,
        u.vchApellido,
        u.vchEmail,
        ISNULL(u.vchTelefono, '') AS vchTelefono,
        ISNULL(u.vchPuesto, '') AS vchPuesto,
        u.vchRol,
        u.bActivo,
        u.dtUltimoAccesoUTC,
        u.dtFechaAltaUTC
    FROM [GCIA].[Usuarios] u WITH(NOLOCK)
    WHERE u.iIdCliente = @iIdCliente
    ORDER BY u.iIdUsuario DESC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveAltaClienteCompleto]
-- Propósito: Alta atómica de un Cliente + Módulos + Usuario AdminCliente inicial
--            (exclusivo SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveAltaClienteCompleto]
(
    @vchRfc               VARCHAR(20),
    @vchRazonSocial       VARCHAR(200),
    @vchNombreComercial   VARCHAR(200),
    @vchEmailEmpresa      VARCHAR(150),
    @vchTelefono          VARCHAR(30) = NULL,
    @iLimiteUnidades      INT = 25,
    @iLimiteUsuarios      INT = 15,
    @vchAdminNombre       VARCHAR(100),
    @vchAdminApellido     VARCHAR(100),
    @vchAdminEmail        VARCHAR(150),
    @vchAdminPasswordHash VARCHAR(255),
    @iIdUsuarioAlta       INT,
    @LstModulos           [GCIA].[DT_ModuloAsignacion] READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdCliente INT = -1, @iIdUsuarioAdmin INT = -1;

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WITH(NOLOCK) WHERE vchEmail = LTRIM(RTRIM(@vchAdminEmail)))
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Ya existe un usuario registrado con ese correo electrónico.' AS vchMessage,
                   -1 AS iIdCliente, -1 AS iIdUsuarioAdmin;
            RETURN;
        END

        BEGIN TRANSACTION;

        INSERT INTO [GCIA].[Clientes]
            (vchRfc, vchRazonSocial, vchNombreComercial, vchEmail, vchEmailAlertas, vchTelefono,
             iLimiteUnidades, iLimiteUsuarios, vchEstatusSuscripcion, bActivo, iIdUsuarioAlta)
        VALUES
            (@vchRfc, @vchRazonSocial, @vchNombreComercial, @vchEmailEmpresa, @vchEmailEmpresa, @vchTelefono,
             @iLimiteUnidades, @iLimiteUsuarios, 'Activa', 1, @iIdUsuarioAlta);

        SET @iIdCliente = SCOPE_IDENTITY();

        INSERT INTO [GCIA].[Usuarios]
            (iIdCliente, vchNombre, vchApellido, vchEmail, vchPasswordHash, vchRol, bRequiereCambioPassword, bActivo, iIdUsuarioAlta)
        VALUES
            (@iIdCliente, @vchAdminNombre, @vchAdminApellido, LTRIM(RTRIM(@vchAdminEmail)), @vchAdminPasswordHash, 'AdminCliente', 1, 1, @iIdUsuarioAlta);

        SET @iIdUsuarioAdmin = SCOPE_IDENTITY();

        IF EXISTS (SELECT 1 FROM @LstModulos)
        BEGIN
            INSERT INTO [GCIA].[Clientes_Modulos] (iIdCliente, iIdModulo, bActivo)
            SELECT @iIdCliente, m.iIdModulo, m.bActivo
            FROM @LstModulos m
            INNER JOIN [GCIA].[Modulos] cat ON cat.iIdModulo = m.iIdModulo AND cat.bExclusivoSuperAdmin = 0;
        END
        ELSE
        BEGIN
            -- Por defecto habilitar todos los módulos comerciales activos
            INSERT INTO [GCIA].[Clientes_Modulos] (iIdCliente, iIdModulo, bActivo)
            SELECT @iIdCliente, iIdModulo, 1
            FROM [GCIA].[Modulos]
            WHERE bActivo = 1 AND bExclusivoSuperAdmin = 0;
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Cliente dado de alta exitosamente.' AS vchMessage,
               @iIdCliente AS iIdCliente, @iIdUsuarioAdmin AS iIdUsuarioAdmin;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult,
               CONCAT('spSaveAltaClienteCompleto: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdCliente, -1 AS iIdUsuarioAdmin;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetClienteModulos]
-- Propósito: Obtiene los módulos activos contratados por un Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetClienteModulos]
(
    @iIdCliente INT
)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        m.iIdModulo,
        m.vchCodigo,
        m.vchNombre,
        ISNULL(cm.bActivo, 0) AS bActivo
    FROM [GCIA].[Modulos] m WITH(NOLOCK)
    LEFT JOIN [GCIA].[Clientes_Modulos] cm WITH(NOLOCK)
        ON cm.iIdModulo = m.iIdModulo AND cm.iIdCliente = @iIdCliente
    WHERE m.bActivo = 1 AND m.bExclusivoSuperAdmin = 0
    ORDER BY m.iOrden ASC, m.vchNombre ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveClienteModulos]
-- Propósito: Actualiza los módulos habilitados de un Cliente mediante TVP (SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveClienteModulos]
(
    @iIdCliente INT,
    @LstModulos [GCIA].[DT_ModuloAsignacion] READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdCliente)
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'El cliente especificado no existe.' AS vchMessage;
            RETURN;
        END

        BEGIN TRANSACTION;

        MERGE [GCIA].[Clientes_Modulos] AS tgt
        USING (
            SELECT m.iIdModulo, m.bActivo
            FROM @LstModulos m
            INNER JOIN [GCIA].[Modulos] cat ON cat.iIdModulo = m.iIdModulo AND cat.bExclusivoSuperAdmin = 0
        ) AS src ON tgt.iIdCliente = @iIdCliente AND tgt.iIdModulo = src.iIdModulo
        WHEN MATCHED THEN
            UPDATE SET bActivo = src.bActivo,
                       dtFechaCancelacion = CASE WHEN src.bActivo = 0 THEN SYSUTCDATETIME() ELSE NULL END
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, iIdModulo, bActivo)
            VALUES (@iIdCliente, src.iIdModulo, src.bActivo);

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Módulos del cliente actualizados correctamente.' AS vchMessage;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveClienteModulos: ', ERROR_MESSAGE()) AS vchMessage;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetUnidades]
-- Propósito: Lista unidades vehiculares con aislamiento estricto por @iIdCliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetUnidades]
(
    @iIdCliente          INT,
    @bEsSuperAdmin       BIT = 0,
    @iIdUnidad           INT = -1,
    @vchEstatusOperativo VARCHAR(25) = '',
    @bSoloActivas        BIT = 1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido para consultar unidades.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUnidad,
        u.iIdCliente,
        cl.vchNombreComercial AS vchNombreCliente,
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
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
    LEFT JOIN [GCIA].[Catalogos] c WITH(NOLOCK) ON u.iIdTipoUnidad = c.iIdCatalogo
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdCliente = u.iIdCliente
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR u.iIdUnidad = @iIdUnidad)
      AND (@vchEstatusOperativo = '' OR u.vchEstatusOperativo = @vchEstatusOperativo)
      AND (@bSoloActivas = 0 OR u.bHabilitado = 1)
    ORDER BY u.vchNumeroEconomico ASC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveUnidad]
-- Propósito: Inserta/actualiza una unidad validando límite de unidades del Cliente,
--            pertenencia al cliente, operador del mismo cliente y unicidad placas/IMEI.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveUnidad]
(
    @iIdUnidad           INT,
    @iIdCliente          INT,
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
        IF ISNULL(@iIdCliente, 0) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage, -1 AS iIdUnidad;
            RETURN;
        END

        -- Validar que el operador asignado pertenezca al mismo Cliente
        IF (@iIdOperadorAsignado IS NOT NULL AND @iIdOperadorAsignado > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperadorAsignado AND iIdCliente = @iIdCliente)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su cliente.' AS vchMessage, -1 AS iIdUnidad;
                RETURN;
            END
        END
        ELSE SET @iIdOperadorAsignado = NULL;

        SET @vchIMEI = NULLIF(LTRIM(RTRIM(@vchIMEI)), '');

        BEGIN TRANSACTION;

        IF (@iIdUnidad <= 0)
        BEGIN
            -- Validar límite comercial de unidades del Cliente
            DECLARE @iLimite INT, @iActuales INT;
            SELECT @iLimite = iLimiteUnidades FROM [GCIA].[Clientes] WHERE iIdCliente = @iIdCliente;
            SELECT @iActuales = COUNT(1) FROM [GCIA].[Unidades] WHERE iIdCliente = @iIdCliente AND bHabilitado = 1;

            IF (@iActuales >= @iLimite)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult,
                       CONCAT('Ha alcanzado el límite contratado de ', @iLimite, ' unidades. Contacte a soporte para ampliar su plan.') AS vchMessage,
                       -1 AS iIdUnidad;
                RETURN;
            END

            INSERT INTO [GCIA].[Unidades]
                (iIdCliente, iIdTipoUnidad, iIdOperadorAsignado, vchNumeroEconomico, vchPlacas, vchMarca, vchModelo,
                 smAnio, vchColor, vchVIN, vchNumeroMotor, vchIMEI, vchTelefonoSimGPS, vchAseguradora, vchPolizaSeguro,
                 dtVigenciaPoliza, vchEstatusOperativo, bHabilitado, iIdUsuarioAlta)
            VALUES
                (@iIdCliente, @iIdTipoUnidad, @iIdOperadorAsignado, @vchNumeroEconomico, UPPER(LTRIM(RTRIM(@vchPlacas))),
                 @vchMarca, @vchModelo, @smAnio, @vchColor, @vchVIN, @vchNumeroMotor, @vchIMEI, @vchTelefonoSimGPS,
                 @vchAseguradora, @vchPolizaSeguro, @dtVigenciaPoliza, @vchEstatusOperativo, @bHabilitado, @iIdUsuarioOperacion);

            SET @iIdUnidad = SCOPE_IDENTITY();

            -- Inicializar odómetro en 0
            INSERT INTO [GCIA].[ContadorKilometraje] (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdCliente, @iIdUnidad, 0, 'Inicial');

            -- Si el IMEI estaba en cuarentena, retirarlo de cuarentena
            IF @vchIMEI IS NOT NULL
                DELETE FROM [GCIA].[TrackingGPS_TramasNoAsignadas] WHERE vchIMEI = @vchIMEI;
        END
        ELSE
        BEGIN
            -- Guardia anti-IDOR: verificar que la unidad pertenezca al Cliente
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage, -1 AS iIdUnidad;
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
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);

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
-- Propósito: Ingesta GPS desde Worker (Traccar/SinoTrack). Resuelve Unidad + Cliente por
--            IMEI, envía IMEIs desconocidos a cuarentena (NUNCA a Unidad #1), actualiza
--            snapshot de Torre de Control, acumula odómetro y evalúa alertas preventivas.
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
    @flNivelBateria     FLOAT = NULL,
    @dtFechaRegistroUTC DATETIME2(0) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaRegistroUTC IS NULL SET @dtFechaRegistroUTC = SYSUTCDATETIME();
    SET @vchIMEI = LTRIM(RTRIM(ISNULL(@vchIMEI, '')));

    DECLARE @iIdUnidad INT = -1, @iIdCliente INT = -1, @vchPlacas VARCHAR(20) = '',
            @vchEmailAlertas VARCHAR(150) = '', @iIdHistorico BIGINT = -1,
            @flKmAcumulado FLOAT = 0, @bAlertaMant BIT = 0, @vchDetalleAlerta VARCHAR(500) = '';

    BEGIN TRY
        SELECT TOP 1
            @iIdUnidad = u.iIdUnidad,
            @iIdCliente = u.iIdCliente,
            @vchPlacas = u.vchPlacas,
            @vchEmailAlertas = COALESCE(NULLIF(cl.vchEmailAlertas, ''), cl.vchEmail, '')
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
        WHERE u.vchIMEI = @vchIMEI
          AND u.bHabilitado = 1
          AND cl.bActivo = 1;

        -- IMEI no registrado: enviar a cuarentena y NO contaminar ninguna unidad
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
                   CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdCliente,
                   CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
                   '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
            RETURN;
        END

        BEGIN TRANSACTION;

        -- 1. Insertar en histórico particionable por Cliente
        INSERT INTO [GCIA].[TrackingGPS_Historico]
            (iIdCliente, iIdUnidad, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchAlarma, flNivelBateria, dtFechaRegistroUTC)
        VALUES
            (@iIdCliente, @iIdUnidad, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @flNivelBateria, @dtFechaRegistroUTC);

        SET @iIdHistorico = SCOPE_IDENTITY();

        -- 2. Actualizar Snapshot de Última Posición (Torre de Control < 5ms)
        MERGE [GCIA].[TrackingGPS_UltimaPosicion] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED AND @dtFechaRegistroUTC >= tgt.dtFechaRegistroUTC THEN
            UPDATE SET iIdCliente = @iIdCliente, iIdUltimoHistorico = @iIdHistorico,
                       flLatitud = @flLatitud, flLongitud = @flLongitud, flRumbo = @flRumbo,
                       flVelocidad = @flVelocidad, mNivelCombustible = @mNivelCombustible,
                       bEstadoMotor = @bEstadoMotor, vchUltimaAlarma = @vchAlarma,
                       dtFechaRegistroUTC = @dtFechaRegistroUTC
        WHEN NOT MATCHED THEN
            INSERT (iIdUnidad, iIdCliente, iIdUltimoHistorico, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchUltimaAlarma, dtFechaRegistroUTC)
            VALUES (@iIdUnidad, @iIdCliente, @iIdHistorico, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @dtFechaRegistroUTC);

        -- 3. Acumular odómetro GPS (ignorar saltos absurdos > 50 km en una sola trama)
        DECLARE @flDeltaKm FLOAT = CASE WHEN @flDistanciaMetros > 0 AND @flDistanciaMetros <= 50000 THEN (@flDistanciaMetros / 1000.0) ELSE 0 END;

        MERGE [GCIA].[ContadorKilometraje] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED THEN
            UPDATE SET flKilometrajeAcumulado = tgt.flKilometrajeAcumulado + @flDeltaKm,
                       vchFuenteActualizacion = 'GPS',
                       dtUltimaActualizacionUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdCliente, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdCliente, @iIdUnidad, @flDeltaKm, 'GPS');

        SELECT @flKmAcumulado = flKilometrajeAcumulado FROM [GCIA].[ContadorKilometraje] WHERE iIdUnidad = @iIdUnidad;

        -- 4. Evaluar si se disparó una nueva alerta de mantenimiento preventivo
        SELECT TOP 1
            @bAlertaMant = 1,
            @vchDetalleAlerta = CONCAT(vchNombreServicio, ' (',
                CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END,
                ': ', CAST(ROUND(@flKmAcumulado, 1) AS VARCHAR(20)), ' / ', CAST(ROUND(flKmProximoServicio, 1) AS VARCHAR(20)), ' km)')
        FROM [GCIA].[Unidades_Planes_Mantenimiento]
        WHERE iIdUnidad = @iIdUnidad AND iIdCliente = @iIdCliente AND bActivo = 1
          AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado)
          AND (dtUltimaAlertaEnviadaUTC IS NULL OR DATEDIFF(HOUR, dtUltimaAlertaEnviadaUTC, SYSUTCDATETIME()) >= 24);

        IF @bAlertaMant = 1
        BEGIN
            UPDATE [GCIA].[Unidades_Planes_Mantenimiento]
            SET dtUltimaAlertaEnviadaUTC = SYSUTCDATETIME(),
                vchUltimoEstatusAlertado = CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END
            WHERE iIdUnidad = @iIdUnidad AND iIdCliente = @iIdCliente AND bActivo = 1
              AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Trama GPS procesada.' AS vchMessage,
               @iIdHistorico AS iIdHistorico, @iIdUnidad AS iIdUnidad, @iIdCliente AS iIdCliente,
               @flKmAcumulado AS flKilometrajeAcumulado, @bAlertaMant AS bAlertaMantenimiento,
               @vchDetalleAlerta AS vchDetalleAlerta, @vchEmailAlertas AS vchEmailAlertas, @vchPlacas AS vchPlacas;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveTrackingData: ', ERROR_MESSAGE()) AS vchMessage,
               CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdCliente,
               CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
               '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTorreControlUltimasPosiciones]
-- Propósito: Consulta ultrarrápida desde snapshot UltimaPosicion, 100% aislada por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTorreControlUltimasPosiciones]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        ISNULL(up.iIdUltimoHistorico, 0) AS iIdHistorico,
        u.iIdUnidad,
        u.iIdCliente,
        cl.vchNombreComercial AS vchNombreCliente,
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
    INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdCliente = u.iIdCliente
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    WHERE u.bHabilitado = 1
      AND ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR u.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND u.iIdCliente = @iIdCliente))
    ORDER BY bEnLinea DESC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTrackingHistoricoRuta]
-- Propósito: Consulta recorrido histórico por fechas o últimas N posiciones con guardia Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTrackingHistoricoRuta]
(
    @iIdCliente        INT,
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
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente)
    )
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage;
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
          AND (@bEsSuperAdmin = 1 OR h.iIdCliente = @iIdCliente)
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
-- Propósito: Registra o actualiza incidencias operativas diarias con aislamiento por Cliente.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveBitacoraIncidencia]
(
    @iIdBitacoraIncidencia INT,
    @iIdCliente            INT,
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
        -- Validar pertenencia de la unidad al Cliente
        IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su cliente.' AS vchMessage,
                   -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas;
            RETURN;
        END

        -- Validar operador (si se especifica) del mismo Cliente
        IF (@iIdOperador IS NOT NULL AND @iIdOperador > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperador AND iIdCliente = @iIdCliente)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas;
                RETURN;
            END
        END
        ELSE SET @iIdOperador = NULL;

        BEGIN TRANSACTION;

        IF @iIdBitacoraIncidencia <= 0
        BEGIN
            INSERT INTO [GCIA].[BitacoraIncidencias]
                (iIdCliente, iIdUnidad, iIdOperador, iIdTipoIncidencia, vchSeveridad, vchEstatus,
                 vchTitulo, vchDescripcion, dtFechaIncidenciaUTC, flKilometraje, flLatitud, flLongitud,
                 mCostoEstimado, vchUrlEvidencia, iIdUsuarioAlta)
            VALUES
                (@iIdCliente, @iIdUnidad, @iIdOperador, @iIdTipoIncidencia, @vchSeveridad, 'Abierta',
                 @vchTitulo, @vchDescripcion, @dtFechaIncidenciaUTC, @flKilometraje, @flLatitud, @flLongitud,
                 @mCostoEstimado, @vchUrlEvidencia, @iIdUsuarioOperacion);

            SET @iIdBitacoraIncidencia = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[BitacoraIncidencias] WHERE iIdBitacoraIncidencia = @iIdBitacoraIncidencia AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la incidencia no pertenece a su cliente.' AS vchMessage,
                       -1 AS iIdBitacoraIncidencia, '' AS vchEmailAlertas, '' AS vchPlacas;
                RETURN;
            END

            UPDATE [GCIA].[BitacoraIncidencias] WITH(ROWLOCK)
            SET iIdTipoIncidencia = @iIdTipoIncidencia,
                iIdOperador       = @iIdOperador,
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
              AND (@bEsSuperAdmin = 1 OR iIdCliente = @iIdCliente);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Incidencia guardada correctamente.' AS vchMessage,
               @iIdBitacoraIncidencia AS iIdBitacoraIncidencia,
               COALESCE(NULLIF(cl.vchEmailAlertas, ''), cl.vchEmail, '') AS vchEmailAlertas,
               u.vchPlacas AS vchPlacas
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Clientes] cl WITH(NOLOCK) ON u.iIdCliente = cl.iIdCliente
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
-- Propósito: Consulta incidencias filtradas por Cliente, unidad, estatus y severidad.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetBitacoraIncidencias]
(
    @iIdCliente    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad     INT = -1,
    @vchEstatus    VARCHAR(20) = '',
    @vchSeveridad  VARCHAR(20) = ''
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdCliente, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Cliente inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        i.iIdBitacoraIncidencia,
        i.iIdCliente,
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
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdCliente <= 0 OR i.iIdCliente = @iIdCliente))
           OR (@bEsSuperAdmin = 0 AND i.iIdCliente = @iIdCliente))
      AND (@iIdUnidad <= 0 OR i.iIdUnidad = @iIdUnidad)
      AND (@vchEstatus = '' OR i.vchEstatus = @vchEstatus)
      AND (@vchSeveridad = '' OR i.vchSeveridad = @vchSeveridad)
    ORDER BY i.dtFechaIncidenciaUTC DESC;
END
GO
```

*(En fase de implementación se completarán en el mismo archivo SQL los SPs espejo con idéntica guardia `@iIdCliente`/`@bEsSuperAdmin`: `spSaveCliente`, `spCambiarEstatusCliente`, `spGetOperadores`, `spSaveOperador`, `spGetUsuarios`, `spSaveUsuario`, `spGetBitacoraCombustible`, `spSaveBitacoraCombustible`, `spGetBitacoraMantenimiento`, `spSaveBitacoraMantenimiento` con reinicio automático de plan, `spGetPlanesMantenimiento`, `spSavePlanMantenimiento`, `spGetContadorKilometraje`, `spSaveContadorKilometraje`, `spGetTrackingLinks`, `spSaveTrackingLink`, `spDeleteTrackingLink`, `spGetDashboardResumenCliente`, `spGetTramasNoAsignadas`, `spSaveRefreshToken`, `spValidateAndRotateRefreshToken` y `spRevokeRefreshToken`.)*

---

## 4. Contratos en Capa `.Share` (`Objects` y `DtoModels`)

Todos los modelos en `GeoConecta.Share` se alinean 1:1 en nombre y tipo con las columnas de `[GCIA]`, **eliminando por completo** cualquier referencia a `TenantsModulo`, `TenantResumen`, `TenantUsuario`, `iIdTenant`, `Proveedores_Unidades_Vehiculares`, `Proveedores_Contactos` y `Proveedores_Operadores`.

### 4.1 `Objects` (Entidades compartidas API ↔ PWA)
- **`GeoConecta.Share/Objects/ClientesModulo/ClienteResumen.cs`** *(reemplaza `TenantsModulo/TenantResumen.cs`)*: `iIdCliente`, `vchRfc`, `vchRazonSocial`, `vchNombreComercial`, `vchEmail`, `vchEmailAlertas`, `vchTelefono`, `vchWeb`, `vchZonaHoraria`, `iLimiteUnidades`, `iLimiteUsuarios`, `vchEstatusSuscripcion`, `bActivo`, `dtFechaAltaUTC`, `iTotalUnidades`, `iTotalUsuarios`, `iIncidenciasAbiertas`.
- **`GeoConecta.Share/Objects/ClientesModulo/ClienteUsuario.cs`** *(reemplaza `TenantsModulo/TenantUsuario.cs`)*: `iIdUsuario`, `iIdCliente`, `vchNombre`, `vchApellido`, `vchEmail`, `vchTelefono`, `vchPuesto`, `vchRol`, `bActivo`, `dtUltimoAccesoUTC`, `dtFechaAltaUTC`, propiedad calculada `NombreCompleto`.
- **`GeoConecta.Share/Objects/ClientesModulo/ClienteModuloItem.cs`** *(Nuevo)*: `iIdModulo`, `vchCodigo`, `vchNombre`, `bActivo`.
- **`GeoConecta.Share/Objects/UnidadesModulo/UnidadVehicular.cs`** *(reemplaza `Proveedores_Unidades_Vehiculares.cs`)*: `iIdUnidad`, `iIdCliente`, `vchNombreCliente`, `iIdTipoUnidad`, `vchTipoUnidad`, `iIdOperadorAsignado`, `vchNombreOperador`, `vchNumeroEconomico`, `vchPlacas`, `vchMarca`, `vchModelo`, `smAnio`, `vchColor`, `vchVIN`, `vchNumeroMotor`, `vchIMEI`, `vchTelefonoSimGPS`, `vchAseguradora`, `vchPolizaSeguro`, `dtVigenciaPoliza`, `vchEstatusOperativo`, `bHabilitado`, `dtFechaAltaUTC`, `flKilometrajeActual`, `bEnLinea`.
- **`GeoConecta.Share/Objects/OperadoresModulo/Operador.cs`** *(reemplaza `Personas` + `Proveedores_Operadores`)*: `iIdOperador`, `iIdCliente`, `iIdUsuario`, `vchNombreCompleto`, `vchTelefono`, `vchCurp`, `vchLicenciaNumero`, `vchLicenciaTipo`, `dtLicenciaVigencia`, `vchTipoSangre`, `vchContactoEmergencia`, `vchTelefonoEmergencia`, `bHabilitado`.
- **`GeoConecta.Share/Objects/UsuariosModulo/Usuario.cs`**: `iIdUsuario`, `iIdCliente`, `vchNombreCliente`, `vchNombre`, `vchApellido`, `vchEmail`, `vchTelefono`, `vchPuesto`, `vchRol`, `bRequiereCambioPassword`, `bActivo`, `dtUltimoAccesoUTC`, `dtFechaAltaUTC`.
- **`GeoConecta.Share/Objects/BitacoraModulo/BitacoraIncidencia.cs`** *(Nuevo)*: `iIdBitacoraIncidencia`, `iIdCliente`, `iIdUnidad`, `vchPlacas`, `vchMarcaModelo`, `iIdOperador`, `vchNombreOperador`, `iIdTipoIncidencia`, `vchTipoIncidencia`, `vchSeveridad`, `vchEstatus`, `vchTitulo`, `vchDescripcion`, `dtFechaIncidenciaUTC`, `flKilometraje`, `flLatitud`, `flLongitud`, `mCostoEstimado`, `vchResolucion`, `vchUrlEvidencia`, `vchReportadoPor`, `dtFechaAltaUTC`, `dtFechaCierreUTC`.
- **`GeoConecta.Share/Objects/BitacoraModulo/BitacoraCombustible.cs`**: reemplaza `iIdTenant`/`iId_Unidad_Vehicular` por `iIdCliente`/`iIdUnidad`; agrega `iIdOperador`, `vchNombreOperador`, `mPrecioPorLitro`, `vchEstacion`, `vchFolioTicket`, `vchUrlComprobante`, `vchObservaciones`, `bAnomaliaDetectada`.
- **`GeoConecta.Share/Objects/BitacoraModulo/BitacoraMantenimiento.cs`**: reemplaza `iIdTenant`/`iId_Unidad_Vehicular` por `iIdCliente`/`iIdUnidad`; agrega `iIdPlanMantenimiento`, `vchTallerOProveedor`, `vchUrlComprobante`.
- **`GeoConecta.Share/Objects/TrackingModulo/TorreControl_Unidad.cs`**: actualiza PK a `iIdUnidad`, reemplaza `iIdTenant` → `iIdCliente` y `vchNombreTenant` → `vchNombreCliente`, agrega `vchNumeroEconomico`, `vchNombreOperador`, `vchEstatusOperativo`, `flKilometrajeActual`.
- **`GeoConecta.Share/Objects/TrackingModulo/TramaNoAsignada.cs`** *(Nuevo — SuperAdmin)*: `iIdTramaNoAsignada`, `vchIMEI`, `flUltimaLatitud`, `flUltimaLongitud`, `flUltimaVelocidad`, `iTotalTramas`, `dtPrimeraTramaUTC`, `dtUltimaTramaUTC`.
- **`GeoConecta.Share/Objects/DashboardModulo/DashboardResumenCliente.cs`** *(Nuevo)*: `iIdCliente`, `iTotalUnidades`, `iUnidadesEnLinea`, `iUnidadesEnTaller`, `iIncidenciasAbiertas`, `iIncidenciasCriticas`, `iAlertasMantenimientoVencidas`, `iAlertasMantenimientoProximas`, `mGastoCombustibleMes`, `mGastoMantenimientoMes`, `flRendimientoPromedioKmL`.

### 4.2 `DtoModels` (Peticiones y Respuestas)
- **`AuthModulo`**: `DtoLoginRequest`, `DtoLoginResponse` (`vchToken`, `vchRefreshToken`, `dtExpiracion`, `iIdUsuario`, `iIdCliente`, `vchNombreCliente`, `vchEstatusSuscripcion`, `vchRol`, `bRequiereCambioPassword`, `LstModulosPermitidos`), `DtoRefreshTokenRequest` (`vchRefreshToken`), `DtoLogoutRequest`, `DtoCambiarPassword`.
- **`ClientesModulo`** *(reemplaza `TenantsModulo`)*: `DtoGetClientes` (`iIdCliente`, `vchTextoBusqueda`), `DtoSaveCliente`, `DtoSaveAltaClienteCompleto` (incluye `List<DtoModuloAsignacion> LstModulos`), `DtoGetClienteUsuarios`, `DtoGetClienteModulos`, `DtoSaveClienteModulos` (`iIdCliente`, `List<DtoModuloAsignacion> LstModulos`), `DtoCambiarEstatusCliente`.
- **`UnidadesModulo`**: `DtoGetUnidades` (`iIdCliente`, `iIdUnidad`, `vchEstatusOperativo`, `bSoloActivas`), `DtoSaveUnidad` (`iIdCliente`, campos de unidad).
- **`OperadoresModulo`**: `DtoGetOperadores` (`iIdCliente`, `bSoloActivos`), `DtoSaveOperador`.
- **`UsuariosModulo`**: `DtoGetUsuarios` (`iIdCliente`, `bSoloActivos`), `DtoSaveUsuario` (incluye `vchPassword` en texto plano opcional para alta/reset que Domain hashea con PBKDF2), `DtoResetPassword`.
- **`BitacoraModulo`**: `DtoGetBitacoraIncidencias`, `DtoSaveBitacoraIncidencia`, `DtoGetBitacoraCombustible`, `DtoSaveBitacoraCombustible`, `DtoGetBitacoraMantenimiento`, `DtoSaveBitacoraMantenimiento`, `DtoGetPlanesMantenimiento`, `DtoSavePlanMantenimiento`, `DtoGetContadorKilometraje`, `DtoSaveContadorKilometraje`, `DtoAnalizarFlotillaIA`, `DtoChatFlotillaIA`, `DtoGetResumenConsumoIA` (todos con `iIdCliente`).
- **`TrackingModulo`**: `DtoGetTorreControl` (`iIdCliente`), `DtoGetTrackingHistoricoRuta` (`iIdCliente`, `iIdUnidad`, `dtFechaInicioUTC`, `dtFechaFinUTC`, `iTop`), `DtoGetTrackingLinks`, `DtoSaveTrackingLink`, `DtoDeleteTrackingLink`, `DtoGetTramasNoAsignadas`.
- **`DashboardModulo`**: `DtoGetDashboardResumen` (`iIdCliente`).

---

## 5. Capa `.API` (Infrastructure Repository, Domain, Mapper y Controllers `Post...`)

Siguiendo estrictamente `PlantillaPWA/AGENTS.md` y Metodología Engrama:
- **Todo controlador** usa `[Route("api/[controller]")]` y **únicamente `[HttpPost("Post...")]`** (sin nombres de DTO en la ruta, sin `[HttpGet]`).
- **Todo repositorio** inyecta únicamente `IDapperManagerHelper` y pasa siempre `shema: "GCIA"`.
- **Ninguna regla de negocio en Controllers**; los controladores son delgados y delegan al Domain inyectando `IClienteContext` + `MapperHelper` + `IResponseHelper`.
- **TVP Engrama (`DT_ModuloAsignacion`)**: las propiedades `IEnumerable<DT_ModuloAsignacion>` en `spSaveAltaClienteCompleto.Request` y `spSaveClienteModulos.Request` se inicializan siempre con lista vacía (`new List<DT_ModuloAsignacion>()`) y se envían con `GetWithListAsync` (nunca `null`).

### 5.1 Componentes Transversales de Seguridad (Nuevos / Refactorizados)
1. **`Helpers/Security/IClienteContext.cs` + `ClienteContext.cs`** *(reemplaza `ClaimsPrincipalExtensions.GetTenantId()`)*:
   - Expone `int UserId`, `int? ClienteId`, `string Role`, `string ClienteStatus`, `bool IsSuperAdmin`, `bool IsAdminCliente`, `bool IsOperativo`, `bool IsSoloLectura`.
   - Lee el claim **`cliente_id`** (nunca `return 1`).
   - Método `int RequireClienteId()`: lanza `UnauthorizedAccessException` si `!IsSuperAdmin && (!ClienteId.HasValue || ClienteId.Value <= 0)` (fail-closed absoluto).
   - Método `int ResolveTargetClienteId(int requestedClienteId)`: si `IsSuperAdmin`, permite `requestedClienteId` (`<= 0` significa consulta global); para cualquier otro rol **siempre retorna `RequireClienteId()`**.
2. **`Helpers/Security/IPasswordHasherService.cs` + `Pbkdf2PasswordHasherService.cs`**:
   - Reemplaza los 3 `SHA256` duplicados (`AuthDomain`, `TenantsDomain`, `ProveedoresContactosDomain`). Usa `Rfc2898DeriveBytes.Pbkdf2` con salt de 16 bytes, 100,000 iteraciones y comparación en tiempo constante (`CryptographicOperations.FixedTimeEquals`).
3. **`Helpers/Security/ModuleGateMiddleware.cs`**:
   - Actualizado para leer el claim **`cliente_status`** (reemplazando `tenant_status`) y rechazar con HTTP 403 cuando el estado sea `Suspendida`, `Cancelada` o `Inactiva` (excepto `/api/auth/postlogout`).
4. **`Program.cs` (API)**:
   - Elimina secreto JWT hardcodeado; exige `Jwt:Key` válido (>= 32 bytes) al arranque.
   - Cambia CORS a orígenes explícitos de `appsettings.json` (`Cors:AllowedOrigins`).
   - Registra `IClienteContext` → `ClienteContext`, `IPasswordHasherService` → `Pbkdf2PasswordHasherService`, `IClientesDomain` → `ClientesDomain`, `IClientesRepository` → `ClientesRepository`, `IOperadoresDomain`/`IOperadoresRepository`, `IDashboardDomain`/`IDashboardRepository`.
   - Retira registros obsoletos de `ITenantsDomain`, `ITenantsRepository`, `IEntitlementsDomain`, `IEntitlementsRepository`, `IProveedoresDomain`, `IProveedoresContactosDomain`, `IPersonasDomain`.

### 5.2 Mapa de Controladores, Rutas `Post...`, Repositorios y Políticas de Autorización

| Controlador | Autorización Base | Endpoints (`POST api/{Controller}/Post...`) | Reglas de Seguridad / Domain / Repository (`shema: "GCIA"`) |
|---|---|---|---|
| `AuthController` | `[AllowAnonymous]` / `[Authorize]` | `PostLogin`, `PostRefreshToken`, `PostLogout`, `PostCambiarPassword` | Emite JWT con claims `cliente_id`, `cliente_name`, `cliente_status`, `role`, `modulos`. `PostRefreshToken` valida token opaco hasheado en `Usuarios_RefreshTokens` y lo rota; **elimina `ReadJwtToken` sin firma**. |
| **`ClientesController`** *(reemplaza `TenantsController` y `EntitlementsController`)* | `[Authorize(Roles = "SuperAdmin")]` | `PostGetClientesResumen`, `PostSaveAltaClienteCompleto`, `PostSaveCliente`, `PostCambiarEstatusCliente`, `PostGetClienteUsuarios`, `PostGetClienteModulos`, `PostSaveClienteModulos`, `PostGetModulosCatalogo`, `PostEnviarCorreoPrueba` | `ClientesRepository` llama a `spGetClientesResumen`, `spSaveAltaClienteCompleto` (`GetWithListAsync` con `DT_ModuloAsignacion`), `spSaveCliente`, `spGetClienteUsuarios`, `spGetClienteModulos`, `spSaveClienteModulos`. `ClientesDomain` hashea la contraseña del `AdminCliente` con `IPasswordHasherService`. |
| `UnidadesController` | `[Authorize(Policy = "Modulo.MOD_UNIDADES")]` | `PostGetUnidades`, `PostSaveUnidad` | `PostSaveUnidad` restringido a `AdminCliente,SuperAdmin` (`Operativo` y `SoloLectura` solo consultan). Inyecta `iIdCliente = _clienteContext.ResolveTargetClienteId(...)` y `bEsSuperAdmin`. |
| `OperadoresController` *(reemplaza `PersonasController`)* | `[Authorize(Policy = "Modulo.MOD_UNIDADES")]` | `PostGetOperadores`, `PostSaveOperador` | Cierra la brecha anónima de `PersonasController`. Escritura solo `AdminCliente,SuperAdmin`. |
| `UsuariosController` | `[Authorize(Roles = "SuperAdmin,AdminCliente")]` | `PostGetUsuarios`, `PostSaveUsuario`, `PostResetPassword` | `AdminCliente` **nunca** puede asignar `vchRol = "SuperAdmin"` ni ver/editar usuarios fuera de su `iIdCliente`. `UsuariosDomain` hashea contraseñas con `IPasswordHasherService`. |
| `BitacoraController` | `[Authorize(Policy = "Modulo.MOD_BITACORA")]` | `PostGetBitacoraIncidencias`, `PostSaveBitacoraIncidencia`, `PostGetBitacoraCombustible`, `PostSaveBitacoraCombustible`, `PostGetBitacoraMantenimiento`, `PostSaveBitacoraMantenimiento`, `PostGetPlanesMantenimiento`, `PostSavePlanMantenimiento`, `PostGetContadorKilometraje`, `PostSaveContadorKilometraje`, `PostAnalizarFlotillaIA`, `PostChatFlotillaIA`, `PostGetResumenConsumoIA` | `Operativo` puede registrar incidencias, combustible y mantenimiento; `SoloLectura` bloqueado en `PostSave*`. Incidencias `Alta`/`Critica` envían correo automático a `vchEmailAlertas` del Cliente. |
| `TrackingController` | `[Authorize(Policy = "Modulo.MOD_TRACKING")]` | `PostGetTorreControl`, `PostGetTrackingHistoricoRuta`, `PostGetTrackingLinks`, `PostSaveTrackingLink`, `PostDeleteTrackingLink`, `PostGetTramasNoAsignadas` *(solo `SuperAdmin`)*, `PostGetParametroPorAlias` | `PostGetTrackingHistoricoRuta` exige `iIdCliente` y validación anti-IDOR en API y SP. Se retira `TrackingGPS_Monitoreos` sin uso real. |
| `DashboardController` *(Nuevo)* | `[Authorize]` | `PostGetDashboardResumen` | Retorna `DashboardResumenCliente` filtrado por `_clienteContext.ResolveTargetClienteId(...)` en una sola llamada. |
| `CatalogosController` | `[Authorize]` | `PostGetCatalogos`, `PostGetGrupos` (`SuperAdmin`), `PostSaveGrupos` (`SuperAdmin`), `PostSaveCatalogos` (`SuperAdmin`) | Lectura de catálogos para combos del cliente; escritura solo `SuperAdmin`. |
| `AzureBlobController` | `[Authorize]` | `UploadDocument` (validado), `PostSaveImagenRegistro` | Valida MIME (`image/jpeg`, `image/png`, `image/webp`, `application/pdf`), tamaño `<= 5 MB`, guarda bajo ruta **`cliente-{ClienteId}/{modulo}/{guid}{ext}`** y persiste `iIdCliente` en `ImagenesRegistro`. |

*(Se eliminan por completo `TenantsController`, `EntitlementsController`, `PersonasController`, `ProveedoresController` y `ProveedoresContactosController` junto con los `[HttpGet]` y el auto-registro anónimo `PostSaveTenantRegistration`.)*

---

## 6. Pantallas y Flujos Blazor PWA / Worker

### 6.1 Reestructura de Navegación y Experiencia de Usuario (`GeoConecta.PWA`)
Se corrige [MainLayout.razor](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Shared/MainLayout.razor) eliminando mojibake (`MÃ³dulos`, `SesiÃ³n`), el botón público `/registro-tenant`, el carrito `/mi-suscripcion`, la regla insegura `if (!AuthStateProvider.IsAuthenticated) return true;` en `PuedeAccederModulo` y todas las referencias a `Tenant` (`TenantName`, `RequestTenants`, `AbrirTenantsEnTab`, `MainTenants`). Se sustituye por el módulo **`Modules/ClientesModulo/`** (`MainClientes`, `GridClientes`, `FormCliente`, `WizardAltaCliente`) y **3 experiencias claras según el rol**:

1. **Consola `SuperAdmin` (Dirección / Patrón)**:
   - **Clientes (`WorkspaceService.RequestClientes` → `AbrirClientesEnTab`)**: Tabla de clientes con estado, unidades usadas vs límite (`4 / 25`), usuarios activos e incidencias abiertas + botón **"Nuevo Cliente (Wizard 1 Paso)"** + gestión de módulos por cliente (`PostSaveClienteModulos`) y suspensión/reactivación (`PostCambiarEstatusCliente`).
   - **Dispositivos GPS en Cuarentena**: Lista de IMEIs que están transmitiendo a Traccar sin estar vinculados a ninguna unidad, con acción directa **"Asignar a Unidad / Cliente"**.
   - **Selector de Contexto de Soporte**: Permite elegir Cliente A o Cliente B con un banner visible (`Modo Soporte: Viendo datos de [Cliente X]`) para jamás mezclar contextos.
   - **Catálogos Globales & Parámetros SMTP/IA**.
2. **Portal `AdminCliente` (Dueño / Jefe de Flotilla del Cliente)**:
   - **Dashboard Ejecutivo (`/`)**: 4 tarjetas KPI (*Unidades En Línea*, *Incidencias Abiertas*, *Alertas Preventivas*, *Gasto Combustible + Mantenimiento del Mes*), tabla de vencimientos próximos (pólizas de seguro y licencias) y accesos directos.
   - **Torre de Control GPS**:
     - Mapa en vivo conectado a SignalR con JWT (`?access_token=...`) suscrito únicamente al grupo **`cliente_{id}`**.
     - Lista lateral con búsqueda por placas/económico/chofer, badge En Línea/Sin señal, motor ON/OFF, velocidad y odómetro.
     - **Panel de Historial de Recorridos mejorado**: filtros rápidos (*Hoy*, *Ayer*, *7 días*, *Rango personalizado* o últimas 20/50/100 posiciones), resumen del recorrido (km, velocidad máx., paradas) y timeline clickeable.
     - **Enlaces Temporales de Rastreo**: generar y revocar links compartibles con vigencia y destinatario.
   - **Mi Flotilla (Unidades + Operadores)**:
     - Pestaña *Unidades*: Grid limpio + Formulario con pestañas (*Datos Vehículo*, *Dispositivo GPS IMEI*, *Seguro y Estatus*) + botón para abrir Ficha 360° de la unidad.
     - Pestaña *Operadores / Choferes*: CRUD directo con semáforo de vigencia de licencia.
   - **Bitácora Operativa** (4 pestañas ordenadas):
     - *Incidencias* (filtro por estatus/severidad, flujo `Abierta → EnAtencion → Resuelta → Cerrada`, visor de foto de evidencia).
     - *Combustible* (cálculo automático km/L, badge rojo si `bAnomaliaDetectada`, foto de ticket adjunta).
     - *Mantenimientos* (opción "Vincular a Plan Preventivo" para reinicio automático de km, campo `vchTallerOProveedor`).
     - *Odómetro & Planes Preventivos* (semáforo `OK / PROXIMO / VENCIDO`, calibración de odómetro).
   - **Mi Equipo (Contactos Operativos / Usuarios)**: Alta de contactos operativos (`Operativo` o `SoloLectura`), reseteo de contraseña y activación/desactivación dentro de su propio Cliente.
   - **Copiloto IA**: Análisis de rendimiento, costos e incidencias estrictamente con datos de su Cliente.
3. **Vista `Operativo` (Contacto Operativo — Optimizada para Móvil y Escritorio)**:
   - Al entrar, muestra un **Tablero Operativo Rápido** con 3 acciones grandes:
     - **"Reportar Incidencia"** (elige unidad, severidad, descripción, toma/sube foto desde el celular).
     - **"Registrar Carga de Combustible"** (elige unidad, litros, monto, odómetro, sube foto del ticket).
     - **"Ver Mapa en Vivo"** (Torre de Control solo de las unidades de su cliente).
   - Oculta totalmente menús administrativos (`Mi Equipo`, `Clientes`, `Catálogos`).

### 6.2 Correcciones Técnicas en `GeoConecta.PWA` y `GeoConecta.Worker`
- **PWA (`Program.cs`, `CustomAuthenticationStateProvider.cs`, `WorkspaceService.cs`, `MainTracking.cs`)**:
  - Externalizar `ApiBaseUrl` y `WorkerSignalRUrl` (en **HTTPS/WSS**) en `wwwroot/appsettings.json` y `appsettings.Production.json` (eliminar `https://localhost:7196/` y `http://47.88.77.183:5054/hubs/tracking` hardcodeados).
  - En `CustomAuthenticationStateProvider`: reemplazar `TenantId`/`TenantName`/`TenantStatus` por **`ClienteId`**, **`ClienteName`** y **`ClienteStatus`** leyendo los claims `cliente_id`, `cliente_name` y `cliente_status`; guardar y rotar `refreshToken` de forma segura.
  - En `WorkspaceService`: reemplazar `OnTenantsRequest`/`RequestTenants()` por **`OnClientesRequest`/`RequestClientes()`** y retirar `OnProveedoresRequest`/`RequestProveedores()`.
  - En `MainTracking.InitializeSignalRAsync()`: pasar `options.AccessTokenProvider = () => _authStateProvider.GetTokenAsync()`, actualizar `DtoGetTrackingData` con `iIdCliente` e `iIdUnidad`, y filtrar defensivamente: si `!IsSuperAdmin && trama.iIdCliente != AuthStateProvider.ClienteId` se descarta y **jamás** se insertan unidades desconocidas en `LstTorreControl`.
  - Migrar `PageTracking.razor.cs` a `BaseMenuCommands + MenuItemsFactory`, garantizar codificación UTF-8 sin mojibake en `MainLayout.razor` y ejecutar `DisposeAsync()` del `HubConnection` al cerrar sesión (`CerrarSesionAsync`).
- **Worker (`GeoConecta.Worker/Program.cs`, `TrackingHub.cs`, `GpsIngestionController.cs`)**:
  - Configurar `AddAuthentication(JwtBearerDefaults.AuthenticationScheme)` con la misma configuración `Jwt:Key/Issuer/Audience`, soportando `OnMessageReceived` para extraer `access_token` del querystring en `/hubs/tracking`, y configurar orden correcto del pipeline (`UseCors` → `UseAuthentication` → `UseAuthorization`).
  - Proteger `TrackingHub` con `[Authorize]` y en `OnConnectedAsync()` leer `cliente_id` / `role` y agregar la conexión al grupo **`cliente_{clienteId}`** (o `"superadmin_global"` para `SuperAdmin`). Si un usuario no `SuperAdmin` carece de `cliente_id > 0`, abortar la conexión (`Context.Abort()`).
  - Proteger `GpsIngestionController.PostIngestTrackingData` validando el header `X-Webhook-Secret` en tiempo constante contra `Configuration["Traccar:WebhookSecret"]`.
  - Adaptar `spSaveTrackingDataRequest`/`spSaveTrackingDataResult` al nuevo contrato (`iIdUnidad`, `iIdCliente`, `flNivelBateria`, `vchAlarma`, `vchEmailAlertas`) y emitir SignalR **únicamente** a `_hubContext.Clients.Groups($"cliente_{data.iIdCliente}", "superadmin_global").SendAsync("ReceiveTrackingUpdate", signalRPayload)` solo cuando `data.bResult && data.iIdCliente > 0`.

---

## 7. Plan de Pruebas E2E Playwright

Este plan se automatizará en `D:\Proyectos\Test Proyecto` con `agente-qa-e2e` usando **3 identidades reales sembradas en pruebas**: `SuperAdmin`, `AdminClienteA` / `OperativoA` (`iIdCliente = 1`) y `AdminClienteB` / `OperativoB` (`iIdCliente = 2`).

### 7.1 Suite Crítica de Aislamiento Entre Clientes (Bloqueante para Salida a Producción)
1. **Aislamiento de Unidades y Operadores (UI + API):**
   - `AdminClienteA` crea unidad `AAA-001` (IMEI `111111111111111`) y operador `Juan A`.
   - `AdminClienteB` crea unidad `BBB-002` (IMEI `222222222222222`) y operador `Pedro B`.
   - Verificar que `AdminClienteA` **nunca** ve `BBB-002` ni `Pedro B` en UI ni en `POST api/Unidades/PostGetUnidades`.
   - **Prueba IDOR directa vía API:** Con el JWT de `AdminClienteA`, invocar `PostSaveUnidad`, `PostGetTrackingHistoricoRuta`, `PostSaveBitacoraCombustible` y `PostSaveBitacoraIncidencia` enviando el `iIdUnidad` de `BBB-002` (y manipulando `iIdCliente: 2` en el body JSON). **Esperado:** el servidor ignora el `iIdCliente` del body y rechaza (`400/403`, `bResult = false`, `"Acceso denegado: la unidad no pertenece a su cliente"`).
2. **Aislamiento de SignalR en Tiempo Real (Prueba del bug original):**
   - Abrir dos contextos de navegador simultáneos: `contextA` logueado como `AdminClienteA` (grupo `cliente_1`) en Torre de Control y `contextB` logueado como `AdminClienteB` (grupo `cliente_2`) en Torre de Control.
   - Enviar webhook GPS simulado a `GeoConecta.Worker` (con `X-Webhook-Secret` válido) para IMEI `222222222222222` (Cliente B).
   - **Esperado:** El marcador se mueve en `contextB` y **NO aparece ninguna unidad nueva ni actualización en `contextA`**.
   - Enviar webhook GPS sin `X-Webhook-Secret` o secreto inválido → **Esperado: `401 Unauthorized`**.
   - Enviar webhook GPS con IMEI desconocido `999999999999999` → **Esperado:** No altera la Unidad #1 de Cliente A; aparece en *Cuarentena de Dispositivos* solo para `SuperAdmin`.
3. **Seguridad de Autenticación, Roles y Claims `cliente_*`:**
   - Verificar en el JWT emitido tras `PostLogin` la presencia de claims `cliente_id`, `cliente_name`, `cliente_status` y ausencia total de `tenant_id`.
   - Intentar `PostRefreshToken` con un JWT forjado sin firma válida o token opaco inexistente → **Esperado: `401 Unauthorized`**.
   - Intentar acceder sin token a `api/Operadores/PostGetOperadores` y `api/AzureBlob/UploadDocument` → **Esperado: `401 Unauthorized`**.
   - Logueado como `OperativoA`, verificar que puede crear una incidencia y una carga de combustible, pero recibe **`403 Forbidden`** al intentar `api/Usuarios/PostSaveUsuario` o `api/Clientes/PostGetClientesResumen`.
   - Logueado como `AdminClienteA`, intentar crear usuario con `vchRol: "SuperAdmin"` → **Esperado: rechazo `400/403`**.
4. **Flujo Operativo End-to-End Completo (Por Cliente):**
   - `SuperAdmin` abre la pestaña **Clientes**, usa el Wizard (`PostSaveAltaClienteCompleto`) para dar de alta al **Cliente C** → inicia sesión `AdminClienteC` → crea unidad + operador + contacto operativo → inicia sesión `OperativoC` → reporta incidencia con foto (subida a `cliente-{id}/incidencias/...`) + carga de combustible → `AdminClienteC` ve la incidencia en Dashboard, la resuelve (`Resuelta`), registra mantenimiento ligado al plan preventivo y verifica que el semáforo vuelva a `OK` → consulta historial de recorrido GPS por rango de fechas.
5. **Suspensión de Cuenta (`ModuleGateMiddleware` con `cliente_status`):**
   - `SuperAdmin` cambia estatus del Cliente B a `Suspendida` (`PostCambiarEstatusCliente`) → verificar que `AdminClienteB` y `OperativoB` reciben bloqueo controlado `403` sin afectar en absoluto la operación del Cliente A.

---

## 8. Estrategia de Ejecución por Fases y Checklist

Para lograr una reestructura limpia, sin rastros de terminología `Tenant`, sin regresiones y lista para vender a los 2 primeros clientes en el menor tiempo posible:

### Fase 1 — Base de Datos Limpia `[GCIA]` (Revisión y Ejecución por Dirección)
- [ ] Depositar script SQL definitivo v2 en `D:\Proyectos\agentes\scripts-sql-pendientes\GeoConecta\20261201_01_Reestructura_Clientes_GCIA_v2.sql` + script de semillas (`SuperAdmin` con `iIdCliente = NULL`, módulos base, grupos/catálogos: Tipos de Unidad, Tipos de Mantenimiento, Tipos de Incidencia, parámetros SMTP/tracking).
- [ ] Dirección revisa y ejecuta el script en SQL Server (activando `@bEjecutarLimpiezaTotal = 1` cuando confirme el reinicio en limpio).

### Fase 2 — Blindaje de Seguridad, `.Share` y `.API` Core (`Clientes` end-to-end)
- [ ] Refactorizar `GeoConecta.Share`: migrar `TenantsModulo` → `ClientesModulo` (`ClienteResumen`, `ClienteUsuario`, `ClienteModuloItem`, DTOs) y actualizar todas las entidades/DTOs a `iIdCliente` / `vchNombreCliente` / `iIdUnidad`.
- [ ] Implementar `IClienteContext` (fail-closed con claim `cliente_id`), `IPasswordHasherService` (PBKDF2), `Usuarios_RefreshTokens`, actualizar `ModuleGateMiddleware` (`cliente_status`) y corregir `AuthController` / `Program.cs` (JWT + CORS).
- [ ] Implementar/actualizar Repositories (`shema: "GCIA"`), Entities (`sp*` + `DT_ModuloAsignacion`), Domains y Controllers (`Post...`): crear `ClientesController`, `OperadoresController`, `DashboardController`; blindar `UnidadesController`, `UsuariosController`, `BitacoraController`, `TrackingController`, `AzureBlobController` y retirar controladores legados (`TenantsController`, `EntitlementsController`, `PersonasController`, `ProveedoresController`, `ProveedoresContactosController`).
- [ ] Verificar `dotnet build` con `0 errores` en `GeoConecta.Share` y `GeoConecta.API` y confirmar 0 referencias remanentes a `iIdTenant` o `TenantsController`.

### Fase 3 — Hardening de `GeoConecta.Worker` (GPS + SignalR Aislado por Cliente)
- [ ] Configurar autenticación JWT en `GeoConecta.Worker/Program.cs` y `[Authorize]` + grupos `cliente_{id}` / `superadmin_global` en `TrackingHub.cs`.
- [ ] Blindar `GpsIngestionController` con `X-Webhook-Secret`, emitir solo a `Groups($"cliente_{data.iIdCliente}", "superadmin_global")` y adaptar al nuevo `spSaveTrackingData` con cuarentena e `iIdCliente`.
- [ ] Verificar `dotnet build` con `0 errores` en `GeoConecta.Worker`.

### Fase 4 — Rediseño UX/UI en `GeoConecta.PWA`
- [ ] Externalizar URLs (`ApiBaseUrl`, `WorkerSignalRUrl`) en `wwwroot/appsettings.json`.
- [ ] Migrar `CustomAuthenticationStateProvider` (`ClienteId`, `ClienteName`, `ClienteStatus`), `WorkspaceService` (`RequestClientes`) y `Modules/TenantsModulo` → `Modules/ClientesModulo` (`MainClientes`, `GridClientes`, `FormCliente`, `WizardAltaCliente`).
- [ ] Reestructurar `MainLayout.razor` por rol (`SuperAdmin`, `AdminCliente`, `Operativo`, `SoloLectura`), corregir codificación UTF-8, migrar `PageTracking` a `MenuItemsFactory` y desconectar SignalR al cerrar sesión.
- [ ] Construir/actualizar pantallas: **Dashboard Ejecutivo**, **Clientes + Wizard Alta de Cliente (`SuperAdmin`)**, **Cuarentena IMEI (`SuperAdmin`)**, **Mi Flotilla (Unidades + Operadores)**, **Bitácora Operativa (Incidencias + Combustible + Mantenimiento + Preventivos)**, **Mi Equipo (Contactos Operativos)** y **Torre de Control GPS con Historial por Fechas**.
- [ ] Actualizar `docs/agentes/handoff-ui.md` y verificar `dotnet build` con `0 errores` en toda la solución.

### Fase 5 — Verificación E2E de Aislamiento y Salida Comercial (2 Clientes)
- [ ] Ejecutar suite Playwright multi-cliente en `D:\Proyectos\Test Proyecto` (`agente-qa-e2e`) validando 0 fugas entre Cliente A (`iIdCliente = 1`) y Cliente B (`iIdCliente = 2`) en API, UI y SignalR en vivo.
- [ ] Alta de los 2 primeros clientes reales desde la Consola `SuperAdmin` (**Clientes → Nuevo Cliente**), vinculación de sus dispositivos GPS SinoTrack/Traccar y entrega de credenciales.

---

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a un plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo.
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-geoconecta` y `agente-qa-e2e` trabajen coordinados simultáneamente).

---
- **Versión del Plan:** `v2` (Activa)
- **Motor de Planeación:** Antigravity CLI

## 3. Reglas y Estructura Real del Repositorio

- Estratega IA: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-estratega-ia.md`
- Skill Plan Maestro: `D:\Proyectos\agentes\plugins\ecosistema-engrama\skills\plan-maestro-engrama\SKILL.md`
- Agente especialista: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-geoconecta.md`
- Molde PlantillaPWA/TemplatePWA: `D:\Proyectos\PlantillaPWA\AGENTS.md`

- Raíz del repositorio: `D:\Proyectos\GeoConecta`
- Carpeta raíz: `BaseDatos`
- Carpeta raíz: `EngramaCoreStandar`
- Carpeta raíz: `GeoConecta`
- Carpeta raíz: `MetodologiaEngrama`
- Carpeta raíz: `publish_worker`
- Proyecto .NET: `GeoConecta\GeoConecta.Worker\GeoConecta.Worker.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.VisorPublico\GeoConecta.VisorPublico.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.Share\GeoConecta.Share.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.PWA\GeoConecta.PWA.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.API\GeoConecta.API.csproj`
- Proyecto .NET: `EngramaCoreStandar\EngramaCoreStandar\EngramaCoreStandar.csproj`
- Objetos .Share: `GeoConecta\GeoConecta.Share\Objects\UsuariosModulo\Usuario.cs`, `GeoConecta\GeoConecta.Share\Objects\UsuariosModulo\UsuarioModuloItem.cs`, `GeoConecta\GeoConecta.Share\Objects\UsuariosModulo\UsuarioPermisoItem.cs`, `GeoConecta\GeoConecta.Share\Objects\UnidadesModulo\Proveedores_Unidades_Vehiculares.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TorreControl_Unidad.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingGPS_Historico.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingGPS_Links.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingGPS_Monitoreos.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingHistoricoPunto.cs`, `GeoConecta\GeoConecta.Share\Objects\TestModule\Test_Table.cs`, `GeoConecta\GeoConecta.Share\Objects\TenantsModulo\TenantResumen.cs`, `GeoConecta\GeoConecta.Share\Objects\TenantsModulo\TenantUsuario.cs`
- Páginas / Módulos PWA: `GeoConecta\GeoConecta.VisorPublico\Components\App.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Routes.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\_Imports.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Counter.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Error.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Home.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\NotFound.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Weather.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Layout\MainLayout.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Layout\NavMenu.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Layout\ReconnectModal.razor`, `GeoConecta\GeoConecta.PWA\App.razor`, `GeoConecta\GeoConecta.PWA\_Imports.razor`, `GeoConecta\GeoConecta.PWA\Shared\MainLayout.razor`
- Controladores API: `GeoConecta\GeoConecta.Worker\Controllers\GpsIngestionController.cs`, `GeoConecta\GeoConecta.API\Controllers\AuthController.cs`, `GeoConecta\GeoConecta.API\Controllers\AzureBlobController.cs`, `GeoConecta\GeoConecta.API\Controllers\BitacoraController.cs`, `GeoConecta\GeoConecta.API\Controllers\CatalogosController.cs`, `GeoConecta\GeoConecta.API\Controllers\EntitlementsController.cs`, `GeoConecta\GeoConecta.API\Controllers\PersonasController.cs`, `GeoConecta\GeoConecta.API\Controllers\ProveedoresContactosController.cs`, `GeoConecta\GeoConecta.API\Controllers\ProveedoresController.cs`, `GeoConecta\GeoConecta.API\Controllers\TenantsController.cs`, `GeoConecta\GeoConecta.API\Controllers\TestController.cs`, `GeoConecta\GeoConecta.API\Controllers\TrackingController.cs`
- Dominio / Repositorios: `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\AuthRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\AzureBlobRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\BitacoraRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\CatalogosRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\EntitlementsRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\PersonasRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\ProveedoresContactosRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\ProveedoresRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\TenantsRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\TestRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\TrackingRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\UnidadesRepository.cs`
- Scripts SQL: `GeoConecta\BaseDatos\db_fk_fix.sql`, `BaseDatos\01_Tablas_Fase1.sql`, `BaseDatos\02_Tablas_Fase1_Continuacion.sql`, `BaseDatos\03_SPs_Catalogos_Entidades.sql`, `BaseDatos\04_SPs_Personas_Unidades.sql`, `BaseDatos\05_SPs_Tracking_Bitacora.sql`, `BaseDatos\06_SPs_IngestaGPS.sql`, `BaseDatos\07_SPs_Tracking_UTC_TorreControl.sql`


Script SQL pendiente v2 (no ejecutado, solo para revisión humana): `D:\Proyectos\agentes\scripts-sql-pendientes\GeoConecta\20261201_1127_OFIA-20261201-0020_v2_revisi-n-de-proyecto.sql`
