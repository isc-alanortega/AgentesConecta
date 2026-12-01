# PLAN MAESTRO — Refinamiento Iterativo y Versionado de Planes Maestros (`v1` -> `v2` -> `v3`)

- **Proyecto:** `Conecta Software Oficina` (`D:\Proyectos\OficinaIA`)
- **Esquema SQL:** `OFIA` (`EngramaCloudConnection`)
- **Modalidad:** `MODO_TURBO` (Plan + Script SQL pendiente + Programación Full-Stack C#/Blazor)
- **Compatibilidad Dual-IDE:** Oficina 1 (Alan — `D:\Proyectos` + Antigravity `agy.exe`) y Oficina 2 (Magdaleno — `C:\AgenteConecta` / `C:\ReposGithub` + Cursor `cursor-agent`)
- **Fecha:** 2026-12-01

---

## 1. Objetivo de Negocio y Mejoras Pro (`agente-estratega-ia`)

Permitir que Alan o Magdaleno soliciten modificaciones arquitectónicas o funcionales sobre un Plan Maestro ya generado, produciendo **versiones numeradas inmutables (`v1`, `v2`, `v3`, ...)** donde:
1. **Deshabilitación automática de versiones previas:** Al publicarse `v(N+1)`, todas las versiones previas pasan automáticamente a `bActivo = 0` (históricas / deshabilitadas para ejecución) y únicamente `v(N+1)` queda con `bActivo = 1`.
2. **Separación cognitiva clara en UI (Apple iOS 18 Glassmorphism, CERO emojis):**
   - **Panel de Ejecución (`Aprobar v{Activa} y Ejecutar`):** Nota operativa breve que viaja al Worktree sin regenerar el plan; se bloquea automáticamente si el usuario está inspeccionando una versión histórica (`bActivo = 0`).
   - **Panel de Refinamiento (`Iterar / Ajustar Plan a v{Max+1}`):** Compositor dedicado donde el Patrón describe los cambios deseados al plan, elige la versión base (por defecto la activa) y dispara una nueva iteración asistida por IA (`agy.exe` o `cursor-agent`).
3. **Trazabilidad y Restauración No Destructiva:**
   - Barra de píldoras de versión (`v3 · Activa`, `v2 · Histórica`, `v1 · Inicial`) con tarjeta de linaje (*Instrucción aplicada* + *Resumen de cambios*), rutas independientes en disco (`PLAN-{Folio}-v{N}-{slug}.md` y `{Fecha}_{Folio}_v{N}_{slug}.sql`) y botón **`Restaurar v{X} como Activa`** sin borrar iteraciones posteriores.
4. **Resiliencia Dual-Storage + Sincronización Multi-Oficina:**
   - Opera desde el minuto cero mediante Sidecar JSON atómico (`_versiones/{Folio}.versions.json`) + manifiesto comprimido invisible en `OFIA.Propuesta` para sincronía entre PCs antes de correr DDL, y conmuta/auto-hidrata automáticamente hacia `OFIA.PropuestaPlanVersion` en cuanto se ejecute el script SQL pendiente.
   - Si falla el CLI durante la generación de `v(N+1)`, se preserva intacta la versión `vN` activa (`bActivo = 1`) sin pisarla jamás.

---

## 2. Diseño de Base de Datos (`OFIA.PropuestaPlanVersion` + SPs)

Script idempotente depositado en:
- `D:\Proyectos\agentes\scripts-sql-pendientes\OficinaIA\20261201_1050_ofia_propuesta_plan_version.sql`
- `D:\Proyectos\OficinaIA\cursor\sql\002-ofia-propuesta-plan-version.sql`

Objetos incluidos:
- Tabla `OFIA.PropuestaPlanVersion` con `UQ_OFIA_PropuestaPlanVersion_Numero (iIdPropuesta, iNumeroVersion)` e índice único filtrado `UX_OFIA_PropuestaPlanVersion_UnicaActiva (iIdPropuesta) WHERE bActivo = 1`.
- Backfill automático `v1` para todas las propuestas existentes en `OFIA.Propuesta`.
- Stored Procedures estándar Engrama (`bResult` + `vchMessage`):
  - `OFIA.spGetPropuestaPlanVersiones`
  - `OFIA.spSaveSolicitarIteracionPlan`
  - `OFIA.spSaveActivarVersionPlan`

---

## 3. Contratos en `OficinaIA.Share`

- **`OfiaModels.cs`**:
  - `OfiaPropuestaPlanVersion` (`iIdVersion`, `iIdPropuesta`, `iNumeroVersion`, `iVersionBase`, `bActivo`, `vchEstatusVersion`, `vchOrigen`, `iIdOficinaSolicitante`, `nvchAutorSolicitud`, `nvchInstruccionCambio`, `nvchResumenCambios`, `nvchResumenEjecutivo`, `nvchPlanMaestroMarkdown`, `nvchRutaArchivoPlan`, `nvchRutaScriptSql`, `vchMotorIa`, `dtCreacion`, `dtActivacion`).
  - Propiedades enriquecidas en `OfiaPropuesta`: `iVersionActiva`, `iTotalVersiones`, `bIterandoNuevaVersion`, `nvchInstruccionIteracionPendiente`, `VersionesPlan`.
- **`OfiaDtos.cs`**:
  - `DtoGetVersionesPlan`
  - `DtoSolicitarIteracionPlan`
  - `DtoActivarVersionPlan`

---

## 4. Capas en `OficinaIA.API` (`cursor/api` + Controllers + Domain)

- **`OfiaPlanVersionStore.cs` (Nuevo servicio Dual-Storage)**:
  - Síntesis automática de `v1` para folios previos (`OFIA-20261201-0020`).
  - Detección dinámica `OBJECT_ID('OFIA.PropuestaPlanVersion')` con auto-hidratación SQL + respaldo JSON + manifiesto multi-oficina y limpieza transparente `LimpiarManifest()`.
  - Sobre estructurado de iteración pendiente `[OFIA_ITERACION vBase=X target=Y ofi=Z]: ...` para coordinar `OfiaOrdenPlanHostedService`.
- **`OfiaPlanMaestro.cs` y `OfiaOrdenPlanHostedService.cs`**:
  - Modo Refinamiento Quirúrgico (`v{Base}` -> `v{Target}`): inyecta mandato prioritario del Patrón, resumen de versiones previas, idea raíz, plan base y auditoría Read-Only SQL enfocada; genera `## 0. Resumen de Cambios en Versión v{Target}` y archivos `-v{Target}-` separados.
  - Protección ante fallos: si una iteración `v2+` no obtiene salida válida del CLI, revierte el estatus a `PENDIENTE_FIRMA_PATRON` manteniendo `v{Base}` activa sin sobrescribirla.
- **`OfiaCampusSql.cs` / `OfiaCampusStore.cs` / `CursorOficinaDomain.cs` / `OficinaDomain.cs` / `PropuestaController.cs`**:
  - Nuevos endpoints `[HttpPost("PostGetVersionesPlan")]`, `[HttpPost("PostSolicitarIteracionPlan")]` y `[HttpPost("PostActivarVersionPlan")]`.
  - Actualización de `HuellaAsync` y `ReclamarAsync` para respetar siempre la versión `bActivo = 1`.

---

## 5. Pantallas Blazor PWA (`OficinaIA.PWA`)

- **`MainOficina.cs`**: Métodos cliente `PostGetVersionesPlanAsync`, `PostSolicitarIteracionPlanAsync` y `PostActivarVersionPlanAsync`.
- **`Index.razor` y `AprobacionPatron.razor` + `app.css`**:
  - Compositor desplegable iOS Glass **`Iterar / Ajustar Plan (v{Max+1})`** separado de la nota corta de ejecución.
  - Barra de versiones **`vN · Activa`** / **`vK · Histórica`** con tarjeta de linaje (*Instrucción de cambio* + *Resumen de cambios*), aviso ámbar en versiones inactivas, botón **`Restaurar vK como Activa`** y bloqueo preventivo de **`Aprobar v{Activa} y Ejecutar`** cuando se visualiza una versión inactiva.

---

## 6. Escenarios de Validación

1. Compilación limpia (`0 Errores`) en `OficinaIA.Share`, `OficinaIA.PWA` y `OficinaIA.API` con sincronía verificada de hashes `.wasm`/`.pdb`.
2. Síntesis automática de `v1` en folios previos (`OFIA-20261201-0020`) e iteración `v1` -> `v2` deshabilitando `v1` (`bActivo = 0`).
3. Visualización de versiones históricas con bloqueo de aprobación accidental y restauración de versión previa (`bActivo = 1`).
