# CLAUDE.md — guía para agentes y colaboradores

## Qué es
EXUVIA, app iOS (SwiftUI, iOS 17+). Filosofía: *cuanto menos la uses, más vives*.

**Fuente de verdad: `docs/SPEC.md`** (especificación maestra del propietario). Si el código o un documento la contradice, manda la spec. `docs/PRODUCT_REQUIREMENTS.md` la traduce a requisitos con estado; `docs/PRODUCT_VISION.md` resume la filosofía; `docs/ART_DIRECTION.md` explica el porqué visual; `docs/SECURITY.md`, los secretos y el modelo de amenazas. Léelos antes de diseñar nada nuevo.

## Comandos
- `scripts/verify.sh` — todo lo verificable sin Xcode: strings, tests, build macOS, build Mac Catalyst, snapshots.
- `scripts/swiftpm.sh test` / `build` / `catalyst` — `swift` con los workarounds del toolchain (ver abajo).
- `Packages/ExuviaKit/.build/debug/ExuviaSnapshots <dir> [--quick] [--only nombre]` — renderiza pantallas a PNG.
- `python3 scripts/check_strings.py` — claves de UI completas en EN y ES.
- Sin Xcode, iOS real: `.github/workflows/ios.yml` (compila, tests en simulador, capturas) y `testflight.yml` (manual). Ver `docs/CI.md`.
- Con Xcode: `xcodegen generate`; tests en iOS con `xcodebuild test -scheme ExuviaKit-Package` dentro de `Packages/ExuviaKit`.

## Toolchain de esta máquina
Solo Command Line Tools (sin Xcode, sin simulador), y el propietario no puede instalar Xcode en ella: todo lo que necesite el SDK de iOS va por GitHub Actions. Dos defectos del CLT se esquivan en `scripts/swiftpm.sh` **sin tocar archivos del sistema**: interfaces privadas obsoletas de PackageDescription (`SWIFTPM_CUSTOM_LIBS_DIR`) y un `module.modulemap` duplicado (overlay VFS). No “arregles” el sistema borrando esos archivos.

## Arquitectura (resumen)
- `ExuviaCore`: puro Foundation, determinista, testeado. Toda mutación de progreso pasa por `ProgressLedger` (idempotente por id de origen). El tiempo se deriva de fechas de referencia, nunca de contadores.
- `ExuviaDesign`: tokens (`Palette`, `Space`, `Radius`, `Motion`), tipografía, marca, componentes. Usa `ExScrollView`/`ExSegmented`/`ExTextField` en vez de `ScrollView`/`Picker(.segmented)`/`TextField` para que las pantallas se puedan renderizar en snapshots.
- `ExuviaFeatures`: `AppModel` (@Observable, único store) + pantallas. Código iOS-only detrás de `#if os(iOS)`.

## Reglas permanentes
- Nunca mostrar datos simulados como reales. Separar siempre medido / declarado / estimado; no contar dos veces (unión de intervalos).
- Nunca simular el bloqueo como real: si no hay permiso o selección, OFFLINE es **voluntario** y la UI lo dice.
- Cada motivo de bloqueo (sesión OFFLINE, actividad, horario) usa su **propio** `ManagedSettingsStore` con nombre (`RestrictionReason.storeName`). Terminar un motivo solo borra su almacén; nunca `clearAllSettings` global salvo “Borrar todos los datos”. Ver `docs/SCREEN_TIME_INTEGRATION.md`.
- Wearables: cada métrica lleva proveedor, fuente, unidad, fecha y última sincronización. No mezclar métricas propietarias (WHOOP Recovery ≠ Oura Readiness) en un índice inventado. Ninguna métrica autoriza médicamente a entrenar. EXUVIA funciona completa sin wearable. Ver `docs/WEARABLE_INTEGRATIONS.md`.
- No leer ni transmitir datos de Screen Time por métodos no autorizados. No secretos en el repo.
- No activar cobros reales ni publicar sin autorización explícita del propietario.
- Sin botones que no hagan nada. Sin dark patterns. La Evolución no castiga ni premia el exceso.
- Contenido nuevo: `ExuviaCore/Resources/content.json`, bilingüe, `pending_professional_review` hasta revisión real. Sin media sin licencia.
- Todo texto de UI con `L("clave")` y entrada en `Resources/{en,es}.lproj/Localizable.strings`. Español neutro (tú).
- Tras cambios visuales: renderiza snapshots y míralos antes de dar por buena una pantalla. Compilar no basta. Incluye `--type-size ax3`.
- Texto siempre escalable: `textStyle` o `scaledFont`, nunca `.font(.system(size:))` fijo; `@ExScaledMetric`, no `@ScaledMetric`. Ver “Accesibilidad” en `docs/DESIGN_SYSTEM.md`.
- No eliminar tests para que algo pase. Commits por etapa con mensaje claro.

## Estado y traspaso
`docs/DEVELOPMENT_STATUS.md` (estado por funcionalidad, etiquetas honestas) y `docs/HANDOFF.md` (siguientes pasos).
