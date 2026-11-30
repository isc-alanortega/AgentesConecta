# PLAN MAESTRO — Refactorización Integral iOS 18 Glassmorphism, Bandeja Estilo Correo y Corrección 3D/2D

- **Proyecto:** `Conecta Software Oficina` (`D:\Proyectos\OficinaIA`)
- **Solicitante:** Alan (El Patrón)
- **Arquitectura UX/3D:** Cerebro Orquestador + `agente-estratega-ia`
- **Fecha:** 2026-11-27

---

## 1. Diagnóstico Raíz Resuelto

1. **Bandeja Estilo Cliente de Correo (Apple Mail / iOS 18)**:
   - Organización inmediata en **8 buzones inteligentes** con contadores tabulares en tiempo real:
     - `Por Aprobar` (`PENDIENTE_FIRMA_PATRON`, `POSPUESTO`)
     - `Pendientes en Cola` (`APROBADO_EN_COLA`)
     - `En Planeación` (`PLANEANDO`)
     - `En Ejecución` (`PROGRAMANDO_WORKTREE`, `VALIDANDO_QA`, `CORRIGIENDO_ERRORES`, `ENTREGANDO_REPORTE`)
     - `Completadas` (`COMPLETADO`, `COMPILADO_LISTO`, `APLICADO_MERGE`)
     - `Con Atención` (`ERROR_COMPILACION`)
     - `Rechazadas` (`RECHAZADO`)
     - `Todas las Tareas`
   - Filtros combinables por **Oficina** (`Ambas`, `Alan`, `Magdaleno`), **Proyecto**, **Agente**, **Ordenamiento** (`Más recientes`, `Atención prioritaria`, `Por proyecto`) y búsqueda instantánea.
   - Visor tipo correo ejecutivo con encabezados estructurados (`De`, `Para`, `Proyecto`, `Folio`, `Fechas`), **Línea de Tiempo de Ciclo de Vida de 5 Etapas** (`Planeación` -> `Aprobación` -> `Ejecución Worktree` -> `Validación QA` -> `Completada`), indicador de lectura, acciones ejecutivas con nota opcional, reintento directo de casos con error y copiado rápido de rutas Git/Worktree/SQL.
   - Navegación responsiva real estilo **iPhone Mail Drill-Down** en pantallas móviles (`<= 960px`) con botón `Volver a la lista`.

2. **Remodelación Integral iPhone / iOS 18 Glassmorphism y Cero Emojis**:
   - Eliminación total de emojis en componentes Blazor (`Index.razor`, `MainLayout.razor`, `AprobacionPatron.razor`, `GuiaEngramaCore.razor`, `ToolbarSuperior.razor`, `PageTest.razor`), motores gráficos (`oficina3d.js`, `oficina2d.js`) y servicios/correos del backend (`BossSmtpNotificationService.cs`, `OficinaDomain.cs`, `AutonomousPatrolHostedService.cs`).
   - Rediseño de las **Agent Cards** y **KPI Cards** con monogramas tipográficos de 2 letras (`GC`, `CN`, `CL`, `SI`, `QA`, `EI`, `CC`, `PL`), jerarquía tipográfica Apple SF / Inter, vidrio esmerilado multicapa con borde especular superior (`inset 0 1px 0 rgba(255,255,255,0.20)`), barra minimalista de energía y micro-interacciones limpias.

3. **Corrección del Piso en las Orillas de las Oficinas de los Patrones (`oficina3d.js`)**:
   - Partición geométrica disjunta entre Direcciones Ejecutivas (`y: 8..204`, `w: 424`) y Alas Operativas (`y: 204..624`, `w: 424`) eliminando la canaleta perimetral solapada de `16px`.
   - Nivelación exacta de cotas `Y`: `walkableFloorMesh` con cara superior en `-0.016`, losas de salas apoyadas limpiamente en `0.000..0.042`, muros de `encloseBossRoom` apoyados sobre la losa (`y = 0.042`) y retranqueados `t/2` hacia adentro para quedar 100% al ras exterior sin sangrado de `polygonOffset`, más ajuste de precisión de depth-buffer (`camera.near = 1.5, far = 185`, `shadow.normalBias = 0.02`).

4. **Corrección de Selección de Carpeta y Casos en la Oficina de Magdaleno (3D + 2D + Hub)**:
   - Renderizado permanente de porta-expedientes ejecutivo clicable en los escritorios de **Magdaleno y Alan**, apilando carpetas codificadas por color tanto para `PENDIENTE_FIRMA_PATRON` (ámbar) como `ERROR_COMPILACION` (rojo coral) y `EN EJECUCIÓN` (azul iOS), para que los 5 casos reales de Magdaleno siempre sean visibles y seleccionables aunque tenga `0` pendientes de firma.
   - Separación del botón interactivo `.ofia-folder-btn` dentro del nodo `CSS2DObject` sin `transition: transform` en la raíz (evitando que `CSS2DRenderer` cancele el clic) y bloqueo de propagación `pointerdown` frente a `OrbitControls`.
   - Limpieza de `bossDesks = []` en `dispose()`, corrección de `vista = 0` en `oficina2d.js`, empuje inmediato de escena tras `PostGetEstadoAsync()` + `OficinaHub.SuscribirOficina()`, y sincronización de `wwwroot/js` + publicación en `OficinaIA.API.csproj`.
