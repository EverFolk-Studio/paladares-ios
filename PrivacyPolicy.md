# Política de Privacidad — Paladares

**Responsable:** EverFolk Studio (`[COMPANY_POSTAL_ADDRESS]`)  
**Última actualización:** 29 de diciembre de 2026

Paladares está diseñada con la privacidad como principio fundamental y minimización estricta de datos.

## Datos almacenados y periodo de conservación
- **Datos locales e iCloud:** Los restaurantes, valoraciones, visitas, platos, fotografías y ubicaciones que guardas se almacenan en tu dispositivo mediante SwiftData y, si tienes iCloud activo, se sincronizan en tu contenedor privado de **Apple CloudKit**. Se conservan únicamente mientras tú los mantengas en tu dispositivo o iCloud; puedes exportarlos en JSON o eliminarlos por completo en cualquier momento desde *Privacidad y datos*. La exportación JSON incluye los datos, notas e historial de visitas, pero **excluye las fotografías binarias**.
- **Inicio de sesión opcional (Apple, Google, GitHub):** No es obligatorio crear cuenta. Si decides iniciar sesión, solo almacenamos localmente tu identificador de proveedor, nombre visible y correo (si el proveedor lo comparte), junto con la marca temporal de tu consentimiento a los Términos y Privacidad. Puedes cerrar sesión o eliminar tu cuenta local en cualquier momento desde *Cuenta*.
- **Clasificación global anónima (opcional):** Si participas en la clasificación comunitaria, la app envía el identificador de lugar verificado en Apple Maps (`placeKey`), el nombre del establecimiento, su barrio y tipo de cocina, las coordenadas del establecimiento y el veredicto de tu visita, que se agrega en contadores comunitarios anónimos. Junto con el envío se transmite un token anónimo (`voterToken`/`voter_hash`) sin datos personales ni historial de quién ha votado. El ranking no admite texto libre ni comentarios.

## Ubicación y búsqueda de lugares
- Paladares utiliza **Apple MapKit** para buscar restaurantes y mostrar distancias/mapas.
- El acceso continuo opcional (*«Avisarme al pasar cerca de un Por probar»*) funciona mediante geovallas locales en tu iPhone (`CLCircularRegion`), sin enviar tu ubicación en tiempo real a ningún servidor.

## Analítica, cookies y seguimiento
- Paladares no incluye rastreadores de terceros, SDKs publicitarios, cookies de seguimiento ni telemetría de comportamiento (`PrivacyInfo.xcprivacy`).

## Subprocesadores de datos
Solo intervienen los siguientes proveedores técnicos según las funciones que decidas usar:
- **Apple Inc.** (iCloud/CloudKit, MapKit, Sign in with Apple, StoreKit 2).
- **Cloudflare, Inc.** (Workers y base D1 para la clasificación anónima opcional y el intercambio OAuth de GitHub).
- **Google LLC** y **GitHub, Inc.** (únicamente si eliges iniciar sesión con esos proveedores).

## Tus derechos, contacto y avisos DMCA
Puedes exportar todos tus datos en JSON o borrarlos desde la propia app (*Privacidad*). Para ejercer derechos de acceso, supresión, soporte o enviar notificaciones de derechos de autor (DMCA):
- **Empresa / Desarrollador:** EverFolk Studio
- **Correo de contacto y privacidad:** [contact@everfolkstudio.es](mailto:contact@everfolkstudio.es)
- **Notificaciones DMCA:** [copyright@everfolkstudio.es](mailto:copyright@everfolkstudio.es)
- **Soporte en GitHub:** https://github.com/EverFolk-Studio/paladares-ios/issues
