# Estado de desarrollo

Fecha: 2026-12-18 · Versión 0.1.0 (build 1) · Fuente de verdad: [SPEC.md](SPEC.md)

## Qué significa cada estado
- **Implementada y verificada**: el código existe y se ha verificado con lo disponible aquí (tests unitarios, compilación macOS + Mac Catalyst, snapshots revisados a ojo). **Nada se ha ejecutado aún en iOS** (sin Xcode ni simulador en esta máquina): todo lo de UI requiere además una pasada en simulador.
- **Pendiente de prueba física**: implementado, pero solo se puede comprobar en un iPhone real.
- **Pendiente de autorización externa**: depende de Apple / App Store Connect / el propietario.
- **Pendiente de revisión profesional**: contenido escrito como borrador de desarrollo.
- **En desarrollo** / **Planificada**.

## Entorno de verificación
| Comprobación | Resultado |
|---|---|
| `scripts/swiftpm.sh test` | 83 tests (Swift Testing) en verde |
| `scripts/swiftpm.sh build` (macOS) | compila sin errores |
| `scripts/swiftpm.sh catalyst` | ExuviaFeatures compila para Mac Catalyst; confirmado por símbolos que se compilan los caminos `#if os(iOS)` (FamilyControls, HealthKit, UIKit hápticos) |
| `scripts/check_strings.py` | todas las claves de UI en EN y ES, formatos coherentes |
| `scripts/typecheck_extensions.sh` | las dos extensiones compilan por tipos contra los frameworks iOS (FamilyControls, DeviceActivity, ManagedSettings, ManagedSettingsUI) |
| Snapshots | 37 pantallas × 4 variantes, 0 fallos, revisadas; deterministas (dos ejecuciones dan PNG idénticos) |
| Target de app + extensiones con SDK iOS | **En verde** en GitHub Actions (Xcode 16.4, Swift 6.1.2; última en verde: ejecución 50380595621, commit bd28921, que ya incluye los límites diarios): tests en macOS y en el simulador de iOS, app para simulador, app + extensiones para dispositivo (sin firmar), arranque en el simulador y capturas. Capturas revisadas: el manifiesto se ve correcto en iOS real (tipografía New York, márgenes, Dynamic Island, EN/ES); guardadas en `docs/snapshots/ios-*.jpg`. El script solo captura la primera pantalla, en oscuro y claro (argumento de arranque `-exuvia.appearance`). La comprobación de que la app sigue abierta ya no falla por SIGPIPE con `pipefail` |

