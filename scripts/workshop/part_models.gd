class_name PartModels
extends RefCounted
## Modelos 3D sencillos de cada pieza del catálogo, hechos con primitivas (mismo estilo de kit que
## RobotVisual: aluminio satinado, plástico negro, acentos de color). Se usan para las miniaturas
## del taller de ingeniería y para la vista grande de la pieza elegida. Medidas en metros, APROX.

static var _materials := {}


static func mat(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	match key:
		"alu":
			m.albedo_color = Color(0.74, 0.75, 0.78)
			m.metallic = 0.85
			m.roughness = 0.4
		"dark":
			m.albedo_color = Color(0.07, 0.07, 0.08)
			m.roughness = 0.75
		"rubber":
			m.albedo_color = Color(0.12, 0.12, 0.13)
			m.roughness = 0.95
		"orange":
			m.albedo_color = Color(0.9, 0.45, 0.1)
			m.roughness = 0.55
		"gold":
			m.albedo_color = Color(1.0, 0.76, 0.24)
			m.roughness = 0.45
			m.metallic = 0.3
		"cyan":
			m.albedo_color = Color(0.2, 0.75, 0.95)
			m.roughness = 0.4
		"green":
			m.albedo_color = Color(0.25, 0.65, 0.35)
			m.roughness = 0.8
		"carbon":
			m.albedo_color = Color(0.13, 0.13, 0.15)
			m.roughness = 0.3
			m.metallic = 0.4
		"steel":
			m.albedo_color = Color(0.38, 0.38, 0.4)
			m.metallic = 0.9
			m.roughness = 0.35
		"poly":
			m.albedo_color = Color(0.8, 0.9, 1.0, 0.45)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.1
		"lens":
			m.albedo_color = Color(0.15, 0.35, 0.8)
			m.metallic = 0.6
			m.roughness = 0.1
		"red":
			m.albedo_color = Color(0.75, 0.12, 0.1)
			m.roughness = 0.6
		_:
			m.albedo_color = Color.MAGENTA
	_materials[key] = m
	return m


static func box(parent: Node3D, size: Vector3, pos: Vector3, key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, key, rot)


static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, key: String,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	return _add(parent, mesh, pos, key, rot)


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, key: String, rot: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat(key)
	node.position = pos
	node.rotation = rot
	parent.add_child(node)
	return node


## Modelo de la pieza `id`, con su base cerca del origen.
static func build(id: String) -> Node3D:
	var root := Node3D.new()
	var cat := PartsCatalog.category_of(id)
	match cat:
		"drive":
			_drive(root, id)
		"gearbox":
			_gearbox(root, id)
		"lift":
			_lift(root, int(PartsCatalog.part(id)["fx"]["stages"]), id == "lift_4_fast" or id == "lift_3_dual")
		"slide":
			_slide(root, float(PartsCatalog.part(id)["fx"]["ext"]), id == "slide_carbon", id == "slide_15")
		"claw":
			_claw(root, id)
		"hook":
			_hook(root, id)
		"odometry":
			_odometry(root, id == "odometry_pods")
		"camera":
			_camera(root, id == "camera_apriltag")
		"sensor":
			box(root, Vector3(0.04, 0.008, 0.03), Vector3(0, 0.02, 0), "green")
			cyl(root, 0.006, 0.006, Vector3(-0.01, 0.026, 0), "lens")
			cyl(root, 0.006, 0.006, Vector3(0.01, 0.026, 0), "lens")
		"electronics":
			box(root, Vector3(0.1, 0.03, 0.14), Vector3(0, 0.015, 0), "dark")
			box(root, Vector3(0.1, 0.004, 0.02), Vector3(0, 0.032, 0.06), "orange")
			for i in 4:
				box(root, Vector3(0.012, 0.01, 0.01), Vector3(-0.036 + i * 0.024, 0.033, -0.06), "gold")
		"battery":
			box(root, Vector3(0.14, 0.05, 0.05), Vector3(0, 0.025, 0), "dark")
			box(root, Vector3(0.06, 0.051, 0.051), Vector3(0, 0.025, 0), "cyan")
		"bumper":
			var key := "steel" if id == "bumper_alu" else "poly"
			box(root, Vector3(0.012, 0.06, 0.4), Vector3(0, 0.03, 0), key)
		"ballast":
			box(root, Vector3(0.18, 0.025, 0.12), Vector3(0, 0.0125, 0), "steel")
		"frame":
			box(root, Vector3(0.3, 0.006, 0.36), Vector3(0, 0.003, 0), "alu")
			for x in 3:
				for z in 4:
					cyl(root, 0.022, 0.008, Vector3(-0.09 + x * 0.09, 0.003, -0.12 + z * 0.08), "dark")
	return root


static func _wheel(root: Node3D, pos: Vector3, radius: float, width: float, kind: String) -> void:
	var tire := "rubber" if kind == "traction" else "dark"
	cyl(root, radius, width, pos, tire, Vector3(0, 0, PI * 0.5))
	cyl(root, radius * 0.42, width + 0.004, pos, "alu", Vector3(0, 0, PI * 0.5))
	if kind == "mecanum" or kind == "omni":
		for k in 8:
			var angle := TAU * k / 8.0
			var tilt := 0.78 if kind == "mecanum" else 0.0
			var roller_pos := pos + Vector3(0, sin(angle), cos(angle)) * radius
			var roller := cyl(root, 0.007, 0.03, roller_pos, "alu" if kind == "mecanum" else "cyan")
			roller.rotation = Vector3(angle + PI * 0.5, tilt, 0)


static func _drive(root: Node3D, id: String) -> void:
	var kind := "traction"
	if id.begins_with("drive_mecanum"):
		kind = "mecanum"
	elif id == "drive_omni_x":
		kind = "omni"
	if id == "drive_swerve":
		# Módulo swerve: rueda dentro de una carcasa que gira, con engrane arriba.
		box(root, Vector3(0.09, 0.012, 0.09), Vector3(0, 0.11, 0), "alu")
		cyl(root, 0.045, 0.01, Vector3(0, 0.122, 0), "gold")
		for sx: float in [-1.0, 1.0]:
			box(root, Vector3(0.006, 0.09, 0.07), Vector3(sx * 0.03, 0.06, 0), "alu")
		_wheel(root, Vector3(0, 0.04, 0), 0.038, 0.025, "traction")
		cyl(root, 0.018, 0.06, Vector3(0, 0.16, 0), "dark")
		return
	var radius := 0.052 if kind != "traction" else 0.045
	for sx: float in [-1.0, 1.0]:
		_wheel(root, Vector3(sx * 0.06, radius, 0), radius, 0.035, kind)
	cyl(root, 0.018, 0.09, Vector3(0, radius, 0.0), "dark", Vector3(0, 0, PI * 0.5))
	if id == "drive_mecanum_pro":
		cyl(root, 0.02, 0.092, Vector3(0, radius, 0), "gold", Vector3(0, 0, PI * 0.5))


static func _gearbox(root: Node3D, id: String) -> void:
	cyl(root, 0.018, 0.09, Vector3(0, 0.03, 0), "dark", Vector3(0, 0, PI * 0.5))
	var ring := "cyan" if id == "gear_speed" else ("orange" if id == "gear_torque" else "gold")
	cyl(root, 0.022, 0.03, Vector3(0.05, 0.03, 0), ring, Vector3(0, 0, PI * 0.5))
	cyl(root, 0.006, 0.03, Vector3(0.075, 0.03, 0), "alu", Vector3(0, 0, PI * 0.5))
	if id == "gear_brushless":
		for k in 6:
			box(root, Vector3(0.09, 0.004, 0.006), Vector3(0, 0.03 + sin(TAU * k / 6) * 0.019,
				cos(TAU * k / 6) * 0.019), "steel")


static func _lift(root: Node3D, stages: int, fast: bool) -> void:
	var length := 0.3
	for i in stages:
		var tone := "alu" if i % 2 == 0 else "steel"
		box(root, Vector3(0.03 - 0.004 * i, length, 0.012), Vector3(i * 0.022, length * 0.5 + i * 0.05, -i * 0.006), tone)
	cyl(root, 0.018, 0.07, Vector3(0, 0.02, 0.03), "dark", Vector3(0, 0, PI * 0.5))
	cyl(root, 0.014, 0.012, Vector3(0, length, 0.01), "gold" if fast else "dark", Vector3(0, 0, PI * 0.5))
	if fast:
		cyl(root, 0.018, 0.07, Vector3(0.05, 0.02, 0.03), "dark", Vector3(0, 0, PI * 0.5))


static func _slide(root: Node3D, ext: float, carbon: bool, servo: bool) -> void:
	var length := 0.12 + ext * 0.4
	var outer := "carbon" if carbon else "steel"
	box(root, Vector3(0.05, 0.02, length), Vector3(0, 0.02, 0), outer)
	box(root, Vector3(0.04, 0.016, length), Vector3(0, 0.024, -length * 0.45), "alu")
	if servo:
		box(root, Vector3(0.03, 0.03, 0.02), Vector3(0, 0.04, length * 0.45), "dark")
	else:
		cyl(root, 0.016, 0.06, Vector3(0, 0.04, length * 0.45), "dark", Vector3(0, 0, PI * 0.5))


static func _claw(root: Node3D, id: String) -> void:
	box(root, Vector3(0.06, 0.04, 0.05), Vector3(0, 0.03, 0.05), "dark")
	match id:
		"claw_basic":
			for sx: float in [-1.0, 1.0]:
				box(root, Vector3(0.01, 0.04, 0.05), Vector3(sx * 0.045, 0.02, 0), "dark")
		"claw_roller", "claw_diff":
			var width := 0.3 if id == "claw_roller" else 0.34
			for y: float in [0.0, 0.05]:
				cyl(root, 0.018, width, Vector3(0, y + 0.02, -0.02), "green" if id == "claw_roller" else "orange",
					Vector3(0, 0, PI * 0.5))
			for sx: float in [-1.0, 1.0]:
				box(root, Vector3(0.008, 0.09, 0.08), Vector3(sx * width * 0.52, 0.035, -0.01), "alu")
			if id == "claw_diff":
				for sx: float in [-1.0, 1.0]:
					cyl(root, 0.022, 0.012, Vector3(sx * 0.04, 0.07, 0.05), "gold", Vector3(0, 0, PI * 0.5))
		_:
			for sx: float in [-1.0, 1.0]:
				box(root, Vector3(0.012, 0.05, 0.06), Vector3(sx * 0.055, 0.025, 0), "dark")
			box(root, Vector3(0.03, 0.03, 0.03), Vector3(0, 0.065, 0.03), "dark")
			if id == "claw_sensor":
				box(root, Vector3(0.02, 0.006, 0.02), Vector3(0, 0.005, -0.01), "green")
				cyl(root, 0.004, 0.004, Vector3(0, 0.009, -0.01), "lens")


static func _hook(root: Node3D, id: String) -> void:
	var height := 0.18 if id == "hook_l1" else (0.26 if id == "hook_l2" else 0.34)
	box(root, Vector3(0.06, 0.08, 0.05), Vector3(0, 0.04, 0), "dark")
	box(root, Vector3(0.025, height, 0.025), Vector3(0, height * 0.5, 0), "alu")
	box(root, Vector3(0.035, 0.022, 0.07), Vector3(0, height, 0.035), "steel")
	box(root, Vector3(0.035, 0.05, 0.018), Vector3(0, height - 0.025, 0.07), "steel")
	if id == "hook_l3_fast":
		cyl(root, 0.018, 0.07, Vector3(0.05, 0.03, 0), "dark", Vector3(0, 0, PI * 0.5))
		cyl(root, 0.018, 0.07, Vector3(-0.05, 0.03, 0), "dark", Vector3(0, 0, PI * 0.5))
	elif id == "hook_l3":
		cyl(root, 0.018, 0.07, Vector3(0.05, 0.03, 0), "dark", Vector3(0, 0, PI * 0.5))


static func _odometry(root: Node3D, three: bool) -> void:
	var spots := [Vector3(-0.06, 0, 0), Vector3(0.06, 0, 0), Vector3(0, 0, 0.07)] if three else [
		Vector3(-0.04, 0, 0), Vector3(0.04, 0, 0.05)]
	for pos: Vector3 in spots:
		box(root, Vector3(0.03, 0.05, 0.05), pos + Vector3(0, 0.035, 0), "orange")
		cyl(root, 0.018, 0.012, pos + Vector3(0, 0.02, 0), "rubber", Vector3(0, 0, PI * 0.5))
	if not three:
		box(root, Vector3(0.03, 0.01, 0.03), Vector3(0, 0.01, -0.04), "green")


static func _camera(root: Node3D, coprocessor: bool) -> void:
	box(root, Vector3(0.015, 0.2, 0.015), Vector3(0, 0.1, 0), "alu")
	box(root, Vector3(0.07, 0.03, 0.03), Vector3(0, 0.21, 0), "dark")
	cyl(root, 0.01, 0.01, Vector3(0, 0.21, -0.018), "lens", Vector3(PI * 0.5, 0, 0))
	if coprocessor:
		box(root, Vector3(0.06, 0.02, 0.05), Vector3(0, 0.01, 0.04), "cyan")
		box(root, Vector3(0.05, 0.004, 0.04), Vector3(0, 0.022, 0.04), "steel")
