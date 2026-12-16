# Sistema de diseño

Código: `Packages/ExuviaKit/Sources/ExuviaDesign`. Capturas de referencia: `docs/snapshots/`.

## Dirección
Editorial, orgánica y silenciosa. Oscuro como dirección principal (noche, calma), claro con identidad propia (papel “Bone”), no una inversión automática. Sin degradados violetas de IA, sin emojis como iconografía, sin aspecto de dashboard, sin tarjetas genéricas repetidas: una sola tarjeta protagonista por pantalla, el resto son listas con filetes finos y tipografía.

## Color
| Token | Hex | Uso |
|---|---|---|
| Obsidian | #101210 | fondo oscuro, texto en claro |
| Forest | #242C25 | superficies orgánicas |
| Growth | #C5E99B | acento en oscuro, botón primario, progreso |
| Bone | #EEEDE5 | fondo claro, texto en oscuro |
| Ash | #A0A39C | texto secundario en oscuro |
| Deep Forest | #1E3A24 | acento en claro (Growth no contrasta sobre Bone) |
| Growth 600 | #6E8F4E | trazos de acento en claro (anillos, gráficas) |

Semánticos adaptativos (`Palette.background`, `surface`, `ink`, `inkSecondary`, `inkTertiary`, `hairline`, `accent`, `accentFill`, `onAccent`) resuelven por `colorScheme` mediante `Adaptive: ShapeStyle`. Tonos por categoría: lichen (movilidad), ember (entrenamiento), sand (yoga), mist (mente), moss (aire libre), pollen (vida).

## Tipografía
Serif del sistema (New York) para voz editorial; SF para interfaz. Todos escalan con Dynamic Type (`@ScaledMetric`).

| Estilo | Tamaño | Peso | Familia |
|---|---|---|---|
| hero | 46 | light | serif |
| display | 34 | light | serif |
| title | 25 | regular | serif |
| headline | 17 | semibold | SF |
| body | 17 | regular | SF |
| callout | 15 | regular | SF |
| caption | 13 | regular | SF |
| eyebrow | 11 | semibold, mayúsculas, tracking | SF |
| button | 16 | semibold | SF |

Números grandes: `Numeral` (SF thin, tabular).

## Espaciado y forma
Espacios 4 · 8 · 12 · 16 · 24 · 32 · 48 · 72; margen de pantalla 24. Radios 10 · 18 · 28 · 36 (continuos). Área táctil mínima 44 pt.

## Movimiento
`Motion.gentle` (spring 0.55/0.86), `snappy`, `organic`, `fade`, `breath`. Todo respeta **Reducir movimiento**: el organismo y el orbe se congelan en un fotograma, las transiciones pasan a fundidos.

## Marca
- **Símbolo**: una muda abierta (`ExuviaShell`) de la que asciende una semilla (`ExuviaSeed`). `ExuviaMark` se adapta al esquema de color.
- **Wordmark**: EXUVIA en SF light con tracking amplio.
- **Icono de app**: `AppIconArtwork` (1024, opaco) generado desde el vector por `ExuviaSnapshots`.
- **Splash**: la muda se dibuja y la semilla sube.
- **Shield** de OFFLINE: Obsidian + Bone + botón Growth, mensaje sin juicio.
- **Plantilla para compartir**: `ReportCard` 9:16, una cifra, el organismo.

## Iconografía e ilustración
Glifos propios dibujados con `Path` para categorías y modos OFFLINE (`CategoryGlyph`, `OfflineModeGlyph`); SF Symbols solo para acciones estándar. Portadas generativas (`CoverArt`: curvas de nivel deterministas por semilla), `BreathingOrb`, `TimeRibbon`.

## Organismo de Evolución
`EvolutionOrganism` (Canvas + TimelineView): halo, pétalos (Florecer), cáscara mudada, membranas de contorno cuyos armónicos dependen del equilibrio entre dimensiones, filamentos, núcleo y esporas. Determinista por semilla del usuario. Vitalidad (regularidad de 14 días) controla luminosidad y movimiento, con suelo mínimo: nunca “muere”.

## Componentes
`ExButtonStyle` (primary/secondary/quiet/destructive), `IconButton`, `Chip` + `FlowLayout`, `TickSlider` (ajustable por VoiceOver), `ProgressArc`, `ProgressLine`, `SegmentedProgress`, `SectionHeader`, `Rule`, `EmptyStateView`, `ErrorStateView`, `LoadingSeed`, `NoticeBanner`, `ExSegmented`, `ExScrollView`, `ExTextField`.

## Auditoría visual
Cada cambio visual se revisa con `ExuviaSnapshots` (EN/ES × oscuro/claro). Hallazgos corregidos en la primera auditoría: gráfica semanal que fusionaba días con la misma inicial, temporizador OFFLINE que usaba la hora de pared, nombre de etapa partido a mitad de palabra en español, cabecera del Banco de Tiempo en 3 líneas, anillo de respiración ilegible en claro, degradado y marca invisibles en claro, tarjeta de compartir recortada, botón OFFLINE en dos líneas, unidad ausente en “30 al día”.
