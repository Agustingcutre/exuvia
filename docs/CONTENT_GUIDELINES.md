# Guía de contenido

## Estado
Todo el contenido (18 actividades, 61 ejercicios, 9 colecciones, 4 programas) es **borrador de desarrollo** con `review.status = pending_professional_review`. Antes del lanzamiento debe revisarlo:
- un profesional del ejercicio (fisioterapeuta o entrenador titulado) — movilidad, entrenamiento, yoga;
- un profesional de salud mental o instructor de mindfulness acreditado — mente;
- un traductor/editor nativo — ES neutro y EN.
Al revisar: `status = reviewed`, `reviewer` (rol, no datos personales) y `reviewedAt`.

## Media
No hay vídeos, fotos ni audio de terceros. `ExerciseMedia.pending` hace que el reproductor muestre un placeholder rotulado (“Demostración en vídeo pendiente”). No usar media sin licencia; registrar licencia y origen de todo asset nuevo.

## Dónde
`Packages/ExuviaKit/Sources/ExuviaCore/Resources/content.json`. `ContentValidator` corre en los tests: rompe el build si falta un idioma, un id está duplicado, una duración no cuadra o falta la advertencia de seguridad.

## Voz
- Calma, directa, adulta. Segunda persona; en español, tú neutro (sin voseo ni regionalismos).
- Instrucciones cortas, una idea por paso, con la sensación que buscar (“nota el estiramiento en la cadera”).
- Siempre una opción más fácil (`easierOption`) en ejercicios físicos.
- Nunca culpa, vergüenza, lenguaje de “quemar” calorías ni promesas de resultados.
- Nunca afirmaciones médicas. Advertencia general: “Detente si sientes dolor. Consulta a un profesional si tienes una lesión o condición médica.”

## Estructura de una actividad
Categoría (movilidad, entrenamiento, yoga, mente, aire libre, vida), nivel, intensidad, duración estimada (coherente con el plan ±35 %), material, limitaciones que la excluyen, beneficios, bloques (calentamiento / principal / vuelta a la calma) con series, lados y rondas, advertencias, y `isPremium`.

## Programas
Días que no caducan; días de descanso explícitos (programas de cuerpo ≥ 7 días los requieren); hitos con texto. El usuario puede pausar o dejar un programa sin penalización.
