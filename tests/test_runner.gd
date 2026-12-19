extends SceneTree
## Pruebas headless. Ejecutar con:
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_runner.gd
## --fixed-fps hace que cada frame avance 1/60 s sin esperar al reloj real.
## Sale con código 1 si falla cualquier comprobación.

const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"
const MATCH_SCENE := "res://scenes/match/match.tscn"
const RED := FieldSpec.Alliance.RED

var passed := 0
var failed := 0


func _initialize() -> void:
	# Las pruebas no tocan el progreso guardado del jugador.
	root.get_node("GameState").set("persist", false)
	# Las pruebas del match usan el robot completo (el del inicio de temporada es solo el chasis).
	var season: SeasonProgress = root.get_node("GameState").get("season")
	season.garage = RobotGarage.with_build(PartsCatalog.COMPETITIVE_BUILD)
	var pure_tests: Array[String] = [
		"test_clock", "test_clock_overflow", "test_score", "test_sample_layout",
		"test_season_qualifies_on_rank", "test_season_award_and_elimination", "test_season_save_load",
		"test_double_elimination", "test_alliance_selection", "test_team_tiers",
		"test_garage_money_and_inventory", "test_parts_rules", "test_prize_money", "test_competitive_build_matches_robot",
		"test_unlocks_and_numbers", "test_auto_routines_differ", "test_difficulty_changes_ai",
		"test_ai_teams_build_real_robots", "test_damage_rules", "test_bumpers_protect", "test_repair_in_pit",
		"test_online_setup", "test_clock_follows_host", "test_scores_travel",
		"test_player_profile_from_robot", "test_simulate_player_match", "test_backup_roundtrip", "test_sound_setting",
		"test_auto_estimate_follows_claw_height", "test_practice_result_beats_estimate", "test_worlds_flags",
		"test_decode_points", "test_decode_ramp_and_pattern", "test_decode_base_and_rp", "test_decode_field_layout",
	]
	var extra: Object = load("res://tests/tournament_tests.gd").new(self)
	var engineering: Object = load("res://tests/engineering_tests.gd").new(self)
	var strategy: Object = load("res://tests/strategy_tests.gd").new(self)
	var build: Object = load("res://tests/build_tests.gd").new(self)
	var damage: Object = load("res://tests/damage_tests.gd").new(self)
	var online: Object = load("res://tests/online_tests.gd").new(self)
	var season_suite: Object = load("res://tests/season_tests.gd").new(self)
	var decode: Object = load("res://tests/decode_tests.gd").new(self)
	var suites: Array[Object] = [self, extra, engineering, strategy, build, damage, online, season_suite, decode]
	for test_name: String in pure_tests:
		var target: Object = suites.filter(func(suite: Object) -> bool: return suite.has_method(test_name))[0]
		if target.call(test_name) != true:
			_fail("%s no terminó (¿error en tiempo de ejecución?)" % test_name)
	var physics_tests: Array[String] = [
		"test_sample_scores_in_high_basket", "test_robot_intake_and_release", "test_autonomous_parks",
		"test_ai_robots_score", "test_menu_loads", "test_controls_follow_broadcast_camera",
		"test_example_program_scores", "test_match_needs_program", "test_specimen_hangs",
		"test_human_player_clips", "test_match_runs_player_program", "test_season_hub_loads", "test_people_animated",
		"test_match_audio_cues", "test_teleop_hang_and_wall_grab",
		"test_samples_stay_still_at_start", "test_example_survives_editor",
		"test_arm_cannot_pass_through_basket", "test_lift_stages_stay_joined", "test_arm_extension",
		"test_ai_keeps_playing_whole_match", "test_winner_announced",
		"test_sample_touching_observation_wall_becomes_clip",
		"test_clip_after_two_seconds_in_zone", "test_practice_field_makes_clips",
		"test_hook_hang_with_keys", "test_ai_ascends", "test_controllers_picked_up", "test_fouls",
		"test_player_on_blue_alliance", "test_rebind_controls", "test_event_screen_phases",
		"test_base_robot_limits", "test_claw_on_back",
		"test_arm_moves_sides", "test_engineering_screen", "test_old_save_opens_workshop",
		"test_mechanisms_hit_structure", "test_partner_agrees_on_auto", "test_crowd_after_match",
		"test_partner_parking_blocks_clips", "test_crowd_during_match",
		"test_partner_respects_player_auto_on_field",
		"test_strafe_needs_mecanum", "test_blocks_follow_parts", "test_practice_stops_at_30_seconds",
		"test_workshop_moves_and_tips", "test_foul_flag_and_damage_in_match",
		"test_pause_menu", "test_damage_alert_in_hub", "test_fallen_specimen_does_not_count",
		"test_claw_needs_sample_between_jaws", "test_ai_loses_auto_when_bumped",
		"test_specimen_cannot_pass_through_bar", "test_confirm_and_stop_practice",
		"test_human_rehangs_knocked_specimen", "test_champion_banner", "test_choose_and_restart_season",
		"test_artifact_bounces", "test_shot_reaches_goal", "test_robot_knocks_artifact",
		"test_blocks_run_together",
	]
	for test_name: String in physics_tests:
		var target: Object = suites.filter(func(suite: Object) -> bool: return suite.has_method(test_name))[0]
		var before := passed + failed
		var result: Variant = await target.call(test_name)
		print("  %s: %d comprobaciones" % [test_name, passed + failed - before])
		if result != true:
			_fail("%s no terminó (¿error en tiempo de ejecución?)" % test_name)
	print("Resultados: %d bien, %d mal" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		_fail(label)


func check_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		_fail("%s: se esperaba %s y salió %s" % [label, expected, actual])


func _fail(message: String) -> void:
	failed += 1
	push_error("FALLA " + message)


func test_clock() -> bool:
	var clock := MatchClock.new()
	check_eq(clock.phase, MatchClock.Phase.PRE_MATCH, "el reloj empieza en espera")
	clock.tick(5.0)
	check_eq(clock.phase, MatchClock.Phase.PRE_MATCH, "sin start() no corre")
	clock.start()
	check_eq(clock.time_left, 30.0, "autónomo de 30 s")
	clock.tick(30.0)
	check_eq(clock.phase, MatchClock.Phase.TRANSITION, "tras el autónomo viene la transición")
	check_eq(clock.time_left, 8.0, "transición de 8 s")
	check(not clock.driver_controls_enabled(), "en la transición no hay control")
	clock.tick(8.0)
	check_eq(clock.phase, MatchClock.Phase.TELEOP, "después, el manual")
	check_eq(clock.time_left, 120.0, "manual de 2:00")
	check(clock.driver_controls_enabled(), "en el manual hay control")
	clock.tick(90.0)
	check(clock.is_endgame(), "los últimos 30 s son el final")
	clock.tick(30.0)
	check_eq(clock.phase, MatchClock.Phase.ENDED, "el match termina")
	return true


func test_clock_overflow() -> bool:
	var clock := MatchClock.new()
	clock.start()
	clock.tick(31.0)
	check_eq(clock.phase, MatchClock.Phase.TRANSITION, "un tick largo pasa de fase")
	check(is_equal_approx(clock.time_left, 7.0), "el sobrante se descuenta de la fase siguiente")
	return true


func test_score() -> bool:
	var score := AllianceScore.new()
	check_eq(score.add("high_basket", true), 8, "canasta alta = 8")
	check_eq(score.add("low_basket", false), 4, "canasta baja = 4")
	check_eq(score.add("high_chamber", false), 10, "cámara alta = 10")
	check_eq(score.add("ascent_3", false), 30, "ascenso nivel 3 = 30")
	score.add_opponent_fouls(1, 1)
	check_eq(score.foul_points, 20, "falta menor 5 + mayor 15")
	check_eq(score.auto_points, 8, "puntos de autónomo")
	check_eq(score.teleop_points, 44, "puntos de manual")
	check_eq(score.total(), 72, "total")
	return true


func test_sample_layout() -> bool:
	var layout := FieldBuilder.sample_layout()
	check_eq(layout.size(), 80, "80 muestras")
	var counts := {FieldSpec.SampleColor.YELLOW: 0, FieldSpec.SampleColor.RED: 0, FieldSpec.SampleColor.BLUE: 0}
	var inside := true
	for entry: Array in layout:
		counts[entry[0]] += 1
		var pos: Vector3 = entry[1]
		if absf(pos.x) > FieldSpec.HALF or absf(pos.z) > FieldSpec.HALF:
			inside = false
	check_eq(counts[FieldSpec.SampleColor.YELLOW], 40, "40 amarillas")
	check_eq(counts[FieldSpec.SampleColor.RED], 20, "20 rojas")
	check_eq(counts[FieldSpec.SampleColor.BLUE], 20, "20 azules")
	check(inside, "todas dentro del campo")
	return true


func _load_match() -> Node3D:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	root.add_child(match_node)
	await _frames(3)
	return match_node


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _basket(match_node: Node3D, event: String) -> ScoringZone:
	for zone: ScoringZone in match_node.zones["baskets"]:
		if zone.event == event and zone.alliance == RED:
			return zone
	return null


func test_sample_scores_in_high_basket() -> bool:
	var match_node := await _load_match()
	match_node.clock.start()
	var basket := _basket(match_node, "high_basket")
	var sample: GameSample = match_node.samples[0]
	sample.global_position = basket.global_position + Vector3(0, 0.15, 0)
	sample.rotation = Vector3.ZERO
	await _frames(90)
	var score: AllianceScore = match_node.scores[RED]
	check_eq(score.counts.get("high_basket", 0), 1, "la muestra cuenta en la canasta alta")
	check_eq(score.auto_points, 8, "8 puntos en autónomo")
	match_node.queue_free()
	await _frames(2)
	return true


func test_robot_intake_and_release() -> bool:
	var match_node := await _load_match()
	var robot: Robot = match_node.robot
	check(robot.held_sample != null and robot.held_sample.is_specimen, "el robot del jugador empieza con un espécimen")
	var basket := _basket(match_node, "high_basket")
	robot.global_position = Vector3(basket.global_position.x, 0.0, basket.global_position.z + robot.stats.intake_reach)
	await _frames(5)
	robot.release()
	robot.held_sample = null
	await _frames(5)
	var claw := robot.claw_position()
	var sample: GameSample = match_node.samples[1]
	sample.global_position = Vector3(claw.x, FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002, claw.z)
	sample.rotation = Vector3.ZERO
	sample.linear_velocity = Vector3.ZERO
	await _frames(10)
	check(robot.try_intake(), "el robot recoge la muestra que tiene delante")
	check(not robot.try_intake(), "no puede sujetar 2 muestras (G410)")
	robot.lift_height = robot.stats.lift_max_height
	await _frames(5)
	check(robot.claw_position().y > FieldSpec.HIGH_BASKET_LIP, "la garra sube por encima de la canasta alta")
	match_node.clock.start()
	robot.release()
	await _frames(90)
	var score: AllianceScore = match_node.scores[RED]
	check_eq(score.counts.get("high_basket", 0), 1, "la muestra soltada entra en la canasta alta")
	match_node.queue_free()
	await _frames(2)
	return true


func test_autonomous_parks() -> bool:
	var match_node := await _load_match()
	match_node.clock.start()
	await _frames(int(MatchClock.AUTO_SECONDS * 60.0) + 10)
	check_eq(match_node.clock.phase, MatchClock.Phase.TRANSITION, "el autónomo terminó")
	# Cada equipo de la IA cuya rutina incluye estacionarse lo logra (3 puntos cada uno).
	var expected := [0, 0]
	var planned := 0
	for ai: RobotAI in match_node.ais:
		planned += 1 if ai.auto_park else 0
		# Un autónomo chocado pierde su camino (y ya no se estaciona).
		if ai.auto_park and not ai.auto_lost:
			expected[ai.robot.alliance] += 1
	print("  autónomos chocados: %d" % match_node.ais.filter(func(ai: RobotAI) -> bool: return ai.auto_lost).size())
	check(planned >= 1, "algún autónomo de la IA incluye estacionarse")
	for a: int in [0, 1]:
		var score: AllianceScore = match_node.scores[a]
		check(score.counts.get("park", 0) >= expected[a], "los que planean estacionarse lo logran")
	match_node.queue_free()
	await _frames(2)
	return true


func test_ai_robots_score() -> bool:
	var match_node := await _load_match()
	match_node.clock.start()
	await _frames(60 * 60)
	var blue: AllianceScore = match_node.scores[FieldSpec.Alliance.BLUE]
	print("IA azul tras 60 s: %d puntos, %s" % [blue.total(), blue.counts])
	check(blue.total() > 0, "los robots de la IA suman puntos en 60 s")
	match_node.queue_free()
	await _frames(2)
	return true


func test_menu_loads() -> bool:
	var menu: Node = (load("res://scenes/menu/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames(30)
	check(menu.start_button != null and not menu.start_button.disabled, "el menú tiene el botón de empezar competencia")
	menu.queue_free()
	root.get_node("GameState").set("attract_mode", false)
	await _frames(2)
	return true


func test_controls_follow_broadcast_camera() -> bool:
	var match_node := await _load_match()
	await _frames(2)
	match_node._align_controls_to_camera()
	var robot: Robot = match_node.robot
	check(robot.driver_forward.is_equal_approx(Vector3(-1, 0, 0)), "W aleja el robot de la cámara de transmisión")
	check(robot.driver_right.is_equal_approx(Vector3(0, 0, -1)), "D lo mueve a la derecha de la pantalla")
	var turn_keys: Array[Key] = []
	for event: InputEvent in InputMap.action_get_events("turn_left") + InputMap.action_get_events("turn_right"):
		if event is InputEventKey:
			turn_keys.append((event as InputEventKey).physical_keycode)
	check(turn_keys == [KEY_LEFT, KEY_RIGHT], "girar con las flechas izquierda y derecha")
	check_eq(match_node._cameras.cameras.size(), 5, "5 cámaras: transmisión, persecución, driver, robot y general")
	match_node.queue_free()
	await _frames(2)
	return true


func test_example_program_scores() -> bool:
	var workshop: Control = (load(PROGRAMMING_SCENE) as PackedScene).instantiate()
	root.add_child(workshop)
	await _frames(5)
	workshop.program = AutoProgram.EXAMPLE.duplicate(true)
	workshop._run_test()
	await _frames(60 * 30 + 30)
	var points: int = workshop._score.total()
	print("Programa de ejemplo en el campo de práctica: %d puntos" % points)
	check(points >= 8, "el programa de ejemplo mete la muestra en la canasta alta")
	workshop.queue_free()
	await _frames(2)
	return true


func test_match_needs_program() -> bool:
	var state := root.get_node("GameState")
	state.set("program", [])
	check(not state.ready_to_compete(), "sin autónomo no se puede competir")
	var workshop: Control = (load(PROGRAMMING_SCENE) as PackedScene).instantiate()
	root.add_child(workshop)
	await _frames(3)
	check(workshop.go_button.disabled, "con el programa vacío el botón del match está desactivado")
	workshop.go_to_match()
	check(state.get("program").is_empty(), "ir al match sin bloques no hace nada")
	workshop.program = AutoProgram.EXAMPLE.duplicate(true)
	workshop._rebuild_list()
	check(not workshop.go_button.disabled, "con bloques ya se puede ir al match")
	workshop.queue_free()
	await _frames(2)
	return true


func test_match_runs_player_program() -> bool:
	var state := root.get_node("GameState")
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var match_node := await _load_match()
	# Si se cruza con su compañero, el acuerdo puede dejar correr el del compañero; eligiendo el
	# suyo (tecla 1 en la junta de estrategia) corre el programa del jugador.
	match_node.choose_auto("mine")
	check(match_node._program != null, "el autónomo del match corre el programa del jugador")
	state.set("program", [])
	match_node.queue_free()
	await _frames(2)
	return true


func test_specimen_hangs() -> bool:
	var match_node := await _load_match()
	var robot: Robot = match_node.robot
	var chamber_z := FieldSpec.chamber_z(RED)
	robot.global_position = Vector3(0.1, 0.0, chamber_z + robot.stats.intake_reach)
	robot.lift_height = FieldSpec.HIGH_CHAMBER_TOP + 0.04 - Robot.CLAW_BASE_HEIGHT
	await _frames(3)
	var specimen := robot.held_sample
	robot.release()
	robot.preload_sample(specimen)
	check(not specimen.hung, "soltar con F no cuelga el espécimen")
	# Si el clip queda a 6 cm de la barra (sin tocarla), bajar el brazo no lo cuelga.
	robot.global_position.z += 0.06
	await _frames(2)
	for i in 12:
		robot.lift_height -= 0.01
		await _frames(1)
	check(not specimen.hung, "sin tocar la barra, bajar el brazo no cuelga el espécimen")
	robot.global_position.z -= 0.06
	robot.lift_height = FieldSpec.HIGH_CHAMBER_TOP + 0.04 - Robot.CLAW_BASE_HEIGHT
	await _frames(3)
	# Bajar el brazo: al tocar la barra alta, se cuelga.
	for i in 12:
		robot.lift_height -= 0.01
		await _frames(1)
	check(specimen.hung and robot.held_sample == null, "al bajar el brazo sobre la barra, el espécimen se cuelga")
	check_eq((match_node.scores[RED] as AllianceScore).total(), 10, "espécimen en barra alta: 10 puntos")
	robot.lift_height = 0.0
	match_node.queue_free()
	await _frames(2)
	return true


func test_human_player_clips() -> bool:
	var match_node := await _load_match()
	var sample: GameSample = null
	for each: GameSample in match_node.samples:
		if each.color == FieldSpec.SampleColor.RED and not each.is_specimen:
			sample = each
			break
	var center := FieldSpec.observation_zone_center(RED)
	sample.global_position = Vector3(center.x + 0.3, FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002, center.z)
	sample.linear_velocity = Vector3.ZERO
	match_node.clock.start()
	await _frames(int(60 * (FieldSpec.SPECIMEN_CLIP_SECONDS + 0.2)))
	var person: Person = match_node._venue.human_players[RED]
	check(person.busy and sample.held, "se ve al human player recoger la muestra")
	await _frames(int(60 * (HumanPlayer.PLACE_TO + 0.3)))
	check(sample.is_specimen and sample.on_wall, "el human player hace espécimen la muestra roja y la cuelga en la pared")
	check(not person.busy, "y vuelve a su lugar")
	# Tomarlo: robot mirando a la pared (+Z), garra quieta tocando el clip, y recoger.
	var robot: Robot = match_node.robot
	robot.release()
	robot.rotation.y = PI
	robot.lift_height = sample.global_position.y - Robot.CLAW_BASE_HEIGHT
	robot.global_position = Vector3(sample.global_position.x, 0.0, sample.global_position.z - robot.stats.intake_reach)
	robot.linear_velocity = Vector3.ZERO
	await _frames(2)
	robot.lift_height += sample.global_position.y - robot.claw_position().y
	await _frames(1)
	check(robot.try_intake() and robot.held_sample == sample, "con la garra en el clip, recoger toma el espécimen")
	# Otro espécimen chocado con la garra a toda velocidad se cae.
	var other: GameSample = null
	for each: GameSample in match_node.samples:
		if each.color == FieldSpec.SampleColor.RED and not each.is_specimen and each != sample:
			other = each
			break
	match_node.hang_on_wall(other, RED, 3)
	robot.global_position = Vector3(other.global_position.x, 0.0, other.global_position.z - robot.stats.intake_reach)
	robot.linear_velocity = Vector3(0, 0, 1.2)
	await _frames(1)
	check(not other.on_wall, "si la garra lo choca rápido, el espécimen se cae de la pared")
	match_node.queue_free()
	await _frames(2)
	return true


func test_season_hub_loads() -> bool:
	var hub: Control = (load("res://scenes/season/season_hub.tscn") as PackedScene).instantiate()
	root.add_child(hub)
	await _frames(3)
	check(hub.next_button != null and not hub.next_button.disabled, "la pantalla del evento deja ir a jugar")
	check_eq(hub.next_button.text, "BTN_GO_ENGINEERING", "el evento empieza en el taller de ingeniería")
	hub.queue_free()
	await _frames(2)
	return true


func test_people_animated() -> bool:
	var match_node := await _load_match()
	var people: Array[Person] = match_node._venue.people
	var roles := {}
	var drivers_with_pad := 0
	for person: Person in people:
		roles[Person.Role.DRIVER if person.role == Person.Role.DRIVER_WAITING else person.role] = true
		if person.role == Person.Role.DRIVER_WAITING and person._controller != null:
			drivers_with_pad += 1
		if not person.player.is_playing():
			_fail("una persona no tiene animación")
			break
	check_eq(people.size(), 18, "8 drivers, 4 coaches, 2 human players y 4 árbitros")
	check_eq(roles.size(), 4, "driver, coach, human player y árbitro (sin público)")
	check_eq(drivers_with_pad, 8, "los 8 drivers tienen control")
	check_eq(people[0].player.get_animation_list().size(), 13, "cada modelo trae 13 clips")
	match_node.queue_free()
	await _frames(2)
	return true


func test_match_audio_cues() -> bool:
	var clock := MatchClock.new()
	var audio := MatchAudio.new()
	audio.clock = clock
	audio.muted = true
	root.add_child(audio)
	clock.start()
	var step := 1.0 / 60.0
	while clock.phase != MatchClock.Phase.ENDED:
		clock.tick(step)
		await physics_frame
	# Los del público (murmullo, festejos, porras) suenan entre medio; aquí solo cuentan los del reloj.
	var heard: Array[String] = []
	# Público, silbatazos y choques dependen de lo que pase en el campo: no cuentan para el orden.
	heard.assign(audio.cues.filter(func(cue: String) -> bool:
		return not (cue.begins_with("crowd_") or cue.begins_with("ref_") or cue.begins_with("robot_"))))
	var expected: Array[String] = [
		"match_start_charge.ogg", "auto_end_buzzers.ogg", "announcer.ogg", "teleop_start_bells.ogg",
		"endgame_whistle.ogg", "match_end_buzzer.ogg",
	]
	check(heard == expected, "los sonidos del match suenan en orden: %s" % [heard])
	var stopped := MatchClock.new()
	stopped.start()
	stopped.tick(5.0)
	check(stopped.stop() and stopped.phase == MatchClock.Phase.STOPPED, "el match se puede detener")
	stopped.tick(10.0)
	check(not stopped.driver_controls_enabled() and not stopped.stop(), "detenido no avanza ni se vuelve a detener")
	audio.queue_free()
	await _frames(2)
	return true


## Como lo haría un jugador, solo con las acciones de entrada (sin mover el robot a mano):
## colgar el espécimen precargado en la barra alta y luego tomar uno de la pared.
func test_teleop_hang_and_wall_grab() -> bool:
	var match_node := await _load_match()
	var robot: Robot = match_node.robot
	match_node.clock.start()
	match_node.clock._enter(MatchClock.Phase.TELEOP)
	match_node._cameras.set_view(MatchCameras.View.CHASE)
	var chamber_z := FieldSpec.chamber_z(RED)
	# 1) A la izquierda hasta quedar frente al chamber, brazo arriba de la barra alta.
	await _hold_until("move_left", func() -> bool: return robot.global_position.x < 0.15, 3.0)
	await _hold_until("lift_up", func() -> bool: return robot.claw_position().y > FieldSpec.HIGH_CHAMBER_TOP + 0.05, 3.0)
	# 2) Adelante hasta tocar la barra.
	await _hold_until("move_forward", func() -> bool: return robot.claw_position().z < chamber_z + 0.04, 4.0)
	await _frames(20)
	var specimen := robot.held_sample
	# 3) Bajar el brazo: se cuelga al tocar.
	await _hold_until("lift_down", func() -> bool: return specimen.hung, 2.0)
	check(specimen.hung, "en el periodo manual, bajar el brazo sobre la barra cuelga el espécimen")
	check_eq((match_node.scores[RED] as AllianceScore).teleop_points, 10, "10 puntos en el periodo manual")
	# 4) Un espécimen en la pared: dar la vuelta, ir enfrente, poner la garra a su altura,
	# acercarse despacio y pulsar recoger.
	var wall: GameSample = null
	for each: GameSample in match_node.samples:
		if each.color == FieldSpec.SampleColor.RED and not each.is_specimen:
			wall = each
			break
	wall.make_specimen()
	match_node.hang_on_wall(wall, RED, 2)
	await _hold_until("move_back", func() -> bool: return robot.global_position.z > 1.0, 3.0)
	await _hold_until("turn_right", func() -> bool: return absf(wrapf(robot.rotation.y - PI, -PI, PI)) < 0.2, 4.0)
	await _hold_until("turn_right", func() -> bool: return absf(wrapf(robot.rotation.y - PI, -PI, PI)) < 0.02, 4.0, 0.15)
	await _frames(20)
	# Con la cámara de persecución, W es "hacia donde mira el robot" (ahora +Z) y D es su derecha.
	var side := "move_left" if wall.global_position.x > robot.claw_position().x else "move_right"
	await _hold_until(side, func() -> bool: return absf(wall.global_position.x - robot.claw_position().x) < 0.03, 4.0)
	var target_y := wall.global_position.y
	var lift_action := "lift_up" if robot.claw_position().y < target_y else "lift_down"
	await _hold_until(lift_action, func() -> bool: return absf(robot.claw_position().y - target_y) < 0.02, 3.0)
	await _hold_until(
		"move_forward", func() -> bool: return wall.global_position.z - robot.claw_position().z < 0.04, 6.0, 0.3
	)
	await _frames(20)
	# Ya en el muro: corregir de lado, despacio, hasta quedar justo enfrente.
	side = "move_left" if wall.global_position.x > robot.claw_position().x else "move_right"
	await _hold_until(side, func() -> bool: return absf(wall.global_position.x - robot.claw_position().x) < 0.03, 3.0, 0.2)
	await _frames(20)
	check(wall.on_wall, "acercarse despacio no tira el espécimen de la pared")
	check_eq(robot.hint_key(), "HINT_GRAB", "el HUD avisa que ya se puede tomar")
	var press := InputEventAction.new()
	press.action = "intake"
	press.pressed = true
	match_node._unhandled_input(press)
	check(robot.held_sample == wall, "con Espacio el robot toma el espécimen de la pared")
	match_node.queue_free()
	await _frames(2)
	return true


func _hold_until(action: String, done: Callable, timeout: float, strength := 1.0) -> void:
	Input.action_press(action, strength)
	var frames := 0
	while not done.call() and frames < int(timeout * 60.0):
		await physics_frame
		frames += 1
	Input.action_release(action)


## Al abrir el campo de práctica o el match, ninguna muestra debe salir volando
## (pasaba cuando el espécimen precargado nacía en el centro y se teletransportaba a la garra).
func test_samples_stay_still_at_start() -> bool:
	for path: String in [PROGRAMMING_SCENE, MATCH_SCENE]:
		var node: Node = (load(path) as PackedScene).instantiate()
		root.add_child(node)
		await physics_frame
		var start := {}
		for sample: GameSample in node.find_children("*", "GameSample", true, false):
			start[sample] = sample.global_position
		await _frames(90)
		var moved := 0
		for sample: GameSample in start:
			if not sample.held and sample.global_position.distance_to(start[sample]) > 0.03:
				moved += 1
		check_eq(moved, 0, "ninguna muestra se mueve sola al abrir %s" % path.get_file())
		node.queue_free()
		await _frames(2)
	return true


## El ejemplo cargado en el editor de bloques conserva sus valores (antes los SpinBox de 5 en 5
## redondeaban 71 a 70 y 73 a 75) y sigue haciendo los mismos puntos.
func test_example_survives_editor() -> bool:
	var workshop: Control = (load(PROGRAMMING_SCENE) as PackedScene).instantiate()
	root.add_child(workshop)
	await _frames(3)
	workshop.program = AutoProgram.EXAMPLE.duplicate(true)
	workshop._rebuild_list()
	await _frames(3)
	check(workshop.program == AutoProgram.EXAMPLE, "el editor no cambia los valores del ejemplo")
	workshop.queue_free()
	await _frames(2)
	return true



## El brazo no atraviesa las canastas: ni subiendo desde abajo ni avanzando de lado
## (el robot azul de la IA subía la garra a través del fondo de la canasta).
func test_arm_cannot_pass_through_basket() -> bool:
	var basket: Array = FieldSpec.baskets(RED)[1]  # canasta alta roja
	var center: Vector3 = basket[1]
	var bottom := center.y - FieldSpec.BASKET_DEPTH * 0.5
	var robot := Robot.new()
	robot.freeze = true
	robot.position = Vector3(center.x, 0, center.z + robot.stats.intake_reach)
	root.add_child(robot)
	await physics_frame
	robot.lift_input = 1.0
	await _frames(120)
	check(robot.claw_position().y + 0.06 < bottom, "la garra se detiene bajo el fondo de la canasta")
	check(robot.lift_height < robot.stats.lift_max_height - 0.1, "el elevador no llega arriba por dentro")
	# Arriba y delante de la canasta, a su altura: avanzar hacia ella no se permite.
	robot.lift_input = 0.0
	robot.lift_height = bottom + 0.05 - Robot.CLAW_BASE_HEIGHT
	var xform := Transform3D(Basis.IDENTITY, Vector3(center.x, 0, center.z + robot.stats.intake_reach + 0.15))
	var motion: Vector3 = robot._arm_stops_at_baskets(xform, Vector3(0, -1.0, 0), 1.0 / 60.0)
	check(motion.y > -0.01, "el robot no avanza con la garra contra la canasta")
	motion = robot._arm_stops_at_baskets(xform, Vector3(0, 1.0, 0), 1.0 / 60.0)
	check(motion.y > 0.5, "sí puede alejarse")
	# Por encima del borde, en cambio, sí pasa sobre la canasta.
	robot.lift_height = robot.stats.lift_max_height
	motion = robot._arm_stops_at_baskets(xform, Vector3(0, -1.0, 0), 1.0 / 60.0)
	check(motion.y < -0.5, "con la garra sobre el borde sí avanza sobre la canasta")
	robot.queue_free()
	await _frames(2)
	return true


## Las piezas del elevador no se separan: con el brazo arriba del todo siguen encimadas.
func test_lift_stages_stay_joined() -> bool:
	for stats: RobotStats in [RobotStats.new(), PartsCatalog.stats_for(PartsCatalog.COMPETITIVE_BUILD),
			PartsCatalog.stats_for({"drive": "drive_traction", "front_lift": "lift_2"})]:
		var top := Robot.CLAW_BASE_HEIGHT + stats.lift_max_height
		check(RobotVisual.stage_overlap(stats, top) > 0.05,
			"%d etapas: al máximo las piezas se enciman más de 5 cm" % stats.lift_stages)
		check(RobotVisual.stage_overlap(stats, Robot.CLAW_BASE_HEIGHT) >= stats.stage_length - 0.001, "abajo están juntas")
	return true


## La corredera horizontal: E estira la garra hasta 30 cm y Q la recoge; desde fuera del
## sumergible el brazo estirado llega a una muestra de adentro.
func test_arm_extension() -> bool:
	var robot := Robot.new()
	robot.freeze = true
	root.add_child(robot)
	await physics_frame
	var start_claw := robot.claw_position()
	robot.extension_input = 1.0
	await _frames(40)
	var reach := robot.claw_position().distance_to(start_claw)
	check(absf(reach - robot.stats.extension_max) < 0.01, "la garra avanza %.2f m al estirar" % reach)
	robot.extension_input = -1.0
	await _frames(40)
	check(robot.extension == 0.0, "Q la recoge")
	robot.queue_free()
	# Con el teclado en el periodo manual: E estira.
	check(InputMap.has_action("extend_arm") and InputMap.has_action("retract_arm"), "hay teclas para estirar y recoger")
	var match_node := await _load_match()
	var ai: RobotAI = match_node.ais[1]
	var inside := Vector3(0.0, 0.02, 0.0)
	check(ai._reachable(inside), "la IA alcanza el centro del sumergible estirando el brazo")
	var plan: Array = ai._grab_plan(inside)
	var stand: Vector3 = plan[0]
	check(absf(stand.x) > FieldSpec.SUBMERSIBLE_ZONE.x * 0.5 + 0.2, "se queda fuera de la barrera")
	check(plan[1] > 0.0 and plan[1] <= RobotStats.new().extension_max, "y estira el brazo")
	match_node.queue_free()
	await _frames(2)
	return true


## Pasado 1:30 los robots de la IA seguían quietos hasta el final (rodear el sumergible los
## dejaba en un punto sin salida y luego se quedaban sin muestras a su alcance). Ahora deben
## seguir moviéndose y anotando en la segunda mitad del periodo manual, sin salir del campo.
func test_ai_keeps_playing_whole_match() -> bool:
	var state := root.get_node("GameState")
	var previous: Array = state.get("program")
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var match_node := await _load_match()
	match_node._audio.muted = true  # si no, el silbato de los 20 s sigue sonando al salir
	var clock: MatchClock = match_node.clock
	clock.start()
	while clock.phase != MatchClock.Phase.TELEOP or clock.time_left > 70.0:
		await physics_frame
	var start_points := {}
	var travelled := {}
	var last := {}
	for ai: RobotAI in match_node.ais:
		travelled[ai] = 0.0
		last[ai] = ai.robot.global_position
	for alliance: FieldSpec.Alliance in [RED, FieldSpec.Alliance.BLUE]:
		start_points[alliance] = (match_node.scores[alliance] as AllianceScore).total()
	var outside := 0
	while clock.time_left > 20.0:
		await physics_frame
		for ai: RobotAI in match_node.ais:
			var p := ai.robot.global_position
			travelled[ai] += p.distance_to(last[ai])
			last[ai] = p
			if p.y < -0.05 or absf(p.x) > FieldSpec.HALF or absf(p.z) > FieldSpec.HALF:
				outside += 1
	for ai: RobotAI in match_node.ais:
		check(travelled[ai] > 3.0, "%s se mueve entre 1:10 y 0:20 (%.1f m)" % [ai.robot.name, travelled[ai]])
	var blue := (match_node.scores[FieldSpec.Alliance.BLUE] as AllianceScore).total()
	check(blue > start_points[FieldSpec.Alliance.BLUE], "la alianza azul sigue anotando en ese tramo")
	check_eq(outside, 0, "ningún robot sale del campo ni se hunde")
	state.set("program", previous)
	match_node.queue_free()
	await _frames(2)
	return true


## Al terminar el match se anuncia al ganador a pantalla completa con el público festejando.
func test_winner_announced() -> bool:
	var match_node := await _load_match()
	match_node._audio.muted = true
	var clock: MatchClock = match_node.clock
	clock.start()
	clock._enter(MatchClock.Phase.TELEOP)
	clock.time_left = 0.5
	(match_node.scores[FieldSpec.Alliance.BLUE] as AllianceScore).add("high_basket", false)
	# Una falta mayor de la azul: la roja recibe 15 y gana 15 a 8 aunque en el campo perdió.
	var foul := {"rule": "G404", "kind": FoulReferee.Kind.MAJOR, "alliance": FieldSpec.Alliance.BLUE, "time": 0.0}
	match_node.referee.fouls.append(foul)
	while clock.phase != MatchClock.Phase.ENDED:
		await physics_frame
	var winner: WinnerScreen = match_node._hud.winner
	check(not winner.visible, "durante el zumbido final todavía no se anuncia")
	await _frames(int((match_node.WINNER_DELAY + 0.5) * 60.0))
	check(winner.visible and winner.step == "points", "primero los puntos del campo")
	var screen := root.get_visible_rect().size
	check(winner.size.x >= screen.x - 1.0 and winner.size.y >= screen.y - 1.0, "ocupa toda la pantalla")
	await _frames(int(WinnerScreen.POINTS_SECONDS * 60.0))
	check_eq(winner.step, "wins", "luego el ganador")
	check_eq(winner.headline, "RED ALLIANCE WINS", "gana la roja por la falta de la azul")
	check_eq(match_node._audio.last_cue, "crowd_cheer.ogg", "suena el público festejando")
	await _frames(int(WinnerScreen.WINS_SECONDS * 60.0) + 10)
	check_eq(winner.step, "final", "y al final el marcador real con faltas")
	check_eq((match_node.scores[RED] as AllianceScore).total(), 15, "la roja recibe 15 por la falta mayor")
	check(ResourceLoader.exists("res://assets/audio/crowd_cheer.ogg"), "el audio del público existe")
	for event: String in AllianceScore.POINTS:
		check(tr("EVENT_" + event) != "EVENT_" + event, "hay texto para %s" % event)
	winner.show_result(40, 40)
	check_eq(winner.headline, "IT'S A TIE", "empate")
	match_node.queue_free()
	await _frames(2)
	return true


## Una muestra roja con el centro dentro del cuadrado de la zona de observación se vuelve clip
## a los 2 s (no antes); fuera del cuadrado, no. También durante el autónomo.
func test_clip_after_two_seconds_in_zone() -> bool:
	check_eq(FieldSpec.SPECIMEN_CLIP_SECONDS, 2.0, "el human player tarda 2 s")
	var match_node := await _load_match()
	match_node._audio.muted = true
	var center := FieldSpec.observation_zone_center(RED)
	var reds: Array[GameSample] = []
	for each: GameSample in match_node.samples:
		if each.color == FieldSpec.SampleColor.RED and not each.is_specimen and not each.held:
			reds.append(each)
	var y := FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002
	# Cerca de la esquina del cuadrado (dentro) y justo fuera de su borde hacia el campo.
	var inside := reds[0]
	inside.global_position = Vector3(center.x - FieldSpec.OBSERVATION_ZONE.x * 0.5 + 0.06, y, center.z - 0.1)
	var outside := reds[1]
	outside.global_position = Vector3(center.x, y, center.z - FieldSpec.OBSERVATION_ZONE.y * 0.5 - 0.08)
	match_node.clock.start()
	check(match_node.clock.phase == MatchClock.Phase.AUTO, "en el autónomo")
	await _frames(int(60 * 1.6))
	check(not inside.is_specimen, "a los 1.6 s todavía no es clip")
	await _frames(int(60 * (0.6 + HumanPlayer.PLACE_TO)))
	check(inside.is_specimen and inside.on_wall, "a los 2 s el human player lo toma y lo cuelga en la pared")
	check(not outside.is_specimen, "fuera del cuadrado no se vuelve clip")
	match_node.queue_free()
	await _frames(2)
	return true


## En el campo de práctica del autónomo también hay human player: un programa que lleva el
## espécimen precargado a la zona de observación y lo suelta lo ve volver a la pared.
func test_practice_field_makes_clips() -> bool:
	var workshop: Control = (load(PROGRAMMING_SCENE) as PackedScene).instantiate()
	root.add_child(workshop)
	await _frames(3)
	var robot: Robot = workshop._robot
	var zone_center := FieldSpec.observation_zone_center(RED)
	# El programa suelta la muestra; la ponemos dentro del cuadrado (el manejo del robot ya se prueba aparte).
	workshop.program = [{"op": "release", "value": 0.0}, {"op": "backward", "value": 20.0}]
	workshop._run_test()
	robot = workshop._robot
	var held := robot.held_sample
	await _frames(60)
	if held != null and not held.held:
		held.linear_velocity = Vector3.ZERO
		held.global_position = Vector3(zone_center.x, FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.01, zone_center.z - 0.1)
	await _frames(60 * 4)
	check(held != null and held.on_wall, "el espécimen soltado en la zona vuelve a la pared en el campo de práctica")
	workshop.queue_free()
	await _frames(2)
	return true


## Una muestra roja que toca el muro del fondo de la zona de observación roja, dentro del ancho
## del cuadrado, se convierte en clip al instante (también en el autónomo). Fuera del cuadrado,
## o de la otra alianza, no.
func test_sample_touching_observation_wall_becomes_clip() -> bool:
	var match_node := await _load_match()
	match_node._audio.muted = true
	var center := FieldSpec.observation_zone_center(RED)
	var wall_z := FieldSpec.HALF - FieldSpec.SAMPLE_SIZE.z * 0.5 - 0.005
	var y := FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002
	var picks := {}
	for sample: GameSample in match_node.samples:
		if sample.held or sample.is_specimen:
			continue
		var key := "red_in" if sample.color == FieldSpec.SampleColor.RED else "blue_in"
		if key == "red_in" and picks.has("red_in"):
			key = "red_out"
		if not picks.has(key):
			picks[key] = sample
		if picks.size() == 3:
			break
	var spots := {
		"red_in": Vector3(center.x + 0.2, y, wall_z),
		"blue_in": Vector3(center.x - 0.2, y, wall_z),
		"red_out": Vector3(center.x - FieldSpec.OBSERVATION_ZONE.x * 0.5 - 0.3, y, wall_z),
	}
	for key: String in picks:
		var sample: GameSample = picks[key]
		sample.freeze = true
		sample.global_position = spots[key]
		sample.freeze = false
	match_node.clock.start()  # autónomo
	await _frames(20 + int(60 * HumanPlayer.PLACE_TO))
	var red_in: GameSample = picks["red_in"]
	check(red_in.on_wall and red_in.is_specimen, "la roja que toca el muro del cuadrado se vuelve clip en la pared")
	check(not (picks["blue_in"] as GameSample).on_wall, "una azul en el cuadrado rojo no")
	check(not (picks["red_out"] as GameSample).on_wall, "una roja fuera del ancho del cuadrado no")
	check(FieldSpec.touches_observation_wall(FieldSpec.mirror(spots["red_in"], FieldSpec.Alliance.BLUE),
		FieldSpec.Alliance.BLUE), "lo mismo vale en la zona azul")
	match_node.queue_free()
	await _frames(2)
	return true


## Una muestra roja con el centro dentro del cuadrado de la zona de observación se vuelve clip
## a los 2 s (no antes); fuera del cuadrado, no. También durante el autónomo.


