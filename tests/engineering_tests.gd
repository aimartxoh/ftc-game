extends RefCounted
## Pruebas del taller de ingeniería: dinero, inventario, reglas, premios y el robot armado.

const ENGINEERING_SCENE := "res://scenes/workshop/engineering_workshop.tscn"

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Se empieza con $2,000 y el chasis base; el dinero solo se gasta al confirmar; lo que se quita
## va al inventario sin reembolso y se vuelve a montar gratis (en otro lado también).
func test_garage_money_and_inventory() -> bool:
	var g := RobotGarage.new()
	r.check_eq(g.money, 2000, "se empieza con $2,000")
	r.check_eq(g.installed, {"drive": "drive_traction"}, "se empieza con el chasis base")
	r.check_eq(g.install("front_claw", "claw_wrist"), "", "se monta una garra adelante")
	r.check_eq(g.install("front_lift", "lift_3"), "", "y un elevador del mismo lado")
	r.check_eq(g.pending_cost(), 490, "cambios pendientes: 160 + 330")
	r.check_eq(g.money, 2000, "sin confirmar no se gasta")
	g.discard()
	r.check(not g.working.has("front_claw"), "descartar regresa al robot confirmado")
	g.install("front_claw", "claw_wrist")
	g.install("front_lift", "lift_3")
	r.check(g.confirm(), "confirmar")
	r.check_eq(g.money, 1510, "al confirmar se paga")
	r.check_eq(g.remove("front_lift"), "", "quitar el elevador")
	g.confirm()
	r.check_eq(g.money, 1510, "quitar no devuelve dinero")
	r.check_eq(g.inventory(), {"lift_3": 1}, "el elevador queda en el inventario")
	r.check_eq(g.cost_to_install("lift_3"), 0, "volver a montarlo es gratis")
	# Ahora el brazo completo atrás: se quita la garra de adelante y se ponen las dos atrás.
	g.remove("front_claw")
	r.check_eq(g.install("back_claw", "claw_wrist"), "", "la misma garra, ahora atrás")
	r.check_eq(g.install("back_lift", "lift_3"), "", "el elevador del inventario, atrás")
	r.check_eq(g.pending_cost(), 0, "mover piezas propias no cuesta")
	g.confirm()
	r.check_eq(g.stats().claw_side, 1, "el robot queda con el brazo atrás")
	r.check_eq(g.install("drive", "drive_mecanum"), "RULE_MOTOR_PORTS",
		"mecanum (4 motores) + elevador no caben sin hub")
	var loaded := RobotGarage.from_dict(g.to_dict())
	r.check_eq(loaded.installed, g.installed, "se guarda el robot")
	r.check_eq(loaded.owned, g.owned, "se guarda el inventario")
	var season := SeasonProgress.new()
	season.garage = g
	season.save("user://test_garage.cfg")
	r.check_eq(SeasonProgress.load_or_new("user://test_garage.cfg").garage.money, g.money,
		"el dinero va en la temporada")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_garage.cfg"))
	return true


