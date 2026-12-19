extends Node3D
## Un partido de ABISAL: 4 robots (2 por alianza), el del jugador y tres de la IA con el perfil
## de su equipo. El jugador puede estar en la alianza roja o en la azul (lo decide el calendario
## del torneo, ver GameState.match_setup). Construye todo por código, lleva el reloj, suma los
## puntos, anota las faltas (FoulReferee) y al final muestra puntos, ganador y marcador real.

const RED := FieldSpec.Alliance.RED
const BLUE := FieldSpec.Alliance.BLUE
## Una muestra cuenta en la canasta cuando lleva este tiempo quieta dentro.
const SETTLE_SECONDS := 0.5
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const ONLINE_SCENE := "res://scenes/menu/online_lobby.tscn"
## Segundos entre el zumbido final y el cierre del partido (el zumbido dura 3 s).
const WINNER_DELAY := 3.2
## Equipos de un match suelto (menú, pruebas): el jugador en la roja y la IA por defecto.
const DEFAULT_TEAMS := {
	RED: [{"number": "90417", "is_player": true}, {"number": "93105"}],
	BLUE: [{"number": "95522"}, {"number": "97048"}],
}
## Dónde se cuelga cada robot de una alianza en su barra (z), para no estorbarse.
const HANG_SLOTS := [-0.27, 0.27]
## Un espécimen colgado se cae si una garra vacía lo golpea subiendo o de lado (por ejemplo,
## al subir el brazo sin haberse alejado de la barra). El que lo colgó tiene 1 s de gracia para
## terminar de bajar el brazo.
const KNOCK_RADIUS := 0.055
const KNOCK_SPEED := 0.35
## Choque del autónomo que hace perder el camino: acercándose a más de esto (m/s).
const AUTO_BUMP_SPEED := 0.5

var clock := MatchClock.new()
var scores := {RED: AllianceScore.new(), BLUE: AllianceScore.new()}
var zones: Dictionary
## Robot del jugador.
var robot: Robot
## Alianza del jugador en este partido.
var player_alliance := RED
## robots[0] = el del jugador; luego su compañero y los dos rivales.
var robots: Array[Robot] = []
## ais[0] = el compañero del jugador.
var ais: Array[RobotAI] = []
## Los human players de las dos alianzas (convierten muestras en clips y los cuelgan).
var human_players := HumanPlayer.new()
var referee := FoulReferee.new()
## Choques fuertes que rompen piezas (se reparan en el pit antes del siguiente partido).
var damage := RobotDamage.new()
var samples: Array[GameSample] = []
var attract := false
## Datos del partido (GameState.match_setup) o {} en un match suelto.
var setup := {}
## Junta de estrategia antes del partido (ver AutoStrategy y _plan_autos): rutinas de cada IA y
## el acuerdo del jugador con su compañero.
var strategy := {}

## Robots cuyo ascenso de nivel 2 o 3 ya se celebró.
## Partido en línea: "host" (corre la física), "guest" (solo dibuja) o "" (un jugador).
var online := ""
var net: MatchNet
## Especímenes colgados en el partido: {"sample", "alliance", "level", "in_auto", "by", "at"}.
## Al final de cada periodo se revisa que sigan colgados (Competition Manual 10.5: se puntúa al
## final del periodo, en reposo y "fully supported" por el chamber de su alianza).
var hung_specimens: Array[Dictionary] = []
var _pause: PauseMenu
## Pares de robots que ya se estaban tocando (para avisar solo cuando empieza el choque).
var _auto_contacts := {}
var _ovations := {}
var _hud: MatchHud
var _post: PainterlyPost
## Autónomo con bloques que el jugador armó antes del match (null = estacionarse por defecto).
var _program: AutoProgram
var _venue: VenueBuilder
var _cameras: MatchCameras
var _audio: MatchAudio
## Puntos de cada alianza en el frame anterior, para que su gente festeje al subir.
var _last_totals := {RED: 0, BLUE: 0}
var _controllers_called := false
var _fouls_applied := false
var _routines := {}
## Alianza que va ganando en el marcador (-1 = empate o aún nadie).
var _leader := -1


