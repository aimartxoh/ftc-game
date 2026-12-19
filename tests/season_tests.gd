extends RefCounted
## Guardado, pausa, aviso de daños, simular partidos y sonido (pedido del usuario, 2026-12-18).

const MATCH_SCENE := "res://scenes/match/match.tscn"
const HUB_SCENE := "res://scenes/season/season_hub.tscn"

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## El equipo del jugador simulado rinde según su robot: el chasis base es débil, el competitivo no.
func test_player_profile_from_robot() -> bool:
	var base := TeamProfile.new()
	base.fit_to_robot(PartsCatalog.BASE_BUILD)
	var strong := TeamProfile.new()
	strong.fit_to_robot(PartsCatalog.COMPETITIVE_BUILD)
	r.check_eq(base.tier, TeamProfile.Tier.WEAK, "con el chasis base, nivel débil")
	r.check(strong.tier >= TeamProfile.Tier.GOOD, "con el robot competitivo, nivel bueno o más")
	r.check(strong.contribution > base.contribution * 2.0, "y aporta mucho más")
	r.check_eq(base.endgame, "park", "sin gancho no asciende")
	return true


## Simular el partido del jugador cuenta igual: avanza la ronda y queda en el historial.
func test_simulate_player_match() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.season
	state.season = SeasonProgress.new()
	state.season.garage.installed = PartsCatalog.COMPETITIVE_BUILD.duplicate()
	var t: Tournament = state.tournament()
	r.check(t != null and t.phase == Tournament.Phase.QUALS, "empieza el regional")
	for i in t.qual_count():
		var result: Dictionary = state.simulate_match()
		r.check(not result.is_empty() and result.get("simulated", false), "partido %d simulado" % (i + 1))
	r.check(t.phase != Tournament.Phase.QUALS, "después de los 4 sigue la selección")
	r.check_eq(t.me().plays, t.qual_count(), "el equipo jugó sus partidos")
	r.check_eq(t.alliance_count(), 6, "6 alianzas en el regional")
	state.season = saved
	state.last_match = {}
	return true


## El respaldo trae todo: equipo, dinero, robot, programa; un archivo cualquiera no se carga.
func test_backup_roundtrip() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.season
	var season := SeasonProgress.new()
	season.team_number = "70707"
	season.garage.money = 1234
	season.garage.installed = PartsCatalog.COMPETITIVE_BUILD.duplicate()
	season.program = [{"op": "wait", "value": 2.0}]
	state.season = season
	var text := SaveBackup.export_text()
	state.season = SeasonProgress.new()
	r.check(SaveBackup.import_text(text), "el respaldo se carga")
	var back: SeasonProgress = state.season
	r.check_eq(back.team_number, "70707", "con el número de equipo")
	r.check_eq(back.garage.money, 1234, "el dinero")
	r.check_eq(back.garage.installed, PartsCatalog.COMPETITIVE_BUILD, "el robot")
	r.check_eq((back.program as Array).size(), 1, "y el programa")
	r.check(not SaveBackup.import_text("hola"), "un archivo cualquiera no")
	state.season = saved
	return true


## El sonido se apaga y se prende en el bus principal.
func test_sound_setting() -> bool:
	var state := r.root.get_node("GameState")
	var bus := AudioServer.get_bus_index("Master")
	state.sound_on = false
	r.check(AudioServer.is_bus_mute(bus), "apagado = bus silenciado")
	state.sound_on = true
	state.volume = 0.5
	r.check(not AudioServer.is_bus_mute(bus), "prendido")
	r.check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.01, "con el volumen elegido")
	state.volume = 0.8
	return true


## Esc abre la pausa: el partido se detiene, se cambia la vista y se ven los controles.
func test_pause_menu() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	match_node.clock.start()
	await r._frames(5)
	var esc := InputEventAction.new()
	esc.action = "pause_menu"
	esc.pressed = true
	Input.parse_input_event(esc)
	await r.process_frame
	await r.process_frame
	var pause: PauseMenu = match_node._pause
	r.check(pause.visible and r.paused, "Esc abre la pausa y detiene el partido")
	var left: float = match_node.clock.time_left
	await r._frames(10)
	r.check_eq(match_node.clock.time_left, left, "el reloj no corre en pausa")
	pause.view_chosen.emit(MatchCameras.View.CHASE)
	r.check_eq(match_node._cameras.view, MatchCameras.View.CHASE, "se elige la vista desde la pausa")
	var text := _all_text(pause)
	r.check(text.contains(tr("ACTION_intake")) and text.contains("Space"), "la tabla dice qué tecla recoge")
	pause.close()
	r.check(not r.paused, "Continuar sigue el partido")
	match_node.queue_free()
	await r._frames(2)
	return true


