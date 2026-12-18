# Roadmap

## Fase 0 — Base verificable ✅ (esta entrega)
Dominio y motores testeados, sistema de diseño e identidad, todas las pantallas del bucle principal, OFFLINE con Screen Time real (código), StoreKit 2, EN/ES, snapshots auditados, documentación.

## Fase 1 — Primer build en iPhone (necesita Xcode y un dispositivo)
- `xcodegen generate`, compilar los 3 targets, corregir lo que salga del SDK de iOS.
- Plan de prueba en dispositivo (TESTING.md), especialmente OFFLINE con la app cerrada y reinicio.
- Auditoría VoiceOver + Dynamic Type; ajustar organismo en ProMotion y batería.
- Solicitar a Apple el entitlement de distribución de Family Controls (hacerlo **ya**: es el camino crítico).

## Fase 2 — Contenido y beta cerrada (TestFlight)
- Revisión profesional de contenido; grabación de demostraciones con licencia propia.
- Productos en App Store Connect (con autorización del propietario), sandbox.
- Proveedor de analítica respetuoso (p. ej. TelemetryDeck) con consentimiento, si se decide.
- Política de privacidad y términos publicados; web mínima.
- Beta con 30–50 personas: medir horas OFFLINE/semana, días activos, reducción declarada.

## Fase 3 — Lanzamiento 1.0
- Capturas y vídeo de App Store reales (desde dispositivo), ASO EN/ES.
- Widgets (Hoy, Evolución) y Live Activity para OFFLINE en la pantalla de bloqueo.
- `DeviceActivityReport` para mostrar (sin exportar) uso real dentro de la app, si aporta.

## Fase 4 — Después
- Sincronización opcional con Supabase (esquema y RLS ya preparados) e inicio de sesión con Apple.
- TRIBE: sesiones OFFLINE en grupo, retos entre amigos sin rankings tóxicos.
- Apple Watch para el reproductor. (Apple Health ya está implementado; falta probarlo en dispositivo.)
- WHOOP por OAuth con backend propio; después Garmin y Oura según sus APIs y condiciones vigentes.
- Más programas y colecciones estacionales; más idiomas.