func _ready() -> void:
	attract = GameState.attract_mode
	setup = {} if attract else GameState.current_match
	player_alliance = setup.get("player_alliance", RED)
	online = String(setup.get("online", ""))
	RobotAI.claimed.clear()
	RobotAI.basket_users.clear()
	_venue = VenueBuilder.new()
	_venue.teams = {RED: _numbers(RED), BLUE: _numbers(BLUE)}
	_venue.player_number = "" if attract else _numbers(player_alliance)[1 if online == "guest" else 0]
	_venue.build(self)
	zones = FieldBuilder.new().build(self)
	_spawn_samples()
	_spawn_robots()
	if not online.is_empty():
		# Los dos robots de las personas traen su espécimen; mismo orden en las dos computadoras.
		for each: Robot in [robots[0], robots[1]]:
			samples.append(FieldBuilder.preload_specimen(self, each))
		if online == "guest":
			robot = robots[1]
	elif not attract:
		samples.append(FieldBuilder.preload_specimen(self, robot))
	human_players.samples = samples
	human_players.people = _venue.human_players
	human_players.robots = robots
	referee.robots = robots
	damage.robots = robots
	damage.rng.randomize()
	_setup_cameras()
	_post = PainterlyPost.new()
	add_child(_post)
	_audio = MatchAudio.new()
	_audio.clock = clock
	_audio.muted = attract
	add_child(_audio)
	_hud = MatchHud.new()
	_hud.visible = not attract
	_hud.match_title = _title()
	_hud.bar_source = broadcast_info
	add_child(_hud)
	_hud.winner.winner_revealed.connect(_on_winner_revealed)
	if not attract:
		referee.foul_called.connect(_on_foul_called)
		damage.broke.connect(_on_part_broke)
		damage.rammed.connect(func(rammer: Robot, _victim: Robot) -> void:
			referee.call_foul("G421", FoulReferee.Kind.MAJOR, rammer.alliance, clock))
	clock.phase_changed.connect(_on_phase_changed)
	_plan_autos()
	if not online.is_empty():
		_setup_online()
	if not attract:
		_pause = PauseMenu.new()
		_pause.online = not online.is_empty()
		_pause.view_chosen.connect(func(view: int) -> void: _cameras.set_view(view as MatchCameras.View))
		_pause.restart_requested.connect(func() -> void: get_tree().reload_current_scene())
		_pause.exit_requested.connect(func() -> void: get_tree().change_scene_to_file(SEASON_SCENE))
		add_child(_pause)
	if attract:
		_cameras.orbit = true
		_cameras.set_view(MatchCameras.View.OVERVIEW)
		clock.start()
	elif online.is_empty():
		_hud.strategy = strategy
		_hud.choice_made.connect(choose_auto)
		_hud.choice_confirmed.connect(confirm_auto)


## Partido en línea: el anfitrión corre su programa y el del invitado; el invitado solo dibuja.
func _setup_online() -> void:
	strategy = {}
	if online == "host" and GameState.ready_to_compete():
		_program = AutoProgram.new(robot, GameState.program)
	net = MatchNet.new()
	add_child(net)
	net.setup(self, online == "host")
	_hud.flash(tr("ONLINE_WAIT_PEER") if online == "host" else tr("ONLINE_GUEST_PRE"), GameTheme.CYAN)


## Anfitrión: el invitado ya cargó el campo.
func on_peer_ready() -> void:
	_hud.flash(tr("ONLINE_PEER_READY"), GameTheme.CYAN)
	if get_node("/root/Online").autotest() == "host":
		clock.start()


func on_peer_left() -> void:
	_hud.flash(tr("ONLINE_PEER_LEFT"), GameTheme.GOLD)
	if online == "host":
		net.remote_program = null
		MatchNet._stop(net.remote_robot)


## Invitado: puntos que contó el anfitrión (mismo marcador, mismos festejos y comentarios).
func apply_remote_points(alliance: FieldSpec.Alliance, event: String, in_auto: bool, robot_index: int) -> void:
	var by: Robot = robots[robot_index] if robot_index >= 0 and robot_index < robots.size() else null
	_add_points(alliance, event, in_auto, by)


func apply_remote_foul(foul: Variant) -> void:
	if foul is Dictionary:
		referee.fouls.append(foul)
		_on_foul_called(foul)


func apply_remote_break(robot_index: int, part_id: String) -> void:
	if robot_index >= 0 and robot_index < robots.size():
		_on_part_broke(robots[robot_index], "", part_id)


## Al terminar un amistoso en línea se vuelve a la sala (sigue la conexión para la revancha).
func leave_online_match() -> void:
	GameState.current_match = {}
	get_tree().change_scene_to_file(ONLINE_SCENE)


func _exit_tree() -> void:
	# Los registros compartidos de la IA no deben retener objetos de un match ya cerrado.
	RobotAI.claimed.clear()
	RobotAI.basket_users.clear()


func _teams(alliance: FieldSpec.Alliance) -> Array:
	var all: Dictionary = setup.get("teams", DEFAULT_TEAMS)
	return all.get(alliance, DEFAULT_TEAMS[alliance])


func _numbers(alliance: FieldSpec.Alliance) -> Array:
	return _teams(alliance).map(func(team: Dictionary) -> String: return String(team["number"]))


## Marcador de transmisión (pedido del usuario, 2026-12-18): evento, partido y por alianza su
## puntaje del campo, sus equipos y sus indicadores (ascenso; canasta alta/baja; barra alta/baja).
func broadcast_info() -> Dictionary:
	var whole := ceili(maxf(clock.time_left, 0.0))
	var info := {
		"event": _event_name(), "match": _match_name(), "game": _game_name(),
		"time": "%d:%02d" % [whole / 60, whole % 60], "motif": "",
	}
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var score: AllianceScore = scores[alliance]
		var counts := score.counts
		info["red" if alliance == RED else "blue"] = {
			"score": score.match_points(), "teams": _numbers(alliance), "name": _alliance_name(alliance),
			"stats": [
				["ascent", str(score.endgame_points())],
				["sample", "%d\n%d" % [counts.get("high_basket", 0), counts.get("low_basket", 0)]],
				["specimen", "%d\n%d" % [counts.get("high_chamber", 0), counts.get("low_chamber", 0)]],
			],
		}
	return info


