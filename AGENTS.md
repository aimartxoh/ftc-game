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
| `scripts/venue/` | Pabellón con luz pareja de techo, lona, banderas y las personas del match (`Person`). |
| `scripts/visual/`, `shaders/` | Postproceso pintado suave (Kuwahara de radio 2 al 60 % + gradación neutra + grano fino). |
| `scripts/menu/` | Menú principal. |
| `scripts/season/` | Pantalla de temporada (eventos, resultados, siguiente paso). |
| `scripts/workshop/` | Programación por bloques del autónomo (`AutoProgram`, `programming_workshop.gd`). |
| `assets/characters/rigged/` | 16 personas de TRELLIS (12 + 4 árbitros) con esqueleto y 13 clips (salida de `tools/rig_people.py`). |
| `art_source/` | Modelos originales sin huesos (Godot los ignora: `.gdignore`). |
| `tools/rig_people.py` | Rig y animación con Blender como módulo de Python (`pip install bpy`): `python3 tools/rig_people.py art_source/characters assets/characters/rigged`. |
| `scenes/match/` | Escena principal (solo un nodo con script). |
| `tests/` | Pruebas headless (`test_runner.gd` + `tournament_tests.gd`) y herramientas de captura (`tools/`: partido, pantalla del evento, poses, brazo, ganador). |

## Decisiones tomadas

