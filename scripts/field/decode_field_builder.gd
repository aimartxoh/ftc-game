class_name DecodeFieldBuilder
extends FieldBuilder
## Campo de CIFRA (temporada 2, basado en DECODE 2025-26) por código, con las medidas de
## DecodeSpec: porterías en las esquinas del fondo con su clasificador (rampa y compuerta),
## obelisco, zonas de carga, túneles secretos, bases, marcas, depósitos y líneas de lanzamiento.
## Geometría simple (cajas) como el campo de la temporada 1. Las piezas (pelotas) se crean aparte.

const TAPE := 2.0 * DecodeSpec.INCH
const PANEL := 0.02
## Rebote de cada superficie (se suma al de la pelota, GameArtifact.BOUNCE = 0.25): foami del piso
## (absorbe), muro de policarbonato y paneles de la portería (rígidos), rampa (casi no rebota).
const FLOOR_BOUNCE := 0.25
const PANEL_BOUNCE := 0.35
const RAMP_BOUNCE := 0.05
## Hueco del arco por donde sale la pelota de la portería hacia la rampa (APROX).
const ARCH_WIDTH := 9.0 * DecodeSpec.INCH
const ARCH_HEIGHT := 10.0 * DecodeSpec.INCH
## Ancho del carril de la rampa (la pelota mide 5 in).
const RAMP_WIDTH := 6.0 * DecodeSpec.INCH
const RAIL_HEIGHT := 7.0 * DecodeSpec.INCH
## Alto de la compuerta sobre el piso de la rampa (APROX).
const GATE_TOP := 4.0 * DecodeSpec.INCH

var decode_zones := {"goals": {}, "gates": {}}


func build(root: Node3D) -> Dictionary:
	_root = root
	_make_materials()
	_materials["green"] = _mat(Color(0.2, 0.78, 0.35), 0.5)
	_materials["purple"] = _mat(Color(0.55, 0.3, 0.85), 0.5)
	_materials["ramp"] = _metal(Color(0.7, 0.72, 0.76))
	_materials["obelisk"] = _mat(Color(0.12, 0.12, 0.14), 0.7)
	_build_floor_and_walls()
	# Piso de foami y muros (los nombres repetidos de Godot salen como @StaticBody3D@n).
	for node: Node in _root.get_children():
		if node is StaticBody3D:
			var bounce := FLOOR_BOUNCE if node.name == &"Floor" else PANEL_BOUNCE
			(node as StaticBody3D).physics_material_override = _bounce(bounce)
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
	# Frente en diagonal, de a (sobre el muro de la rampa) a b (sobre el muro del fondo). Junto a a,
	# abajo, queda el arco por donde la pelota sale hacia la rampa.
	var a := Vector3(corner.x + f, 0, corner.z)
	var b := Vector3(corner.x, 0, corner.z + f * s)
	var lip := DecodeSpec.GOAL_LIP
	var yaw := atan2(-(b.z - a.z), b.x - a.x)
	var along := (b - a).normalized()
	var exit_y := ramp_floor_y(DecodeSpec.ramp_start_x())
	var arch_top := exit_y + ARCH_HEIGHT
	var front := _rotated_static("GoalFront", Vector3(a.distance_to(b), lip - arch_top, PANEL * 1.5),
		(a + b) * 0.5 + Vector3(0, arch_top + (lip - arch_top) * 0.5, 0), yaw, key)
	var low_len := a.distance_to(b) - ARCH_WIDTH
	var low_mid := b - along * low_len * 0.5
	var low_size := Vector3(low_len, arch_top, PANEL * 1.5)
	_rotated_static("GoalFrontLow", low_size, low_mid + Vector3(0, arch_top * 0.5, 0), yaw, key)
	# Debajo del arco, hasta el piso del embudo, también cerrado.
	_rotated_static("GoalArchSill", Vector3(ARCH_WIDTH, exit_y, PANEL * 1.5),
		a + along * ARCH_WIDTH * 0.5 + Vector3(0, exit_y * 0.5, 0), yaw, key)
	_build_funnel(corner, a, b, exit_y)
	for node: Node in _root.get_children():
		if node is StaticBody3D and String(node.name).begins_with("Goal"):
			(node as StaticBody3D).physics_material_override = _bounce(PANEL_BOUNCE)
	# AprilTag del frente (patrón inventado; el número real va en el manual).
	var tag := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.16, 0.004)
	tag.mesh = mesh
	tag.material_override = _materials["tag_white"]
	tag.position = Vector3(0, (lip - arch_top) * 0.5 - 0.15, -PANEL * s)  # cara hacia el campo
	front.add_child(tag)
	# DEPOT: cinta blanca de 30 in al pie del frente.
	var mid := (a + b) * 0.5
	var inward := Vector3(1, 0, s).normalized()
	var depot_mid := mid + inward * 0.04
	_tape(depot_mid - along * DecodeSpec.DEPOT_LENGTH * 0.5, depot_mid + along * DecodeSpec.DEPOT_LENGTH * 0.5, "white")
	decode_zones["goals"][alliance] = {"corner": corner, "aim": DecodeSpec.goal_aim(alliance)}


