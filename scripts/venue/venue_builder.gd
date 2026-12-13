class_name VenueBuilder
extends RefCounted
## Pabellón del torneo alrededor del campo, inspirado en las referencias del usuario:
## atardecer que entra por ventanas altas, paredes claras, alfombra azul, lona del evento,
## banderas, atril y equipos de pie detrás del muro lejano.
## Todo lo que aparece es ficticio (evento, banderas, equipos).

const PEOPLE_DIR := "res://assets/characters/rigged/"
## Ropa por equipo (ver shaders/person_recolor.gdshader). Azul marino: tono 0.55-0.75; amarillo: 0.1-0.17.
const CLOTHES_ORIGINAL := {}
const CLOTHES_MAROON := {
	"hue_min": 0.55, "hue_max": 0.75, "sat_min": 0.3, "target_hue": 0.97, "value_scale": 1.3,
}
const CLOTHES_GREEN_FROM_NAVY := {
	"hue_min": 0.55, "hue_max": 0.75, "sat_min": 0.3, "target_hue": 0.38, "value_scale": 1.4,
}
const CLOTHES_ORANGE_FROM_NAVY := {
	"hue_min": 0.55, "hue_max": 0.75, "sat_min": 0.3, "target_hue": 0.07, "value_scale": 2.2,
}
const CLOTHES_PURPLE_FROM_YELLOW := {
	"hue_min": 0.1, "hue_max": 0.17, "sat_min": 0.6, "target_hue": 0.78, "value_scale": 0.7,
}
const CLOTHES_RED_FROM_YELLOW := {
	"hue_min": 0.1, "hue_max": 0.17, "sat_min": 0.6, "target_hue": 0.0, "value_scale": 0.85,
}
const CLOTHES_REFEREE := {
	"hue_min": 0.55, "hue_max": 0.75, "sat_min": 0.3, "target_hue": 0.0, "sat_scale": 0.0, "value_scale": 0.45,
}
const BLEACHER_ROWS := 3
const BLEACHER_RISE := 0.42
const BLEACHER_DEPTH := 0.75
const BLEACHER_LENGTH := 5.4
const SEAT_HEIGHT := 0.33
const PER_ROW := 6
const STANDING := 5

const HALL_HALF_X := 7.0
const HALL_BACK_Z := -5.0
const HALL_FRONT_Z := 5.0
const HALL_HEIGHT := 7.0
const WINDOW_BOTTOM := 2.8
const WINDOW_TOP := 6.0

## Todas las personas creadas (para que el match las haga festejar).
var people: Array[Person] = []
var _root: Node3D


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


## Personas del pabellón: 12 modelos de TRELLIS con huesos y clips (tools/rig_people.py).
## Reparto (2026-12-12): cada alianza tiene 2 equipos (2 drivers + coach) y un human player;
## 2 árbitros; público de pie y sentado en gradas al fondo (-X). Equipos y nombres ficticios.
func _build_people() -> void:
	var near := FieldSpec.HALF + 0.55
	var seed_value := 0
	# Alianza roja (+Z), mirando al campo (-Z). 90417 = nuestro equipo (sudadera azul marino original).
	# [ropa de drivers, modelos de drivers, ropa del coach, modelo del coach, x del equipo]
	var red_teams := [
		[CLOTHES_ORIGINAL, [2, 1], CLOTHES_ORIGINAL, 5, -0.9],  # 90417: coach adulto
		[CLOTHES_RED_FROM_YELLOW, [10, 9], CLOTHES_MAROON, 4, 0.45],  # 93105: rojo
	]
	var blue_teams := [
		[CLOTHES_ORIGINAL, [6, 8], CLOTHES_ORIGINAL, 11, 0.9],  # 95522: playera amarilla
		[CLOTHES_GREEN_FROM_NAVY, [0, 3], CLOTHES_GREEN_FROM_NAVY, 1, -0.45],  # 97048: verde
	]
	for alliance_teams: Array in [[red_teams, 1.0], [blue_teams, -1.0]]:
		var side: float = alliance_teams[1]
		var yaw := PI if side > 0.0 else 0.0
		for team: Array in alliance_teams[0]:
			var x: float = team[4] * side
			for i in 2:
				var pos := Vector3(x + (i - 0.5) * 0.45 * side, 0, near * side)
				_add(team[1][i], Person.Role.DRIVER, team[0], pos, yaw, seed_value)
				seed_value += 1
			_add(team[3], Person.Role.COACH, team[2], Vector3(x, 0, (near + 0.55) * side), yaw, seed_value)
			seed_value += 1
	# Human players junto a su zona de observación (roja en +X,+Z; azul en -X,-Z).
	_add(3, Person.Role.HUMAN_PLAYER, CLOTHES_ORIGINAL, Vector3(1.75, 0, near + 0.1), PI - 0.4, 40)
	_add(7, Person.Role.HUMAN_PLAYER, CLOTHES_ORIGINAL, Vector3(-1.75, 0, -near - 0.1), -0.4, 41)
	# Árbitros con camisa oscura, en el lado del fondo mirando al campo.
	var ref_x := -(FieldSpec.HALF + 0.45)
	_add(5, Person.Role.REFEREE, CLOTHES_REFEREE, Vector3(ref_x, 0, 1.3), PI * 0.5, 50)
	_add(4, Person.Role.REFEREE, CLOTHES_REFEREE, Vector3(ref_x, 0, -1.3), PI * 0.5, 51)
	_build_bleachers()