## Reglas al montar: lugar correcto, brazo de un solo lado, gancho contra elevador, puertos,
## cubo de 18 in y tope de motores.
func test_parts_rules() -> bool:
	var base := {"drive": "drive_traction"}
	r.check_eq(PartsCatalog.check_install(base, "front_claw", "lift_3"), "RULE_WRONG_PLACE",
		"un elevador no va en la garra")
	r.check_eq(PartsCatalog.check_install({"drive": "drive_traction", "front_claw": "claw_basic"}, "back_lift",
		"lift_2"),
		"RULE_ARM_ONE_SIDE", "garra adelante y elevador atrás no")
	r.check_eq(PartsCatalog.check_install({"drive": "drive_traction", "back_lift": "lift_2"}, "back_hook", "hook_l2"),
		"RULE_HOOK_VS_LIFT", "gancho y elevador del mismo lado no")
	r.check_eq(PartsCatalog.check_install({"drive": "drive_traction", "front_hook": "hook_l2"}, "back_hook", "hook_l2"),
		"RULE_ONE_HOOK", "un solo gancho")
	var no_hub := {"drive": "drive_mecanum", "front_lift": "lift_3"}
	r.check_eq(PartsCatalog.check_install(no_hub, "front_slide", "slide_30"), "RULE_MOTOR_PORTS",
		"6 motores sin hub de expansión no caben en el Control Hub")
	no_hub["electronics"] = "expansion_hub"
	r.check_eq(PartsCatalog.check_install(no_hub, "front_slide", "slide_30"), "", "con el hub sí")
	var tight := {"drive": "drive_traction", "front_claw": "claw_roller", "back_hook": "hook_l2"}
	r.check_eq(PartsCatalog.check_install(tight, "front_slide", "slide_15"), "RULE_R101",
		"rodillos + corredera + gancho ya no caben en 18 in")
	r.check_eq(PartsCatalog.check_install({"drive": "drive_traction", "front_claw": "claw_roller"}, "back_hook",
		"hook_l3"),
		"RULE_R101", "rodillos y gancho telescópico sobresalen demasiado juntos")
	var report := PartsCatalog.inspect(PartsCatalog.COMPETITIVE_BUILD)
	r.check(report["cube_ok"] and report["expanded_ok"], "el robot competitivo cumple R101 y R104")
	r.check_eq(report["motors"], 8, "el robot competitivo usa los 8 motores")
	r.check_eq(PartsCatalog.check_remove(PartsCatalog.COMPETITIVE_BUILD, "electronics"), "RULE_MOTOR_PORTS",
		"no se quita el hub si sus motores no caben")
	r.check_eq(PartsCatalog.check_remove(base, "drive"), "RULE_NEED_DRIVE", "el tren motriz no se quita")
	var stats := PartsCatalog.stats_for(base)
	r.check(not stats.can_strafe and not stats.has_claw and stats.lift_max_height == 0.0,
		"el chasis base: tanque, sin garra ni brazo")
	r.check(PartsCatalog.lift_max(2) < 0.7 and PartsCatalog.lift_max(3) > 0.7,
		"2 etapas no llegan a la canasta baja; 3 sí")
	r.check(PartsCatalog.lift_max(4) >= 1.249, "4 etapas llegan a la canasta alta")
	return true


## Premios: los montos del usuario, +$750 por premio, práctica a la mitad, nacional y mundial más.
func test_prize_money() -> bool:
	r.check_eq(RobotGarage.prize_for({"finish": "FINISH_WINNER", "awards": [], "event": "EVENT_REGIONAL"}), 1500,
		"ganadores")
	r.check_eq(RobotGarage.prize_for({"finish": "FINISH_FINALIST", "awards": [], "event": "EVENT_REGIONAL"}), 1000,
		"finalistas")
	r.check_eq(RobotGarage.prize_for({"finish": "FINISH_ELIMINATED", "awards": ["think"], "event": "EVENT_REGIONAL"}),
		1250, "playoffs + un premio")
	r.check_eq(RobotGarage.prize_for({"finish": "FINISH_NO_PLAYOFFS", "awards": [], "event": "EVENT_REGIONAL"}), 250,
		"el resto")
	r.check_eq(RobotGarage.prize_for({"finish": "FINISH_WINNER", "awards": [],
		"event": "EVENT_REGIONAL_PRACTICE"}), 750,
		"el regional de práctica paga la mitad")
	r.check_eq(RobotGarage.prize_for({"finish": "FINISH_FINALIST", "awards": [], "event": "EVENT_NATIONAL"}), 1500,
		"nacional ×1.5")
	var season := SeasonProgress.new()
	var before := season.garage.money
	var t := season.current_tournament()
	while t.phase == Tournament.Phase.QUALS:
		t.record_qual(t.simulate_match(t.player_match["red"], t.player_match["blue"]))
	var guard := 0
	while t.phase != Tournament.Phase.DONE and guard < 60:
		guard += 1
		if t.phase == Tournament.Phase.SELECTION:
			var state := t.advance_selection()
			if state == "invited":
				t.player_answer(true)
			elif state == "pick":
				for idx: int in t.rankings():
					if idx != t.player and t.can_be_invited(idx) and t.player_pick(idx):
						break
		else:
			var next := t.next_playoff()
			if not next.is_empty():
				t.record_playoff(next["id"], 100, 50)
	var summary := season.finish_event()
	r.check(int(summary["prize"]) >= 250, "al cerrar el evento hay premio")
	r.check_eq(season.garage.money, before + int(summary["prize"]), "el premio se suma al presupuesto")
	season.garage.install("front_claw", "claw_basic")
	season.garage.confirm()
	season.next_season()
	r.check_eq(season.garage.installed, {"drive": "drive_traction"}, "temporada nueva: chasis base")
	r.check(season.garage.owned.has("claw_basic"), "las piezas quedan en el inventario")
	return true


