# Ecosistema Conecta & Engrama — Instrucciones Globales (Cursor & Antigravity)

> Archivo sincronizado automáticamente por `python ./agentes/herramientas/sync_cursor.py` (rutas portátiles relativas al workspace raíz).
> Compatible con **Cursor IDE** (`.cursor/rules`, `.cursor/agents`, `.cursor/skills`, `.cursor/hooks.json`) y **Google Antigravity** (`GEMINI.md`, `.agents/`).

# Reglas Globales del Ecosistema Engrama (`.`)

Este archivo rige a **todos los agentes** y conversaciones del ecosistema Conecta / Engrama en `.`.

## 1. Mapa Oficial de Proyectos y Esquemas SQL

| Proyecto / Departamento | Ruta en `./` | Esquema SQL (`Engrama`) | Agentes del Departamento (Back / Front / Landing) | Worktree Permanente Fijo |
| :--- | :--- | :--- | :--- | :--- |
| **Innovación y Mejora Pro** | Transversal a todos | Todos (vía lectura) | `agente-estratega-ia` | `./.worktrees\agente-estratega-ia` (`worktree/estratega-ia`) |
| **Depto. Aguas Mirador (Landing)** | `./landing-mirador-prod` | Lectura `AMIA` (futuro) | `agente-miradorlanding` | `./.worktrees\agente-miradorlanding` (`worktree/miradorlanding`) |
| **Depto. Aguas Mirador (Backend/Admin)** | `./AguasMirador` *(vía Incubadora)* | `AMIA` | `agente-aguasmirador` *(Back + Sync Handy + IA + Admin PWA)* | `./.worktrees\agente-aguasmirador` (`worktree/aguasmirador`) |
| **Depto. Santiago Conecta** | `./SANTIAGOIA` | `SCIA` | Back/Admin: `agente-santiagoia`<br>Front/MAUI: `agente-santiagoia-front` | `.worktrees\agente-santiagoia`<br>`.worktrees\agente-santiagoia-front` |
| **Depto. Conecta Negocios** | `./ConectaNegocios` | `CNIA` | Back/Admin: `agente-conectanegocios`<br>Front/MAUI: `agente-conectanegocios-front`<br>Landing: `agente-conectalanding` | `.worktrees\agente-conectanegocios`<br>`.worktrees\agente-conectanegocios-front`<br>`.worktrees\agente-conectalanding` |
| **Depto. GeoConecta** | `./GeoConecta` | `GCIA` | Back/Worker/Admin: `agente-geoconecta`<br>Visor/Front: `agente-geoconecta-front` | `.worktrees\agente-geoconecta`<br>`.worktrees\agente-geoconecta-front` |
| **Test Proyecto (E2E + Admin)** | `./Test Proyecto` | N/A (Playwright + Blazor Admin) | `agente-qa-e2e` | `./.worktrees\agente-qa-e2e` (`worktree/qa-e2e`) |
| **Conecta Software Oficina** | `./OficinaIA` | `OFIA` / `dbo` | `agente-oficinaia` | `./.worktrees\agente-oficinaia` (`worktree/oficinaia`) |
| **Incubadora Backend & Admin PWA** | `./PlantillaPWA` (+ Nuevos Proyectos) | Nuevo `<XX>IA` (Read-Only) | `agente-incubadora` | `./.worktrees\agente-incubadora` (`worktree/incubadora`) |
| **Fábrica Frontend (`SharedUI + MAUI`)** | Transversal (`SANTIAGOIA` / Nuevos Fronts) | Vía `.Share` + API | `agente-frontend-maui` | `./.worktrees\agente-frontend-maui` (`worktree/frontend-maui`) |

> **Protocolo Departamental Backend ↔ Frontend (`./agentes\core\protocolo-departamentos-back-front.md`):** Cada departamento divide sus responsabilidades en un **Agente Backend/Admin** (`SQL` + `.Share` + `.API` + `.PWA` Admin) y un **Agente Frontend** (`SharedUI` + `.Client`/`Front` + `.Mobile` MAUI) o **Landing**, trabajando cada uno en su propio worktree fijo y comunicándose necesidades de contratos en `.Share` mediante `send_message` (en vivo / `/teamwork`) o `docs/agentes/handoff-departamento.md` (en turnos autónomos).

