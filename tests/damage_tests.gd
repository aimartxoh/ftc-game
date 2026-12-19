extends RefCounted
## Pruebas de choques, faltas en pantalla y reparación en el pit (2026-12-14).

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Reglas puras: qué lado recibe el golpe, qué protege cada defensa y qué se puede romper.
func test_damage_rules() -> bool:
	var xform := Transform3D.IDENTITY  # el frente del robot es -Z
	r.check_eq(RobotDamage.side_hit(xform, Vector3(0, 0, -1)), "front", "golpe de frente")
	r.check_eq(RobotDamage.side_hit(xform, Vector3(0, 0, 1)), "back", "golpe atrás")
	r.check_eq(RobotDamage.side_hit(xform, Vector3(-1, 0, 0.2)), "left", "golpe a la izquierda")
	r.check_eq(RobotDamage.side_hit(xform.rotated(Vector3.UP, PI), Vector3(0, 0, 1)), "front",
		"girado 180°, el golpe desde +Z le da de frente")
	r.check_eq(RobotDamage.chance_for(0.5), 0.0, "un roce lento no rompe nada")
	r.check(RobotDamage.chance_for(2.5) > 0.3, "un choque a toda velocidad sí puede")
	var build := PartsCatalog.COMPETITIVE_BUILD.duplicate()
	build["left"] = "bumper"
	build["right"] = "bumper_alu"
	r.check_eq(RobotDamage.protection(build, "left"), 0.35, "la defensa de policarbonato protege")
	r.check(RobotDamage.protection(build, "right") < RobotDamage.protection(build, "left"), "la de aluminio, más")
	r.check_eq(RobotDamage.protection(build, "front"), 1.0, "de frente no hay defensa")
	var front := RobotDamage.candidates(build, "front").map(func(c: Array) -> String: return c[0])
	r.check(front.has("front_claw") and front.has("drive"), "de frente se puede romper la garra o las ruedas")
	var side := RobotDamage.candidates(build, "left").map(func(c: Array) -> String: return c[0])
	r.check(not side.has("front_claw"), "de lado no se rompe la garra")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	r.check_eq(RobotDamage.pick_part(build, "front", ["front_claw", "front_slide", "front_lift", "drive"], rng), "",
		"no se rompe dos veces la misma pieza")
	var stats := PartsCatalog.stats_for(build)
	var speed := stats.max_speed
	RobotDamage.apply(stats, "drive_mecanum")
	r.check(stats.max_speed < speed * 0.8, "con un módulo de ruedas roto va más lento")
	RobotDamage.apply(stats, "claw_wrist")
	r.check(stats.grip < 1.0, "con la garra rota a veces se le resbala la muestra")
	return true


## Con muchos choques fuertes, las defensas laterales reducen cuántas piezas se rompen.
func test_bumpers_protect() -> bool:
	var counts := {}
	var robot := Robot.new()
	robot.stats = PartsCatalog.stats_for(PartsCatalog.COMPETITIVE_BUILD)
	for bumper: String in ["", "bumper", "bumper_alu"]:
		var build := PartsCatalog.COMPETITIVE_BUILD.duplicate()
		if not bumper.is_empty():
			build["left"] = bumper
		var damage := RobotDamage.new()
		damage.rng.seed = 11
		var broken := 0
		for i in 600:
			robot.stats = PartsCatalog.stats_for(build)
			robot.broken_parts.clear()
			if not damage.hit(robot, Vector3(-1, 0, 0), 2.4).is_empty():
				broken += 1
		counts[bumper] = broken
	robot.free()
	r.check(int(counts[""]) > 150, "sin defensa, un golpe fuerte de lado rompe seguido (%d/600)" % counts[""])
	r.check(int(counts["bumper"]) < int(counts[""]) * 0.5, "con policarbonato, menos de la mitad (%d)" % counts["bumper"])
	r.check(int(counts["bumper_alu"]) < int(counts["bumper"]), "con aluminio, todavía menos (%d)" % counts["bumper_alu"])
	return true


