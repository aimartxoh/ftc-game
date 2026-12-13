# AGENTS.md

Memoria del proyecto para cualquier agente o persona que trabaje en él.

## Qué es

Juego de PC para un jugador, inspirado en FIRST Tech Challenge. Temporada 1: el juego de campo **ABISAL**, basado en INTO THE DEEP (2024-2025). El diseño completo está en el GDD del proyecto.

## Stack

- Godot **4.7.1** (el usuario lo usa en una Mac con Apple Silicon). GDScript con tipos estáticos.
- Física 3D: **Jolt** (`project.godot` → `3d/physics_engine="Jolt Physics"`).
- Textos en español e inglés: `scripts/autoload/i18n.gd` (las traducciones se registran en código).
- Entrada: `scripts/autoload/game_input.gd` registra las acciones de teclado y gamepad al arrancar.
- Estado global: `scripts/autoload/game_state.gd` (programa del autónomo, avance de la temporada, modo demostración del menú, equipo ficticio).
- Flujo: menú (`scenes/menu/main_menu.tscn`) → temporada (`scenes/season/season_hub.tscn`) → programación del autónomo (`scenes/workshop/programming_workshop.tscn`) → match como driver (`scenes/match/match.tscn`) → temporada.

## Comandos

```bash
# Importar (necesario en un checkout nuevo; .godot/ no se versiona)
godot --headless --path . --import

# Pruebas (salen con código 1 si algo falla)
godot --headless --fixed-fps 60 --path . --script res://tests/test_runner.gd

# Prueba de humo del match (buscar "SCRIPT ERROR" o "ERROR:" en el log)
godot --headless --fixed-fps 60 --path . --quit-after 600 res://scenes/match/match.tscn

# Captura de pantalla en Linux sin GPU (Forward+ con Vulkan por software: apt install mesa-vulkan-drivers)
VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a godot --rendering-driver vulkan \
  --fixed-fps 60 --resolution 1600x900 --path . \
  --script res://tests/tools/capture.gd -- /tmp/captura.png [driver|overhead|menu] [segundos]
# Ojo: en software cada segundo de juego tarda mucho en renderizar; usar pocos segundos.

# Versión web para publicar como artefacto de Claude (archivos de hasta 32 MiB, sin .pck):
# exporta, parte el .wasm en 2 y pasa el .pck a base64 en game-pck.txt; el loader del
# head_include del preset "Web" los vuelve a unir en el navegador.
GODOT=godot ./tools_build_web.sh   # salida en build/web/

# Lint (configuración en gdlintrc, líneas de hasta 120 caracteres)
pip install "gdtoolkit==4.*" && gdlint scripts tests
```

## Estructura

| Carpeta | Contenido |
| --- | --- |
| `scripts/rules/` | Reglas puras y medidas: `FieldSpec`, `MatchClock`, `AllianceScore`, `SeasonProgress`. Sin nodos, fáciles de probar. |
| `scripts/field/` | Construcción del campo por código, muestras y zonas de puntuación. |
| `scripts/robot/` | Robot holonómico y sus estadísticas (`RobotStats`). |
| `scripts/match/` | Orquestador del match y HUD. |
| `scripts/venue/` | Pabellón: luz de atardecer por ventanas, lona, banderas, personas. |
| `scripts/visual/`, `shaders/` | Postproceso pintado (Kuwahara + gradación cálida/morada + grano). |
| `scripts/menu/` | Menú principal. |
| `scripts/season/` | Pantalla de temporada (eventos, resultados, siguiente paso). |
| `scripts/workshop/` | Programación por bloques del autónomo (`AutoProgram`, `programming_workshop.gd`). |
| `assets/characters/rigged/` | 12 personas de TRELLIS con esqueleto y 11 clips (salida de `tools/rig_people.py`). |
| `art_source/` | Modelos originales sin huesos (Godot los ignora: `.gdignore`). |
| `tools/rig_people.py` | Rig y animación con Blender como módulo de Python (`pip install bpy`): `python3 tools/rig_people.py art_source/characters assets/characters/rigged`. |
| `scenes/match/` | Escena principal (solo un nodo con script). |
| `tests/` | Pruebas headless y herramienta de captura. |

