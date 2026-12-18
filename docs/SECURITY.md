# Seguridad

Fuente: [SPEC.md §36, §46](SPEC.md). Complementa [PRIVACY.md](PRIVACY.md) (qué datos y para qué) con el cómo se protegen.

## Modelo de amenazas (resumen)
| Activo | Riesgo | Medida |
|---|---|---|
| Estado local (progreso, reflexiones, datos de salud) | Acceso con el teléfono bloqueado, copia de otra app | Contenedor del App Group propio; escritura atómica con `completeFileProtectionUntilFirstUserAuthentication` (cifrado por iOS hasta el primer desbloqueo); sin iCloud |
| Selección de apps de Screen Time | Fuga de hábitos digitales | Solo tokens opacos de FamilyControls: EXUVIA no puede saber qué apps son. No se exportan ni se envían |
| Datos de salud (Apple Health) | Envío a terceros, uso comercial | Se quedan en el dispositivo. Fuera de analítica, de la exportación a terceros y de cualquier modelo externo. Prohibido por las normas de HealthKit y por esta política |
| Secretos de proveedores (WHOOP, App Store Connect, Supabase) | Extracción del binario o del repositorio | Nunca en la app ni en el repositorio (ver abajo) |
| Restricciones de apps | Quedarse bloqueado, o quitar restricciones ajenas | Un `ManagedSettingsStore` con nombre por motivo; terminar un motivo solo borra el suyo; reconciliación al abrir; “Borrar todos los datos” lo limpia todo. Ver [SCREEN_TIME_INTEGRATION.md](SCREEN_TIME_INTEGRATION.md) |
| Suscripción | Desbloqueo fraudulento | StoreKit 2 con transacciones verificadas por Apple (`VerificationResult`); el estado PLUS se deriva de `Transaction.currentEntitlements`, no de un indicador guardado |

## Secretos
- **El repositorio es público.** Nada secreto se versiona: `.gitignore` excluye `Secrets.xcconfig` y `.env`.
- **CI**: los secretos de App Store Connect (`APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`) solo existen como *GitHub Actions secrets* y solo los usa `testflight.yml`, que se lanza a mano. Los flujos tienen `permissions: contents: read`. GitHub no entrega secretos a ejecuciones de *pull requests* de forks.
- **Proveedores con OAuth (WHOOP y futuros)**: el `client_secret` y los tokens de cada usuario viven en el backend (Supabase, cifrados, RLS por usuario). La app usa `ASWebAuthenticationSession` con PKCE y nunca ve el secreto. Hasta que el backend exista, la integración no se ofrece.
- **Supabase (cuando se active)**: en la app solo la clave pública `anon`, que no da acceso sin RLS; la `service_role` solo en funciones del servidor.
- **Credenciales del desarrollador**: el token de GitHub del propietario está en el llavero de macOS (`osxkeychain`), nunca en archivos del proyecto ni en el chat.

## Datos y red
- Sin SDKs de terceros, sin rastreo (`NSPrivacyTracking = false`), sin IDFA.
- Hoy la app **no hace peticiones de red propias** (salvo StoreKit, gestionado por Apple). Cualquier conexión futura: solo HTTPS (ATS por defecto, sin excepciones).
- La analítica está desactivada por defecto y, con consentimiento, solo registra eventos con nombre fijo y tramos; hoy no sale del dispositivo.
- Exportar datos genera un JSON que la persona comparte con la hoja del sistema: EXUVIA no lo envía a ningún sitio.

## Desarrollo
- Toda mutación de progreso pasa por `ProgressLedger` (idempotente por id de origen): repetir un evento no duplica progreso.
- Los datos guardados se migran por versión (`StateMigrations`) y, si el archivo está dañado, se recupera de la copia de seguridad en vez de perderlo todo.
- Sin métodos no autorizados: nada de APIs privadas de Screen Time, de leer el uso de otras apps ni de rodear las restricciones del sistema.
- No se desactivan mecanismos de seguridad del entorno (los workarounds del toolchain en `scripts/swiftpm.sh` no tocan archivos del sistema).

## Pendiente
- Auditoría de seguridad externa antes del lanzamiento: **Planificada**.
- Backend (Supabase) desplegado con RLS y almacenamiento de tokens: **Planificada**.
- Política de divulgación de vulnerabilidades (`SECURITY` en GitHub con un contacto del propietario): **Pendiente de autorización externa** (requiere un email de contacto que decida el propietario).
