class_name FieldBuilder
extends RefCounted
## Construye el campo de ABISAL por código a partir de FieldSpec.
## Geometría simple (cajas y cilindros) para el prototipo; los modelos finales vendrán de Onshape.

const FIELD_LAYER := 1
const ROBOT_LAYER := 2
const SAMPLE_LAYER := 4
const LIFT_TIP_LAYER := 8

var zones := {
	"baskets": [] as Array[ScoringZone],
	"net_zones": [] as Array[ScoringZone],
	"observation": {},
	"low_rungs": {},
}

var _root: Node3D
var _materials := {}


func build(root: Node3D) -> Dictionary:
	_root = root
	_make_materials()
	_build_floor_and_walls()
	_build_submersible()
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		_build_baskets(alliance)
		_build_net_zone(alliance)
		_build_observation_zone(alliance)
		_build_ascent_zone(alliance)
	return zones


## Posiciones iniciales de las 80 muestras: [color, posición, giro en Y].
## APROX: el manual marca 3 muestras de alianza frente a cada zona de observación y
## 3 amarillas frente a cada zona de red; no dice dónde van las demás, así que
## se colocan en una sola capa dentro de la zona del sumergible.
static func sample_layout() -> Array:
	var layout: Array = []
	var y := FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002
	var half := FieldSpec.HALF
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var own_color := FieldSpec.sample_color_for(alliance)
		for i in 3:
			var spike := Vector3(half - 0.30 - 0.26 * i, y, half - 1.0)
			layout.append([own_color, FieldSpec.mirror(spike, alliance), PI * 0.5])
			var yellow_spike := Vector3(half - 1.0, y, -half + 0.30 + 0.26 * i)
			layout.append([FieldSpec.SampleColor.YELLOW, FieldSpec.mirror(yellow_spike, alliance), 0.0])

	var pool: Array[FieldSpec.SampleColor] = []
	for i in FieldSpec.YELLOW_SAMPLES - 6:
		pool.append(FieldSpec.SampleColor.YELLOW)
	for i in FieldSpec.ALLIANCE_SAMPLES - 3:
		pool.append(FieldSpec.SampleColor.RED)
		pool.append(FieldSpec.SampleColor.BLUE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2425
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp

	# Dentro del sumergible: 5 columnas a lo ancho (X) y filas a lo largo (Z).
	var cols := 5
	var spacing := Vector2(0.12, 0.068)
	var rows := ceili(float(pool.size()) / cols)
	var origin := Vector2(-spacing.x * (cols - 1) * 0.5, -spacing.y * (rows - 1) * 0.5)
	for i in pool.size():
		var cell := Vector2(i % cols, i / cols)
		var pos := origin + cell * spacing
		layout.append([pool[i], Vector3(pos.x, y, pos.y), 0.0])
	return layout


## Crea las 80 muestras en su posición inicial como hijas de `parent`.
## Espécimen de la alianza del robot que empieza en su garra (precarga).
static func preload_specimen(parent: Node3D, robot: Robot) -> GameSample:
	var color := FieldSpec.sample_color_for(robot.alliance)
	var material := StandardMaterial3D.new()
	material.albedo_color = GameSample.COLORS[color]
	material.roughness = 0.55
	var sample := GameSample.create(color, material)
	sample.make_specimen()
	# Se pone en la garra ANTES de entrar al árbol: si nace en el origen y luego se teletransporta
	# como cuerpo cinemático, Jolt lo "barre" por el camino y lanza las muestras del sumergible.
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	sample.freeze = true
	sample.transform = Transform3D(robot.global_basis, robot.claw_position())
	parent.add_child(sample)
	robot.preload_sample(sample)
	return sample


static func spawn_samples(parent: Node3D) -> Array[GameSample]:
	var materials := {}
	for color: FieldSpec.SampleColor in GameSample.COLORS:
		var material := StandardMaterial3D.new()
		material.albedo_color = GameSample.COLORS[color]
		material.roughness = 0.55
		materials[color] = material
	var spawned: Array[GameSample] = []
	for entry: Array in sample_layout():
		var sample := GameSample.create(entry[0], materials[entry[0]])
		sample.position = entry[1]
		sample.rotation.y = entry[2]
		parent.add_child(sample)
		spawned.append(sample)
	return spawned


func _make_materials() -> void:
	# Paleta tomada de las imágenes de referencia del usuario (atardecer cálido, sombras moradas).
	_materials = {
		"floor": _mat(Color(0.27, 0.27, 0.29), 0.95),
		"seam": _mat(Color(0.17, 0.17, 0.18), 0.95),
		"wall": _polycarbonate(),
		"rail": _metal(Color(0.78, 0.8, 0.84)),
		"rail_dark": _mat(Color(0.08, 0.08, 0.1), 0.5),
		"metal": _metal(Color(0.82, 0.84, 0.88)),
		"rung": _metal(Color(0.7, 0.72, 0.75)),
		"red": _mat(Color(0.85, 0.13, 0.12), 0.6),
		"blue": _mat(Color(0.12, 0.28, 0.82), 0.6),
		"white": _mat(Color(0.95, 0.95, 0.92), 0.8),
		"tag_white": _mat(Color(0.96, 0.96, 0.94), 0.9),
		"tag_black": _mat(Color(0.03, 0.03, 0.04), 0.9),
	}


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _metal(color: Color) -> StandardMaterial3D:
	var material := _mat(color, 0.32)
	material.metallic = 0.85
	return material


func _polycarbonate() -> StandardMaterial3D:
	var material := _mat(Color(0.85, 0.9, 1.0, 0.14), 0.05)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.metallic_specular = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _alliance_mat(alliance: FieldSpec.Alliance) -> Material:
	return _materials["red"] if alliance == FieldSpec.Alliance.RED else _materials["blue"]


func _build_floor_and_walls() -> void:
	var size := FieldSpec.FIELD_SIZE
	var t := FieldSpec.WALL_THICKNESS
	var h := FieldSpec.WALL_HEIGHT
	# Grueso (1 m) para que nada lo atraviese al ser empujado contra un muro (antes 2 cm).
	_static_box("Floor", Vector3(size + 2.0 * t, 1.0, size + 2.0 * t), Vector3(0, -0.5, 0), "floor")
	var edge := FieldSpec.HALF + t * 0.5
	# Muros de policarbonato con riel de aluminio arriba y perfil oscuro abajo.
	var spans := [
		[Vector3(size + 2.0 * t, h, t), Vector3(0, 0, -edge)],
		[Vector3(size + 2.0 * t, h, t), Vector3(0, 0, edge)],
		[Vector3(t, h, size), Vector3(-edge, 0, 0)],
		[Vector3(t, h, size), Vector3(edge, 0, 0)],
	]
	for span: Array in spans:
		var wall_size: Vector3 = span[0]
		var base: Vector3 = span[1]
		_static_box("Wall", wall_size, base + Vector3(0, h * 0.5, 0), "wall")
		# Respaldo invisible de 50 cm hacia afuera: con el muro de 1 in, un robot empujado
		# por otro contra el muro lo atravesaba y caía fuera del campo.
		var outward := base.normalized()
		var backing := Vector3(
			wall_size.x if absf(outward.x) < 0.5 else 0.5, 1.0, wall_size.z if absf(outward.z) < 0.5 else 0.5
		)
		_collider_box(backing, base + outward * (0.25 - t * 0.5) + Vector3(0, 0.5, 0))
		var rail_size := Vector3(maxf(wall_size.x, 0.03), 0.03, maxf(wall_size.z, 0.03))
		_visual_box(rail_size, base + Vector3(0, h, 0), "rail")
		_visual_box(rail_size, base + Vector3(0, h * 0.55, 0), "rail")
		_visual_box(Vector3(rail_size.x, 0.05, rail_size.z), base + Vector3(0, 0.025, 0), "rail_dark")
	_build_wall_markers()
	# Juntas de las 36 losetas de 24 in.
	var tile := 24.0 * FieldSpec.INCH
	for i in range(1, 6):
		var offset := -FieldSpec.HALF + tile * i
		_visual_box(Vector3(0.006, 0.001, size), Vector3(offset, 0.0005, 0), "seam")
		_visual_box(Vector3(size, 0.001, 0.006), Vector3(0, 0.0005, offset), "seam")


## Marcadores tipo AprilTag en los muros (patrón inventado, solo decorativo).
func _build_wall_markers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots := [
		[Vector3(-0.9, 0, -1), 0.0], [Vector3(0.9, 0, -1), 0.0],
		[Vector3(-0.9, 0, 1), PI], [Vector3(0.9, 0, 1), PI],
		[Vector3(-1, 0, 0), PI * 0.5], [Vector3(1, 0, 0), -PI * 0.5],
	]
	var h := FieldSpec.WALL_HEIGHT
	for spot: Array in spots:
		var dir: Vector3 = spot[0]
		var pos := Vector3(dir.x * (FieldSpec.HALF if dir.z == 0 else 1.0), h * 0.6, dir.z * FieldSpec.HALF)
		if dir.z != 0:
			pos.x = dir.x
		pos += Vector3(-dir.x if dir.z == 0 else 0.0, 0, -dir.z) * 0.02
		var holder := Node3D.new()
		holder.position = pos
		holder.rotation.y = spot[1]
		_root.add_child(holder)
		_attach_box(holder, Vector3(0.2, 0.2, 0.004), Vector3.ZERO, "tag_white")
		for gx in 4:
			for gy in 4:
				if gx == 0 or gy == 0 or gx == 3 or gy == 3 or rng.randf() < 0.5:
					var cell := Vector3(-0.06 + gx * 0.04, -0.06 + gy * 0.04, 0.003)
					_attach_box(holder, Vector3(0.04, 0.04, 0.002), cell, "tag_black")


func _attach_box(parent: Node3D, size: Vector3, pos: Vector3, material_key: String) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _materials[material_key]
	mesh_instance.position = pos
	parent.add_child(mesh_instance)


## Sumergible como en el dibujo de la estructura (imagen del usuario, 2026-12-13): marco de
## 4 postes; en cada lado corto (el que da a una alianza) va el chamber de esa alianza entre los
## dos postes, con la barra baja abajo y la alta arriba; en los lados largos, la barra baja y
## la barra alta de ascenso; patas inclinadas hacia afuera en los lados largos.
func _build_submersible() -> void:
	var half_x := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5  # lado corto, frente a las alianzas
	var half_z := FieldSpec.SUBMERSIBLE_ZONE.y * 0.5  # lado largo
	var bar := 0.025
	var barrier_h := FieldSpec.BARRIER_HEIGHT
	var size_x := half_x * 2.0
	var size_z := half_z * 2.0
	_static_box("BarrierRed", Vector3(size_x, barrier_h, bar), Vector3(0, barrier_h * 0.5, half_z), "rail_dark")
	_static_box("BarrierBlue", Vector3(size_x, barrier_h, bar), Vector3(0, barrier_h * 0.5, -half_z), "rail_dark")
	_static_box("BarrierEast", Vector3(bar, barrier_h, size_z), Vector3(half_x, barrier_h * 0.5, 0), "rail_dark")
	_static_box("BarrierWest", Vector3(bar, barrier_h, size_z), Vector3(-half_x, barrier_h * 0.5, 0), "rail_dark")

	var post := 0.035
	var top := FieldSpec.HIGH_RUNG_TOP
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_static_box("Post", Vector3(post, top, post), Vector3(sx * half_x, top * 0.5, sz * half_z), "metal")
			# Pata inclinada hacia afuera (APROX: según el dibujo, ~9 in más allá del marco).
			var leg := _visual_box(Vector3(0.03, 0.62, 0.03), Vector3.ZERO, "metal")
			leg.position = Vector3(sx * (half_x + FieldSpec.OUTRIGGER_LENGTH * 0.5), 0.27, sz * half_z)
			leg.rotation.z = sx * 0.42
	# Marco de arriba en los lados cortos.
	for sz: float in [-1.0, 1.0]:
		_static_box("TopBar", Vector3(size_x, 0.03, 0.03), Vector3(0, top - 0.015, sz * half_z), "metal")

	# Chamber de cada alianza, en su lado corto, entre los dos postes.
	var pipe := FieldSpec.CHAMBER_PIPE
	for sz: float in [-1.0, 1.0]:
		var color := "red" if sz > 0.0 else "blue"
		for chamber_top: float in [FieldSpec.LOW_CHAMBER_TOP, FieldSpec.HIGH_CHAMBER_TOP]:
			var chamber_pos := Vector3(0, chamber_top - pipe * 0.5, sz * half_z)
			_static_box("Chamber", Vector3(size_x - post, pipe, pipe), chamber_pos, color)

	# Barras de ascenso en los lados largos: baja (nivel 1) y alta (arriba del marco).
	var r := FieldSpec.RUNG_DIAMETER * 0.5
	for sx: float in [-1.0, 1.0]:
		_static_rung("HighRung", Vector3(sx * half_x, FieldSpec.HIGH_RUNG_TOP - r, 0))
		_static_rung("LowRung", Vector3(sx * half_x, FieldSpec.LOW_RUNG_TOP - r, 0))


func _build_baskets(alliance: FieldSpec.Alliance) -> void:
	var opening := FieldSpec.BASKET_OPENING
	for basket: Array in FieldSpec.baskets(alliance):
		var center: Vector3 = basket[1]
		var lip := center.y + FieldSpec.BASKET_DEPTH * 0.5
		_build_open_box(center, Vector3(opening.x, FieldSpec.BASKET_DEPTH, opening.y), _alliance_mat(alliance))
		# Soporte desde el suelo hasta el fondo de la canasta.
		var mount_h := lip - FieldSpec.BASKET_DEPTH
		# Pegado al muro: con 5 mm de separación, el chasis quedaba atrapado entre poste y muro.
		var mount_pos := Vector3(center.x, mount_h * 0.5, signf(center.z) * (FieldSpec.HALF - 0.0175))
		_static_box("BasketMount", Vector3(0.03, mount_h, 0.035), mount_pos, "metal")

		var inner := BoxShape3D.new()
		inner.size = Vector3(opening.x - 0.015, FieldSpec.BASKET_DEPTH - 0.02, opening.y - 0.015)
		var zone := ScoringZone.create(basket[0], alliance, inner, SAMPLE_LAYER)
		zone.position = center + Vector3(0, -0.005, 0)
		_root.add_child(zone)
		(zones["baskets"] as Array[ScoringZone]).append(zone)


func _build_net_zone(alliance: FieldSpec.Alliance) -> void:
	var leg := FieldSpec.NET_ZONE_LEG
	var corner := Vector3(FieldSpec.HALF, 0, -FieldSpec.HALF)
	var a := corner
	var b := corner + Vector3(-leg, 0, 0)
	var c := corner + Vector3(0, 0, leg)
	var points := PackedVector3Array()
	for p: Vector3 in [a, b, c]:
		var m := FieldSpec.mirror(p, alliance)
		points.append(m)
		points.append(m + Vector3(0, 0.3, 0))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var zone := ScoringZone.create("net_zone", alliance, shape, SAMPLE_LAYER)
	_root.add_child(zone)
	(zones["net_zones"] as Array[ScoringZone]).append(zone)
	# Cinta diagonal de la zona de red.
	var mid := FieldSpec.mirror((b + c) * 0.5, alliance)
	var tape_key := "red" if alliance == FieldSpec.Alliance.RED else "blue"
	var tape := _visual_box(Vector3(leg * sqrt(2.0), 0.0015, 0.025), mid + Vector3(0, 0.001, 0), tape_key)
	tape.rotation.y = -PI * 0.25


func _build_observation_zone(alliance: FieldSpec.Alliance) -> void:
	# APROX: el manual la describe como un polígono de 4 lados; aquí es un rectángulo.
	var size := FieldSpec.OBSERVATION_ZONE
	var center := FieldSpec.observation_zone_center(alliance)
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 0.4, size.y)
	# También detecta muestras: ahí el human player les pone el clip.
	var zone := ScoringZone.create("park", alliance, shape, ROBOT_LAYER | SAMPLE_LAYER)
	zone.position = center + Vector3(0, 0.2, 0)
	_root.add_child(zone)
	zones["observation"][alliance] = zone
	var color_key := "red" if alliance == FieldSpec.Alliance.RED else "blue"
	var inward := -1.0 if alliance == FieldSpec.Alliance.RED else 1.0
	_visual_box(Vector3(size.x, 0.0015, 0.025), center + Vector3(0, 0.001, inward * size.y * 0.5), color_key)
	_visual_box(Vector3(0.025, 0.0015, size.y), center + Vector3(inward * size.x * 0.5, 0.001, 0), color_key)