## Decisiones tomadas

- Nombres ficticios: liga Liga Engranaje, juego de la temporada 1 ABISAL (basado en INTO THE DEEP 2024-25), juego de la temporada 2 CIFRA (basado en DECODE 2025-26). Nombres de trabajo; pueden cambiar.
- Ya no hay tienda ni elección de rol (pedido del usuario, 2026-12-12). Cada evento sigue el mismo orden obligatorio: programar el autónomo (no se puede ir al match con 0 bloques) y después competir como driver. El robot es fijo (`RobotStats` por defecto).
- Temporadas (`SeasonProgress`): 3 regionales; top 4 o Premio Autónomo (ficticio, alianza con ≥ 25 puntos en el autónomo) da pase al nacional y ya no se juegan los regionales que faltan; top 4 del nacional va al mundial; luego empieza la temporada siguiente. Simplificación: un solo match por evento, y el lugar sale de comparar la puntuación de la alianza roja con rivales simulados (media y desviación por nivel, semilla fija por evento; valores APROX de balance). El match no se puede repetir. El progreso se guarda en `user://season.cfg` (en la web, en IndexedDB; dentro del artefacto puede no persistir).
- Temporada 2 (CIFRA/DECODE): aparece al terminar la 1, pero su campo no está construido; la pantalla lo dice y el botón queda en «Próximamente». Investigación de reglas en `docs/decode.md`.
- Especímenes: el human player (IA) pone clip a la muestra de su color que queda 3 s quieta en la zona de observación (APROX: tiempo inventado; simplificación: no la saca del campo). El robot la recoge y la cuelga soltándola (F) con la garra a la altura de la barra de su alianza (alta 10, baja 6), puntuada al colgar. El robot del jugador empieza con un espécimen precargado. El autónomo de ejemplo lo cuelga en la barra alta y se estaciona (13 puntos).
- En el autónomo, si el jugador lleva programa, el compañero rojo de la IA solo trabaja en x < -0.35 y guarda su muestra hasta el periodo manual (si no, se cruzaba con nuestro robot). La IA rodea el sumergible cuando su camino a la canasta lo cruzaría.
- Medidas y puntos tomados del Competition Manual de INTO THE DEEP (sección 9 y tabla 10-4). Lo que el texto del manual no dice está marcado `APROX` en `field_spec.gd` y `field_builder.gd`: altura del muro, profundidad de las canastas, esquinas de canastas y zonas de observación, lado de ascenso de cada alianza y colocación inicial de las muestras. Hay que verificarlo con los dibujos oficiales del campo.
- El robot no tiene fricción: las ruedas se simulan con control de velocidad en `_integrate_forces`. Con fricción el robot quedaba clavado.
- Simplificaciones del prototipo: muestras en la zona de red y posición del robot se evalúan al final del autónomo y al final del match; la zona de observación es un rectángulo; todavía no hay ascensos de nivel 2 y 3 ni faltas automáticas; la IA no cuelga especímenes.
- Cámara por defecto: de transmisión, elevada desde el lado del público (+X), con el área roja a la izquierda, la azul a la derecha y el público al fondo (pedido del usuario con una captura de una transmisión real). C cambia a la cámara del driver (baja y pegada al muro, según su video) y a la superior.
- Controles del jugador: WASD relativo a la cámara activa, flechas izquierda/derecha para girar, flechas arriba/abajo para el elevador (pedido del usuario).
- Dirección de arte: 7 imágenes de referencia del usuario (atardecer dorado por ventanas altas, sombras moradas, pinceladas, muros de policarbonato con riel de aluminio, alfombra azul). Se aproxima con: foco con textura de ventana (`light_projector`, solo Forward+/Mobile), relleno lila sin sombras, y un postproceso de Kuwahara (tecla V).
- Nada de marcas o personas reales: evento «Copa Engranaje», equipos y números ficticios (90417, 93105, 95522, 97048). Las referencias tenían marcas reales (lona del evento, playeras, logotipos, números de equipos) que no se usan.
- Los otros 3 robots los maneja `RobotAI` (buscar muestra → canasta alta → repetir; estacionarse en los últimos 12 s).
- Autónomo por bloques (avanzar, retroceder, desplazar, girar, elevador a canasta baja/alta o barra alta/baja, recoger, soltar/colgar, esperar), con arrastrar y soltar, campo de práctica de 30 s y puntos. Las distancias se desvían hasta un 1 %.
- Personas (2026-12-12): 12 modelos de TRELLIS del usuario, con esqueleto y clips (idle, drive, clap, cheer, point, sit, sit_cheer, watch, talk, ready, wave) hechos por `tools/rig_people.py`. `Person` (`scripts/venue/person.gd`) elige clips según el rol (driver, coach, human player, árbitro, público de pie o sentado), los cambia cada 4-9 s con transición y varía velocidad y fase; los drivers llevan un control entre las manos. El color de la ropa por equipo se cambia con `shaders/person_recolor.gdshader` (cambia el tono de la sudadera azul marino o de la playera amarilla). Reparto en `venue_builder.gd`: 90417 azul marino, 93105 rojo/guinda, 95522 amarillo, 97048 verde, árbitros con sudadera oscura, 3 filas de gradas sentadas y una fila de pie. Cuando una alianza suma puntos, su lado y parte del público festejan. Texturas importadas como WebP con pérdida (paquete web de 28 a 12 MB).
- Sonidos del match (pedido del usuario, 2026-12-12): inicio del autónomo = carga de caballería; fin del autónomo = 3 zumbidos; transición de 0:07 a 0:01 = voz "Drivers, pick up your controllers, 3-2-1" (en español si el juego está en español); inicio del periodo manual = 3 campanas; quedan 20 s = silbato de tren; fin = zumbido de 3 s; match detenido (Retroceso o Y) = sirena de niebla. `MatchAudio` los dispara con el reloj. Los WAV de `assets/audio/` se hacen por código con `tools/make_match_sounds.py` (síntesis con numpy; la voz con espeak-ng de `espeakng-loader`). No se usan los sonidos oficiales de FIRST: el MP3 que mandó el usuario (timer de DECODE) solo sirvió de referencia de tiempos y tonos. Un match detenido no cuenta y se vuelve a jugar (Enter).
- Cámaras del match: transmisión (por defecto), primera persona desde nuestro robot, driver y superior (tecla C).