## Pantalla de resultados del partido, como la de los torneos (con faltas ya sumadas).
func results_info() -> Dictionary:
	var info := {
		"title": _match_name(), "game": _game_name(), "event": _event_name(), "hint": tr("RESTART"),
		"endgame_label": "TELEOP ASCENT", "record": false,
	}
	var t := GameState.tournament() if not setup.is_empty() else null
	var totals := {}
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var score: AllianceScore = scores[alliance]
		totals[alliance] = score.total()
		info["red" if alliance == RED else "blue"] = {
			"label": _alliance_name(alliance), "total": score.total(), "auto": score.auto_points,
			"endgame": score.endgame_points(), "teleop": score.teleop_points - score.endgame_points(),
			"foul": score.foul_points, "teams": _numbers(alliance), "advance": "",
		}
	if t != null:
		var best := maxi(int(totals[RED]), int(totals[BLUE]))
		info["record"] = best > t.high_score() and int(totals[RED]) != int(totals[BLUE])
		if String(setup.get("kind", "")) == "playoff" and int(totals[RED]) != int(totals[BLUE]):
			var advance := t.advance_info(int(setup.get("id", 0)))
			var winner := RED if int(totals[RED]) > int(totals[BLUE]) else BLUE
			for alliance: FieldSpec.Alliance in [RED, BLUE]:
				var key := "W" if alliance == winner else "L"
				var next: Array = advance[key]
				var text := "Event Champions" if key == "W" else "Eliminated"
				if not next.is_empty():
					text = "Advances to:\nPlayoff Match %d\nWill be %s Alliance" % [next[0], String(next[1]).capitalize()]
				info["red" if alliance == RED else "blue"]["advance"] = text
	return info


func _game_name() -> String:
	return String(GameState.season.season_info()["game"])


## Nombre del evento en la franja del marcador ("Regional 1 · Liga Engranaje").
func _event_name() -> String:
	if setup.is_empty():
		return "Liga Engranaje · Exhibition"
	return "%s · Liga Engranaje" % GameState.season.event_label(tr)


## Nombre del partido como en los torneos ("Qualification 3 of 5", "Playoff Match 4").
func _match_name() -> String:
	if setup.is_empty():
		return "Practice Match"
	match String(setup["kind"]):
		"qual":
			return "Qualification %d of %d" % [int(setup["label"]), GameState.tournament().qual_count()]
		"playoff":
			return "Playoff Match %d" % int(setup["label"])
		"online":
			return "Friendly Match"
		_:
			return "Semifinal" if int(setup["label"]) == 1 else "Final"


## "Red"/"Blue" o, en playoffs, "Alliance 3".
func _alliance_name(alliance: FieldSpec.Alliance) -> String:
	var numbers: Dictionary = setup.get("alliance_numbers", {})
	if numbers.has(alliance):
		return "Alliance %d" % int(numbers[alliance])
	return "Red" if alliance == RED else "Blue"


func _title() -> String:
	if setup.is_empty():
		return ""
	var kind := String(setup["kind"])
	var label: String
	match kind:
		"qual":
			label = tr("MATCH_QUAL") % [int(setup["label"]), GameState.tournament().qual_count()]
		"playoff":
			label = tr("MATCH_PLAYOFF") % int(setup["label"])
		"online":
			label = tr("MATCH_ONLINE")
		_:
			label = tr("MATCH_FINAL_SEMI") if int(setup["label"]) == 1 else tr("MATCH_FINAL")
	var color := tr("HUD_RED") if player_alliance == RED else tr("HUD_BLUE")
	var partner: Dictionary = _teams(player_alliance)[1]
	return tr("MATCH_TITLE") % [label, color, String(partner["number"]), String(partner.get("name", ""))]


func _unhandled_input(event: InputEvent) -> void:
	if attract:
		return
	if _wants_pause(event):
		_pause.open(int(_cameras.view))
		get_viewport().set_input_as_handled()
		return
	if online == "guest" and _guest_input(event):
		return
	if event.is_action_pressed("toggle_paint"):
		_post.toggle()
	elif event is InputEventKey and event.pressed and clock.phase == MatchClock.Phase.PRE_MATCH \
			and (event as InputEventKey).keycode in [KEY_1, KEY_2]:
		choose_auto("mine" if (event as InputEventKey).keycode == KEY_1 else "theirs")
	elif event.is_action_pressed("start_match") and clock.phase == MatchClock.Phase.PRE_MATCH:
		# Con un acuerdo pendiente, Enter primero lo confirma y el siguiente Enter empieza.
		if needs_confirmation():
			confirm_auto()
		elif net == null or net.can_start():
			clock.start()
	elif event.is_action_pressed("start_match") and clock.phase == MatchClock.Phase.ENDED:
		finish_event()
	elif event.is_action_pressed("start_match") and clock.phase == MatchClock.Phase.STOPPED:
		# Un match detenido no cuenta: se vuelve a jugar desde el principio.
		if net:
			net.send("restart", true)
		get_tree().reload_current_scene()
	elif event.is_action_pressed("stop_match"):
		clock.stop()
	elif event.is_action_pressed("toggle_camera"):
		_cameras.next_view()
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
		_cameras.look((event as InputEventMouseMotion).relative)


## Esc o P abren la pausa; con el partido corriendo, también Start del control (antes del
## partido Start lo empieza).
func _wants_pause(event: InputEvent) -> bool:
	if _pause == null or _pause.visible:
		return false
	if event.is_action_pressed("pause_menu"):
		return true
	return event.is_action_pressed("start_match") and clock.is_running() and event is InputEventJoypadButton


