# Limitaciones conocidas

## Del entorno de desarrollo
1. **Sin Xcode ni simulador, y sin poder instalarlos** (poco espacio; la Mac no se va a cambiar). Toda compilación iOS va por GitHub Actions ([CI.md](CI.md)); desde el commit 696294a compila y pasa los tests en el simulador de iOS y arranca en él. Aún no se ha ejecutado en un iPhone real. Las extensiones se comprueban por tipos contra los frameworks iOS de Catalyst (`scripts/typecheck_extensions.sh`).
2. **Snapshots ≠ iOS**: renderizados en macOS con `ImageRenderer`; fuentes, safe areas y controles nativos difieren. Perfil (incluida la sección Dispositivos) y editor de rituales (Form) no auditados visualmente.
3. Command Line Tools con dos defectos esquivados en `scripts/swiftpm.sh` (no se tocaron archivos del sistema).

## De plataforma / externas
4. **Family Controls**: el bloqueo real necesita el entitlement `com.apple.developer.family-controls`. En desarrollo funciona en dispositivo; para TestFlight/App Store hay que solicitar la distribución a Apple (puede tardar semanas). En simulador OFFLINE es voluntario.
5. **DeviceActivity** exige intervalos ≥ 15 min: en sesiones más cortas el fin automático lo programa la app con margen (el monitor se fija a 15 min) y la notificación/reconciliación termina la sesión; si la app está cerrada, los escudos de una sesión de 5 min pueden durar hasta 15 min. Pendiente de validar en dispositivo y, si molesta, limitar el mínimo con bloqueo a 15 min.
6. **Screen Time no se lee**: Apple no permite leer el uso a terceros fuera de `DeviceActivityReport` (que solo se puede mostrar, no exportar). Por eso el uso es declarado y la reducción estimada.
7. **StoreKit**: sin productos en App Store Connect; en un dispositivo sin la configuración `.storekit` el paywall muestra “no disponible”.
8. Voz (`AVSpeechSynthesizer`) depende de las voces instaladas; la calidad varía.

## De producto
9. Contenido pendiente de revisión profesional; sin vídeos/imágenes de ejercicios.
10. Sin sincronización entre dispositivos ni copia en la nube (solo exportación JSON).
11. Sin TRIBE, widgets, Live Activity ni app de Watch. WHOOP pendiente de credenciales y backend; otros wearables, planificados.
12. Dynamic Type auditado solo en snapshots de macOS (tamaños de Apple aplicados por tabla); VoiceOver revisado en código pero no recorrido en un iPhone.
13. Política de privacidad y términos públicos no redactados (enlaces apuntan a URLs a definir).
14. **Horarios y DeviceActivity**: iOS limita cuántas actividades puede vigilar una app. EXUVIA reserva 19 (un horario diario usa 1; uno por días, 1 por día) y lo avisa al guardar. El límite exacto y el comportamiento de franjas que cruzan la medianoche con días concretos deben verificarse en dispositivo.
15. **Límites diarios por app**: implementados, pero el conteo es de iOS y no se ha probado en un iPhone. En versiones de iOS anteriores a 17.4 un límite cuenta desde que se crea o se modifica, no desde el inicio del día. Se conocen informes de desarrolladores de umbrales que se disparan antes de tiempo en algunas versiones de iOS: verificar en dispositivo.
17. **HealthKit no revela permisos de lectura**: si la persona no comparte nada, EXUVIA solo puede decir “aún sin datos”, nunca “denegado”. La lectura es posterior (al abrir la app), no en tiempo real. HealthKit debe activarse en el App ID antes de subir a TestFlight, o la firma fallará.
16. **Sin `ShieldActionExtension`**: el escudo solo permite cerrar la app bloqueada; no abre EXUVIA ni ofrece “5 minutos más”. Es deliberado (§14: no prometer lo que la API no garantiza y no avergonzar).
