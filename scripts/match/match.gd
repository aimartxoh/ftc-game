extends Node3D
## Match de prueba: un robot rojo controlado por el driver en el campo de ABISAL.
## Construye todo por código, lleva el reloj y suma los puntos.

const RED := FieldSpec.Alliance.RED
const BLUE := FieldSpec.Alliance.BLUE
## Una muestra cuenta en la canasta cuando lleva este tiempo quieta dentro.
const SETTLE_SECONDS := 0.5
const MOUSE_SENSITIVITY := 0.003
const MAX_HEAD_YAW := 0.7
const MAX_HEAD_PITCH := 0.45
## Límite x del compañero rojo en el autónomo (nuestro robot sale en x = 0.6).
const PARTNER_AUTO_LANE_X := -0.35
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"

var clock := MatchClock.new()
var scores := {RED: AllianceScore.new(), BLUE: AllianceScore.new()}
var zones: Dictionary
## Robot del jugador (rojo).
var robot: Robot
var robots: Array[Robot] = []
var ais: Array[RobotAI] = []
var samples: Array[GameSample] = []
var attract := false

var _hud: MatchHud
var _driver_head: Node3D
var _driver_camera: Camera3D
var _overhead_camera: Camera3D
## Cámara de transmisión: desde el lado del público, ve el campo entero y a las dos alianzas.
var _broadcast_camera: Camera3D
var _cameras: Array[Camera3D] = []
var _camera_index := 0
var _head_yaw := 0.0
var _head_pitch := 0.0
var _post: PainterlyPost
var _orbit_angle := 0.0
## Cámara en primera persona montada en nuestro robot.
var _robot_camera: Camera3D
## Autónomo con bloques que el jugador armó antes del match (null = estacionarse por defecto).
var _program: AutoProgram
var _venue: VenueBuilder
var _audio: MatchAudio
## Puntos de cada alianza en el frame anterior, para que el público festeje al subir.
var _last_totals := {RED: 0, BLUE: 0}


func _ready() -> void:
	attract = GameState.attract_mode
	RobotAI.claimed.clear()
	_venue = VenueBuilder.new()
	_venue.build(self)
	zones = FieldBuilder.new().build(self)
	_spawn_samples()
	_spawn_robots()
	if not attract:
		samples.append(FieldBuilder.preload_specimen(self, robot))
	_setup_cameras()
	_post = PainterlyPost.new()
	add_child(_post)
	_audio = MatchAudio.new()
	_audio.clock = clock
	_audio.muted = attract
	add_child(_audio)
	_hud = MatchHud.new()
	_hud.visible = not attract
	add_child(_hud)
	clock.phase_changed.connect(_on_phase_changed)
	if attract:
		_overhead_camera.current = true
		clock.start()
	else:
		if GameState.ready_to_compete():
			_program = AutoProgram.new(robot, GameState.program)
			# El compañero de alianza trabaja en la mitad izquierda durante el autónomo.
			ais[0].auto_lane_max_x = PARTNER_AUTO_LANE_X
			_hud.auto_note = "AUTO_NOTE_PROGRAM"


func _unhandled_input(event: InputEvent) -> void:
	if attract:
		return
	if event.is_action_pressed("toggle_paint"):
		_post.toggle()
	elif event.is_action_pressed("start_match") and clock.phase == MatchClock.Phase.PRE_MATCH:
		clock.start()
	elif event.is_action_pressed("start_match") and clock.phase == MatchClock.Phase.ENDED:
		finish_event()
	elif event.is_action_pressed("start_match") and clock.phase == MatchClock.Phase.STOPPED:
		# Un match detenido no cuenta: se vuelve a jugar desde el principio.
		get_tree().reload_current_scene()
	elif event.is_action_pressed("stop_match"):
		clock.stop()
	elif event.is_action_pressed("toggle_camera"):
		_camera_index = (_camera_index + 1) % _cameras.size()
		_cameras[_camera_index].current = true
	elif event.is_action_pressed("toggle_language"):
		I18n.toggle_language()
	elif event.is_action_pressed("intake") and clock.driver_controls_enabled():
		robot.try_intake()
	elif event.is_action_pressed("release") and clock.driver_controls_enabled():
		robot.release()
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_head_yaw = clampf(_head_yaw - motion.relative.x * MOUSE_SENSITIVITY, -MAX_HEAD_YAW, MAX_HEAD_YAW)
		_head_pitch = clampf(_head_pitch - motion.relative.y * MOUSE_SENSITIVITY, -MAX_HEAD_PITCH, MAX_HEAD_PITCH)
		_driver_camera.rotation = Vector3(_head_pitch, _head_yaw, 0)