## Invitado: solo maneja su robot (por la red), la cámara, la pintura y el idioma; el reloj y
## los reinicios los decide el anfitrión. Devuelve true si ya atendió el evento.
func _guest_input(event: InputEvent) -> bool:
	if event.is_action_pressed("intake") and clock.driver_controls_enabled():
		net.send("intake", true)
	elif event.is_action_pressed("release") and clock.driver_controls_enabled():
		net.send("release", true)
	elif event.is_action_pressed("start_match") or event.is_action_pressed("stop_match") \
			or event.is_action_pressed("intake") or event.is_action_pressed("release"):
		pass
	else:
		return false
	return true


## Un robot (de cualquier alianza) se colgó en nivel 2 o 3: el público lo ovaciona.
func _check_ascents() -> void:
	for each: Robot in robots:
		if each.hook and each.hook.hung_level >= 2 and not _ovations.has(each):
			_ovations[each] = true
			_audio.celebrate("ovation")


## Un árbitro marcó una falta: banderín amarillo en pantalla y silbatazo.
func _on_foul_called(foul: Dictionary) -> void:
	if online == "host":
		net.send("foul", foul)
	_hud.show_foul(foul)
	_audio.whistle()


## Un choque rompió una pieza: aviso, crujido de metal y los comentaristas lo notan.
func _on_part_broke(broken: Robot, _socket: String, part_id: String) -> void:
	if online == "host":
		net.send("broke", [robots.find(broken), part_id])
	_hud.show_damage(broken.team_number, part_id, broken == robot)
	_audio.crunch()


## El partido terminó: se registra en el torneo y se vuelve a la pantalla del evento.
func finish_event() -> void:
	if not online.is_empty():
		# Amistoso: no cuenta para la temporada. El anfitrión lleva a los dos de vuelta a la sala.
		if online == "host":
			net.send("finish", true)
			leave_online_match()
		return
	_apply_fouls()
	GameState.finish_match(result())
	get_tree().change_scene_to_file(SEASON_SCENE)


## Resultado del partido para el torneo: con faltas ("*_score") y sin ellas ("*_points").
func result() -> Dictionary:
	var out := {}
	for pair: Array in [["red", RED], ["blue", BLUE]]:
		var score: AllianceScore = scores[pair[1]]
		out[pair[0] + "_score"] = score.total()
		out[pair[0] + "_points"] = score.match_points()
		out[pair[0] + "_auto"] = score.auto_points
		out[pair[0] + "_ascent"] = score.endgame_points()
	out["player_alliance"] = player_alliance
	out["fouls"] = referee.fouls.duplicate(true)
	out["player_damage"] = [] if attract or robots.is_empty() else Array(robots[0].broken_parts)
	return out


func _physics_process(delta: float) -> void:
	if online == "guest":
		_guest_physics(delta)
		return
	clock.tick(delta)
	if attract and clock.phase == MatchClock.Phase.ENDED:
		get_tree().reload_current_scene()
		return
	_drive_robot()
	if net:
		net.host_step(delta)
	var ai_active := clock.phase == MatchClock.Phase.AUTO or clock.phase == MatchClock.Phase.TELEOP
	for ai: RobotAI in ais:
		if ai_active and not ai.robot.hook.is_hanging():
			ai.update(delta, clock)
		else:
			ai.robot.drive_input = Vector2.ZERO
			ai.robot.turn_input = 0.0
			ai.robot.lift_input = 0.0
			ai.robot.extension_input = 0.0
			ai.robot.hook.input = 0.0
	if clock.phase != MatchClock.Phase.PRE_MATCH:
		_score_baskets()
	if clock.phase == MatchClock.Phase.AUTO and not attract:
		_check_auto_bumps()
	if clock.is_running():
		_check_hung_specimens(delta)
		human_players.update(delta)
		referee.update(delta, clock)
		if not attract:
			damage.update(delta, clock)
			_check_ascents()
	_call_controllers()
	_cheer_on_points()


## Invitado: el reloj corre aquí y se corrige con las fotos; la física la corre el anfitrión.
func _guest_physics(delta: float) -> void:
	clock.tick(delta)
	if clock.phase == MatchClock.Phase.TELEOP:
		_align_controls_to_camera()
	net.guest_step()
	_call_controllers()
	_cheer_on_points()


## "Drivers, pick up your controllers": los drivers recogen el control del piso al oír la voz.
func _call_controllers() -> void:
	if _controllers_called or clock.phase != MatchClock.Phase.TRANSITION:
		return
	if clock.time_left <= MatchAudio.ANNOUNCE_AT:
		_controllers_called = true
		_venue.pick_up_controllers()


func _process(delta: float) -> void:
	if attract:
		return
	if online == "guest":
		net.smooth(delta)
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
			robot.extension_input = Input.get_axis("retract_arm", "extend_arm")
			robot.hook.input = Input.get_axis("hook_down", "hook_up")
		_:
			robot.drive_input = Vector2.ZERO
			robot.turn_input = 0.0
			robot.lift_input = 0.0
			robot.extension_input = 0.0
			robot.hook.input = 0.0


## WASD es relativo a la cámara activa: W aleja el robot de la cámara, D lo mueve a la derecha de la pantalla.
func _align_controls_to_camera() -> void:
	var forward := _cameras.control_forward()
	robot.driver_forward = forward
	robot.driver_right = forward.cross(Vector3.UP).normalized()


