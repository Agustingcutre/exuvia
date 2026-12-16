# Monetización

## Modelo
Freemium con **EXUVIA PLUS** (StoreKit 2, grupo de suscripción único).

| Producto | ID | Precio (hipótesis) | Prueba |
|---|---|---|---|
| Mensual | `app.exuvia.plus.monthly` | USD 7.99 | — |
| Anual | `app.exuvia.plus.annual` | USD 49.99 | 1 semana gratis (hipótesis) |

Los precios mostrados en la app vienen siempre de StoreKit (`displayPrice`), nunca escritos a mano. **No hay cobros reales activados**: los productos solo existen en `App/Exuvia.storekit` (configuración local de pruebas de Xcode). Crearlos en App Store Connect requiere autorización del propietario.

## Gratis para siempre
- OFFLINE completo, con todos los modos y el bloqueo real (no se cobra por una capacidad del sistema ni por desconectar).
- Banco de Tiempo, Evolución, rituales, informe para compartir.
- 14 de 18 actividades y 3 de 4 programas.

## PLUS
- Toda la biblioteca (hoy: 4 actividades más), programa “30 días de transformación”.
- Generador de sesiones personalizadas.
- Futuro: programas nuevos, análisis más profundos de Evolución, temas.

## Reglas (sin dark patterns)
- Sin paywall en el onboarding ni al abrir la app. El paywall aparece solo al tocar algo PLUS o desde Perfil.
- Cerrar siempre visible. Sin cuentas atrás falsas, sin precios tachados inventados, sin “oferta” que no exista en StoreKit.
- Restaurar compras visible. Texto legal de renovación y enlaces a Términos y Privacidad.
- Si StoreKit no devuelve productos, el paywall lo dice; no muestra botones que no funcionan.
- La compra no acelera la Evolución ni da puntos.

## Implementación
`StoreService` (ExuviaFeatures/Services): carga de productos, compra, `Transaction.updates`, `currentEntitlements`, verificación (`VerificationResult.verified`), restaurar con `AppStore.sync()`. El derecho se guarda en `AppState.entitlement` con fecha de expiración y se reevalúa con el reloj.

## Pendiente
Validación de precio con usuarios; ofertas de introducción/promocionales en App Store Connect; validación de recibos en servidor (App Store Server API) si se añade backend.
