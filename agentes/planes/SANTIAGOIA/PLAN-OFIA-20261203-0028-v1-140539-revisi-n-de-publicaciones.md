# PLAN MAESTRO — Revisión de publicaciones (v1)

- **Folio:** `OFIA-20261203-0028`
- **Versión del Plan:** `v1` (Activa)
- **Proyecto:** `SANTIAGOIA`
- **Repo (solo lectura en la planeación):** `D:\Proyectos\SANTIAGOIA`
- **Esquema SQL (solo lectura):** `SCIA`
- **Agente:** `agente-santiagoia` (Ing. SantiagoIA) + `agente-estratega-ia`
- **Modalidad:** `PLAN_MAESTRO`
- **Fecha:** 2026-12-03 13:55

## 1. Requerimiento del Patrón

> Ahorita se están publicando en facebook una noticia, una publicación de un emprendimiento diario en facebook e instagram a través de make.
> Pero por ejemplo si yo publico una noticia desde el lado del pwa quiero que el sistema reconozca que esa noticia ya la publiqué para que no se vuelva a publicar en automático, además que las imagenes que se generan con la publicación automática salen básicas y no se generan las plantillas que genero desde el pwa, quiero que resuelvas esta parte

## 2. Arquitectura y Base de Datos Actual (Lectura Real)

### Resumen del Esquema `[SCIA]` (Auditoría Directa Read-Only SQL Server)
- **Tablas (43):** ApiCallLogs, BuzonCiudadano, CatalogoEmpresa, Catalogos, CategoriaCatalogo, CategoriaEvento, CategoriaNoticia, Chat, Ciudadano, CiudadanoVerificacion, ConfiguracionVisual, Documento, Empresa, EmpresaRedSocial, EmpresaUbicacion, Eventos, EventosSucursales, Grupos, ImagenesRegistro, InformacionLocal, MemesCreados, Mensaje, NoticiaFila, NoticiaMetadato, Noticias, Noticias_Imagenes, Oficina, OficinaTramite, Opinion, PageVisits, Parametros, ProductoServicio, Propietario, PublicacionCiudadano, PublicacionesRegistro, Requisito, Rol, Tramite, TramitePaso, Usuario, WhatsAppConversation, WhatsAppMessage, WhatsAppUser
- **Stored Procedures (99):** spDeleteImagenRegistro, spDeletePublicacionCiudadano, spDescartarMeme, spGetCatalogoEmpresa, spGetCatalogos, spGetCategoriaEventos, spGetCategoriasPorEmpresa, spGetChat, spGetCiudadanoAuth, spGetConfiguracionVisual, spGetDailyTraffic, spGetDocumentosPorTramite, spGetEmprendimientosFeed, spGetEmpresaIdByCorreo, spGetEmpresaRedesSociales, spGetEmpresas, spGetEmpresaUbicaciones, spGetEventoDetalle, spGetEventos, spGetEventosSucursales, spGetFeed, spGetImagenesRegistro, spGetInformacionLocal, spGetInformacionLocalById, spGetMemesCreados, spGetMemesResumen, spGetMensaje, spGetMisPublicacionesCiudadano, spGetNoticiaMetadatos, spGetNoticias, spGetOficinas, spGetOficinasPorTramite, spGetOpiniones, spGetPageVisitsByPage, spGetPageVisitsStats, spGetPageVisitsSummary, spGetParametro, spGetPasosPorTramite, spGetProductosPorCategoria, spGetPropietario, spGetPublicacionesCiudadano, spGetPublicacionesRegistro, spGetRecentVisits, spGetRequisitosPorTramite, spGetTramiteDetalle, spGetTramites, spGetTramitesCard, spGetUsuarioAuth, spGetWhatsAppDailyStats, spGetWhatsAppStats, spGetWhatsAppUsers, spLinkOficinaTramite, spProcesarNoticiasPromocionadas, spSaveApiCallLog, spSaveBuzonCiudadano, spSaveCategoriaCatalogo, spSaveCategoriaEvento, spSaveChat, spSaveCiudadano, spSaveCiudadanoCodigo, spSaveCiudadanoExternalLogin, spSaveConfiguracionVisual, spSaveDocumento, spSaveEmprendimientoCompleto, spSaveEmpresa, spSaveEmpresaRedSocial, spSaveEmpresaUbicacion, spSaveEvento, spSaveHistorialConsultaSimple, spSaveImagenRegistro, spSaveInformacionLocal, spSaveMemeCreado, spSaveMensaje, spSaveNoticia, spSaveNoticiaImagen, spSaveOficina, spSaveOpinion, spSavePageVisit, spSaveProductoServicio, spSavePropietario, spSavePublicacionCiudadano, spSavePublicacionRegistro, spSaveRequisito, spSaveSucursalEvento, spSaveTramite, spSaveUsuario, spSaveWhatsAppConversation, spSaveWhatsAppMessage, spSaveWhatsAppUser, spSearchCostoForChat, spSearchEmprendimientosFeed, spSearchFeed, spSearchOficinas, spSearchOficinasByTramite, spSearchOficinasForChat, spSearchRequisitosForChat, spSearchTramites, spSearchTramitesForChat, spValidarCiudadanoCodigo

