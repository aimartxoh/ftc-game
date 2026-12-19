class_name DecodeFieldBuilder
extends FieldBuilder
## Campo de CIFRA (temporada 2, basado en DECODE 2025-26) por código, con las medidas de
## DecodeSpec: porterías en las esquinas del fondo con su clasificador (rampa y compuerta),
## obelisco, zonas de carga, túneles secretos, bases, marcas, depósitos y líneas de lanzamiento.
## Geometría simple (cajas) como el campo de la temporada 1. Las piezas (pelotas) se crean aparte.

const TAPE := 2.0 * DecodeSpec.INCH
const PANEL := 0.02

var decode_zones := {"goals": {}, "gates": {}}


func build(root: Node3D) -> Dictionary:
	_root = root
	_make_materials()
	_materials["green"] = _mat(Color(0.2, 0.78, 0.35), 0.5)
	_materials["purple"] = _mat(Color(0.55, 0.3, 0.85), 0.5)
	_materials["ramp"] = _metal(Color(0.7, 0.72, 0.76))
	_materials["obelisk"] = _mat(Color(0.12, 0.12, 0.14), 0.7)
	_build_floor_and_walls()
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		_build_goal(alliance)
		_build_classifier(alliance)
		_build_zones(alliance)
	_build_launch_lines()
	_build_obelisk()
	return decode_zones


## Portería: dos paneles altos contra los muros (54 in) y el frente en diagonal hasta el labio
## (38.75 in), con su AprilTag (roja 24, azul 20). Lo de adentro queda hueco: ahí caen las pelotas.
func _build_goal(alliance: FieldSpec.Alliance) -> void:
	var s := DecodeSpec.side(alliance)
	var corner := DecodeSpec.goal_corner(alliance)
	var f := DecodeSpec.GOAL_FOOTPRINT
	var key := "red" if alliance == FieldSpec.Alliance.RED else "blue"
	var h := DecodeSpec.GOAL_HEIGHT
	# Panel contra el muro del fondo y panel contra el muro de lado.
	_static_box("GoalBack", Vector3(PANEL, h, f), corner + Vector3(PANEL * 0.5, h * 0.5, f * 0.5 * s), key)
	_static_box("GoalSide", Vector3(f, h, PANEL), corner + Vector3(f * 0.5, h * 0.5, (PANEL * 0.5) * s), key)
	# Frente en diagonal, de (f, 0) a (0, f) desde la esquina.
	var a := Vector3(corner.x + f, 0, corner.z)
	var b := Vector3(corner.x, 0, corner.z + f * s)
	var lip := DecodeSpec.GOAL_LIP
	var front := _rotated_static("GoalFront", Vector3(a.distance_to(b), lip, PANEL * 1.5), (a + b) * 0.5
		+ Vector3(0, lip * 0.5, 0), atan2(-(b.z - a.z), b.x - a.x), key)
	# AprilTag del frente (patrón inventado; el número real va en el manual).
	var tag := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.16, 0.004)
	tag.mesh = mesh
	tag.material_override = _materials["tag_white"]
	tag.position = Vector3(0, lip * 0.5 - 0.15, -PANEL * s)  # cara hacia el campo
	front.add_child(tag)
	# DEPOT: cinta blanca de 30 in al pie del frente.
	var mid := (a + b) * 0.5
	var along := (b - a).normalized()
	var inward := Vector3(1, 0, s).normalized()
	var depot_mid := mid + inward * 0.04
	_tape(depot_mid - along * DecodeSpec.DEPOT_LENGTH * 0.5, depot_mid + along * DecodeSpec.DEPOT_LENGTH * 0.5, "white")
	decode_zones["goals"][alliance] = {"corner": corner, "aim": DecodeSpec.goal_aim(alliance)}