## El robot competitivo tiene las medidas de siempre (las pruebas del match dependen de eso).
func test_competitive_build_matches_robot() -> bool:
	var stats := PartsCatalog.stats_for(PartsCatalog.COMPETITIVE_BUILD)
	var old := RobotStats.new()
	r.check(absf(stats.max_speed - old.max_speed) < 0.03, "velocidad como antes")
	r.check(absf(stats.lift_max_height - old.lift_max_height) < 0.01, "altura del brazo como antes")
	r.check_eq(stats.extension_max, old.extension_max, "corredera como antes")
	r.check(stats.can_strafe and stats.has_claw and stats.claw_side == -1 and stats.hook_side == 1,
		"mecanum, garra adelante, gancho atrás")
	r.check(stats.auto_precision >= 0.99, "con odometría el autónomo es preciso")
	return true


## Robot con `stats` puesto en el campo de un match (lejos de los demás) y una muestra libre.
func _robot_in_match(stats: RobotStats) -> Array:
	var match_node: Node3D = await r._load_match()
	match_node._audio.muted = true
	var robot := Robot.new()
	robot.stats = stats
	robot.position = Vector3(-1.0, 0.0, 0.0)
	match_node.add_child(robot)
	await r._frames(3)
	return [match_node, robot, match_node.samples[1]]


func _put_sample_at_claw(robot: Robot, sample: GameSample) -> void:
	var claw := robot.claw_position()
	sample.global_position = Vector3(claw.x, FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002, claw.z)
	sample.rotation = Vector3.ZERO
	sample.linear_velocity = Vector3.ZERO
	await r._frames(10)


## Con el chasis base no se mueve de lado, no toma muestras y no tiene gancho.
func test_base_robot_limits() -> bool:
	var setup: Array = await _robot_in_match(PartsCatalog.stats_for(PartsCatalog.BASE_BUILD))
	var robot: Robot = setup[1]
	await _put_sample_at_claw(robot, setup[2])
	r.check(not robot.try_intake(), "sin garra no toma la muestra")
	robot.hook.input = 1.0
	await r._frames(30)
	r.check_eq(robot.hook.extension, 0.0, "sin gancho no hay nada que subir")
	r.check_eq(robot.hook.hint_key(), "", "y el HUD no pide colgarse")
	robot.driver_forward = Vector3.FORWARD
	robot.driver_right = Vector3.RIGHT
	robot.drive_input = Vector2(1, 0)
	await r._frames(40)
	r.check(absf(robot.linear_velocity.x) < 0.05, "chasis tanque: no se mueve de lado")
	setup[0].queue_free()
	await r._frames(2)
	return true


## Garra atrás: la garra queda detrás del chasis y toma muestras por ese lado.
func test_claw_on_back() -> bool:
	var build := PartsCatalog.COMPETITIVE_BUILD.duplicate()
	for kind: String in ["lift", "slide", "claw"]:
		build["back_" + kind] = build["front_" + kind]
		build.erase("front_" + kind)
	build.erase("back_hook")
	build["front_hook"] = "hook_l3"
	r.check_eq(PartsCatalog.inspect(build)["cube_ok"], true, "el brazo atrás también cabe")
	var setup: Array = await _robot_in_match(PartsCatalog.stats_for(build))
	var robot: Robot = setup[1]
	var claw := robot.claw_position()
	r.check(claw.z > robot.global_position.z + 0.25, "la garra está atrás (+Z del robot)")
	r.check(robot.hook.tip_position().z < robot.global_position.z - 0.2, "el gancho está adelante")
	await _put_sample_at_claw(robot, setup[2])
	r.check(robot.try_intake(), "toma la muestra que tiene detrás")
	setup[0].queue_free()
	await r._frames(2)
	return true


