class_name RobotVisual
extends RefCounted
## Aspecto del robot hecho con piezas de kit (perfiles de aluminio, placas, ruedas mecanum,
## hub de control, batería y un elevador lineal de 3 etapas). Solo visual: la colisión
## la define Robot. Más adelante cada pieza vendrá de la tienda y de modelos de Onshape.

## Elevador: largo de cada pieza, altura de su base, distancia detrás de la garra y cuánto
## sobresale la garra sobre su centro.
const STAGE_LENGTH := 0.52
const SLIDE_BOTTOM := 0.075
const SLIDE_BEHIND_CLAW := 0.12
const CLAW_TOP := 0.05

var stage_2: Node3D
var stage_3: Node3D
var claw: Node3D
var _carriage: MeshInstance3D
var _carriage_outer: MeshInstance3D

var _aluminum: StandardMaterial3D
var _dark: StandardMaterial3D


func build(robot: Node3D, alliance: FieldSpec.Alliance, number: String, reach: float) -> void:
	_aluminum = _mat(Color(0.72, 0.73, 0.75), 0.45, 0.85)  # aluminio satinado
	_dark = _mat(Color(0.06, 0.06, 0.065), 0.75, 0.0)  # plástico y goma
	var plate_color := Color(0.62, 0.1, 0.1) if alliance == FieldSpec.Alliance.RED else Color(0.1, 0.22, 0.6)
	var y0 := 0.015

	# Chasis: dos perfiles laterales, dos transversales y placa base.
	for sx: float in [-1.0, 1.0]:
		_box(robot, Vector3(0.048, 0.048, 0.42), Vector3(sx * 0.17, y0 + 0.07, 0), _aluminum)
	for sz: float in [-1.0, 1.0]:
		_box(robot, Vector3(0.39, 0.048, 0.048), Vector3(0, y0 + 0.07, sz * 0.186), _aluminum)
	_box(robot, Vector3(0.3, 0.006, 0.36), Vector3(0, y0 + 0.05, 0), _mat(Color(0.2, 0.2, 0.22), 0.6, 0.3))

	# Ruedas mecanum con motor.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var wheel := _cylinder(robot, 0.048, 0.038, Vector3(sx * 0.215, 0.048, sz * 0.15), _dark)
			wheel.rotation.z = PI * 0.5
			var hub := _cylinder(robot, 0.02, 0.04, Vector3(sx * 0.215, 0.048, sz * 0.15), _aluminum)
			hub.rotation.z = PI * 0.5
			var motor := _cylinder(robot, 0.018, 0.09, Vector3(sx * 0.11, y0 + 0.07, sz * 0.15), _dark)
			motor.rotation.z = PI * 0.5

	# Electrónica: hub de control, batería, interruptor y cables.
	_box(robot, Vector3(0.1, 0.03, 0.14), Vector3(0.07, y0 + 0.11, 0.08), _mat(Color(0.12, 0.12, 0.14), 0.5, 0.2))
	_box(robot, Vector3(0.1, 0.004, 0.02), Vector3(0.07, y0 + 0.127, 0.145), _mat(Color(0.8, 0.38, 0.1), 0.6, 0.0))
	_box(robot, Vector3(0.14, 0.045, 0.05), Vector3(-0.07, y0 + 0.115, 0.12), _mat(Color(0.1, 0.1, 0.1), 0.7, 0.0))
	_box(robot, Vector3(0.06, 0.046, 0.051), Vector3(-0.07, y0 + 0.115, 0.12), _mat(Color(0.75, 0.62, 0.15), 0.7, 0.0))
	_box(robot, Vector3(0.03, 0.025, 0.03), Vector3(0.14, y0 + 0.11, 0.17), _dark)
	for i in 3:
		var wire_color := Color(0.8, 0.1, 0.1) if i == 0 else Color(0.05, 0.05, 0.05)
		var wire_pos := Vector3(0.02 * i - 0.02, y0 + 0.13, 0.0)
		var wire := _cylinder(robot, 0.004, 0.22, wire_pos, _mat(wire_color, 0.6, 0.0))
		wire.rotation.x = PI * 0.5

	# Placas con el número de equipo a cada lado.
	for sx: float in [-1.0, 1.0]:
		var plate := _box(robot, Vector3(0.006, 0.07, 0.3), Vector3(sx * 0.198, y0 + 0.08, 0), _mat(plate_color, 0.7, 0.0))
		var label := Label3D.new()
		label.text = number
		label.font_size = 64
		label.pixel_size = 0.0012
		label.modulate = Color(0.95, 0.95, 0.95)
		label.shaded = true
		label.outline_size = 0
		label.position = Vector3(sx * 0.004, 0, 0)
		label.rotation.y = PI * 0.5 * sx
		plate.add_child(label)

	# Elevador lineal telescópico: base fija y dos etapas del mismo largo que salen en cascada.
	var slide_z := -reach + SLIDE_BEHIND_CLAW
	_box(robot, Vector3(0.05, STAGE_LENGTH, 0.03), Vector3(0, SLIDE_BOTTOM + STAGE_LENGTH * 0.5, slide_z), _aluminum)
	_box(robot, Vector3(0.03, 0.03, 0.12), Vector3(0, y0 + 0.08, slide_z + 0.06), _dark)
	stage_2 = Node3D.new()
	robot.add_child(stage_2)
	_box(stage_2, Vector3(0.04, STAGE_LENGTH, 0.02), Vector3(0, 0, 0), _aluminum)
	stage_3 = Node3D.new()
	robot.add_child(stage_3)
	_box(stage_3, Vector3(0.03, STAGE_LENGTH, 0.02), Vector3(0, 0, 0), _mat(Color(0.65, 0.68, 0.72), 0.3, 0.9))

	# Garra en la punta: servo y dos dedos.
	claw = Node3D.new()
	robot.add_child(claw)
	_box(claw, Vector3(0.06, 0.04, 0.05), Vector3(0, 0.03, 0.05), _dark)
	# Corredera horizontal que une la garra con la última etapa del elevador: se alarga cuando
	# el brazo se estira. Dos piezas: la exterior (gris) y la interior (aluminio) que sale.
	_carriage = _box(claw, Vector3(0.04, 0.035, 1.0), Vector3.ZERO, _aluminum)
	_carriage_outer = _box(claw, Vector3(0.05, 0.045, 1.0), Vector3.ZERO, _mat(Color(0.3, 0.31, 0.33), 0.5, 0.6))
	for sx: float in [-1.0, 1.0]:
		_box(claw, Vector3(0.012, 0.05, 0.06), Vector3(sx * 0.055, 0.0, 0.0), _mat(Color(0.12, 0.12, 0.13), 0.65, 0.0))