## El match del evento ya terminó: se registra en la temporada (lugar, premio, pase)
## y se vuelve a la pantalla de temporada. No se puede repetir el match.
func finish_event() -> void:
	var score: AllianceScore = scores[RED]
	GameState.finish_event(score.total(), score.auto_points)
	get_tree().change_scene_to_file(SEASON_SCENE)


func _physics_process(delta: float) -> void:
	clock.tick(delta)
	if attract and clock.phase == MatchClock.Phase.ENDED:
		get_tree().reload_current_scene()
		return
	_drive_robot()
	var ai_active := clock.phase == MatchClock.Phase.AUTO or clock.phase == MatchClock.Phase.TELEOP
	for ai: RobotAI in ais:
		if ai_active:
			ai.update(delta, clock)
		else:
			ai.robot.drive_input = Vector2.ZERO
			ai.robot.turn_input = 0.0
			ai.robot.lift_input = 0.0
	if clock.phase != MatchClock.Phase.PRE_MATCH:
		_score_baskets()
	if clock.is_running():
		_human_player_clips()
	_cheer_on_points()


func _process(delta: float) -> void:
	if attract:
		_orbit_angle += delta * 0.12
		_overhead_camera.position = Vector3(sin(_orbit_angle) * 4.2, 2.6, cos(_orbit_angle) * 4.2)
		_overhead_camera.look_at(Vector3(0, 0.3, 0))
		return
	_hud.refresh(clock, scores[RED], scores[BLUE], robot)


func _drive_robot() -> void:
	if attract:
		return
	match clock.phase:
		MatchClock.Phase.AUTO:
			if _program:
				_program.update(get_physics_process_delta_time())
			else:
				_run_autonomous()
		MatchClock.Phase.TELEOP:
			_align_controls_to_camera()
			robot.drive_input = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
			robot.turn_input = Input.get_axis("turn_left", "turn_right")
			robot.lift_input = Input.get_axis("lift_down", "lift_up")
		_:
			robot.drive_input = Vector2.ZERO
			robot.turn_input = 0.0
			robot.lift_input = 0.0


## WASD es relativo a la cámara activa: W aleja el robot de la cámara, D lo mueve a la derecha de la pantalla.
func _align_controls_to_camera() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var forward := -camera.global_basis.z
	forward.y = 0.0
	var right := camera.global_basis.x
	right.y = 0.0
	if forward.length() > 0.01 and right.length() > 0.01:
		robot.driver_forward = forward.normalized()
		robot.driver_right = right.normalized()


## Autónomo provisional: ir a estacionarse en la zona de observación.
## Lo reemplazará el programa que escriba el rol de programador.
func _run_autonomous() -> void:
	var target := FieldSpec.observation_zone_center(RED)
	var to_target := target - robot.global_position
	to_target.y = 0.0
	if to_target.length() < 0.03:
		robot.drive_input = Vector2.ZERO
		return
	var command := Vector2(to_target.dot(robot.driver_right), to_target.dot(robot.driver_forward))
	robot.drive_input = (command * 2.5).limit_length(0.6)
	robot.turn_input = 0.0
	robot.lift_input = 0.0


func _score_baskets() -> void:
	var in_auto := clock.phase == MatchClock.Phase.AUTO or clock.phase == MatchClock.Phase.TRANSITION
	for zone: ScoringZone in zones["baskets"]:
		for sample: GameSample in zone.settled_samples(SETTLE_SECONDS):
			if sample.can_score_for(zone.alliance):
				sample.scored = true
				(scores[zone.alliance] as AllianceScore).add(zone.event, in_auto)


## Human player (IA): a la muestra de su color que queda quieta en la zona de observación
## le pone un clip y la convierte en espécimen. Simplificación: no sale del campo para hacerlo.
func _human_player_clips() -> void:
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var zone: ScoringZone = zones["observation"][alliance]
		for sample: GameSample in zone.settled_samples(FieldSpec.SPECIMEN_CLIP_SECONDS):
			if not sample.is_specimen and sample.color == FieldSpec.sample_color_for(alliance):
				sample.make_specimen()


func _cheer_on_points() -> void:
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var total := (scores[alliance] as AllianceScore).total()
		if total > int(_last_totals[alliance]):
			_venue.celebrate(alliance)
		_last_totals[alliance] = total


func _on_specimen_hung(level: String, alliance: FieldSpec.Alliance) -> void:
	var in_auto := clock.phase == MatchClock.Phase.AUTO or clock.phase == MatchClock.Phase.TRANSITION
	(scores[alliance] as AllianceScore).add(level, in_auto)


func _on_phase_changed(new_phase: MatchClock.Phase) -> void:
	if new_phase == MatchClock.Phase.TRANSITION:
		_score_period_end(true)
	elif new_phase == MatchClock.Phase.ENDED:
		_score_period_end(false)