## Clasificador: rampa física inclinada por el muro desde el arco de la portería hasta la compuerta
## (junta 3, al centro). La pelota rueda sola y se forma contra la compuerta, que es un tope sólido
## hasta que un robot la empuja (`set_gate_open`); entonces las de la rampa siguen rodando y caen al
## túnel secreto. En la salida del arco está el SQUARE: un sensor que cuenta las que pasan.
func _build_classifier(alliance: FieldSpec.Alliance) -> void:
	var s := DecodeSpec.side(alliance)
	var key := "red" if alliance == FieldSpec.Alliance.RED else "blue"
	var start_x := DecodeSpec.ramp_start_x()
	var end_x := DecodeSpec.gate_x() + 0.02
	var wall_z := DecodeSpec.ramp_wall_z(alliance)
	var lane_z := wall_z + RAMP_WIDTH * 0.5 * s
	var y0 := ramp_floor_y(start_x)
	var y1 := ramp_floor_y(end_x)
	var length := Vector2(end_x - start_x, y0 - y1).length()
	var tilt := atan2(y0 - y1, end_x - start_x)
	var thick := 0.02
	var mid := Vector3((start_x + end_x) * 0.5, (y0 + y1) * 0.5 - thick * 0.5, lane_z)
	# Canal de aluminio como el real (fotos del usuario): dos varillas abajo donde ruedan las pelotas,
	# barandas de dos barras del lado del campo, una barra arriba y faldón del color de la alianza.
	# Los choques: piso del canal y dos barras de baranda (las de OVERFLOW ruedan sobre la fila sin
	# caerse al campo). El lado del muro es el muro.
	var floor_body := _static_box("RampFloor", Vector3(length, thick, RAMP_WIDTH), mid, "ramp")
	floor_body.rotation.z = -tilt
	floor_body.physics_material_override = _bounce(RAMP_BOUNCE)
	(floor_body.get_child(1) as Node3D).visible = false
	var bars := [
		[Vector3(0, 0.004, RAMP_WIDTH * 0.25 * s), 0.014, false],
		[Vector3(0, 0.004, -RAMP_WIDTH * 0.25 * s), 0.014, false],
		[Vector3(0, 0.05, (RAMP_WIDTH * 0.5 + 0.008) * s), 0.016, true],
		[Vector3(0, RAIL_HEIGHT, (RAMP_WIDTH * 0.5 + 0.008) * s), 0.016, true],
		[Vector3(0, RAIL_HEIGHT + 0.03, 0), 0.014, false],
	]
	for bar: Array in bars:
		var offset: Vector3 = bar[0]
		var size := Vector3(length, bar[1], bar[1])
		var where := mid + offset.rotated(Vector3.BACK, -tilt)
		var piece: Node3D
		if bar[2]:
			var body := _static_box("RampRail", size, where, "rail")
			body.physics_material_override = _bounce(RAMP_BOUNCE)
			piece = body
		else:
			piece = _visual_box(size, where, "rail")
		piece.rotation.z = -tilt
	for t: float in [0.05, 0.5, 0.95]:
		var p := Vector3(lerpf(start_x, end_x, t), lerpf(y0, y1, t), lane_z + (RAMP_WIDTH * 0.5 + 0.008) * s)
		_visual_box(Vector3(0.018, RAIL_HEIGHT + 0.04, 0.018), p + Vector3(0, RAIL_HEIGHT * 0.5, 0), "rail")
	_skirt(start_x, end_x, y0 - thick, y1 - thick, wall_z + 0.004 * s, key)
	# Salida del arco: repisa plana bajo el arco.
	var lip_len := ARCH_WIDTH * 0.75
	var lip_depth := RAMP_WIDTH + 0.012
	var lip_center := Vector3(start_x - lip_len * 0.5 + 0.01, y0 - thick * 0.5, wall_z + lip_depth * 0.5 * s)
	var lip := _static_box("RampLip", Vector3(lip_len + 0.02, thick, lip_depth), lip_center, "ramp")
	lip.physics_material_override = _bounce(RAMP_BOUNCE)
	# La baranda sigue derecha bajo el arco: la pelota que sale hacia el campo la topa y rueda pegada al muro.
	var guide_z := wall_z + (RAMP_WIDTH + 0.006) * s
	var guide := _static_box("RampGuide", Vector3(lip_len + 0.02, 0.08, 0.012),
		Vector3(start_x - lip_len * 0.5, y0 + 0.04, guide_z), "ramp")
	guide.physics_material_override = _bounce(RAMP_BOUNCE)
	# Compuerta: tope sólido al final de la rampa, de 4 in: detiene a las clasificadas (centro a
	# 2.5 in) y deja pasar por encima a las de OVERFLOW, que ruedan sobre la fila.
	var gate_pos := Vector3(end_x + 0.0125, y1 + GATE_TOP * 0.5, lane_z)
	var gate := _static_box("Gate", Vector3(0.025, GATE_TOP, RAMP_WIDTH), gate_pos, key)
	gate.physics_material_override = _bounce(RAMP_BOUNCE)
	decode_zones["gates"][alliance] = gate
	# SQUARE: sensor en la salida del arco; lo lee el partido (señal body_entered).
	var square := Area3D.new()
	square.name = "Square"
	square.collision_layer = 0
	square.collision_mask = FieldBuilder.SAMPLE_LAYER
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.06, DecodeSpec.ARTIFACT_DIAMETER, RAMP_WIDTH)
	shape.shape = box
	square.add_child(shape)
	square.position = Vector3(start_x + 0.05, y0 + DecodeSpec.ARTIFACT_RADIUS, lane_z)
	_root.add_child(square)
	decode_zones.get_or_add("squares", {})[alliance] = square
	# Zona de la compuerta (cinta de 10 in del color de la alianza).
	var gz := DecodeSpec.gate_point(alliance)
	_tape(Vector3(gz.x - DecodeSpec.GATE_ZONE.x * 0.5, 0, gz.z + 0.05 * s),
		Vector3(gz.x + DecodeSpec.GATE_ZONE.x * 0.5, 0, gz.z + 0.05 * s), key)


