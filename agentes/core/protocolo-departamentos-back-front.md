# Protocolo Oficial de Departamentos y Comunicación Backend ↔ Frontend (`D:\Proyectos`)

Cada producto del ecosistema Conecta / Engrama opera como un **Departamento Especializado** compuesto por agentes con responsabilidades separadas, worktrees permanentes independientes y un canal formal de comunicación de contratos.

---

## 1. División de Responsabilidades dentro de cada Departamento

| Rol en el Departamento | Proyectos / Capas que gobierna | Lo que NO debe tocar directamente |
| :--- | :--- | :--- |
| **Agente Backend & Admin (`agente-<depto>`)** | Esquema SQL (`scripts-sql-pendientes`), `{Proyecto}.Share` (`Objects` + `DtoModels`), `{Proyecto}.API` (`Infrastructure`, `Domain`, `Controllers`, `Workers`/`HostedServices`) y **`{Proyecto}.PWA` / `.Admin` (Backoffice administrativo interno)**. | No edita `{Proyecto}.SharedUI`, `{Proyecto}.Client`/`.Front` ni `{Proyecto}.Mobile` (`.NET MAUI`), salvo ajustes mínimos de compilación cuando cambia un nombre en `.Share`. |
| **Agente Frontend Usuario (`agente-<depto>-front`)** | **`{Proyecto}.SharedUI` (100% de páginas `.razor`, `MainLayout`, componentes, servicios HTTP y CSS compartido)**, `{Proyecto}.Client` / `Front` / `Propietarios` (Blazor WASM público/cliente) y `{Proyecto}.Mobile` / `.MAUI` (App Android/iOS/Windows), más `docs/agentes/handoff-ui.md`. | No escribe Stored Procedures ni modifica repositorios Dapper, lógica de `Domain` o pantallas administrativas internas. |
| **Agente Landing / Captación (`agente-<depto>landing`)** | Repositorio de Landing estática/comercial (HTML5/CSS/JS, SEO Local, JSON-LD, CRO, enlaces WhatsApp y formularios/webhooks de captación hacia el API del departamento). | No toca la solución `.NET` ni la base de datos. |

---

## 2. Protocolo de Comunicación de Necesidades entre Agentes (Back ↔ Front ↔ Landing)

Cuando un desarrollo involucra tanto Backend como Frontend (o Landing + API), los agentes del departamento se comunican siguiendo este flujo **Contract-First**:

### A. En Sesiones Multi-Agente en Vivo (`/teamwork` o Subagentes en Antigravity)
1. **Acuerdo de Contrato en `.Share`**: `agente-<depto>` publica primero (o acuerda) los DTOs de entrada/salida (`DtoGet*`, `DtoSave*` y objetos de respuesta) y las rutas exactas `POST api/{Controller}/Post{Accion}`.
2. **Solicitud Directa vía `send_message`**:
   - Si `agente-<depto>-front` descubre al construir la UI en `SharedUI` que necesita un campo adicional, un filtro nuevo, paginación o un catálogo extra, envía un `send_message` directo al Agente Backend especificando:
     - Endpoint requerido (`POST api/{Controller}/Post{Accion}`)
     - Propiedades exactas esperadas en el DTO de `{Proyecto}.Share`
     - Regla de validación o estado vacío esperado
   - Si `agente-<depto>` (Backend) agrega una nueva capacidad en el API o cambia un contrato, notifica por `send_message` a `agente-<depto>-front` (y a `agente-<depto>landing` si impacta captación/enlaces públicos).

### B. En Ejecución Autónoma por Turnos (`Conecta Software Oficina` / Worktrees)
1. Cuando trabajen de forma asíncrona en sus worktrees permanentes (`.worktrees/agente-<depto>` y `.worktrees/agente-<depto>-front`), dejan sus requerimientos cruzados documentados en **`docs/agentes/handoff-departamento.md`** dentro del repositorio con estructura:
   - `estado`: `requiere-endpoint-back` | `contrato-share-listo` | `ui-lista-para-qa`
   - `emisor` y `receptor` (`agente-<depto>` ↔ `agente-<depto>-front`)
   - `contratos_share`: clases y rutas `Post*` pactadas
2. Al cerrar cambios visuales, el Agente Front actualiza además `docs/agentes/handoff-ui.md` con `estado: ui-lista` para que **`agente-qa-e2e`** valide el flujo completo en Playwright.

---

## 3. Mapa Actual de Departamentos del Ecosistema

1. **Departamento Aguas Mirador (Esquema SQL reservado: `AMIA`)**
   - Landing Comercial B2B/Eventos: `agente-miradorlanding` → `D:\Proyectos\landing-mirador-prod` (`worktree/miradorlanding`)
   - Backend + Sync Handy + IA Mermas + PWA Admin: `agente-aguasmirador` → `D:\Proyectos\AguasMirador` (`worktree/aguasmirador`) *(se funda vía `agente-incubadora` inicialmente sin Front público/MAUI)*
   - Frontend Repartidores/Clientes (Fase 3 post-Handy): `agente-aguasmirador-front` (`worktree/aguasmirador-front`)
2. **Departamento Santiago Conecta (Esquema SQL: `SCIA`)**
   - Backend + IA + WhatsApp + Admin PWA: `agente-santiagoia` → `D:\Proyectos\SANTIAGOIA` (`worktree/santiagoia`)
   - Frontend Ciudadano (`SharedUI + Front + Mobile MAUI`): `agente-santiagoia-front` → `D:\Proyectos\SANTIAGOIA` (`worktree/santiagoia-front`)
3. **Departamento Conecta Negocios (Esquema SQL: `CNIA`)**
   - Backend + API + Admin Backoffice: `agente-conectanegocios` → `D:\Proyectos\ConectaNegocios` (`worktree/conectanegocios`)
   - Frontend Multi-Cliente (`SharedUI + Client + Propietarios + Mobile/MAUI`): `agente-conectanegocios-front` → `D:\Proyectos\ConectaNegocios` (`worktree/conectanegocios-front`)
   - Landing Marketing SaaS: `agente-conectalanding` → `D:\Proyectos\Repo Conecta Negocios Landing` (`worktree/conectalanding`)
4. **Departamento GeoConecta (Esquema SQL: `GCIA`)**
   - Backend + Worker GPS + Admin PWA: `agente-geoconecta` → `D:\Proyectos\GeoConecta` (`worktree/geoconecta`)
   - Frontend Visor Público & Móvil: `agente-geoconecta-front` → `D:\Proyectos\GeoConecta` (`worktree/geoconecta-front`)
