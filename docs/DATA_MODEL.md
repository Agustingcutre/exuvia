# Modelo de datos

Fuente: `Packages/ExuviaKit/Sources/ExuviaCore/Models` y `State/AppState.swift`. Todo es `Codable`, `Sendable` y se guarda en un único JSON versionado (`AppState.currentSchemaVersion = 1`).

## AppState
| Campo | Tipo | Notas |
|---|---|---|
| profile | UserProfile? | id, createdAt, zona horaria, `evolutionSeed` (forma única del organismo) |
| onboarding | OnboardingState | etapa alcanzada, fecha de finalización |
| preferences | UserPreferences | objetivos, preferencias de actividad (nivel, material, limitaciones, intensidad), minutos/día para uno mismo, notificaciones, voz, hápticos, **consentimiento de analítica (false)**, recomendaciones descartadas, favoritas |
| screenTime | ScreenTimeReference? | **declarado** por el usuario: uso diario y objetivo |
| screenTimeCheckIns | [ScreenTimeCheckIn] | registros declarados posteriores → reducción **estimada** |
| screenTimePermission | ScreenTimePermissionState | notDetermined / approved / denied / unavailable |
| offlineSessions | [OfflineSession] | modo, intención, duración prevista, inicio/fin, estado, `restriction` (enforced/voluntary/noSelection), `origin` (manual/activity, esquema 2), actividad vinculada, eventos (incl. `extended`), reflexión |
| restrictionSchedules | [RestrictionSchedule] | esquema 2: nombre, modo, días (weekday de Calendar, 1 = domingo), inicio/fin `ClockTime` (hora local de pared), activo |
| wellness | WellnessState | esquema 2: conexiones (proveedor, última sincronización, último error, escribir entrenamientos), métricas `HealthMetric` (tipo, valor, unidad, periodo, proveedor, fuente, método, `fetchedAt`; 30 días) y registros de energía **declarados** |
| usageLimits | [AppUsageLimit] | esquema 2: nombre, minutos al día, activo. Las apps (tokens opacos) y la hora en que se alcanzó viven en el App Group, no aquí |
| dailyPlans | [DailyPlan] | esquema 2: plan opcional por día (14 días): momentos (mañana/tarde/noche) con actividad, OFFLINE o descanso, motivo y alternativas; oculto "hoy no". Lo hecho **no** se guarda: se deriva de las sesiones reales. `preferences.showsDailyPlan` lo desactiva |
| activitySessions | [ActivitySession] | actividad + versión, categoría, inicio/fin, estado, segundos activos, segmentos, OFFLINE vinculada, esfuerzo percibido, reflexión |
| inProgressGuidedSession | GuidedSessionState? | sesión guiada en curso para recuperación |
| intervals | [TimeIntervalRecord] | registros del Banco de Tiempo: id = id de origen, intervalo, origen, `source` (measured/declared/estimated), categoría, `withOffline` |
| rituals / ritualCompletions | | frecuencia daily / weekdays / timesPerWeek, minutos objetivo, categorías y modos vinculados, pausa, recordatorio; completados con id `ritualId|día|origen` (idempotente) |
| evolutionEvents | [EvolutionEvent] | puntos por dimensión y origen |
| lastSeenStage | EvolutionStage | garantiza que la etapa nunca retrocede |
| enrollments | [ProgramEnrollment] | estado active/paused/completed/left, días completados |
| achievements | [Achievement] | reservado |
| entitlement | SubscriptionEntitlement | derivado de transacciones StoreKit verificadas |

## Contenido (`content.json`)
`Exercise` (61), `GuidedActivity` (18) con `ActivityBlock`/`ActivityStep`, `ActivityCollection` (9), `TransformationProgram` (4) con `ProgramDay`. Cada pieza lleva `ContentReview` (estado `pending_professional_review` en todo el contenido actual) y `ExerciseMedia` (`.pending`: sin vídeo ni imagen; el reproductor lo indica).

## Separación de métricas (regla)
| Métrica | Origen | Dónde se ve |
|---|---|---|
| Tiempo OFFLINE | **medido** por EXUVIA (inicio/fin de sesión) | Banco de Tiempo, historial OFFLINE |
| Tiempo de actividad | **medido** (segundos activos) | Banco de Tiempo |
| Ritual manual | **declarado** | Banco de Tiempo (línea “Declarado por ti”) |
| Tiempo de pantalla | **declarado** por el usuario | Evolución › Tiempo de pantalla |
| Reducción de pantalla | **estimada** (declarado vs registros) | Solo ahí, rotulada como estimación |
| Energía de hoy | **declarada** | Hoy (“¿Cómo estás hoy?”), recomendaciones |
| Sueño, VFC, FC en reposo, pasos… | **medido** por el proveedor (Apple Health), con fuente y hora de lectura | Hoy (sueño), recomendaciones; nunca se suma al Banco de Tiempo |

El total del Banco de Tiempo es la **unión** de intervalos: una actividad hecha durante OFFLINE suma una vez (y se indica cuánto se solapó).

## Futuro (TRIBE)
`Friendship`, `Tribe`, `TribeMember`, `Challenge`, `ChallengeParticipant`, `GroupOfflineSession` existen como modelos (sin UI). Tablas y políticas RLS en `supabase/migrations/0001_initial_schema.sql`.

## Migraciones
`StateMigrations.migrate(data, from:)` transforma JSON versión a versión antes de decodificar. Un archivo con versión superior a la soportada lanza error y no se sobrescribe (test `refusesFutureSchema`).