### Todas las Tablas y Columnas Reales de `[SCIA]`:
- `SCIA.ApiCallLogs`: iIdApiCallLog (int PK/IDENTITY), vchEndpoint (varchar(255)), vchRequestMethod (varchar(10)), dtRequestTimestamp (datetime), nvchRequestBody (nvarchar(MAX) NULL), dtResponseTimestamp (datetime), nvchResponseBody (nvarchar(MAX) NULL), bIsSuccess (bit), iDurationMs (int), vchHost (varchar(255) NULL)
- `SCIA.BuzonCiudadano`: iIdReporte (int PK/IDENTITY), nvchNombreCiudadano (nvarchar(150)), nvchEmail (nvarchar(150) NULL), nvchTelefono (nvarchar(50) NULL), nvchCategoria (nvarchar(100)), nvchDescripcion (nvarchar(MAX)), dtFechaReporte (datetime), nvchThreadId (nvarchar(100) NULL)
- `SCIA.CatalogoEmpresa`: iIdCatalogoEmpresa (int PK/IDENTITY), vchNombre (varchar(100)), vchIconoUrl (varchar(255) NULL)
- `SCIA.Catalogos`: Id_Catalogo (int PK/IDENTITY), Id_Grupo (int), Descripcion (nvarchar(250)), Valor (nvarchar(50) NULL)
- `SCIA.CategoriaCatalogo`: iIdCategoriaCat (int PK/IDENTITY), iIdEmpresa (int NULL), vchNombre (varchar(100) NULL), iOrdenAparicion (int NULL)
- `SCIA.CategoriaEvento`: iIdCategoriaEvento (int PK/IDENTITY), vchNombre (nvarchar(100)), vchIconoUrl (nvarchar(500) NULL)
- `SCIA.CategoriaNoticia`: iIdCategoria (int PK/IDENTITY), vchNombre (varchar(100)), vchColorHex (varchar(20) NULL), bActivo (bit)
- `SCIA.Chat`: iIdChat (int PK/IDENTITY), dtFechaCreacion (datetime), nvchNombre (nvarchar(100)), bActivo (bit), nvchThreadId (nvarchar(100)), iIdProyecto (int)
- `SCIA.Ciudadano`: iIdCiudadano (int PK/IDENTITY), vchAlias (nvarchar(80)), vchTelefono (varchar(20) NULL), vchPassword (varchar(500) NULL), dtFechaCreacion (datetime), bActivo (bit), vchEmail (varchar(150) NULL), vchProveedorAuth (varchar(50)), vchIdProveedor (varchar(250) NULL), vchAvatarUrl (varchar(500) NULL), bCuentaVerificada (bit), dtUltimoLogin (datetime NULL)
- `SCIA.CiudadanoVerificacion`: iIdCiudadanoVerificacion (int PK/IDENTITY), vchTelefono (char(10)), vchCodigoHash (varchar(500)), dtFechaCreacion (datetime), dtExpiracion (datetime), iIntentos (int), bValidado (bit)
- `SCIA.ConfiguracionVisual`: iIdConfiguracion (int PK/IDENTITY), iIdEmpresa (int NULL), iIdPlantillaBase (int NULL), vchColorFondoBody (varchar(7) NULL), vchColorTextoPrincipal (varchar(7) NULL), vchColorTitulos (varchar(7) NULL), vchColorBotones (varchar(7) NULL), vchColorMargenFotos (varchar(7) NULL), vchTipografiaTitulos (varchar(50) NULL), vchTipografiaCuerpo (varchar(50) NULL), vchEstiloBordes (varchar(20) NULL)
- `SCIA.Documento`: iIdDocumento (int PK/IDENTITY), iIdTramite (int), vchNombre (varchar(250)), vchUrl (varchar(500) NULL), bActivo (bit)
- `SCIA.Empresa`: iIdEmpresa (int PK/IDENTITY), iIdCatalogoEmpresa (int NULL), vchNombreComercial (varchar(150)), vchSlogan (varchar(200) NULL), vchLogoUrl (varchar(255) NULL), nvchDescripcion (nvarchar(MAX) NULL), nvchMision (nvarchar(MAX) NULL), nvchVision (nvarchar(MAX) NULL), nvchHistoria (nvarchar(MAX) NULL), vchTelefono (varchar(20) NULL), vchCorreo (varchar(100) NULL), bEstatus (bit), dtFechaRegistro (datetime), iIdPropietario (int NULL)
- `SCIA.EmpresaRedSocial`: iIdRedSocial (int PK/IDENTITY), iIdEmpresa (int NULL), vchPlataforma (varchar(50)), vchUrl (varchar(500)), bActivo (bit)
- `SCIA.EmpresaUbicacion`: iIdUbicacion (int PK/IDENTITY), iIdEmpresa (int NULL), vchAlias (varchar(100) NULL), vchDireccion (varchar(255) NULL), flLatitud (float NULL), flLongitud (float NULL), bActivo (bit)
- `SCIA.Eventos`: iIdEvento (int PK/IDENTITY), iIdCategoriaEvento (int NULL), vchNombre (nvarchar(200)), nvchDescripcion (nvarchar(MAX) NULL), dtFechaInicio (datetime), dtFechaFin (datetime NULL), vchLugar (nvarchar(200) NULL), vchDireccion (nvarchar(500) NULL), flLatitud (float NULL), flLongitud (float NULL), vchImagenPortada (nvarchar(500) NULL), vchCostoTexto (nvarchar(100) NULL), vchOrganizador (nvarchar(200) NULL), vchTelefono (nvarchar(20) NULL), vchCorreo (nvarchar(200) NULL), vchUrlOficial (nvarchar(500) NULL), bDestacado (bit), bEstatus (bit), dtFechaRegistro (datetime)
- `SCIA.EventosSucursales`: iIdSucursalEvento (int PK/IDENTITY), iIdEvento (int), vchNombre (nvarchar(200)), vchDireccion (nvarchar(500) NULL), flLatitud (float NULL), flLongitud (float NULL), vchTelefono (nvarchar(20) NULL), vchContacto (nvarchar(200) NULL), vchHorario (nvarchar(200) NULL), vchNotas (nvarchar(500) NULL), bActivo (bit), dtFechaRegistro (datetime)
- `SCIA.Grupos`: Id_Grupo (int PK/IDENTITY), Nombre (nvarchar(250)), Alias (nvarchar(100))
- `SCIA.ImagenesRegistro`: iIdImagen (int PK/IDENTITY), vchTablaOrigen (nvarchar(100)), iIdRegistro (int), vchUrlImagen (nvarchar(500)), vchDescripcion (nvarchar(200) NULL), iOrden (int), bActivo (bit), dtFechaRegistro (datetime)
- `SCIA.InformacionLocal`: iIdInformacionLocal (int PK/IDENTITY), nvchCategoria (nvarchar(100)), nvchTitulo (nvarchar(255)), nvchPalabrasClave (nvarchar(500) NULL), nvchDescripcionCorta (nvarchar(1000)), nvchContenidoDetallado (nvarchar(MAX) NULL), nvchUbicacion_LatLong (nvarchar(100) NULL), dtFechaCreacion (datetime), bActivo (bit)
- `SCIA.MemesCreados`: iIdMeme (int PK/IDENTITY), vchPlantillaId (varchar(80)), nvchPlantillaNombre (nvarchar(120)), vchPlantillaUrl (nvarchar(600)), nvchIdea (nvarchar(500)), vchResultadoUrl (nvarchar(1000)), iIdUsuario (int NULL), bDescartado (bit), dtCreacion (datetime2), dtFechaLocal (date)
- `SCIA.Mensaje`: iIdMensaje (int PK/IDENTITY), iIdChat (int), iIdFase (int), iOrden (int), nvchRol (varchar(100)), nvchContenido (nvarchar(MAX)), dtFecha (datetime)
- `SCIA.NoticiaFila`: iIdFila (int PK/IDENTITY), iIdNoticia (int), iOrden (int)
- `SCIA.NoticiaMetadato`: iIdMetadato (int PK/IDENTITY), iIdNoticia (int), iIdTipoDato (int), vchTitulo (varchar(100)), nvchValor (nvarchar(MAX)), iOrden (int), iAncho (int NULL), vchAlineacion (varchar(50) NULL), vchAlto (varchar(50) NULL), iIdFila (int NULL), nvchConfiguracion (nvarchar(MAX) NULL)
- `SCIA.Noticias`: iIdNoticia (int PK/IDENTITY), vchTitulo (nvarchar(350)), vchTituloEn (nvarchar(350) NULL), nvchContenido (nvarchar(MAX)), nvchContenidoEn (nvarchar(MAX) NULL), vchImagenPortada (varchar(1000) NULL), dtFechaPublicacion (datetime), bActivo (bit), iIdCategoria (int NULL), iIdEmpresa (int NULL), bEsPromocionada (bit), dtFechaInicioPromocion (datetime NULL), dtFechaFinPromocion (datetime NULL), iIdPlantillaEspecial (int NULL), bPushEnviado (bit)
- `SCIA.Noticias_Imagenes`: iIdNoticiaImagen (int PK/IDENTITY), iIdNoticia (int), vchUrlImagen (varchar(500))
- `SCIA.Oficina`: iIdOficina (int PK/IDENTITY), vchNombre (varchar(250)), vchDireccion (varchar(500) NULL), vchTelefono (varchar(50) NULL), vchEmail (varchar(150) NULL), vchHorario (nvarchar(250) NULL), flLatitud (float NULL), flLongitud (float NULL), vchNotas (nvarchar(MAX) NULL), bActivo (bit), dtFechaCreacion (datetime), vchUrlDireccion (nvarchar(255) NULL)
- `SCIA.OficinaTramite`: iIdOficinaTramite (int PK/IDENTITY), iIdOficina (int), iIdTramite (int), vchObservacion (nvarchar(500) NULL), bActivo (bit), dtFechaCreacion (datetime)
- `SCIA.Opinion`: iIdOpinion (int PK/IDENTITY), vchTipoEntidad (varchar(20)), iIdEntidad (int), iIdCiudadano (int), iIdOpinionPadre (int NULL), nvchTexto (nvarchar(1000)), dtFechaCreacion (datetime), bActivo (bit)
- `SCIA.PageVisits`: iIdPageVisit (int PK/IDENTITY), vchPageUrl (nvarchar(500)), vchPageName (nvarchar(200)), vchIpAddress (nvarchar(50)), vchUserAgent (nvarchar(500)), vchReferrer (nvarchar(500)), vchBrowser (nvarchar(100)), vchOperatingSystem (nvarchar(100)), vchDeviceType (nvarchar(50)), bIsUniqueVisitor (bit), dtVisitDate (datetime), dtCreatedAt (datetime), vchVisitorId (nvarchar(64))
- `SCIA.Parametros`: iIdParametro (int PK/IDENTITY), iIdParametroPadre (int NULL), nvchAlias (nvarchar(200) NULL), nvchNombre (nvarchar(200)), nvchNombreEN (nvarchar(200)), nvchDescripcion (nvarchar(1000) NULL), nvchDescripcionEN (nvarchar(1000) NULL), iSecuencia (int), bTieneValores (bit), nvchValor1 (nvarchar(MAX) NULL), nvchValor2 (nvarchar(MAX) NULL), bHabilitado (bit)
- `SCIA.ProductoServicio`: iIdProducto (int PK/IDENTITY), iIdCategoriaCat (int NULL), vchNombre (varchar(150) NULL), nvchDescripcionCorta (nvarchar(500) NULL), mPrecio (money), vchImagenUrl (varchar(255) NULL), bAplicaDescuento (bit NULL), mPrecioDescuento (money NULL), bEstatus (bit)
- `SCIA.Propietario`: iIdPropietario (int PK/IDENTITY), vchNombre (varchar(150)), vchCorreo (varchar(150)), vchTelefono (varchar(20)), dtFechaCreacion (datetime), bActivo (bit)
- `SCIA.PublicacionCiudadano`: iIdPublicacion (int PK/IDENTITY), iIdCiudadano (int), nvchTitulo (nvarchar(200) NULL), nvchContenidoTexto (nvarchar(MAX)), vchCategoriaPublicacion (varchar(50)), dtFechaCreacion (datetime), dtFechaActualizacion (datetime NULL), bActiva (bit), bAprobada (bit)
- `SCIA.PublicacionesRegistro`: iIdPublicacionRegistro (int PK/IDENTITY), vchTipo (varchar(20)), iIdReferencia (int), vchTitulo (nvarchar(300)), vchCanal (varchar(30)), vchOrigen (varchar(20)), bExitoso (bit), vchResultado (nvarchar(500) NULL), nvchMensaje (nvarchar(MAX) NULL), vchImagenUrl (nvarchar(1000) NULL), dtPublicacion (datetime2), dtFechaLocal (date)
- `SCIA.Requisito`: iIdRequisito (int PK/IDENTITY), iIdTramite (int), vchNombre (varchar(250)), nvchDetalle (nvarchar(1000) NULL), bObligatorio (bit), bActivo (bit)
- `SCIA.Rol`: iIdRol (int PK/IDENTITY), vchNombre (varchar(50)), bActivo (bit)
- `SCIA.Tramite`: iIdTramite (int PK/IDENTITY), vchNombre (varchar(250)), nvchDescripcion (nvarchar(MAX)), iIdCategoria (int), bModalidadEnLinea (bit), mCosto (money), iIdOficina (int NULL), dtFechaCreacion (datetime), dtFechaActualizacion (datetime NULL), bActivo (bit), vchNombreEn (varchar(250) NULL), nvchDescripcionEn (nvarchar(MAX) NULL), bPrecioCalculado (bit)
- `SCIA.TramitePaso`: iIdTramitePaso (int PK/IDENTITY), iIdTramite (int), iOrden (smallint), nvchDescripcion (nvarchar(1000)), bActivo (bit)
- `SCIA.Usuario`: iIdUsuario (int PK/IDENTITY), iIdRol (int), vchNombre (varchar(100)), vchEmail (varchar(150)), vchPassword (varchar(500)), dtFechaCreacion (datetime), bActivo (bit), vchUserName (varchar(100))
- `SCIA.WhatsAppConversation`: iIdConversation (int PK/IDENTITY), iIdWhatsAppUser (int), dtStartTime (datetime), dtEndTime (datetime NULL), iMessageCount (int), nvchStatus (nvarchar(20))
- `SCIA.WhatsAppMessage`: iIdWhatsAppMessage (int PK/IDENTITY), iIdConversation (int), nvchWhatsAppMessageId (nvarchar(100)), nvchDirection (nvarchar(10)), nvchMessageType (nvarchar(20)), nvchContent (nvarchar(MAX)), dtTimestamp (datetime)
- `SCIA.WhatsAppUser`: iIdWhatsAppUser (int PK/IDENTITY), nvchPhoneNumber (nvarchar(20)), nvchName (nvarchar(200)), dtFirstContact (datetime), dtLastContact (datetime), iTotalMessages (int), bActive (bit)

