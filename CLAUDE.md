# CLAUDE.md — guía para agentes y colaboradores

## Qué es
EXUVIA, app iOS (SwiftUI, iOS 17+). Filosofía: *cuanto menos la uses, más vives*. Lee `docs/PRODUCT_VISION.md` antes de diseñar nada nuevo.

## Comandos
- `scripts/verify.sh` — todo lo verificable sin Xcode: strings, tests, build macOS, build Mac Catalyst, snapshots.
- `scripts/swiftpm.sh test` / `build` / `catalyst` — `swift` con los workarounds del toolchain (ver abajo).
- `Packages/ExuviaKit/.build/debug/ExuviaSnapshots <dir> [--quick] [--only nombre]` — renderiza pantallas a PNG.
- `python3 scripts/check_strings.py` — claves de UI completas en EN y ES.
- Con Xcode: `xcodegen generate` y luego `xcodebuild test -scheme Exuvia -destination 'platform=iOS Simulator,name=iPhone 16'`.

## Toolchain de esta máquina
Solo Command Line Tools (sin Xcode, sin simulador). Dos defectos del CLT se esquivan en `scripts/swiftpm.sh` **sin tocar archivos del sistema**: interfaces privadas obsoletas de PackageDescription (`SWIFTPM_CUSTOM_LIBS_DIR`) y un `module.modulemap` duplicado (overlay VFS). No “arregles” el sistema borrando esos archivos.

## Arquitectura (resumen)
- `ExuviaCore`: puro Foundation, determinista, testeado. Toda mutación de progreso pasa por `ProgressLedger` (idempotente por id de origen). El tiempo se deriva de fechas de referencia, nunca de contadores.
- `ExuviaDesign`: tokens (`Palette`, `Space`, `Radius`, `Motion`), tipografía, marca, componentes. Usa `ExScrollView`/`ExSegmented`/`ExTextField` en vez de `ScrollView`/`Picker(.segmented)`/`TextField` para que las pantallas se puedan renderizar en snapshots.
- `ExuviaFeatures`: `AppModel` (@Observable, único store) + pantallas. Código iOS-only detrás de `#if os(iOS)`.

## Reglas permanentes
- Nunca mostrar datos simulados como reales. Separar siempre medido / declarado / estimado; no contar dos veces (unión de intervalos).
- Nunca simular el bloqueo como real: si no hay permiso o selección, OFFLINE es **voluntario** y la UI lo dice.
- No leer ni transmitir datos de Screen Time por métodos no autorizados. No secretos en el repo.
- No activar cobros reales ni publicar sin autorización explícita del propietario.
- Sin botones que no hagan nada. Sin dark patterns. La Evolución no castiga ni premia el exceso.
- Contenido nuevo: `ExuviaCore/Resources/content.json`, bilingüe, `pending_professional_review` hasta revisión real. Sin media sin licencia.
- Todo texto de UI con `L("clave")` y entrada en `Resources/{en,es}.lproj/Localizable.strings`. Español neutro (tú).
- Tras cambios visuales: renderiza snapshots y míralos antes de dar por buena una pantalla. Compilar no basta.
- No eliminar tests para que algo pase. Commits por etapa con mensaje claro.

## Estado y traspaso
`docs/DEVELOPMENT_STATUS.md` (estado por funcionalidad, etiquetas honestas) y `docs/HANDOFF.md` (siguientes pasos).
