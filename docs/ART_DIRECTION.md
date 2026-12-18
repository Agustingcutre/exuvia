# Dirección de arte

Fuente: [SPEC.md §7](SPEC.md). Los tokens y componentes concretos están en [DESIGN_SYSTEM.md](DESIGN_SYSTEM.md); este documento explica **por qué** se ven así y cómo decidir lo nuevo.

## Idea central: la muda
*Exuvia* es la piel que queda cuando un ser crece y la abandona. Toda la identidad sale de ahí: una forma que se abre, algo vivo que asciende, capas que se desprenden. Nada de trofeos, rachas en llamas ni mascotas: la transformación es lenta, orgánica y adulta.

## Cinco principios
1. **Una voz por pantalla.** Un titular editorial (serif), una cifra grande o una imagen protagonista, una acción principal. Lo demás es tipografía y filetes finos, no tarjetas.
2. **El espacio negativo es contenido.** Composiciones asimétricas, márgenes generosos (24 pt), aire entre bloques. Si una pantalla parece llena, sobra algo.
3. **Lo generativo sustituye a la foto de stock.** Portadas de curvas de nivel por semilla, el orbe de respiración, el organismo de Evolución y la cinta de tiempo son únicos por actividad o por persona, y no requieren licencias.
4. **Naturaleza, no tecnología.** Verdes de bosque y líquenes, hueso y ceniza; brillo solo para el progreso (Growth). La tecnología se nota en la precisión, no en neones.
5. **Calma en movimiento.** Muelles suaves y respiración; nada rebota ni celebra en exceso. Con Reducir movimiento todo se congela en un buen fotograma.

## Color
- **Oscuro (identidad principal)**: noche de bosque. Obsidian de fondo, Forest para superficies vivas, Bone para el texto, Ash para lo secundario, Growth (#C5E99B) solo para lo que crece: botón primario, progreso, la semilla.
- **Claro (dirección propia, no inversión)**: papel. Bone de fondo, tinta Obsidian, acento Deep Forest (#1E3A24), porque Growth no contrasta sobre Bone. Las portadas pasan de nocturnas a tonos arena.
- **Por categoría**: lichen (movilidad), ember (entrenamiento), sand (yoga), mist (mente), moss (aire libre), pollen (vida). Siempre apagados; nunca compiten con Growth.
- Prohibido: degradados violetas, colores saturados, sombras marcadas.

## Tipografía
- **Serif editorial (New York)** para lo que se dice a la persona: saludos, títulos, reflexiones.
- **SF** para la interfaz y los datos; **SF thin tabular** para las cifras grandes (minutos, tiempo recuperado), que son el elemento gráfico principal de Hoy, OFFLINE y Banco de Tiempo.
- **Eyebrow** (11 pt, versalitas con tracking) para situar sin gritar: fecha, categoría, sección.
- Todo escala con Dynamic Type; a tamaños de accesibilidad la composición se reorganiza en vez de truncar.

## Iconografía e imagen
- Glifos propios con trazo fino para categorías y modos OFFLINE (Focus, Body, Mind, Social, Nature, Create, Sleep). SF Symbols solo para acciones universales (cerrar, compartir, más).
- Sin emojis como sistema, sin avatares infantiles.
- **Fotografía** (futura, con licencia): editorial, luz natural, cuerpos reales en movimiento, sin poses de gimnasio ni sonrisas de catálogo. Hasta tenerla, el arte generativo cubre todas las superficies y los placeholders de vídeo se rotulan como tales.

## Datos y salud
Los datos se muestran como frases, no como tableros: “Anoche 6 h 45 min dormido · Apple Watch · leído a las 18:02”. Siempre con su fuente y su antigüedad, en el tono secundario (caption, inkTertiary), porque acompañan y no mandan. Nunca semáforos rojo/verde sobre la salud de alguien.

## Motion
- **Respiración** (`Motion.breath`) para el orbe y el organismo; **gentle** para cambios de estado; **fade** para lo que aparece o desaparece.
- Al empezar: la muda se dibuja y la semilla sube (splash). Al terminar una actividad, un cierre tranquilo; el organismo cambia según las reglas de Evolución, sin confeti.
- Hápticos sobrios: toque al elegir, éxito suave al terminar.

## Cómo decidir algo nuevo
Antes de dar por buena una pantalla: ¿tiene una sola voz?, ¿podría ser de otra app genérica?, ¿funciona en claro, en español y a AX3?, ¿hay algún elemento que no haga nada? Renderiza las capturas (`ExuviaSnapshots`) y míralas; compilar no basta.

## Referencias
Se estudian principios (no identidades) de diseño editorial suizo, arte generativo, fotografía deportiva editorial y apps de bienestar y rendimiento de referencia. No se copia ninguna interfaz, activo ni tipografía con licencia incompatible.
