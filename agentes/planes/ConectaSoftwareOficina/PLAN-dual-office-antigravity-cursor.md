# PLAN MAESTRO — Arquitectura Dual-Office y Dual-IDE (`Oficina 1 Alan / Antigravity` + `Oficina 2 Magdaleno / Cursor`)

- **Proyecto:** `Conecta Software Oficina` (`D:\Proyectos\OficinaIA`)
- **Solicitante:** Alan (El Patrón)
- **Arquitectura:** Cerebro Orquestador + `agente-estratega-ia`
- **Fecha:** 2026-11-30

---

## 1. Diagnóstico de Huecos Detectados

1. **Planeación ciega en `OfiaPlanMaestro.cs`**:
   - `ResolverCli()` solo buscaba `cursor-agent.exe` / `agent.exe`, ignorando `agy.exe` en la Oficina 1 (Alan), provocando que cayera siempre en la plantilla fija `Redactar()` (con texto residual de `app.version` / `"Correr el E2E del chip"`).
   - `RutaLocal()` bloqueaba `GeoConecta` incluso para Oficina 1 (cuando Alan es dueño de `D:\Proyectos\GeoConecta`) y rechazaba `C:\ReposGithub\*` para Oficina 2 (cuando ahí viven los repos de Magdaleno).
   - `LeerEsquemaAsync()` truncaba a `TOP 14` tablas y `TOP 10` SPs sin columnas ni parámetros.
   - `PedirIaAsync()` ejecutaba en un directorio temporal vacío con 75s de timeout, sin dar acceso en solo lectura al repositorio real ni a las reglas Engrama.

2. **Detección ambigua de PC local (`OfiaPcLocal.Id`)**:
   - Solo verificaba existencia de `C:\AgenteConecta` vs `D:\Proyectos` (eligiendo `2` si coexistían ambas carpetas) y mantenía rutas duplicadas en múltiples servicios.

3. **Ejecución y Puente en Oficina 2 (`Magdaleno / Cursor`)**:
   - `OfiaEjecucionQaHostedService.EsRutaBloqueada` bloqueaba `C:\ReposGithub\*` para `oficina == 2`, contradiciendo `OFIA.AgenteEstado` y `ejecutar_orden_cursor.py`.
   - `OfiaCampusSql.ReclamarAsync` asignaba worktree por folio (`...\OFIA-*`) en lugar del worktree fijo por agente (`...\agente-*`).
   - `iniciar_puente_magdaleno.ps1` invocaba `ejecutar_orden_cursor.py` sin leer el JSON de resultado ni reportar a `PostReportarResultadoBridge`.
   - `ejecutar_qa_playwright.py` no contemplaba `C:\ReposGithub\ConectaSoftware\e2e` como suite base de Magdaleno.

---

## 2. Solución Integral por Capas

1. **Identidad y Topología Unificada (`OfiaPcLocal` en `OfiaCampusPatrolHostedService.cs` + `OfiaCampusStore.cs`)**:
   - Cascada determinística en `OfiaPcLocal.Id(config)`: `OficinaIA:IdOficinaLocal` / `OFIA_ID_OFICINA` → `OficinaIA:RuntimeLocal` / `OFIA_RUNTIME` (`agy`/`antigravity` → `1`, `cursor` → `2`) → `OficinaIA:HostOficina1`/`HostOficina2` → exclusividad de raíz (`D:\Proyectos` vs `C:\AgenteConecta`) → presencia real de `agy.exe` vs `cursor-agent`.
   - Métodos centralizados: `BuscarAgyCli()`, `BuscarCursorCli()`, `Plugin(oficina)`, `Herramienta(oficina, script)`, `Planes(oficina)`, `ScriptsSql(oficina)`, `EsRutaBloqueada(ruta, oficina)`, `DirectoriosBusquedaRepo(oficina)`.

