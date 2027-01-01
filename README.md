<div align="center">
  <img src="https://raw.githubusercontent.com/EverFolk-Studio/paladares-ios/main/assets/banner.png" alt="paladares-ios" width="100%" />
</div>

<div align="center">

<img src="Paladares/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Paladares App Icon" width="112" style="border-radius: 24px;" />

# Paladares

**Diario gastronómico privado para iPhone: recuerda cada restaurante que visitas, qué pedir y si merece la pena repetir.**

[![App Store](https://img.shields.io/badge/App_Store-Descargar-0D96F6?logo=apple&logoColor=white)](https://apps.apple.com/es/app/paladares/id6853808695)
[![iOS CI](https://github.com/EverFolk-Studio/paladares-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/EverFolk-Studio/paladares-ios/actions/workflows/ci.yml)
![Swift 6.0](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![iOS 17.0+](https://img.shields.io/badge/iOS-17.0%2B-000000?logo=apple&logoColor=white)
![SwiftData](https://img.shields.io/badge/Persistence-SwiftData-2563EB)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E.svg)](LICENSE)

[Características](#-características-principales) · [Capturas](#-capturas) · [Arquitectura](#-arquitectura-del-proyecto) · [Compilar](#-compilación-y-tests) · [Privacidad](#-privacidad-y-seguridad)

</div>

---

## ✨ Características Principales

- **Valoración en 4 niveles e historial (`VisitLog`):** Clasifica cada restaurante en *Repetiría*, *Por probar*, *Me gustó* o *No me gustó*, registrando platos pedidos y notas por visita.
- **Diseño Apple Wallet + Liquid Glass:** Tarjetas apiladas por valoración, cabecera bento con estadísticas interactivas, soporte completo de Modo Oscuro y selector aleatorio **¿Dónde vamos hoy?**.
- **Búsqueda y mapa con MapKit:** Autocompletado de restaurantes en Apple Maps sesgado por proximidad (`25 km`), pines por valoración con `UserAnnotation`, llamada directa (`tel:`), web (`HTTPS`) y ruta en Apple Maps.
- **Filtros avanzados y CoreSpotlight:** Filtra por valoración, tipo de cocina, rango de precio (`€` – `€€€€`), barrio o plato favorito, y abre fichas directamente desde Spotlight (con interruptor de privacidad para desactivarlo).
- **Fotos y copia de seguridad:** Compresión JPEG optimizada con `ImageIO` y exportación completa a JSON (`paladares-backup.json`) protegida en disco.

---

## 📱 Capturas

<div align="center">

| Diario Wallet + Bento | Mapa interactivo | Ficha de detalle | Nuevo restaurante |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/01-wallet-list.webp" alt="Lista de restaurantes estilo Wallet" width="200" /> | <img src="docs/screenshots/02-interactive-map.webp" alt="Mapa interactivo de restaurantes" width="200" /> | <img src="docs/screenshots/03-restaurant-detail.webp" alt="Ficha de detalle del restaurante" width="200" /> | <img src="docs/screenshots/04-new-restaurant.webp" alt="Formulario nuevo restaurante" width="200" /> |

</div>

---

## 🧱 Arquitectura del Proyecto

```text
Paladares/
├── Paladares/
│   ├── App/
│   │   ├── PaladaresApp.swift        # Inicialización SwiftData + FileProtectionComplete
│   │   ├── Info.plist                # Metadatos y permisos When-In-Use
│   │   ├── PrivacyInfo.xcprivacy     # Privacy Manifest (UserDefaults CA92.1)
│   │   └── Paladares.entitlements    # Plantilla opcional para CloudKit
│   ├── Models/
│   │   ├── PaladaresSchema.swift     # VersionedSchema (v1.0.0)
│   │   ├── Restaurant.swift          # Modelo principal + validación HTTPS / E.164
│   │   └── VisitLog.swift            # Historial de visitas por restaurante
│   ├── Services/
│   │   ├── ImageProcessor.swift      # Downsampling ImageIO + caché asíncrona
│   │   ├── LocationSearchService.swift # MapKit autocomplete + CLLocationManager
│   │   ├── RestaurantExporter.swift  # Backup JSON cifrado + limpieza en tmp/
│   │   ├── RestaurantFilter.swift    # Filtrado y ordenación pura testada
│   │   └── SpotlightIndexer.swift    # Indexación CoreSpotlight opcional
│   └── Views/                        # Vistas SwiftUI + tema Liquid Glass
├── PaladaresTests/                   # Suite Swift Testing (14 tests unitarios)
├── docs/                             # Sitio estático GitHub Pages (CSP estricta)
└── project.yml                       # Fuente única de verdad (XcodeGen)
```

| Capa | Tecnología | Detalle |
| :--- | :--- | :--- |
| **Interfaz** | SwiftUI + Liquid Glass | Adaptado a iOS 17–26 (`#available(iOS 26, *)` con fallback `.ultraThinMaterial`) |
| **Concurrencia** | Swift 6.0 (`complete`) | `@Observable` en `@MainActor` y procesamiento de imágenes fuera del hilo principal |
| **Persistencia** | SwiftData (`VersionedSchema`) | Almacenamiento local privado con esquema preparado para CloudKit opcional |
| **Mapas y Búsqueda** | MapKit + CoreLocation + CoreSpotlight | Autocompletado de restaurantes, `UserAnnotation()` y deep links desde Spotlight |
| **Testing** | Swift Testing (`@Test`) | Validación de modelos, filtros, exportación JSON, imágenes y URLs seguras |

---

## 🛠 Compilación y Tests

`project.yml` es la fuente única de verdad declarativa del proyecto mediante [XcodeGen](https://github.com/yonaskolb/XcodeGen).

### Requisitos
- Xcode 16+ · iOS 17.0+ · Swift 6.0
- `brew install xcodegen`

### En local
```bash
git clone https://github.com/EverFolk-Studio/paladares-ios.git
cd paladares-ios
xcodegen generate
open Paladares.xcodeproj
```

### Ejecutar la suite de tests
```bash
xcodebuild test \
  -project Paladares.xcodeproj \
  -scheme Paladares \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

---

## 🔒 Privacidad y Seguridad

- **100 % privada:** Tus restaurantes, notas y fotos se almacenan localmente en tu dispositivo con `NSFileProtectionComplete`.
- **Cero rastreo:** Sin analítica, sin SDKs de terceros ni publicidad ([PrivacyPolicy.md](PrivacyPolicy.md) · [PrivacyInfo.xcprivacy](Paladares/App/PrivacyInfo.xcprivacy)).
- **Validación estricta:** Conversión automática a `HTTPS` rechazando credenciales embebidas, validación E.164 en teléfonos y exportación temporal cifrada con borrado automático al cerrar la hoja de privacidad.

---

## 📄 Licencia

Distribuido bajo licencia **MIT**. Consulta [LICENSE](LICENSE) para más detalles.