## Sin programa: estacionarse en la zona de observación.
func _run_autonomous() -> void:
	if strategy.get("choice", "") == "theirs" and strategy["options"]["theirs"]["you_stay"]:
		# Acordado: el compañero corre su rutina completa y nuestro robot no le estorba.
		robot.drive_input = Vector2.ZERO
		robot.turn_input = 0.0
		return
	var target := FieldSpec.observation_zone_center(player_alliance)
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
				_add_points(zone.alliance, zone.event, in_auto, sample.last_robot)


## Human player (IA): la muestra de su color que queda en la zona de observación se convierte
## en espécimen y queda colgada en la pared de esa zona. Ver HumanPlayer.
func hang_on_wall(sample: GameSample, alliance: FieldSpec.Alliance, slot: int) -> void:
	human_players.hang_on_wall(sample, alliance, slot)


func _cheer_on_points() -> void:
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var total := (scores[alliance] as AllianceScore).match_points()
		if total > int(_last_totals[alliance]):
			_venue.celebrate(alliance)
		_last_totals[alliance] = total
	_announce_lead()


## Cuando una alianza pasa adelante en el marcador, el HUD lo anuncia (así se siente la remontada).
func _announce_lead() -> void:
	var diff := int(_last_totals[RED]) - int(_last_totals[BLUE])
	var leader := -1 if diff == 0 else (RED if diff > 0 else BLUE)
	if leader == _leader or leader == -1:
		return
	var had_leader := _leader != -1
	_leader = leader
	if attract or not had_leader or not clock.is_running():
		return
	_audio.crowd_react(20)
	var mine := leader == player_alliance
	_hud.flash(tr("LEAD_OURS" if mine else "LEAD_THEIRS") % (tr("HUD_RED") if leader == RED else tr("HUD_BLUE")),
		Color(1.0, 0.45, 0.4) if leader == RED else Color(0.5, 0.65, 1.0))


func _on_specimen_hung(level: String, alliance: FieldSpec.Alliance, by: Robot) -> void:
	var in_auto := clock.phase == MatchClock.Phase.AUTO or clock.phase == MatchClock.Phase.TRANSITION
	if by.last_hung:
		hung_specimens.append({"sample": by.last_hung, "alliance": alliance, "level": level, "in_auto": in_auto,
			"by": by, "at": Time.get_ticks_msec(), "last_claws": {}})
	_add_points(alliance, level, in_auto, by)


## Puntos durante el juego (canastas y especímenes): el público y los comentaristas reaccionan.
func _add_points(alliance: FieldSpec.Alliance, event: String, in_auto: bool, by: Node) -> void:
	var value := (scores[alliance] as AllianceScore).add(event, in_auto)
	if online == "host":
		net.send("points", [alliance, event, in_auto, robots.find(by)])
	if attract:
		return
	_audio.crowd_react(value)


func _on_phase_changed(new_phase: MatchClock.Phase) -> void:
	if online == "host":
		net.send("phase", [new_phase, clock.time_left])
	if online == "guest":
		pass  # el marcador de fin de periodo llega del anfitrión ("scores")
	elif new_phase == MatchClock.Phase.TRANSITION:
		_score_period_end(true)
	elif new_phase == MatchClock.Phase.ENDED:
		_score_period_end(false)
		_apply_fouls()
	if online == "host" and new_phase in [MatchClock.Phase.TRANSITION, MatchClock.Phase.ENDED]:
		net.send("scores", MatchNet.scores_dict(scores))
	if new_phase == MatchClock.Phase.ENDED:
		if not attract:
			# Como en el torneo: suena el zumbido final, se revisa el marcador y se anuncia.
			get_tree().create_timer(WINNER_DELAY, false).timeout.connect(_announce_winner)


## Las faltas de una alianza le dan puntos a la otra (una sola vez, al final del partido).
func _apply_fouls() -> void:
	if _fouls_applied:
		return
	_fouls_applied = true
	for pair: Array in [[RED, BLUE], [BLUE, RED]]:
		var minor := referee.count(pair[1], FoulReferee.Kind.MINOR)
		var major := referee.count(pair[1], FoulReferee.Kind.MAJOR)
		(scores[pair[0]] as AllianceScore).add_opponent_fouls(minor, major)


func _announce_winner() -> void:
	if clock.phase != MatchClock.Phase.ENDED:
		return
	_hud.show_winner(scores[RED], scores[BLUE], results_info())
	if online.is_empty() and not robot.broken_parts.is_empty():
		# Se rompió algo: al terminar hay que pasar por el taller (pit) antes del siguiente partido.
		get_tree().create_timer(4.5, false).timeout.connect(func() -> void:
			_hud.flash(tr("MATCH_DAMAGE_AFTER"), GameTheme.GOLD, 8.0))


func _on_winner_revealed(winner: int) -> void:
	_audio.play_cheer()
	if winner >= 0:
		_venue.celebrate(winner as FieldSpec.Alliance)