## Clasificador: rampa inclinada por el muro desde la salida de la portería hasta la compuerta
## (junta 3, al centro); la compuerta es una palanca del color de la alianza.
func _build_classifier(alliance: FieldSpec.Alliance) -> void:
	var s := DecodeSpec.side(alliance)
	var key := "red" if alliance == FieldSpec.Alliance.RED else "blue"
	var top := DecodeSpec.ramp_slot(alliance, DecodeSpec.RAMP_CAPACITY - 1)
	var bottom := DecodeSpec.ramp_slot(alliance, 0)
	var r := DecodeSpec.ARTIFACT_RADIUS
	var start := Vector3(DecodeSpec.ramp_start_x(), top.y - r, bottom.z)
	var finish := Vector3(DecodeSpec.gate_x(), bottom.y - r, bottom.z)
	var length := start.distance_to(finish)
	var tilt := atan2(start.y - finish.y, finish.x - start.x)
	for offset: float in [-r * 0.7, r * 0.7]:
		var rail := _visual_box(Vector3(length, 0.012, 0.012), (start + finish) * 0.5 + Vector3(0, 0, offset), "ramp")
		rail.rotation.z = -tilt
	# Pared de afuera de la rampa (del lado del campo) y soportes.
	var rail_side := _visual_box(Vector3(length, 0.05, 0.01), (start + finish) * 0.5
		+ Vector3(0, 0.03, (r + 0.012) * s), "ramp")
	rail_side.rotation.z = -tilt
	for t: float in [0.1, 0.5, 0.9]:
		var p := start.lerp(finish, t)
		_visual_box(Vector3(0.02, p.y, 0.02), Vector3(p.x, p.y * 0.5, p.z + (r + 0.012) * s), "rail_dark")
	var gate := _visual_box(Vector3(0.025, 0.13, DecodeSpec.ARTIFACT_DIAMETER * 1.2),
		Vector3(DecodeSpec.gate_x() + 0.02, DecodeSpec.GATE_HEIGHT + 0.065, bottom.z), key)
	decode_zones["gates"][alliance] = gate
	# Zona de la compuerta (cinta de 10 in del color de la alianza).
	var gz := DecodeSpec.gate_point(alliance)
	_tape(Vector3(gz.x - DecodeSpec.GATE_ZONE.x * 0.5, 0, gz.z + 0.05 * s),
		Vector3(gz.x + DecodeSpec.GATE_ZONE.x * 0.5, 0, gz.z + 0.05 * s), key)


## Zona de carga (blanca, esquina del público), túnel secreto (contra su muro), base y marcas.
func _build_zones(alliance: FieldSpec.Alliance) -> void:
	var s := DecodeSpec.side(alliance)
	var key := "red" if alliance == FieldSpec.Alliance.RED else "blue"
	var lz := DecodeSpec.loading_zone_center(alliance)
	_square_outline(lz, DecodeSpec.LOADING_ZONE, "white")
	var tunnel := DecodeSpec.tunnel_center(alliance)
	var inner_z := tunnel.z - DecodeSpec.TUNNEL.y * 0.5 * s
	var half_tunnel := DecodeSpec.TUNNEL.x * 0.5
	_tape(Vector3(tunnel.x - half_tunnel, 0, inner_z), Vector3(tunnel.x + half_tunnel, 0, inner_z), key)
	_square_outline(DecodeSpec.base_center(alliance), DecodeSpec.BASE_ZONE, key)
	for center: Vector3 in DecodeSpec.spike_centers(alliance):
		var half := DecodeSpec.SPIKE_LENGTH * 0.5
		_tape(center - Vector3(0, 0, half), center + Vector3(0, 0, half), "white")


## Líneas de lanzamiento: la V grande del fondo (de las esquinas del fondo al centro) y la chica
## del público (vértice a una loseta del muro).
func _build_launch_lines() -> void:
	var h := DecodeSpec.HALF
	var apex := Vector3.ZERO
	_tape(Vector3(-h, 0, -h), apex, "white")
	_tape(Vector3(-h, 0, h), apex, "white")
	var small := Vector3(h - DecodeSpec.TILE, 0, 0)
	_tape(small, Vector3(h, 0, -DecodeSpec.TILE), "white")
	_tape(small, Vector3(h, 0, DecodeSpec.TILE), "white")


## Obelisco: prisma triangular oscuro fuera del muro del fondo; una cara con AprilTag hacia el campo.
func _build_obelisk() -> void:
	var holder := Node3D.new()
	holder.position = DecodeSpec.obelisk_position()
	_root.add_child(holder)
	var prism := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(DecodeSpec.OBELISK_FACE, DecodeSpec.OBELISK_FACE * 0.87, DecodeSpec.OBELISK_HEIGHT)
	mesh.left_to_right = 0.5
	prism.mesh = mesh
	prism.rotation = Vector3(-PI * 0.5, PI * 0.5, 0)
	prism.position.y = DecodeSpec.OBELISK_HEIGHT * 0.5
	prism.material_override = _materials["obelisk"]
	holder.add_child(prism)
	decode_zones["obelisk"] = holder


func _square_outline(center: Vector3, size: float, key: String) -> void:
	var h := size * 0.5 - TAPE * 0.5
	var corners := [Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)]
	for i in 4:
		_tape(center + corners[i], center + corners[(i + 1) % 4], key)


## Cinta en el piso de `from` a `to`.
func _tape(from: Vector3, to: Vector3, key: String) -> void:
	var flat_from := Vector3(from.x, 0, from.z)
	var flat_to := Vector3(to.x, 0, to.z)
	var length := flat_from.distance_to(flat_to) + TAPE
	var strip := _visual_box(Vector3(length, 0.002, TAPE), (flat_from + flat_to) * 0.5 + Vector3(0, 0.001, 0), key)
	strip.rotation.y = atan2(-(flat_to.z - flat_from.z), flat_to.x - flat_from.x)


func _rotated_static(node_name: String, size: Vector3, pos: Vector3, yaw: float, key: String) -> StaticBody3D:
	var body := _static_box(node_name, size, pos, key)
	body.rotation.y = yaw
	return body