## Gradas al fondo con 3 filas de gente sentada y una fila de pie delante.
func _build_bleachers() -> void:
	var front_x := -(FieldSpec.HALF + 1.1)
	var wood := _mat(Color(0.55, 0.42, 0.3), 0.7)
	var riser := _mat(Color(0.25, 0.22, 0.32), 0.8)
	var palettes := [CLOTHES_ORIGINAL, CLOTHES_MAROON, CLOTHES_GREEN_FROM_NAVY, CLOTHES_ORANGE_FROM_NAVY,
		CLOTHES_PURPLE_FROM_YELLOW, CLOTHES_RED_FROM_YELLOW]
	var seed_value := 100
	for row in BLEACHER_ROWS:
		var floor_y := row * BLEACHER_RISE
		var x := front_x - 0.6 - row * BLEACHER_DEPTH
		_box(Vector3(BLEACHER_DEPTH, floor_y + 0.02, BLEACHER_LENGTH), Vector3(x, (floor_y + 0.02) * 0.5, 0), riser)
		var bench_x := x - BLEACHER_DEPTH * 0.5 + 0.18
		_box(Vector3(0.3, 0.05, BLEACHER_LENGTH), Vector3(bench_x, floor_y + SEAT_HEIGHT, 0), wood)
		for i in PER_ROW:
			var z := -BLEACHER_LENGTH * 0.5 + (i + 0.5) * BLEACHER_LENGTH / PER_ROW + (row % 2) * 0.2
			var model := (row * 5 + i * 7) % 12
			var clothes: Dictionary = palettes[(row + i * 3) % palettes.size()]
			var yaw := PI * 0.5 + 0.15 * sin(seed_value * 1.7)
			_add(model, Person.Role.AUDIENCE_SEATED, clothes, Vector3(bench_x, floor_y, z), yaw, seed_value)
			seed_value += 1
	for i in STANDING:
		var z := -2.2 + i * 4.4 / (STANDING - 1)
		var clothes: Dictionary = palettes[(i * 2 + 1) % palettes.size()]
		_add((i * 5 + 3) % 12, Person.Role.AUDIENCE_STANDING, clothes, Vector3(front_x, 0, z), PI * 0.5, 200 + i)


## Festejo cuando una alianza mete puntos: su lado del pabellón y parte del público.
func celebrate(alliance: FieldSpec.Alliance) -> void:
	var side := 1.0 if alliance == FieldSpec.Alliance.RED else -1.0
	for person: Person in people:
		var own_side := signf(person.position.z) == side and absf(person.position.z) > FieldSpec.HALF
		var crowd := person.role in [Person.Role.AUDIENCE_SEATED, Person.Role.AUDIENCE_STANDING]
		if own_side or (crowd and absf(sin(person.position.z * 7.0 + person.position.x)) < 0.5):
			person.celebrate()


func _add(model: int, role: Person.Role, clothes: Dictionary, pos: Vector3, yaw: float, seed_value: int) -> void:
	var scene := load(PEOPLE_DIR + "person_%d.glb" % model) as PackedScene
	var person := Person.create(scene, role, clothes, seed_value)
	person.position = pos
	person.rotation.y = yaw
	_root.add_child(person)
	people.append(person)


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
