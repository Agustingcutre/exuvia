# Traspaso

## Dónde estamos
Fase 0 completa: producto funcional a nivel de código, con dominio testeado y pantallas auditadas por snapshots. **Falta el primer arranque en iOS**, que no se pudo hacer aquí (sin Xcode). Estado detallado: DEVELOPMENT_STATUS.md.

## Siguientes pasos, en orden
1. **Instalar Xcode 16+ y XcodeGen** (`brew install xcodegen`).
2. `xcodegen generate` → abrir `Exuvia.xcodeproj` → elegir equipo en los 3 targets → ejecutar en simulador. Esperable: pequeños errores del SDK de iOS en el target de app o en `ShieldConfigurationExtension` (nunca compilados con el SDK de iOS). En el simulador OFFLINE debe aparecer como **voluntario**.
3. **Solicitar el entitlement de distribución de Family Controls** a Apple (formulario de Family Controls en developer.apple.com). Es el camino crítico para TestFlight.
4. Ejecutar en un **iPhone físico** y seguir el plan de TESTING.md (sobre todo: OFFLINE con la app cerrada a la fuerza y tras reiniciar).
5. Ejecutar `scripts/verify.sh` y regenerar snapshots en el simulador para comparar con `docs/snapshots`.
6. Encargar la revisión profesional del contenido (CONTENT_GUIDELINES.md).
7. Con autorización del propietario: productos en App Store Connect y prueba en sandbox.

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