### Relaciones Foreign Key Actuales en `[SCIA]`:
- `Catalogos.Id_Grupo` -> `Grupos.Id_Grupo` (`FK_Catalogos_Grupos`)
- `CategoriaCatalogo.iIdEmpresa` -> `Empresa.iIdEmpresa` (`FK__Categoria__iIdEm__604834B3`)
- `ConfiguracionVisual.iIdEmpresa` -> `Empresa.iIdEmpresa` (`FK__Configura__iIdEm__5D6BC808`)
- `Documento.iIdTramite` -> `Tramite.iIdTramite` (`FK_Documento_Tramite`)
- `Empresa.iIdCatalogoEmpresa` -> `CatalogoEmpresa.iIdCatalogoEmpresa` (`FK__Empresa__iIdCata__52EE3995`)
- `Empresa.iIdPropietario` -> `Propietario.iIdPropietario` (`FK_Empresa_Propietario`)
- `EmpresaRedSocial.iIdEmpresa` -> `Empresa.iIdEmpresa` (`FK__EmpresaRe__iIdEm__57B2EEB2`)
- `EmpresaUbicacion.iIdEmpresa` -> `Empresa.iIdEmpresa` (`FK__EmpresaUb__iIdEm__5A8F5B5D`)
- `Eventos.iIdCategoriaEvento` -> `CategoriaEvento.iIdCategoriaEvento` (`FK_Eventos_CategoriaEvento`)
- `EventosSucursales.iIdEvento` -> `Eventos.iIdEvento` (`FK_EventosSucursales_Eventos`)
- `Mensaje.iIdChat` -> `Chat.iIdChat` (`FK_Mensaje_Chat`)
- `NoticiaFila.iIdNoticia` -> `Noticias.iIdNoticia` (`FK_NoticiaFila_Noticia`)
- `NoticiaMetadato.iIdTipoDato` -> `Catalogos.Id_Catalogo` (`FK_NoticiaMetadato_Catalogos`)
- `NoticiaMetadato.iIdFila` -> `NoticiaFila.iIdFila` (`FK_NoticiaMetadato_NoticiaFila`)
- `NoticiaMetadato.iIdNoticia` -> `Noticias.iIdNoticia` (`FK_NoticiaMetadato_Noticias`)
- `Noticias.iIdEmpresa` -> `Empresa.iIdEmpresa` (`FK__Noticias__iIdEmp__67E9567B`)
- `Noticias.iIdCategoria` -> `CategoriaNoticia.iIdCategoria` (`FK_Noticias_CategoriaNoticia`)
- `Noticias_Imagenes.iIdNoticia` -> `Noticias.iIdNoticia` (`FK__Noticias___iIdNo__349EBC9F`)
- `Noticias_Imagenes.iIdNoticia` -> `Noticias.iIdNoticia` (`FK__Noticias___iIdNo__7484378A`)
- `OficinaTramite.iIdOficina` -> `Oficina.iIdOficina` (`FK_OficinaTramite_Oficina`)
- `OficinaTramite.iIdTramite` -> `Tramite.iIdTramite` (`FK_OficinaTramite_Tramite`)
- `Opinion.iIdCiudadano` -> `Ciudadano.iIdCiudadano` (`FK_Opinion_Ciudadano`)
- `Opinion.iIdOpinionPadre` -> `Opinion.iIdOpinion` (`FK_Opinion_Padre`)
- `ProductoServicio.iIdCategoriaCat` -> `CategoriaCatalogo.iIdCategoriaCat` (`FK__ProductoS__iIdCa__6324A15E`)
- `PublicacionCiudadano.iIdCiudadano` -> `Ciudadano.iIdCiudadano` (`FK_PublicacionCiudadano_Ciudadano`)
- `Requisito.iIdTramite` -> `Tramite.iIdTramite` (`FK_Requisito_Tramite`)
- `TramitePaso.iIdTramite` -> `Tramite.iIdTramite` (`FK_TramitePaso_Tramite`)
- `Usuario.iIdRol` -> `Rol.iIdRol` (`FK_Usuario_Rol`)

