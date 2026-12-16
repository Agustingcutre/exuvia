# Compilación en la nube (sin Xcode local)

EXUVIA se desarrolla en una Mac sin Xcode. Todo lo que necesita Xcode (SDK de iOS, simulador, firma, TestFlight) corre en Macs de GitHub Actions, que siempre tienen un Xcode actual.

> **Estado:** los dos flujos están escritos y revisados localmente (YAML, sintaxis de cada paso, script del simulador probado con datos de ejemplo), pero **todavía no se han ejecutado nunca**. Es normal que la primera ejecución necesite algún ajuste.

## Flujo 1 — `iOS build` (`.github/workflows/ios.yml`)
Se ejecuta en cada push a `main`, en cada pull request (salvo cambios solo de documentación) y a mano desde la pestaña Actions.

1. Comprueba los textos EN/ES.
2. Tests unitarios en macOS y en un simulador de iPhone.
3. Genera `Exuvia.xcodeproj` con XcodeGen.
4. Compila la app y sus dos extensiones para el simulador y para iPhone real (sin firmar).
5. Instala la app en el simulador, la abre en inglés y español, oscuro y claro, comprueba que no se cierra y guarda capturas.
6. Sube las capturas como artefacto **ios-screenshots** (14 días). Si algo falla, sube también los resultados de los tests.

No firma nada, no sube nada a Apple y no necesita secretos.

### Ver los resultados
GitHub › tu repositorio › **Actions** › la ejecución › abajo, **Artifacts** › `ios-screenshots` (zip con PNG).

## Flujo 2 — `TestFlight` (`.github/workflows/testflight.yml`)
**Solo manual** (Actions › TestFlight › Run workflow). Archiva, firma automáticamente en la nube y sube la build a TestFlight. No envía la app a revisión ni toca precios.

Opción `family_controls`:
- **Desactivada (por defecto):** la build va sin el permiso de Family Controls. OFFLINE funciona en **modo voluntario** y la app lo dice. Es lo único posible hasta que Apple apruebe el permiso de distribución.
- **Activada:** solo cuando Apple lo haya aprobado.

Riesgo conocido sin probar: Apple podría rechazar la subida si la extensión DeviceActivityMonitor va sin el permiso. Si pasa, la solución es excluir esa extensión en las builds sin Family Controls.

### Requisitos y secretos
1. **Apple Developer Program** (99 USD/año). Registrar los identificadores `app.exuvia.ios`, `app.exuvia.ios.DeviceActivityMonitor`, `app.exuvia.ios.ShieldConfiguration` y el App Group `group.app.exuvia.shared` (o cambiar el prefijo en `project.yml` por uno propio).
2. Crear la app en **App Store Connect** con el bundle id `app.exuvia.ios`.
3. App Store Connect › Usuarios y acceso › Integraciones › **Claves de API del equipo** › crear una clave con rol **Admin** (la firma automática en la nube necesita poder crear certificados). Descargar el `.p8` (solo se puede descargar una vez).
4. En GitHub › Settings › Secrets and variables › Actions › **New repository secret**:

| Secreto | Valor |
|---|---|
| `APPLE_TEAM_ID` | ID de equipo (developer.apple.com › Membership) |
| `ASC_KEY_ID` | ID de la clave |
| `ASC_ISSUER_ID` | Issuer ID (encima de la lista de claves) |
| `ASC_KEY_P8_BASE64` | salida de `base64 -i AuthKey_XXXX.p8` |

Los secretos viven solo en GitHub; nunca en el repositorio. Después borra el `.p8` de tu Mac o guárdalo en un gestor de contraseñas.

5. En el iPhone: instalar **TestFlight** desde la App Store y aceptar la invitación de App Store Connect.

## Coste
Los minutos de Mac en GitHub Actions son **gratis en repositorios públicos**. En repositorios privados consumen la cuota gratuita del plan mucho más rápido que Linux. Para ahorrar: el flujo ignora cambios solo de documentación y cancela ejecuciones anteriores de la misma rama.

## Primera vez: qué hacer
1. Crear una cuenta en github.com y un repositorio vacío (sin README).
2. Conectarlo y subir el código (el asistente puede hacerlo con tu permiso):
   ```bash
   git remote add origin https://github.com/<usuario>/exuvia.git
   ```
   ```bash
   git push -u origin main
   ```
3. Abrir la pestaña **Actions** y esperar al flujo **iOS build** (unos 15–25 min).
4. Descargar `ios-screenshots` y revisarlas. Si algo falla, el registro del paso dice qué. Pásaselo al asistente.
