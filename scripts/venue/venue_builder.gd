class_name VenueBuilder
extends RefCounted
## Pabellón del torneo alrededor del campo: gimnasio con luz pareja de techo en todo el lugar
## (sin manchas de sol ni un lado más iluminado que otro), lona del evento, banderas y atril.
## Solo están las personas del match: drive teams, human players y árbitros (sin público).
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
const CLOTHES_RED_FROM_YELLOW := {
	"hue_min": 0.1, "hue_max": 0.17, "sat_min": 0.6, "target_hue": 0.0, "value_scale": 0.85,
}
const CLOTHES_TEAL_FROM_YELLOW := {
	"hue_min": 0.1, "hue_max": 0.17, "sat_min": 0.6, "target_hue": 0.48, "value_scale": 0.8,
}
const CLOTHES_PURPLE_FROM_YELLOW := {
	"hue_min": 0.1, "hue_max": 0.17, "sat_min": 0.6, "target_hue": 0.78, "value_scale": 0.75,
}
## Dos tipos de uniforme en los modelos de TRELLIS: sudadera azul marino (0-5) y jersey amarillo
## (6-11). Un equipo usa un solo tipo y un solo color: así sus 3 integrantes se ven del mismo equipo.
const FAMILIES := {
	"hoodie": {"models": [2, 1, 5, 0, 3, 4], "palettes": [CLOTHES_ORIGINAL, CLOTHES_MAROON, CLOTHES_GREEN_FROM_NAVY]},
	"jersey": {"models": [6, 7, 8, 9, 10, 11],
		"palettes": [CLOTHES_ORIGINAL, CLOTHES_RED_FROM_YELLOW, CLOTHES_TEAL_FROM_YELLOW, CLOTHES_PURPLE_FROM_YELLOW]},
}

const HALL_HALF_X := 7.0
const HALL_BACK_Z := -5.0
const HALL_FRONT_Z := 5.0
const HALL_HEIGHT := 7.0

## Todas las personas creadas (para que el match las haga festejar).
var people: Array[Person] = []
## El driver que maneja nuestro robot: la cámara del driver va en sus ojos y él se oculta.
var player_driver: Person
## El human player de cada alianza (alianza -> Person), para que se le vea trabajar los clips.
var human_players := {}
## Equipos de cada alianza: {Alliance: [número, número]} y el número del jugador.
var teams := {
	FieldSpec.Alliance.RED: ["90417", "93105"], FieldSpec.Alliance.BLUE: ["95522", "97048"],
}
var player_number := "90417"
var _root: Node3D


func build(root: Node3D) -> void:
	_root = root
	_build_environment()
	_build_room()
	_build_event_dressing()
	_build_people()


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.2, 0.2, 0.22)
	# Luz ambiente pareja, casi blanca: el rebote de un gimnasio con techo claro.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.82, 0.82, 0.86)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.2
	# Oclusión ambiental: asienta robots, muestras y personas en el piso (solo Forward+).
	environment.ssao_enabled = true
	environment.ssao_radius = 0.6
	environment.ssao_intensity = 1.4
	environment.ssil_enabled = true
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	environment.glow_bloom = 0.02
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.02
	environment.adjustment_contrast = 1.04
	var world := WorldEnvironment.new()
	world.environment = environment
	_root.add_child(world)

	# Luz principal: casi vertical, como las lámparas del techo, con sombras suaves.
	# Al venir de arriba ilumina igual las dos alianzas y todo el campo.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-72, 15, 0)
	key.light_color = Color(1.0, 0.97, 0.92)
	key.light_energy = 1.5
	key.shadow_enabled = true
	key.light_angular_distance = 3.0
	key.directional_shadow_max_distance = 18.0
	_root.add_child(key)
	# Relleno cruzado y simétrico, sin sombras.
	for yaw: float in [-90.0, 90.0]:
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-35, yaw, 0)
		fill.light_color = Color(0.9, 0.92, 1.0)
		fill.light_energy = 0.22
		fill.shadow_enabled = false
		_root.add_child(fill)


