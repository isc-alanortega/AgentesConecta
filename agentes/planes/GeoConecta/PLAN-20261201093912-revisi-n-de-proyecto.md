# PLAN MAESTRO — Reestructura Integral Multi-Tenant y Operativa de GeoConecta

- **Folio:** `OFIA-20261201-0020`
- **Proyecto:** `GeoConecta` (`D:\Proyectos\GeoConecta`)
- **Esquema SQL Oficial:** `[GCIA]`
- **Modalidad:** `PLAN_MAESTRO` (Arquitecto Principal Engrama + `agente-estratega-ia`)
- **Fecha:** 2026-12-01
- **Objetivo de Negocio:** Reestructurar GeoConecta desde sus cimientos (Base de Datos, Seguridad, API, Worker GPS y Blazor PWA) para comercializarlo inmediatamente a **2 clientes independientes** (y escalar a decenas), eliminando las fugas de datos entre clientes, suprimiendo la jerarquía confusa de `Tenants → Proveedores → Contactos/Operadores`, e incorporando el flujo operativo diario real (unidades, contactos operativos, incidencias diarias, combustible, mantenimientos preventivos/correctivos y rastreo GPS en vivo e histórico).

---

## 1. Diagnóstico Arquitectónico Actual y Problemas Detectados

Tras auditar las **30 tablas**, **31 Foreign Keys** y **58 Stored Procedures** del esquema `[GCIA]`, junto con el código fuente real de `GeoConecta.API`, `GeoConecta.Worker`, `GeoConecta.Share` y `GeoConecta.PWA`, se identificaron **la causa raíz conceptual** y **14 defectos críticos** que explican exactamente por qué el sistema *"hace cosas raras"* y resulta confuso de operar.

### 1.1 Causa Raíz Conceptual: Confusión de Modelo de Dominio (4 niveles acoplados)
El sistema nació como un portal para un *broker logístico* que administraba **Proveedores de transporte** (`GCIA.Proveedores`) y posteriormente se le sobrepuso una capa SaaS Multi-Tenant (`GCIA.Tenants`, `Tenant_Modulos`, `Plantillas`, `Tenant_Suscripcion`). Esto dejó una cadena artificial y contradictoria:

```
Tenants (Empresas) ──▶ Proveedores ──▶ Proveedores_Unidades_Vehiculares
                                   ├──▶ Proveedores_Contactos ──▶ Personas + Usuarios
                                   └──▶ Proveedores_Operadores ──▶ Personas
```

- **Consecuencia operativa:** Para que un cliente (Tenant) dé de alta una simple camioneta o un chofer, el modelo lo obliga a tener un `iIdProveedor` (`FK_Unidades_Proveedores`, `FK_ProveedoresOperadores_Proveedores`). Además, un mismo ser humano queda fragmentado en tres tablas: `GCIA.Personas` (sin `iIdTenant`), `GCIA.Proveedores_Contactos` y `GCIA.Usuarios` (que carga `iIdTenant` y `iIdProveedor` nullable).
- **Módulo faltante clave:** El Patrón requiere que los contactos operativos reporten **incidencias diarias** además de combustible y mantenimiento, pero en `[GCIA]` **no existe ninguna tabla ni controlador de incidencias**.

### 1.2 Fugas Críticas de Aislamiento Multi-Tenant (Un cliente ve o altera datos de otro)

