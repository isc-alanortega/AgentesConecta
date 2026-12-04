1 # PLAN MAESTRO INTEGRAL — Departamento `Aguas Mirador` (`AMIA`) + División Departamental Back/Front

- **Fecha:** 2026-12-03
- **Departamento:** **Aguas Mirador**
  - **Landing Comercial (Existente):** `D:\Proyectos\landing-mirador-prod` → Agente **`agente-miradorlanding`** (Worktree `worktree/miradorlanding`)
  - **Plataforma Administrativa, Sync Handy & Motor IA (Por fundar en Incubadora):** `D:\Proyectos\AguasMirador` → Agente **`agente-aguasmirador`** (Esquema SQL **`AMIA`**, Worktree `worktree/aguasmirador`, **solo Backend + PWA Administrativa en Fase 1**)
- **Scripts SQL Read-Only Generados:**
  - `D:\Proyectos\agentes\scripts-sql-pendientes\AguasMirador\20261203_2255_arquitectura_amia_handy_ia_modulos.sql`
  - `D:\Proyectos\agentes\scripts-sql-pendientes\OficinaIA\20261203_2255_agentes_departamentales_front_y_miradorlanding.sql`

---

## 1. Investigación Técnica de Handy (`handy.la`) — ¿Podemos conectarnos con API Key?

**Sí, 100% viable.** Handy cuenta con una **REST API v2 oficial** diseñada para integrarse con ERPs externos:

| Concepto | Detalle Técnico Oficial de Handy API v2 |
| :--- | :--- |
| **URL Base** | `https://hub.handy.la/api/v2/` (JSON sobre HTTPS) |
| **Autenticación (API Key)** | Header `Authorization: Bearer <API_TOKEN>`. El dueño/administrador de Aguas El Mirador lo obtiene entrando al portal web de Handy → **Configuración / Editar usuario** → botón verde **"Crear token de API personal"**. |
| **Rate Limit** | **500 peticiones por minuto** (monitoreable por headers `X-RateLimit-Remaining` y `X-RateLimit-Reset`). Nuestro Worker se limitará preventivamente a `300 req/min` con reintentos exponenciales ante `HTTP 429`. |
| **Choferes / Usuarios** | `GET /api/v2/user` → Repartidores, preventistas y vendedores a bordo. |
| **Productos / Sabores** | `GET /api/v2/product` (`enabled`, `page`, `max`) → Botellas 500 ml / 1 L, códigos de barras, precios base. |
| **Clientes en Ruta** | `GET /api/v2/customer` → Misceláneas, restaurantes, coordenadas GPS (`latitude`, `longitude`), zona y crédito. |
| **Rutas, Ventas y Mermas** | `GET /api/v2/route?includeSalesOrders=true&filterWithDate=dateClosed&start={ini}&end={fin}` y `GET /api/v2/route/{id}?includeSalesOrders=true` → Devuelve en bloque las cargas de ruta, `salesOrders`, `deliveries`, `payments` y **`returnOrders` (devoluciones y mermas declaradas al liquidar la ruta)**. |
| **Conciliación fina** | `GET /api/v2/salesOrder/{id}/reconciliation` → Balance exacto entregado vs devuelto (`RETURNED`, `PARTIAL_DELIVERED_CLOSED`, `DELIVERED_COMPLETE`). |

> **Hallazgo clave de negocio sobre Handy:** Handy solo registra la merma *después* de que el producto ya regresó dañado o caducado al cerrar la ruta, pero **no predice estacionalidad, ni cruza clima, ni calcula la carga óptima matutina por sabor**. Ahí entra nuestro diferenciador demoledor.

---

## 2. Ideas de Alto Impacto (Aportación `agente-estratega-ia`) para Enamorar al Cliente y Desplazar a Handy

1. **Estrategia "Caballo de Troya" (Abrazar → Extender → Reemplazar):**
   - **Hoy (Cero fricción):** No obligamos a los choferes a cambiar de app mañana mismo. Ellos siguen picándole a Handy; nosotros leemos todo por API hacia nuestro esquema **`AMIA`** y le entregamos al dueño en su correo y en `AguasMirador.PWA` lo que Handy no puede darle.
   - **Modelo Canónico Desacoplado:** Guardamos la sincronización cruda en `AMIA.Sync*`, pero alimentamos nuestras propias tablas limpias `AMIA.Cat*` y `AMIA.Ope*`. Cuando activemos nuestra propia App de Choferes en Fase 3, apagamos Handy sin reescribir ni un solo reporte ni Stored Procedure.
2. **Motor IA Anti-Mermas + Pronóstico del Clima en Durango (`Open-Meteo` gratuito sin API Key):**
   - En aguas frescas **100% naturales con cadena de frío**, la merma depende de dos fuerzas: **curva interanual/temporada** (otoño-invierno vs primavera-verano, quincenas, regreso a clases) y **choques térmicos diarios** en Santiago Papasquiaro y municipios de Durango.
   - **Elasticidad por tipo de sabor:**
     - *Cítricos / Florales (`Jamaica`, `Limón con chía`):* Caen fuertemente en días fríos (`<18°C`) o lluviosos.
     - *Base Láctea (`Horchata`, `Rompope`):* Mantienen mejor rotación en temporada invernal/decembrina, pero en calor extremo (`>30°C`) tienen **riesgo sanitario crítico** si regresan tras 8-9 horas de ruta (`bAlertaRiesgoCadenaFrio = 1`).
