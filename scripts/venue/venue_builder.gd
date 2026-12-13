class_name VenueBuilder
extends RefCounted
## Pabellón del torneo alrededor del campo, inspirado en las referencias del usuario:
## atardecer que entra por ventanas altas, paredes claras, alfombra azul, lona del evento,
## banderas, atril y equipos de pie detrás del muro lejano.
## Todo lo que aparece es ficticio (evento, banderas, equipos).

enum Pose { IDLE, DRIVE, CLAP, CHEER, POINT }

const PUPPET_SHADER := preload("res://shaders/puppet.gdshader")
const STUDENT_SCENE := preload("res://assets/characters/student_blue_hoodie.glb")
const CHARACTER_HEIGHT := 1.7  ## El GLB de TRELLIS viene normalizado a 1.0 de alto.

const HALL_HALF_X := 7.0
const HALL_BACK_Z := -5.0
const HALL_FRONT_Z := 5.0
const HALL_HEIGHT := 7.0
const WINDOW_BOTTOM := 2.8
const WINDOW_TOP := 6.0

var _root: Node3D
var _person_texture: Texture2D


func build(root: Node3D) -> void:
	_root = root
	_build_environment()
	_build_room()
	_build_sun()
	_build_event_dressing()
	_build_people()


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.16, 0.13, 0.22)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.48, 0.78)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.glow_enabled = true
	environment.glow_intensity = 0.6
	environment.glow_bloom = 0.08
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.12
	environment.adjustment_contrast = 1.05
	var world := WorldEnvironment.new()
	world.environment = environment
	_root.add_child(world)

	# Relleno suave sin sombras, para que lo que no toca el sol no quede negro.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-60, -140, 0)
	fill.light_color = Color(0.78, 0.7, 1.0)
	fill.light_energy = 0.35
	fill.shadow_enabled = false
	_root.add_child(fill)

	# Luces del pabellón sobre el campo.
	for x: float in [-1.2, 1.2]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(x, 6.2, 0)
		lamp.rotation_degrees = Vector3(-90, 0, 0)
		lamp.spot_range = 9.0
		lamp.spot_angle = 40.0
		lamp.light_color = Color(1.0, 0.9, 0.8)
		lamp.light_energy = 2.2
		_root.add_child(lamp)


func _build_room() -> void:
	var carpet := _mat(Color(0.12, 0.15, 0.32), 1.0)
	var plaster := _mat(Color(0.86, 0.76, 0.76), 0.95)
	var ceiling := _mat(Color(0.35, 0.3, 0.38), 1.0)
	var width := HALL_HALF_X * 2.0
	var depth := HALL_FRONT_Z - HALL_BACK_Z
	var center_z := (HALL_FRONT_Z + HALL_BACK_Z) * 0.5
	_box(Vector3(width, 0.02, depth), Vector3(0, -0.031, center_z), carpet)
	_box(Vector3(width, 0.1, depth), Vector3(0, HALL_HEIGHT, center_z), ceiling)
	_box(Vector3(width, HALL_HEIGHT, 0.2), Vector3(0, HALL_HEIGHT * 0.5, HALL_BACK_Z), plaster)
	_box(Vector3(width, HALL_HEIGHT, 0.2), Vector3(0, HALL_HEIGHT * 0.5, HALL_FRONT_Z), plaster)
	_box(Vector3(0.2, HALL_HEIGHT, depth), Vector3(-HALL_HALF_X, HALL_HEIGHT * 0.5, center_z), plaster)

	# Pared derecha con ventanales: por los huecos entra el sol.
	var x := HALL_HALF_X
	_box(Vector3(0.2, WINDOW_BOTTOM, depth), Vector3(x, WINDOW_BOTTOM * 0.5, center_z), plaster)
	var top_h := HALL_HEIGHT - WINDOW_TOP
	_box(Vector3(0.2, top_h, depth), Vector3(x, WINDOW_TOP + top_h * 0.5, center_z), plaster)
	var band_h := WINDOW_TOP - WINDOW_BOTTOM
	var band_y := WINDOW_BOTTOM + band_h * 0.5
	for z: float in [-4.5, -1.6, 1.3, 4.2]:
		_box(Vector3(0.2, band_h, 0.8), Vector3(x, band_y, z), plaster)

	# Ventanas altas de la pared del fondo (solo vista, cielo cálido).
	var sky := _mat(Color(1.0, 0.72, 0.42), 0.8)
	sky.emission_enabled = true
	sky.emission = Color(1.0, 0.68, 0.38)
	sky.emission_energy_multiplier = 1.4
	for wx: float in [-4.0, 4.0]:
		_box(Vector3(2.6, 1.2, 0.05), Vector3(wx, 5.6, HALL_BACK_Z + 0.11), sky)


