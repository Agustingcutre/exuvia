# Integraciones con wearables

Fuente: [SPEC.md §20, §22, §37](SPEC.md). Código: `ExuviaCore/Models/Wellness.swift`, `ExuviaCore/Engine/WellnessEngine.swift`, `ExuviaFeatures/Services/HealthKitProvider.swift`, `ExuviaFeatures/Profile/WellnessViews.swift`.

**EXUVIA funciona completa sin ningún wearable.** Sin datos, las recomendaciones usan solo lo que la persona declara (§43, caso 5; test `noDeviceAndNoDeclarationMeansPreferencesOnly`).

## Estado por proveedor
| Proveedor | Estado | Qué hay |
|---|---|---|
| Apple Health (incluye Apple Watch y apps que comparten con Salud) | Implementada, pendiente de prueba física | Lectura, escritura de entrenamientos, UI de conexión. Compila contra el SDK de iOS (Catalyst). No probado con datos reales |
| WHOOP | Pendiente de credenciales | Modelo de datos preparado. Falta: alta como desarrollador en WHOOP, `client_id`/`client_secret`, y el backend de EXUVIA que guarde el secreto. La app lo muestra como “Próximamente”, sin botón |
| Garmin, Oura, Fitbit, Polar, Samsung Health, Xiaomi | Planificada | Solo el protocolo `WellnessProvider`. Muchos llegan ya a través de Apple Health si el usuario lo activa en sus apps |
| Apple Watch como app propia (§21) | Planificada | |

No se afirma compatibilidad con ningún proveedor que no esté en la primera fila.

## Modelo multiproveedor
Cada `HealthMetric` lleva: tipo, valor, **unidad canónica**, periodo (`start`/`end`), **proveedor**, **fuente** (nombre del dispositivo o app que lo generó, p. ej. “Apple Watch, iPhone”), **método** cuando importa (VFC: `SDNN` en Apple Health, RMSSD en WHOOP), y **momento de lectura** (`fetchedAt`). La conexión (`WearableConnection`) guarda la última sincronización y el último error (texto corto, nunca la respuesta cruda).

- **Identidad estable**: proveedor + tipo + periodo. Leer otra vez el mismo día sustituye el valor (gana la lectura más reciente); no se acumula.
- **Retención**: 30 días en el dispositivo; lo más antiguo se descarta al sincronizar.
- **Sin mezclar métricas propietarias**: `providerRecovery` / `providerStrain` se guardan por proveedor y se interpretan en la escala de ese proveedor. No existe un índice EXUVIA que combine WHOOP Recovery, Oura Readiness o Garmin Body Battery.
- **Sin comparar métodos distintos**: la VFC solo se compara con la línea base del mismo proveedor y método (test `hrvMethodsAreNeverCompared`).
- **Sin doble conteo**: el sueño se calcula como **unión** de intervalos “dormido” de todas las fuentes (reloj y teléfono a la vez cuentan una vez); las siestas (12:00–18:00) no son noches. Los entrenamientos que EXUVIA escribe en Salud no se vuelven a leer como actividad externa.

## Motor de bienestar (§22)
Reglas deterministas y explicables (`WellnessEngine.hint`):

1. **La palabra de la persona manda.** “Con poca energía” hoy → día más suave. “Bien” o “Con energía” → no se cambia nada aunque los sensores digan otra cosa.
2. **Ninguna métrica sola decide.** Hacen falta **dos** señales del dispositivo que coincidan para sugerir un día más suave.
3. **Siempre contra la propia persona**, nunca contra normas poblacionales: mediana de los últimos 14 días, con al menos 5 muestras.

| Señal | Regla |
|---|---|
| Sueño corto | anoche < 80 % de lo habitual **y** al menos 1 h menos |
| VFC baja | último valor < 80 % de la línea base (mismo método) |
| FC en reposo alta | ≥ línea base + 5 lpm |
| Recuperación baja de WHOOP | < 34 % (banda baja de WHOOP, en su escala) |

Efecto en las recomendaciones: con “más suave” se omiten las actividades vigorosas, las moderadas bajan, y la movilidad, el yoga y la mente suaves suben con el motivo visible “Más suave hoy, como dijiste”. **Nunca** se dice que alguien está apto o no para entrenar, ni se diagnostica nada (§37).

