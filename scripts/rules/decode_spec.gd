class_name DecodeSpec
extends RefCounted
## Medidas del campo de CIFRA (temporada 2) en metros. Origen en el centro del campo, el
## público en +X, el fondo (lado de las porterías) en -X, el muro de la alianza roja en +Z
## (la roja queda a la izquierda vista desde el público) y el de la azul en -Z.
## Fuente: Competition Manual de DECODE 2025-2026 (secciones 9 y 10) y la lista de aceptación
## del campo (field-check): juntas V..Z entre columnas (V junto al muro rojo, X al centro) y
## juntas 1..5 entre filas (1 junto al público, 3 al centro).
## Las marcadas APROX no vienen con número en el texto: hay que revisarlas con los dibujos oficiales.

const INCH := 0.0254
const HALF := FieldSpec.HALF
const TILE := 24.0 * INCH

## Piezas (ARTIFACTS): pelotas de 5 in; 24 moradas y 12 verdes.
const ARTIFACT_DIAMETER := 5.0 * INCH
const ARTIFACT_RADIUS := ARTIFACT_DIAMETER * 0.5
const ARTIFACT_MASS := 0.075  # kg, APROX
const PURPLE_ARTIFACTS := 24
const GREEN_ARTIFACTS := 12
## Cada área de alianza empieza con 6 (4 moradas y 2 verdes) y cada zona de carga con 3 (2 y 1).
const ALLIANCE_AREA_ARTIFACTS := "PPPPGG"
const LOADING_ZONE_ARTIFACTS := "PPG"
## Precarga: hasta 3 del área de la propia alianza. Un robot controla 3 como máximo (G408).
const PRELOAD := 3
const CONTROL_LIMIT := 3

## Portería: unos 27 x 27 x 54 in en la esquina del fondo; el labio del frente a 38.75 in.
const GOAL_FOOTPRINT := 27.0 * INCH
const GOAL_HEIGHT := 54.0 * INCH
const GOAL_LIP := 38.75 * INCH
## Abertura de arriba: unas 26.5 in de ancho por 18.3 in de fondo (triangular).
const GOAL_OPENING := Vector2(26.5 * INCH, 18.3 * INCH)
## DEPOT: 30 in de cinta al pie del frente de la portería.
const DEPOT_LENGTH := 30.0 * INCH
## Rampa del clasificador: 9 pelotas; la compuerta (GATE) la cierra y empuja ~2 in para abrir.
const RAMP_CAPACITY := 9
const RAMP_LENGTH := 46.5 * INCH  # APROX: el largo del túnel que corre a su lado
const RAMP_DROP := 13.0 * INCH  # APROX (fotos del campo real del usuario): la rampa cae fuerte hacia la compuerta
const GATE_HEIGHT := 3.0 * INCH  # borde de abajo de la palanca sobre la loseta
const GATE_TRAVEL := 2.0 * INCH
const GATE_ZONE := Vector2(10.0 * INCH, 2.75 * INCH)
## Túnel secreto: 46.5 x 6.125 in contra el muro, de la junta 3 a la 1; la cinta a 16.75 in de V/Z.
const TUNNEL := Vector2(46.5 * INCH, 6.125 * INCH)
## Zona de carga (human player): 23 x 23 in en la esquina del público.
const LOADING_ZONE := 23.0 * INCH
## Zona de base: 18 x 18 in, pegada a las juntas W (roja) o Y (azul) y a la 1.
const BASE_ZONE := 18.0 * INCH
## Obelisco: prisma triangular de 23 in de alto y caras de 11 in, fuera del muro del fondo.
const OBELISK_HEIGHT := 23.0 * INCH
const OBELISK_FACE := 11.0 * INCH
## Marcas (SPIKE MARKS) de 10 in con 3 pelotas cada una: cerca GPP, en medio PGP, lejos PPG.
const SPIKE_LENGTH := 10.0 * INCH
const SPIKE_PATTERNS := ["GPP", "PGP", "PPG"]
## Expansión vertical hasta 38 in solo en los últimos 20 s y fuera de las zonas de lanzamiento.
const LIFT_LIMIT := 38.0 * INCH
const ROBOT_START_CUBE := 18.0 * INCH


static func side(alliance: FieldSpec.Alliance) -> float:
	return 1.0 if alliance == FieldSpec.Alliance.RED else -1.0


## Esquina de la portería de cada alianza: la roja está al fondo del lado azul (-Z) y la azul al
## fondo del lado rojo (+Z). Así su rampa corre por el muro contrario y suelta las pelotas hacia el
## túnel secreto del rival (manual 9.3; coincide con las fotos del campo que mandó el usuario).
static func goal_corner(alliance: FieldSpec.Alliance) -> Vector3:
	return Vector3(-HALF, 0.0, -HALF * side(alliance))