2. **Planeador Real Dual-IDE (`OfiaPlanMaestro.cs` + `OfiaOrdenPlanHostedService.cs`)**:
   - Selección automática por oficina: Oficina 1 usa `agy.exe --mode plan --output-format text --add-dir ... --print`; Oficina 2 usa `cursor-agent -p --mode plan --trust --sandbox enabled --output-format text --workspace ...` (con fallback cruzado si uno falta y timeout de 180s).
   - Contexto completo en solo lectura: catálogo completo de tablas/SPs del esquema (`TOP 150`), columnas y parámetros reales de tablas/SPs coincidentes con la solicitud (`READ UNCOMMITTED`), e inspección por capas reales (`Share`, `Infrastructure`, `Domain`, `Controllers`, `PWA`, `Worker`, `BaseDatos`, `PruebasE2E`).
   - Extracción limpia de SQL propuesto (si la IA incluye bloque ` ```sql ``` `) hacia `scripts-sql-pendientes\<Proyecto>\`, eliminando el hardcode de `CCIA.ConfiguracionSistema`.
   - Reintentos acotados (máx. 3 intentos por folio en `PLANEANDO`) y uso de `OFIA.Oficina.nvchUrlPublica` para enlaces en correos Brevo.

3. **Homologación de Ejecución, QA E2E y Puente Magdaleno**:
   - `OfiaEjecucionQaHostedService.cs`: desbloqueo de `C:\ReposGithub\*` en `oficina == 2`, resolución de repos de Magdaleno en `C:\ReposGithub\*` y `C:\AgenteConecta\*`, timeout de 420s y búsqueda unificada de herramientas vía `OfiaPcLocal`.
   - `OfiaCampusSql.ReclamarAsync`: usar siempre `nvchRutaWorktree = CONCAT(@wtBase, a.vchCodigoAgente)`.
   - `ejecutar_orden_cursor.py` e `iniciar_puente_magdaleno.ps1`: soporte de `--nota-patron`, compilación incremental `dotnet build` si tocó código .NET, lectura del bloque `===RESULT_JSON_START===` y reporte automático a `PostReportarResultadoBridge`.
   - `ejecutar_qa_playwright.py`: soporte de rutas `C:\ReposGithub\ConectaSoftware\e2e` para Magdaleno.

4. **Visibilidad Cross-Office en UI (`Index.razor`)**:
   - Mostrar claramente cuando una solicitud en `PLANEANDO` está esperando conexión de la otra oficina (`bEnPausa`) o ejecutándose en la PC local.


## 5. Ajuste Crítico de Planeación Headless (`agy.exe` y `cursor-agent`)

- **Causa detectada en `agy.exe --print` (Oficina 1)**:
  1. Pasar `--mode plan` en modo no interactivo (`--print`) expande el comando interno `/plan` (orientado a guardar un artifact en lugar de imprimir en `stdout`) y activa `toolPermission=request-review` estricto.
  2. Cuando el agente intentaba ejecutar `run_command` (`python db_readonly_query.py`) dentro del sandbox AppContainer de Windows, el comando fallaba con `-1073741502` o requería confirmación fuera del sandbox, provocando `soft-denying tool confirmation "Bash"` y `CancelCascadeInvocation` con salida vacía (`0` bytes).
- **Solución implementada en `OfiaPlanMaestro.cs`**:
  1. `LeerEsquemaAsync` ahora extrae directamente en C# (`ApplicationIntent.ReadOnly` + `READ UNCOMMITTED`) **todas** las tablas, columnas, tipos, PKs, Foreign Keys, UDTTs (`DT*`) y las definiciones reales (`OBJECT_DEFINITION`) de los Stored Procedures clave, inyectándolos completos en `contexto-investigacion.md`.
  2. `agy.exe` se invoca con `--disable-slash-commands --output-format text` (sin `--mode plan`), `StandardInput` cerrado inmediatamente, codificación UTF-8 y acceso de lectura a `Regla-MetodologiaEngrama`, `PlantillaPWA` y `ecosistema-engrama`, instruyendo usar exclusivamente herramientas nativas de lectura (`read_file`, `grep_search`, `find_by_name`, `list_dir`) y devolver el `# PLAN MAESTRO` completo en `stdout`.
  3. `cursor-agent` (Oficina 2 — Magdaleno) elimina `--sandbox enabled` (incompatible en Windows) y recibe hasta `28,000` caracteres de auditoría real de BD + repositorio.
  4. Corrección de `Modalidad()` e `Idea()` al re-planear folios existentes para no capturar `**` como modalidad.