## Apple Health: detalles
- **Permisos**: lectura de pasos, distancia, energía activa, minutos de ejercicio, FC en reposo, VFC (SDNN), frecuencia respiratoria, sueño y entrenamientos; escritura solo de entrenamientos. Se piden **solo** cuando la persona toca “Conectar Salud de Apple” (Perfil u onboarding, opcional).
- **HealthKit no dice qué lecturas se concedieron.** Por eso la app nunca muestra “denegado”: si no llega nada, dice “aún sin datos compartidos” y explica que el permiso se gestiona en Salud › Compartir.
- **Lectura**: estadísticas diarias (`HKStatisticsCollectionQuery`) de los últimos 15 días; sueño con todas las fases “dormido” (no “en cama”). Al abrir la app y al volver a primer plano, como mucho cada 15 min; “Volver a leer ahora” fuerza la lectura. Es **sincronización posterior**, no tiempo real.
- **Escritura**: al completar una actividad de ≥ 1 min, si hay permiso y el ajuste “Guardar actividades como entrenamientos” está activo. El id de la sesión va en `HKMetadataKeyExternalUUID` y se comprueba antes de escribir: nunca se duplica.
- **Desconectar** borra todo lo leído de Salud en EXUVIA; los permisos del sistema se retiran en la app Salud (la UI lo indica).
- **Configuración**: entitlement `com.apple.developer.healthkit` en `App/Exuvia.entitlements` y `Config/AppGroupOnly.entitlements`; textos `NSHealthShareUsageDescription` / `NSHealthUpdateUsageDescription` en `project.yml`, traducidos en `App/Resources/{en,es}.lproj/InfoPlist.strings`. HealthKit debe estar activado en el App ID (developer.apple.com) antes de la primera subida a TestFlight.

## WHOOP: plan (pendiente de credenciales)
Datos confirmados en la documentación pública de WHOOP (comprobar de nuevo antes de implementar, la API cambia de versión):
- OAuth 2.0 (authorization code): autorización `https://api.prod.whoop.com/oauth/oauth2/auth`, token `https://api.prod.whoop.com/oauth/oauth2/token`.
- Ámbitos: `read:recovery`, `read:cycles`, `read:sleep`, `read:workout`, `offline` (tokens de renovación).
- Recuperación, ciclos, sueño y entrenamientos en la API v2 (las rutas exactas varían entre fuentes: confirmarlas en developer.whoop.com/api); webhooks para avisar de datos nuevos.
- Fuentes: developer.whoop.com/docs/developing/user-data/recovery, developer.whoop.com/api.

Arquitectura prevista (nada de esto existe aún):
1. La app abre la autorización con `ASWebAuthenticationSession` y PKCE.
2. El **backend de EXUVIA** (función de Supabase) intercambia el código por tokens: el `client_secret` vive solo allí, nunca en la app ni en el repositorio.
3. El backend guarda los tokens cifrados por usuario (RLS), los renueva y recibe los webhooks.
4. La app pide al backend las métricas ya normalizadas como `HealthMetric` con `provider = .whoop`, `method = "RMSSD"` para la VFC y `providerRecovery` en la escala de WHOOP.
5. Desconectar revoca el token en WHOOP y borra lo almacenado.

Requisitos externos: cuenta de desarrollador WHOOP y aprobación de la app, backend desplegado, política de privacidad pública. Hasta entonces la UI no ofrece conectar WHOOP.

## Privacidad
Los datos de salud se quedan en el dispositivo (estado local). No se envían a analítica (el único evento es `wearable_connected` con el nombre del proveedor), no se comparten y no se mandan a modelos externos. “Borrar todos los datos” los elimina. Las normas de HealthKit prohíben usarlos para publicidad o venderlos; EXUVIA no lo hace.

## Verificación
- Tests (`WellnessTests`, 9): procedencia, deduplicación y retención, sin datos = solo preferencias, una señal no basta, dos sí, métodos de VFC separados, la palabra de la persona manda, unión de sueño y siestas, efecto en recomendaciones.
- Compilación del adaptador HealthKit contra el SDK de iOS vía Mac Catalyst.
- **Pendiente de prueba física**: permisos, lectura real con Apple Watch, escritura sin duplicados, comportamiento sin datos.
