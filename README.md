# EXUVIA

**Leave your old self behind. · Less scrolling. More living.**

EXUVIA es una app iOS que ayuda a convertir tiempo de pantalla en tiempo de vida: sesiones **OFFLINE** que pausan las apps que elijas (Screen Time de Apple), actividades guiadas de cuerpo y mente, rituales, programas y un único sistema de progreso —**Evolución**— que crece con lo que vives. *Cuanto menos la uses, más vives.*

<p>
<img src="docs/snapshots/en-dark-02-today.jpg" width="190"> <img src="docs/snapshots/en-dark-07-offline-active.jpg" width="190"> <img src="docs/snapshots/en-dark-05-player-exercise.jpg" width="190"> <img src="docs/snapshots/en-dark-08-evolution.jpg" width="190">
</p>

> Capturas renderizadas con SwiftUI `ImageRenderer` en macOS (sin simulador). Son una aproximación de iOS: ver [docs/TESTING.md](docs/TESTING.md).

## Estado

Primera versión funcional del producto completo a nivel de código, verificada en lo que este entorno permite. **No se ha ejecutado todavía en un simulador ni en un iPhone** (la máquina de desarrollo no tiene Xcode). Detalle honesto por funcionalidad en [docs/DEVELOPMENT_STATUS.md](docs/DEVELOPMENT_STATUS.md) y bloqueos en [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md).

| Verificado aquí | Pendiente |
|---|---|
| 45 tests unitarios del dominio (Swift Testing) en verde | Ejecución en simulador y dispositivo |
| Paquete compila para macOS y Mac Catalyst (incluye el código iOS de FamilyControls/UIKit) | Compilar el target de app y la extensión de Shield con el SDK de iOS |
| 34 pantallas × EN/ES × oscuro/claro renderizadas y auditadas | Entitlement Family Controls de Apple para distribución |
| 504 textos de UI completos en EN y ES | Productos en App Store Connect; revisión profesional del contenido |

## Empezar

Requisitos: macOS con **Xcode 16+** y [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
```

```bash
open Exuvia.xcodeproj
```

Selecciona tu equipo en *Signing & Capabilities* (los tres targets), elige un iPhone y ejecuta. En el simulador OFFLINE funciona en modo voluntario; el bloqueo real de apps requiere un dispositivo físico (ver [docs/HANDOFF.md](docs/HANDOFF.md)).

**Sin Xcode** (el caso de esta Mac): la app se compila, se prueba en un simulador de iPhone y se sube a TestFlight desde GitHub Actions. Ver [docs/CI.md](docs/CI.md). En local, sin Xcode, puedes verificar el núcleo:

```bash
scripts/verify.sh
```

## Estructura

```
App/                    Target iOS (entrada, assets, entitlements, StoreKit config, privacy manifest)
Extensions/             DeviceActivityMonitor (fin automático de OFFLINE) y ShieldConfiguration
Packages/ExuviaKit/     Todo el producto, modular:
  ExuviaCore            dominio, motores, contenido, persistencia, analítica (Foundation)
  ExuviaDesign          sistema de diseño, marca, organismo generativo de Evolución
  ExuviaFeatures        pantallas, AppModel, servicios de plataforma, localización EN/ES
  ExuviaSnapshots       render de pantallas a PNG para auditoría visual
.github/workflows/      compilación iOS en la nube y subida manual a TestFlight
Config/                 opciones de exportación y entitlements para TestFlight
supabase/migrations/    esquema preparado (no desplegado) con RLS
scripts/                verify.sh, swiftpm.sh, check_strings.py, ci/
docs/                   documentación del producto, diseño, arquitectura y estado
project.yml             proyecto Xcode (XcodeGen)
```

## Documentación

[Spec (fuente de verdad)](docs/SPEC.md) · [Requisitos](docs/PRODUCT_REQUIREMENTS.md) · [Visión de producto](docs/PRODUCT_VISION.md) · [Dirección de arte](docs/ART_DIRECTION.md) · [Competencia](docs/COMPETITIVE_ANALYSIS.md) · [Sistema de diseño](docs/DESIGN_SYSTEM.md) · [Arquitectura](docs/ARCHITECTURE.md) · [Modelo de datos](docs/DATA_MODEL.md) · [Roadmap](docs/ROADMAP.md) · [Estado](docs/DEVELOPMENT_STATUS.md) · [Testing](docs/TESTING.md) · [Compilación en la nube](docs/CI.md) · [Contenido](docs/CONTENT_GUIDELINES.md) · [Privacidad](docs/PRIVACY.md) · [Seguridad](docs/SECURITY.md) · [Screen Time](docs/SCREEN_TIME_INTEGRATION.md) · [Wearables](docs/WEARABLE_INTEGRATIONS.md) · [Monetización](docs/MONETIZATION.md) · [App Store](docs/APP_STORE_CHECKLIST.md) · [Limitaciones](docs/KNOWN_LIMITATIONS.md) · [Traspaso](docs/HANDOFF.md) · [Guía para agentes](CLAUDE.md)