- Nombres ficticios: liga Liga Engranaje, juego de la temporada 1 ABISAL (basado en INTO THE DEEP 2024-25), juego de la temporada 2 CIFRA (basado en DECODE 2025-26). Nombres de trabajo; pueden cambiar.
- Ya no hay tienda ni elección de rol (pedido del usuario, 2026-12-12). Cada evento sigue el mismo orden obligatorio: programar el autónomo (no se puede ir al match con 0 bloques) y después competir como driver. El robot es fijo (`RobotStats` por defecto).
- Temporadas y torneos (pedido del usuario, 2026-12-13; reglas del Competition Manual sección 13 y criterios de avance de FIRST): `Tournament` simula cada evento completo y `SeasonProgress` encadena hasta 3 regionales → nacional → mundial. Regional: 20 equipos, 4 partidos de clasificación (pedido del usuario; el manual dice 5-6), alianzas 2 contra 2 al azar en cada ronda (con suplentes si no alcanza), ganar = 2 puntos de ranking y empatar = 1, tabla por RS y desempates (puntos sin faltas, autónomo, ascenso). Selección de alianzas por tabla 13-2 (11-20 equipos = 4 alianzas de 2, 41-64 = 8): el líder mejor clasificado elige primero; quien rechaza no puede ser invitado por otro; la IA a veces rechaza para liderar. Playoffs de doble eliminación con las llaves del manual (4 alianzas: partidos 1-6 y 7 si hace falta; 8 alianzas: 1-14 y 15). Avanzan la alianza ganadora, la finalista y los premios Inspire (1.º), Think y Connect. Ya clasificado, el jugador puede jugar el siguiente regional de práctica o ir directo al nacional. Nacional: 51 equipos, 5 partidos, 8 alianzas. Mundial: 256 equipos; jugamos una división de 64 (6 partidos, 8 alianzas) y, si la ganamos, semifinal y final contra campeones de otras divisiones; solo gana la campeona. Premios de jueces simulados (no hay portafolio en el juego) con el `judged` de cada equipo, su desempeño y azar; un premio por equipo. El jugador no siempre es la alianza roja: lo decide el calendario, y siempre sale del lugar 0 de su alianza (lado de su zona de observación). El progreso, el torneo en curso y el programa del autónomo se guardan en `user://season.cfg`.
- Equipos de la IA (`TeamProfile`): nivel débil, medio, bueno o élite, con aporte de puntos, autónomo, plan del final (nada, estacionarse, ascenso 1/2/3) y su probabilidad de éxito, faltas por partido, jueces y si defiende. Calibrado con tablas reales de INTO THE DEEP en ftc-events (regionales de México: autónomo 0-28, máximos 60-200; Mundial: autónomo 25-90, máximos 180-480). En el campo, `RobotAI.configure` aplica el perfil: velocidad, pausa entre ciclos, fallos al recoger, muestras en el autónomo, defensa y el final (`AiEndgame`, que se cuelga igual que el jugador). Los partidos que no juega el jugador se simulan con estos perfiles.
- Temporada 2 (CIFRA/DECODE): aparece al terminar la 1, pero su campo no está construido; la pantalla lo dice y el botón queda en «Próximamente». Investigación de reglas en `docs/decode.md`.
- Sumergible (dibujo de la estructura que dio el usuario, 2026-12-13): la zona es 27.5 in en X (lado corto, frente a cada alianza) por 42.75 in en Z (lado largo). Marco de 4 postes; el chamber de cada alianza va en su lado corto, entre los dos postes, con la barra baja (13 in) abajo y la alta (26 in) arriba, en el color de la alianza; las barras de ascenso (baja 20 in, alta 36 in) van en los lados largos; patas inclinadas hacia afuera (APROX). Así el robot sale de su muro y avanza derecho hasta su chamber, como en los autónomos reales.
- Especímenes: para colgar, se sube el espécimen sobre la barra, se avanza hasta que el clip choca con la barra (con un espécimen en la garra a la altura de las barras, el robot se detiene con el clip tocándola) y se baja el brazo; el clip tiene que tocar de verdad (distancia ≤ medio espécimen + radio del tubo + 1 cm ≈ 4.2 cm): al cruzar la barra se cuelga y puntúa (alta 10, baja 6); F solo suelta. El human player (IA) convierte en espécimen la muestra de su color que toca el muro del fondo de su zona de observación dentro del ancho del cuadrado (al instante, también en el autónomo; pedido del usuario 2026-12-13 porque con 3 s era muy difícil en el autónomo; `FieldSpec.touches_observation_wall`) o que pasa 2 s con el centro dentro del cuadrado de la zona (pedido del usuario 2026-12-13, "como en un match real"; si sale, la cuenta vuelve a empezar; un espécimen tirado de la pared solo vuelve por esta segunda vía) y la cuelga en la pared del fondo de esa zona (5 lugares, APROX). Lo hace `HumanPlayer` (`scripts/match/human_player.gd`), que usan el match y también el campo de práctica del autónomo (antes ahí no había human player y nunca salían clips). Para tomarlo: garra a la altura del clip (±7 cm, altura "pared" del elevador ≈ 0.19 m) y a ≤ 9 cm de él, y recoger (Espacio); si la garra llega a más de 0.5 m/s, se cae. La garra no atraviesa los muros del campo (el robot se detiene cuando la garra los toca). En el periodo manual el HUD dice qué falta (subir, acercarse, bajar, altura del clip, Espacio). Hay una prueba que cuelga y toma especímenes solo con las acciones de entrada, como un jugador. El autónomo de ejemplo hace 13 puntos en el match.
- En el autónomo, si el jugador lleva programa, el compañero rojo de la IA solo trabaja en x < -0.35 y guarda su muestra hasta el periodo manual (si no, se cruzaba con nuestro robot). La IA rodea el sumergible cuando su camino a la canasta lo cruzaría.
- Medidas y puntos tomados del Competition Manual de INTO THE DEEP (sección 9 y tabla 10-4). Lo que el texto del manual no dice está marcado `APROX` en `field_spec.gd` y `field_builder.gd`: altura del muro, profundidad de las canastas, esquinas de canastas y zonas de observación, lado de ascenso de cada alianza y colocación inicial de las muestras. Hay que verificarlo con los dibujos oficiales del campo.
- Muestras que se teletransportan (espécimen precargado, colgado en barra o en la pared): se colocan antes de entrar al árbol o se congelan en modo estático. Un cuerpo cinemático teletransportado "barre" el camino en Jolt y lanzaba las muestras del sumergible (prueba `test_samples_stay_still_at_start`).
- El robot no tiene fricción: las ruedas se simulan con control de velocidad en `_integrate_forces`. Con fricción el robot quedaba clavado.
- Simplificaciones del prototipo: muestras en la zona de red y posición del robot se evalúan al final del autónomo y al final del match; la zona de observación es un rectángulo; solo se juzgan las faltas de la lista de arriba (no hay tarjetas amarillas/rojas ni descalificaciones); la IA no cuelga especímenes.
- Cámaras (`MatchCameras`, rehechas el 2026-12-12 porque al usuario no le gustaban): transmisión (por defecto: alta desde el lado del público, campo completo, se desplaza un poco hacia nuestro robot), persecución detrás del robot, ojos del driver en la estación roja (siguen al robot; el ratón ajusta), primera persona del robot y vista general. Todas con suavizado. En transmisión y general, WASD usa el eje del campo más cercano para que no cambie al moverse la cámara.
- Controles del jugador: WASD relativo a la cámara activa, flechas izquierda/derecha para girar, flechas arriba/abajo para el elevador (pedido del usuario), E/Q (RT/LT) para estirar/recoger el brazo.
- Brazo (2026-12-13, pedido del usuario): elevador telescópico de 3 piezas iguales de 52 cm; la garra sube primero por la última etapa y luego las etapas salen en cascada, así siempre quedan encimadas ≥ 11 cm (antes se separaban). Corredera horizontal de 0 a 30 cm (`extension`, APROX) para alcanzar el centro del sumergible sin meter el chasis; bloque del autónomo «Estirar brazo a (cm)», posición absoluta. La garra y el poste del elevador no atraviesan las canastas (`Robot.arm_hits_basket` con las cajas de `FieldSpec.basket_solids()`): el robot no avanza, no gira y el elevador no sube o baja si eso mete el brazo en una canasta; para anotar hay que subir el brazo antes de llegar y pasar sobre el borde.
- Física de choques (2026-12-13): una muestra en la garra no colisiona (`GameSample.set_carried`); teletransportada cada frame "barría" en Jolt y lanzaba robots a 2 m/s contra los muros. Piso de 1 m de grosor y respaldo invisible de 50 cm detrás de los muros; el chasis no se empuja contra los muros ni gira si sus esquinas entrarían en ellos; el poste de cada canasta va pegado al muro. Red de seguridad: un robot cuyo centro sale del campo o se hunde vuelve adentro (en el partido de prueba no se activa).
- Dirección de arte (cambio del 2026-12-12, pedido del usuario: "más realismo dentro de lo MIXTAPE, misma iluminación en todos lados"): sin sol por ventanas ni manchas de luz; una direccional casi vertical con sombras suaves (PCSS) + dos rellenos simétricos sin sombra + ambiente neutro, AgX, SSAO y SSIL (estos dos solo en Forward+). Pabellón neutro (paredes grises claras, alfombra gris azulada, lámparas emisivas en el techo). Robots con aluminio satinado, plásticos negros y menos colores de juguete. El postproceso pintado queda más suave (tecla V lo apaga).
- Nada de marcas o personas reales: evento «Copa Engranaje», equipos y números ficticios (90417, 93105, 95522, 97048). Las referencias tenían marcas reales (lona del evento, playeras, logotipos, números de equipos) que no se usan.
- Los otros 3 robots los maneja `RobotAI` (buscar muestra → pararse a 20 cm de la canasta → subir el brazo → avanzar sobre el borde → soltar → retroceder → bajar; estacionarse en los últimos 12 s). Toma muestras del centro del sumergible desde afuera estirando la corredera. Los compañeros se turnan la canasta (`basket_users`): el que llega segundo espera a un lado. Si un estado dura más de 15 s, suelta todo y vuelve a empezar. Error corregido (2026-12-13): al rodear el sumergible el punto de paso quedaba dentro de la tolerancia de llegada sin salir del carril y la IA se quedaba quieta desde ~1:50 hasta el final; además, sin corredera, se quedaba sin muestras alcanzables. `tests/tools/ai_log.gd` registra un partido completo.
- Autónomo por bloques (avanzar, retroceder, desplazar, girar, elevador a canasta baja/alta, barra alta/baja o pared, subir brazo y bajar brazo en cm, estirar brazo en cm, recoger, soltar, esperar), con arrastrar y soltar, campo de práctica de 30 s y puntos. Las distancias se desvían hasta un 1 %.
- Personas (2026-12-12): 12 modelos de TRELLIS del usuario, con esqueleto y clips hechos por `tools/rig_people.py`. `Person` (`scripts/venue/person.gd`) elige clips según el rol, los cambia cada 4-9 s con transición y varía velocidad y fase; los drivers llevan un control entre las manos. Ropa por equipo con `shaders/person_recolor.gdshader`. En el match hay 18 personas: 4 equipos (2 drivers + coach), 2 human players y 4 árbitros; el público se quitó (pedido del usuario). La ropa y los modelos de cada equipo salen de su número (siempre se ve igual); el nuestro es fijo. Cuando una alianza suma puntos, su drive team y su human player festejan. Texturas importadas como WebP con pérdida.
- Sonidos del match (pedido del usuario, 2026-12-12): inicio del autónomo = carga de caballería; fin del autónomo = 3 zumbidos; transición = voz "Drivers, pick up your controllers" y 3-2-1 (el "1" a 1 s del manual); inicio del manual = 3 campanas; quedan 20 s = silbato de tren; fin = zumbido de 3 s; match detenido (Retroceso o Y) = sirena de niebla. `MatchAudio` los dispara con el reloj. Por decisión del usuario se usan los sonidos de la grabación que mandó (timer de match de DECODE; son los sonidos oficiales de FIRST), cortados con `tools/cut_match_sounds.sh`; esa grabación no tiene sirena, así que la sirena se hace por código (`tools/make_match_sounds.py`). Un match detenido no cuenta y se vuelve a jugar (Enter).
- Anuncio del ganador (pedido del usuario, 2026-12-13): 3.2 s después del zumbido final, `WinnerScreen` cubre toda la pantalla con el color de la alianza, "RED/BLUE ALLIANCE WINS" (o "IT'S A TIE") en Barlow Condensed Black Italic (OFL, parecida a los gráficos de torneo; sin logos de FIRST), el marcador y el desglose rojo; todo escala con la altura de la ventana. Suena `crowd_cheer.ogg` (público sintetizado por código, `tools/make_crowd_cheer.py`) y el drive team ganador festeja. El texto va en inglés en los dos idiomas, como en los torneos. Capturas: `tests/tools/winner_shot.gd`.
- Gancho trasero para ascender (`RobotHook`, pedido del usuario 2026-12-13): tubo vertical atrás del chasis; T/G (cruceta ↑/↓) lo suben y bajan. Se cuelga como los clips: de espaldas a la barra de su alianza (lado largo del sumergible, +X para la roja), gancho arriba de la barra, retroceder hasta tenerlo encima y bajarlo; al cruzarla se engancha. Barra baja = nivel 2 (15), barra alta = nivel 3 (30; el robot sube por encima de la barra baja), gancho tocando la barra baja al final = nivel 1 (3). Hay que empezar con el chasis fuera del sumergible (G420). El HUD guía cada paso.
- Faltas (`FoulReferee`, Competition Manual 11.4): G404 (contacto con un rival en su mitad durante el autónomo, mayor), G423 (inmovilizar > 5 s, menor + una cada 5 s), G425 (contacto con un rival en su zona de red, mayor), G426 (meterse en la zona de observación rival, menor + una cada 5 s), G427 (últimos 30 s, contacto con un rival en su zona de ascenso: mayor y ese robot recibe el nivel 3). Menor = 5 y mayor = 15 puntos para la otra alianza. Contacto = chasis a menos de 0.47 m (aproximación). Durante el partido el marcador no las muestra; al final: MATCH POINTS (sin faltas) → RED/BLUE ALLIANCE WINS (decidido con faltas, con el público) → FINAL SCORE con autónomo, manual, final y PENALTY.
- Controles de los drivers (pedido del usuario): durante el autónomo el control está en el piso frente a cada driver (clip "wait", manos libres). Cuando suena "Drivers, pick up your controllers" (`MatchAudio.ANNOUNCE_AT`), cada driver hace el clip "pickup" (se agacha, toma el control y termina exactamente en la pose de "drive"); el punto del piso se mide en el esqueleto donde quedan sus manos en lo más bajo, y el control pasa del piso a las manos con una transición de 0.25 s, sin saltos (prueba `test_controllers_picked_up`). Control: modelo del usuario (TRELLIS) aligerado a 4.2k triángulos.
- Árbitros: 4 modelos del usuario (person_12..15) con rol REFEREE alrededor del campo.
- Configuración de controles (Menú → Configuración): cada acción tiene tecla y botón/eje del control; clic y presionar el nuevo; si otra acción lo usaba se intercambian; se guarda en `user://controls.cfg`. El HUD arma su ayuda con lo asignado (`GameInput.controls_summary`).
- Cámaras del match: transmisión (por defecto), primera persona desde nuestro robot, driver y superior (tecla C).