## Simplificación: las muestras en la zona de red y la posición del robot se
## evalúan al final del autónomo y al final del match.
func _score_period_end(in_auto: bool) -> void:
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var score: AllianceScore = scores[alliance]
		for zone: ScoringZone in zones["net_zones"]:
			if zone.alliance != alliance:
				continue
			for sample: GameSample in zone.settled_samples(0.0):
				if sample.can_score_for(alliance):
					score.add("net_zone", in_auto)
	for each: Robot in robots:
		var rung: ScoringZone = zones["low_rungs"][each.alliance]
		var observation: ScoringZone = zones["observation"][each.alliance]
		var score: AllianceScore = scores[each.alliance]
		if rung.overlaps_area(each.lift_tip):
			score.add("ascent_1", in_auto)
		elif observation.contains(each):
			score.add("park", in_auto)


func _spawn_samples() -> void:
	samples = FieldBuilder.spawn_samples(self)


## El jugador maneja el robot rojo 1; los otros tres (compañero rojo y dos azules) son de la IA.
## Números de equipo ficticios.
func _spawn_robots() -> void:
	var start_z := FieldSpec.HALF - FieldSpec.ROBOT_START_CUBE * 0.5 - 0.02
	var setups := [
		["RedRobot", RED, Vector3(0.6, 0, start_z), GameState.team_number],
		["RedPartner", RED, Vector3(-0.6, 0, start_z), "93105"],
		["BlueRobot1", BLUE, Vector3(-0.6, 0, -start_z), "95522"],
		["BlueRobot2", BLUE, Vector3(0.6, 0, -start_z), "97048"],
	]
	for setup: Array in setups:
		var alliance: FieldSpec.Alliance = setup[1]
		var each := Robot.new()
		each.name = setup[0]
		each.alliance = alliance
		each.team_number = setup[3]
		if setup[0] == "RedRobot":
			each.stats = GameState.robot_stats()
		each.position = setup[2]
		each.rotation.y = 0.0 if alliance == RED else PI
		each.driver_forward = Vector3.FORWARD if alliance == RED else Vector3.BACK
		each.driver_right = Vector3.RIGHT if alliance == RED else Vector3.LEFT
		add_child(each)
		each.specimen_hung.connect(_on_specimen_hung.bind(alliance))
		robots.append(each)
	robot = robots[0]
	var first := 0 if attract else 1
	for i in range(first, robots.size()):
		var each := robots[i]
		ais.append(RobotAI.new(each, samples, _high_basket(each.alliance), FieldSpec.observation_zone_center(each.alliance)))


func _high_basket(alliance: FieldSpec.Alliance) -> ScoringZone:
	for zone: ScoringZone in zones["baskets"]:
		if zone.alliance == alliance and zone.event == "high_basket":
			return zone
	return null


func _setup_cameras() -> void:
	# Cabeza del driver: de pie pegado al muro del área de alianza roja, como en el
	# video de referencia del usuario (vista baja, en diagonal y hacia abajo).
	_driver_head = Node3D.new()
	_driver_head.position = Vector3(0.55, 1.35, FieldSpec.HALF + 0.35)
	add_child(_driver_head)
	_driver_head.look_at(Vector3(-0.1, 0.0, -0.1))
	_driver_camera = Camera3D.new()
	_driver_camera.fov = 70.0
	_driver_head.add_child(_driver_camera)

	_overhead_camera = Camera3D.new()
	_overhead_camera.position = Vector3(0, 4.6, 2.6)
	_overhead_camera.fov = 60.0
	add_child(_overhead_camera)
	_overhead_camera.look_at(Vector3.ZERO)

	# Como la transmisión de un torneo: elevada detrás del muro del lado del público (+X),
	# con el área roja a la izquierda y la azul a la derecha, y el público al fondo.
	_broadcast_camera = Camera3D.new()
	_broadcast_camera.position = Vector3(FieldSpec.HALF + 3.8, 3.4, 0.0)
	_broadcast_camera.fov = 48.0
	add_child(_broadcast_camera)
	_broadcast_camera.look_at(Vector3(-0.6, 0.0, 0.0))

	# Primera persona desde nuestro robot: encima del chasis, mirando hacia la garra.
	_robot_camera = Camera3D.new()
	_robot_camera.position = Vector3(0.15, 0.3, -0.1)
	_robot_camera.rotation.x = deg_to_rad(-14.0)
	_robot_camera.fov = 75.0
	_robot_camera.near = 0.02
	robot.add_child(_robot_camera)

	_cameras = [_broadcast_camera, _robot_camera, _driver_camera, _overhead_camera]
	_camera_index = 0
	_broadcast_camera.current = true
