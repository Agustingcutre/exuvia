# Arquitectura

## Módulos
```
App (iOS target, fino) ──► ExuviaFeatures ──► ExuviaDesign ──► ExuviaCore
Extensions/DeviceActivityMonitor  (solo frameworks del sistema + App Group)
Extensions/ShieldConfiguration    (ManagedSettingsUI)
ExuviaSnapshots (herramienta de desarrollo, macOS) ──► los tres módulos
```
- **ExuviaCore** — Foundation pura, sin UI. Modelos, motores, contenido, persistencia, analítica. Determinista y cubierto por tests.
- **ExuviaDesign** — SwiftUI: tokens, tipografía, marca, componentes, arte generativo.
- **ExuviaFeatures** — `AppModel` y pantallas. Servicios de plataforma (Screen Time, StoreKit 2, notificaciones, voz, hápticos) detrás de protocolos; el código solo-iOS está en `#if os(iOS)` y se comprueba compilando para Mac Catalyst.

Swift 5 language mode, Swift Concurrency (`@MainActor` para estado de UI), Observation (`@Observable`), Swift Charts, Canvas.

## Estado y flujo de datos
- `AppState` (Codable, versionado) es la única fuente de verdad local. `AppModel` lo expone y ofrece métodos de intención (`startOffline`, `finishActivity`, `logRitual`, `enroll`…).
- Toda mutación de progreso pasa por **`ProgressLedger`**, que es idempotente por id de origen: registrar dos veces la misma sesión no duplica tiempo, rituales ni puntos de Evolución. Devuelve `DomainEvent`s que `AppModel` traduce a analítica, momentos y hápticos.
- Hoy, Banco de Tiempo, Rituales, Programas y Evolución se **derivan** del estado (no hay contadores paralelos que puedan divergir).

## Motores (ExuviaCore/Engine)
| Motor | Responsabilidad |
|---|---|
| `SessionPlanBuilder` | Aplana bloques/series/lados/rondas en segmentos (cuenta atrás 3 s, transición 5 s, cambio de lado 5 s, descansos; nunca termina en descanso). |
| `GuidedSessionEngine` | Máquina de estados Ready → Countdown → Active/Resting/Transitioning ⇄ Paused → Completed/Cancelled/Interrupted. El tiempo se deriva de fechas de referencia (`tick` recupera segmentos perdidos); `GuidedSessionRecovery` reconcilia tras cierre de la app (gracia de 15 min; pausa caducada a las 6 h). |
| `OfflineEngine` | Sesiones de 5 min a 12 h; estado de restricción `enforced / voluntary / noSelection`; reconciliación al volver (sesión vencida, permiso revocado). < 60 s no cuenta. |
| `TimeBank` | Unión de intervalos por barrido con prioridad actividad > OFFLINE: el tiempo solapado cuenta una vez. Semana/mes/día, por bucket, por día, medido vs declarado. |
| `EvolutionEngine` | Puntos por minuto con saturación (45 min), tope de 40 por día y dimensión, +6 día activo, +4 equilibrio. Umbrales 0/60/220/520/1000. Nunca retrocede (`lastSeenStage`). |
| `RecommendationEngine` | Filtros duros (tiempo, premium, descartadas 3 días, material, limitaciones, nivel, recuperación tras intenso) + puntuación con razón explicada. `SessionGenerator` arma calentamiento/principal/vuelta a la calma con PRNG determinista (SplitMix64). |
| `RitualEngine` / `ProgramEngine` | Frecuencias diaria/días/flexible, cumplimiento parcial, autocompletado por actividad u OFFLINE vinculados; programas con días que no caducan, pausa, abandono sin penalización, hitos. |

## OFFLINE y Screen Time
Detalle completo en [SCREEN_TIME_INTEGRATION.md](SCREEN_TIME_INTEGRATION.md).

`RestrictionEngine` (ExuviaCore, puro) decide qué motivos de bloqueo (`RestrictionReason`: sesión o horario) deben estar vigentes; `RestrictionScheduleEngine` calcula franjas de horarios recurrentes; `ImmersiveOfflinePolicy` fija la duración y ampliación de las sesiones que abre una actividad.

`RestrictionController` (protocolo) con tres implementaciones:
- `FamilyControlsRestrictionController` (dispositivo): `AuthorizationCenter` (.individual), selección con `FamilyActivityPicker` guardada en el App Group, **un `ManagedSettingsStore` con nombre por motivo** (`exuvia.session.<id>`, `exuvia.schedule.<id>`), monitores DeviceActivity con el mismo nombre y reconciliación que borra cualquier almacén sin motivo. La extensión **DeviceActivityMonitor** aplica los horarios en `intervalDidStart` y borra el almacén correspondiente en `intervalDidEnd`, aunque la app esté cerrada o el teléfono se haya reiniciado.
- `SimulatorRestrictionController`: sin bloqueo; sesiones voluntarias.
- `UnavailableRestrictionController`: macOS/tests.
Nunca se simula un bloqueo: el estado de restricción se guarda en la sesión y la UI lo muestra.

## Persistencia
`FileStore`: JSON en el contenedor del App Group, escritura atómica, copia `.bak`, protección de archivos en iOS, cabecera con `schemaVersion` y `StateMigrations`. Un estado de una versión futura no se sobrescribe (se rechaza). `InMemoryStore` para tests y snapshots. Supabase (opcional, futuro): `supabase/migrations/0001_initial_schema.sql` con RLS.

## Contenido
`content.json` (esquema 1) en recursos de ExuviaCore, validado por `ContentValidator` en tests y al arrancar: ids únicos, ambos idiomas, duraciones coherentes con la categoría y con el plan (±35 %), advertencias de seguridad en actividades físicas, referencias válidas, días de descanso en programas de cuerpo ≥ 7 días.

## Localización
UI: `L("clave")` sobre `Localizable.strings` (en, es) de ExuviaFeatures; `scripts/check_strings.py` verifica cobertura y especificadores de formato. Contenido: `LocalizedText {en, es}`. Formato de fechas/números con `L10n.locale`.

## Analítica
`AnalyticsSink` agnóstico de proveedor. `ConsentingAnalytics` descarta todo sin consentimiento (desactivado por defecto). Eventos con nombres fijos y duraciones en buckets, sin texto libre ni identificadores de contenido personal. Hoy el sink de producción es `ConsoleAnalytics` (no envía nada fuera del dispositivo).

## Decisiones registradas
1. **Paquete SwiftPM + XcodeGen** en lugar de un .xcodeproj versionado: diffs legibles y compilación del núcleo sin Xcode.
2. **Local-first** sin backend obligatorio: la app funciona sin cuenta; Supabase queda preparado.
3. **Estado único derivado** en vez de contadores: evita inconsistencias entre Hoy, Banco de Tiempo y Evolución.
4. **Tiempo por fechas de referencia**: robusto ante suspensión, cierre y reinicio.
5. **Renderizado de snapshots con ImageRenderer** para auditar diseño sin simulador; contenedores con modo estático (`exStaticRendering`) porque ImageRenderer no dibuja vistas nativas.
6. **`DimensionKind`** en lugar de `Dimension` para no colisionar con `Foundation.Dimension`.
7. **Swift 5 language mode** con concurrencia explícita, para no bloquear en avisos de Swift 6 estricto mientras se estabiliza la base.
