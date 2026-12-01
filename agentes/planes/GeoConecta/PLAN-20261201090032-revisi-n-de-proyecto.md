# PLAN MAESTRO — Revisión de proyecto

- **Folio:** `OFIA-20261201-0020`
- **Proyecto:** `GeoConecta`
- **Repo (solo lectura en la planeación):** `D:\Proyectos\GeoConecta`
- **Esquema SQL (solo lectura):** `GCIA`
- **Agente:** `agente-geoconecta` (Ing. GeoConecta) + `agente-estratega-ia`
- **Modalidad:** `**`
- **Fecha:** 2026-12-01 09:00

## 1. Requerimiento del Patrón

> Mira, actualmente lo que vamos a hacer es que quiero lo siguiente:
Quiero arrancar el proyecto vendiéndole el sistema a 2 clientes.
Estos dos clientes son distintos, es decir cada uno tendrá sus unidades y cada uno hará el mantenimiento de cada uno de sus vehículos, y ahorita la verdad es que el sistema está haciendo cosas raras, quiero darle una reestructurada al sistema.
Cada cliente va tener acceso al portal pero ocupo darle una mejorada a cada uno de los módulos, porque la verdad es que siento que le falta una buena estructurada al proyecto, porque ni yo se lo que hace.
Porque tengo tenants a las que llamo empresas, luego una empresa tiene proveedores y los proveedores tienen contactos y luego choferes que manejan las unidades y está como que mal diseñado el sistema, entonces quiero que como arquitecto del proyecto le des una analizada y veas como lo podemos reestructurar, haz un plan maestro en el cual se proponga lo que se tiene actualmente.

La idea es venderle el sistema a un cliente, el cual pues el cliente yo lo voy a dar de alta, pero el cliente puede dar de alta sus unidades, y sus contactos operativos que son los que van estar reportándole diario incidencias, cargas de combustible, y más que nada, como tendrá un dispositivo de rastreo, pues el cliente podrá estar monitoreando las posiciones, de donde ha estado el vehículo, y todo eso.

Entonces son dos clientes distintos... No tiene por qué a un cliente le salgan las unidades del otro cliente, etc.

Hay muchas cosas que perfeccionar y por lo tanto me gustaría que planees algo estratégico para atacar todos estos puntos, si se requiere reestructura de tablas, nombre de campos, lo hacemos sin problema, el chiste es tenerlo más estructurado.
Si es posible truncamos todas las tablas, etc.

## 2. Arquitectura y Base de Datos Actual (Lectura Real)

Tablas en [GCIA] (30): BitacoraCombustible, BitacoraMantenimiento, Catalogos, ContadorKilometraje, Grupos, IA_Consumo_Bitacora, ImagenesRegistro, Modulos, Modulos_Dependencias, Modulos_Precios, Parametros, Permisos, Personas, Plantilla_Modulos, Plantillas, Proveedores, Proveedores_Contactos, Proveedores_Operadores, Proveedores_Unidades_Vehiculares, Tenant_Modulos, Tenant_Plantillas, Tenant_Suscripcion, Tenants, TrackingGPS_Historico, TrackingGPS_Links, TrackingGPS_Monitoreos, Unidades_Planes_Mantenimiento, Usuarios, Usuarios_Modulos_Permisos, Usuarios_Permisos
Stored Procedures en [GCIA] (58): spDeleteTrackingLink, spEvaluarAlertasMantenimientoUnidad, spGetBitacoraCombustible, spGetBitacoraMantenimiento, spGetCatalogos, spGetContadorKilometraje, spGetGrupos, spGetIaCachePorHash, spGetLoginData, spGetParametroGemini, spGetParametroPorAlias, spGetParametrosSmtp, spGetPersona, spGetPlanesMantenimiento, spGetPlantillasDetalle, spGetPlantillasModulosCatalogo, spGetProveedor, spGetProveedorContacto, spGetProveedores, spGetProveedorOperador, spGetResumenConsumoIA, spGetTenantEntitlements, spGetTenantsResumen, spGetTenantUsuarios, spGetTorreControlUltimasPosiciones, spGetTrackingGPSLinkByUUID, spGetTrackingHistoricoPosiciones, spGetTrackingHistoricoRuta, spGetTrackingLink, spGetTrackingMonitoreo, spGetUnidad, spGetUsuarioModulos, spGetUsuarioPermisos, spGetUsuarioPermisosDetalle, spGetUsuarios, spSaveBitacoraCombustible, spSaveBitacoraMantenimiento, spSaveCatalogo, spSaveContadorKilometraje, spSaveGrupos, spSaveIaConsumo, spSaveImagenRegistro, spSavePersona, spSavePlanMantenimiento, spSaveProveedor, spSaveProveedorContacto, spSaveProveedores, spSaveProveedorOperador, spSaveProveedorOperadorCompleto, spSaveTenant, spSaveTenantModulosUpdate, spSaveTenantRegistration, spSaveTrackingData, spSaveTrackingLink, spSaveTrackingMonitoreo, spSaveUnidad, spSaveUsuario, spSaveUsuarioPermisos