## Pendiente conocido

- La versión web usa el renderer Compatibility: sin manchas de ventana del sol (light_projector no existe ahí) y con menos rendimiento que en escritorio.

- Las animaciones de las personas son procedurales (curvas seno por hueso), no captura de movimiento: se ven naturales de lejos, pero no tanto como las de Mixamo. La piel se pesa por distancia a los huesos, sin bone heat: en las poses extremas (brazos arriba) aparecen pliegues finos en hombros y cadera de la sudadera.
- Unas 40 personas con huesos: falta medir fps en la Mac y en la web.
- La voz del locutor es sintética (espeak-ng) y suena robótica. Para una voz real, grabarla y reemplazar `assets/audio/announcer_en.wav`/`announcer_es.wav` respetando los tiempos (frase desde 0 s; "3" a los 4 s, "2" a los 5 s y "1" a los 6 s).
- Los sonidos no se escucharon en la sesión (no hay audio aquí): se revisaron con espectrogramas y tiempos.
- La IA es fuerte para un borrador (en la prueba, 2 robots azules meten 8 muestras en la canasta alta en 60 s); falta balancearla.

- `WARNING: Jolt Physics job system exceeded the maximum number of jobs` aparece en las pruebas que cargan varios matches seguidos; no aparece en la prueba de humo de un solo match.
- Las muestras del sumergible deben ir amontonadas en varias capas (así se ve en el video de referencia); ahora van en una sola capa. Medir rendimiento antes de cambiarlo.
