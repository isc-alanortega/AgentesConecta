# PLAN MAESTRO — Departamento de Incubación Dual (`agente-incubadora` + `agente-frontend-maui`), Fábrica `PlantillaPWA + SharedUI/MAUI` y Cuartos 3D/2D Dinámicos (v2 Aprobado)

- **Proyecto:** `Conecta Software Oficina` (`D:\Proyectos\OficinaIA`) + `PlantillaPWA` + Ecosistema Transversal (`D:\Proyectos\agentes`)
- **Esquema SQL:** `OFIA` (Dual-Storage: `OFIA.DepartamentoProyecto` + `OFIA.SesionIncubacion` + Sidecar JSON local + `agentes/registro-proyectos.json`)
- **Dúo de Agentes Fundadores:** `agente-incubadora` (Backend SQL + API + Admin PWA) + `agente-frontend-maui` (Frontend `SharedUI` + Web `.Client` + App Móvil `.Mobile` MAUI)
- **Modalidad:** `MODO_TURBO` (Aprobado por Alan — Ejecución Full-Stack de corrido hasta `0 Errores`)
- **Fecha:** 2026-12-02

---

## 0. Resumen de Evolución en Versión v2 (Aprobación de Alan)

1. **Dúo de Agentes Especialistas en Incubación y en Nuevos Departamentos**:
   - **Agente 1 (`agente-incubadora` / `agente-<slug>`):** Encargado de SQL Server (`spGet*`/`spSave*`), `{Proyecto}.Share`, `{Proyecto}.API` y `{Proyecto}.PWA` (Backoffice Administrativo basado en `PlantillaPWA`).
   - **Agente 2 (`agente-frontend-maui` / `agente-<slug>-front`):** Encargado de crear y evolucionar proyectos Frontend Multiplataforma basados en el patrón **`SANTIAGOIA`** (`{Proyecto}.SharedUI` + `{Proyecto}.Client` Blazor WASM + `{Proyecto}.Mobile` `.NET MAUI Blazor Hybrid`), logrando que **con una sola modificación en `SharedUI` queden listas la Web y la App Móvil (Android/iOS/Windows)**.
2. **Estándar Oficial Documentado en `PlantillaPWA` y `Regla-MetodologiaEngrama`**:
   - Creado `D:\Proyectos\PlantillaPWA\FRONTEND_SHAREDUI_MAUI.md`, `.agent/rules/engrama-frontend-maui.md`, `.cursor/rules/engrama-frontend-maui.mdc`, `Regla-MetodologiaEngrama/9- Frontend Multiplataforma SharedUI y MAUI.md` y sincronizado vía `sync_cursor.py` para que **todos los agentes** acudan a `agente-frontend-maui` siempre que se requiera crear o modificar un Frontend.
3. **Salas 3D/2D Adaptativas (Estación Simple o Suite Doble Backend + Frontend/MAUI)**:
   - En `ZONA_INCUBADORA` (`x: 452, y: 12, w: 196, h: 130`) conviven las estaciones de `agente-incubadora` (`x: 498, y: 82`) y `agente-frontend-maui` (`x: 602, y: 82`) junto a la mesa holográfica central de planos.
   - En el **Bulevar Sur (`Y >= 644`)**, cuando un nuevo proyecto nace con **Ecosistema Completo (`Backend/Admin + Frontend SharedUI/MAUI`)**, su departamento recibe una **Suite Doble** con 2 escritorios aislados y 2 worktrees permanentes independientes (`agente-<slug>` y `agente-<slug>-front`).

---

## 1. Flujo Interactivo del Estudio de Incubación (Split-View + Acta en Vivo)

1. **Panel Izquierdo — Entrevista Paso a Paso (6 Etapas)**:
   - Conducida coordinadamente por `agente-incubadora` (Etapas 1–4: Dominio, Multi-Tenancy, Esquema SQL libre de 4 letras, Módulos/Tablas MVP) y `agente-frontend-maui` (Etapas 5–6: Modalidad de Arquitectura `Solo Backoffice PWA` vs `Full Ecosistema con SharedUI + Web Client + App Móvil MAUI`, Integraciones Nativas y Confirmación de Sede/Equipo).
   - Incluye **Chips de Respuesta Rápida**, caja libre y soporte multimodal **`Ctrl+V` / Drag & Drop** de bocetos o capturas.
2. **Panel Derecho — Acta Constitutiva Editable en Vivo**:
   - Muestra y permite editar en cualquier momento todas las decisiones acumuladas (`NombreProyecto`, `Slug`, `EsquemaSql`, `TipoTenancy`, `Roles`, `IncluirFrontendMaui`, `ModulosMvp`, `Integraciones`, `ColorHex`, `OficinaSede`) antes de pulsar **Aprobar Acta y Fundar Departamento**.

---

## 2. Motor Determinista de Scaffolding Dual (`OfiaProjectScaffolderService`)

1. **Bloque Backend + Admin PWA (`PlantillaPWA\TemplatePWA`)**:
   - Genera `{Proyecto}.Share`, `{Proyecto}.API` (con CORS listo para `.PWA`, `.Client` y MAUI WebView `https://0.0.0.0` / `app://0.0.0.0`) y `{Proyecto}.PWA` (Admin).
2. **Bloque Frontend Multiplataforma (`SharedUI + Client + Mobile`, espejo `SANTIAGOIA`)** *(cuando `bIncluirFrontendMaui = true`, activo por defecto)*:
   - `{Proyecto}.SharedUI` (`Microsoft.NET.Sdk.Razor`): `App.cs`, `DependencyInjection.cs` (`Add{Proyecto}SharedUI()`), `Abstractions/IPlatformHostService.cs`, `Layout/MainLayout.razor`, `Pages/Home.razor`, `Data/ApiClientService.cs`, `wwwroot/css/shared-ui.css`.
   - `{Proyecto}.Client` (`Microsoft.NET.Sdk.BlazorWebAssembly`): `Program.cs` + `App.razor` montando `typeof({Proyecto}.SharedUI.App).Assembly` + `wwwroot/appsettings.json`.
   - `{Proyecto}.Mobile` (`Microsoft.NET.Sdk.Razor` con `<UseMaui>true</UseMaui>`): `MauiProgram.cs` (`10.0.2.2` en Android Debug + `Add{Proyecto}SharedUI()`), `MainPage.xaml`, `Components/Routes.razor` montando el mismo `typeof({Proyecto}.SharedUI.App).Assembly` y `Platforms/` + `Resources/` listos.
3. **Git, Doble Worktree Permanente, Validación `dotnet build`, SQL Fundacional y Agentes**:
   - `git init -b main` + commit fundacional en `{Raiz}\{Proyecto}`.
   - Worktree Backend: `.worktrees\agente-{slug}` (`worktree/{slug}`).
   - Worktree Frontend (si incluye `SharedUI/MAUI`): `.worktrees\agente-{slug}-front` (`worktree/{slug}-front`).
   - Certifica `dotnet build` con `0 errores` sobre los proyectos base/web.
   - Escribe `001_fundacion_{ESQUEMA}.sql` en `scripts-sql-pendientes/{Proyecto}/`, `PLAN-001` en `planes/{Proyecto}/`, crea `agente-{slug}.md` (+ `agente-{slug}-front.md`), actualiza `agentes/registro-proyectos.json` y ejecuta `sync_cursor.py`.

---

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a un plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo.
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-conectanegocios`, `agente-conectalanding` y `agente-qa-e2e` trabajen coordinados simultáneamente).
