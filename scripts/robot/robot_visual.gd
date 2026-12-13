class_name RobotVisual
extends RefCounted
## Aspecto del robot hecho con piezas de kit (perfiles de aluminio, placas, ruedas, hub de
## control, batería). Lo que lleva sale de las piezas montadas en el taller de ingeniería
## (`RobotStats.parts`): ruedas de tracción o mecanum, elevador de 2 a 4 etapas, corredera,
## garra (dos dedos, con muñeca o de rodillos), gancho, odometría, cámara, defensas, lastre y
## hub de expansión. Sin piezas (robots de la IA) se arma el robot completo de siempre.
## Solo visual: la colisión la define Robot.

## Elevador: altura de su base, distancia detrás de la garra y cuánto sobresale la garra sobre su centro.
const SLIDE_BOTTOM := 0.075
const SLIDE_BEHIND_CLAW := 0.12
const CLAW_TOP := 0.05

## Etapas del elevador que se mueven (la primera es fija).
var stages: Array[Node3D] = []
var claw: Node3D
var _carriage: MeshInstance3D
var _carriage_outer: MeshInstance3D
var _stats: RobotStats
var _side := -1.0
var _slide_z := 0.0

var _aluminum: StandardMaterial3D
var _dark: StandardMaterial3D


func build(robot: Node3D, alliance: FieldSpec.Alliance, number: String, stats: RobotStats) -> void:
	_stats = stats
	_side = float(stats.claw_side)
	_slide_z = _side * (stats.intake_reach - SLIDE_BEHIND_CLAW)
	_aluminum = _mat(Color(0.72, 0.73, 0.75), 0.45, 0.85)  # aluminio satinado
	_dark = _mat(Color(0.06, 0.06, 0.065), 0.75, 0.0)  # plástico y goma
	var plate_color := Color(0.62, 0.1, 0.1) if alliance == FieldSpec.Alliance.RED else Color(0.1, 0.22, 0.6)
	var parts := stats.parts
	var y0 := 0.015

	# Chasis: dos perfiles laterales, dos transversales y placa base.
	for sx: float in [-1.0, 1.0]:
		_box(robot, Vector3(0.048, 0.048, 0.42), Vector3(sx * 0.17, y0 + 0.07, 0), _aluminum)
	for sz: float in [-1.0, 1.0]:
		_box(robot, Vector3(0.39, 0.048, 0.048), Vector3(0, y0 + 0.07, sz * 0.186), _aluminum)
	_box(robot, Vector3(0.3, 0.006, 0.36), Vector3(0, y0 + 0.05, 0), _mat(Color(0.2, 0.2, 0.22), 0.6, 0.3))
	_build_wheels(robot, parts.is_empty() or parts.get("drive", "") == "drive_mecanum", y0)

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

	_build_extras(robot, parts, y0)
	_build_lift(robot, y0)
	if stats.has_claw:
		_build_claw(robot, String(parts.get("front_claw" if _side < 0 else "back_claw", "claw_wrist")))