3. **Reporte Matutino Ejecutivo 05:30 AM (Correo Brevo + PDF `QuestPDF` de 1 página para Andén):**
   - Llega antes de que carguen las camionetas con 3 bloques accionables:
     1. **Semáforo de Ayer:** Venta neta ($), Merma en pesos y botellas, **Quiebres de Stock Tempranos** (choferes que se quedaron sin algún sabor antes de las 2:00 PM = venta perdida) y **Alerta de Rutas Abiertas** (choferes que olvidaron liquidar ayer en Handy).
     2. **Hoja de Carga Óptima de Hoy (Recortable para Cámara Fría):** Tabla `Chofer/Ruta × Sabor (500 ml / 1 L)` con cuántas botellas subir hoy y cuántas menos vs su carga habitual.
     3. **Radar Estacional IA (Próximos 14-30 días):** Alertas anticipadas (*"Entrando a temporada invernal: con base en el año pasado, baja producción de Limón c/chía 25% e impulsa Rompope 1L"*).
4. **Sistema Nativo de Cobranza por Módulos (`Feature Gating` con Upsell Visual):**
   - En `AguasMirador.PWA`, el menú lateral muestra todos los módulos de la hoja de ruta; los contratados operan activos y los futuros muestran insignia **`PRO`** con simulador de ahorro en pesos al hacer clic:
     - **Fase 1 (MVP):** `MOD_CORE_SYNC` (Espejo Operativo Handy + Backoffice) + `MOD_IA_MERMA` (IA Anti-Mermas + PDF Matutino Diario).
     - **Fase 2 (Expansión):** `MOD_CADENA_FRIO` (Lotes FEFO, Cámara Fría y Comodato de Refrigeradores/Hieleras) + `MOD_B2B_LEADS` (Prospectos directos desde `landing-mirador-prod` y re-pedido automático por WhatsApp para misceláneas).
     - **Fase 3 (Adiós Handy + SaaS Regional):** `MOD_RUTA_NATIVA` (Despacho por código de barras + App `.NET MAUI` Offline-First para choferes, absorbiendo la mensualidad que antes pagaban a Handy y listo para venderse a otras embotelladoras, hieleras y lácteos).

---

## 3. Nueva Estructura por Departamentos y Comunicación Back ↔ Front

Ya quedaron creados, registrados y con sus **worktrees permanentes listos** los agentes departamentales:

| Departamento | Agente Backend / Admin | Agente Frontend / Móvil | Agente Landing | Esquema SQL |
| :--- | :--- | :--- | :--- | :---: |
| **Aguas Mirador** | `agente-aguasmirador` *(lo crea la Incubadora)* | *(Sin Front en Fase 1; Fase 3: `agente-aguasmirador-front`)* | **`agente-miradorlanding`** *(Creado hoy)* | `AMIA` |
| **Santiago Conecta** | `agente-santiagoia` | **`agente-santiagoia-front`** *(Creado hoy)* | — | `SCIA` |
| **Conecta Negocios** | `agente-conectanegocios` | **`agente-conectanegocios-front`** *(Creado hoy)* | `agente-conectalanding` | `CNIA` |
| **GeoConecta** | `agente-geoconecta` | **`agente-geoconecta-front`** *(Creado hoy)* | — | `GCIA` |

- **Regla de comunicación entre agentes (`D:\Proyectos\agentes\core\protocolo-departamentos-back-front.md`):** El Agente Backend gobierna `SQL + .Share + .API + .PWA Admin` y el Agente Front gobierna `SharedUI + .Client/Front + .Mobile MAUI` cada uno en su worktree aislado, acordando contratos en `.Share` por `send_message` (en `/teamwork`) o `docs/agentes/handoff-departamento.md`.

---

## 4. Plan de Trabajo Paso a Paso e Instrucciones Exactas para tus Agentes

### Fase 0 — Fundar `AguasMirador` en la Incubadora (Solo Backend + PWA Admin)
> **Nota crítica:** Dejamos intencionalmente libre la carpeta `D:\Proyectos\AguasMirador` para que **`agente-incubadora`** (`OfiaIncubadoraService`) haga el scaffolding limpio desde `PlantillaPWA`, cree su repo Git, su worktree `D:\Proyectos\.worktrees\agente-aguasmirador`, valide `dotnet build` con 0 errores e inaugure el cuarto `DEPTO_AGUASMIRADOR` en `OficinaIA`.