func _build_room() -> void:
	var carpet := _mat(Color(0.2, 0.22, 0.27), 1.0)
	var wall := _mat(Color(0.78, 0.77, 0.75), 0.95)
	var ceiling := _mat(Color(0.55, 0.55, 0.57), 1.0)
	var width := HALL_HALF_X * 2.0
	var depth := HALL_FRONT_Z - HALL_BACK_Z
	var center_z := (HALL_FRONT_Z + HALL_BACK_Z) * 0.5
	_box(Vector3(width, 0.02, depth), Vector3(0, -0.031, center_z), carpet)
	_box(Vector3(width, 0.1, depth), Vector3(0, HALL_HEIGHT, center_z), ceiling)
	_box(Vector3(width, HALL_HEIGHT, 0.2), Vector3(0, HALL_HEIGHT * 0.5, HALL_BACK_Z), wall)
	_box(Vector3(width, HALL_HEIGHT, 0.2), Vector3(0, HALL_HEIGHT * 0.5, HALL_FRONT_Z), wall)
	for x: float in [-HALL_HALF_X, HALL_HALF_X]:
		_box(Vector3(0.2, HALL_HEIGHT, depth), Vector3(x, HALL_HEIGHT * 0.5, center_z), wall)
	# Lámparas del techo (solo se ven: la luz real es la direccional de arriba).
	var lamp := _mat(Color(1.0, 0.98, 0.94), 0.5)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.97, 0.9)
	lamp.emission_energy_multiplier = 2.0
	for lx: float in [-4.5, -1.5, 1.5, 4.5]:
		for lz: float in [-3.0, 0.0, 3.0]:
			_box(Vector3(1.2, 0.04, 0.3), Vector3(lx, HALL_HEIGHT - 0.08, lz), lamp)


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


## Personas del pabellón: modelos de TRELLIS con huesos y clips (tools/rig_people.py).
## Cada alianza tiene 2 equipos (2 drivers + coach) y un human player; 4 árbitros (modelos 12-15
## del usuario) alrededor del campo. Equipos ficticios: `teams` = {RED: [número, número], BLUE: [...]}.
## Nuestro equipo usa siempre los mismos modelos (2, 1 y el coach 5) con la sudadera azul marino.
## Los drivers empiezan con el control en el piso (autónomo) y lo recogen con pick_up_controllers().
## Drive teams (pedido del usuario, 2026-12-13): cada alianza son 2 equipos; cada equipo (2 drivers
## y su coach) va junto, detrás de su robot, con el mismo uniforme y color. Los 4 equipos del partido
## tienen colores distintos. Cada alianza tiene un solo human player (lo pone uno de sus equipos y
## lleva su uniforme), junto a su zona de observación y a ese equipo.
func _build_people() -> void:
	var near := FieldSpec.HALF + 0.55
	var seed_value := 0
	var looks := _match_looks()
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var side := 1.0 if alliance == FieldSpec.Alliance.RED else -1.0
		var yaw := PI if side > 0.0 else 0.0
		var numbers: Array = teams.get(alliance, [])
		for slot in numbers.size():
			var number := String(numbers[slot])
			var look: Dictionary = looks[number]
			# Cada equipo detrás de su robot: el lugar 0 sale del lado de la zona de observación.
			var x := 0.75 * side if slot == 0 else -0.75 * side
			for i in 2:
				var pos := Vector3(x + (i - 0.5) * 0.45 * side, 0, near * side)
				_add(look["models"][i], Person.Role.DRIVER_WAITING, look["clothes"], pos, yaw, seed_value)
				if number == player_number and i == 1:
					player_driver = people[-1]
				seed_value += 1
			_add(look["models"][2], Person.Role.COACH, look["clothes"], Vector3(x, 0, (near + 0.55) * side), yaw, seed_value)
			seed_value += 1
			# El human player de la alianza lo pone el equipo del lugar 0 (junto a su zona de observación).
			if slot == 0:
				var hp_pos := Vector3(1.75 * side, 0, (near + 0.1) * side)
				_add(look["models"][3], Person.Role.HUMAN_PLAYER, look["clothes"], hp_pos, yaw + 0.4 * side, 40 + slot)
				human_players[alliance] = people[-1]
	# Árbitros: dos en el lado del fondo, uno en el lado del público y el árbitro principal
	# en la esquina de la mesa de puntuación.
	var ref_x := FieldSpec.HALF + 0.45
	_add(12, Person.Role.REFEREE, CLOTHES_ORIGINAL, Vector3(-ref_x, 0, 1.1), PI * 0.5, 50)
	_add(13, Person.Role.REFEREE, CLOTHES_ORIGINAL, Vector3(-ref_x, 0, -1.1), PI * 0.5, 51)
	_add(14, Person.Role.REFEREE, CLOTHES_ORIGINAL, Vector3(ref_x, 0, -0.6), -PI * 0.5, 52)
	_add(15, Person.Role.REFEREE, CLOTHES_ORIGINAL, Vector3(-ref_x - 0.5, 0, 0.0), PI * 0.5, 53)