## Sol de atardecer: un foco fuera de los ventanales con una textura de marco de ventana,
## que proyecta manchas de luz con forma de ventana sobre piso y paredes.
func _build_sun() -> void:
	var sun := SpotLight3D.new()
	sun.position = Vector3(HALL_HALF_X + 6.0, 7.5, 1.0)
	_root.add_child(sun)
	sun.look_at(Vector3(-3.0, 0.5, -3.5))
	sun.spot_range = 28.0
	sun.spot_angle = 32.0
	sun.spot_attenuation = 0.0
	sun.light_color = Color(1.0, 0.62, 0.32)
	sun.light_energy = 9.0
	sun.shadow_enabled = true
	sun.light_projector = _window_gobo()


func _window_gobo() -> ImageTexture:
	var size := 256
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color.WHITE)
	var bar := 10
	for i in range(0, 4):
		var p := i * (size - bar) / 3
		image.fill_rect(Rect2i(p, 0, bar, size), Color(0.05, 0.05, 0.05))
		image.fill_rect(Rect2i(0, p, size, bar), Color(0.05, 0.05, 0.05))
	return ImageTexture.create_from_image(image)


func _build_event_dressing() -> void:
	# Lona del evento (nombre ficticio).
	var banner_mat := _mat(Color(0.93, 0.86, 0.84), 0.95)
	_box(Vector3(6.4, 2.2, 0.02), Vector3(-1.0, 3.4, HALL_BACK_Z + 0.12), banner_mat)
	_label("COPA ENGRANAJE", Vector3(-1.6, 3.6, HALL_BACK_Z + 0.14), Color(0.78, 0.6, 0.25), 150)
	_label("REGIONAL", Vector3(-1.6, 2.95, HALL_BACK_Z + 0.14), Color(0.13, 0.5, 0.45), 90)
	_label("2026", Vector3(1.4, 3.3, HALL_BACK_Z + 0.14), Color(0.13, 0.5, 0.45), 220)

	# Atril y dos banderas con colores de la liga (ficticias).
	var wood := _mat(Color(0.45, 0.24, 0.15), 0.7)
	_box(Vector3(0.7, 1.15, 0.45), Vector3(3.3, 0.575, HALL_BACK_Z + 0.9), wood)
	var pole := _mat(Color(0.75, 0.62, 0.3), 0.4)
	pole.metallic = 0.8
	var flags := [[2.3, Color(0.96, 0.96, 0.92)], [2.8, Color(0.1, 0.5, 0.36)]]
	for flag: Array in flags:
		var fx: float = flag[0]
		_box(Vector3(0.04, 2.4, 0.04), Vector3(fx, 1.2, HALL_BACK_Z + 0.6), pole)
		_box(Vector3(0.02, 1.1, 0.6), Vector3(fx, 1.75, HALL_BACK_Z + 0.92), _mat(flag[1], 0.9))

	# Cinta de las áreas de alianza.
	var red := _mat(Color(0.85, 0.12, 0.1), 0.8)
	var blue := _mat(Color(0.12, 0.28, 0.85), 0.8)
	var tape_z := FieldSpec.HALF + 1.0
	_box(Vector3(FieldSpec.FIELD_SIZE, 0.004, 0.05), Vector3(0, -0.018, tape_z), red)
	_box(Vector3(FieldSpec.FIELD_SIZE, 0.004, 0.05), Vector3(0, -0.018, -tape_z), blue)


