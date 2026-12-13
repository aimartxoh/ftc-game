# AGENTS.md

Memoria del proyecto para cualquier agente o persona que trabaje en él.

## Qué es

Juego de PC para un jugador, inspirado en FIRST Tech Challenge. Temporada 1: el juego de campo **ABISAL**, basado en INTO THE DEEP (2024-2025). El diseño completo está en el GDD del proyecto.

## Stack

- Godot **4.7.1** (el usuario lo usa en una Mac con Apple Silicon). GDScript con tipos estáticos.
- Física 3D: **Jolt** (`project.godot` → `3d/physics_engine="Jolt Physics"`).
- Textos en español e inglés: `scripts/autoload/i18n.gd` (las traducciones se registran en código).
- Entrada: `scripts/autoload/game_input.gd` registra las acciones de teclado y gamepad al arrancar.
- Estado global: `scripts/autoload/game_state.gd` (rol elegido, modo demostración del menú, equipo ficticio).
- Escena principal: `scenes/menu/main_menu.tscn` (match de demostración detrás + elección de rol). El match está en `scenes/match/match.tscn`.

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
| `scripts/rules/` | Reglas puras y medidas: `FieldSpec`, `MatchClock`, `AllianceScore`. Sin nodos, fáciles de probar. |
| `scripts/field/` | Construcción del campo por código, muestras y zonas de puntuación. |
| `scripts/robot/` | Robot holonómico y sus estadísticas (`RobotStats`). |
| `scripts/match/` | Orquestador del match y HUD. |
| `scripts/venue/` | Pabellón: luz de atardecer por ventanas, lona, banderas, personas. |
| `scripts/visual/`, `shaders/` | Postproceso pintado (Kuwahara + gradación cálida/morada + grano). |
| `scripts/menu/` | Menú principal y elección de rol. |
| `scripts/workshop/` | Roles de taller: tienda del mecánico (`PartCatalog`, `shop.gd`) y programación por bloques (`AutoProgram`, `programming_workshop.gd`). |
| `assets/characters/` | Personajes 3D (TRELLIS). |
| `scenes/match/` | Escena principal (solo un nodo con script). |
| `tests/` | Pruebas headless y herramienta de captura. |

## Decisiones tomadas

- Nombres ficticios: liga Liga Engranaje, juego ABISAL, tiendas VOLT Robotics (estilo REV) y Gear Tork (estilo goBILDA). Nombres de trabajo; pueden cambiar.
- El rol se elige al inicio de cada temporada y queda fijo hasta que termina.
- Medidas y puntos tomados del Competition Manual de INTO THE DEEP (sección 9 y tabla 10-4). Lo que el texto del manual no dice está marcado `APROX` en `field_spec.gd` y `field_builder.gd`: altura del muro, profundidad de las canastas, esquinas de canastas y zonas de observación, lado de ascenso de cada alianza y colocación inicial de las muestras. Hay que verificarlo con los dibujos oficiales del campo.
- El robot no tiene fricción: las ruedas se simulan con control de velocidad en `_integrate_forces`. Con fricción el robot quedaba clavado.
- Simplificaciones del prototipo: muestras en la zona de red y posición del robot se evalúan al final del autónomo y al final del match; la zona de observación es un rectángulo; todavía no hay especímenes, cámaras de especímenes, human player, ascensos de nivel 2 y 3, faltas automáticas ni robots de la IA.
- Cámara por defecto: de transmisión, elevada desde el lado del público (+X), con el área roja a la izquierda, la azul a la derecha y el público al fondo (pedido del usuario con una captura de una transmisión real). C cambia a la cámara del driver (baja y pegada al muro, según su video) y a la superior.
- Controles del jugador: WASD relativo a la cámara activa, flechas izquierda/derecha para girar, flechas arriba/abajo para el elevador (pedido del usuario).
- Dirección de arte: 7 imágenes de referencia del usuario (atardecer dorado por ventanas altas, sombras moradas, pinceladas, muros de policarbonato con riel de aluminio, alfombra azul). Se aproxima con: foco con textura de ventana (`light_projector`, solo Forward+/Mobile), relleno lila sin sombras, y un postproceso de Kuwahara (tecla V).
- Nada de marcas o personas reales: evento «Copa Engranaje», equipos y números ficticios (90417, 93105, 95522, 97048). Las referencias tenían marcas reales (lona del evento, playeras, logotipos, números de equipos) que no se usan.
- Roles jugables en el borrador 1: mecánico, programador y driver. Los otros 3 robots los maneja `RobotAI` (buscar muestra → canasta alta → repetir; estacionarse en los últimos 12 s). Si el jugador no es el driver, `RobotAI` también maneja nuestro robot en el periodo manual.
- Mecánico: tienda con presupuesto de 5,000 USD, piezas ficticias de VOLT Robotics y Gear Tork, reglas de inspección (chasis, 4 motores de tracción, hub, batería, interruptor, garra; más de 4 motores pide hub de expansión; máximo 8 motores). Lo comprado define `RobotStats` (`PartCatalog.build_stats`).
- Programador: autónomo por bloques (avanzar, retroceder, desplazar, girar, elevador, recoger, soltar, esperar), con arrastrar y soltar, campo de práctica de 30 s y puntos. Sin odometría las distancias se desvían hasta un 5 %; con odometría, 0.5 %. El kit recomendado incluye odometría.
- Cámaras del match: transmisión (por defecto), primera persona desde nuestro robot, driver y superior (tecla C).

## Pendiente conocido

- La versión web usa el renderer Compatibility: sin manchas de ventana del sol (light_projector no existe ahí) y con menos rendimiento que en escritorio.

- Las personas son un solo modelo de TRELLIS repetido, animado por regiones con `shaders/puppet.gdshader` (brazos y cabeza rotan alrededor de hombro y cuello, a 12 fps). Es provisional: con huesos de Mixamo se verá mejor.
- La IA es fuerte para un borrador (en la prueba, 2 robots azules meten 8 muestras en la canasta alta en 60 s); falta balancearla.

- `WARNING: Jolt Physics job system exceeded the maximum number of jobs` aparece en las pruebas que cargan varios matches seguidos; no aparece en la prueba de humo de un solo match.
- Las muestras del sumergible deben ir amontonadas en varias capas (así se ve en el video de referencia); ahora van en una sola capa. Medir rendimiento antes de cambiarlo.