## Pendiente conocido

- La versión web usa el renderer Compatibility: sin SSAO, SSIL ni sombras suaves PCSS, y con menos rendimiento que en escritorio.
- Los sonidos del match son de FIRST (grabación que dio el usuario): bien para uso personal; antes de publicar el juego hay que pedir permiso a FIRST o reemplazarlos.

- Las animaciones de las personas son procedurales (curvas seno por hueso), no captura de movimiento: se ven naturales de lejos, pero no tanto como las de Mixamo. La piel se pesa por distancia a los huesos, sin bone heat: en las poses extremas (brazos arriba) aparecen pliegues finos en hombros y cadera de la sudadera.
- 16 personas con huesos: falta medir fps en la Mac y en la web.
- Los cortes de audio no se escucharon en la sesión (no hay audio aquí): se midieron con la envolvente de volumen.
- La IA es fuerte para un borrador (en un partido completo sin que el jugador maneje, la alianza azul hace ~139 puntos); falta balancearla.

- `WARNING: Jolt Physics job system exceeded the maximum number of jobs` aparece en las pruebas que cargan varios matches seguidos; no aparece en la prueba de humo de un solo match.
- Las muestras del sumergible deben ir amontonadas en varias capas (así se ve en el video de referencia); ahora van en una sola capa. Medir rendimiento antes de cambiarlo.
