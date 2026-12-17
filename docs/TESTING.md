# Testing

## Automático (sin Xcode)
```bash
scripts/verify.sh
```
1. **Strings** — `scripts/check_strings.py`: cada `L("…")` y cada familia dinámica (`category.*`, `offline.mode.*`, `stage.*`…) existe en EN y ES; mismas claves en ambas tablas; especificadores de formato coherentes.
2. **Tests unitarios** — `Packages/ExuviaKit/Tests/ExuviaCoreTests` (Swift Testing, 45 tests):
   - Motor guiado: aplanado de bloques/lados/rondas, cuenta atrás, pausa/reanudación, saltos, recuperación de segmentos perdidos, sesiones interrumpidas, nunca termina en descanso.
   - Banco de Tiempo: unión de intervalos, solapamiento actividad/OFFLINE contado una vez, medido vs declarado, cruces de medianoche.
   - Evolución: umbrales, saturación, tope diario, no regresión de etapa, equilibrio.
   - OFFLINE: límites de duración, reconciliación (vencida, permiso revocado), estado voluntario.
   - Rituales y programas: frecuencias, parciales, autocompletado, idempotencia.
   - Recomendaciones: filtros duros, determinismo, explicación.
   - Persistencia: ida y vuelta, `.bak`, rechazo de esquema futuro. Contenido: validador sobre `content.json`.
3. **Build macOS** y **build Mac Catalyst** (el segundo compila el código `#if os(iOS)`).
4. **Snapshots** — `ExuviaSnapshots` renderiza 34 pantallas con datos de ejemplo construidos a través de `ProgressLedger` (no estado inventado a mano).

## Auditoría visual
```bash
Packages/ExuviaKit/.build/debug/ExuviaSnapshots ~/Desktop/exuvia-shots
```
Genera `en-dark`, `en-light`, `es-dark`, `es-light` (393 pt @2x). Con `--type-size ax3` (o `xxxl`, `ax1`…`ax5`) renderiza con texto de accesibilidad en carpetas `…-ax3`; revísalo tras cambios de maquetación. Úsalo tras cualquier cambio visual y **míralas**. Limitaciones de `ImageRenderer` en macOS:
- No dibuja controles nativos (`TextField`, `Picker`, `Toggle`, `Form`, `Link`); por eso existen `ExTextField`, `ExSegmented`, `ExScrollView`, que en modo estático dibujan una versión equivalente. Perfil y editor de rituales (Form) **no** se pueden auditar así.
- Tipografía y métricas de macOS, sin safe areas reales (se simula 54 pt arriba), sin animación.
- Las capturas son documentación interna, no material de App Store.

## En la nube (GitHub Actions)
`.github/workflows/ios.yml` compila para iOS, pasa los tests en un simulador de iPhone y guarda capturas reales de la primera pantalla en EN/ES × oscuro/claro. Ver [CI.md](CI.md). Aún no ejecutado.

## Con Xcode (no disponible en esta máquina)
```bash
xcodegen generate
```
```bash
cd Packages/ExuviaKit && xcodebuild test -scheme ExuviaKit-Package -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Plan de prueba en dispositivo (iPhone, iOS 17+)
1. Onboarding completo en EN y ES; Dynamic Type XXL; VoiceOver en cada etapa.
2. Permiso de Screen Time: conceder, denegar, revocar en Ajustes y volver (la UI debe pasar a voluntario).
3. OFFLINE de 15 min con 2 apps seleccionadas: escudo visible al abrirlas, terminar antes, terminar a tiempo, **cerrar la app a la fuerza y esperar al fin** (la extensión debe quitar el escudo), reiniciar el teléfono a mitad.
4. OFFLINE de 5 min (por debajo del mínimo de DeviceActivity): fin por la app/notificación.
5. Reproductor: bloqueo de pantalla durante la voz, llamada entrante, auriculares, modo silencio, hápticos, recuperar tras matar la app.
6. Compra en sandbox (mensual y anual con prueba), restaurar, expiración acelerada; revisar que nada de OFFLINE queda tras el paywall.
7. Exportar y borrar datos. Notificaciones con y sin permiso.
8. Rendimiento: organismo de Evolución a 60/120 Hz, batería en sesión OFFLINE de 1 h.
