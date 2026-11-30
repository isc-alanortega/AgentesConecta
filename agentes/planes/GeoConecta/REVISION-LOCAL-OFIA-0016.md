# Dictamen Técnico — Revisión de Cambios Locales sin Commit (`GeoConecta`)

- **Folio:** `OFIA-20261127-0016`
- **Fecha de revisión:** 2026-11-26
- **Rama inspeccionada (solo lectura):** `Alan...origin/Alan` en `D:\Proyectos\GeoConecta`
- **Esquema SQL:** `GCIA`
- **Agente:** `agente-geoconecta`

---

## 1. Resumen Ejecutivo: ¿Qué estabas desarrollando?

Los cambios sin commit en tu copia local agrupan **4 iniciativas funcionales** que evolucionan GeoConecta de un módulo básico de bitácoras a una plataforma con **mantenimiento preventivo automatizado, notificaciones SMTP, Copiloto IA con FinOps y gobernanza de módulos por empresa**:

1. **Copiloto IA de Flotillas + Auditoría Ejecutiva + Control FinOps (Google Gemini)**
   - **Backend:** Nuevo servicio `IFlotillaIaService` / `GeminiFlotillaService` (registrado en `Program.cs` con `AddHttpClient`), nuevos métodos en `BitacoraDomain` / `IBitacoraDomain` y 3 endpoints en `BitacoraController` (`PostAnalizarFlotillaIA`, `PostChatFlotillaIA`, `PostGetResumenConsumoIA`). Incluye caché SHA-256 por contexto (`spGetIaCachePorHash`), registro de consumo/tokens/costos MXN (`spSaveIaConsumo`), consulta de resumen mensual (`spGetResumenConsumoIA`) y lectura de API Key/modelo desde BD (`spGetParametroGemini`).
   - **Frontend PWA:** Nuevo diálogo `AnalisisIaDialog.razor` con 3 pestañas (*Chat*, *Diagnóstico* con envío por correo, *Uso y Tokens* FinOps), accesos globales desde `MainLayout.razor` (botón **Asistente IA** en AppBar + botón flotante **IA**) y desde `Pages/Index.razor` (botón y tarjeta de **Diagnóstico IA**).

2. **Odómetro GPS (SinoTrack), Mantenimiento Preventivo con Semáforo y Correo SMTP (Brevo)**
   - **Backend:** Nuevo servicio `IEmailService` / `SmtpEmailService` que lee credenciales SMTP dinámicamente desde `[GCIA].[Parametros]` (`spGetParametrosSmtp`) y descarga adjuntos desde Azure Blob Storage. Se ampliaron `BitacoraController`, `BitacoraDomain` y `BitacoraRepository` con `BitacoraCombustible`, `ContadorKilometraje`, `PlanesMantenimiento`, `EvaluarAlertasMantenimientoUnidad` y `EnviarCorreoPrueba`. Al guardar una carga de combustible o calibrar un odómetro, se evalúan automáticamente los planes preventivos y se disparan alertas `PRÓXIMO` / `VENCIDO` al correo del proveedor.
   - **Frontend PWA:** Nueva 3.ª pestaña **"Odómetro GPS & Alertas"** en `PageBitacora.razor` (`PanelMantenimientoPreventivo.razor/.cs`) con semáforo de servicios, alta rápida de reglas por kilometraje, calibración de odómetro y prueba SMTP. En `FormBitacoraCombustible.razor.cs` se reordenó el flujo para subir primero el ticket a Azure Blob (y así adjuntarlo al correo), precargar odómetros GPS y mostrar el rendimiento calculado. En `Pages/Index.razor` se agregaron 4 KPIs de flotilla (vencidos, próximos, rendimiento km/L y diagnóstico IA).
   - **Fix en Mantenimiento:** Se removió `dtFechaAlta` de `spSaveBitacoraMantenimiento.Request` y en `BitacoraDomain.SaveBitacoraMantenimiento` se agregó resguardo para fechas menores a `1753` (evita `SqlDateTime overflow`).