| # | Severidad | Componente / Archivo Real | Evidencia Exacta del Defecto | Impacto Real entre Cliente A y Cliente B |
|---|---|---|---|---|
| **1** | **CRÍTICA** | [GpsIngestionController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.Worker/Controllers/GpsIngestionController.cs#L162) + [TrackingHub.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.Worker/Hubs/TrackingHub.cs#L10-L26) + [MainTracking.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Modules/TrackingModulo/Utiles/MainTracking.cs#L68-L103) | El Worker hace broadcast global con `_hubContext.Clients.All.SendAsync("ReceiveTrackingUpdate", signalRPayload)` sin autenticación ni grupos por tenant. Y `MainTracking.cs` (líneas 84-102) al recibir una trama de una unidad que no está en `LstTorreControl`, **la inserta dinámicamente como `"Unidad X"` en la lista y mapa del cliente conectado**. | **Fuga en vivo inmediata:** Cada ping GPS del Cliente B aparece en tiempo real en la Torre de Control del Cliente A. |
| **2** | **CRÍTICA** | [07_SPs_Tracking_UTC_TorreControl.sql](file:///D:/Proyectos/GeoConecta/BaseDatos/07_SPs_Tracking_UTC_TorreControl.sql#L49-L51) (`GCIA.spSaveTrackingData`) | `IF (@iId_Unidad_Vehicular <= 0) SET @iId_Unidad_Vehicular = 1;` | Cualquier rastreador GPS cuyo IMEI no coincida o tenga un error de captura **sobrescribe la ubicación, ruta y odómetro de la Unidad #1 del Cliente 1**. |
| **3** | **CRÍTICA** | [ClaimsPrincipalExtensions.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Helpers/ClaimsPrincipalExtensions.cs#L14-L30) | `GetTenantId()` hace **fail-open** devolviendo `return 1;` cuando `user == null` o cuando falta/es inválido el claim `tenant_id`. | Cualquier fallo de token o claim mal formado expone o escribe registros directamente en el **Tenant 1 (Cliente A)**. |
| **4** | **CRÍTICA** | [PersonasController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/PersonasController.cs#L10-L61) + tabla `GCIA.Personas` | **Sin atributo `[Authorize]`** y sin columna `iIdTenant` en `GCIA.Personas` ni en `GCIA.Proveedores_Operadores`. | Acceso anónimo total a personas y choferes de **todos los clientes** sin login ni filtro de tenant. |
| **5** | **CRÍTICA** | [TrackingController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/TrackingController.cs#L66-L115) | `PostGetTrackingGPS_Monitoreos`, `PostSaveTrackingGPS_Monitoreos` y `PostGetTrackingHistoricoPosiciones` **no inyectan ni validan `iIdTenant`**. `spGetTrackingHistoricoPosiciones` solo recibe `@iId_Unidad_Vehicular`. | Un usuario del Cliente A puede consultar el historial GPS completo de cualquier unidad del Cliente B cambiando el ID en el JSON (IDOR). |
| **6** | **CRÍTICA** | [ProveedoresContactosController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/ProveedoresContactosController.cs#L22-L71) | `PostGetProveedorContacto` y `PostSaveProveedorContacto` nunca validan que `iIdProveedor` pertenezca a `User.GetTenantId()`. | Un administrador del Cliente A puede leer y modificar contactos del Cliente B. |
| **7** | **CRÍTICA** | [UsuariosController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/UsuariosController.cs#L15-L89) | Solo tiene `[Authorize]` genérico (cualquier rol operativo entra). `PostGetUsuarioModulos`, `PostGetUsuarioPermisosDetalle` y `PostSaveUsuarioPermisos` no validan tenant; `PostSaveUsuario` no impide escalar `vchRol = "SuperAdmin"`. | Escalación de privilegios y alteración de permisos de usuarios de otros clientes. |
| **8** | **CRÍTICA** | [EntitlementsController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/EntitlementsController.cs#L38-L63) | `PostSaveTenantRegistration` es `[AllowAnonymous]`; `PostGetTenantEntitlements` y `PostSaveTenantModulosUpdate` no validan `iIdTenant` ni rol `SuperAdmin`. | Cualquier desconocido puede crear tenants y cualquier cliente puede activar módulos pagos o desactivar módulos de otro cliente. |
| **9** | **ALTA** | [BitacoraController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/BitacoraController.cs#L70-L102) | `PostSaveContadorKilometraje` no valida `iIdTenant` ni pertenencia de la unidad. `PostEnviarCorreoPrueba` no está restringido a `SuperAdmin`. `ContadorKilometraje` y `ImagenesRegistro` carecen de columna `iIdTenant`. | Alteración cruzada de odómetros y abuso de relé SMTP. |

### 1.3 Vulnerabilidades de Seguridad y Fallas Técnicas Graves

| # | Severidad | Archivo Real | Defecto Detectado |
|---|---|---|---|
| **10** | **CRÍTICA (Auth Bypass)** | [AuthController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/AuthController.cs#L33-L72) | `PostRefreshToken` es `[AllowAnonymous]` y lee el correo con `handler.ReadJwtToken(token)` **sin verificar firma criptográfica**. Cualquiera puede fabricar un JWT falso con `email: "superadmin@..."` y recibir un JWT válido firmado por el servidor. |
| **11** | **CRÍTICA** | [AzureBlobController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/AzureBlobController.cs#L14-L66) | Sin `[Authorize]`, sin validación de extensión/MIME ni límite de tamaño; permite subida anónima ilimitada al contenedor `geoconecta`. |
| **12** | **ALTA** | [AuthDomain.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/EngramaLevels/Domain/Core/AuthDomain.cs#L219-L225), [UsuariosDomain.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/EngramaLevels/Domain/Core/UsuariosDomain.cs#L41-L59) | Contraseñas hasheadas con **SHA-256 sin salt** duplicado en 3 clases (`AuthDomain`, `TenantsDomain`, `ProveedoresContactosDomain`), mientras `UsuariosDomain.SaveUsuario` **ni siquiera hashea la contraseña**. Además `Jwt:Key` tiene un secreto hardcodeado de respaldo en [Program.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Program.cs#L58). |
| **13** | **ALTA (Rendimiento)** | `GCIA.spGetTorreControlUltimasPosiciones` | Calcula `ROW_NUMBER() OVER (PARTITION BY iId_Unidad_Vehicular ORDER BY dtFechaRegistro DESC)` escaneando **todo** `TrackingGPS_Historico` en cada petición. Sin tabla de última posición ni índices compuestos con `iIdTenant`, degradará el servidor al crecer la telemetría. |
| **14** | **MEDIA (Desalineación Engrama / UX)** | [Program.cs (PWA)](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Program.cs#L23), [MainTracking.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Modules/TrackingModulo/Utiles/MainTracking.cs#L61), [MainLayout.razor](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Shared/MainLayout.razor#L96-L104), [PageTracking.razor.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.PWA/Modules/TrackingModulo/PageTracking.razor.cs#L76), [EntitlementsController.cs](file:///D:/Proyectos/GeoConecta/GeoConecta/GeoConecta.API/Controllers/EntitlementsController.cs#L20-L36) | URLs hardcodeadas (`https://localhost:7196/` y `http://47.88.77.183:5054/hubs/tracking` en HTTP plano); `MainLayout` muestra botones de auto-registro y "Mi Suscripción" y tiene mojibake (`MÃ³dulos`, `SesiÃ³n`); `EntitlementsController` usa `[HttpGet]` violando `POST api/{Controller}/Post...`; `PageTracking` instancia `new MenuItemModel` violando `BaseMenuCommands + MenuItemsFactory`; scripts en `BaseDatos/` todavía referencian esquema `[dbo]` en vez de `[GCIA]`. |

---

## 2. Arquitectura Objetivo Multi-Tenant y Mejoras Pro (Estratega IA)

### 2.1 Nuevo Modelo Mental (Simple, Comercial y Escalable)
Se elimina la complejidad artificial de `Proveedores` obligatorios y se adopta una **arquitectura Tenant-First de 2 niveles claros**:

```mermaid
flowchart TD
    SA["Patrón / SuperAdmin (Plataforma GeoConecta)"]
    SA -->|"Da de alta y gestiona"| T1["Cliente A (Tenant #1)"]
    SA -->|"Da de alta y gestiona"| T2["Cliente B (Tenant #2)"]
    SA -->|"Cuarentena GPS"| Q["Tramas GPS sin asignar (IMEIs nuevos)"]

    subgraph TenantA ["Espacio Aislado Cliente A (iIdTenant = 1)"]
        U1["Unidades / Flotilla (IMEI + Placas)"]
        O1["Choferes / Operadores"]
        C1["Contactos Operativos y Admins (Usuarios)"]
        B1["Bitácora Diaria: Incidencias, Combustible, Mantenimientos"]
        G1["Torre de Control GPS + Historial + Links"]
    end

    subgraph TenantB ["Espacio Aislado Cliente B (iIdTenant = 2)"]
        U2["Unidades / Flotilla (IMEI + Placas)"]
        O2["Choferes / Operadores"]
        C2["Contactos Operativos y Admins (Usuarios)"]
        B2["Bitácora Diaria: Incidencias, Combustible, Mantenimientos"]
        G2["Torre de Control GPS + Historial + Links"]
    end

    T1 --> TenantA
    T2 --> TenantB
```

- **¿Qué pasa con `Proveedores`?** Se **desacopla** del corazón operativo. Las tablas `Proveedores`, `Proveedores_Contactos`, `Proveedores_Operadores` y `Personas` se retiran del flujo obligatorio y se reemplazan por **entidades directas del Tenant**: `GCIA.Unidades`, `GCIA.Operadores` (choferes), `GCIA.Usuarios` (administradores y contactos operativos) y un campo opcional `vchTallerOProveedor` en mantenimientos (para registrar en qué taller se reparó la unidad sin crear burocracia).
- **Truncado limpio autorizado:** Como indicó el Patrón (*"si es posible truncamos todas las tablas"*), el script SQL de la Sección 3 incluye una sección controlada de reinicio limpio (`@bEjecutarLimpiezaTotal`) para arrancar con el esquema `[GCIA]` inmaculado y sembrar el usuario `SuperAdmin`, catálogos base y los 2 primeros clientes.

### 2.2 Matriz de Roles y Permisos Cerrados (RBAC Multi-Tenant)

| Rol (`vchRol`) | Alcance (`iIdTenant`) | Puede hacer | NO puede hacer |
|---|---|---|---|
| **`SuperAdmin`** | Global (`-1` en consultas; selecciona cliente en UI) | Alta/edición/suspensión de Clientes (Tenants), límites de unidades/usuarios, asignar módulos, gestionar catálogos globales y parámetros SMTP/Gemini, asignar IMEIs en cuarentena, soporte cross-tenant. | Operación rutinaria mezclada sin filtro explícito (la UI muestra banner cuando inspecciona un cliente). |
| **`AdminCliente`** | Estricto a su `iIdTenant` | Alta/edición/baja de **sus Unidades** (hasta `iLimiteUnidades`), **sus Choferes**, **sus Contactos Operativos (`Operativo` / `SoloLectura`)**, planes de mantenimiento preventivo, links GPS, incidencias, combustible, mantenimientos, Torre de Control e IA de su flotilla. | Ver o tocar datos de otro Tenant; crear `SuperAdmin`; cambiar su propio plan o límite de unidades; modificar catálogos globales. |
| **`Operativo`** *(Contacto Operativo)* | Estricto a su `iIdTenant` | **Reportar incidencias diarias** (con foto), **registrar cargas de combustible** (con ticket), **registrar mantenimientos**, consultar **Torre de Control GPS** e historial de sus unidades. | Crear/editar usuarios; eliminar unidades; cambiar configuración de la empresa; ver costos de consumo IA/suscripción. |
| **`SoloLectura`** | Estricto a su `iIdTenant` | Consultar Dashboard, Torre de Control GPS, historial de rutas y reportes/bitácoras (solo lectura). | Cualquier escritura (`PostSave*` / `PostDelete*`). |

### 2.3 Defensa en Profundidad: 5 Capas de Aislamiento Multi-Tenant
1. **Capa 1 — Autenticación JWT Hardened + Refresh Token Rotativo:**
   - Eliminar el bypass de `PostRefreshToken`: emitir **Access Token JWT corto (60 min)** + **Refresh Token opaco criptográfico (32 bytes, guardado con SHA-256 en `GCIA.Usuarios_RefreshTokens`, rotativo y revocable)**.
   - Claims obligatorios en JWT: `sub` (`iIdUsuario`), `tenant_id` (`iIdTenant`), `role` (`SuperAdmin | AdminCliente | Operativo | SoloLectura`), `tenant_status`, `tenant_name`, `modulos` (multi-claim), `jti`.
   - Hashing de contraseñas centralizado en `IPasswordHasherService` usando **PBKDF2-HMAC-SHA256** (salt aleatorio de 16 bytes + 100,000 iteraciones, formato `PBKDF2$v1$<salt>$<hash>`).
   - `Jwt:Key` obligatorio por configuración (falla al arrancar si falta o mide < 32 caracteres; cero secretos hardcodeados).
2. **Capa 2 — `ITenantContext` Fail-Closed (Fin del `return 1`):**
   - Servicio scoped `TenantContext` poblado desde `HttpContext.User`. Si el usuario autenticado no es `SuperAdmin` y `tenant_id <= 0`, la petición se rechaza inmediatamente con **HTTP 401/403**.
   - `ModuleGateMiddleware` verifica `tenant_status` y rechaza si la cuenta está `Suspendida` o `Inactiva`.
3. **Capa 3 — Controladores y Domain con Verificación de Rol + Tenant:**
   - Todos los controladores llevan `[Authorize]` (salvo `Auth/PostLogin`, `Auth/PostRefreshToken`, y el visor público de links por UUID con endpoint dedicado).
   - Para usuarios no `SuperAdmin`, el controlador **siempre sobrescribe** `postModel.iIdTenant = _tenantContext.TenantId` y nunca confía en el `iIdTenant` que venga del body JSON.
4. **Capa 4 — Stored Procedures con Guardia de Pertenencia (`@iIdTenant` + `@bEsSuperAdmin`):**
   - **Todo SP** de consulta o guardado recibe `@iIdTenant INT` y `@bEsSuperAdmin BIT = 0`.
   - En `spSave*` sobre entidades hijas (ej. combustible, incidencia, mantenimiento, plan, link, odómetro), el SP ejecuta primero:
     ```sql
     IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
     ```
     Si no coincide, aborta con `bResult = 0` y `vchMessage = 'Acceso denegado: la unidad no pertenece a su empresa.'` (protección absoluta contra IDOR).
5. **Capa 5 — Worker GPS & SignalR Aislado por Grupos:**
   - En `TrackingHub.OnConnectedAsync()`, el servidor inscribe la conexión únicamente en `tenant_{tenantId}` (o `superadmin_global` si es `SuperAdmin`).
   - En `GpsIngestionController`, el webhook de Traccar exige header `X-Webhook-Secret` (o query `?secret=...` validado en tiempo constante). Al guardar en `spSaveTrackingData`, el SP devuelve `iIdTenant` resuelto por `vchIMEI` y el Worker emite **exclusivamente** a `_hubContext.Clients.Groups($"tenant_{data.iIdTenant}", "superadmin_global")`.
   - En `MainTracking.cs` (PWA), si por alguna razón llegara un payload con `iIdTenant != AuthStateProvider.TenantId` (no SuperAdmin), **se descarta en cliente** y jamás se agregan unidades desconocidas al mapa.

### 2.4 Mejoras Pro (Estratega IA) — Nivel SaaS Empresarial
1. **Tabla Snapshot `GCIA.TrackingGPS_UltimaPosicion`**: Actualizada atómicamente en `spSaveTrackingData` para que la Torre de Control cargue en `< 5 ms` incluso con millones de puntos históricos.
2. **Cuarentena de Dispositivos GPS (`GCIA.TrackingGPS_TramasNoAsignadas`)**: Reemplaza el bug de `iId_Unidad_Vehicular = 1`. Si llega un IMEI nuevo de Traccar, se registra en cuarentena con su última coordenada y contador de tramas para que el `SuperAdmin` lo vincule a la unidad correcta con 1 clic.
3. **Módulo de Incidencias Operativas con Flujo de Vida (`Abierta → EnAtencion → Resuelta → Cerrada`)**: Con severidad, fotos de evidencia, notificación automática por correo al `AdminCliente` cuando la severidad es `Alta` o `Critica`, y KPI de incidencias abiertas en el Dashboard.
4. **Cierre Automático de Ciclo Preventivo**: Al registrar un mantenimiento en `spSaveBitacoraMantenimiento` ligado a un `iIdPlanMantenimiento`, el SP actualiza automáticamente `flKmUltimoServicio` y recalcula `flKmProximoServicio = flKmUltimoServicio + flIntervaloKm`, reiniciando el semáforo de alerta (`OK`) sin pasos manuales dobles.
5. **Validaciones Inteligentes en Combustible**: Detección de odómetro regresivo (alerta si el kilometraje capturado es menor al último registrado) y cálculo automático de `mPrecioPorLitro`, `flKmRecorridos` y `flRendimientoKmPorLitro`.
6. **Historial de Recorridos por Rango de Fechas con Resumen de Viaje**: Además de las últimas N posiciones, el cliente puede elegir *Hoy*, *Ayer*, *Últimos 7 días* o rango personalizado y ver distancia recorrida, velocidad máxima, paradas detectadas y reproducción paso a paso.
7. **Alertas de Vencimiento Documental**: Semáforo en Unidades y Choferes para `dtVigenciaPoliza` (seguro vehicular) y `dtLicenciaVigencia` (licencia de conducir) próximos a vencer (< 30 días).
8. **Onboarding de Cliente en 1 Paso (Wizard SuperAdmin)**: El Patrón crea un nuevo cliente (razón social, nombre comercial, RFC, correo, límite de unidades, módulos habilitados y usuario `AdminCliente` inicial con contraseña temporal) en una sola transacción atómica (`spSaveAltaClienteCompleto`).
9. **Auditoría y Trazabilidad Completa**: Todas las bitácoras y entidades clave registran `iIdUsuarioAlta`, `dtFechaAltaUTC`, `iIdUsuarioModifica`, `dtFechaModificaUTC`.

---

## 3. Reestructura y Diseño de Base de Datos

### 3.1 Mapa de Migración de Tablas (`[GCIA]` Actual → `[GCIA]` Reestructurado)

| Tabla Actual (`GCIA`) | Decisión | Tabla Objetivo (`GCIA`) | Cambios Clave |
|---|---|---|---|
| `Tenants` | **Conservar y enriquecer** | `GCIA.Tenants` | Agrega `iLimiteUnidades`, `iLimiteUsuarios`, `vchZonaHoraria` (`America/Mexico_City`), `vchEmailAlertas`, `vchEstatusSuscripcion`. |
| `Proveedores`, `Proveedores_Contactos`, `Proveedores_Operadores`, `Personas` | **Deprecar / Retirar del flujo core** | Reemplazadas por `GCIA.Operadores` + `GCIA.Usuarios` | Se elimina la indirección confusa. Todo cuelga directo de `iIdTenant`. |
| `Usuarios` | **Reestructurar** | `GCIA.Usuarios` | Quita dependencia obligatoria de `iIdProveedor`; agrega `vchTelefono`, `vchPuesto`, `bRequiereCambioPassword`, `dtUltimoAccesoUTC`; `CHECK` estricto de `vchRol`; `iIdTenant NULL` solo para `SuperAdmin`. |
| *(Nueva)* | **Crear** | `GCIA.Usuarios_RefreshTokens` | Refresh tokens rotativos con hash SHA-256, expiración y revocación. |
| `Proveedores_Unidades_Vehiculares` | **Reestructurar y renombrar** | `GCIA.Unidades` | Directa a `iIdTenant` (`FK_Unidades_Tenants`), `iIdOperadorAsignado` (FK opcional), `vchNumeroEconomico`, `vchIMEI` (`UNIQUE` filtrado), `dtVigenciaPoliza`, `vchEstatusOperativo` (`Disponible`/`EnRuta`/`EnTaller`/`Baja`). |
| *(Nueva)* | **Crear** | `GCIA.Operadores` | Choferes propios del Tenant (`iIdTenant`), licencia, vigencia, tipo sangre, contacto emergencia, `iIdUsuario` opcional. |
| *(Nueva)* | **Crear** | `GCIA.BitacoraIncidencias` | Incidencias diarias reportadas por contactos operativos: tipo, severidad, estatus, ubicación, costo estimado, cierre. |
| `BitacoraCombustible` | **Enriquecer** | `GCIA.BitacoraCombustible` | Agrega `iIdOperador`, `iIdUsuarioAlta`, `mPrecioPorLitro`, `vchEstacion`, `vchFolioTicket`, `vchUrlComprobante`, `vchObservaciones`, `bAnomaliaDetectada`, `FK` a `Tenants` y `Unidades`. |
| `BitacoraMantenimiento` | **Enriquecer** | `GCIA.BitacoraMantenimiento` | Agrega `iIdPlanMantenimiento` (FK opcional para reinicio automático), `vchTallerOProveedor`, `vchUrlComprobante`, `iIdUsuarioAlta`, `FK` a `Tenants` y `Unidades`. |
| `Unidades_Planes_Mantenimiento` | **Conservar y blindar** | `GCIA.Unidades_Planes_Mantenimiento` | FK explícita a `Tenants` y `Unidades`, índice por `iIdTenant`. |
| `ContadorKilometraje` | **Enriquecer** | `GCIA.ContadorKilometraje` | Agrega `iIdTenant`, `vchFuenteActualizacion` (`GPS`/`Manual`/`Combustible`), `dtUltimaActualizacionUTC`, `UNIQUE (iIdUnidad)`. |
| *(Nueva)* | **Crear** | `GCIA.TrackingGPS_UltimaPosicion` | Snapshot 1:1 por unidad con `iIdTenant` para Torre de Control `< 5 ms`. |
| *(Nueva)* | **Crear** | `GCIA.TrackingGPS_TramasNoAsignadas` | Cuarentena de IMEIs no registrados (fin de corrupción en Unidad #1). |
| `TrackingGPS_Historico` | **Enriquecer e indexar** | `GCIA.TrackingGPS_Historico` | Agrega `iIdTenant`, `vchAlarma`, `flNivelBateria`, índice `(iIdTenant, iIdUnidad, dtFechaRegistroUTC DESC)`. |
| `TrackingGPS_Links` | **Conservar y blindar** | `GCIA.TrackingGPS_Links` | Agrega `vchDestinatario`, `iIdUsuarioAlta`, `FK` a `Tenants` y `Unidades`. |
| `ImagenesRegistro` | **Enriquecer** | `GCIA.ImagenesRegistro` | Agrega `iIdTenant` obligatorio, `vchBlobName`, `iIdUsuarioAlta`. |
| `Modulos`, `Tenant_Modulos`, `Tenant_Suscripcion`, `Grupos`, `Catalogos`, `Parametros`, `IA_Consumo_Bitacora` | **Conservar** | Mismo nombre en `[GCIA]` | Se mantienen con semillas limpias y FKs consistentes. |

### 3.2 Script SQL Idempotente Propuesto (Para Revisión y Ejecución Humana)
> **Ubicación sugerida al aprobar ejecución:** `D:\Proyectos\agentes\scripts-sql-pendientes\GeoConecta\20261201_01_Reestructura_MultiTenant_GCIA.sql`  
> **Nota de seguridad:** El bloque de limpieza total viene protegido con `@bEjecutarLimpiezaTotal = 0` por defecto. Cambiar a `1` **únicamente** cuando el Patrón confirme el reinicio en limpio de las tablas.

```sql
-- =========================================================================================
-- GeoConecta — Reestructura Integral Multi-Tenant Esquema [GCIA] (v2.0)
-- Folio: OFIA-20261201-0020
-- Autor: Arquitecto Principal Engrama + agente-estratega-ia
-- Propósito:
--   1. Opcionalmente reiniciar (DROP/TRUNCATE controlado) las tablas obsoletas del esquema [GCIA].
--   2. Crear estructura limpia Tenant-First (Tenants -> Unidades, Operadores, Usuarios,
--      BitacoraIncidencias, BitacoraCombustible, BitacoraMantenimiento, TrackingGPS).
--   3. Crear UDTTs (DT*) y Stored Procedures base con aislamiento estricto por @iIdTenant
--      y contrato Engrama (bResult, vchMessage).
-- =========================================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'GCIA')
    EXEC(N'CREATE SCHEMA [GCIA]');
GO

-- =========================================================================================
-- BLOQUE 0: LIMPIEZA CONTROLADA (SOLO SI EL PATRÓN ACTIVA @bEjecutarLimpiezaTotal = 1)
-- =========================================================================================
DECLARE @bEjecutarLimpiezaTotal BIT = 0; -- CAMBIAR A 1 SOLO PARA REINICIO TOTAL EN LIMPIO

IF @bEjecutarLimpiezaTotal = 1
BEGIN
    -- Eliminar FKs del esquema GCIA de forma dinámica
    DECLARE @sqlDropFK NVARCHAR(MAX) = N'';
    SELECT @sqlDropFK += N'ALTER TABLE [GCIA].' + QUOTENAME(OBJECT_NAME(parent_object_id))
                      + N' DROP CONSTRAINT ' + QUOTENAME(name) + N';' + CHAR(13)
    FROM sys.foreign_keys
    WHERE SCHEMA_NAME(schema_id) = N'GCIA';
    EXEC sp_executesql @sqlDropFK;

    -- Eliminar tablas obsoletas o a reestructurar en [GCIA]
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
    DROP TABLE IF EXISTS [GCIA].[Tenant_Modulos];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Plantillas];
    DROP TABLE IF EXISTS [GCIA].[Tenant_Suscripcion];
    DROP TABLE IF EXISTS [GCIA].[Tenants];
END
GO

-- =========================================================================================
-- BLOQUE 1: TABLAS MAESTRAS Y MULTI-TENANT CORE
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[Tenants]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Tenants] (
        iIdTenant             INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Tenants PRIMARY KEY,
        vchRfc                VARCHAR(20)       NOT NULL CONSTRAINT DF_Tenants_Rfc DEFAULT (''),
        vchRazonSocial        VARCHAR(200)      NOT NULL,
        vchNombreComercial    VARCHAR(200)      NOT NULL,
        vchEmail              VARCHAR(150)      NOT NULL,
        vchEmailAlertas       VARCHAR(150)      NULL,
        vchTelefono           VARCHAR(30)       NULL,
        vchWeb                VARCHAR(200)      NULL,
        vchZonaHoraria        VARCHAR(80)       NOT NULL CONSTRAINT DF_Tenants_TZ DEFAULT ('America/Mexico_City'),
        iLimiteUnidades       INT               NOT NULL CONSTRAINT DF_Tenants_LimUni DEFAULT (25),
        iLimiteUsuarios       INT               NOT NULL CONSTRAINT DF_Tenants_LimUsu DEFAULT (15),
        vchEstatusSuscripcion VARCHAR(30)       NOT NULL CONSTRAINT DF_Tenants_Estatus DEFAULT ('Activa')
            CONSTRAINT CK_GCIA_Tenants_Estatus CHECK (vchEstatusSuscripcion IN ('Activa', 'Prueba', 'Suspendida', 'Cancelada')),
        bActivo               BIT               NOT NULL CONSTRAINT DF_Tenants_Activo DEFAULT (1),
        dtFechaAltaUTC        DATETIME2(0)      NOT NULL CONSTRAINT DF_Tenants_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta        INT               NULL,
        dtFechaModificaUTC    DATETIME2(0)      NULL,
        iIdUsuarioModifica    INT               NULL
    );
END
GO

IF OBJECT_ID(N'[GCIA].[Usuarios]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Usuarios] (
        iIdUsuario              INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Usuarios PRIMARY KEY,
        iIdTenant               INT               NULL, -- NULL únicamente permitido para SuperAdmin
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
        CONSTRAINT FK_GCIA_Usuarios_Tenants FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT CK_GCIA_Usuarios_TenantObligatorio CHECK (vchRol = 'SuperAdmin' OR iIdTenant IS NOT NULL)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Usuarios_Email ON [GCIA].[Usuarios](vchEmail);
    CREATE INDEX IX_GCIA_Usuarios_Tenant_Activo ON [GCIA].[Usuarios](iIdTenant, bActivo) INCLUDE (vchRol, vchEmail);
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

-- Catálogos globales (si no existen)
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

IF OBJECT_ID(N'[GCIA].[Tenant_Modulos]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Tenant_Modulos] (
        iIdTenantModulo     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TenantModulos PRIMARY KEY,
        iIdTenant           INT               NOT NULL,
        iIdModulo           INT               NOT NULL,
        dtFechaContratacion DATETIME2(0)      NOT NULL CONSTRAINT DF_TenMod_Fecha DEFAULT (SYSUTCDATETIME()),
        dtFechaCancelacion  DATETIME2(0)      NULL,
        bActivo             BIT               NOT NULL CONSTRAINT DF_TenMod_Activo DEFAULT (1),
        CONSTRAINT FK_GCIA_TenMod_Tenants FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_TenMod_Modulos FOREIGN KEY (iIdModulo) REFERENCES [GCIA].[Modulos](iIdModulo),
        CONSTRAINT UQ_GCIA_Tenant_Modulo UNIQUE (iIdTenant, iIdModulo)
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
        iIdTenant               INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Operadores_Tenants  FOREIGN KEY (iIdTenant)  REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Operadores_Usuarios FOREIGN KEY (iIdUsuario) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Operadores_Tenant ON [GCIA].[Operadores](iIdTenant, bHabilitado);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades] (
        iIdUnidad            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Unidades PRIMARY KEY,
        iIdTenant            INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Unidades_Tenants    FOREIGN KEY (iIdTenant)           REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Unidades_TipoUnidad FOREIGN KEY (iIdTipoUnidad)       REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Unidades_Operador   FOREIGN KEY (iIdOperadorAsignado) REFERENCES [GCIA].[Operadores](iIdOperador)
    );
    -- Placas únicas por cliente (permite que distintos clientes no choquen, y evita duplicados dentro del mismo cliente)
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_Tenant_Placas ON [GCIA].[Unidades](iIdTenant, vchPlacas) WHERE bHabilitado = 1;
    -- IMEI único a nivel global en toda la plataforma (un GPS físico solo puede estar en 1 unidad activa)
    CREATE UNIQUE INDEX UQ_GCIA_Unidades_IMEI ON [GCIA].[Unidades](vchIMEI) WHERE vchIMEI IS NOT NULL AND vchIMEI <> '' AND bHabilitado = 1;
    CREATE INDEX IX_GCIA_Unidades_Tenant ON [GCIA].[Unidades](iIdTenant, bHabilitado, vchEstatusOperativo);
END
GO

-- =========================================================================================
-- BLOQUE 3: TELEMETRÍA GPS, SNAPSHOT TORRE DE CONTROL Y CUARENTENA
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[TrackingGPS_UltimaPosicion]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_UltimaPosicion] (
        iIdUnidad           INT           NOT NULL CONSTRAINT PK_GCIA_UltimaPos PRIMARY KEY,
        iIdTenant           INT           NOT NULL,
        iIdUltimoHistorico  BIGINT        NOT NULL,
        flLatitud           FLOAT         NOT NULL,
        flLongitud          FLOAT         NOT NULL,
        flRumbo             FLOAT         NOT NULL CONSTRAINT DF_UltPos_Rumbo DEFAULT (0),
        flVelocidad         FLOAT         NOT NULL CONSTRAINT DF_UltPos_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2) NOT NULL CONSTRAINT DF_UltPos_Comb DEFAULT (0),
        bEstadoMotor        BIT           NOT NULL CONSTRAINT DF_UltPos_Motor DEFAULT (0),
        vchUltimaAlarma     VARCHAR(60)   NULL,
        dtFechaRegistroUTC  DATETIME2(0)  NOT NULL,
        CONSTRAINT FK_GCIA_UltPos_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_UltPos_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant)
    );
    CREATE INDEX IX_GCIA_UltPos_Tenant ON [GCIA].[TrackingGPS_UltimaPosicion](iIdTenant, dtFechaRegistroUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[TrackingGPS_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[TrackingGPS_Historico] (
        iIdHistorico        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_TrackHist PRIMARY KEY,
        iIdTenant           INT                  NOT NULL,
        iIdUnidad           INT                  NOT NULL,
        flLatitud           FLOAT                NOT NULL,
        flLongitud          FLOAT                NOT NULL,
        flRumbo             FLOAT                NOT NULL CONSTRAINT DF_Hist_Rumbo DEFAULT (0),
        flVelocidad         FLOAT                NOT NULL CONSTRAINT DF_Hist_Vel DEFAULT (0),
        mNivelCombustible   DECIMAL(10,2)        NOT NULL CONSTRAINT DF_Hist_Comb DEFAULT (0),
        bEstadoMotor        BIT                  NOT NULL CONSTRAINT DF_Hist_Motor DEFAULT (0),
        vchAlarma           VARCHAR(60)          NULL,
        dtFechaRegistroUTC  DATETIME2(0)         NOT NULL,
        CONSTRAINT FK_GCIA_TrackHist_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_TrackHist_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant)
    );
    CREATE INDEX IX_GCIA_TrackHist_Tenant_Unidad_Fecha
        ON [GCIA].[TrackingGPS_Historico](iIdTenant, iIdUnidad, dtFechaRegistroUTC DESC)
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
        iIdTenant        INT               NOT NULL,
        iIdUnidad        INT               NOT NULL,
        vchUUID          VARCHAR(50)       NOT NULL,
        vchDestinatario  VARCHAR(150)      NULL,
        dtFechaInicioUTC DATETIME2(0)      NOT NULL,
        dtFechaFinUTC    DATETIME2(0)      NOT NULL,
        bHabilitado      BIT               NOT NULL CONSTRAINT DF_Links_Hab DEFAULT (1),
        dtFechaAltaUTC   DATETIME2(0)      NOT NULL CONSTRAINT DF_Links_Alta DEFAULT (SYSUTCDATETIME()),
        iIdUsuarioAlta   INT               NULL,
        CONSTRAINT FK_GCIA_Links_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Links_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE UNIQUE INDEX UQ_GCIA_Links_UUID ON [GCIA].[TrackingGPS_Links](vchUUID);
    CREATE INDEX IX_GCIA_Links_Tenant ON [GCIA].[TrackingGPS_Links](iIdTenant, bHabilitado);
END
GO

-- =========================================================================================
-- BLOQUE 4: BITÁCORA OPERATIVA (INCIDENCIAS, COMBUSTIBLE, MANTENIMIENTO, ODÓMETRO, FOTOS)
-- =========================================================================================

IF OBJECT_ID(N'[GCIA].[ContadorKilometraje]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ContadorKilometraje] (
        iIdContadorKilometraje   INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_ContadorKm PRIMARY KEY,
        iIdTenant                INT               NOT NULL,
        iIdUnidad                INT               NOT NULL,
        flKilometrajeAcumulado   FLOAT             NOT NULL CONSTRAINT DF_Km_Acum DEFAULT (0),
        vchFuenteActualizacion   VARCHAR(30)       NOT NULL CONSTRAINT DF_Km_Fuente DEFAULT ('GPS'),
        dtUltimaActualizacionUTC DATETIME2(0)      NOT NULL CONSTRAINT DF_Km_Fecha DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_ContadorKm_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_ContadorKm_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT UQ_GCIA_ContadorKm_Unidad   UNIQUE (iIdUnidad)
    );
    CREATE INDEX IX_GCIA_ContadorKm_Tenant ON [GCIA].[ContadorKilometraje](iIdTenant);
END
GO

IF OBJECT_ID(N'[GCIA].[Unidades_Planes_Mantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[Unidades_Planes_Mantenimiento] (
        iIdPlanMantenimiento     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_PlanesMant PRIMARY KEY,
        iIdTenant                INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Planes_Tenants  FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Planes_Unidades FOREIGN KEY (iIdUnidad) REFERENCES [GCIA].[Unidades](iIdUnidad)
    );
    CREATE INDEX IX_GCIA_Planes_Tenant_Unidad ON [GCIA].[Unidades_Planes_Mantenimiento](iIdTenant, iIdUnidad, bActivo);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraIncidencias]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraIncidencias] (
        iIdBitacoraIncidencia INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitIncidencias PRIMARY KEY,
        iIdTenant             INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Inc_Tenants    FOREIGN KEY (iIdTenant)         REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Inc_Unidades   FOREIGN KEY (iIdUnidad)         REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Inc_Operador   FOREIGN KEY (iIdOperador)       REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Inc_Tipo       FOREIGN KEY (iIdTipoIncidencia) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Inc_UsuAlta    FOREIGN KEY (iIdUsuarioAlta)    REFERENCES [GCIA].[Usuarios](iIdUsuario),
        CONSTRAINT FK_GCIA_Inc_UsuCierre  FOREIGN KEY (iIdUsuarioCierre)  REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Inc_Tenant_Estatus_Fecha
        ON [GCIA].[BitacoraIncidencias](iIdTenant, vchEstatus, dtFechaIncidenciaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraCombustible]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraCombustible] (
        iIdBitacoraCombustible  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitComb PRIMARY KEY,
        iIdTenant               INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Comb_Tenants  FOREIGN KEY (iIdTenant)      REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Comb_Unidades FOREIGN KEY (iIdUnidad)      REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Comb_Operador FOREIGN KEY (iIdOperador)    REFERENCES [GCIA].[Operadores](iIdOperador),
        CONSTRAINT FK_GCIA_Comb_UsuAlta  FOREIGN KEY (iIdUsuarioAlta) REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Comb_Tenant_Unidad_Fecha
        ON [GCIA].[BitacoraCombustible](iIdTenant, iIdUnidad, dtFechaCargaUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[BitacoraMantenimiento]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[BitacoraMantenimiento] (
        iIdBitacoraMantenimiento INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_BitMant PRIMARY KEY,
        iIdTenant                INT               NOT NULL,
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
        CONSTRAINT FK_GCIA_Mant_Tenants  FOREIGN KEY (iIdTenant)            REFERENCES [GCIA].[Tenants](iIdTenant),
        CONSTRAINT FK_GCIA_Mant_Unidades FOREIGN KEY (iIdUnidad)            REFERENCES [GCIA].[Unidades](iIdUnidad),
        CONSTRAINT FK_GCIA_Mant_Tipo     FOREIGN KEY (iIdTipoMantenimiento) REFERENCES [GCIA].[Catalogos](iIdCatalogo),
        CONSTRAINT FK_GCIA_Mant_Plan     FOREIGN KEY (iIdPlanMantenimiento) REFERENCES [GCIA].[Unidades_Planes_Mantenimiento](iIdPlanMantenimiento),
        CONSTRAINT FK_GCIA_Mant_UsuAlta  FOREIGN KEY (iIdUsuarioAlta)       REFERENCES [GCIA].[Usuarios](iIdUsuario)
    );
    CREATE INDEX IX_GCIA_Mant_Tenant_Unidad_Fecha
        ON [GCIA].[BitacoraMantenimiento](iIdTenant, iIdUnidad, dtFechaMantenimientoUTC DESC);
END
GO

IF OBJECT_ID(N'[GCIA].[ImagenesRegistro]', N'U') IS NULL
BEGIN
    CREATE TABLE [GCIA].[ImagenesRegistro] (
        iIdImagen       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_GCIA_Imagenes PRIMARY KEY,
        iIdTenant       INT               NOT NULL,
        vchTablaOrigen  VARCHAR(100)      NOT NULL,
        iIdRegistro     INT               NOT NULL,
        vchUrlImagen    NVARCHAR(500)     NOT NULL,
        vchBlobName     NVARCHAR(300)     NULL,
        vchDescripcion  NVARCHAR(200)     NULL,
        iOrden          INT               NOT NULL CONSTRAINT DF_Img_Orden DEFAULT (1),
        bActivo         BIT               NOT NULL CONSTRAINT DF_Img_Activo DEFAULT (1),
        iIdUsuarioAlta  INT               NULL,
        dtFechaAltaUTC  DATETIME2(0)      NOT NULL CONSTRAINT DF_Img_Alta DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_GCIA_Img_Tenants FOREIGN KEY (iIdTenant) REFERENCES [GCIA].[Tenants](iIdTenant)
    );
    CREATE INDEX IX_GCIA_Img_Tenant_Origen ON [GCIA].[ImagenesRegistro](iIdTenant, vchTablaOrigen, iIdRegistro);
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
-- BLOQUE 6: STORED PROCEDURES CLAVE CON AISLAMIENTO ESTRICTO MULTI-TENANT
-- =========================================================================================

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveAltaClienteCompleto]
-- Propósito: Alta atómica de un Cliente (Tenant) + Módulos + Usuario AdminCliente inicial
--            (exclusivo SuperAdmin).
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveAltaClienteCompleto]
(
    @vchRfc              VARCHAR(20),
    @vchRazonSocial      VARCHAR(200),
    @vchNombreComercial  VARCHAR(200),
    @vchEmailEmpresa     VARCHAR(150),
    @vchTelefono         VARCHAR(30) = NULL,
    @iLimiteUnidades     INT = 25,
    @iLimiteUsuarios     INT = 15,
    @vchAdminNombre      VARCHAR(100),
    @vchAdminApellido    VARCHAR(100),
    @vchAdminEmail       VARCHAR(150),
    @vchAdminPasswordHash VARCHAR(255),
    @iIdUsuarioAlta      INT,
    @LstModulos          [GCIA].[DT_ModuloAsignacion] READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @iIdTenant INT = -1, @iIdUsuarioAdmin INT = -1;

    BEGIN TRY
        IF EXISTS (SELECT 1 FROM [GCIA].[Usuarios] WITH(NOLOCK) WHERE vchEmail = @vchAdminEmail)
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Ya existe un usuario registrado con ese correo electrónico.' AS vchMessage,
                   -1 AS iIdTenant, -1 AS iIdUsuarioAdmin;
            RETURN;
        END

        BEGIN TRANSACTION;

        INSERT INTO [GCIA].[Tenants]
            (vchRfc, vchRazonSocial, vchNombreComercial, vchEmail, vchEmailAlertas, vchTelefono,
             iLimiteUnidades, iLimiteUsuarios, vchEstatusSuscripcion, bActivo, iIdUsuarioAlta)
        VALUES
            (@vchRfc, @vchRazonSocial, @vchNombreComercial, @vchEmailEmpresa, @vchEmailEmpresa, @vchTelefono,
             @iLimiteUnidades, @iLimiteUsuarios, 'Activa', 1, @iIdUsuarioAlta);

        SET @iIdTenant = SCOPE_IDENTITY();

        INSERT INTO [GCIA].[Usuarios]
            (iIdTenant, vchNombre, vchApellido, vchEmail, vchPasswordHash, vchRol, bRequiereCambioPassword, bActivo, iIdUsuarioAlta)
        VALUES
            (@iIdTenant, @vchAdminNombre, @vchAdminApellido, @vchAdminEmail, @vchAdminPasswordHash, 'AdminCliente', 1, 1, @iIdUsuarioAlta);

        SET @iIdUsuarioAdmin = SCOPE_IDENTITY();

        IF EXISTS (SELECT 1 FROM @LstModulos)
        BEGIN
            INSERT INTO [GCIA].[Tenant_Modulos] (iIdTenant, iIdModulo, bActivo)
            SELECT @iIdTenant, m.iIdModulo, m.bActivo
            FROM @LstModulos m
            INNER JOIN [GCIA].[Modulos] cat ON cat.iIdModulo = m.iIdModulo AND cat.bExclusivoSuperAdmin = 0;
        END
        ELSE
        BEGIN
            -- Por defecto habilitar todos los módulos comerciales activos
            INSERT INTO [GCIA].[Tenant_Modulos] (iIdTenant, iIdModulo, bActivo)
            SELECT @iIdTenant, iIdModulo, 1
            FROM [GCIA].[Modulos]
            WHERE bActivo = 1 AND bExclusivoSuperAdmin = 0;
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Cliente dado de alta exitosamente.' AS vchMessage,
               @iIdTenant AS iIdTenant, @iIdUsuarioAdmin AS iIdUsuarioAdmin;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult,
               CONCAT('spSaveAltaClienteCompleto: ', ERROR_MESSAGE()) AS vchMessage,
               -1 AS iIdTenant, -1 AS iIdUsuarioAdmin;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetUnidades]
-- Propósito: Lista unidades vehiculares con aislamiento estricto por @iIdTenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetUnidades]
(
    @iIdTenant           INT,
    @bEsSuperAdmin       BIT = 0,
    @iIdUnidad           INT = -1,
    @vchEstatusOperativo VARCHAR(25) = '',
    @bSoloActivas        BIT = 1
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdTenant, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido para consultar unidades.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        u.iIdUnidad,
        u.iIdTenant,
        t.vchNombreComercial AS vchNombreTenant,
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
    INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
    LEFT JOIN [GCIA].[Catalogos] c WITH(NOLOCK) ON u.iIdTipoUnidad = c.iIdCatalogo
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdTenant = u.iIdTenant
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdTenant <= 0 OR u.iIdTenant = @iIdTenant))
           OR (@bEsSuperAdmin = 0 AND u.iIdTenant = @iIdTenant))
      AND (@iIdUnidad <= 0 OR u.iIdUnidad = @iIdUnidad)
      AND (@vchEstatusOperativo = '' OR u.vchEstatusOperativo = @vchEstatusOperativo)
      AND (@bSoloActivas = 0 OR u.bHabilitado = 1)
    ORDER BY u.vchNumeroEconomico ASC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spSaveUnidad]
-- Propósito: Inserta/actualiza una unidad validando límite de unidades, pertenencia al
--            tenant, operador del mismo tenant y unicidad de placas/IMEI.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveUnidad]
(
    @iIdUnidad           INT,
    @iIdTenant           INT,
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
        IF ISNULL(@iIdTenant, 0) <= 0
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido.' AS vchMessage, -1 AS iIdUnidad;
            RETURN;
        END

        -- Validar que el operador asignado pertenezca al mismo Tenant
        IF (@iIdOperadorAsignado IS NOT NULL AND @iIdOperadorAsignado > 0)
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Operadores] WHERE iIdOperador = @iIdOperadorAsignado AND iIdTenant = @iIdTenant)
            BEGIN
                SELECT CAST(0 AS BIT) AS bResult, 'El operador seleccionado no pertenece a su empresa.' AS vchMessage, -1 AS iIdUnidad;
                RETURN;
            END
        END
        ELSE SET @iIdOperadorAsignado = NULL;

        SET @vchIMEI = NULLIF(LTRIM(RTRIM(@vchIMEI)), '');

        BEGIN TRANSACTION;

        IF (@iIdUnidad <= 0)
        BEGIN
            -- Validar límite comercial de unidades del Tenant
            DECLARE @iLimite INT, @iActuales INT;
            SELECT @iLimite = iLimiteUnidades FROM [GCIA].[Tenants] WHERE iIdTenant = @iIdTenant;
            SELECT @iActuales = COUNT(1) FROM [GCIA].[Unidades] WHERE iIdTenant = @iIdTenant AND bHabilitado = 1;

            IF (@iActuales >= @iLimite)
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult,
                       CONCAT('Ha alcanzado el límite contratado de ', @iLimite, ' unidades. Contacte a soporte para ampliar su plan.') AS vchMessage,
                       -1 AS iIdUnidad;
                RETURN;
            END

            INSERT INTO [GCIA].[Unidades]
                (iIdTenant, iIdTipoUnidad, iIdOperadorAsignado, vchNumeroEconomico, vchPlacas, vchMarca, vchModelo,
                 smAnio, vchColor, vchVIN, vchNumeroMotor, vchIMEI, vchTelefonoSimGPS, vchAseguradora, vchPolizaSeguro,
                 dtVigenciaPoliza, vchEstatusOperativo, bHabilitado, iIdUsuarioAlta)
            VALUES
                (@iIdTenant, @iIdTipoUnidad, @iIdOperadorAsignado, @vchNumeroEconomico, UPPER(LTRIM(RTRIM(@vchPlacas))),
                 @vchMarca, @vchModelo, @smAnio, @vchColor, @vchVIN, @vchNumeroMotor, @vchIMEI, @vchTelefonoSimGPS,
                 @vchAseguradora, @vchPolizaSeguro, @dtVigenciaPoliza, @vchEstatusOperativo, @bHabilitado, @iIdUsuarioOperacion);

            SET @iIdUnidad = SCOPE_IDENTITY();

            -- Inicializar odómetro en 0
            INSERT INTO [GCIA].[ContadorKilometraje] (iIdTenant, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdTenant, @iIdUnidad, 0, 'Inicial');

            -- Si el IMEI estaba en cuarentena, retirarlo de cuarentena
            IF @vchIMEI IS NOT NULL
                DELETE FROM [GCIA].[TrackingGPS_TramasNoAsignadas] WHERE vchIMEI = @vchIMEI;
        END
        ELSE
        BEGIN
            -- Guardia anti-IDOR: verificar que la unidad pertenezca al Tenant
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su empresa.' AS vchMessage, -1 AS iIdUnidad;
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
              AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant);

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
-- Propósito: Ingesta GPS desde Worker (Traccar/SinoTrack). Resuelve Unidad + Tenant por IMEI,
--            envía IMEIs desconocidos a cuarentena (NUNCA a Unidad #1), actualiza snapshot
--            de Torre de Control, acumula odómetro y evalúa alertas de mantenimiento.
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
    @dtFechaRegistroUTC DATETIME2(0) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @dtFechaRegistroUTC IS NULL SET @dtFechaRegistroUTC = SYSUTCDATETIME();
    SET @vchIMEI = LTRIM(RTRIM(ISNULL(@vchIMEI, '')));

    DECLARE @iIdUnidad INT = -1, @iIdTenant INT = -1, @vchPlacas VARCHAR(20) = '',
            @vchEmailAlertas VARCHAR(150) = '', @iIdHistorico BIGINT = -1,
            @flKmAcumulado FLOAT = 0, @bAlertaMant BIT = 0, @vchDetalleAlerta VARCHAR(500) = '';

    BEGIN TRY
        SELECT TOP 1
            @iIdUnidad = u.iIdUnidad,
            @iIdTenant = u.iIdTenant,
            @vchPlacas = u.vchPlacas,
            @vchEmailAlertas = COALESCE(NULLIF(t.vchEmailAlertas, ''), t.vchEmail, '')
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
        WHERE u.vchIMEI = @vchIMEI
          AND u.bHabilitado = 1
          AND t.bActivo = 1;

        -- IMEI no registrado: registrar en cuarentena y NO contaminar ninguna unidad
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
                   CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdTenant,
                   CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
                   '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
            RETURN;
        END

        BEGIN TRANSACTION;

        -- 1. Insertar en histórico particionable por tenant
        INSERT INTO [GCIA].[TrackingGPS_Historico]
            (iIdTenant, iIdUnidad, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchAlarma, dtFechaRegistroUTC)
        VALUES
            (@iIdTenant, @iIdUnidad, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @dtFechaRegistroUTC);

        SET @iIdHistorico = SCOPE_IDENTITY();

        -- 2. Actualizar Snapshot de Última Posición (Torre de Control < 5ms)
        MERGE [GCIA].[TrackingGPS_UltimaPosicion] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED AND @dtFechaRegistroUTC >= tgt.dtFechaRegistroUTC THEN
            UPDATE SET iIdTenant = @iIdTenant, iIdUltimoHistorico = @iIdHistorico,
                       flLatitud = @flLatitud, flLongitud = @flLongitud, flRumbo = @flRumbo,
                       flVelocidad = @flVelocidad, mNivelCombustible = @mNivelCombustible,
                       bEstadoMotor = @bEstadoMotor, vchUltimaAlarma = @vchAlarma,
                       dtFechaRegistroUTC = @dtFechaRegistroUTC
        WHEN NOT MATCHED THEN
            INSERT (iIdUnidad, iIdTenant, iIdUltimoHistorico, flLatitud, flLongitud, flRumbo, flVelocidad, mNivelCombustible, bEstadoMotor, vchUltimaAlarma, dtFechaRegistroUTC)
            VALUES (@iIdUnidad, @iIdTenant, @iIdHistorico, @flLatitud, @flLongitud, @flRumbo, @flVelocidad, @mNivelCombustible, @bEstadoMotor, @vchAlarma, @dtFechaRegistroUTC);

        -- 3. Acumular odómetro GPS (ignorar saltos absurdos > 50 km en una sola trama)
        DECLARE @flDeltaKm FLOAT = CASE WHEN @flDistanciaMetros > 0 AND @flDistanciaMetros <= 50000 THEN (@flDistanciaMetros / 1000.0) ELSE 0 END;

        MERGE [GCIA].[ContadorKilometraje] AS tgt
        USING (SELECT @iIdUnidad AS iIdUnidad) AS src ON tgt.iIdUnidad = src.iIdUnidad
        WHEN MATCHED THEN
            UPDATE SET flKilometrajeAcumulado = tgt.flKilometrajeAcumulado + @flDeltaKm,
                       vchFuenteActualizacion = 'GPS',
                       dtUltimaActualizacionUTC = SYSUTCDATETIME()
        WHEN NOT MATCHED THEN
            INSERT (iIdTenant, iIdUnidad, flKilometrajeAcumulado, vchFuenteActualizacion)
            VALUES (@iIdTenant, @iIdUnidad, @flDeltaKm, 'GPS');

        SELECT @flKmAcumulado = flKilometrajeAcumulado FROM [GCIA].[ContadorKilometraje] WHERE iIdUnidad = @iIdUnidad;

        -- 4. Evaluar si se disparó una nueva alerta de mantenimiento preventivo
        SELECT TOP 1
            @bAlertaMant = 1,
            @vchDetalleAlerta = CONCAT(vchNombreServicio, ' (',
                CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END,
                ': ', CAST(ROUND(@flKmAcumulado, 1) AS VARCHAR(20)), ' / ', CAST(ROUND(flKmProximoServicio, 1) AS VARCHAR(20)), ' km)')
        FROM [GCIA].[Unidades_Planes_Mantenimiento]
        WHERE iIdUnidad = @iIdUnidad AND iIdTenant = @iIdTenant AND bActivo = 1
          AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado)
          AND (dtUltimaAlertaEnviadaUTC IS NULL OR DATEDIFF(HOUR, dtUltimaAlertaEnviadaUTC, SYSUTCDATETIME()) >= 24);

        IF @bAlertaMant = 1
        BEGIN
            UPDATE [GCIA].[Unidades_Planes_Mantenimiento]
            SET dtUltimaAlertaEnviadaUTC = SYSUTCDATETIME(),
                vchUltimoEstatusAlertado = CASE WHEN @flKmAcumulado >= flKmProximoServicio THEN 'VENCIDO' ELSE 'PROXIMO' END
            WHERE iIdUnidad = @iIdUnidad AND iIdTenant = @iIdTenant AND bActivo = 1
              AND @flKmAcumulado >= (flKmProximoServicio - flKmAvisoAnticipado);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Trama GPS procesada.' AS vchMessage,
               @iIdHistorico AS iIdHistorico, @iIdUnidad AS iIdUnidad, @iIdTenant AS iIdTenant,
               @flKmAcumulado AS flKilometrajeAcumulado, @bAlertaMant AS bAlertaMantenimiento,
               @vchDetalleAlerta AS vchDetalleAlerta, @vchEmailAlertas AS vchEmailAlertas, @vchPlacas AS vchPlacas;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT CAST(0 AS BIT) AS bResult, CONCAT('spSaveTrackingData: ', ERROR_MESSAGE()) AS vchMessage,
               CAST(-1 AS BIGINT) AS iIdHistorico, -1 AS iIdUnidad, -1 AS iIdTenant,
               CAST(0 AS FLOAT) AS flKilometrajeAcumulado, CAST(0 AS BIT) AS bAlertaMantenimiento,
               '' AS vchDetalleAlerta, '' AS vchEmailAlertas, '' AS vchPlacas;
    END CATCH
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTorreControlUltimasPosiciones]
-- Propósito: Consulta ultrarrápida desde snapshot UltimaPosicion, 100% aislada por Tenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTorreControlUltimasPosiciones]
(
    @iIdTenant     INT,
    @bEsSuperAdmin BIT = 0
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdTenant, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        ISNULL(up.iIdUltimoHistorico, 0) AS iIdHistorico,
        u.iIdUnidad,
        u.iIdTenant,
        t.vchNombreComercial AS vchNombreTenant,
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
    INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
    LEFT JOIN [GCIA].[Operadores] op WITH(NOLOCK) ON u.iIdOperadorAsignado = op.iIdOperador AND op.iIdTenant = u.iIdTenant
    LEFT JOIN [GCIA].[TrackingGPS_UltimaPosicion] up WITH(NOLOCK) ON u.iIdUnidad = up.iIdUnidad
    LEFT JOIN [GCIA].[ContadorKilometraje] ck WITH(NOLOCK) ON u.iIdUnidad = ck.iIdUnidad
    WHERE u.bHabilitado = 1
      AND ((@bEsSuperAdmin = 1 AND (@iIdTenant <= 0 OR u.iIdTenant = @iIdTenant))
           OR (@bEsSuperAdmin = 0 AND u.iIdTenant = @iIdTenant))
    ORDER BY bEnLinea DESC, u.vchPlacas ASC;
END
GO

-- -----------------------------------------------------------------------------------------
-- SP: [GCIA].[spGetTrackingHistoricoRuta]
-- Propósito: Consulta recorrido histórico por fechas o últimas N posiciones con guardia Tenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetTrackingHistoricoRuta]
(
    @iIdTenant         INT,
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
        WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant)
    )
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su empresa.' AS vchMessage;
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
          AND (@bEsSuperAdmin = 1 OR h.iIdTenant = @iIdTenant)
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
-- Propósito: Registra o actualiza incidencias operativas diarias con aislamiento por Tenant.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spSaveBitacoraIncidencia]
(
    @iIdBitacoraIncidencia INT,
    @iIdTenant             INT,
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
        -- Validar pertenencia de la unidad al Tenant
        IF NOT EXISTS (SELECT 1 FROM [GCIA].[Unidades] WHERE iIdUnidad = @iIdUnidad AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
        BEGIN
            SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la unidad no pertenece a su empresa.' AS vchMessage, -1 AS iIdBitacoraIncidencia;
            RETURN;
        END

        BEGIN TRANSACTION;

        IF @iIdBitacoraIncidencia <= 0
        BEGIN
            INSERT INTO [GCIA].[BitacoraIncidencias]
                (iIdTenant, iIdUnidad, iIdOperador, iIdTipoIncidencia, vchSeveridad, vchEstatus,
                 vchTitulo, vchDescripcion, dtFechaIncidenciaUTC, flKilometraje, flLatitud, flLongitud,
                 mCostoEstimado, vchUrlEvidencia, iIdUsuarioAlta)
            VALUES
                (@iIdTenant, @iIdUnidad, NULLIF(@iIdOperador, 0), @iIdTipoIncidencia, @vchSeveridad, 'Abierta',
                 @vchTitulo, @vchDescripcion, @dtFechaIncidenciaUTC, @flKilometraje, @flLatitud, @flLongitud,
                 @mCostoEstimado, @vchUrlEvidencia, @iIdUsuarioOperacion);

            SET @iIdBitacoraIncidencia = SCOPE_IDENTITY();
        END
        ELSE
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM [GCIA].[BitacoraIncidencias] WHERE iIdBitacoraIncidencia = @iIdBitacoraIncidencia AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS bResult, 'Acceso denegado: la incidencia no pertenece a su empresa.' AS vchMessage, -1 AS iIdBitacoraIncidencia;
                RETURN;
            END

            UPDATE [GCIA].[BitacoraIncidencias] WITH(ROWLOCK)
            SET iIdTipoIncidencia = @iIdTipoIncidencia,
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
              AND (@bEsSuperAdmin = 1 OR iIdTenant = @iIdTenant);
        END

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS bResult, 'Incidencia guardada correctamente.' AS vchMessage,
               @iIdBitacoraIncidencia AS iIdBitacoraIncidencia,
               t.vchEmailAlertas AS vchEmailAlertas,
               u.vchPlacas AS vchPlacas
        FROM [GCIA].[Unidades] u WITH(NOLOCK)
        INNER JOIN [GCIA].[Tenants] t WITH(NOLOCK) ON u.iIdTenant = t.iIdTenant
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
-- Propósito: Consulta incidencias filtradas por Tenant, unidad, estatus y severidad.
-- -----------------------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE [GCIA].[spGetBitacoraIncidencias]
(
    @iIdTenant    INT,
    @bEsSuperAdmin BIT = 0,
    @iIdUnidad    INT = -1,
    @vchEstatus   VARCHAR(20) = '',
    @vchSeveridad VARCHAR(20) = ''
)
AS
BEGIN
    SET NOCOUNT ON;

    IF (@bEsSuperAdmin = 0 AND ISNULL(@iIdTenant, 0) <= 0)
    BEGIN
        SELECT CAST(0 AS BIT) AS bResult, 'Tenant inválido.' AS vchMessage;
        RETURN;
    END

    SELECT
        CAST(1 AS BIT) AS bResult,
        '' AS vchMessage,
        i.iIdBitacoraIncidencia,
        i.iIdTenant,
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
    WHERE ((@bEsSuperAdmin = 1 AND (@iIdTenant <= 0 OR i.iIdTenant = @iIdTenant))
           OR (@bEsSuperAdmin = 0 AND i.iIdTenant = @iIdTenant))
      AND (@iIdUnidad <= 0 OR i.iIdUnidad = @iIdUnidad)
      AND (@vchEstatus = '' OR i.vchEstatus = @vchEstatus)
      AND (@vchSeveridad = '' OR i.vchSeveridad = @vchSeveridad)
    ORDER BY i.dtFechaIncidenciaUTC DESC;
END
GO
```

*(En fase de implementación se completarán en el mismo archivo SQL los SPs espejo con idéntica guardia `@iIdTenant`/`@bEsSuperAdmin`: `spGetOperadores`, `spSaveOperador`, `spGetBitacoraCombustible`, `spSaveBitacoraCombustible`, `spGetBitacoraMantenimiento`, `spSaveBitacoraMantenimiento` con reinicio automático de plan, `spGetPlanesMantenimiento`, `spSavePlanMantenimiento`, `spGetDashboardResumenCliente`, `spGetTramasNoAsignadas`, `spSaveRefreshToken` y `spRevokeRefreshToken`.)*

---

## 4. Contratos en Capa `.Share` (`Objects` y `DtoModels`)

Todos los modelos en `GeoConecta.Share` se alinean 1:1 en nombre y tipo con las columnas de `[GCIA]`, eliminando referencias a `Proveedores_Unidades_Vehiculares`, `Proveedores_Contactos` y `Proveedores_Operadores`.

### 4.1 `Objects` (Entidades compartidas API ↔ PWA)
- **`GeoConecta.Share/Objects/TenantsModulo/TenantResumen.cs`**: `iIdTenant`, `vchRfc`, `vchRazonSocial`, `vchNombreComercial`, `vchEmail`, `vchEmailAlertas`, `vchTelefono`, `iLimiteUnidades`, `iLimiteUsuarios`, `vchEstatusSuscripcion`, `bActivo`, `iTotalUnidades`, `iTotalUsuarios`, `iIncidenciasAbiertas`.
- **`GeoConecta.Share/Objects/UnidadesModulo/UnidadVehicular.cs`** *(reemplaza `Proveedores_Unidades_Vehiculares`)*: `iIdUnidad`, `iIdTenant`, `vchNombreTenant`, `iIdTipoUnidad`, `vchTipoUnidad`, `iIdOperadorAsignado`, `vchNombreOperador`, `vchNumeroEconomico`, `vchPlacas`, `vchMarca`, `vchModelo`, `smAnio`, `vchColor`, `vchVIN`, `vchNumeroMotor`, `vchIMEI`, `vchTelefonoSimGPS`, `vchAseguradora`, `vchPolizaSeguro`, `dtVigenciaPoliza`, `vchEstatusOperativo`, `bHabilitado`, `flKilometrajeActual`, `bEnLinea`.
- **`GeoConecta.Share/Objects/OperadoresModulo/Operador.cs`** *(reemplaza `Personas` + `Proveedores_Operadores`)*: `iIdOperador`, `iIdTenant`, `iIdUsuario`, `vchNombreCompleto`, `vchTelefono`, `vchCurp`, `vchLicenciaNumero`, `vchLicenciaTipo`, `dtLicenciaVigencia`, `vchTipoSangre`, `vchContactoEmergencia`, `vchTelefonoEmergencia`, `bHabilitado`.
- **`GeoConecta.Share/Objects/UsuariosModulo/Usuario.cs`**: `iIdUsuario`, `iIdTenant`, `vchNombreEmpresa`, `vchNombre`, `vchApellido`, `vchEmail`, `vchTelefono`, `vchPuesto`, `vchRol`, `bRequiereCambioPassword`, `bActivo`, `dtUltimoAccesoUTC`, `dtFechaAltaUTC`.
- **`GeoConecta.Share/Objects/BitacoraModulo/BitacoraIncidencia.cs`** *(Nuevo)*: `iIdBitacoraIncidencia`, `iIdTenant`, `iIdUnidad`, `vchPlacas`, `vchMarcaModelo`, `iIdOperador`, `vchNombreOperador`, `iIdTipoIncidencia`, `vchTipoIncidencia`, `vchSeveridad`, `vchEstatus`, `vchTitulo`, `vchDescripcion`, `dtFechaIncidenciaUTC`, `flKilometraje`, `flLatitud`, `flLongitud`, `mCostoEstimado`, `vchResolucion`, `vchUrlEvidencia`, `vchReportadoPor`, `dtFechaAltaUTC`, `dtFechaCierreUTC`.
- **`GeoConecta.Share/Objects/BitacoraModulo/BitacoraCombustible.cs`**: agrega `iIdOperador`, `vchNombreOperador`, `mPrecioPorLitro`, `vchEstacion`, `vchFolioTicket`, `vchUrlComprobante`, `bAnomaliaDetectada`.
- **`GeoConecta.Share/Objects/BitacoraModulo/BitacoraMantenimiento.cs`**: agrega `iIdPlanMantenimiento`, `vchTallerOProveedor`, `vchUrlComprobante`.
- **`GeoConecta.Share/Objects/TrackingModulo/TorreControl_Unidad.cs`**: actualiza PK a `iIdUnidad`, agrega `vchNumeroEconomico`, `vchNombreOperador`, `vchEstatusOperativo`, `flKilometrajeActual`.
- **`GeoConecta.Share/Objects/TrackingModulo/TramaNoAsignada.cs`** *(Nuevo — SuperAdmin)*: `iIdTramaNoAsignada`, `vchIMEI`, `flUltimaLatitud`, `flUltimaLongitud`, `flUltimaVelocidad`, `iTotalTramas`, `dtPrimeraTramaUTC`, `dtUltimaTramaUTC`.
- **`GeoConecta.Share/Objects/DashboardModulo/DashboardResumenCliente.cs`** *(Nuevo)*: `iTotalUnidades`, `iUnidadesEnLinea`, `iUnidadesEnTaller`, `iIncidenciasAbiertas`, `iIncidenciasCriticas`, `iAlertasMantenimientoVencidas`, `iAlertasMantenimientoProximas`, `mGastoCombustibleMes`, `mGastoMantenimientoMes`, `flRendimientoPromedioKmL`.

### 4.2 `DtoModels` (Peticiones y Respuestas)
- **`AuthModulo`**: `DtoLoginRequest`, `DtoLoginResponse` (incluye `vchRefreshToken` + `dtExpiracion`), `DtoRefreshTokenRequest` (`vchRefreshToken`), `DtoCambiarPassword`.
- **`TenantsModulo`**: `DtoGetTenants`, `DtoSaveTenant`, `DtoSaveAltaClienteCompleto` (incluye `List<DtoModuloAsignacion> LstModulos`), `DtoCambiarEstatusTenant`.
- **`UnidadesModulo`**: `DtoGetUnidades`, `DtoSaveUnidad`.
- **`OperadoresModulo`**: `DtoGetOperadores`, `DtoSaveOperador`.
- **`UsuariosModulo`**: `DtoGetUsuarios`, `DtoSaveUsuario` (incluye `vchPassword` en texto plano opcional para alta/reset que Domain hashea con PBKDF2).
- **`BitacoraModulo`**: `DtoGetBitacoraIncidencias`, `DtoSaveBitacoraIncidencia`, `DtoGetBitacoraCombustible`, `DtoSaveBitacoraCombustible`, `DtoGetBitacoraMantenimiento`, `DtoSaveBitacoraMantenimiento`, `DtoGetPlanesMantenimiento`, `DtoSavePlanMantenimiento`, `DtoGetContadorKilometraje`, `DtoSaveContadorKilometraje`.
- **`TrackingModulo`**: `DtoGetTorreControl`, `DtoGetTrackingHistoricoRuta` (`iIdUnidad`, `dtFechaInicioUTC`, `dtFechaFinUTC`, `iTop`), `DtoGetTrackingLinks`, `DtoSaveTrackingLink`, `DtoDeleteTrackingLink`, `DtoGetTramasNoAsignadas`.

---

## 5. Capa `.API` (Infrastructure, Domain, Seguridad y Controllers `Post...`)

Siguiendo estrictamente `PlantillaPWA/AGENTS.md` y Metodología Engrama:
- **Todo controlador** usa `[Route("api/[controller]")]` y **únicamente `[HttpPost("Post...")]`** (sin nombres de DTO en la ruta, sin `[HttpGet]` salvo subida de archivo autenticada en `AzureBlobController`).
- **Todo repositorio** inyecta únicamente `IDapperManagerHelper` y pasa siempre `shema: "GCIA"`.
- **Ninguna regla de negocio en Controllers**; los controladores son delgados y delegan al Domain inyectando el contexto de seguridad (`ITenantContext`).

### 5.1 Componentes Transversales de Seguridad (Nuevos / Refactorizados)
1. **`Helpers/Security/ITenantContext.cs` + `TenantContext.cs`**:
   - Expone `int UserId`, `int TenantId`, `string Role`, `bool IsSuperAdmin`, `bool IsAdminCliente`, `bool IsOperativo`, `bool IsSoloLectura`.
   - Método `int RequireTenantId()` que lanza `UnauthorizedAccessException` si `!IsSuperAdmin && TenantId <= 0` (elimina el fail-open `return 1` de `ClaimsPrincipalExtensions`).
   - Método `int ResolveTargetTenantId(int requestedTenantId)`: si `IsSuperAdmin`, permite `requestedTenantId` (`-1` para global); en cualquier otro rol **siempre devuelve `RequireTenantId()`**.
2. **`Helpers/Security/IPasswordHasherService.cs` + `Pbkdf2PasswordHasherService.cs`**:
   - Reemplaza los 3 `SHA256` duplicados. Usa `Rfc2898DeriveBytes.Pbkdf2` con salt de 16 bytes, 100,000 iteraciones y comparación en tiempo constante (`CryptographicOperations.FixedTimeEquals`).
3. **`Program.cs` (API)**:
   - Elimina secreto JWT hardcodeado; valida `Jwt:Key` obligatorio.
   - Cambia CORS a orígenes explícitos de `appsettings.json` (`Cors:AllowedOrigins`).
   - Agrega política de autorización por roles (`SoloSuperAdmin`, `AdminOSuperAdmin`, `OperacionEscritura`, `SoloLecturaOMas`).

### 5.2 Mapa de Controladores, Rutas `Post...` y Políticas de Autorización

| Controlador | Autorización Base | Endpoints (`POST api/{Controller}/Post...`) | Reglas de Seguridad / Domain |
|---|---|---|---|
| `AuthController` | `[AllowAnonymous]` / `[Authorize]` | `PostLogin`, `PostRefreshToken`, `PostLogout`, `PostCambiarPassword` | `PostRefreshToken` valida token opaco hasheado en `Usuarios_RefreshTokens` y lo rota; **elimina `ReadJwtToken` sin firma**. |
| `TenantsController` | `[Authorize(Roles = "SuperAdmin")]` | `PostGetTenantsResumen`, `PostSaveAltaClienteCompleto`, `PostSaveTenant`, `PostGetTenantUsuarios`, `PostSaveTenantModulos` | `PostSaveAltaClienteCompleto` envía TVP `DT_ModuloAsignacion` con `GetWithListAsync` y hashea la contraseña del `AdminCliente` con PBKDF2. |
| `UnidadesController` | `[Authorize(Policy = "Modulo.MOD_UNIDADES")]` | `PostGetUnidades`, `PostSaveUnidad` | `PostSaveUnidad` requiere rol `AdminCliente` o `SuperAdmin` (`Operativo` y `SoloLectura` solo consultan). Fuerza `iIdTenant` desde `ITenantContext`. |
| `OperadoresController` *(reemplaza `PersonasController`)* | `[Authorize(Policy = "Modulo.MOD_UNIDADES")]` | `PostGetOperadores`, `PostSaveOperador` | Cierra la brecha anónima de `PersonasController`. Solo `AdminCliente`/`SuperAdmin` escriben. |
| `UsuariosController` | `[Authorize(Roles = "SuperAdmin,AdminCliente")]` | `PostGetUsuarios`, `PostSaveUsuario`, `PostResetPassword` | `AdminCliente` **nunca** puede asignar `vchRol = "SuperAdmin"` ni ver/editar usuarios fuera de su `iIdTenant`. `UsuariosDomain` hashea con `IPasswordHasherService`. |
| `BitacoraController` | `[Authorize(Policy = "Modulo.MOD_BITACORA")]` | `PostGetBitacoraIncidencias`, `PostSaveBitacoraIncidencia`, `PostGetBitacoraCombustible`, `PostSaveBitacoraCombustible`, `PostGetBitacoraMantenimiento`, `PostSaveBitacoraMantenimiento`, `PostGetPlanesMantenimiento`, `PostSavePlanMantenimiento`, `PostGetContadorKilometraje`, `PostSaveContadorKilometraje`, `PostAnalizarFlotillaIA`, `PostChatFlotillaIA`, `PostGetResumenConsumoIA` | `Operativo` puede registrar incidencias, combustible y mantenimiento; `SoloLectura` bloqueado en `PostSave*`. Incidencias `Alta`/`Critica` envían correo automático a `vchEmailAlertas` del Tenant. `PostEnviarCorreoPrueba` se mueve a `TenantsController` (`SuperAdmin`). |
| `TrackingController` | `[Authorize(Policy = "Modulo.MOD_TRACKING")]` | `PostGetTorreControl`, `PostGetTrackingHistoricoRuta`, `PostGetTrackingLinks`, `PostSaveTrackingLink`, `PostDeleteTrackingLink`, `PostGetTramasNoAsignadas` *(solo `SuperAdmin`)*, `PostGetParametroPorAlias` | `PostGetTrackingHistoricoRuta` exige validación `iIdTenant` en API y SP. Se elimina `TrackingGPS_Monitoreos` sin uso real si no aplica o se blinda con `iIdTenant`. |
| `DashboardController` *(Nuevo)* | `[Authorize]` | `PostGetDashboardResumen` | Retorna KPIs consolidados del `iIdTenant` en una sola llamada rápida. |
| `CatalogosController` | `[Authorize]` | `PostGetCatalogos`, `PostGetGrupos` (`SuperAdmin`), `PostSaveGrupos` (`SuperAdmin`), `PostSaveCatalogos` (`SuperAdmin`) | Lectura de catálogos para combos del cliente; escritura solo `SuperAdmin`. |
| `AzureBlobController` | `[Authorize]` | `UploadDocument` (validado), `PostSaveImagenRegistro` | Valida MIME (`image/jpeg`, `image/png`, `image/webp`, `application/pdf`), tamaño `<= 5 MB`, guarda bajo ruta `tenant-{TenantId}/{modulo}/{guid}{ext}` y persiste `iIdTenant` en `ImagenesRegistro`. |

*(Se retiran los endpoints públicos `PostSaveTenantRegistration` y los `[HttpGet]` de `EntitlementsController`, pasando la lectura de catálogo de módulos a `POST api/Tenants/PostGetModulosCatalogo` para `SuperAdmin`.)*

---

## 6. Pantallas y Flujos Blazor PWA / Worker

### 6.1 Reestructura de Navegación y Experiencia de Usuario (PWA)
Se corrige el `MainLayout.razor` actual (eliminando mojibake, botón público "Registrar Empresa", carrito "Mi Suscripción" para clientes y el acceso sin autenticación en `PuedeAccederModulo`) para ofrecer **3 experiencias claras según el rol**:

1. **Consola `SuperAdmin` (El Patrón)**:
   - **Clientes (Tenants)**: Tabla de clientes con estado, unidades usadas vs límite (`4 / 25`), usuarios activos e incidencias abiertas + botón **"Nuevo Cliente (Wizard 1 Paso)"**.
   - **Dispositivos GPS en Cuarentena**: Lista de IMEIs que están transmitiendo a Traccar sin estar vinculados a ninguna unidad, con acción directa **"Asignar a Unidad / Cliente"**.
   - **Selector de Contexto de Soporte**: Permite elegir Cliente A o Cliente B con un banner visible (`Modo Soporte: Viendo datos de [Cliente X]`) para jamás confundirse.
   - **Catálogos Globales & Parámetros SMTP/IA**.
2. **Portal `AdminCliente` (Dueño / Jefe de Flotilla)**:
   - **Dashboard Ejecutivo (`/`)**: 4 tarjetas KPI (*Unidades En Línea*, *Incidencias Abiertas*, *Alertas Preventivas*, *Gasto Combustible + Mantenimiento del Mes*), tabla de vencimientos próximos (seguros y licencias) y accesos directos.
   - **Torre de Control GPS**:
     - Mapa en vivo conectado a SignalR con JWT (`?access_token=...`) suscrito únicamente a su `tenant_{id}`.
     - Lista lateral con búsqueda por placas/económico/chofer, badge En Línea/Sin señal, motor ON/OFF, velocidad y odómetro.
     - **Panel de Historial de Recorridos mejorado**: botones rápidos (*Hoy*, *Ayer*, *7 días*, *Rango personalizado* o últimas 20/50/100 posiciones), resumen del recorrido (km, velocidad máx., paradas) y timeline clickeable.
     - **Enlaces Temporales de Rastreo**: generar y revocar links compartibles con vigencia.
   - **Mi Flotilla (Unidades + Choferes)**:
     - Pestaña *Unidades*: Grid limpio + Formulario con pestañas (*Datos Vehículo*, *Dispositivo GPS IMEI*, *Seguro y Estatus*) + botón para abrir Ficha 360° (bitácora filtrada de esa unidad).
     - Pestaña *Choferes / Operadores*: CRUD directo con semáforo de vigencia de licencia.
   - **Bitácora Operativa** (4 pestañas ordenadas):
     - *Incidencias* (filtro por estatus/severidad, flujo `Abierta → EnAtencion → Resuelta → Cerrada`, visor de foto de evidencia).
     - *Combustible* (cálculo automático km/L, badge rojo si `bAnomaliaDetectada`, ticket adjunto).
     - *Mantenimientos* (opción "Vincular a Plan Preventivo" para reinicio automático de km).
     - *Odómetro & Planes Preventivos* (semáforo `OK / PROXIMO / VENCIDO`, calibración de odómetro).
   - **Mi Equipo (Contactos Operativos / Usuarios)**: Alta de contactos operativos (`Operativo` o `SoloLectura`), reseteo de contraseña y activación/desactivación dentro de su propio Tenant.
   - **Copiloto IA**: Análisis de rendimiento, costos e incidencias estrictamente con datos de su Tenant.
3. **Vista `Operativo` (Contacto Operativo — Optimizada para Móvil y Escritorio)**:
   - Al entrar, muestra un **Tablero Operativo Rápido** con 3 acciones grandes:
     - **"Reportar Incidencia"** (elige unidad, severidad, descripción, toma/sube foto desde el celular).
     - **"Registrar Carga de Combustible"** (elige unidad, litros, monto, odómetro, sube foto del ticket).
     - **"Ver Mapa en Vivo"** (Torre de Control solo de las unidades de su empresa).
   - Oculta totalmente menús administrativos (`Mi Equipo`, `Clientes`, `Catálogos`).

### 6.2 Correcciones Técnicas en PWA y `GeoConecta.Worker`
- **PWA (`Program.cs` y `MainTracking.cs`)**:
  - Leer `ApiBaseUrl` y `WorkerSignalRUrl` (en **HTTPS/WSS**) desde `wwwroot/appsettings.json` y `appsettings.Production.json` (eliminar `https://localhost:7196/` y `http://47.88.77.183:5054/hubs/tracking` hardcodeados).
  - En `MainTracking.InitializeSignalRAsync()`, pasar `options.AccessTokenProvider = () => _authStateProvider.GetTokenAsync()` y filtrar defensivamente por `TenantId` antes de actualizar `LstTorreControl`.
  - Migrar `PageTracking.razor.cs` a `BaseMenuCommands + MenuItemsFactory` y garantizar codificación UTF-8 limpia en `MainLayout.razor`.
  - Al cerrar sesión (`CerrarSesionAsync`), desconectar y hacer `DisposeAsync()` del `HubConnection` de SignalR para que no queden listeners activos al cambiar de usuario en el mismo navegador.
- **Worker (`GeoConecta.Worker/Program.cs`, `TrackingHub.cs`, `GpsIngestionController.cs`)**:
  - Agregar `AddAuthentication(JwtBearerDefaults.AuthenticationScheme)` con la misma configuración `Jwt:Key/Issuer/Audience`, soportando `OnMessageReceived` para extraer `access_token` del querystring en `/hubs/tracking`.
  - Proteger `TrackingHub` con `[Authorize]` y en `OnConnectedAsync()` agregar la conexión a `Groups.AddToGroupAsync(Context.ConnectionId, $"tenant_{tenantId}")` (o `"superadmin_global"`).
  - Proteger `GpsIngestionController.PostIngestTrackingData` validando el header `X-Webhook-Secret` contra `Configuration["Traccar:WebhookSecret"]`.
  - Emitir SignalR **únicamente** a `_hubContext.Clients.Groups($"tenant_{data.iIdTenant}", "superadmin_global").SendAsync("ReceiveTrackingUpdate", signalRPayload)` solo cuando `data.bResult && data.iIdTenant > 0`.

---

## 7. Plan de Pruebas E2E Playwright y Aislamiento entre Clientes

Este plan se automatizará en `D:\Proyectos\Test Proyecto` con `agente-qa-e2e` usando **3 identidades reales sembradas en pruebas**: `SuperAdmin`, `AdminClienteA` / `OperativoA` (Tenant 1) y `AdminClienteB` / `OperativoB` (Tenant 2).

### 7.1 Suite Crítica de Aislamiento Multi-Tenant (Bloqueante para Salida a Producción)
1. **Aislamiento de Unidades y Operadores (UI + API):**
   - `AdminClienteA` crea unidad `AAA-001` (IMEI `111111111111111`) y chofer `Juan A`.
   - `AdminClienteB` crea unidad `BBB-002` (IMEI `222222222222222`) y chofer `Pedro B`.
   - Verificar que `AdminClienteA` **nunca** ve `BBB-002` ni `Pedro B` en UI ni en `POST api/Unidades/PostGetUnidades`.
   - **Prueba IDOR directa vía API:** Con el JWT de `AdminClienteA`, invocar `PostSaveUnidad`, `PostGetTrackingHistoricoRuta`, `PostSaveBitacoraCombustible` y `PostSaveBitacoraIncidencia` enviando el `iIdUnidad` de `BBB-002`. **Esperado:** rechazo (`400/403`, `bResult = false`, `"Acceso denegado: la unidad no pertenece a su empresa"`).
2. **Aislamiento de SignalR en Tiempo Real (Prueba del bug original):**
   - Abrir dos contextos de navegador simultáneos: `contextA` logueado como `AdminClienteA` en Torre de Control y `contextB` logueado como `AdminClienteB` en Torre de Control.
   - Enviar webhook GPS simulado a `GeoConecta.Worker` con IMEI `222222222222222` (Cliente B).
   - **Esperado:** El marcador se mueve en `contextB` y **NO aparece ninguna unidad nueva ni actualización en `contextA`**.
   - Enviar webhook GPS con IMEI desconocido `999999999999999`. **Esperado:** No altera la Unidad #1 de Cliente A; aparece en *Cuarentena de Dispositivos* solo para `SuperAdmin`.
3. **Seguridad de Autenticación y Roles:**
   - Intentar `PostRefreshToken` con un JWT forjado sin firma válida -> **Esperado: `401 Unauthorized`**.
   - Intentar acceder sin token a `api/Operadores/PostGetOperadores` y `api/AzureBlob/UploadDocument` -> **Esperado: `401 Unauthorized`**.
   - Logueado como `OperativoA`, verificar que puede crear una incidencia y una carga de combustible, pero recibe **`403 Forbidden`** al intentar `api/Usuarios/PostSaveUsuario` o `api/Tenants/PostGetTenantsResumen`.
   - Logueado como `AdminClienteA`, intentar crear usuario con `vchRol: "SuperAdmin"` -> **Esperado: rechazo `400/403`**.
4. **Flujo Operativo End-to-End Completo (Por Cliente):**
   - `SuperAdmin` usa el Wizard para dar de alta Cliente C -> inicia sesión `AdminClienteC` -> crea unidad + chofer + contacto operativo -> inicia sesión `OperativoC` -> reporta incidencia con foto + carga de combustible -> `AdminClienteC` ve la incidencia en Dashboard, la resuelve (`Resuelta`), registra mantenimiento ligado al plan preventivo y verifica que el semáforo vuelva a `OK` -> consulta historial de recorrido GPS por rango de fechas.
5. **Suspensión de Cuenta (`ModuleGateMiddleware`):**
   - `SuperAdmin` cambia estatus del Cliente B a `Suspendida` -> verificar que `AdminClienteB` y `OperativoB` reciben bloqueo controlado `403` sin afectar al Cliente A.

---

## 8. Estrategia de Ejecución por Fases y Checklist

Para lograr una reestructura limpia, sin regresiones y lista para vender a los 2 primeros clientes en el menor tiempo posible:

### Fase 1 — Base de Datos Limpia `[GCIA]` (Revisión y Ejecución por el Patrón)
- [ ] Depositar script SQL definitivo en `D:\Proyectos\agentes\scripts-sql-pendientes\GeoConecta\20261201_01_Reestructura_MultiTenant_GCIA.sql` + script de semillas (`SuperAdmin`, módulos base, grupos/catálogos: Tipos de Unidad, Tipos de Mantenimiento, Tipos de Incidencia, parámetros SMTP/tracking).
- [ ] El Patrón revisa y ejecuta el script en SQL Server (activando `@bEjecutarLimpiezaTotal = 1` si confirma el arranque en limpio).

### Fase 2 — Blindaje de Seguridad, `.Share` y `.API` Core
- [ ] Actualizar `GeoConecta.Share` (`Objects` y `DtoModels` de Tenants, Unidades, Operadores, Usuarios, Incidencias, Combustible, Mantenimiento, Tracking, Dashboard).
- [ ] Implementar `ITenantContext` (fail-closed), `IPasswordHasherService` (PBKDF2), `Usuarios_RefreshTokens` y corregir `AuthController` / `Program.cs` (JWT + CORS).
- [ ] Implementar/actualizar Repositories (`shema: "GCIA"`), Entities (`sp*` + `DT_ModuloAsignacion`), Domains y Controllers (`Post...`) cerrando `OperadoresController`, `AzureBlobController`, `UsuariosController`, `BitacoraController`, `TrackingController`, `TenantsController` y `DashboardController`.
- [ ] Verificar `dotnet build` con `0 errores` en `GeoConecta.Share` y `GeoConecta.API`.

### Fase 3 — Hardening de `GeoConecta.Worker` (GPS + SignalR Aislado)
- [ ] Configurar autenticación JWT en `GeoConecta.Worker/Program.cs` y `[Authorize]` + grupos `tenant_{id}` en `TrackingHub.cs`.
- [ ] Blindar `GpsIngestionController` con `X-Webhook-Secret`, enviar solo a `Groups($"tenant_{id}", "superadmin_global")` y adaptar al nuevo `spSaveTrackingData` con cuarentena.
- [ ] Verificar `dotnet build` con `0 errores` en `GeoConecta.Worker`.

### Fase 4 — Rediseño UX/UI en `GeoConecta.PWA`
- [ ] Externalizar URLs (`ApiBaseUrl`, `WorkerSignalRUrl`) en `wwwroot/appsettings.json`.
- [ ] Reestructurar `MainLayout.razor` por rol (`SuperAdmin`, `AdminCliente`, `Operativo`, `SoloLectura`), corregir codificación UTF-8 y cerrar SignalR al hacer logout.
- [ ] Construir/actualizar pantallas: **Dashboard Ejecutivo**, **Wizard Alta de Cliente (`SuperAdmin`)**, **Cuarentena IMEI (`SuperAdmin`)**, **Mi Flotilla (Unidades + Choferes)**, **Bitácora Operativa (Incidencias + Combustible + Mantenimiento + Preventivos)**, **Mi Equipo (Contactos Operativos)** y **Torre de Control GPS con Historial por Fechas**.
- [ ] Actualizar `docs/agentes/handoff-ui.md` y verificar `dotnet build` con `0 errores` en toda la solución.

### Fase 5 — Verificación E2E de Aislamiento y Salida Comercial (2 Clientes)
- [ ] Ejecutar suite Playwright multi-tenant en `Test Proyecto` (`agente-qa-e2e`) validando 0 fugas entre Cliente A y Cliente B (API, UI y SignalR en vivo).
- [ ] Alta de los 2 primeros clientes reales desde la Consola `SuperAdmin`, vinculación de sus dispositivos GPS SinoTrack/Traccar y entrega de credenciales.

---

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a un plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo.
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-geoconecta` y `agente-qa-e2e` trabajen coordinados simultáneamente).

---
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


Script SQL pendiente (no ejecutado, solo para revisión humana): `D:\Proyectos\agentes\scripts-sql-pendientes\GeoConecta\20261201_0939_revisi-n-de-proyecto.sql`