## Si se rompió algo, la temporada lo avisa en grande y el botón del taller late.
func test_damage_alert_in_hub() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.season
	state.season = SeasonProgress.new()
	state.season.garage.installed = PartsCatalog.COMPETITIVE_BUILD.duplicate()
	state.season.garage.damaged = ["front_claw"]
	var hub: Control = (load(HUB_SCENE) as PackedScene).instantiate()
	r.root.add_child(hub)
	await r._frames(3)
	r.check(_all_text(hub).contains(tr("DAMAGE_ALERT_TITLE")), "aviso de robot dañado")
	r.check(hub.workshop_button != null and hub.workshop_button.visible, "el botón del taller se ve")
	hub.queue_free()
	state.season = saved
	await r._frames(2)
	return true


func _all_text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for child: Node in node.get_children():
		out += _all_text(child)
	return out


## La junta estima con la altura real de la garra: «Subir brazo 50 cm» deja la garra entre las
## dos barras y al bajar cuelga en la baja; «Elevador a barra alta» y bajar cuelga en la alta.
func test_auto_estimate_follows_claw_height() -> bool:
	var low := AutoStrategy.player_plan([{"op": "raise_arm", "value": 50.0}, {"op": "lower_arm", "value": 50.0}],
		Vector2(0.6, 1.55))
	r.check_eq(int(low["points"]), 6, "subir 50 cm y bajar cuelga en la barra baja (6)")
	var high := AutoStrategy.player_plan([{"op": "lift", "value": 3.0}, {"op": "lift", "value": 0.0}],
		Vector2(0.6, 1.55))
	r.check_eq(int(high["points"]), 10, "barra alta y bajar = 10")
	var basket := AutoStrategy.player_plan([{"op": "lift", "value": 3.0}, {"op": "lift", "value": 0.0},
		{"op": "intake"}, {"op": "lift", "value": 2.0}, {"op": "release"}], Vector2(0.6, 1.55), 1.2)
	r.check_eq(int(basket["points"]), 18, "y luego una muestra en la canasta alta (8)")
	return true


## Si el programa ya se probó con este robot, la junta usa lo que pasó en la práctica.
func test_practice_result_beats_estimate() -> bool:
	var season := SeasonProgress.new()
	var program := [{"op": "wait", "value": 1.0}]
	r.check(season.measured_plan(program).is_empty(), "sin práctica no hay dato medido")
	season.practice_result = {"key": SeasonProgress.program_key(program, season.garage.installed), "points": 30}
	r.check_eq(int(season.measured_plan(program).get("points", 0)), 30, "con práctica, los puntos medidos")
	r.check(season.measured_plan([{"op": "wait", "value": 2.0}]).is_empty(), "si cambia el programa ya no vale")
	return true


## En el Mundial cada equipo trae la bandera de su país.
func test_worlds_flags() -> bool:
	var me := TeamProfile.new()
	me.number = "90417"
	me.is_player = true
	me.country = "mx"
	var t := Tournament.create(Tournament.Level.WORLDS, 7, me)
	var missing := t.teams.filter(func(team: TeamProfile) -> bool: return Flags.texture(team.country) == null)
	r.check(missing.is_empty(), "todos los equipos del Mundial tienen bandera")
	r.check_eq(t.me().country, "mx", "el nuestro representa a México")
	var regional := Tournament.create(Tournament.Level.REGIONAL, 7, TeamProfile.new())
	r.check(regional.teams.all(func(team: TeamProfile) -> bool: return team.country.is_empty()), "en el regional no")
	return true


## Revisión del fin de periodo: un espécimen que se cayó de la barra no cuenta.
func test_fallen_specimen_does_not_count() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	match_node.clock.start()
	var robot: Robot = match_node.robot
	var sample: GameSample = robot.held_sample
	r.check(sample != null and sample.is_specimen, "el robot trae su espécimen")
	robot.held_sample = null
	robot._hang(sample, "high_chamber")
	var red: AllianceScore = match_node.scores[FieldSpec.Alliance.RED]
	r.check_eq(red.auto_points, 10, "colgado en la barra alta: 10 en el autónomo")
	match_node.knock_off(sample)
	await r._frames(30)
	r.check_eq(match_node.review_specimens(true), 1, "la revisión ve que se cayó")
	r.check_eq(red.auto_points, 0, "y no cuenta")
	match_node.queue_free()
	await r._frames(2)
	return true