3. **Aislamiento Multi-Tenant en Bitácora**
   - Se incorporó `GeoConecta.API.Helpers` en `BitacoraController.cs` para imponer `postModel.iIdTenant = User.GetTenantId()` cuando `!User.IsSuperAdmin()`, añadiendo `iIdTenant` a `DtoGetBitacoraCombustible`, `DtoGetContadorKilometraje` y `DtoSaveBitacoraCombustible`.

4. **Gobernanza de Módulos Contratados por Empresa y Restricción en Usuarios**
   - **Empresas (`TenantsModulo`):** Nueva pestaña **"Módulos Contratados"** en `FormTenant.razor/.cs` (tanto en Alta como en Edición), cálculo automático de cuota mensual en Alta, botón independiente para guardar módulos (`PostSaveTenantModulosUpdate`) y nuevo campo `vchModulosContratados` en `DtoSaveTenant.cs` y `spSaveTenant.cs`.
   - **Usuarios (`UsuariosModulo`):** `FormUsuario.razor` y `UsuarioModuloItem.cs` incorporan `bContratadoEmpresa` para etiquetar como **"No Contratado"** y deshabilitar switches de módulos/permisos fuera de la suscripción de la empresa (excepto para `SuperAdmin`).
   - **Seguridad PWA:** `CustomAuthenticationStateProvider.cs` expone la propiedad `UserId` para auditoría (`iIdUsuarioModifica`).

---

## 2. Hallazgos Críticos y Riesgos (Ordenados por Severidad)

### A. Seguridad y Aislamiento Multi-Tenant

| Sev. | Archivo / Línea | Hallazgo | Recomendación concreta |
| :--- | :--- | :--- | :--- |
| **CRÍTICA** | `BitacoraController.cs:70-76` | **Bypass Multi-Tenant (IDOR) en `PostSaveContadorKilometraje`:** No valida `User.IsSuperAdmin()` ni `User.GetTenantId()`, ni pasa `iIdTenant` al dominio/SP. Cualquier usuario con `MOD_BITACORA` puede alterar el odómetro de una unidad de **otra empresa** y disparar correos falsos de alerta al proveedor ajeno. | Agregar `iIdTenant` en `DtoSaveContadorKilometraje` y `spSaveContadorKilometraje`, forzar `postModel.iIdTenant = User.GetTenantId()` para no-SuperAdmin y validar en SQL que la unidad pertenezca a ese tenant. |
| **CRÍTICA** | `BitacoraController.cs:96-102` y `BitacoraDomain.cs:332-345` | **Abuso de envío SMTP sin control de rol ni rate-limit:** Cualquier usuario con `MOD_BITACORA` (incluidos `Usuario` y `Proveedor_Contacto`) puede invocar `PostEnviarCorreoPrueba` o `PostAnalizarFlotillaIA` (`bEnviarPorCorreo = true`) hacia cualquier `vchEmailDestino` arbitrario. | Restringir `PostEnviarCorreoPrueba` a `[Authorize(Roles = "SuperAdmin,Admin")]`, validar formato de correo con `MailAddress.TryCreate` y limitar destinatarios o frecuencia (rate limiting). |
| **ALTA** | `SmtpEmailService.cs:127-131` | **SSRF potencial al descargar comprobante:** `vchUrlComprobante` proviene del DTO del cliente y se descarga con `_httpClient.GetAsync(urlComprobante)` sin validar esquema ni host; un atacante podría pasar una URL interna/cloud metadata y recibir la respuesta como adjunto de correo. | Validar estrictamente `Uri.TryCreate`, `Scheme == Uri.UriSchemeHttps` y que el host pertenezca al contenedor/cuenta configurada de Azure Blob Storage (`*.blob.core.windows.net`), además de imponer tamaño máximo de descarga. |
| **ALTA** | `SmtpEmailService.cs:167-241` | **Inyección HTML en correos transaccionales:** `nombreProveedor`, `placas`, `marcaModelo` y `nombreServicio` se interpolan sin sanitizar en el HTML de los correos (a diferencia de `BitacoraDomain.cs:341`, que sí aplica `WebUtility.HtmlEncode`). | Aplicar `WebUtility.HtmlEncode(...)` a todos los textos provenientes de BD/usuario antes de construir el cuerpo HTML. |
| **MEDIA** | `BitacoraController.cs:37,55,90` + `ClaimsPrincipalExtensions.cs:18-21` | **Bug con `SuperAdmin` al guardar con `iIdTenant <= 0`:** Para `SuperAdmin`, `User.GetTenantId()` retorna `-1`. Si llega `postModel.iIdTenant <= 0`, la condición `if (!User.IsSuperAdmin() \|\| postModel.iIdTenant <= 0)` asigna `-1` a un `spSave*`, arriesgando error de FK o registros huérfanos. | Si `User.IsSuperAdmin()` y `postModel.iIdTenant <= 0`, deducir el tenant desde la unidad seleccionada en SQL o devolver `BadResult` pidiendo un `iIdTenant > 0` válido. |
| **MEDIA** | `BitacoraDomain.cs:325,376` | **Pérdida de auditoría por usuario en FinOps IA:** `AnalizarFlotillaAsync` y `ResponderConsultaAsync` reciben `iIdUsuario: null` en lugar del usuario autenticado. | Extraer `UserId` del JWT en el controlador (o helper) y enviarlo a `BitacoraDomain` para registrar quién consume tokens en `IA_Consumo_Bitacora`. |
| **MEDIA** | `GeminiFlotillaService.cs:264` | **API Key de Gemini en QueryString:** Se envía en `?key=...`, lo que puede quedar expuesto en logs HTTP, proxies o diagnósticos de red. | Enviar la llave en el encabezado HTTP `x-goog-api-key` y configurar `Timeout` explícito en `AddHttpClient<IFlotillaIaService, GeminiFlotillaService>`. |
| **MEDIA** | `AnalisisIaDialog.razor:653` y `PanelMantenimientoPreventivo.razor.cs:27` | **Correo personal hardcodeado:** `"isc.alanortega@gmail.com"` está fijo en el código cliente como fallback/default. | Usar únicamente `AuthStateProvider.UserEmail` y dejar vacío (`string.Empty`) si no existe claim de correo. |