> **Regla de Delegación Frontend Multiplataforma (`SharedUI + Web + MAUI`):** El estándar oficial vive en `./PlantillaPWA\FRONTEND_SHAREDUI_MAUI.md` y `./Regla-MetodologiaEngrama\9- Frontend Multiplataforma SharedUI y MAUI.md` (espejeado de `SANTIAGOIA`). Siempre que el usuario pida **crear un Frontend público/cliente + App Móvil desde cero** o **hacer modificaciones de Frontend (`SharedUI` / `.Client` / `.Mobile` MAUI)** en cualquier proyecto, los agentes deben apoyarse o delegar en **`agente-frontend-maui`** (o el agente `-front` del departamento), mientras el agente Backend atiende SQL, `.Share`, `.API` y la `.PWA` administrativa.

> **Regla de Worktree Único Permanente y Ahorro de Tokens:** Cada agente tiene **un único worktree fijo pre-creado** en `./.worktrees\<codigo-agente>`. En ejecución autónoma NUNCA se crean worktrees nuevos por cada folio: cada agente reutiliza siempre el suyo para mantener caliente su caché `bin/obj`, ahorrar tokens y poder trabajar **todos al mismo tiempo en paralelo** sin pisar el código de los demás.

## 2. Protocolo Obligatorio Antes de Modificar Cualquier Proyecto

Todo agente (principal o subagente) que vaya a planear o tocar código en un proyecto Engrama **DEBE** seguir este orden sin excepción y **sin detenerse a pedir permiso en cada paso**:

1. **Consultar Metodología Engrama**: Revisar los documentos aplicables en `./Regla-MetodologiaEngrama\` (`0- EngramaCoreStandar.md` al `8- Guia Consultas SP.md`).
2. **Espejear `PlantillaPWA`**: Revisar `./PlantillaPWA\AGENTS.md`, `./PlantillaPWA\GEMINI.md` y su `TestModule` como molde exacto de código (Clean Architecture: `SQL` → `Share (Objects + DtoModels)` → `Infrastructure (DT* + sp* + Repository con esquema)` → `Domain (MapperHelper + IResponseHelper)` → `Controller ([HttpPost("Post...")])` → `PWA (Main* + Grid/Form)`).
3. **Analizar el Proyecto Actual + Base de Datos en SOLO LECTURA**:
   - Inspeccionar los módulos existentes del proyecto destino.
   - Consultar la BD real usando **exclusivamente** la herramienta de solo lectura:
     `python "./agentes\herramientas\db_readonly_query.py" --project <geoconecta|conectanegocios|santiagoia> --mode <overview|table|udtt|sp|query>`
4. **Elevar el Nivel con `agente-estratega-ia` (Obligatorio en Nuevos Desarrollos y Planes)**:
   - Tanto en modalidad **Solo Plan Maestro** como en modalidad **Turbo (Plan + Programar Todo)**, se **DEBE** invocar primero a `agente-estratega-ia` (el subagente `@agente-estratega-ia` (definido en `.cursor/agents/agente-estratega-ia.md`)).
   - `agente-estratega-ia` investiga mejores prácticas de la industria, UX/UI moderna, casos borde, seguridad, rendimiento y arquitectura empresarial, devolviendo mejoras concretas que se fusionan con la idea original del usuario para lograr un resultado mucho más profesional.

## 3. Regla Estricta de Base de Datos (100% Read-Only para Agentes)

- **PROHIBIDO** ejecutar `INSERT`, `UPDATE`, `DELETE`, `MERGE`, `ALTER`, `CREATE`, `DROP`, `TRUNCATE` o `EXEC spSave*` contra la base de datos.
- Todo cambio de BD (tablas, tipos `DT*`, Stored Procedures `spGet*` / `spSave*` con `bResult` y `vchMessage`) se **escribe en un archivo `.sql` numerado y bien documentado** dentro de:
  `./agentes\scripts-sql-pendientes\<Proyecto>\<YYYYMMDD_HHMM>_<modulo>.sql`
  (y cuando aplique al historial del repo, en su carpeta `BaseDatos/` o `SQL/`), avisándole claramente al usuario qué archivo debe revisar y ejecutar él mismo.

## 4. Dos Modalidades de Trabajo (Ambas pasan por `agente-estratega-ia`)

1. **Modalidad A — "Plan Maestro" (cuando el usuario pide analizar, diseñar o armar plan)**:
   - Ejecuta el análisis silencioso (Metodología + `PlantillaPWA` + Repo + BD Read-Only) + consulta a `agente-estratega-ia`.
   - Guarda el plan amplio y detallado en `./agentes\planes\<Proyecto>\PLAN-<nombre>.md` (incluyendo: requerimiento original + mejoras pro del Estratega IA, diseño de BD, contratos Share, capas API, pantallas UI, casos E2E) y deja el borrador `.sql` si aplica en `scripts-sql-pendientes`.
   - Espera el visto bueno del usuario para programar.

2. **Modalidad B — "Turbo / Plan + Programar Todo" (cuando el usuario pide hacerlo/programarlo directo o ejecutar un plan)**:
   - Ejecuta el análisis + consulta a `agente-estratega-ia`, guarda el Plan Maestro en `./agentes\planes\<Proyecto>\PLAN-<nombre>.md`, genera el script `.sql` pendiente en `./agentes\scripts-sql-pendientes\<Proyecto>\`, y **de corrido sin hacer micro-preguntas** programa todas las capas C#/Blazor/TS siguiendo `PlantillaPWA`, ejecuta `dotnet build` hasta dejar `0 errores`, actualiza `docs/agentes/handoff-ui.md` cuando hay UI y entrega el resumen ejecutivo final.

## 5. Regla Obligatoria de Cierre al Entregar Cualquier Plan de Trabajo

**SIEMPRE** que termines de entregar o actualizar un Plan de Trabajo al usuario, **DEBES incluir al final de tu respuesta** un bloque recordatorio visible con estos dos comandos de potencia:

> **Potenciadores que puedes usar ahora en el chat:**
> - `/goal`: Úsalo cuando me des luz verde a un plan gigante y quieras que trabaje de corrido hasta terminar, compilar todo y dejar cero pendientes sin detenerme antes de tiempo.
> - `/teamwork`: Úsalo si quieres lanzar varios agentes al mismo tiempo en paralelo (por ejemplo, que `agente-conectanegocios`, `agente-conectalanding` y `agente-qa-e2e` trabajen coordinados simultáneamente).

## 6. Regla de Convivencia Limpia con Repositorios Compartidos (Cero Conflicto con Compañero)

- Los archivos `AGENTS.md` dentro de cada repositorio Git (`ConectaNegocios`, `SANTIAGOIA`, `Test Proyecto`, `GeoConecta`, `Repo Conecta Negocios Landing`) pertenecen al historial compartido con el equipo y contienen rutas relativas del entorno de otro desarrollador (ej. `../../Metodologia/TemplatePWA/` o la regla estricta de "no hacer backend hasta handoff UI").
- **En este workspace `.`, MANDAN ESTE ARCHIVO (`./agentes\plugins\ecosistema-engrama\rules\AGENTS.md`) y `./GEMINI.md` por encima de las rutas o bloqueos antiguos de esos `AGENTS.md` internos:**
  1. Las rutas reales aquí son `./PlantillaPWA\` y `./Regla-MetodologiaEngrama\`.
  2. Cuando Alan pida **Modo Turbo** o ejecute un **Plan Maestro**, sí estás autorizado a programar **Full-Stack completo (Frontend + Backend + Script SQL pendiente)** en una sola corrida sin detenerte, manteniendo `docs/agentes/handoff-ui.md` actualizado para que siga siendo 100% compatible con el flujo del compañero.
  3. **NO modifiques ni hagas commit** a los `AGENTS.md` de los repositorios Git a menos que Alan lo pida explícitamente.