## Simplificación: las muestras en la zona de red y la posición del robot se
## evalúan al final del autónomo y al final del match.
func _check_hung_specimens(delta: float) -> void:
	for entry: Dictionary in hung_specimens:
		var sample: GameSample = entry["sample"]
		if not is_instance_valid(sample) or not sample.hung:
			continue
		var claws: Dictionary = entry["last_claws"]
		for each: Robot in robots:
			var claw := each.claw_position()
			var previous: Vector3 = claws.get(each, claw)
			claws[each] = claw
			if each.held_sample != null or claw.distance_to(sample.global_position) > KNOCK_RADIUS:
				continue
			var velocity := (claw - previous) / maxf(delta, 0.001)
			var grace: bool = each == entry["by"] and Time.get_ticks_msec() - int(entry["at"]) < 1000
			var to_sample := sample.global_position - claw
			var flat := Vector2(velocity.x, velocity.z)
			# Subiendo por debajo de él, o empujándolo de lado (alejarse no lo tira).
			var hits := (velocity.y > KNOCK_SPEED and claw.y < sample.global_position.y) \
				or (flat.length() > KNOCK_SPEED * 1.5 and flat.dot(Vector2(to_sample.x, to_sample.z)) > 0.0)
			if hits and not grace:
				knock_off(sample)


## Choques en el autónomo: cuando dos robots empiezan a tocarse acercándose a más de
## AUTO_BUMP_SPEED, los de la IA sin cámara ni sensor de color pierden su rutina (RobotAI.on_bumped).
func _check_auto_bumps() -> void:
	for i in robots.size():
		for j in range(i + 1, robots.size()):
			var a := robots[i]
			var b := robots[j]
			var key := "%d_%d" % [i, j]
			var offset := Vector2(b.global_position.x - a.global_position.x, b.global_position.z - a.global_position.z)
			var touching := offset.length() < FoulReferee.CONTACT
			var was: bool = _auto_contacts.get(key, false)
			_auto_contacts[key] = touching
			if not touching or was:
				continue
			var relative := Vector2(a.linear_velocity.x - b.linear_velocity.x, a.linear_velocity.z - b.linear_velocity.z)
			if relative.dot(offset.normalized()) < AUTO_BUMP_SPEED:
				continue
			if OS.has_environment("BENCH_BUMPS"):
				print("  choque t=%.1f %s-%s v=%.2f" % [MatchClock.AUTO_SECONDS - clock.time_left, a.name, b.name,
					relative.dot(offset.normalized())])
			for ai: RobotAI in ais:
				if (ai.robot == a or ai.robot == b) and ai.on_bumped() and ai.robot.alliance == player_alliance:
					_hud.flash(tr("AUTO_PARTNER_LOST") % ai.robot.team_number, GameTheme.GOLD, 2.5)


## El espécimen deja la barra y cae (física normal).
func knock_off(sample: GameSample) -> void:
	sample.hung = false
	sample.scored = false
	sample.freeze = false
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	sample.set_carried(false)
	sample.sleeping = false
	sample.linear_velocity = Vector3(0, -0.2, 0)


## Revisión del fin de periodo: los especímenes de este periodo que ya no están colgados, o que
## una garra todavía toca (no están "fully supported" por la barra), no cuentan.
func review_specimens(in_auto: bool) -> int:
	var lost := 0
	var lost_points := 0
	for entry: Dictionary in hung_specimens:
		if bool(entry["in_auto"]) != in_auto or entry.get("reviewed", false):
			continue
		entry["reviewed"] = true
		var sample: GameSample = entry["sample"]
		var supported := is_instance_valid(sample) and sample.hung
		if supported:
			for each: Robot in robots:
				if each.claw_position().distance_to(sample.global_position) < 0.03:
					supported = false
		if not supported:
			lost += 1
			lost_points += (scores[entry["alliance"]] as AllianceScore).remove(String(entry["level"]), in_auto)
	if lost > 0 and not attract:
		_hud.flash(tr("REVIEW_SPECIMENS_LOST") % [lost, lost_points], GameTheme.GOLD, 4.0)
	return lost


func _score_period_end(in_auto: bool) -> void:
	review_specimens(in_auto)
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
		if not in_auto and referee.awarded_ascent.has(each):
			score.add("ascent_3", in_auto)  # G427: el rival lo tocó en su zona de ascenso
		elif each.hook.hung_level >= 2:
			score.add("ascent_%d" % each.hook.hung_level, in_auto)
		elif rung.overlaps_area(each.lift_tip) or each.hook.touches_low_rung():
			score.add("ascent_1", in_auto)
		elif observation.contains(each):
			score.add("park", in_auto)


func _spawn_samples() -> void:
	samples = FieldBuilder.spawn_samples(self)