---

### B. Cumplimiento de Metodología Engrama y Arquitectura Limpia

1. **Violación de capas Engrama (`IDapperManagerHelper` fuera de `Infrastructure/Repository`):**
   - `SmtpEmailService.cs` (`Helpers/Email`, líneas 19 y 50) y `GeminiFlotillaService.cs` (`Helpers/AI`, líneas 31, 215, 244, 314 y 340) inyectan directamente `IDapperManagerHelper` y ejecutan Stored Procedures (`spGetParametrosSmtp`, `spGetParametroGemini`, `spGetIaCachePorHash`, `spSaveIaConsumo`, `spGetResumenConsumoIA`).
   - **Acción:** Mover esos accesos a repositorios en `EngramaLevels/Infrastructure/Repository` (por ejemplo `IParametrosRepository` e `IIaConsumoRepository`) respetando la dirección `Domain/Helpers -> Repository -> IDapperManagerHelper`.
2. **Omisión de `IValidaServicioService.ValidadionServicio` en `MainBitacora.cs:190-227`:**
   - `PostEnviarCorreoPrueba`, `PostAnalizarFlotillaIA`, `PostChatFlotillaIA` y `PostGetResumenConsumoIA` retornan `Response<T>` directo en lugar de pasar por `validaServicioService.ValidadionServicio(...)`, saltando la gestión uniforme de errores HTTP/401/403 de `PlantillaPWA`.
3. **Bloques `catch` vacíos (antipatrón "silent catch-and-ignore"):**
   - Presentes en `BitacoraDomain.cs:306-309`, `SmtpEmailService.cs:149-152` y `GeminiFlotillaService.cs:233,293,326,359`. Sin `ILogger<T>`, cualquier fallo de cuota 429 en Gemini, error de credenciales Brevo o caída de Azure Blob será invisible en producción.
