# Integración con Screen Time (OFFLINE)

Cómo EXUVIA bloquea apps de verdad con las APIs oficiales de Apple, qué puede y qué no puede hacer, y cómo se prueba. Spec: §12, §13, §14 y casos 1–3, 9 y 11 de §43.

## Frameworks y permisos

| Pieza | Uso en EXUVIA | Dónde |
|---|---|---|
| FamilyControls · `AuthorizationCenter` | Autorización **individual** (`.individual`, iOS 16+). El usuario la concede desde la app; puede revocarla en Ajustes. | `FamilyControlsRestrictionController.requestAuthorization` |
| FamilyControls · `FamilyActivityPicker` | Selector oficial de apps, categorías y webs. Devuelve **tokens opacos**: EXUVIA nunca ve nombres de apps ni estadísticas de uso. | `ExuviaActivityPicker` |
| ManagedSettings · `ManagedSettingsStore(named:)` | Escudos. **Un almacén por motivo de bloqueo** (ver abajo). | app y extensión DeviceActivityMonitor |
| DeviceActivity · `DeviceActivityCenter` / `DeviceActivityMonitor` | Fin automático de sesiones y horarios recurrentes, aunque la app esté cerrada o el teléfono se haya reiniciado. | app + `Extensions/DeviceActivityMonitor` |
| ManagedSettingsUI · `ShieldConfigurationDataSource` | Pantalla de escudo con identidad EXUVIA (EN/ES). | `Extensions/ShieldConfiguration` |
| ShieldActionExtension | **No implementada.** El escudo solo ofrece cerrar; no hay navegación a EXUVIA desde él (§14 pide no prometerla). | — |
| DeviceActivityReport | **No implementada.** Sería la única forma de *mostrar* uso medido, y solo dentro de una vista de la extensión: los datos no llegan a la app. Por eso el tiempo de pantalla es **declarado** por el usuario. | — |

Entitlement: `com.apple.developer.family-controls` en la app y en las dos extensiones (más el App Group `group.app.exuvia.shared`). Funciona en desarrollo en un iPhone; **para TestFlight y App Store hay que solicitar a Apple la versión de distribución** (Pendiente de autorización externa). El flujo de TestFlight usa `Config/AppGroupOnly.entitlements` mientras tanto: esa compilación no bloquea y la app lo dice.

## Motivos de bloqueo (§13, “Arquitectura”)

Una app puede estar bloqueada a la vez por varios motivos. Cada motivo es un `RestrictionReason` (ExuviaCore) con nombre estable:

| Motivo | Nombre del almacén | Monitor DeviceActivity | Termina |
|---|---|---|---|
| Sesión OFFLINE manual | `exuvia.session.<uuid>` | `exuvia.session.<uuid>` (único, ≥ 15 min) | al pulsar Terminar o al llegar su fin |
| Sesión automática de una actividad | `exuvia.session.<uuid>` (origen `activity`) | igual | con la actividad (completada, terminada antes, cancelada o abandonada) |
| Horario recurrente | `exuvia.schedule.<uuid>` | `exuvia.schedule.<uuid>` (diario) o `….<díaSemana>` (uno por día elegido), repetitivos | en cada fin de franja |
| Límite diario alcanzado | `exuvia.limit.<uuid>` | `exuvia.limit.<uuid>` (00:00–23:59, repetitivo, con un evento de umbral) | al empezar el día siguiente, o al pausar o borrar el límite |

iOS escuda la **unión** de todos los almacenes con nombre. Terminar un motivo borra **solo su almacén**, así que el resto sigue vigente sin lógica adicional. Esto cubre el caso 3 de §43 (actividad + horario) y está probado en `RestrictionTests.activityEndingKeepsScheduleInForce`.

`clearAllSettings()` sobre todos los almacenes solo ocurre en “Borrar todos los datos”.

## Modo inmersivo automático (§13)

- Preferencia `automaticOfflineDuringActivities` (activa por defecto; Perfil → “Pausar apps durante las actividades”).
- Al empezar una actividad guiada (`PlayerContainer`):
  1. si ya hay una sesión OFFLINE activa, la actividad se **vincula** a ella y esa sesión sigue después;
  2. si no, y el modo automático está disponible (permiso concedido + apps elegidas), se inicia una sesión con origen `activity`, duración = plan + 15 min de margen (máx. 3 h);
  3. si no está disponible, la actividad empieza igual y el reproductor dice “Apps sin pausar · configura OFFLINE” (regla 14). Nunca se crea una sesión “voluntaria” automática que pueda confundirse con un bloqueo.
- Pausas largas: cada 30 s el reproductor comprueba si la actividad va a durar más que su sesión y la **amplía** (`ImmersiveOfflinePolicy.extendedPlannedSeconds`). Las sesiones manuales no se amplían nunca.
- Al terminar la actividad de cualquier forma, `endImmersion` cierra **solo** la sesión que la actividad creó (regla 10).
- Salir de la app o apagar la pantalla no cancela nada: el escudo es del sistema (reglas 3–4).
- Interfaz: con el modo automático disponible, Today y la ficha de actividad muestran un único botón “Empezar” y la línea “Las apps que elegiste se pausan durante esta sesión”. Sin él, se ofrece además “Empezar con OFFLINE”.

## Horarios recurrentes (§12)