## Personas del pabellón: drivers con control, coaches y público con poses distintas.
## Un solo modelo de TRELLIS animado por shader (ver shaders/puppet.gdshader) hasta tener huesos.
func _build_people() -> void:
	var near := FieldSpec.HALF + 0.55
	# Área roja (+Z), mirando al campo (-Z): 2 drivers, coach y human player.
	_add_person(Vector3(-0.2, 0, near), PI, Pose.DRIVE, true, 0.0)
	_add_person(Vector3(-0.8, 0, near), PI, Pose.DRIVE, true, 0.4)
	_add_person(Vector3(-1.5, 0, near + 0.3), PI - 0.3, Pose.POINT, true, 1.1)
	_add_person(Vector3(0.5, 0, near + 0.1), PI + 0.2, Pose.CLAP, true, 0.7)
	# Área azul (-Z), mirando a +Z.
	_add_person(Vector3(-0.2, 0, -near), 0.0, Pose.DRIVE, false, 0.2)
	_add_person(Vector3(-0.8, 0, -near), 0.0, Pose.DRIVE, false, 0.9)
	_add_person(Vector3(0.5, 0, -near - 0.1), -0.2, Pose.CLAP, false, 1.6)
	_add_person(Vector3(-1.5, 0, -near - 0.3), 0.3, Pose.POINT, false, 0.5)
	# Público y equipos en fila al fondo (-X), mirando a +X.
	var back_x := -(FieldSpec.HALF + 0.9)
	var crowd := [
		[-1.4, Pose.CHEER, true], [-0.8, Pose.CLAP, false], [-0.25, Pose.IDLE, true],
		[0.3, Pose.CHEER, false], [0.85, Pose.IDLE, false], [1.45, Pose.CLAP, true],
	]
	for i in crowd.size():
		var entry: Array = crowd[i]
		_add_person(Vector3(back_x - 0.15 * (i % 2), 0, entry[0]), PI * 0.5, entry[1], entry[2], i * 0.37)


func _add_person(pos: Vector3, yaw: float, pose: Pose, red: bool, phase: float) -> void:
	var person := STUDENT_SCENE.instantiate() as Node3D
	person.scale = Vector3.ONE * CHARACTER_HEIGHT
	person.position = pos + Vector3(0, CHARACTER_HEIGHT * 0.5, 0)
	person.rotation.y = yaw
	_root.add_child(person)
	var mesh := person.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	if _person_texture == null:
		var original := mesh.mesh.surface_get_material(0) as BaseMaterial3D
		_person_texture = original.albedo_texture
	var material := ShaderMaterial.new()
	material.shader = PUPPET_SHADER
	material.set_shader_parameter("albedo_texture", _person_texture)
	material.set_shader_parameter("pose", int(pose))
	material.set_shader_parameter("phase", phase)
	material.set_shader_parameter("red_team", red)
	mesh.material_override = material
	# El shader deforma la malla: se agranda la caja de recorte para que no desaparezca.
	mesh.extra_cull_margin = 0.6
	if pose == Pose.DRIVE:
		_add_controller(person)


## Control con cable en las manos del driver (coordenadas del modelo normalizado).
func _add_controller(person: Node3D) -> void:
	var pad := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.09, 0.022, 0.05)
	pad.mesh = mesh
	pad.material_override = _mat(Color(0.05, 0.05, 0.06), 0.4)
	pad.position = Vector3(0, 0.065, 0.245)
	pad.rotation.x = -0.5
	person.add_child(pad)


func _label(text: String, pos: Vector3, color: Color, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.004
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.position = pos
	_root.add_child(label)


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _box(size: Vector3, pos: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.position = pos
	_root.add_child(mesh_instance)