4. **Uso de `System.Net.Mail.SmtpClient` (obsoleto en .NET 9) y consulta BD en cada envío:**
   - `SmtpClient` está marcado como obsoleto por Microsoft y en `SmtpEmailService` consulta `spGetParametrosSmtp` en cada correo. Ya que el servicio inyecta `HttpClient`, migrar al endpoint REST de Brevo (`POST https://api.brevo.com/v3/smtp/email`) o a MailKit, cacheando parámetros con TTL corto (ej. 5 min).
5. **Parsing frágil de respuesta JSON de Gemini (`GeminiFlotillaService.cs:273-278`):**
   - Usa `.GetProperty("candidates")[0].GetProperty("content").GetProperty("parts")[0]` sin validar longitud ni `TryGetProperty`. Si Gemini retorna un filtro de seguridad (`SAFETY`) o respuesta vacía, arroja excepción no controlada.
6. **Constantes FinOps hardcodeadas (`GeminiFlotillaService.cs:24-28`):**
   - Tarifas USD, tipo de cambio (`20.0m`) y multiplicador (`4.0m`) están fijos en C#. Conviene parametrizarlos en `[GCIA].[Parametros]` para ajustarlos sin recompilar.

---

### C. Hallazgos de Blazor PWA / UI / Codificación

1. **[CRÍTICO] Corrupción de codificación UTF-8 (Mojibake) en `MainLayout.razor`:**
   - El archivo local `GeoConecta.PWA/Shared/MainLayout.razor` tiene decenas de textos rotos (`MÃ³dulos`, `SesiÃ³n`, `BitÃ¡cora`, `CatÃ¡logos`, `GestiÃ³n`, `PadrÃ³n`, `pestaÃ±a`, `GuÃ­a`), mientras que en la rama base estaban en UTF-8 válido. **Debe guardarse nuevamente en UTF-8 limpio antes de hacer commit.**
2. **[ALTO] Botón "Asistente IA" expuesto sin validar `MOD_BITACORA` (`MainLayout.razor:59-67, 118-126`):**
   - Los botones de IA se muestran a cualquier usuario autenticado, pero los endpoints están protegidos con `[Authorize(Policy = "Modulo.MOD_BITACORA")]`. Usuarios sin ese módulo verán el botón y recibirán `403 Forbidden`. Envolver ambos botones con `@if (PuedeAccederModulo("MOD_BITACORA"))` (igual que en `Index.razor:120`).
3. **[ALTO] Reenvío accidental de correos y blobs huérfanos en `FormBitacoraCombustible.razor.cs`:**
   - En línea 183, `bNotificarProveedor = true` está fijo tanto en **Alta** como en **Edición** (cada corrección de un registro viejo reenvía correo al proveedor). Recomendar activar solo en `TipoEstadoControl.Alta` o agregar un switch explícito en el formulario.
   - Si `UploadDocumento` (línea 158) tiene éxito pero `PostSaveBitacoraCombustible` (línea 186) falla, el archivo queda huérfano en Azure Blob.
   - En línea 181 (y `PanelMantenimientoPreventivo.razor.cs:73`), para `SuperAdmin` se envía `iIdTenant = 1` por defecto en lugar del `iIdTenant` de la unidad seleccionada.
   - En `GridBitacoraCombustible.razor` y `FormBitacoraCombustible.razor` aún no se visualizan las nuevas columnas `flRendimientoKmPorLitro`, `flKmRecorridos` ni el enlace del comprobante ya devueltos por el backend.