- **En `Conecta Software Oficina` → Zona Incubadora** (o en chat con `agente-incubadora`):
  1. **Nombre / Etapa 1:** `AguasMirador — Plataforma administrativa, espejo Handy API v2, IA anti-mermas y cobranza modular para Aguas Frescas El Mirador` (verifica en el Acta a la derecha que el nombre sea `AguasMirador` y esquema `AMIA`).
  2. **Etapa 2 (Tenancy):** Selecciona **`Multi-Cliente SaaS con aislamiento estricto por iIdCliente`** (para poder vender después el sistema por módulos a más distribuidoras).
  3. **Etapa 3 (Esquema y Color):** Confirma esquema **`AMIA`** y color **`#F27A1A`** (o Ámbar Ejecutivo `#F59E0B`).
  4. **Etapa 4 (Módulos MVP):** `SincronizacionHandy, AnaliticaMermasIA, ReportesMatutinosPdf, LicenciamientoModulos`
  5. **Etapa 5 (Sin Front Público/MAUI):** Selecciona **`Solo Backend + PWA Administrativa interna (1 agente Backend/Admin)`** *(esto fija `bIncluyeFrontendMaui = false` tal como quieres ahorita)*.
  6. **Etapa 6 (Sede):** **`Construir el nuevo departamento en la Oficina de Alan (D:\Proyectos)`** → clic en **Fundar Proyecto y Construir Departamento**.
  7. Ejecuta en SQL Server el script `D:\Proyectos\agentes\scripts-sql-pendientes\AguasMirador\20261203_2255_arquitectura_amia_handy_ia_modulos.sql`.

### Fase 1 — Conector Espejo Handy API v2 + Backoffice de Sincronización (`agente-aguasmirador`)
- **Instrucción lista para copiar y darle a `agente-aguasmirador`:**
  > *"En modo Turbo sobre `AguasMirador` (esquema `AMIA`), ejecuta la Fase 1 de `D:\Proyectos\agentes\planes\AguasMirador\PLAN-MAESTRO-001-ecosistema-aguas-mirador-handy-ia-modulos.md`: implementa `HandySyncModule` siguiendo `PlantillaPWA` (`Share` → `Infrastructure` con `IDapperManagerHelper` en esquema `"AMIA"` → `Domain` → `HandySyncController` con `PostGetEstadoSync`, `PostGuardarTokenHandy` y `PostEjecutarSyncManual`) más el `BackgroundService` incremental `HandyV2SyncHostedService` (Bearer Token contra `https://hub.handy.la/api/v2` para `/user`, `/product`, `/customer` y `/route?includeSalesOrders=true&filterWithDate=dateClosed` con ventana deslizante de 7 días, rate limiter de 300 req/min e idempotencia por hash), y su pantalla administrativa en `AguasMirador.PWA`."*

### Fase 2 — Módulo 1 Estrella: Motor IA Anti-Mermas + Clima + Correo y PDF Diario (`agente-aguasmirador`)
- **Instrucción lista para copiar y darle a `agente-aguasmirador`:**
  > *"En modo Turbo sobre `AguasMirador` (`AMIA`), implementa la Fase 2 del Plan Maestro: el módulo `InteligenciaMermasModule` y el `ValidarModuloLicenciadoAttribute` (`MOD_IA_MERMA`). Integra el pronóstico climático diario por municipio de ruta (Open-Meteo para Santiago Papasquiaro y Durango), el cálculo estacional interanual YoY + últimas 4 semanas para generar la Hoja de Carga Óptima por Chofer/Sabor, el generador de Reporte PDF Ejecutivo Matutino (QuestPDF) con envío automático por correo a las 05:30 AM (Brevo/SMTP) y el Dashboard Administrativo Anti-Mermas + Estado de Suscripción por Módulos en `AguasMirador.PWA`."*

### Fase 3 — Evolución Comercial de la Landing (`agente-miradorlanding`)
- **Instrucción lista para copiar y darle a `agente-miradorlanding`:**
  > *"Con `agente-miradorlanding` sobre `D:\Proyectos\landing-mirador-prod`: mantén el stack ultraligero HTML/CSS/JS sin dependencias npm, agrega fotografía dedicada por sabor (Jamaica, Limón con chía, Rompope además de Horchata), incorpora una sección de 'Temporadas y Eventos / Solicitar Refrigerador o Ruta en mi Negocio' con calificación rápida por canal (Miscelánea, Restaurante, Evento) que arme el mensaje estructurado de WhatsApp y deje listo el conector opcional hacia `POST api/ProspectoB2B/PostRegistrarLead` de `AguasMirador.API`."*

### Fase 4 — Certificación Automatizada Playwright (`agente-qa-e2e`)
- **Instrucción lista para copiar y darle a `agente-qa-e2e`:**
  > *"Con `agente-qa-e2e` en `Test Proyecto`: agrega las suites E2E `mirador-landing` (`http://localhost:3847` validando JSON-LD LocalBusiness, carrusel de sabores y enlaces `[data-wa]`) y `aguas-mirador-admin` (validando Feature Gating de cobranza modular, idempotencia de sincronización Handy sin duplicados y descarga/envío del PDF matutino anti-mermas)."*
