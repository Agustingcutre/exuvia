# Estado de desarrollo

Fecha: 2026-12-16 · Versión 0.1.0 (build 1)

## Qué significa cada estado
- **Implementada y verificada**: el código existe y se ha verificado con lo disponible aquí (tests unitarios, compilación macOS + Mac Catalyst, snapshots revisados a ojo). **Nada se ha ejecutado aún en iOS** (sin Xcode ni simulador en esta máquina): todo lo de UI requiere además una pasada en simulador.
- **Pendiente de prueba física**: implementado, pero solo se puede comprobar en un iPhone real.
- **Pendiente de autorización externa**: depende de Apple / App Store Connect / el propietario.
- **Pendiente de revisión profesional**: contenido escrito como borrador de desarrollo.
- **En desarrollo** / **Planificada**.

## Entorno de verificación
| Comprobación | Resultado |
|---|---|
| `scripts/swiftpm.sh test` | 45 tests (Swift Testing) en verde |
| `scripts/swiftpm.sh build` (macOS) | compila sin errores |
| `scripts/swiftpm.sh catalyst` | ExuviaFeatures compila para Mac Catalyst; confirmado por símbolos que se compilan los caminos `#if os(iOS)` (FamilyControls, UIKit hápticos) |
| `scripts/check_strings.py` | todas las claves de UI en EN y ES, formatos coherentes |
| Snapshots | 34 pantallas × 4 variantes = 136 PNG, 0 fallos, revisadas |
| Target de app + extensiones con SDK iOS | **no compilado** (requiere Xcode). Las extensiones se comprobaron por tipos contra el SDK de macOS/Catalyst salvo `ManagedSettingsUI`, que solo existe en iOS |

## Por funcionalidad
| Área | Estado | Notas |
|---|---|---|
| Identidad visual, marca, icono, splash | Implementada y verificada | Revisión en oscuro y claro, EN/ES |
| Sistema de diseño y componentes | Implementada y verificada | |
| Onboarding (9 etapas) | Implementada y verificada | Petición de permisos reales: pendiente de prueba física |
| Navegación (Hoy, Actividades, OFFLINE, Evolución) | Implementada y verificada | ≤2 interacciones a OFFLINE/actividad |
| Hoy (recomendación, accesos, rituales, resumen) | Implementada y verificada | |
| Biblioteca, colecciones, filtros, detalle | Implementada y verificada | |
| Generador de sesiones (PLUS) | Implementada y verificada | Determinista, con explicación |
| Motor de sesiones guiadas | Implementada y verificada | 14 tests: plan, estados, pausa, recuperación |
| Reproductor inmersivo | Implementada y verificada | Visual verificado; voz (AVSpeechSynthesizer) y hápticos: pendiente de prueba física |
| OFFLINE: flujo, modos, temporizador, cierre, reflexión | Implementada y verificada | Modo voluntario verificado |
| OFFLINE: bloqueo real (FamilyControls/ManagedSettings) | Pendiente de prueba física + Pendiente de autorización externa | Entitlement de distribución de Apple |
| Fin automático por DeviceActivityMonitor | Pendiente de prueba física | |
| Pantalla de escudo (ShieldConfiguration) | Pendiente de prueba física | No compilada aún (ManagedSettingsUI solo iOS) |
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
| Widgets, Live Activity, Apple Watch, HealthKit | Planificada | |
| Compilación iOS en la nube (GitHub Actions) | En desarrollo | Flujo escrito y revisado; nunca ejecutado (falta repositorio en GitHub) |
| Subida a TestFlight | Pendiente de autorización externa | Cuenta de desarrollador de Apple y secretos de App Store Connect |