## Con el brazo atrás, poner una pieza del brazo adelante pasa el brazo entero al frente (sin
## costo: son las mismas piezas) y el gancho se va al lado libre.
func test_arm_moves_sides() -> bool:
	var build := PartsCatalog.COMPETITIVE_BUILD.duplicate()
	for kind: String in ["lift", "slide", "claw"]:
		build["back_" + kind] = build["front_" + kind]
		build.erase("front_" + kind)
	build.erase("back_hook")
	build["front_hook"] = "hook_l3"
	var garage := RobotGarage.with_build(build)
	garage.money = 0
	r.check_eq(garage.install("front_claw", "claw_wrist"), "", "la garra se puede poner adelante")
	r.check(garage.arm_moved, "avisa que el brazo se movió")
	for kind: String in ["lift", "slide"]:
		r.check(garage.working.has("front_" + kind) and not garage.working.has("back_" + kind), kind + " pasó al frente")
	r.check(garage.working.has("back_hook") and not garage.working.has("front_hook"), "el gancho pasó atrás")
	r.check_eq(garage.pending_cost(), 0, "mover el brazo no cuesta")
	r.check_eq(garage.install("back_lift", "lift_4"), "", "y se puede regresar atrás")
	r.check(garage.working.has("back_claw") and garage.working.has("front_hook"), "brazo atrás, gancho adelante")
	return true


## La pantalla: soltar piezas en el visor, confirmar, quitar sin reembolso, y no se sigue a
## programación con cambios sin confirmar.
func test_engineering_screen() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.get("season")
	var season := SeasonProgress.new()
	state.set("season", season)
	var workshop: Control = (load(ENGINEERING_SCENE) as PackedScene).instantiate()
	r.root.add_child(workshop)
	await r._frames(4)
	var view: EngineeringView = workshop.view
	r.check(view._can_drop_data(view.socket_screen("front_claw"), {"part": "claw_wrist"}), "el visor acepta piezas")
	r.check_eq(view.socket_at(view.socket_screen("front_claw")), "front_claw",
		"el punto de la garra está donde se dibuja")
	r.check_eq(view.reason_for("front_claw"), "", "la garra va adelante (punto verde)")
	view._drop_data(view.socket_screen("front_claw"), {"part": "claw_wrist"})
	r.check_eq(season.garage.working.get("front_claw", ""), "claw_wrist", "soltarla la monta")
	r.check(workshop.next_button.disabled, "con cambios sin confirmar no se sigue")
	workshop.select_part("lift_3")
	r.check_eq(view.reason_for("back_lift"), "RULE_ARM_ONE_SIDE", "elevador atrás en rojo (garra adelante)")
	view.socket_clicked.emit("front_lift")
	r.check_eq(season.garage.working.get("front_lift", ""), "lift_3", "clic en la pieza y en el punto también monta")
	r.check(not workshop.install("front_hook", "hook_l2"), "gancho del lado del elevador: no")
	workshop.confirm()
	r.check_eq(season.garage.money, 1510, "confirmar descuenta $490")
	r.check(not workshop.next_button.disabled, "confirmado, ya se puede seguir")
	workshop.remove("front_lift")
	workshop.confirm()
	r.check_eq(season.garage.money, 1510, "quitar no devuelve dinero")
	r.check(season.garage.inventory().has("lift_3"), "queda en el inventario")
	r.check(workshop._catalog.get_child_count() > 10, "el catálogo lista las piezas por categoría")
	view.set_mode(EngineeringView.Mode.STOWED)
	view.set_mode(EngineeringView.Mode.EXPANDED)
	await r._frames(2)
	workshop.queue_free()
	await r._frames(2)
	state.set("season", saved)
	return true


## Un guardado de antes del taller (evento ya empezado) deja pasar por el taller una vez; después,
## con el evento empezado, el taller se puede seguir usando entre partidos.
func test_old_save_opens_workshop() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.get("season")
	var season := SeasonProgress.new()
	var t := season.current_tournament()
	t.record_qual(t.simulate_match(t.player_match["red"], t.player_match["blue"]))
	season.save("user://test_old.cfg")
	var config := ConfigFile.new()
	config.load("user://test_old.cfg")
	config.erase_section_key("season", "garage")
	config.save("user://test_old.cfg")
	var loaded := SeasonProgress.load_or_new("user://test_old.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_old.cfg"))
	state.set("season", loaded)
	r.check(state.needs_engineering(), "guardado viejo con el evento empezado: pasa por el taller")
	state.finish_engineering()
	r.check(not state.needs_engineering(), "ya pasó por el taller en este evento: no lo pide otra vez")
	r.check(state.engineering_open(), "entre partidos el taller sigue abierto")
	var workshop: Control = (load(ENGINEERING_SCENE) as PackedScene).instantiate()
	r.root.add_child(workshop)
	await r._frames(3)
	r.check(workshop.install("top", "ballast"), "con el evento empezado se puede montar una pieza")
	var removed: bool = workshop.remove("top")
	r.check(removed, "y quitarla otra vez")
	workshop.queue_free()
	await r._frames(2)
	state.set("season", saved)
	return true


