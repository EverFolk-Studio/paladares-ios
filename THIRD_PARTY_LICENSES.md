# Licencias de terceros — Paladares

**Última actualización:** 29 de diciembre de 2026

Este documento recoge las dependencias externas, la licencia del código propio y la titularidad de los activos gráficos y marcas de **Paladares** (`es.everfolkstudio.paladares`).

## 1. Dependencias externas de terceros

**Paladares no utiliza dependencias externas de terceros.**

- No hay paquetes Swift gestionados con Swift Package Manager: el proyecto no contiene `Package.resolved` ni referencias a `XCRemoteSwiftPackageReference` en `Paladares.xcodeproj`.
- No hay dependencias de JavaScript/npm: no existen `package.json`, `package-lock.json` ni carpetas `node_modules` en la aplicación.
- Los únicos componentes de software utilizados son **frameworks nativos de Apple** incluidos en iOS y en el SDK de Xcode, entre ellos:
  - SwiftUI
  - SwiftData
  - MapKit
  - CoreLocation
  - CoreSpotlight
  - WidgetKit
  - StoreKit
  - AuthenticationServices
  - Charts
  - MetricKit

  El uso de estos frameworks se rige por los términos del Apple Developer Program y las licencias de software de Apple, no por licencias de código abierto de terceros.

Los servicios opcionales en la nube (iCloud/CloudKit, Apple Maps, Sign in with Apple y StoreKit 2 de Apple; Cloudflare Workers/D1; y los proveedores OAuth de Google y GitHub) son servicios prestados por sus respectivos titulares conforme a sus propios términos, y no constituyen dependencias de código incluidas en la app.

## 2. Licencia del código propio

El código fuente de Paladares es propiedad de **EverFolk Studio** y se distribuye bajo la **Licencia MIT**. El texto completo de la licencia se encuentra en el archivo [`LICENSE`](LICENSE) de la raíz del repositorio.

## 3. Activos gráficos y propiedad intelectual

Salvo que se indique lo contrario, todos los activos gráficos y creativos de Paladares son obra original de **EverFolk Studio** y se reservan todos los derechos:

- **AppIcon** (`Paladares/App/Assets.xcassets/AppIcon.appiconset/`).
- **Banner promocional** (`assets/banner.png`).
- **Recursos del sitio web** (`Docs/assets/`, incluidos `banner.png`, `icon.png`, `styles.css` y `app.js`).
- **Capturas de pantalla** (`Docs/screenshots/` y cualquier captura publicada en la App Store), creadas por EverFolk Studio a partir de la propia aplicación.

La Licencia MIT del código fuente no concede derechos de uso sobre estos activos gráficos, logotipos, nombre comercial ni identidad visual de Paladares o EverFolk Studio, que quedan reservados conforme a la legislación de propiedad intelectual aplicable.

## 4. Marcas y botones oficiales de inicio de sesión

Paladares muestra botones oficiales de inicio de sesión de terceros únicamente como función opcional de autenticación:

- **Sign in with Apple** y el logotipo de Apple son marcas comerciales de **Apple Inc.**, usadas conforme a las *Sign in with Apple Human Interface Guidelines*.
- **Google** y el logotipo de Google son marcas comerciales de **Google LLC**, usadas conforme a las *Google Sign-In Branding Guidelines*.
- **GitHub** y el logotipo de GitHub son marcas comerciales de **GitHub, Inc.**, usadas conforme a las *GitHub Logos and Usage*.

Dichas marcas y logotipos pertenecen a sus respectivos propietarios y se muestran exclusivamente para identificar el proveedor de inicio de sesión correspondiente. Su uso no implica patrocinio ni respaldo de Paladares o EverFolk Studio por parte de Apple, Google o GitHub.

## 5. Contacto

Para consultas sobre licencias, propiedad intelectual o notificaciones DMCA:

- **Contacto general:** [contact@everfolkstudio.es](mailto:contact@everfolkstudio.es)
- **Derechos de autor / DMCA:** [copyright@everfolkstudio.es](mailto:copyright@everfolkstudio.es)