4. **[MEDIO] Gobernanza en `FormTenant.razor/.cs` y `FormUsuario.razor`:**
   - En `FormTenant.razor.cs`, `RestaurarSnapshot()` no revierte cambios en `LstModulosCatalogo` si el usuario cancela edición. Además, en modo edición coexisten el botón **"Guardar Módulos"** y el **Guardar** principal de la barra, lo que puede confundir si no queda claro si ambos actualizan módulos.
   - En `FormUsuario.razor`, el bloqueo visual de `!mod.bContratadoEmpresa && !EsSuperAdmin` está muy bien planteado, pero debe reforzarse filtrando también en `GuardarPermisosAsync` (`FormUsuario.razor.cs:140-146`) y en SQL (`spSaveUsuarioPermisos`) para evitar manipulación por DevTools/API.
5. **[MEDIO] UX y Rendimiento en `Index.razor`, `PanelMantenimientoPreventivo.razor` y `AnalisisIaDialog.razor`:**
   - En `Index.razor:462-463`, ejecutar `PostGetPlanesMantenimiento` y `PostGetBitacoraCombustible` en paralelo con `Task.WhenAll`. Además, si no hay planes ni cargas (`_planesAlerta` y `_cargasRecientes` vacíos), mostrar un estado vacío guiado invitando a configurar el primer plan preventivo en lugar de ocultar todo el bloque KPI.
   - En `PanelMantenimientoPreventivo.razor`, el texto vacío dice *"Crea el primero a la derecha"*, pero el formulario de alta está **debajo** (línea 84) dentro de la misma tarjeta; y falta confirmación cuando un usuario reduce el kilometraje respecto al valor actual.
   - En `AnalisisIaDialog.razor:801-811`, **buena práctica** aplicar `WebUtility.HtmlEncode` antes de los regex Markdown para mitigar XSS en `MarkupString`. Como mejora, deshabilitar el botón de **Enviar** si falla la red con botón de reintento y mostrar aviso claro cuando se cae al modo fallback sin Gemini.

---

### D. Hallazgos SQL y Sincronización de Base de Datos (`GCIA`)

1. **[CRÍTICO] Desfase entre C# y los scripts versionados en `BaseDatos/` (último versionado: `24_Indices_FK_Bitacoras_GCIA.sql`):**
   - `spSaveTenant.Request` agregó `vchModulosContratados`, pero `BaseDatos/23_Empresas_CRUD_Y_Gestion.sql` **no declara `@vchModulosContratados`**. Ejecutar el API contra una BD que solo tenga hasta el script 23 provocará error SQL (`Procedure or function spSaveTenant has too many arguments specified`).
   - `spSaveBitacoraMantenimiento.Request` eliminó `dtFechaAlta`: confirmar que el SP `[GCIA].[spSaveBitacoraMantenimiento]` tiene `@dtFechaAlta DATETIME = NULL` o ya no lo requiere.
   - El código nuevo depende de objetos SQL aún no versionados en `BaseDatos/` (incluyendo el "script 27" mencionado en `GeminiFlotillaService.cs:361`):
     - Tablas/parámetros: planes preventivos, `IA_Consumo_Bitacora`, entradas en `[GCIA].[Parametros]` (`smtp.brevo.credenciales`, configuración Gemini).
     - SPs nuevos/actualizados: `spGetBitacoraCombustible`, `spSaveBitacoraCombustible`, `spGetContadorKilometraje`, `spSaveContadorKilometraje`, `spGetPlanesMantenimiento`, `spSavePlanMantenimiento`, `spEvaluarAlertasMantenimientoUnidad`, `spGetParametrosSmtp`, `spGetParametroGemini`, `spGetIaCachePorHash`, `spSaveIaConsumo`, `spGetResumenConsumoIA`, `spGetUsuarioModulos` (`bContratadoEmpresa`) y `spSaveTenant` (`@vchModulosContratados`).
   - **Acción:** Consolidar todos estos cambios en scripts idempotentes numerados (`25_*`, `26_*`, `27_*`) en `BaseDatos/` (sin credenciales reales de Brevo/Gemini; usar placeholders) antes de hacer push/merge.
2. **[BAJO] Mezcla de `DateTime.Now` y `DateTime.UtcNow`:**
   - `BitacoraDomain.cs:103` usa `DateTime.Now` y `BitacoraDomain.cs:123` usa `DateTime.UtcNow` dentro del mismo método; en Azure App Service `DateTime.Now` equivale a UTC. Estandarizar manejo de zona horaria (`America/Mexico_City` o UTC consistente).

