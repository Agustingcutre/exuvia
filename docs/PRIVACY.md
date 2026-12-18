# Privacidad

> Documento técnico interno. La política de privacidad pública debe redactarla y revisarla un profesional legal antes del lanzamiento (ver APP_STORE_CHECKLIST.md).

## Principios
- **Local-first**: todo el estado vive en el dispositivo (contenedor del App Group, con protección de archivos de iOS). Sin cuenta, sin servidor.
- **Mínimo**: no se piden nombre, email, edad ni ubicación.
- **Sin rastreo**: `NSPrivacyTracking = false`, sin SDKs de terceros, sin IDFA.

## Screen Time
EXUVIA usa la API oficial de Apple (FamilyControls, ManagedSettings, DeviceActivity) solo para **pausar apps durante una sesión OFFLINE**. La selección del usuario son tokens opacos: EXUVIA **no puede ver** qué apps son ni cuánto se usan, y no intenta averiguarlo. El “tiempo de pantalla” mostrado es el que el usuario declara, y se rotula como declarado; la reducción se rotula como estimada.

## Analítica
Desactivada por defecto. Solo con consentimiento explícito (onboarding o Perfil, revocable en cualquier momento). Eventos con nombre fijo y duraciones en tramos; nunca texto libre (intenciones, reflexiones), nunca selección de apps. Hoy el destino es la consola local: **no se envía nada** fuera del dispositivo. Conectar un proveedor exige actualizar esta página, el privacy manifest y la etiqueta de App Store.

## Derechos del usuario
- **Exportar**: Perfil › Exportar mis datos → JSON completo vía hoja de compartir.
- **Borrar**: Perfil › Borrar todos los datos (confirmación) → elimina estado, copia de seguridad, selección y escudos.
- Desinstalar la app borra todo.

## Datos de salud (Apple Health)
Opcionales, solo si la persona conecta Salud. Se leen y se guardan **en el dispositivo** (30 días), se usan solo para sugerir días más suaves y para mostrar el sueño de anoche con su fuente. No van a analítica (el evento `wearable_connected` solo lleva el nombre del proveedor), no se venden, no se usan para publicidad, no se envían a modelos externos. Desconectar borra lo leído; “Borrar todos los datos” también. Detalle: [WEARABLE_INTEGRATIONS.md](WEARABLE_INTEGRATIONS.md).

## Datos sensibles
Objetivos y limitaciones físicas declaradas se usan solo para filtrar actividades en el dispositivo. EXUVIA no es un producto sanitario y lo indica.

## Futuro (Supabase)
Si se activa la sincronización: opt-in, RLS por usuario en todas las tablas (`supabase/migrations`), reflexiones fuera de la sync salvo opción explícita, borrado de cuenta en cascada, región UE disponible. Claves nunca en el repositorio (configuración por xcconfig no versionado).

## Privacy manifest
`App/PrivacyInfo.xcprivacy`: sin datos recopilados, sin dominios de rastreo; API de razón requerida: UserDefaults (CA92.1 propia app, 1C8F.1 App Group).
