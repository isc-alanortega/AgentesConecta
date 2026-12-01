# PLAN MAESTRO — Ciclo de Validación y Pruebas de Dirección (`EN_REVISION_PATRON`), Blindaje SQL y Reapertura Post-Entrega

- **Proyecto:** `Conecta Software Oficina` (`D:\Proyectos\OficinaIA`)
- **Esquema SQL:** `OFIA` (`EngramaCloudConnection`)
- **Modalidad:** `MODO_TURBO`
- **Compatibilidad Dual-Office:** Oficina 1 (Alan — `D:\Proyectos` + Antigravity `agy.exe`) y Oficina 2 (Magdaleno — `C:\AgenteConecta` / `C:\ReposGithub` + Cursor `cursor-agent`)
- **Fecha:** 2026-12-01

---

## 1. Objetivo de Negocio y Hallazgos Raíz

1. **Los agentes NO deben cerrar su caso ni irse a las maquinitas (`SALA_VIDEOJUEGOS`) antes de que Dirección pruebe todo:**
   - Al concluir compilación y validación QA en el worktree permanente, la solicitud pasa a **`EN_REVISION_PATRON` ("En Pruebas de Dirección")** con `dtFinEjecucion = NULL` y el agente permanece **en guardia dentro de `OFICINA_PATRON` (`WAITING_APPROVAL`)** custodiando su entrega.
   - Si al ejecutar el script `.sql` o probar las pantallas surge cualquier error o detalle, Alan o Magdaleno lo reporta directamente en la **Mesa de Pruebas de Dirección**, devolviendo al agente a **`CORRIGIENDO_ERRORES`** (`CUBICULO` / `FIXING`) con el diagnóstico exacto y la ruta del `.sql` a reparar.
   - **Únicamente** cuando Dirección pulsa **`Confirmar 100% Probado y Cerrar Caso`** se sella `vchEstatus = 'COMPLETADO'` (`dtFinEjecucion = SYSUTCDATETIME()`) y el agente queda libre para descansar en `SALA_VIDEOJUEGOS`.
   - También se habilita **`Reabrir para Corrección`** en folios previamente marcados como `COMPLETADO` o `ERROR_COMPILACION` (como `OFIA-20261201-0020`).

2. **Blindaje Léxico de Scripts `.sql` (`OfiaPlanMaestro.ExtraerSqlPropuesto`):**
   - Se descartan automáticamente bloques ilustrativos de secciones diagnósticas y cualquier lote `GO` fuera de `CREATE/ALTER PROCEDURE|FUNCTION|TRIGGER` que use variables escalares `@var` sin su `DECLARE` correspondiente en el mismo lote, erradicando errores `Msg 137: Must declare the scalar variable` al correr en SSMS/ODBC.

3. **Ejecución Real sin Timeouts Prematuros ni Placeholders Falsos:**
   - Se amplía el timeout de ejecución en Worktree (`OfiaEjecucionQaHostedService`, `ejecutar_orden_agy.py` y `ejecutar_orden_cursor.py`) a `1800s` (30 min), se corrige `capture_local_uncommitted_context` para no dispararse por la palabra genérica `"cambios"`, se amplía el contexto del Plan Maestro entregado al runner y se elimina el fallback artificial `entrega-<folio>.md` para que nunca marque como terminado un trabajo interrumpido.

---

## 2. Máquina de Estados y Reglas en `OFIA` (Cero DDL Destructivo)

- **`EN_REVISION_PATRON`**:
  - `dtFinEjecucion = NULL`
  - Excluido de `ReclamarSiguienteTrabajoLocalAsync` (evita reclamo infinito) e incluido en `HuellaOcupadaAsync` (impide que la patrulla ensucie el worktree bajo prueba).
  - En `SincronizarZonasAgentesAsync`: mantiene al agente en `OFICINA_PATRON` (`WAITING_APPROVAL`).
- **Devolución / Reapertura (`PostResolverPruebasPatron` / `CORRIGIENDO_ERRORES`)**:
  - Registra la incidencia categorizada (`SQL | COMPILACION | UI_UX | LOGICA`) al tope de `nvchNotaPatron` respetando el límite físico `NVARCHAR(1000)` (`<= 980` caracteres), limpia `dtFinEjecucion = NULL` y `bCompilacionExitosa = 0`, y mueve al agente a `CUBICULO` (`FIXING`).
- **Cierre Definitivo (`COMPLETADO`)**:
  - Sella `vchEstatus = 'COMPLETADO'`, `dtFinEjecucion = SYSUTCDATETIME()` y libera al agente a `SALA_VIDEOJUEGOS` (`PLAYING_GAMES`).

---

## 3. Cambios por Capa

1. **`.Share` (`OfiaDtos.cs`)**:
   - `DtoResolverPruebasPatron` (`iIdPropuesta`, `bAprobarCierre`, `vchTipoIncidencia`, `nvchDetalleIncidencia`, `vchTokenPlano`).
2. **`.API` (`cursor/api/*` + `PropuestaController.cs` + `IOficinaDomain.cs` + `CursorOficinaDomain.cs` + `OficinaDomain.cs`)**:
   - `OfiaPlanMaestro.ExtraerSqlPropuesto`: validador por lotes `GO` contra `@variables` huérfanas y recorte de secciones diagnósticas.
   - `OfiaCampusSql.cs` y `OfiaCampusStore.cs`: soporte completo de `EN_REVISION_PATRON`, `ResolverPruebasPatronAsync`, `nvchRutaScriptSqlPendiente` en `OfiaTrabajoLocal`, protección en `ReportarAsync` y `SincronizarZonasAgentesAsync`.
   - `OfiaEjecucionQaHostedService.cs`: transición final a `EN_REVISION_PATRON`, inyección prioritaria de errores reportados por Dirección + ruta `.sql` a reparar, timeout `1800s` y retiro de fallback artificial.
   - `PropuestaController.cs`: nuevo endpoint `[HttpPost("PostResolverPruebasPatron")]`.
3. **Runners Dual-Office (`ejecutar_orden_agy.py`, `ejecutar_orden_cursor.py`, `iniciar_puente_magdaleno.ps1`)**:
   - `iniciar_puente_magdaleno.ps1`: reporta `EN_REVISION_PATRON` en `OFICINA_PATRON` (`WAITING_APPROVAL`) al compilar limpio.
   - `ejecutar_orden_agy.py` y `ejecutar_orden_cursor.py`: reciben `--sql-file` existente para corregirlo directamente cuando el Patrón reporta un fallo SQL, aumentan timeout y amplían ventana del Plan Maestro.
4. **`.PWA` (`MainOficina.cs`, `Index.razor`, `AprobacionPatron.razor`, `app.css`)**:
   - Nuevo buzón inteligente **`En Pruebas`** en la columna lateral estilo Apple Mail + actualización de tarjetas de agentes, escritorios 3D/2D y barra de 5 etapas (`5. Pruebas y Cierre`).
   - **Mesa de Pruebas de Dirección** con selector de tipo de incidencia (`Error SQL`, `Compilación / API`, `Detalle Visual / UX`, `Lógica de Negocio`), consola de diagnóstico, botón ámbar **`Devolver al Agente para Corregir`**, botón esmeralda **`Confirmar 100% Probado y Cerrar Caso`** y botón **`Reabrir por Incidencia`** en tareas cerradas.