## Materiales del kit (aluminio y plástico negro) para piezas que arman otros componentes.
func materials() -> Array[Material]:
	return [_aluminum, _dark]


## Coloca las etapas del elevador según la altura de la garra. La garra sube primero por la
## última etapa; cuando llega arriba, las dos etapas salen en cascada (la 2 recorre la mitad).
## Con las tres piezas del mismo largo, siempre quedan encimadas al menos 8 cm.
func update_lift(claw_local: Vector3, reach: float) -> void:
	var slide_z := -reach + SLIDE_BEHIND_CLAW
	var base_top := SLIDE_BOTTOM + STAGE_LENGTH
	var extension := maxf(0.0, claw_local.y + CLAW_TOP - base_top)
	var mid := SLIDE_BOTTOM + STAGE_LENGTH * 0.5
	stage_2.position = Vector3(0, mid + extension * 0.5, slide_z - 0.02)
	stage_3.position = Vector3(0, mid + extension, slide_z - 0.04)
	claw.position = claw_local
	# La corredera va de la garra (atrás de su servo) hasta la última etapa.
	var length := (slide_z - 0.04) - claw_local.z - 0.04
	_carriage.scale.z = length
	_carriage.position = Vector3(0, 0.03, 0.04 + length * 0.5)
	var outer := minf(length, SLIDE_BEHIND_CLAW + 0.04)
	_carriage_outer.scale.z = outer
	_carriage_outer.position = Vector3(0, 0.03, 0.04 + length - outer * 0.5)


## Cuánto se enciman dos piezas del elevador con la garra a `claw_y` (para las pruebas).
static func stage_overlap(claw_y: float) -> float:
	var extension := maxf(0.0, claw_y + CLAW_TOP - SLIDE_BOTTOM - STAGE_LENGTH)
	return STAGE_LENGTH - extension * 0.5


func _mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, material)


func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	return _add(parent, mesh, pos, material)


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = pos
	parent.add_child(instance)
	return instance