## Uniforme de cada equipo del partido: {número: {"models": [driver, driver, coach, human player],
## "clothes": paleta}}. Nuestro equipo: sudadera azul marino de siempre. En cada alianza un equipo
## de sudadera y otro de jersey; ningún color se repite en el partido; el resto sale del número del
## equipo (siempre se ve igual).
func _match_looks() -> Dictionary:
	var looks := {}
	var used_palettes := {"hoodie": [], "jersey": []}
	var used_models := {"hoodie": [], "jersey": []}
	var ordered: Array = []
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var numbers: Array = teams.get(alliance, [])
		for slot in numbers.size():
			ordered.append([String(numbers[slot]), alliance, slot])
	# Nuestro equipo primero, para que se quede con la sudadera azul y sus modelos.
	ordered.sort_custom(func(a: Array, b: Array) -> bool: return a[0] == player_number and b[0] != player_number)
	var player_alliance := -1
	var player_slot := 0
	for entry: Array in ordered:
		if entry[0] == player_number:
			player_alliance = entry[1]
			player_slot = entry[2]
	for entry: Array in ordered:
		var number: String = entry[0]
		# Sudadera para el lugar del jugador (o el 0 si no juega) y jersey para su compañero.
		var hoodie_slot := player_slot if player_alliance == entry[1] or player_alliance < 0 else 1 - player_slot
		var family := "hoodie" if entry[2] == hoodie_slot else "jersey"
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(number)
		var palettes: Array = FAMILIES[family]["palettes"]
		var palette_index := 0 if number == player_number else rng.randi_range(0, palettes.size() - 1)
		while used_palettes[family].has(palette_index):
			palette_index = (palette_index + 1) % palettes.size()
		used_palettes[family].append(palette_index)
		var models: Array = FAMILIES[family]["models"].duplicate()
		var picks: Array = []
		for model: int in models:
			if picks.size() < 3 and not used_models[family].has(model):
				picks.append(model)
		used_models[family].append_array(picks)
		# El human player: otro modelo del mismo uniforme (puede repetirse del otro lado, con otro color).
		for model: int in models:
			if not picks.has(model):
				picks.append(model)
				break
		looks[number] = {"models": picks, "clothes": palettes[palette_index]}
	return looks


## "Drivers, pick up your controllers": cada driver se agacha por su control, no todos a la vez.
func pick_up_controllers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for person: Person in people:
		person.pick_up_controller(rng.randf_range(0.0, 0.7))


## Festejo cuando una alianza mete puntos: su drive team y su human player.
func celebrate(alliance: FieldSpec.Alliance) -> void:
	var side := 1.0 if alliance == FieldSpec.Alliance.RED else -1.0
	for person: Person in people:
		if signf(person.position.z) == side and absf(person.position.z) > FieldSpec.HALF:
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
