# Análisis competitivo

Fuente: [SPEC.md §5](SPEC.md).

> **Alcance honesto.** Este análisis es de **posicionamiento**: se basa en cómo estos productos se presentan públicamente y en conocimiento general, **no** en una evaluación reciente de cada app instalada. No incluye precios, cifras de usuarios ni de retención, porque cambian y no se han verificado. Antes de usarlo para decisiones de precio o marketing, hay que revisar cada app en la App Store del mercado objetivo (estado: **Planificada**). No se copia ninguna interfaz, activo ni funcionalidad protegida.

## Mapa
| Grupo | Productos | Qué resuelven | Qué no |
|---|---|---|---|
| Bloqueo y bienestar digital | Opal, Jomo, Roots (no verificado), Forest | Reducir el uso del móvil: bloqueos, sesiones de enfoque, horarios, gamificación (Forest: un árbol que crece si no tocas el móvil) | Qué hacer con el tiempo recuperado |
| “Haz ejercicio para desbloquear” | Fitlock, Steppin, PauseHer (según la spec; detalles no verificados) | Convertir pasos o ejercicio en tiempo de pantalla | Tratan el móvil como el premio: es justo lo que EXUVIA rechaza |
| Hábitos | Fabulous, Finch | Rutinas diarias, acompañamiento emocional (Finch con una mascota) | Bloqueo real; experiencias guiadas de cuerpo completas |
| Entrenamiento guiado | Nike Training Club | Biblioteca de entrenamientos de alta calidad | Desconexión digital, mente, descanso |
| Mente | Headspace, Calm | Meditación, sueño, audio de calidad | Movimiento; bloqueo de apps |
| Wearables | WHOOP, Oura | Medición fisiológica y puntuaciones propias (Recovery, Readiness) | Qué hacer hoy, fuera del entrenamiento; dependen del dispositivo |

## Dónde se diferencia EXUVIA
1. **Integra lo que otros separan**: bloqueo real + experiencia guiada + contexto fisiológico + evolución artística, en un único gesto (empezar una actividad ya pausa las apps, §13).
2. **Invierte la lógica de recompensa**: el teléfono nunca es el premio. No hay “desbloquea Instagram con 20 sentadillas”. El tiempo recuperado vale por sí mismo y se muestra como tal (Banco de Tiempo).
3. **Honestidad de datos como rasgo de marca**: separa medido / declarado / estimado, dice la fuente y la hora de cada métrica, no inventa índices que mezclen WHOOP y Oura, no simula bloqueos. Muchos productos del grupo de bloqueo hablan de “horas ahorradas” sin decir cómo se calculan.
4. **Funciona sin wearable** y sin cuenta: menor barrera que WHOOP u Oura, y los complementa en vez de competir.
5. **Estética adulta**: frente a mascotas (Finch), árboles (Forest) o la estética deportiva (NTC), EXUVIA apuesta por el diseño editorial y generativo (ver [ART_DIRECTION.md](ART_DIRECTION.md)).
6. **Sin castigo**: la Evolución no se pierde por un mal día ni premia el exceso; muchas apps de hábitos dependen de rachas que castigan.

## Riesgos
- **Opal y similares** ya tienen marca en “bloqueo premium”; EXUVIA debe ganar en lo que pasa *durante* el bloqueo, no en el bloqueo en sí.
- **Profundidad de contenido**: NTC, Headspace y Calm tienen bibliotecas profesionales enormes. El contenido de EXUVIA es un borrador pendiente de revisión profesional; necesita calidad, no cantidad, antes del lanzamiento.
- **Dependencia de Apple**: FamilyControls requiere un entitlement de distribución que Apple concede caso a caso. Sin él, OFFLINE es voluntario.
- **Fatiga de suscripción**: la parte gratuita debe ser completa y útil por sí sola (ver [MONETIZATION.md](MONETIZATION.md)).

## Qué estudiar después (para la revisión en dispositivo)
Para cada app: onboarding (número de pantallas, cuándo piden permisos y pago), navegación, qué es gratis y qué es premium, cómo presentan los datos, notificaciones y cómo terminan una sesión. Registrar hallazgos aquí con fecha y versión de la app.
