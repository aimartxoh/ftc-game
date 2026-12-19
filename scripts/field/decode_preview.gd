class_name DecodePreview
extends Node3D
## Fondo del menú cuando está elegida la temporada 2 (CIFRA): el pabellón con el campo de DECODE
## y sus 36 pelotas, y tiros que entran a las porterías y se forman en las rampas (física real).
## La cámara gira despacio alrededor del campo, como en el fondo de la temporada 1.
## Todavía no hay robots de CIFRA: los tiros salen de las zonas de lanzamiento.

const ORBIT_SPEED := 0.08
const SHOT_EVERY := 1.6

var builder := DecodeFieldBuilder.new()
var classifiers := {}
var balls: Array[GameArtifact] = []
var camera := Camera3D.new()
var _angle := 0.6
var _shot_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 2025
	var venue := VenueBuilder.new()
	venue.teams = {FieldSpec.Alliance.RED: ["90417", "93105"], FieldSpec.Alliance.BLUE: ["95522", "97048"]}
	venue.player_number = ""
	venue.build(self)
	var zones := builder.build(self)
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var classifier := DecodeClassifier.new()
		add_child(classifier)
		classifier.setup(builder, alliance, zones["squares"][alliance])
		classifiers[alliance] = classifier
	_place_artifacts()
	camera.fov = 55
	add_child(camera)
	camera.current = true
	_orbit(0.0)


## Colocación inicial del manual: 3 en cada marca y 3 en cada zona de carga.
func _place_artifacts() -> void:
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var spikes := DecodeSpec.spike_centers(alliance)
		for i in spikes.size():
			var pattern: String = DecodeSpec.SPIKE_PATTERNS[i]
			for j in 3:
				_add_ball(pattern[j], spikes[i] + Vector3(0, DecodeSpec.ARTIFACT_RADIUS, (j - 1) * DecodeSpec.ARTIFACT_DIAMETER))
		var lz := DecodeSpec.loading_zone_center(alliance)
		for j in 3:
			_add_ball(DecodeSpec.LOADING_ZONE_ARTIFACTS[j], lz + Vector3((j - 1) * 0.14, DecodeSpec.ARTIFACT_RADIUS, 0))


func _add_ball(color: String, pos: Vector3) -> void:
	var ball := GameArtifact.create(color)
	ball.position = pos
	add_child(ball)
	balls.append(ball)


func _process(delta: float) -> void:
	_orbit(delta)


func _physics_process(delta: float) -> void:
	_shot_timer += delta
	if _shot_timer < SHOT_EVERY:
		return
	_shot_timer = 0.0
	# Rampa llena: se abre la compuerta un momento y las pelotas vuelven al campo.
	for alliance: FieldSpec.Alliance in classifiers:
		var classifier: DecodeClassifier = classifiers[alliance]
		var full := classifier.ramp_balls().size() >= DecodeSpec.RAMP_CAPACITY
		if full and not classifier.gate_open:
			classifier.set_gate_open(true)
			get_tree().create_timer(2.5).timeout.connect(classifier.set_gate_open.bind(false))
	_shoot()


## Lanza una pelota quieta del piso a una portería desde un punto de la zona de lanzamiento.
func _shoot() -> void:
	var alliance := FieldSpec.Alliance.RED if _rng.randf() < 0.5 else FieldSpec.Alliance.BLUE
	var from := Vector3(_rng.randf_range(-1.1, -0.2), 0.35, 0.0)
	from.z = _rng.randf_range(-0.8, 0.8) * absf(from.x)
	if not DecodeSpec.in_launch_zone(from):
		return
	for ball: GameArtifact in balls:
		var resting := ball.linear_velocity.length() < 0.05 and ball.global_position.y < 0.1
		var on_field := absf(ball.global_position.x) < DecodeSpec.HALF and absf(ball.global_position.z) < DecodeSpec.HALF
		if resting and on_field and ball.classified == "":
			ball.launch(from, GameArtifact.launch_velocity(from, DecodeSpec.goal_aim(alliance), 0.35))
			return
	# Ya no hay quietas sin clasificar: se reusan las que cayeron del túnel.
	for ball: GameArtifact in balls:
		if ball.global_position.y < 0.1 and ball.linear_velocity.length() < 0.05:
			ball.classified = ""
			ball.launch(from, GameArtifact.launch_velocity(from, DecodeSpec.goal_aim(alliance), 0.35))
			return


func _orbit(delta: float) -> void:
	_angle += delta * ORBIT_SPEED
	# Alta y lejos (como la vista general de la temporada 1): se ve todo el campo por encima de la gente.
	var radius := 4.4
	camera.position = Vector3(cos(_angle) * radius, 4.2, sin(_angle) * radius)
	camera.look_at(Vector3(0, 0, 0))