Columnas reales de tablas relevantes (solo lectura):
- `GCIA.Unidades_Planes_Mantenimiento`: iIdPlanMantenimiento (int), iId_Unidad_Vehicular (int), iIdTenant (int), vchNombreServicio (varchar), flIntervaloKm (float), flKmUltimoServicio (float), flKmProximoServicio (float), flKmAvisoAnticipado (float), dtUltimaAlertaEnviada (datetime, NULL), bActivo (bit), dtFechaAlta (datetime), vchUltimoEstatusAlertado (varchar, NULL)
- `GCIA.Plantilla_Modulos`: iIdPlantillaModulo (int), iIdPlantilla (int), iIdModulo (int), bIncluidoPorDefecto (bit)
- `GCIA.Proveedores_Contactos`: iIdProveedorContacto (int), iIdProveedor (int), iIdPersona (int), vchPuesto (varchar, NULL), vchTelefono (varchar, NULL), vchEmail (varchar), bEsPrincipal (bit), bTieneAccesoSistema (bit), iIdUsuario (int, NULL), bHabilitado (bit), dtFechaAlta (datetime)
- `GCIA.Proveedores_Unidades_Vehiculares`: iId_Unidad_Vehicular (int), iIdProveedor (int), iIdTipoUnidad (int), vchPlacas (varchar), smAnio (smallint), vchModelo (varchar), vchMarca (varchar), vchNumeroSerie (varchar), vchNumeroMotor (varchar), vchAseguradora (varchar, NULL), vchPolizaSeguro (varchar, NULL), smEjes (smallint, NULL), vchPermisoSCT (varchar, NULL), vchClaveSCT (varchar, NULL), dtFechaAlta (datetime), bHabilitado (bit), iIdTenant (int)
- `GCIA.BitacoraCombustible`: iIdBitacoraCombustible (int), iId_Unidad_Vehicular (int), dtFechaCarga (datetime), mCantidadLitros (money), mCosto (money), flKilometraje (float), dtFechaAlta (datetime), iIdTenant (int), flKmRecorridos (float), flRendimientoKmPorLitro (float)
- `GCIA.BitacoraMantenimiento`: iIdBitacoraMantenimiento (int), iId_Unidad_Vehicular (int), iIdTipoMantenimiento (int), vchDescripcion (varchar), dtFechaMantenimiento (datetime), flKilometraje (float), mCosto (money), dtFechaAlta (datetime), iIdTenant (int)
- `GCIA.Modulos`: iIdModulo (int), vchCodigo (varchar), vchNombre (varchar), nvchDescripcion (nvarchar, NULL), vchRutaMenu (varchar, NULL), vchIcono (varchar, NULL), iOrden (int), bActivo (bit), bExclusivoSuperAdmin (bit)
- `GCIA.Modulos_Dependencias`: iIdModuloDependencia (int), iIdModuloPrincipal (int), iIdModuloDependiente (int), nvchTipoDependencia (nvarchar)
- `GCIA.Modulos_Precios`: iIdModuloPrecio (int), iIdModulo (int), mPrecioMensualBase (decimal), mPrecioPorUnidad (decimal), dtFechaVigenciaInicio (datetime), dtFechaVigenciaFin (datetime, NULL), bActivo (bit)
- `GCIA.Parametros`: iIdParametro (int), iIdParametroPadre (int, NULL), nvchAlias (nvarchar, NULL), nvchNombre (nvarchar), nvchNombreEN (nvarchar), nvchDescripcion (nvarchar, NULL), nvchDescripcionEN (nvarchar, NULL), iSecuencia (int), bTieneValores (bit), nvchValor1 (nvarchar, NULL), nvchValor2 (nvarchar, NULL), bHabilitado (bit)
- `GCIA.Plantillas`: iIdPlantilla (int), vchCodigo (varchar), vchNombre (varchar), nvchDescripcion (nvarchar, NULL), bActivo (bit)
- `GCIA.Proveedores`: iIdProveedor (int), dtFechaAlta (datetime), bHabilitado (bit), vchUUID_Proveedor (varchar), vchRfc (varchar), vchRazonSocial (varchar), vchNombreComercial (varchar), vchEmail (varchar), vchTelefono (varchar), iIdTenant (int), iLimiteUnidades (int), vchPlanProveedor (varchar)

## 3. Reglas y Estructura Real del Repositorio

