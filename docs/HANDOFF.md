# Traspaso

## Dónde estamos
Fase 0 completa: producto funcional a nivel de código, con dominio testeado y pantallas auditadas por snapshots. **Falta el primer arranque en iOS**, que no se pudo hacer aquí (sin Xcode). Estado detallado: DEVELOPMENT_STATUS.md.

## Siguientes pasos, en orden
La Mac de desarrollo no puede instalar Xcode (sin espacio, y no se va a cambiar). El camino es la nube: [CI.md](CI.md).
1. **Crear un repositorio en GitHub y subir el código** → se ejecuta el flujo `iOS build`. Esperable en la primera ejecución: pequeños errores del SDK de iOS en el target de app o en `ShieldConfigurationExtension` (nunca compilados con el SDK de iOS). Revisar las capturas reales del simulador.
2. Con la cuenta de desarrollador de Apple: secretos de App Store Connect y flujo `TestFlight` (OFFLINE voluntario hasta la aprobación de Family Controls).
3. **Solicitar el entitlement de distribución de Family Controls** a Apple (formulario de Family Controls en developer.apple.com). Es el camino crítico para TestFlight.
4. Con el permiso aprobado: TestFlight con `family_controls` activado y plan de TESTING.md en el iPhone (sobre todo: OFFLINE con la app cerrada a la fuerza y tras reiniciar).
5. Añadir pruebas de interfaz (XCUITest) al flujo para capturar más pantallas que la primera.
6. **Activar HealthKit en el App ID** (developer.apple.com › Identifiers › app.exuvia.ios) antes de la primera subida, y probar Apple Health en el iPhone: conectar, ver el sueño en Hoy, completar una actividad y comprobar que aparece una sola vez en Salud.
7. WHOOP: alta como desarrollador y backend (Supabase) para el secreto. Ver [WEARABLE_INTEGRATIONS.md](WEARABLE_INTEGRATIONS.md).
8. Encargar la revisión profesional del contenido (CONTENT_GUIDELINES.md).
9. Con autorización del propietario: productos en App Store Connect y prueba en sandbox.

## Cómo trabajar en el código
- Lee `CLAUDE.md` (reglas permanentes) y `docs/ARCHITECTURE.md`.
- Lógica nueva → `ExuviaCore` con tests. Toda mutación de progreso por `ProgressLedger`.
- UI nueva → componentes de `ExuviaDesign`, textos con `L()` en EN y ES, snapshot en `ExuviaSnapshots/main.swift`, y **mirar** las capturas.
- Contenido → `content.json`; el validador corre en los tests.

## Decisiones abiertas para el propietario
- Precio final de PLUS y si habrá prueba gratuita.
- Dominio/bundle id definitivos (hoy `app.exuvia.*`).
- Proveedor de analítica (o ninguno).
- Si OFFLINE debe tener un mínimo de 15 min cuando se bloquean apps (ver KNOWN_LIMITATIONS.md §5).

## Historial de etapas (git)
1. Andamiaje del proyecto y workarounds del toolchain.
2. Dominio, motores, contenido y tests.
3. Sistema de diseño e identidad.
4. Pantallas y localización.
5. Renderizador de snapshots y correcciones de la auditoría visual.
6. Target iOS, extensiones de Screen Time y proyecto XcodeGen.
7. Documentación, esquema Supabase y capturas.
8. Compilación en la nube (GitHub Actions) y subida manual a TestFlight.
9. Spec v2: motor de restricciones por motivo, modo inmersivo automático, horarios recurrentes, modo MIND.
10. Wearables: modelo multiproveedor, motor de bienestar, Apple Health, documentos nuevos (requisitos, dirección de arte, competencia, wearables, seguridad).
11. Límites diarios por app (Fase 3 completa a nivel de código).
12. Plan diario adaptativo opcional (§22).