func _build_ascent_zone(alliance: FieldSpec.Alliance) -> void:
	# APROX: la alianza roja asciende por el lado largo +X del sumergible.
	var low_x := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5
	var r := FieldSpec.RUNG_DIAMETER * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.08, 0.08, FieldSpec.RUNG_LENGTH)
	var zone := ScoringZone.create("ascent_1", alliance, shape, LIFT_TIP_LAYER)
	zone.position = FieldSpec.mirror(Vector3(low_x, FieldSpec.LOW_RUNG_TOP - r, 0), alliance)
	_root.add_child(zone)
	zones["low_rungs"][alliance] = zone


func _build_open_box(center: Vector3, inner: Vector3, material: Material) -> void:
	var t := 0.006
	var h := inner.y
	var key := "basket_%d" % _materials.size()
	_materials[key] = material
	_static_box("BasketBottom", Vector3(inner.x + 2 * t, t, inner.z + 2 * t), center - Vector3(0, h * 0.5, 0), key)
	_static_box("BasketSide", Vector3(t, h, inner.z), center + Vector3(inner.x * 0.5 + t * 0.5, 0, 0), key)
	_static_box("BasketSide", Vector3(t, h, inner.z), center - Vector3(inner.x * 0.5 + t * 0.5, 0, 0), key)
	_static_box("BasketSide", Vector3(inner.x + 2 * t, h, t), center + Vector3(0, 0, inner.z * 0.5 + t * 0.5), key)
	_static_box("BasketSide", Vector3(inner.x + 2 * t, h, t), center - Vector3(0, 0, inner.z * 0.5 + t * 0.5), key)


func _static_box(node_name: String, size: Vector3, pos: Vector3, material_key: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = FIELD_LAYER
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _materials[material_key]
	body.add_child(mesh_instance)
	_root.add_child(body)
	return body


## Solo colisión, sin malla.
func _collider_box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "WallBacking"
	body.collision_layer = FIELD_LAYER
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_root.add_child(body)


func _static_rung(node_name: String, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = FIELD_LAYER
	body.collision_mask = 0
	body.position = pos
	body.rotation.x = PI * 0.5
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = FieldSpec.RUNG_DIAMETER * 0.5
	cylinder.height = FieldSpec.RUNG_LENGTH
	shape.shape = cylinder
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = cylinder.radius
	mesh.bottom_radius = cylinder.radius
	mesh.height = cylinder.height
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _materials["rung"]
	body.add_child(mesh_instance)
	_root.add_child(body)


func _visual_box(size: Vector3, pos: Vector3, material_key: String) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _materials[material_key]
	mesh_instance.position = pos
	_root.add_child(mesh_instance)
	return mesh_instance
