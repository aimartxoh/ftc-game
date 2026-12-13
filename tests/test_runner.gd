extends SceneTree
## Pruebas headless. Ejecutar con:
##   godot --headless --fixed-fps 60 --path . --script res://tests/test_runner.gd
## --fixed-fps hace que cada frame avance 1/60 s sin esperar al reloj real.
## Sale con código 1 si falla cualquier comprobación.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const RED := FieldSpec.Alliance.RED

var passed := 0
var failed := 0


func _initialize() -> void:
	var pure_tests: Array[String] = [
		"test_clock", "test_clock_overflow", "test_score", "test_sample_layout", "test_part_catalog",
	]
	for test_name: String in pure_tests:
		if call(test_name) != true:
			_fail("%s no terminó (¿error en tiempo de ejecución?)" % test_name)
	var physics_tests: Array[String] = [
		"test_sample_scores_in_high_basket", "test_robot_intake_and_release", "test_autonomous_parks",
		"test_ai_robots_score", "test_menu_loads", "test_controls_follow_broadcast_camera",
		"test_example_program_scores", "test_shop_scene",
	]
	for test_name: String in physics_tests:
		if await call(test_name) != true:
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
	var basket := _basket(match_node, "high_basket")
	robot.global_position = Vector3(basket.global_position.x, 0.0, basket.global_position.z + robot.stats.intake_reach)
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
	var score: AllianceScore = match_node.scores[RED]
	check_eq(match_node.clock.phase, MatchClock.Phase.TRANSITION, "el autónomo terminó")
	check_eq(score.counts.get("park", 0), 1, "el autónomo se estaciona: 3 puntos")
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
	var playable := 0
	for button: Button in menu.play_buttons:
		if not button.disabled:
			playable += 1
	check_eq(menu.play_buttons.size(), 5, "el menú muestra los 5 roles")
	check_eq(playable, 3, "mecánico, programador y driver son jugables en este borrador")
	menu.queue_free()
	root.get_node("GameState").set("attract_mode", false)
	await _frames(2)
	return true


func test_controls_follow_broadcast_camera() -> bool:
	var match_node := await _load_match()
	match_node._align_controls_to_camera()
	var robot: Robot = match_node.robot
	check(robot.driver_forward.is_equal_approx(Vector3(-1, 0, 0)), "W aleja el robot de la cámara de transmisión")
	check(robot.driver_right.is_equal_approx(Vector3(0, 0, -1)), "D lo mueve a la derecha de la pantalla")
	var turn_keys: Array[Key] = []
	for event: InputEvent in InputMap.action_get_events("turn_left") + InputMap.action_get_events("turn_right"):
		if event is InputEventKey:
			turn_keys.append((event as InputEventKey).physical_keycode)
	check(turn_keys == [KEY_LEFT, KEY_RIGHT], "girar con las flechas izquierda y derecha")
	check_eq(match_node._cameras.size(), 4, "4 cámaras: transmisión, robot, driver y superior")
	match_node.queue_free()
	await _frames(2)
	return true


func test_part_catalog() -> bool:
	var default_build := PartCatalog.DEFAULT_BUILD.duplicate()
	check(PartCatalog.inspection(default_build).is_empty(), "el kit recomendado pasa la inspección")
	check(PartCatalog.spent(default_build) <= PartCatalog.BUDGET, "el kit recomendado cabe en 5,000 USD")
	var stats := PartCatalog.build_stats(default_build)
	check(stats.can_strafe and stats.lift_max_height > FieldSpec.HIGH_BASKET_LIP, "mecanum y llega a la canasta alta")
	check(PartCatalog.inspection({}).size() >= 5, "un robot vacío no pasa la inspección")
	var tank := {"chassis_tank": 1, "motor_hd": 4, "control_hub": 1, "battery": 1, "power_switch": 1, "claw": 1}
	check(PartCatalog.inspection(tank).is_empty(), "un tanque básico pasa la inspección")
	check(not PartCatalog.build_stats(tank).can_strafe, "el tanque no se desplaza de lado")
	tank["slide_2"] = 1
	tank["lift_motor"] = 1
	check(PartCatalog.inspection(tank).has("INSPECT_PORTS"), "5 motores sin hub de expansión no pasa")
	check(not PartCatalog.can_add({"chassis_tank": 1}, "chassis_mecanum"), "no se compran dos chasis")
	check(not PartCatalog.can_add({"motor_hd": 4}, "motor_hd"), "máximo 4 motores de tracción")
	return true


func test_example_program_scores() -> bool:
	var state := root.get_node("GameState")
	state.set("purchases", PartCatalog.DEFAULT_BUILD.duplicate())
	var workshop: Control = (load("res://scenes/workshop/programming_workshop.tscn") as PackedScene).instantiate()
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


func test_shop_scene() -> bool:
	var shop: Control = (load("res://scenes/workshop/shop.tscn") as PackedScene).instantiate()
	root.add_child(shop)
	await _frames(3)
	check(shop._go_button.disabled, "con el carrito vacío no se puede ir al torneo")
	for id: String in PartCatalog.DEFAULT_BUILD:
		for i in int(PartCatalog.DEFAULT_BUILD[id]):
			shop.add_part(id)
	await _frames(2)
	check(not shop._go_button.disabled, "con el kit recomendado ya se puede ir al torneo")
	shop.queue_free()
	await _frames(2)
	return true