func _build_wheels(robot: Node3D, mecanum: bool, y0: float) -> void:
	var rubber := _mat(Color(0.12, 0.12, 0.13), 0.9, 0.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var pos := Vector3(sx * 0.196, 0.048, sz * 0.15)
			var wheel := _cylinder(robot, 0.048, 0.038 if mecanum else 0.03, pos, _dark if mecanum else rubber)
			wheel.rotation.z = PI * 0.5
			var hub := _cylinder(robot, 0.02, 0.04, pos, _aluminum)
			hub.rotation.z = PI * 0.5
			if mecanum:
				# Rodillos en diagonal: así se reconoce una rueda mecanum.
				for k in 6:
					var angle := TAU * k / 6.0
					var roller := _box(robot, Vector3(0.012, 0.012, 0.03),
						pos + Vector3(0, sin(angle) * 0.047, cos(angle) * 0.047), _aluminum)
					roller.rotation = Vector3(angle, sx * sz * 0.78, 0)
			if mecanum or sx > 0:
				var motor := _cylinder(robot, 0.018, 0.09, Vector3(sx * 0.11, y0 + 0.07, sz * 0.15), _dark)
				motor.rotation.z = PI * 0.5


## Odometría, cámara, defensas, lastre, hub de expansión y caja de engranes.
func _build_extras(robot: Node3D, parts: Dictionary, y0: float) -> void:
	var orange := _mat(Color(0.85, 0.45, 0.12), 0.6, 0.0)
	if parts.has("bottom"):
		for pos: Vector3 in [Vector3(-0.09, 0.03, 0.0), Vector3(0.09, 0.03, 0.0), Vector3(0.0, 0.03, 0.1)]:
			var pod := _cylinder(robot, 0.018, 0.012, pos, orange)
			pod.rotation.z = PI * 0.5
	if parts.get("top", "") == "camera":
		_box(robot, Vector3(0.015, 0.25, 0.015), Vector3(-0.08, y0 + 0.24, 0.02), _aluminum)
		_box(robot, Vector3(0.07, 0.03, 0.03), Vector3(-0.08, y0 + 0.37, 0.0), _dark)
		_cylinder(robot, 0.009, 0.01, Vector3(-0.08, y0 + 0.37, -0.016), _mat(Color(0.2, 0.4, 0.8), 0.1, 0.6)) \
			.rotation.x = PI * 0.5
	elif parts.get("top", "") == "ballast":
		_box(robot, Vector3(0.18, 0.025, 0.12), Vector3(-0.05, y0 + 0.155, -0.02), _mat(Color(0.3, 0.3, 0.32), 0.4, 0.9))
	for side: String in ["left", "right"]:
		if parts.has(side):
			var sx := -1.0 if side == "left" else 1.0
			_box(robot, Vector3(0.012, 0.06, 0.4), Vector3(sx * 0.222, y0 + 0.06, 0),
				_mat(Color(0.85, 0.9, 0.95, 0.55), 0.15, 0.0))
	if parts.has("electronics"):
		_box(robot, Vector3(0.1, 0.03, 0.1), Vector3(0.07, y0 + 0.14, -0.06), _mat(Color(0.12, 0.12, 0.14), 0.5, 0.2))
	if parts.has("gearbox"):
		for sz: float in [-1.0, 1.0]:
			_cylinder(robot, 0.02, 0.03, Vector3(-0.16, y0 + 0.07, sz * 0.15), orange).rotation.z = PI * 0.5


## Elevador lineal telescópico: base fija y etapas del mismo largo que salen en cascada.
func _build_lift(robot: Node3D, y0: float) -> void:
	var length := _stats.stage_length
	if _stats.lift_stages <= 0:
		# Sin elevador: la garra va en un soporte fijo a la altura del chasis.
		if _stats.has_claw or _stats.extension_max > 0.0:
			_box(robot, Vector3(0.06, 0.05, 0.05), Vector3(0, y0 + 0.1, _slide_z), _dark)
		return
	_box(robot, Vector3(0.05, length, 0.03), Vector3(0, SLIDE_BOTTOM + length * 0.5, _slide_z), _aluminum)
	_box(robot, Vector3(0.03, 0.03, 0.12), Vector3(0, y0 + 0.08, _slide_z - _side * 0.06), _dark)
	for i in range(1, _stats.lift_stages):
		var stage := Node3D.new()
		robot.add_child(stage)
		var tone := 0.72 - 0.04 * i
		var steel := _mat(Color(tone, tone + 0.01, tone + 0.03), 0.4, 0.88)
		_box(stage, Vector3(0.05 - 0.01 * i, length, 0.02), Vector3.ZERO, steel)
		stages.append(stage)


func _build_claw(robot: Node3D, kind: String) -> void:
	claw = Node3D.new()
	claw.rotation.y = 0.0 if _side < 0 else PI  # la garra mira hacia afuera de su lado
	robot.add_child(claw)
	_box(claw, Vector3(0.06, 0.04, 0.05), Vector3(0, 0.03, 0.05), _dark)
	# Corredera horizontal que une la garra con la última etapa del elevador: se alarga cuando
	# el brazo se estira. Dos piezas: la exterior (gris) y la interior (aluminio) que sale.
	_carriage = _box(claw, Vector3(0.04, 0.035, 1.0), Vector3.ZERO, _aluminum)
	_carriage_outer = _box(claw, Vector3(0.05, 0.045, 1.0), Vector3.ZERO, _mat(Color(0.3, 0.31, 0.33), 0.5, 0.6))
	var finger := _mat(Color(0.12, 0.12, 0.13), 0.65, 0.0)
	match kind:
		"claw_basic":
			for sx: float in [-1.0, 1.0]:
				_box(claw, Vector3(0.01, 0.04, 0.05), Vector3(sx * 0.045, 0.0, 0.0), finger)
		"claw_roller":
			for y: float in [-0.02, 0.03]:
				var roller := _cylinder(claw, 0.018, 0.3, Vector3(0, y, -0.02), _mat(Color(0.2, 0.55, 0.3), 0.8, 0.0))
				roller.rotation.z = PI * 0.5
			for sx: float in [-1.0, 1.0]:
				_box(claw, Vector3(0.008, 0.08, 0.08), Vector3(sx * 0.155, 0.005, 0.0), _aluminum)
		_:
			for sx: float in [-1.0, 1.0]:
				_box(claw, Vector3(0.012, 0.05, 0.06), Vector3(sx * 0.055, 0.0, 0.0), finger)
			_box(claw, Vector3(0.03, 0.03, 0.03), Vector3(0, 0.06, 0.03), _dark)  # servo de la muñeca


## Materiales del kit (aluminio y plástico negro) para piezas que arman otros componentes.
func materials() -> Array[Material]:
	return [_aluminum, _dark]


## Coloca las etapas del elevador según la altura de la garra. La garra sube primero por la
## última etapa; cuando llega arriba, las etapas salen en cascada, cada una lo mismo.
func update_lift(claw_local: Vector3) -> void:
	var length := _stats.stage_length
	var base_top := SLIDE_BOTTOM + length
	var rise := maxf(0.0, claw_local.y + CLAW_TOP - base_top)
	var mid := SLIDE_BOTTOM + length * 0.5
	var count := stages.size()
	for i in count:
		stages[i].position = Vector3(0, mid + rise * (i + 1) / count, _slide_z + _side * 0.02 * (i + 1))
	if claw == null:
		return
	claw.position = claw_local
	# La corredera va de la garra (atrás de su servo) hasta la última etapa.
	var anchor := _slide_z + _side * 0.02 * count
	var length_c := maxf(0.02, absf(anchor - claw_local.z) - 0.04)
	_carriage.scale.z = length_c
	_carriage.position = Vector3(0, 0.03, 0.04 + length_c * 0.5)
	var outer := minf(length_c, SLIDE_BEHIND_CLAW + 0.04)
	_carriage_outer.scale.z = outer
	_carriage_outer.position = Vector3(0, 0.03, 0.04 + length_c - outer * 0.5)


## Cuánto se enciman dos piezas seguidas del elevador con la garra a `claw_y` (para las pruebas).
static func stage_overlap(stats: RobotStats, claw_y: float) -> float:
	var rise := maxf(0.0, claw_y + CLAW_TOP - SLIDE_BOTTOM - stats.stage_length)
	return stats.stage_length - rise / maxf(1.0, stats.lift_stages - 1)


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