## La garra solo toma una muestra que queda entre sus mandíbulas, no a 15-20 cm.
func test_claw_needs_sample_between_jaws() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	var robot: Robot = match_node.robot
	var claw := robot.claw_position()
	r.check(robot.between_jaws(Vector3(claw.x, 0.02, claw.z)), "justo en la garra: sí")
	var side := robot.global_basis.x * 0.16
	r.check(not robot.between_jaws(Vector3(claw.x, 0.02, claw.z) + side), "a 16 cm de lado: no")
	r.check(not robot.between_jaws(Vector3(claw.x, 0.02, claw.z) - robot.global_basis.z * 0.15),
		"15 cm adelante de la garra: no")
	match_node.queue_free()
	await r._frames(2)
	return true


## En el autónomo, un robot de la IA chocado pierde su rutina, salvo que tenga cámara o sensor de color.
func test_ai_loses_auto_when_bumped() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	match_node.clock.start()
	await r._frames(2)
	var ai: RobotAI = match_node.ais[0]
	ai.profile["build"] = {"drive": "drive_mecanum", "front_claw": "claw_wrist"}
	r.check(ai.on_bumped() and ai.auto_lost, "sin cámara pierde el camino")
	var other: RobotAI = match_node.ais[1]
	other.profile["build"] = {"drive": "drive_mecanum", "top": "camera"}
	r.check(not other.on_bumped() and not other.auto_lost, "con cámara se ubica y sigue")
	var start := ai.robot.global_position
	await r._frames(60)
	r.check(ai.robot.global_position.distance_to(start) < 0.1, "el perdido se queda quieto el resto del autónomo")
	match_node.queue_free()
	await r._frames(2)
	return true


## El espécimen en la garra choca con las barras: subiendo por debajo de la barra alta se detiene;
## solo pasa por una barra al bajar justo encima de ella (y ahí se cuelga).
func test_specimen_cannot_pass_through_bar() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	var robot: Robot = match_node.robot
	r.check(robot.held_sample != null and robot.held_sample.is_specimen, "trae su espécimen")
	robot.lift_height = 0.42  # garra a 0.52 m: entre la barra baja y la alta
	robot._update_lift_nodes()
	var claw := robot.claw_position()
	var target := Vector3(0.0, claw.y, FieldSpec.chamber_z(robot.alliance))
	robot.global_position += target - claw
	robot.freeze = true
	match_node.clock.start()
	match_node.clock._enter(MatchClock.Phase.TELEOP)
	await r._frames(2)
	Input.action_press("lift_up")
	await r._frames(60)
	Input.action_release("lift_up")
	print("    garra al subir: %.3f" % robot.claw_position().y)
	r.check(robot.claw_position().y < FieldSpec.HIGH_CHAMBER_TOP, "subiendo bajo la barra alta, el espécimen la topa")
	r.check(robot.held_sample != null, "y no se cuelga al revés")
	Input.action_press("lift_down")
	await r._frames(90)
	Input.action_release("lift_down")
	print("    garra al bajar: %.3f" % robot.claw_position().y)
	var specimen := robot.last_hung
	r.check(specimen != null and specimen.hung, "al bajar sobre la barra baja se cuelga")
	var low_y := FieldSpec.LOW_CHAMBER_TOP - FieldSpec.SAMPLE_SIZE.y * 0.5
	r.check(specimen != null and absf(specimen.global_position.y - low_y) < 0.01, "en la barra baja")
	match_node.queue_free()
	await r._frames(2)
	return true


## Borrar el programa pide confirmación; la práctica se puede detener antes de los 30 s y una
## práctica detenida no se guarda como medida para la junta.
func test_confirm_and_stop_practice() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.season
	state.season = SeasonProgress.new()
	state.season.garage.installed = PartsCatalog.COMPETITIVE_BUILD.duplicate()
	state.season.program = AutoProgram.EXAMPLE.duplicate(true)
	var screen: Control = (load("res://scenes/workshop/programming_workshop.tscn") as PackedScene).instantiate()
	r.root.add_child(screen)
	await r._frames(3)
	var blocks: int = screen.program.size()
	var dialog := Confirm.ask(screen, "x %d" % blocks, "ok", func() -> void: screen.program.clear())
	r.check_eq(screen.program.size(), blocks, "mientras no confirmas, el programa sigue")
	dialog.canceled.emit()
	r.check_eq(screen.program.size(), blocks, "Cancelar no borra nada")
	screen._run_test()
	r.check(screen.stop_button.visible, "con la práctica corriendo se ve Detener")
	await r._frames(30)
	screen.stop_test()
	r.check(screen._auto_over and not screen.stop_button.visible, "Detener termina la práctica")
	r.check(state.season.practice_result.is_empty(), "y no se guarda como medida")
	screen.queue_free()
	state.season = saved
	await r._frames(2)
	return true