## Lo roto se guarda, hay que repararlo en el pit y no se puede jugar ni cambiar piezas antes.
func test_repair_in_pit() -> bool:
	var garage := RobotGarage.with_build(PartsCatalog.COMPETITIVE_BUILD)
	garage.money = 500
	garage.damage(["front_claw", "drive", "no_such_socket"])
	r.check_eq(garage.damaged.size(), 2, "solo cuentan las piezas montadas")
	var cost := garage.repair_cost()
	r.check(cost > 0 and cost < 200, "reparar cuesta una parte del precio ($%d)" % cost)
	r.check_eq(garage.install("top", "camera"), "RULE_DAMAGED", "con piezas rotas no se cambia nada")
	r.check_eq(garage.remove("front_claw"), "RULE_DAMAGED", "ni se quita la rota")
	var copy := RobotGarage.from_dict(garage.to_dict())
	r.check_eq(copy.damaged.size(), 2, "lo roto se guarda en la temporada")
	r.check_eq(garage.repair(), cost, "se paga la reparación")
	r.check_eq(garage.money, 500 - cost, "se descuenta")
	r.check(garage.damaged.is_empty(), "y queda reparado")
	garage.damage(["front_claw"])
	garage.money = 0
	r.check_eq(garage.repair(), 0, "sin dinero, otro equipo presta las refacciones")
	r.check(garage.damaged.is_empty(), "y también queda reparado")
	return true


## En el partido: la falta muestra el banderín, una embestida que rompe algo es G421 y lo roto
## del jugador sale en el resultado para el pit.
func test_foul_flag_and_damage_in_match() -> bool:
	var match_node: Node3D = await r._load_match()
	var referee: FoulReferee = match_node.referee
	match_node.clock.start()
	await r._frames(2)
	referee.call_foul("G426", FoulReferee.Kind.MINOR, FieldSpec.Alliance.BLUE, match_node.clock)
	await r._frames(2)
	var banner: FoulBanner = match_node._hud.foul_banner
	r.check(banner.modulate.a > 0.9, "aparece el banderín amarillo")
	r.check(banner.title.contains("G426"), "con la regla: " + banner.title)
	r.check_eq(match_node._audio.last_cue, "ref_whistle.ogg", "y suena el silbato")
	# Un rival embiste al robot del jugador a toda velocidad: forzamos la rotura para probarlo.
	var ours: Robot = match_node.robots[0]
	var rival: Robot = match_node.robots[2]
	var damage: RobotDamage = match_node.damage
	var rams := []
	damage.rammed.connect(func(a: Robot, _b: Robot) -> void: rams.append(a))
	var fouls_before := referee.fouls.size()
	for attempt in 40:
		if not ours.broken_parts.is_empty():
			break
		damage.hit(ours, Vector3(0, 0, -1).rotated(Vector3.UP, ours.global_rotation.y), 3.0)
	r.check(not ours.broken_parts.is_empty(), "un choque fuerte rompe una pieza del robot")
	damage._check_ram(rival, ours, 1.5, 0.0)
	r.check_eq(rams.size(), 1, "embestir a un rival a alta velocidad y romperle algo cuenta")
	r.check_eq(referee.fouls.size(), fouls_before + 1, "el árbitro marca la falta")
	r.check_eq(String(referee.fouls[-1]["rule"]), "G421", "es la G421 (no es combate de robots)")
	r.check(int(referee.fouls[-1]["kind"]) == FoulReferee.Kind.MAJOR, "y es mayor")
	var partner: Robot = match_node.robots[1]
	damage._check_ram(partner, ours, 1.5, 0.0)
	r.check_eq(rams.size(), 1, "chocar con el compañero no es falta")
	var result: Dictionary = match_node.result()
	r.check_eq((result["player_damage"] as Array).size(), ours.broken_parts.size(), "lo roto sale en el resultado")
	match_node.queue_free()
	await r._frames(2)
	return true
