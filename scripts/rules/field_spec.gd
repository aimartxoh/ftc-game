class_name FieldSpec
extends RefCounted
## Medidas del campo de ABISAL en metros.
## Fuente: Competition Manual de INTO THE DEEP (2024-2025), sección 9.
## Las marcadas APROX no vienen en el texto del manual: hay que verificarlas con los
## dibujos oficiales del campo antes de darlas por buenas.

enum Alliance { RED, BLUE }
enum SampleColor { YELLOW, RED, BLUE }

const INCH := 0.0254

const FIELD_SIZE := 144.0 * INCH
const HALF := FIELD_SIZE * 0.5
const WALL_HEIGHT := 12.0 * INCH  # APROX
const WALL_THICKNESS := 1.0 * INCH  # APROX

const SAMPLE_SIZE := Vector3(3.5 * INCH, 1.5 * INCH, 1.5 * INCH)
const SAMPLE_MASS := 0.03  # kg, APROX
const YELLOW_SAMPLES := 40
const ALLIANCE_SAMPLES := 20

## Zona del sumergible: el lado corto (27.5 in, en X) da a cada alianza y lleva su chamber;
## el lado largo (42.75 in, en Z) lleva las barras de ascenso. Así el robot sale de su muro y
## avanza derecho hasta su chamber.
const SUBMERSIBLE_ZONE := Vector2(27.5 * INCH, 42.75 * INCH)
const BARRIER_HEIGHT := 2.0 * INCH
const OUTRIGGER_LENGTH := 9.25 * INCH
const LOW_RUNG_TOP := 20.0 * INCH
const HIGH_RUNG_TOP := 36.0 * INCH
const RUNG_LENGTH := 44.5 * INCH
const RUNG_DIAMETER := 1.0 * INCH
const LOW_CHAMBER_TOP := 13.0 * INCH
const HIGH_CHAMBER_TOP := 26.0 * INCH
const CHAMBER_WIDTH := 26.5 * INCH
## Diámetro del tubo de las barras del chamber (APROX: tubo de 1 in).
const CHAMBER_PIPE := 1.05 * INCH
## APROX: lo que tarda el human player en poner el clip a una muestra (el manual no lo fija).
const SPECIMEN_CLIP_SECONDS := 2.0
## Lugares en la pared del fondo de la zona de observación donde el human player cuelga
## los especímenes (APROX: el manual no fija posiciones). El clip queda sobre el borde del muro.
const WALL_SPECIMEN_SLOTS := 5

const LOW_BASKET_LIP := 25.75 * INCH
const HIGH_BASKET_LIP := 43.0 * INCH
const BASKET_OPENING := Vector2(8.85 * INCH, 5.5 * INCH)
const BASKET_DEPTH := 8.0 * INCH  # APROX

const NET_ZONE_LEG := 22.75 * INCH
const OBSERVATION_ZONE := Vector2(36.6 * INCH, 13.1 * INCH)

const ROBOT_START_CUBE := 18.0 * INCH
const ROBOT_MAX_FOOTPRINT := Vector2(20.0 * INCH, 42.0 * INCH)

## Caché de basket_solids().
static var _basket_solids: Array[AABB] = []
static var _structure_solids: Array = []


## Las alianzas son simétricas por un giro de 180° alrededor del centro del campo.
## La roja juega desde +Z mirando hacia -Z; la azul, al revés.
static func mirror(point: Vector3, alliance: Alliance) -> Vector3:
	if alliance == Alliance.RED:
		return point
	return Vector3(-point.x, point.y, -point.z)


## APROX: esquina de las canastas rojas. El texto del manual no dice qué esquina es;
## se asume la esquina lejana del mismo lado (+X) que la zona de observación roja,
## junto al área de la alianza azul. Así cada esquina tiene una sola zona.
static func net_corner(alliance: Alliance) -> Vector3:
	return mirror(Vector3(HALF, 0.0, -HALF), alliance)


static func observation_zone_center(alliance: Alliance) -> Vector3:
	var center := Vector3(
		HALF - OBSERVATION_ZONE.x * 0.5, 0.0, HALF - OBSERVATION_ZONE.y * 0.5
	)
	return mirror(center, alliance)


## x de las barras de ascenso (baja y alta) de cada alianza: lado largo +X para la roja (APROX).
static func rung_x(alliance: Alliance) -> float:
	return mirror(Vector3(SUBMERSIBLE_ZONE.x * 0.5, 0, 0), alliance).x


## Barra de especímenes (chamber) de cada alianza: el lado del sumergible que da a su muro.
static func chamber_z(alliance: Alliance) -> float:
	return SUBMERSIBLE_ZONE.y * 0.5 if alliance == Alliance.RED else -SUBMERSIBLE_ZONE.y * 0.5


## Si el centro de una muestra en `pos` está dentro del cuadrado de la zona de observación de
## `alliance` (en el suelo, no en el aire).
static func in_observation_zone(pos: Vector3, alliance: Alliance) -> bool:
	var local := mirror(pos, alliance)
	var center := observation_zone_center(Alliance.RED)
	return absf(local.x - center.x) <= OBSERVATION_ZONE.x * 0.5 \
		and absf(local.z - center.z) <= OBSERVATION_ZONE.y * 0.5 and pos.y < 0.15