## Faldón de plástico del color de la alianza bajo la rampa, pegado al muro (solo se ve).
func _skirt(x0: float, x1: float, top0: float, top1: float, z: float, key: String) -> void:
	var vertices := PackedVector3Array([
		Vector3(x0, 0.0, z), Vector3(x0, top0, z), Vector3(x1, top1, z),
		Vector3(x0, 0.0, z), Vector3(x1, top1, z), Vector3(x1, 0.0, z),
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material: StandardMaterial3D = (_materials[key] as StandardMaterial3D).duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	_root.add_child(instance)


## Abre (sin choque, levantada) o cierra la compuerta de la alianza.
func set_gate_open(alliance: FieldSpec.Alliance, open: bool) -> void:
	var gate: StaticBody3D = decode_zones["gates"][alliance]
	gate.collision_layer = 0 if open else FieldBuilder.FIELD_LAYER
	var mesh: Node3D = gate.get_child(1)
	mesh.position.y = 0.16 if open else 0.0
	# Las pelotas detenidas en la rampa se duermen: hay que despertarlas para que sigan rodando.
	for node: Node in _root.get_tree().get_nodes_in_group("artifacts"):
		(node as RigidBody3D).sleeping = false


## Altura del piso de la rampa en `x` (baja hacia la compuerta).
static func ramp_floor_y(x: float) -> float:
	var start := DecodeSpec.ramp_start_x()
	var t := clampf((x - start) / (DecodeSpec.gate_x() - start), 0.0, 1.0)
	return DecodeSpec.GATE_HEIGHT + DecodeSpec.RAMP_DROP * (1.0 - t)


## Embudo adentro de la portería: piso inclinado del triángulo (esquina, a, b) que baja hacia el
## arco (en a). La pelota que entra por arriba rebota en los paneles, cae aquí y rueda al arco.
func _build_funnel(corner: Vector3, a: Vector3, b: Vector3, exit_y: float) -> void:
	var high := exit_y + 0.3
	var top := PackedVector3Array([
		Vector3(corner.x, high, corner.z), Vector3(a.x, exit_y, a.z), Vector3(b.x, high, b.z),
	])
	var points := PackedVector3Array()
	for p: Vector3 in top:
		points.append(p)
		points.append(Vector3(p.x, p.y - 0.03, p.z))
	var body := StaticBody3D.new()
	body.name = "GoalFunnel"
	body.collision_layer = FieldBuilder.FIELD_LAYER
	body.collision_mask = 0
	body.physics_material_override = _bounce(RAMP_BOUNCE)
	var shape := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = points
	shape.shape = convex
	body.add_child(shape)
	_root.add_child(body)


func _bounce(value: float) -> PhysicsMaterial:
	var material := PhysicsMaterial.new()
	material.bounce = value
	material.friction = 0.6
	return material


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