- Modelo `RestrictionSchedule`: nombre, modo, días (weekday de `Calendar`: 1 = domingo, igual que DeviceActivity), inicio y fin como `ClockTime` (hora local de pared, no `Date`). Si fin ≤ inicio, la franja cruza la medianoche y pertenece al día en que empieza.
- Reglas puras en `RestrictionScheduleEngine` (ventana activa, próxima ventana, validación). Probadas con cambio de horario (Europa/Madrid, 29-03-2026): la noche dura 8 h reales y termina a las 07:00 locales.
- Límites del sistema: franjas ≥ 15 min; el número de actividades monitorizadas por app es limitado, así que EXUVIA reserva 19 (un horario diario usa 1, uno por días usa 1 por día) y deja 1 para la sesión en curso. **Verificar el límite exacto en dispositivo.**
- Registro: `syncSchedules` registra monitores repetitivos y detiene los de horarios borrados o pausados. La extensión aplica el escudo en `intervalDidStart` leyendo la selección del App Group y lo borra en `intervalDidEnd`.
- Si una franja ya está abierta cuando se crea o se reanuda el horario, la app aplica el escudo directamente (la reconciliación lo hace).
- Sin permiso o sin apps elegidas, el horario se guarda y la lista dice “Guardado, sin activar”.

## Límites diarios (§12)

- Modelo `AppUsageLimit`: nombre, minutos al día (5–240, de 5 en 5), activo. Cada límite tiene **sus propias apps**, elegidas con `FamilyActivityPicker` y guardadas como tokens opacos en el App Group (`exuvia.limit.selection.<uuid>`), no en el estado de la app. EXUVIA guarda solo cuántas son, nunca cuáles.
- Registro (`syncLimits`): un monitor repetitivo 00:00–23:59 por límite activo con apps, con un `DeviceActivityEvent` cuyo umbral son los minutos del límite. En iOS 17.4+ con `includesPastActivity: true`, para que un límite creado por la tarde cuente el uso de todo el día. Solo se vuelve a registrar si cambia la configuración (huella de minutos + apps), porque reiniciar un monitor puede poner a cero la cuenta.
- **iOS cuenta el tiempo, no EXUVIA.** Al llegar al umbral, la extensión recibe `eventDidReachThreshold`, escuda las apps del límite en su almacén y anota la hora (`exuvia.limit.reachedAt.<uuid>`). Es la única información de uso que EXUVIA recibe: que el límite se alcanzó, y cuándo.
- Al empezar el día (`intervalDidStart`) la extensión borra el almacén y la hora. Si la extensión no llegara a ejecutarse, la reconciliación de la app hace lo mismo: un límite alcanzado otro día no se espera (`UsageLimitEngine.pausedUntil`).
- `intervalDidEnd` (23:59) **no** levanta el escudo, para que dure hasta la medianoche.
- Pausar o borrar el límite libera sus apps al momento (caso 11): la persona siempre recupera el control, gratis.
- Los horarios y los límites comparten el presupuesto de 19 monitores.
- Sin permiso, el límite se puede crear, pero la UI dice que necesita el permiso de Tiempo de uso y que solo funciona en un iPhone; nunca se muestra como activo.

## Recuperación (reglas 12–13)

`AppModel.reconcile()` se ejecuta al abrir la app y al volver a primer plano:

1. sesiones vencidas → se cierran con su duración real;
2. permiso revocado → la sesión pasa a voluntaria y se registra el evento (caso 9);
3. sesión automática cuya actividad ya no existe → se cierra;
4. `RestrictionEngine.expected(...)` calcula qué motivos deben estar vigentes; el controlador borra **cualquier almacén escrito alguna vez** (lista en el App Group) que no esté en ese conjunto, borra el almacén anterior al esquema 2 (`exuvia.offline`) y aplica las franjas abiertas.

Además, cada sesión tiene un monitor DeviceActivity con su fin: aunque la app no vuelva a abrirse, la extensión borra su almacén. Resultado: no puede quedar un bloqueo sin motivo más allá del fin previsto (+ hasta 15 min en sesiones cortas, ver KNOWN_LIMITATIONS).

## Qué siempre queda disponible (regla 7, caso 11)

Los escudos de ManagedSettings no afectan a Teléfono, llamadas de emergencia ni a la propia EXUVIA. Terminar una sesión o un horario es siempre gratuito y está a un toque (sesión) o dos (horario). Ninguna compra es necesaria para recuperar el control.

## Cómo se verifica

| Qué | Cómo | Estado |
|---|---|---|
| Reglas (motivos, horarios, DST, límites, ampliación, migración) | `swift test` (`RestrictionTests`, `UsageLimitTests`) | Implementada y verificada |
| Límites diarios: aviso de iOS al umbral, pausa hasta medianoche, cuenta del uso previo del día | iPhone físico | Pendiente de prueba física |
| Código FamilyControls/DeviceActivity de la app | `scripts/swiftpm.sh catalyst` (tipos contra frameworks iOS) | Compila |
| Extensiones | `scripts/typecheck_extensions.sh` y build de dispositivo en CI | Compilan (tipos) |
| Bloqueo real, horarios con la app cerrada, reinicio | iPhone físico con el entitlement de desarrollo; plan en TESTING.md | Pendiente de prueba física |
| Distribución | Solicitud del entitlement a Apple | Pendiente de autorización externa |
