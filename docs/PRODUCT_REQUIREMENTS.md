# Requisitos de producto

Traduce [SPEC.md](SPEC.md) (la fuente de verdad) a requisitos con estado. Si este documento y la spec no coinciden, manda la spec. El detalle técnico de cada estado está en [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md).

Estados: **Verificada** (implementada y verificada con lo disponible sin iPhone: tests, compilación, capturas) · **Prueba física** (implementada, pendiente de prueba física) · **Autorización externa** · **Credenciales** · **Revisión profesional** · **En desarrollo** · **Planificada**.

> Nada se ha ejecutado todavía en un iPhone ni en el simulador desde esta máquina. “Verificada” no sustituye a una pasada en dispositivo.

## Requisitos por sección
| § | Requisito | Estado |
|---|---|---|
| 2, 7 | Identidad propia: paleta Obsidian/Forest/Growth/Bone/Ash, tipografía editorial, marca, icono, splash; oscuro principal y claro con dirección propia | Verificada ([ART_DIRECTION.md](ART_DIRECTION.md)) |
| 7 | Sin dashboards genéricos, emojis, mascotas, violetas de IA | Verificada (auditoría de capturas) |
| 9 | Navegación Hoy · Actividades · OFFLINE · Evolución; OFFLINE o actividad en ≤ 2 interacciones | Verificada |
| 10 | Onboarding de 9 etapas, permisos honestos, salida a primera acción | Verificada; peticiones reales: Prueba física |
| 10 | Conectar dispositivos opcional en el onboarding | Prueba física (solo aparece si Salud está disponible) |
| 11 | Hoy: tiempo libre, recomendación con motivo, OFFLINE rápido, rituales, programa, semana | Verificada |
| 11 | “¿Cómo estás hoy?” (declarado) y dato de sueño con fuente y hora de lectura | Verificada (capturas); lectura real: Prueba física |
| 12 | OFFLINE inmediato y por duración, modos FOCUS/BODY/MIND/SOCIAL/NATURE/CREATE/SLEEP/CUSTOM, cierre y reflexión | Verificada |
| 12 | Bloqueo real con FamilyControls/ManagedSettings | Prueba física + Autorización externa (entitlement de distribución) |
| 12 | Horarios recurrentes | Prueba física (reglas con tests, editor en capturas) |
| 12 | Límites diarios por app (apps propias, pausa hasta medianoche) | Prueba física (reglas con tests, editor en capturas) |
| 13 | Modo inmersivo automático: la actividad restringe y al terminar solo retira lo suyo; sesiones abandonadas recuperadas | Prueba física (reglas con tests) |
| 14 | Pantalla de escudo propia | Prueba física (compila por tipos) |
| 15–16 | Biblioteca, colecciones, filtros, detalle, descubrimiento | Verificada |
| 17–18 | Motor de sesiones guiadas y reproductor inmersivo | Verificada; voz y hápticos: Prueba física |
| 19 | Contenido: 18 actividades, 61 ejercicios, 9 colecciones, 4 programas | Revisión profesional; media con licencia: Planificada |
| 20 | Apple Health: lectura, escritura sin duplicados, procedencia por métrica | Prueba física ([WEARABLE_INTEGRATIONS.md](WEARABLE_INTEGRATIONS.md)) |
| 20 | WHOOP por OAuth con backend | Credenciales |
| 20 | Garmin, Oura, Fitbit, Polar, Samsung, Xiaomi | Planificada (adaptador `WellnessProvider`) |
| 21 | App de Apple Watch | Planificada |
| 22 | Motor adaptativo determinista: objetivos, tiempo, equipo, intensidad reciente, programa, momento del día, energía declarada, sueño/VFC/FC en reposo; ninguna métrica sola decide | Verificada (tests) |
| 22 | Plan diario adaptativo opcional | Implementada y verificada (tarjeta en Hoy; ver DEVELOPMENT_STATUS.md) |
| 23 | Generador de sesiones (PLUS) | Verificada |
| 24 | Rituales | Verificada |
| 25 | Time Bank: medido / declarado / estimado, unión de intervalos | Verificada |
| 26 | Evolución: organismo generativo, reglas sin castigo ni premio al exceso | Verificada |
| 27 | Programas | Verificada |
| 28 | TRIBE | Planificada |
| 29 | EXUVIA COACH (IA) | Planificada; el producto funciona sin IA |
| 30 | Widgets, Live Activities, App Intents | Planificada |
| 31 | Suscripción PLUS (StoreKit 2), paywall honesto, restaurar | Verificada (lógica y UI); compra en sandbox: Autorización externa; sin cobros reales |
| 32–34 | SwiftUI iOS 17+, paquete modular, persistencia local con migraciones | Verificada |
| 35 | Analítica con consentimiento, sin datos sensibles | Verificada (sin proveedor conectado) |
| 36 | Privacidad y seguridad | Verificada ([PRIVACY.md](PRIVACY.md), [SECURITY.md](SECURITY.md)) |
| 37 | Seguridad física: avisos, sin diagnóstico, sin “apto para entrenar” | Verificada (copy y reglas); textos: Revisión profesional |
| 38 | Dynamic Type hasta AX3 (reproductor AX5) | Verificada (capturas); VoiceOver: Prueba física |
| 39 | Contenido en JSON versionado y bilingüe, estado de revisión | Verificada; CMS: Planificada |
| 42 | Tests automáticos, compilación iOS en la nube | Verificada (tests); CI iOS: En desarrollo |

## Criterios de aceptación (§43)
| Caso | Estado | Evidencia |
|---|---|---|
| 1 Yoga con bloqueo automático | Prueba física | Lógica: `RestrictionTests` (motivo de sesión, retirada solo del suyo) |
| 2 Entrenamiento interrumpido | Verificada (lógica); Prueba física | Recuperación del motor guiado y reconciliación de sesiones inmersivas huérfanas |
| 3 Restricciones simultáneas | Verificada (lógica); Prueba física | Test del caso 3 en `RestrictionTests` |
| 4 WHOOP conectado | Credenciales | Modelo listo; procedencia y antigüedad ya visibles con Apple Health |
| 5 Sin wearable | Verificada | `WellnessTests.noDeviceAndNoDeclarationMeansPreferencesOnly`; la app no pide nada |
| 6 Time Bank sin duplicar | Verificada | Tests de unión de intervalos |
| 7 Evolución | Verificada | Tests de `EvolutionEngine` |
| 8 Sin conexión | Verificada | Todo es local; no hay peticiones de red propias |
| 9 Permisos revocados | Verificada (lógica); Prueba física | Sin autorización no se espera ninguna restricción y la UI pasa a modo voluntario |
| 10 Suscripción | Autorización externa | Lógica de entitlements verificada; sandbox pendiente de App Store Connect |
| 11 Recuperar el control sin pagar | Verificada | Terminar una actividad u OFFLINE nunca depende de PLUS |
| 12 Calidad visual | Verificada (capturas); Prueba física | Capturas en EN/ES, oscuro/claro, AX3 |