## Un espécimen que la garra tira de la pared cae a la zona y el human player lo vuelve a colgar
## casi de inmediato (ya trae su clip).
func test_human_rehangs_knocked_specimen() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	var sample: GameSample = null
	for each: GameSample in match_node.samples:
		if each.color == FieldSpec.SampleColor.RED and not each.is_specimen:
			sample = each
			break
	sample.make_specimen()
	var hp: HumanPlayer = match_node.human_players
	hp.hang_on_wall(sample, FieldSpec.Alliance.RED, 0)
	match_node.clock.start()
	await r._frames(5)
	sample.on_wall = false  # como en _knock_wall_specimens
	sample.freeze = false
	await r._frames(int(60 * 0.6))
	r.check(not sample.on_wall, "se cayó de la pared")
	await r._frames(int(60 * 2.0))
	r.check(sample.on_wall and sample.is_specimen, "y a los ~2 s el human player ya lo volvió a colgar")
	match_node.queue_free()
	await r._frames(2)
	return true


## Ganar un evento muestra el letrero de campeones (una sola vez); la subcampeona, el de
## subcampeones; quien no llega a la final, ninguno.
func test_champion_banner() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.season
	state.season = SeasonProgress.new()
	state.season.garage.installed = PartsCatalog.COMPETITIVE_BUILD.duplicate()
	var t: Tournament = state.tournament()
	while t.phase == Tournament.Phase.QUALS:
		t.record_qual(t.simulate_match(t.player_match["red"], t.player_match["blue"]))
	var guard := 0
	while t.phase == Tournament.Phase.SELECTION and guard < 40:
		guard += 1
		var step := t.advance_selection()
		if step == "invited":
			t.player_answer(true)
		elif step == "pick":
			for idx: int in t.rankings():
				if idx != t.player and t.can_be_invited(idx) and t.player_pick(idx):
					break
	guard = 0
	while t.phase != Tournament.Phase.DONE and guard < 30:
		guard += 1
		var next := t.next_playoff()
		if next.is_empty():
			break
		t.record_playoff(next["id"], 150, 60)
	r.check_eq(t.player_finish(), "FINISH_WINNER", "ganamos el regional")
	var hub: Control = (load(HUB_SCENE) as PackedScene).instantiate()
	r.root.add_child(hub)
	await r._frames(4)
	var banners := hub.find_children("*", "ChampionScreen", true, false)
	r.check_eq(banners.size(), 1, "sale el letrero de campeones")
	if banners.size() == 1:
		var banner: ChampionScreen = banners[0]
		r.check_eq(banner.title_text, tr("CHAMPION_REGIONAL"), "dice CAMPEONES")
		r.check_eq(banner.teams.size(), 2, "con los dos equipos de la alianza")
		banner.close()
	hub._build()
	await r._frames(4)
	r.check(hub.find_children("*", "ChampionScreen", true, false).is_empty(), "y no se repite")
	t.champion = -99
	t.finalist = t.player_alliance()
	var silver: ChampionScreen = hub.champion_screen(t, "Regional 1")
	r.check(silver != null and silver.kind == "finalist", "subcampeones también tienen su letrero")
	if silver:
		silver.free()
	hub.queue_free()
	state.season = saved
	await r._frames(2)
	return true


## Elegir temporada y repetirla (pedido del usuario, 2026-12-18): el equipo se queda, el programa
## de cada temporada se guarda aparte y al acabar la 1 se puede seguir con la 2 o repetir la 1.
func test_choose_and_restart_season() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.season
	state.season = SeasonProgress.new()
	state.season.team_name = "Prueba"
	state.season.program = [{"type": "drive"}]
	state.season.results = [{"event": "EVENT_REGIONAL"}]
	r.check(state.season.has_progress(), "con resultados hay avance")
	state.reset_season(1)
	r.check_eq(state.season.season, 1, "ahora es la temporada 2")
	r.check_eq(state.season.team_name, "Prueba", "el equipo se queda")
	r.check(state.season.results.is_empty() and not state.season.has_progress(), "empieza de cero")
	r.check(state.season.program.is_empty(), "la temporada 2 tiene su propio programa")
	r.check_eq(state.season.garage.money, PartsCatalog.START_MONEY, "presupuesto inicial")
	state.reset_season(0)
	r.check_eq(state.season.program, [{"type": "drive"}], "al volver, el programa de la 1 sigue ahí")
	state.season.stage = SeasonProgress.Stage.DONE
	state.reset_season()
	r.check(state.season.season == 0 and state.season.stage == SeasonProgress.Stage.REGIONAL, "repetir la 1")
	state.season.stage = SeasonProgress.Stage.DONE
	state.start_next_season()
	r.check_eq(state.season.season, 1, "o seguir con la 2")
	var path := "user://test_season_pick.cfg"
	state.season.save(path)
	var loaded := SeasonProgress.load_or_new(path)
	r.check(loaded.season == 1 and loaded.saved_programs.has("0"), "se guarda la temporada y los programas")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	state.season = saved
	return true
