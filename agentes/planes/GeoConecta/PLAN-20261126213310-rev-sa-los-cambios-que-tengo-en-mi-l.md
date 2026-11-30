# PLAN MAESTRO — Revísa los cambios que tengo en mi local

- **Folio:** `OFIA-20261127-0016`
- **Proyecto:** `GeoConecta`
- **Repo (solo lectura en la patrulla):** `D:\Proyectos\GeoConecta`
- **Esquema (solo lectura):** `GCIA`
- **Agente:** `agente-geoconecta` (Ing. GeoConecta) + `agente-estratega-ia`
- **Modalidad:** `PLAN_MAESTRO`
- **Fecha:** 2026-11-26 21:33

## 1. Objetivo y mejoras pro

Idea original del patrón:

> Quiero que me digas qué es lo que yo estaba desarrollando y para que son todos los cambios que tengo sin hacer commit

El estratega convierte la frase en un flujo con estado vacío, validación antes de guardar, permiso de quien puede usarlo, y una prueba del camino feliz y de un caso borde (dato vacío, sin permiso, o lista sin filas). No se amplía el alcance a otra pantalla.

## 2. Diseño de base de datos

Se respeta lo que ya existe en `GeoConecta` y solo se agregan los contratos que la idea necesita. El esquema de trabajo es `GCIA`.

Objetos reales leídos (solo nombres, sin valores):

- TABLA BitacoraCombustible
- TABLA BitacoraMantenimiento
- TABLA Catalogos
- TABLA ContadorKilometraje
- TABLA Grupos
- TABLA IA_Consumo_Bitacora
- TABLA ImagenesRegistro
- TABLA Modulos
- TABLA Modulos_Dependencias
- TABLA Modulos_Precios
- TABLA Parametros
- TABLA Permisos
- TABLA Personas
- TABLA Plantilla_Modulos
- SP spGetBitacoraCombustible
- SP spGetBitacoraMantenimiento
- SP spGetCatalogos
- SP spGetContadorKilometraje
- SP spGetGrupos
- SP spGetIaCachePorHash
- SP spGetLoginData
- SP spGetParametroGemini
- SP spGetParametroPorAlias
- SP spGetParametrosSmtp

Si más adelante hace falta SQL, el script queda en `scripts-sql-pendientes` y no se ejecuta desde la oficina.

## 3. Contratos en `.Share`

- Un objeto de dominio y un DTO de entrada en `.Share`, con XML `///`.
- El DTO no lleva cadenas de conexión ni secretos.

## 4. Capas backend Engrama

1. **SQL pendiente:** Si más adelante hace falta SQL, el script queda en `scripts-sql-pendientes` y no se ejecuta desde la oficina.
2. **Repository:** Dapper contra el esquema `GCIA`, solo con `spGet*` / `spSave*` y `bResult` + `vchMessage`.
3. **Domain:** `MapperHelper` + `IResponseHelper`. La regla de negocio sale de la idea de arriba, no de un texto genérico.
4. **Controller:** `[Route("api/[controller]")]` y `[HttpPost("PostGet")]` o `[HttpPost("PostSave")]`. El DTO va en `[FromBody]`.

## 5. Capa cliente

- Pantalla o pestaña en el PWA del proyecto, con carga, vacío y error.
- El texto que pidió el patrón se ve en la pantalla, no solo en un log.

## 6. Plan de pruebas E2E

- Un spec del flujo principal y uno del caso borde (vacío o sin permiso).
- Actualizar `docs/agentes/handoff-ui.md` con los selectores nuevos.
- `dotnet build` en 0 errores.

## 7. Checklist

1. Aprobar este plan.
2. Revisar y, si procede, ejecutar a mano el SQL pendiente.
3. Implementar Share, Repository, Domain, Controller y el chip.
4. Subir la versión en el mismo paso en que se publica.
5. Correr el E2E del chip.

## Reglas y archivos consultados

- Leído agents/agente-estratega-ia.md
- Leído skills/plan-maestro-engrama/SKILL.md
- Leído agents/agente-geoconecta.md

- Raíz: `D:\Proyectos\GeoConecta`
- Carpeta: `BaseDatos`
- Carpeta: `EngramaCoreStandar`
- Carpeta: `GeoConecta`
- Carpeta: `MetodologiaEngrama`
- Carpeta: `publish_worker`
- `GeoConecta\GeoConecta.Worker\GeoConecta.Worker.csproj` (no declara <Version>)
- `GeoConecta\GeoConecta.VisorPublico\GeoConecta.VisorPublico.csproj` (no declara <Version>)
- `GeoConecta\GeoConecta.Share\GeoConecta.Share.csproj` (no declara <Version>)
- `GeoConecta\GeoConecta.PWA\GeoConecta.PWA.csproj` (no declara <Version>)
- `GeoConecta\GeoConecta.API\GeoConecta.API.csproj` (no declara <Version>)
- `EngramaCoreStandar\EngramaCoreStandar\EngramaCoreStandar.csproj` (declara Version)
- Barra superior: `GeoConecta\GeoConecta.VisorPublico\Components\Layout\MainLayout.razor` (MudAppBar, marca junto al logo).
- La barra de pestañas `GeoConecta\GeoConecta.PWA\Shared\Workspace\ToolbarSuperior.razor` no es el encabezado de la app.