## Robots: el lugar 0 de cada alianza sale del lado de su zona de observación (x = 0.6 en su
## vista) y el 1 del lado de su canasta. El jugador siempre es el lugar 0 de su alianza.
func _spawn_robots() -> void:
	var start_z := FieldSpec.HALF - FieldSpec.ROBOT_START_CUBE * 0.5 - 0.02
	var spawned := {}
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var list := _teams(alliance)
		for slot in list.size():
			var team: Dictionary = list[slot]
			var each := Robot.new()
			each.name = "%s%d" % ["Red" if alliance == RED else "Blue", slot + 1]
			each.alliance = alliance
			each.team_number = String(team["number"])
			var player_slot := (bool(team.get("is_player", false)) or bool(team.get("is_remote", false))) \
				and not attract
			if player_slot and team.has("build"):
				# Partido en línea: cada persona trae el robot que armó.
				each.stats = PartsCatalog.stats_for(team["build"])
			elif player_slot:
				each.stats = GameState.robot_stats()
			elif team.has("ai") and not (team["ai"] as Dictionary).get("build", {}).is_empty():
				# El robot que armó ese equipo: compite con sus piezas (velocidad, elevador, garra, gancho).
				each.stats = PartsCatalog.stats_for(team["ai"]["build"])
			elif team.has("tier"):
				each.stats = PartsCatalog.stats_for(TeamProfile.visual_parts(int(team["tier"]), String(team["number"])))
			each.position = FieldSpec.mirror(Vector3(0.6 if slot == 0 else -0.6, 0, start_z), alliance)
			each.rotation.y = 0.0 if alliance == RED else PI
			each.driver_forward = Vector3.FORWARD if alliance == RED else Vector3.BACK
			each.driver_right = Vector3.RIGHT if alliance == RED else Vector3.LEFT
			add_child(each)
			each.specimen_hung.connect(_on_specimen_hung.bind(alliance, each))
			spawned[each] = [team, slot, player_slot]
	# Orden: jugador, su compañero, luego los rivales.
	for alliance: FieldSpec.Alliance in [player_alliance, BLUE if player_alliance == RED else RED]:
		for each: Robot in spawned:
			if each.alliance == alliance and spawned[each][2]:
				robots.append(each)
		for each: Robot in spawned:
			if each.alliance == alliance and not spawned[each][2]:
				robots.append(each)
	robot = robots[0]
	for each: Robot in robots:
		if online == "guest":
			break  # el invitado no corre la IA: los bots los mueve el anfitrión
		if (each == robot or spawned[each][2]) and not attract:
			continue
		var info: Array = spawned[each]
		var ai := RobotAI.new(each, samples, _basket_for(each), FieldSpec.observation_zone_center(each.alliance))
		var team: Dictionary = info[0]
		if team.has("ai"):
			ai.configure(team["ai"], HANG_SLOTS[int(info[1])], hash([team["number"], setup.get("label", 0)]))
		for other: Robot in robots:
			if other.alliance != each.alliance:
				ai.opponents.append(other)
			elif other != each:
				ai.partners.append(other)
		ais.append(ai)


## Antes del partido cada equipo de la IA trae su rutina de autónomo; los de una misma alianza
## se ponen de acuerdo si se cruzan. Con el jugador: si su programa pasa por la zona del
## compañero, el compañero propone quién corre su autónomo (se puede cambiar antes de empezar).
func _plan_autos() -> void:
	var label := int(setup.get("label", 0))
	var teams_by_robot := {}
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		for slot in _teams(alliance).size():
			teams_by_robot["%s%d" % ["Red" if alliance == RED else "Blue", slot + 1]] = _teams(alliance)[slot]
	for ai: RobotAI in ais:
		var team: Dictionary = teams_by_robot.get(String(ai.robot.name), {})
		var number := String(team.get("number", ai.robot.team_number))
		var tier := int(team.get("tier", TeamProfile.Tier.GOOD))
		var own: Dictionary = team.get("ai", {}).get("auto", AutoStrategy.routine_for(number, tier))
		_routines[ai] = {"routine": AutoStrategy.for_match(own, hash([number, label, "auto"])), "tier": tier,
			"number": number, "name": String(team.get("name", ""))}
		ai.apply_routine(_routines[ai]["routine"])
	strategy = {"rivals": [], "partner": {}, "conflict": false}
	# Alianzas de dos equipos de la IA: se arreglan solos.
	for alliance: FieldSpec.Alliance in [RED, BLUE]:
		var pair: Array[RobotAI] = []
		for ai: RobotAI in ais:
			if ai.robot.alliance == alliance:
				pair.append(ai)
		if pair.size() == 2:
			_settle_ai_pair(pair, alliance != player_alliance or attract)
	if attract or ais.is_empty() or ais[0].robot.alliance != player_alliance:
		return
	var partner: RobotAI = ais[0]
	var info: Dictionary = _routines[partner]
	strategy["partner"] = info
	if not GameState.ready_to_compete():
		_hud.strategy = strategy
		return
	var start := FieldSpec.mirror(robot.global_position, player_alliance)
	var partner_pos := FieldSpec.mirror(partner.robot.global_position, player_alliance)
	var partner_start := Vector2(partner_pos.x, partner_pos.z)
	var tier := int(info["tier"])
	var plan := AutoStrategy.player_plan(GameState.program, Vector2(start.x, start.z), robot.stats.lift_max_height)
	# Si el programa ya se probó en la práctica con este robot, vale lo que de verdad hizo.
	var measured: Dictionary = GameState.season.measured_plan(GameState.program)
	if not measured.is_empty():
		for key: String in ["points", "specimens", "samples", "clips", "parks", "seconds", "measured"]:
			plan[key] = measured[key]
		var track: Array[Vector3] = []
		track.assign(measured["track"])
		plan["track"] = track
		plan["area"] = AutoStrategy._track_area(track)
	var routine: Dictionary = info["routine"]
	strategy.merge(AutoStrategy.versus_player(routine, partner_start, tier, plan), true)
	strategy["plan"] = plan
	# Opción 1: corre el programa del jugador y el compañero hace lo mejor que no le estorbe.
	var mine: Dictionary = routine.duplicate()
	var change := AutoStrategy.fit_around(mine, partner_start, tier, plan)
	# Opción 2: corre la rutina completa del compañero; nuestro robot se estaciona si eso no le
	# estorba y si no, se queda en su lugar.
	var theirs: Dictionary = routine.duplicate()
	var observation := FieldSpec.observation_zone_center(FieldSpec.Alliance.RED)
	var park_plan := AutoStrategy.player_plan([], Vector2(start.x, start.z))
	park_plan["track"].append(Vector3(observation.x, observation.z,
		Vector2(start.x, start.z).distance_to(Vector2(observation.x, observation.z)) / AutoStrategy.PLAYER_SPEED))
	var stay := not AutoStrategy.find_conflict(park_plan["track"],
		AutoStrategy.partner_track(theirs, partner_start, tier)).is_empty()
	strategy["options"] = {
		"mine": {"routine": mine, "change": change, "total": int(plan["points"]) + AutoStrategy.expected_points(mine)},
		"theirs": {"routine": theirs, "you_stay": stay,
			"total": AutoStrategy.expected_points(theirs) + (0 if stay else AutoStrategy.PARK_POINTS)},
	}
	strategy["recommend"] = "theirs" if strategy["options"]["theirs"]["total"] > strategy["options"]["mine"]["total"] \
		else "mine"
	choose_auto(String(strategy["recommend"]))


