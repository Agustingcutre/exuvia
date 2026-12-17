# Limitaciones conocidas

## Del entorno de desarrollo
1. **Sin Xcode ni simulador, y sin poder instalarlos** (poco espacio; la Mac no se va a cambiar). Toda compilación iOS va por GitHub Actions ([CI.md](CI.md)), cuyos flujos aún no se han ejecutado. La app no se ha ejecutado en iOS. El target de app, las extensiones y el asset catalog no se han compilado con el SDK de iOS. La extensión de Shield (`ManagedSettingsUI`) no se ha podido comprobar por tipos.
2. **Snapshots ≠ iOS**: renderizados en macOS con `ImageRenderer`; fuentes, safe areas y controles nativos difieren. Perfil y editor de rituales (Form) no auditados visualmente.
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
11. Sin TRIBE, widgets, Live Activity, Watch ni HealthKit.
12. Dynamic Type auditado solo en snapshots de macOS (tamaños de Apple aplicados por tabla); VoiceOver revisado en código pero no recorrido en un iPhone.
13. Política de privacidad y términos públicos no redactados (enlaces apuntan a URLs a definir).