### Extracto de Stored Procedures Relevantes (Solo Lectura):
#### `SCIA.spGetMisPublicacionesCiudadano`
```sql
-- ==========================================================================================
-- 4. SP: [SCIA].[spGetMisPublicacionesCiudadano]
-- Para el panel del ciudadano en /unete consultando imágenes desde [SCIA].[ImagenesRegistro]
-- ==========================================================================================
CREATE   PROCEDURE [SCIA].[spGetMisPublicacionesCiudadano]
    @iIdCiudadano INT,
    @iPage INT = 1,
    @iPageSize INT = 20
AS
BEGIN
    SET NOCOUNT ON;

    IF @iPage < 1 SET @iPage = 1;
    IF @iPageSize < 1 SET @iPageSize = 20;

    ;WITH MisPubs AS (
        SELECT 
            p.[iIdPublicacion],
            p.[iIdCiudadano],
            ISNULL(c.[vchAlias], 'Yo') AS [vchAliasCiudadano],
            c.[vchAvatarUrl] AS [vchAvatarCiudadano],
            ISNULL(c.[bCuentaVerificada], 0) AS [bCiudadanoVerificado],
            p.[nvchTitulo],
            p.[nvchContenidoTexto],
            p.[vchCategoriaPublicacion],
            p.[dtFechaCreacion],
            p.[bActiva],
            (
                SELECT COUNT(1) 
                FROM [SCIA].[Opinion] o 
                WHERE o.[vchTipoEntidad] = 'PUBLICACION' 
                  AND o.[iIdEntidad] = p.[iIdPublicacion] 
                  AND o.[bActivo] = 1
            ) AS [iTotalComentarios],
            (
                SELECT [vchUrlImagen] AS [nvchUrlImagen]
                FROM [SCIA].[ImagenesRegistro] img 
                WHERE img.[vchTablaOrige
-- [recortado para contexto]
```
#### `SCIA.spGetPublicacionesCiudadano`
```sql
-- ==========================================================================================
-- 3. SP: [SCIA].[spGetPublicacionesCiudadano]
-- Para el feed de la comunidad consultando imágenes desde [SCIA].[ImagenesRegistro]
-- ==========================================================================================
CREATE   PROCEDURE [SCIA].[spGetPublicacionesCiudadano]
    @iPage INT = 1,
    @iPageSize INT = 10,
    @vchCategoria VARCHAR(50) = NULL,
    @nvchBusqueda NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @iPage < 1 SET @iPage = 1;
    IF @iPageSize < 1 SET @iPageSize = 10;
    SET @vchCategoria = LTRIM(RTRIM(@vchCategoria));
    SET @nvchBusqueda = LTRIM(RTRIM(@nvchBusqueda));

    ;WITH PublicacionesFiltradas AS (
        SELECT 
            p.[iIdPublicacion],
            p.[iIdCiudadano],
            ISNULL(c.[vchAlias], 'Ciudadano') AS [vchAliasCiudadano],
            c.[vchAvatarUrl] AS [vchAvatarCiudadano],
            ISNULL(c.[bCuentaVerificada], 0) AS [bCiudadanoVerificado],
            p.[nvchTitulo],
            p.[nvchContenidoTexto],
            p.[vchCategoriaPublicacion],
            p.[dtFechaCreacion],
            p.[bActiva],
            (
                SELECT COUNT(1) 
                FROM [SCIA].[Opinion] o 
                WHERE o.[vchTipoEntidad] = 'PUBLICACION' 
                  AND o.[iIdEntidad] = p.[iIdPublicacion] 
                  AND o.[bActivo] = 1
            ) AS [iTotalComentario
-- [recortado para contexto]
```
#### `SCIA.spGetPublicacionesRegistro`
```sql
CREATE   PROCEDURE [SCIA].[spGetPublicacionesRegistro]
(
    @vchTipo   VARCHAR(20) = NULL,    -- NOTICIA | EMPRENDIMIENTO | NULL = todos
    @bExitoso  BIT         = NULL,    -- NULL = exitosas y fallidas
    @dtDesde   DATE        = NULL,    -- dia local (Mexico), inclusive
    @dtHasta   DATE        = NULL,    -- dia local (Mexico), inclusive
    @iTop      INT         = 200
)
AS
/*
** Proposito: Consulta el registro de publicaciones, las mas recientes primero.
*/
BEGIN
    SET NOCOUNT ON;

    IF @iTop IS NULL OR @iTop < 1 SET @iTop = 200;
    IF @iTop > 5000 SET @iTop = 5000;
    SET @vchTipo = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@vchTipo, '')))), '');

    SELECT TOP (@iTop)
        CAST(1 AS BIT) AS bResult,
        CAST('' AS VARCHAR(500)) AS vchMessage,
        r.iIdPublicacionRegistro,
        r.vchTipo,
        r.iIdReferencia,
        r.vchTitulo,
        r.vchCanal,
        r.vchOrigen,
        r.bExitoso,
        r.vchResultado,
        r.nvchMensaje,
        r.vchImagenUrl,
        r.dtPublicacion,
        r.dtFechaLocal
    FROM [SCIA].[PublicacionesRegistro] r
    WHERE (@vchTipo IS NULL OR r.vchTipo = @vchTipo)
      AND (@bExitoso IS NULL OR r.bExitoso = @bExitoso)
      AND (@dtDesde IS NULL OR r.dtFechaLocal >= @dtDesde)
      AND (@dtHasta IS NULL OR r.dtFechaLocal <= @dtHasta)
    ORDER BY r.dtPublicacion DESC, r.iIdPublicacionRegistro DESC;
END;
```
#### `SCIA.spDeletePublicacionCiudadano`
```sql
-- ==========================================================================================
-- 5. SP: [SCIA].[spDeletePublicacionCiudadano]
-- Baja lógica de la publicación y sus imágenes en [SCIA].[ImagenesRegistro]
-- ==========================================================================================
CREATE   PROCEDURE [SCIA].[spDeletePublicacionCiudadano]
    @iIdPublicacion INT,
    @iIdCiudadano INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM [SCIA].[PublicacionCiudadano] WHERE [iIdPublicacion] = @iIdPublicacion AND [iIdCiudadano] = @iIdCiudadano)
        BEGIN
            SELECT 0 AS bResult, 'Publicación no encontrada o sin permisos para eliminarla.' AS vchMessage;
            RETURN;
        END

        UPDATE [SCIA].[PublicacionCiudadano]
        SET [bActiva] = 0,
            [dtFechaActualizacion] = GETDATE()
        WHERE [iIdPublicacion] = @iIdPublicacion AND [iIdCiudadano] = @iIdCiudadano;

        UPDATE [SCIA].[ImagenesRegistro]
        SET [bActivo] = 0
        WHERE [vchTablaOrigen] = 'PublicacionCiudadano' AND [iIdRegistro] = @iIdPublicacion;

        SELECT 1 AS bResult, 'Publicación eliminada correctamente.' AS vchMessage;
    END TRY
    BEGIN CATCH
        SELECT 0 AS bResult, ERROR_MESSAGE() AS vchMessage;
    END CATCH
END
```
#### `SCIA.spGetEmprendimientosFeed`
```sql
/* ========== SCIA.spGetEmprendimientosFeed ========== */
CREATE   PROCEDURE [SCIA].[spGetEmprendimientosFeed]
(
    @iPage INT = 1,
    @iPageSize INT = 10,
    @vchSessionSeed VARCHAR(64) = NULL
)
AS
/*
** Propósito: Feed mixto Emprendimientos + Productos.
** Mezcla intercalada: 1 E → 3 P → 2 E → 3 P (se repite).
** Dentro de cada tipo el orden es aleatorio y estable por @vchSessionSeed.
*/
BEGIN
    SET NOCOUNT ON;

    IF @iPage IS NULL OR @iPage < 1 SET @iPage = 1;
    IF @iPageSize IS NULL OR @iPageSize < 1 SET @iPageSize = 10;
    IF @iPageSize > 50 SET @iPageSize = 50;

    DECLARE @Offset INT = (@iPage - 1) * @iPageSize;
    DECLARE @Seed VARCHAR(64) = ISNULL(LTRIM(RTRIM(@vchSessionSeed)), '');

    IF @Seed = ''
        SET @Seed = CONVERT(VARCHAR(64), NEWID());

    CREATE TABLE #Result
    (
        bResult BIT DEFAULT(1),
        vchMessage VARCHAR(500) DEFAULT(''),
        vchTipoEntidad VARCHAR(20) DEFAULT(''),
        iIdEntidad INT DEFAULT(-1),
        iIdEmpresa INT DEFAULT(-1),
        vchTitulo NVARCHAR(300) DEFAULT(''),
        nvchDescripcion NVARCHAR(1000) DEFAULT(''),
        vchImagenUrl NVARCHAR(500) DEFAULT(''),
        vchNombreEmpresa NVARCHAR(300) DEFAULT(''),
        mPrecio MONEY DEFAULT(0),
        bAplicaDescuento BIT DEFAULT(0),
        mPrecioDescuento MONEY DEFAULT(0),
        iTotalRegistros INT DEFAULT(0)
    );

    BEGIN TRY
        ;WITH FeedUnion AS
        (
            SELECT
         
-- [recortado para contexto]
```
#### `SCIA.spGetImagenesRegistro`
```sql
CREATE PROCEDURE [SCIA].[spGetImagenesRegistro]
(
    @vchTablaOrigen NVARCHAR(100),
    @iIdRegistro INT
)
AS
/*
** Creador:      SantiagoConectaIA
** Propósito:    Obtener imágenes activas de una tabla y registro específico (genérico).
** Última fecha: 2026-07-02
*/
BEGIN
    SET NOCOUNT ON;

    CREATE TABLE #Result
    (
        bResult BIT DEFAULT (1),
        vchMessage VARCHAR(500) DEFAULT (''),
        iIdImagen INT DEFAULT (-1),
        vchTablaOrigen NVARCHAR(100) DEFAULT (''),
        iIdRegistro INT DEFAULT (-1),
        vchUrlImagen NVARCHAR(500) DEFAULT (''),
        vchDescripcion NVARCHAR(200) DEFAULT (''),
        iOrden INT DEFAULT (0)
    );

    BEGIN TRY
        INSERT INTO #Result
        (
            iIdImagen, vchTablaOrigen, iIdRegistro,
            vchUrlImagen, vchDescripcion, iOrden
        )
        SELECT
            IR.iIdImagen, IR.vchTablaOrigen, IR.iIdRegistro,
            IR.vchUrlImagen, ISNULL(IR.vchDescripcion, ''), IR.iOrden
        FROM
            SCIA.ImagenesRegistro IR WITH(NOLOCK)
        WHERE
            IR.vchTablaOrigen = @vchTablaOrigen
            AND IR.iIdRegistro = @iIdRegistro
            AND IR.bActivo = 1
        ORDER BY
            IR.iOrden;

        IF NOT EXISTS (SELECT 1 FROM #Result WHERE iIdImagen > 0)
        BEGIN
            INSERT INTO #Result (bResult, vchMessage)
            VALUES (0, 'No se encontraron imágenes.');
        END
    END TRY
    BEGIN CATCH
-- [recortado para contexto]
```
#### `SCIA.spGetNoticiaMetadatos`
```sql
CREATE PROCEDURE [SCIA].[spGetNoticiaMetadatos]
    @bActivo BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT 
        CAST(1 AS BIT) AS bResult,
        CAST('' AS VARCHAR(255)) AS vchMessage,
        m.iIdMetadato,
        m.iIdNoticia,
        m.iIdFila,
        f.iOrden AS iFilaOrden,
        m.iIdTipoDato,
        m.vchTitulo,
        m.nvchValor,
        m.iOrden AS iMetadatoOrden,
        m.iAncho,
        m.vchAlineacion,
        m.vchAlto,
        m.nvchConfiguracion
    FROM NoticiaMetadato m
    INNER JOIN NoticiaFila f ON m.iIdFila = f.iIdFila
    INNER JOIN Noticias n ON m.iIdNoticia = n.iIdNoticia
    WHERE (@bActivo IS NULL OR n.bActivo = @bActivo)
    ORDER BY m.iIdNoticia, f.iOrden, m.iOrden;
END;
```
#### `SCIA.spGetNoticias`
```sql
CREATE   PROCEDURE [SCIA].[spGetNoticias]
    @bActivo BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT 
        CAST(1 AS BIT) AS bResult,
        'Ok' AS vchMessage,
        n.iIdNoticia,
        n.vchTitulo,
        n.vchTituloEn,
        n.nvchContenido,
        n.nvchContenidoEn,
        n.vchImagenPortada,
        n.dtFechaPublicacion,
        n.bActivo,
        ni.iIdNoticiaImagen,
        ni.vchUrlImagen
    FROM [SCIA].[Noticias] n
    LEFT JOIN [SCIA].[Noticias_Imagenes] ni ON n.iIdNoticia = ni.iIdNoticia
    WHERE (@bActivo IS NULL OR n.bActivo = @bActivo)
    ORDER BY n.dtFechaPublicacion DESC;
END;
```