## Si una muestra en `pos` toca el muro del fondo de la zona de observación de `alliance`,
## dentro del ancho del cuadrado (pedido del usuario: así se convierte en clip al instante).
static func touches_observation_wall(pos: Vector3, alliance: Alliance) -> bool:
	var local := mirror(pos, alliance)  # la vista de la roja: su muro es z = +HALF
	var center := observation_zone_center(Alliance.RED)
	var inside_x := absf(local.x - center.x) <= OBSERVATION_ZONE.x * 0.5
	# Media muestra (puede estar girada) + 2 cm de margen hasta la cara del muro.
	var near_wall := local.z >= HALF - SAMPLE_SIZE.x * 0.5 - 0.02
	return inside_x and near_wall and pos.y < WALL_HEIGHT


## Posición del espécimen colgado en el lugar `index` de la pared de su alianza.
static func wall_specimen_slot(alliance: Alliance, index: int) -> Vector3:
	var center := observation_zone_center(Alliance.RED)
	var x := center.x - 0.3 + index * 0.15
	var y := WALL_HEIGHT - SAMPLE_SIZE.y * 0.5 - 0.008
	var z := HALF - SAMPLE_SIZE.z * 0.5 - 0.004
	return mirror(Vector3(x, y, z), alliance)


static func sample_color_for(alliance: Alliance) -> SampleColor:
	return SampleColor.RED if alliance == Alliance.RED else SampleColor.BLUE


## Canastas de la alianza: [[evento, centro de la caja interior], ...]. APROX: posiciones sobre
## la pared; dejan sitio para que el chasis llegue debajo.
static func baskets(alliance: Alliance) -> Array:
	var wall_z := -HALF + BASKET_OPENING.y * 0.5 + 0.01
	var result := []
	for spec: Array in [["low_basket", LOW_BASKET_LIP, HALF - 0.55], ["high_basket", HIGH_BASKET_LIP, HALF - 0.27]]:
		var lip: float = spec[1]
		result.append([spec[0], mirror(Vector3(spec[2], lip - BASKET_DEPTH * 0.5, wall_z), alliance)])
	return result


## Volumen sólido de las 4 canastas (caja exterior, con paredes y fondo), para que el brazo
## de los robots no las atraviese.
static func basket_solids() -> Array[AABB]:
	if not _basket_solids.is_empty():
		return _basket_solids
	var result: Array[AABB] = _basket_solids
	var size := Vector3(BASKET_OPENING.x + 0.012, BASKET_DEPTH + 0.006, BASKET_OPENING.y + 0.012)
	for alliance: Alliance in [Alliance.RED, Alliance.BLUE]:
		for basket: Array in baskets(alliance):
			var center: Vector3 = basket[1] - Vector3(0, 0.003, 0)
			result.append(AABB(center - size * 0.5, size))
	return result


## Estructura del campo contra la que chocan los mecanismos de los robots (elevador, garra, gancho;
## el chasis ya choca por física): postes y marco del sumergible, barras de ascenso, barras de los
## chambers y muros. Cada elemento: [AABB, tipo] con tipo "post", "top", "rung", "chamber" o "wall".
## Medidas como en FieldBuilder._build_submersible.
static func structure_solids() -> Array:
	if not _structure_solids.is_empty():
		return _structure_solids
	var result := _structure_solids
	var half_x := SUBMERSIBLE_ZONE.x * 0.5
	var half_z := SUBMERSIBLE_ZONE.y * 0.5
	var post := 0.035
	var top := HIGH_RUNG_TOP
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := Vector3(sx * half_x - post * 0.5, 0.0, sz * half_z - post * 0.5)
			result.append([AABB(corner, Vector3(post, top, post)), "post"])
	for sz: float in [-1.0, 1.0]:
		result.append([AABB(Vector3(-half_x, top - 0.03, sz * half_z - 0.015), Vector3(half_x * 2.0, 0.03, 0.03)), "top"])
		for chamber_top: float in [LOW_CHAMBER_TOP, HIGH_CHAMBER_TOP]:
			result.append([AABB(Vector3(-half_x, chamber_top - CHAMBER_PIPE, sz * half_z - CHAMBER_PIPE * 0.5),
				Vector3(half_x * 2.0, CHAMBER_PIPE, CHAMBER_PIPE)), "chamber"])
	var d := RUNG_DIAMETER
	for sx: float in [-1.0, 1.0]:
		for rung_top: float in [LOW_RUNG_TOP, HIGH_RUNG_TOP]:
			var start := Vector3(sx * half_x - d * 0.5, rung_top - d, -RUNG_LENGTH * 0.5)
			result.append([AABB(start, Vector3(d, d, RUNG_LENGTH)), "rung"])
	var wall_h := WALL_HEIGHT
	var length := HALF * 2.0 + 2.0
	for s: float in [-1.0, 1.0]:
		var edge := s * HALF + (0.0 if s > 0 else -0.5)
		result.append([AABB(Vector3(-HALF - 1.0, 0.0, edge), Vector3(length, wall_h, 0.5)), "wall"])
		result.append([AABB(Vector3(edge, 0.0, -HALF - 1.0), Vector3(0.5, wall_h, length)), "wall"])
	return result
