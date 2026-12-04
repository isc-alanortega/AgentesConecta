# 9- Frontend Multiplataforma (`SharedUI` + Web `.Client` + App Móvil `.Mobile` MAUI)

Este capítulo extiende la Metodología Engrama (`0` al `8`) para todos los sistemas que, además de su **API + PWA Administrativa (`PlantillaPWA`)**, requieren un **Portal Web de Usuario Final / Cliente y una Aplicación Móvil Nativa (Android / iOS / Windows)** compartiendo el **100% del código visual**.

> **Referencia viva en el ecosistema:** `D:\Proyectos\SANTIAGOIA\SantiagoConectaIA\` (`SantiagoConecta.SharedUI`, `SantiagoConectaFront`, `SantiagoConecta.Mobile`) y `D:\Proyectos\PlantillaPWA\FRONTEND_SHAREDUI_MAUI.md`.

---

## 1. División de Agentes: Backend/Admin vs Frontend Multiplataforma

En el ecosistema Conecta / Engrama existen dos roles complementarios al construir o evolucionar un producto:

1. **Agente Backend + PWA Administrativa**:
   - Responsable de Base de Datos (`spGet*`, `spSave*`, tipos `DT*`), `{Proyecto}.Share`, `{Proyecto}.API` y `{Proyecto}.PWA` (panel administrativo interno).
2. **Agente Frontend Multiplataforma (`agente-frontend-maui` / `agente-<slug>-front`)**:
   - Responsable de **crear desde cero** o **modificar** cualquier proyecto Frontend multiplataforma (`{Proyecto}.SharedUI` + `{Proyecto}.Client` + `{Proyecto}.Mobile`).
   - **Regla Global**: Cuando otro agente reciba la indicación de crearle un Frontend a su proyecto o modificar la experiencia cliente/móvil, debe canalizarlo con `agente-frontend-maui` siguiendo este estándar.

---

## 2. Arquitectura de la Triada Frontend

1. **`{Proyecto}.SharedUI` (`Microsoft.NET.Sdk.Razor`)**:
   - Contiene `App.cs` (marcador de ensamblado), `DependencyInjection.cs` (`Add{Proyecto}SharedUI()`), `Layout/MainLayout.razor`, `Pages/`, `Componentes/`, `Data/` (servicios HTTP hacia `[HttpPost("Post...")]`) y `wwwroot/` compartido (`_content/{Proyecto}.SharedUI/...`).
   - Referencia a `{Proyecto}.Share` para reutilizar exactamente los mismos `Objects` y `DtoModels` del API.
2. **`{Proyecto}.Client` (`Microsoft.NET.Sdk.BlazorWebAssembly`)**:
   - Host Web PWA ligero. Solo contiene `Program.cs`, `App.razor` (apuntando su `<Router>` a `typeof({Proyecto}.SharedUI.App).Assembly`) y `wwwroot/appsettings.json`.
3. **`{Proyecto}.Mobile` (`Microsoft.NET.Sdk.Razor` con `<UseMaui>true</UseMaui>`)**:
   - Host `.NET MAUI Blazor Hybrid` (`BlazorWebView`). Solo contiene `MauiProgram.cs`, `MainPage.xaml` y `Components/Routes.razor` (apuntando al mismo `typeof({Proyecto}.SharedUI.App).Assembly`).
   - En `#if ANDROID && DEBUG` apunta a `https://10.0.2.2:{PuertoApi}` y en producción a la URL pública HTTPS del API.

Con esta arquitectura, **una sola edición en `{Proyecto}.SharedUI` deja lista al instante tanto la aplicación Web como la App Móvil**.