## Por funcionalidad
| Área | Estado | Notas |
|---|---|---|
| Identidad visual, marca, icono, splash | Implementada y verificada | Revisión en oscuro y claro, EN/ES |
| Sistema de diseño y componentes | Implementada y verificada | |
| Onboarding (9 etapas) | Implementada y verificada | Petición de permisos reales: pendiente de prueba física |
| Navegación (Hoy, Actividades, OFFLINE, Evolución) | Implementada y verificada | ≤2 interacciones a OFFLINE/actividad |
| Hoy (recomendación, accesos, rituales, resumen) | Implementada y verificada | |
| Plan diario adaptativo opcional (§22) | Implementada y verificada | Mañana, tarde y noche dentro de la intención diaria; se suaviza con un día más ligero o una sesión intensa reciente; cambiar, mover, descansar, quitar, "Hoy no" y ajuste en Perfil. Lo hecho se deriva de sesiones reales; los momentos pasados sin hacer desaparecen. 10 tests; tarjeta revisada en snapshots (EN/ES, oscuro/claro, AX3) |
| Biblioteca, colecciones, filtros, detalle | Implementada y verificada | |
| Generador de sesiones (PLUS) | Implementada y verificada | Determinista, con explicación |
| Motor de sesiones guiadas | Implementada y verificada | 14 tests: plan, estados, pausa, recuperación |
| Reproductor inmersivo | Implementada y verificada | Visual verificado; voz (AVSpeechSynthesizer) y hápticos: pendiente de prueba física |
| OFFLINE: flujo, modos, temporizador, cierre, reflexión | Implementada y verificada | Modo voluntario verificado |
| OFFLINE: bloqueo real (FamilyControls/ManagedSettings) | Pendiente de prueba física + Pendiente de autorización externa | Entitlement de distribución de Apple |
| Motor de restricciones con varios motivos (un almacén por motivo, reconciliación) | Implementada, pendiente de prueba física | Reglas verificadas por tests (caso 3 de §43); ver [SCREEN_TIME_INTEGRATION.md](SCREEN_TIME_INTEGRATION.md) |
| Modo inmersivo automático (§13) | Implementada, pendiente de prueba física | Se activa al empezar una actividad y termina con ella; se amplía en pausas largas; ajuste en Perfil |
| Horarios recurrentes (§12) | Implementada, pendiente de prueba física | Editor propio revisado en snapshots (EN/ES, oscuro/claro, AX3); monitores DeviceActivity repetitivos |
| Límites diarios por app (§12) | Implementada, pendiente de prueba física | Apps propias por límite, umbral de `DeviceActivityEvent`, pausa hasta medianoche; reglas con 5 tests; sección y editor revisados en snapshots (EN/ES, oscuro/claro, AX3) |
| Fin automático por DeviceActivityMonitor | Pendiente de prueba física | |
| Pantalla de escudo (ShieldConfiguration) | Pendiente de prueba física | Compila por tipos |
| Modo OFFLINE MIND | Implementada y verificada | Añadido por la spec v2 |
| Banco de Tiempo (medido/declarado/estimado, unión) | Implementada y verificada | Tests de solapamiento y separación |
| Rituales | Implementada y verificada | Editor (Form) no auditado en snapshot |
| Programas (4) | Implementada y verificada | |
| Evolución (motor + organismo generativo) | Implementada y verificada | Rendimiento de animación en dispositivo: pendiente de prueba física |
| Informe para compartir | Implementada y verificada | Hoja de compartir: pendiente de prueba física |
| Perfil y ajustes, exportar/borrar datos | Implementada y verificada (lógica) | Form no auditado en snapshot |
| Notificaciones (fin OFFLINE, recordatorios, rituales) | Pendiente de prueba física | |
| Suscripción StoreKit 2 + paywall | Implementada y verificada (UI, lógica) | Compra en sandbox: pendiente de autorización externa (App Store Connect). Sin cobros reales activados |
| Persistencia local, migraciones, recuperación | Implementada y verificada | |
| Analítica con consentimiento | Implementada y verificada | Sin proveedor conectado; nada sale del dispositivo |
| Localización EN/ES | Implementada y verificada | Revisión nativa del copy: recomendada |
| Accesibilidad: Dynamic Type | Implementada y verificada | Las 34 pantallas revisadas a AX3 (y el reproductor a AX5) en snapshots; corregidos 11 fallos (texto fuera de pantalla, truncados, controles inalcanzables). Confirmar en dispositivo |
| Accesibilidad: VoiceOver, reducir movimiento | Pendiente de prueba física | Etiquetas y rasgos revisados en código; falta recorrerla con VoiceOver en un iPhone |
| Contenido: 18 actividades, 61 ejercicios, 9 colecciones, 4 programas | Pendiente de revisión profesional | Media: placeholders rotulados |
| Supabase / sincronización | Planificada | Esquema con RLS preparado, no desplegado |
| TRIBE | Planificada | Modelos y tablas; sin UI |
| Apple Health (HealthKit): lectura, entrenamientos, procedencia | Implementada, pendiente de prueba física | Compila contra el SDK de iOS; reglas con tests. Sección Dispositivos en Perfil (Form, no auditado en snapshot). Ver [WEARABLE_INTEGRATIONS.md](WEARABLE_INTEGRATIONS.md) |
| Motor de bienestar (energía declarada + sueño/VFC/FC en reposo) | Implementada y verificada | 9 tests; ninguna métrica sola decide; la palabra de la persona manda |
| “¿Cómo estás hoy?” y dato de sueño en Hoy | Implementada y verificada | Capturas EN/ES, oscuro/claro, AX3 |
| WHOOP | Pendiente de credenciales | Necesita cuenta de desarrollador WHOOP y backend para el secreto; la UI lo marca como “Próximamente” |
| Garmin, Oura, Fitbit, Polar, Samsung, Xiaomi | Planificada | Adaptador `WellnessProvider` |
| Widgets, Live Activity, Apple Watch | Planificada | |
| Compilación iOS en la nube (GitHub Actions) | Implementada y verificada | Repositorio público `Agustingcutre/exuvia`; el flujo se ejecuta en cada subida. Los errores se publican como anotaciones legibles sin iniciar sesión |
| Subida a TestFlight | Pendiente de autorización externa | Cuenta de desarrollador de Apple y secretos de App Store Connect |