## 3. Reglas y Estructura Real del Repositorio

- Estratega IA: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-estratega-ia.md`
- Skill Plan Maestro: `D:\Proyectos\agentes\plugins\ecosistema-engrama\skills\plan-maestro-engrama\SKILL.md`
- Agente especialista: `D:\Proyectos\agentes\plugins\ecosistema-engrama\agents\agente-santiagoia.md`
- Molde PlantillaPWA/TemplatePWA: `D:\Proyectos\PlantillaPWA\AGENTS.md`

- Raíz del repositorio: `D:\Proyectos\SANTIAGOIA`
- Carpeta raíz: `BaseDatos`
- Carpeta raíz: `docs`
- Carpeta raíz: `Metodologia`
- Carpeta raíz: `SantiagoConectaIA`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.Test\SantiagoConectaIA.Test.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.Share\SantiagoConectaIA.Share.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.PWA\SantiagoConectaIA.PWA.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaIA.API\SantiagoConectaIA.API.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConectaFront\SantiagoConectaFront.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConecta.SharedUI\SantiagoConecta.SharedUI.csproj`
- Proyecto .NET: `SantiagoConectaIA\SantiagoConecta.Mobile\SantiagoConecta.Mobile.csproj`
- Objetos .Share: `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\DateTimeExtensions.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\EmprendimientoTextoBuilder.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\PromptsImagen.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\Utilities\TextoPublicacion.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostGetWhatsAppDailyStats.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostGetWhatsAppUsers.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostSaveWhatsAppConversation.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostSaveWhatsAppMessage.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\PostSaveWhatsAppUser.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\WhatsAppModule\WhatsAppConfig.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\TramitesModule\PostGetRequisitosPorTramite.cs`, `SantiagoConectaIA\SantiagoConectaIA.Share\PostModels\TramitesModule\PostGetTramiteDetalle.cs`
- Páginas / Módulos PWA: `SantiagoConectaIA\SantiagoConectaIA.PWA\App.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\_Imports.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\EmptyLayout.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\MainLayout.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\RedirectToLogin.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Workspace\ToolbarSuperior.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\ConfirmationDialog.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\Loading.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\ModalMenuHub.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Shared\Common\TextAlert.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\Counter.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\FetchData.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\Index.razor`, `SantiagoConectaIA\SantiagoConectaIA.PWA\Pages\Login.razor`
- Controladores API: `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\AnalyticsController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\AuthController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\AzureBlobController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\BuzonCiudadanoController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\CardsNavidadController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\CatalogosController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\ChatController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\CiudadanoController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\EmprendimientosFeedController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\EmpresasController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\EventosController.cs`, `SantiagoConectaIA\SantiagoConectaIA.API\Controllers\FeedController.cs`
- Dominio / Repositorios: `SantiagoConectaIA\SantiagoConectaIA.Test\Oficinas\OficinasDomainTests.cs`, `SantiagoConectaIA\SantiagoConectaIA.Test\CardsNavidad\CardsNavidadDomainTests.cs`
- Scripts SQL: `SantiagoConectaIA\SQL_AddBPrecioCalculado.sql`, `SantiagoConectaIA\SQL_PageVisits.sql`, `SantiagoConectaIA\SQL_RestoreFase.sql`, `SantiagoConectaIA\Scripts\SQL_Auth_Engrama.sql`, `SantiagoConectaIA\Scripts\SQL_CreateInformacionLocal.sql`, `SantiagoConectaIA\Scripts\SQL_Engrama_spGetInformacionLocal.sql`, `SantiagoConectaIA\Scripts\SQL_InsertInformacionLocal.sql`, `SantiagoConectaIA\Scripts\SQL_SocialAuth_Ciudadano.sql`