func _settle_ai_pair(pair: Array[RobotAI], report: bool) -> void:
	var routines := [_routines[pair[0]]["routine"], _routines[pair[1]]["routine"]]
	var result := AutoStrategy.settle_pair(routines, [_routines[pair[0]]["tier"], _routines[pair[1]]["tier"]])
	if not result.get("conflict", false):
		if report:
			strategy["rivals"].append([_routines[pair[0]], "", _routines[pair[1]]])
		return
	var yielder: RobotAI = pair[int(result["yields"])]
	yielder.apply_routine(routines[int(result["yields"])])
	if report:
		strategy["rivals"].append([_routines[pair[1 - int(result["yields"])]], String(result["change"]),
			_routines[yielder]])


## El jugador elige qué autónomo corre: "mine" (su programa; el compañero hace lo mejor que no
## le estorbe) o "theirs" (la rutina completa del compañero; nuestro robot se estaciona o se
## queda en su lugar). Siempre se puede elegir y hay que confirmar. Solo antes de empezar.
func choose_auto(choice: String) -> void:
	if clock.phase != MatchClock.Phase.PRE_MATCH or not strategy.has("options"):
		return
	if strategy.get("confirmed", false):
		return
	var option: Dictionary = strategy["options"][choice]
	strategy["choice"] = choice
	strategy["partner_routine"] = option["routine"]
	ais[0].apply_routine(option["routine"])
	# Con el programa del jugador, el compañero le cede el paso también en el partido real.
	ais[0].yield_to = robot if choice == "mine" else null
	ais[0].keep_out = _player_path_world() if choice == "mine" else ([] as Array[Vector3])
	_hud_note_program(choice == "mine")


## Recorrido previsto del programa del jugador en coordenadas del campo, con un punto cada
## ~8 cm (x, z, segundo): el compañero no se mete en él.
func _player_path_world() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var track: Array = strategy.get("plan", {}).get("track", [])
	for k in track.size():
		var a: Vector3 = track[k]
		var b: Vector3 = track[mini(k + 1, track.size() - 1)]
		var steps := maxi(1, int(Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) / 0.08))
		for i in steps:
			var p := a.lerp(b, float(i) / steps)
			var world := FieldSpec.mirror(Vector3(p.x, 0, p.y), player_alliance)
			out.append(Vector3(world.x, world.z, p.z))
	return out


## Con programa y compañero, hay que confirmar qué autónomo corre antes de empezar.
func needs_confirmation() -> bool:
	return strategy.has("options") and not strategy.get("confirmed", false)


## Confirma la elección actual (botón "Confirmar" de la junta de estrategia o Enter).
func confirm_auto() -> void:
	if clock.phase != MatchClock.Phase.PRE_MATCH or not strategy.has("options"):
		return
	strategy["confirmed"] = true
	_hud.strategy = strategy


func _hud_note_program(runs_program: bool) -> void:
	_program = AutoProgram.new(robot, GameState.program) if runs_program else null
	_hud.auto_note = "AUTO_NOTE_PROGRAM" if runs_program else "AUTO_NOTE_PARTNER"
	_hud.strategy = strategy


## Canasta a la que va un robot de la IA: la alta si su elevador llega, si no la baja.
func _basket_for(each: Robot) -> ScoringZone:
	var reaches_high := each.stats.lift_max_height >= FieldSpec.HIGH_BASKET_LIP + 0.05
	for zone: ScoringZone in zones["baskets"]:
		if zone.alliance == each.alliance and zone.event == ("high_basket" if reaches_high else "low_basket"):
			return zone
	return _high_basket(each.alliance)


func _high_basket(alliance: FieldSpec.Alliance) -> ScoringZone:
	for zone: ScoringZone in zones["baskets"]:
		if zone.alliance == alliance and zone.event == "high_basket":
			return zone
	return null


func _setup_cameras() -> void:
	_cameras = MatchCameras.new()
	_cameras.driver = _venue.player_driver
	add_child(_cameras)
	_cameras.setup(robot)