## Piezas que se desbloquean al avanzar, números de equipo ficticios y registro del equipo.
func test_unlocks_and_numbers() -> bool:
	var g := RobotGarage.new()
	r.check_eq(g.install("drive", "drive_swerve"), "RULE_LOCKED", "el swerve no está disponible en el primer regional")
	g.unlock(3)
	g.install("electronics", "expansion_hub")
	r.check_eq(g.install("drive", "drive_swerve"), "", "desbloqueado, se puede montar")
	var season := SeasonProgress.new()
	var t := season.current_tournament()
	for team: TeamProfile in t.teams:
		if not team.is_player:
			r.check(team.number.to_int() >= TeamProfile.NUMBER_MIN, "número de la IA fuera de los equipos reales")
			break
	var hook := PartsCatalog.stats_for({"drive": "drive_traction", "back_hook": "hook_l1"})
	r.check(RobotHook.BASE_HEIGHT + hook.hook_max_extension < FieldSpec.LOW_RUNG_TOP,
		"el gancho fijo no pasa sobre la barra baja")
	r.check(PartsCatalog.PARTS.size() >= 37, "hay al menos 37 piezas")
	for id: String in PartsCatalog.PARTS:
		r.check(PartModels.build(id).get_child_count() > 0, "%s tiene modelo 3D" % id)
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.get("season")
	state.set("season", SeasonProgress.new())
	state.register_team("  Los Tornillos  ", "77777")
	r.check_eq(state.get("season").team_name, "Los Tornillos", "se guarda el nombre del equipo")
	state.reset_season()
	r.check_eq(state.get("season").team_number, "77777", "reiniciar la temporada conserva el equipo")
	state.set("season", saved)
	return true


## Los mecanismos chocan con la estructura del campo: con la garra a la altura de la barra de
## ascenso, no la atraviesa; con el brazo abajo, la garra pasa por debajo de la barra (como un
## robot real que toma muestras del sumergible).
func test_mechanisms_hit_structure() -> bool:
	var match_node: Node3D = await r._load_match()
	match_node._audio.muted = true
	match_node.ais.clear()
	match_node.clock.start()
	match_node.clock._enter(MatchClock.Phase.TELEOP)
	# Un robot que no maneja ni el jugador ni la IA (al del jugador lo mueve la entrada del teclado).
	var robot: Robot = match_node.robots[1]
	var rung_x := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5
	for raised: bool in [true, false]:
		if robot.held_sample:
			robot.release()
			robot.held_sample = null
		robot.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(rung_x + 0.75, 0.0, 0.0))
		robot.linear_velocity = Vector3.ZERO
		robot.lift_height = 0.42 if raised else 0.0  # 0.42: garra justo a la altura de la barra baja
		robot.extension = 0.0
		robot.driver_forward = Vector3.LEFT
		robot.driver_right = Vector3.BACK
		for i in 150:
			robot.drive_input = Vector2(0, 1)
			await r.physics_frame
		robot.drive_input = Vector2.ZERO
		var claw := robot.claw_position()
		if raised:
			r.check(claw.x > rung_x + 0.05, "la garra a la altura de la barra no la atraviesa (x=%.2f)" % claw.x)
		else:
			r.check(claw.x < rung_x, "con el brazo abajo la garra pasa por debajo de la barra (x=%.2f)" % claw.x)
	# El tubo del gancho no sube a través de una barra.
	var structure_hit := robot.arm_hits_field(
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(rung_x + RobotHook.BACK, 0.0, 0.0)), 0.0, 0.0, 0.6)
	r.check(structure_hit, "el tubo del gancho debajo de la barra choca al subir")
	match_node.queue_free()
	await r._frames(2)
	return true