## Centro de la abertura de arriba de la portería (a donde se apunta).
static func goal_aim(alliance: FieldSpec.Alliance) -> Vector3:
	var corner := goal_corner(alliance)
	var inward := Vector3(1.0, 0.0, side(alliance)).normalized()
	return corner + inward * GOAL_FOOTPRINT * 0.45 + Vector3(0, GOAL_LIP + 0.05, 0)


## Muro (z) por el que corre la rampa de la alianza.
static func ramp_wall_z(alliance: FieldSpec.Alliance) -> float:
	return -HALF * side(alliance)


## x donde empieza la rampa (salida de la portería) y donde está la compuerta (junta 3 = centro).
static func ramp_start_x() -> float:
	return -HALF + GOAL_FOOTPRINT


static func gate_x() -> float:
	return 0.0


## Posición de la pelota número `index` (0 = la primera, junto a la compuerta) sobre la rampa.
static func ramp_slot(alliance: FieldSpec.Alliance, index: int) -> Vector3:
	var start := ramp_start_x()
	var along := gate_x() - ARTIFACT_RADIUS - index * ARTIFACT_DIAMETER
	var t := (along - start) / (gate_x() - start)
	var y := GATE_HEIGHT + ARTIFACT_RADIUS + RAMP_DROP * (1.0 - t)
	var z := ramp_wall_z(alliance) + ARTIFACT_RADIUS * side(alliance) + 0.01 * side(alliance)
	return Vector3(along, y, z)


## Compuerta de la alianza (donde el robot empuja para abrirla).
static func gate_point(alliance: FieldSpec.Alliance) -> Vector3:
	return Vector3(gate_x() + 0.03, GATE_HEIGHT, ramp_wall_z(alliance) + GATE_ZONE.y * side(alliance))


## Zona de carga de la alianza: esquina del público junto a su área (roja en +Z).
static func loading_zone_center(alliance: FieldSpec.Alliance) -> Vector3:
	return Vector3(HALF - LOADING_ZONE * 0.5, 0.0, (HALF - LOADING_ZONE * 0.5) * side(alliance))


## Túnel secreto de la alianza: contra su muro, entre la junta 3 (centro) y la 1.
static func tunnel_center(alliance: FieldSpec.Alliance) -> Vector3:
	var z := (HALF - TUNNEL.y * 0.5) * side(alliance)
	return Vector3((gate_x() + HALF - TILE) * 0.5, 0.0, z)


## Zona de base: esquina en la junta W (roja, z = +1 loseta) o Y (azul) con la 1, del lado del
## fondo de la 1 y hacia el centro del campo (así se ve en la foto del campo que mandó el usuario,
## 2026-12-18: el cuadro queda a la altura de la marca cercana, una columna hacia el centro).
static func base_center(alliance: FieldSpec.Alliance) -> Vector3:
	var x := HALF - TILE - BASE_ZONE * 0.5
	var z := (TILE - BASE_ZONE * 0.5) * side(alliance)
	return Vector3(x, 0.0, z)


static func in_base(pos: Vector3, alliance: FieldSpec.Alliance, half_extent := 0.0) -> bool:
	var c := base_center(alliance)
	var h := BASE_ZONE * 0.5 - half_extent
	return absf(pos.x - c.x) <= h and absf(pos.z - c.z) <= h


## Centros de las 3 marcas de cada lado. El lado de la alianza (donde está su portería) es -Z para
## la roja. Filas 2, 3 y 4 desde el público (cerca, en medio, lejos), en la columna junto al muro.
static func spike_centers(alliance: FieldSpec.Alliance) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var z := -(HALF - TILE * 1.5) * side(alliance)
	for row in 3:
		result.append(Vector3(HALF - TILE * (1.5 + row), 0.0, z))
	return result


## Zonas de lanzamiento: triángulo grande del fondo (vértice en el centro del campo, X3) y el
## chico del público (vértice en X1, 2 losetas de base sobre el muro del público).
static func in_launch_zone(pos: Vector3) -> bool:
	# Grande: |z| <= x + HALF... con vértice en (0, 0): de la esquina (-HALF, ±HALF) al centro.
	if pos.x <= 0.0 and absf(pos.z) <= -pos.x:
		return true
	# Chico: vértice en (HALF - TILE, 0), base de 2 losetas en el muro del público.
	var depth := pos.x - (HALF - TILE)
	return depth >= 0.0 and absf(pos.z) <= depth


## Posición del obelisco (fuera del muro del fondo, al centro).
static func obelisk_position() -> Vector3:
	return Vector3(-HALF - 0.16, 0.0, 0.0)


## Salidas de la alianza: tocando su portería o el muro, en su lado (APROX a G304).
static func start_poses(alliance: FieldSpec.Alliance) -> Array[Vector3]:
	var s := side(alliance)
	return [
		Vector3(-HALF + GOAL_FOOTPRINT + 0.3, 0.0, -(HALF - 0.6) * s),
		Vector3(HALF - 0.24, 0.0, -0.45 * s),
	]