- Estratega IA: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-estratega-ia.md`
- Skill Plan Maestro: `D:\Proyectos\agentes\plugins\ecosistema-engrama\skills\plan-maestro-engrama\SKILL.md`
- Agente especialista: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-geoconecta.md`
- Molde PlantillaPWA/TemplatePWA: `D:\Proyectos\PlantillaPWA\AGENTS.md`

- Raíz del repositorio: `D:\Proyectos\GeoConecta`
- Carpeta raíz: `BaseDatos`
- Carpeta raíz: `EngramaCoreStandar`
- Carpeta raíz: `GeoConecta`
- Carpeta raíz: `MetodologiaEngrama`
- Carpeta raíz: `publish_worker`
- Proyecto .NET: `GeoConecta\GeoConecta.Worker\GeoConecta.Worker.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.VisorPublico\GeoConecta.VisorPublico.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.Share\GeoConecta.Share.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.PWA\GeoConecta.PWA.csproj`
- Proyecto .NET: `GeoConecta\GeoConecta.API\GeoConecta.API.csproj`
- Proyecto .NET: `EngramaCoreStandar\EngramaCoreStandar\EngramaCoreStandar.csproj`
- Objetos .Share: `GeoConecta\GeoConecta.Share\Objects\UsuariosModulo\Usuario.cs`, `GeoConecta\GeoConecta.Share\Objects\UsuariosModulo\UsuarioModuloItem.cs`, `GeoConecta\GeoConecta.Share\Objects\UsuariosModulo\UsuarioPermisoItem.cs`, `GeoConecta\GeoConecta.Share\Objects\UnidadesModulo\Proveedores_Unidades_Vehiculares.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TorreControl_Unidad.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingGPS_Historico.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingGPS_Links.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingGPS_Monitoreos.cs`, `GeoConecta\GeoConecta.Share\Objects\TrackingModulo\TrackingHistoricoPunto.cs`, `GeoConecta\GeoConecta.Share\Objects\TestModule\Test_Table.cs`, `GeoConecta\GeoConecta.Share\Objects\TenantsModulo\TenantResumen.cs`, `GeoConecta\GeoConecta.Share\Objects\TenantsModulo\TenantUsuario.cs`
- Páginas / Módulos PWA: `GeoConecta\GeoConecta.VisorPublico\Components\App.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Routes.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\_Imports.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Counter.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Error.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Home.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\NotFound.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Pages\Weather.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Layout\MainLayout.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Layout\NavMenu.razor`, `GeoConecta\GeoConecta.VisorPublico\Components\Layout\ReconnectModal.razor`, `GeoConecta\GeoConecta.PWA\App.razor`, `GeoConecta\GeoConecta.PWA\_Imports.razor`, `GeoConecta\GeoConecta.PWA\Shared\MainLayout.razor`
- Controladores API: `GeoConecta\GeoConecta.Worker\Controllers\GpsIngestionController.cs`, `GeoConecta\GeoConecta.API\Controllers\AuthController.cs`, `GeoConecta\GeoConecta.API\Controllers\AzureBlobController.cs`, `GeoConecta\GeoConecta.API\Controllers\BitacoraController.cs`, `GeoConecta\GeoConecta.API\Controllers\CatalogosController.cs`, `GeoConecta\GeoConecta.API\Controllers\EntitlementsController.cs`, `GeoConecta\GeoConecta.API\Controllers\PersonasController.cs`, `GeoConecta\GeoConecta.API\Controllers\ProveedoresContactosController.cs`, `GeoConecta\GeoConecta.API\Controllers\ProveedoresController.cs`, `GeoConecta\GeoConecta.API\Controllers\TenantsController.cs`, `GeoConecta\GeoConecta.API\Controllers\TestController.cs`, `GeoConecta\GeoConecta.API\Controllers\TrackingController.cs`
- Dominio / Repositorios: `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\AuthRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\AzureBlobRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\BitacoraRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\CatalogosRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\EntitlementsRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\PersonasRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\ProveedoresContactosRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\ProveedoresRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\TenantsRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\TestRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\TrackingRepository.cs`, `GeoConecta\GeoConecta.API\EngramaLevels\Infrastructure\Repository\UnidadesRepository.cs`
- Scripts SQL: `GeoConecta\BaseDatos\db_fk_fix.sql`, `BaseDatos\01_Tablas_Fase1.sql`, `BaseDatos\02_Tablas_Fase1_Continuacion.sql`, `BaseDatos\03_SPs_Catalogos_Entidades.sql`, `BaseDatos\04_SPs_Personas_Unidades.sql`, `BaseDatos\05_SPs_Tracking_Bitacora.sql`, `BaseDatos\06_SPs_IngestaGPS.sql`, `BaseDatos\07_SPs_Tracking_UTC_TorreControl.sql`