---

## 3. Plan de Pruebas Sugerido Antes de Hacer Merge

| Tipo | Escenario | Resultado esperado |
| :--- | :--- | :--- |
| **Camino feliz** | Registrar carga de combustible con ticket en `FormBitacoraCombustible` | Sube a Blob, guarda carga, calcula `km/L`, vincula en `ImagenesRegistro`, envía correo con adjunto y evalúa alertas preventivas. |
| **Camino feliz** | Crear plan preventivo y calibrar odómetro hasta umbral `PROXIMO` / `VENCIDO` | Actualiza semáforo en `PanelMantenimientoPreventivo` y KPIs en `Index.razor`, disparando correo de alerta al proveedor. |
| **Camino feliz** | Consultar Copiloto IA dos veces seguidas con la misma pregunta sin cambios en BD | 1.ª consulta consume tokens y registra en `IA_Consumo_Bitacora`; 2.ª responde desde caché SHA-256 con `0 tokens`. |
| **Camino feliz** | Activar/desactivar módulo en `FormTenant` y abrir `FormUsuario` de esa empresa | Módulo desactivado aparece con chip **"No Contratado"** y switch deshabilitado para usuarios no-SuperAdmin. |
| **Caso borde (Seguridad)** | Usuario del Tenant A llama `PostSaveContadorKilometraje` con unidad del Tenant B | Rechazado (`400`/`403`) tras corregir validación de tenant en controlador y SP. |
| **Caso borde (Sin permiso)** | Usuario autenticado sin `MOD_BITACORA` navega a `/` | No ve botones de **Asistente IA** en `MainLayout` ni KPIs de Bitácora; llamadas directas al API devuelven `403`. |
| **Caso borde (Vacío / Fallback)** | Tenant nuevo sin planes ni cargas + API Key Gemini no configurada | `Index.razor` y `PanelMantenimientoPreventivo` muestran estado vacío sin errores; Diagnóstico IA entrega análisis fallback determinístico. |
| **Caso borde (Edición)** | Editar una carga de combustible existente sin marcar notificación | Actualiza registro sin reenviar correo duplicado al proveedor. |

---

## 4. Orden Recomendado para Limpiar y Commitear tu Local

1. **Correcciones bloqueantes antes de cualquier commit:**
   - Reparar la codificación UTF-8 de `GeoConecta.PWA/Shared/MainLayout.razor`.
   - Cerrar los 3 huecos de seguridad: `iIdTenant` en `PostSaveContadorKilometraje`, restricción de rol en `PostEnviarCorreoPrueba`, validación de dominio Blob en `SmtpEmailService` y `HtmlEncode` en plantillas SMTP.
   - Quitar `"isc.alanortega@gmail.com"` hardcodeado y condicionar el botón **Asistente IA** en `MainLayout.razor` a `PuedeAccederModulo("MOD_BITACORA")`.
   - Agregar los scripts SQL idempotentes (`25_*` a `27_*`) que respaldan `spSaveTenant`, combustible/odómetro/preventivos, SMTP y FinOps IA.
2. **Separar en 3 commits atómicos y limpios:**
   - **Commit 1:** Gobernanza de módulos contratados (`FormTenant`, `FormUsuario`, `DtoSaveTenant`, `spSaveTenant`, `CustomAuthenticationStateProvider` + SQL correspondiente).
   - **Commit 2:** Odómetro GPS, Combustible, Mantenimiento Preventivo y SMTP Brevo (`Bitacora*`, `SmtpEmailService`, `PanelMantenimientoPreventivo`, `FormBitacoraCombustible` + SQL correspondiente).
   - **Commit 3:** Copiloto IA + Diagnóstico + FinOps (`GeminiFlotillaService`, `AnalisisIaDialog`, cambios en `Index.razor` y `MainLayout.razor` + SQL `27`).
