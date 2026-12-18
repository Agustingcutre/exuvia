# Checklist App Store

Nada de esto se ha enviado ni publicado. Publicar requiere autorización explícita del propietario.

## Cuenta y capacidades
- [ ] Apple Developer Program activo; `DEVELOPMENT_TEAM` en `project.yml` (no versionar datos sensibles).
- [ ] App IDs: `app.exuvia.ios`, `.DeviceActivityMonitor`, `.ShieldConfiguration` (cambiar el prefijo si el dominio no es vuestro).
- [ ] Capacidad **Family Controls** en los tres; **solicitud de distribución** aprobada por Apple.
- [ ] Capacidad **HealthKit** en el App ID de la app (no en las extensiones). Textos de uso de Salud revisados en EN y ES (`App/Resources/*/InfoPlist.strings`). Etiqueta de privacidad: los datos de salud no se recopilan (se quedan en el dispositivo); revisar si cambia con un backend.
- [ ] App Group `group.app.exuvia.shared` en los tres.
- [ ] Notificaciones (sin push remoto por ahora).

## Build
- [ ] Compila en Release para dispositivo; sin avisos de privacidad en el archive.
- [ ] Icono 1024 opaco (`AppIcon-1024.png`, generado por `ExuviaSnapshots`). Launch screen: color + marca.
- [ ] `PrivacyInfo.xcprivacy` revisado si se añade cualquier SDK.
- [ ] `ITSAppUsesNonExemptEncryption = false` (solo HTTPS del sistema).

## Compras
- [ ] Grupo “EXUVIA PLUS” con `app.exuvia.plus.monthly` y `app.exuvia.plus.annual` (precios a decidir; hipótesis 7.99 / 49.99 USD).
- [ ] Oferta de introducción si se mantiene la prueba de 1 semana.
- [ ] Probar compra, restauración, expiración y reembolso en sandbox.
- [ ] Texto de renovación automática y enlaces a Términos (EULA estándar de Apple o propio) y Privacidad en el paywall. **Sustituir `https://exuvia.app/privacy`** por la URL real.

## Ficha
- [ ] Nombre, subtítulo, descripción, palabras clave EN/ES.
- [ ] Categoría: Salud y forma física (secundaria: Estilo de vida).
- [ ] Capturas reales de dispositivo (6.9" y 6.5"), sin datos inventados presentados como reales.
- [ ] Etiqueta de privacidad: “Datos no recopilados” mientras no haya analítica ni backend.
- [ ] Clasificación por edades; URL de soporte y de privacidad.

## Revisión de Apple (notas para el revisor)
- Explicar el uso de Screen Time: pausar apps elegidas por el usuario durante sesiones OFFLINE; no se leen datos de uso.
- Indicar que OFFLINE funciona sin compra y que el paywall no bloquea funciones del sistema.
- Advertencia de que no es un producto sanitario; contenido revisado por profesionales (cuando lo esté).
- Guideline 5.1.1 (datos), 3.1.2 (suscripciones), 2.5.1 (APIs públicas), 1.4.1 (seguridad física: advertencias en ejercicios).

## Contenido
- [ ] Todo `content.json` con `review.status = reviewed`.
- [ ] Media con licencia documentada.
