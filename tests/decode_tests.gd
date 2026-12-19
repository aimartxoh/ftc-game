extends RefCounted
## Temporada 2 (CIFRA, basada en DECODE 2025-26): reglas puras y medidas del campo.

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Puntos de la tabla 10-2 del manual de DECODE.
func test_decode_points() -> bool:
	var p := DecodeRules.POINTS
	r.check_eq([p["leave"], p["classified"], p["overflow"], p["depot"], p["pattern"]], [3, 3, 1, 1, 2], "puntos")
	r.check_eq([p["base_partial"], p["base_full"], p["base_both"]], [5, 10, 10], "base")
	r.check_eq(DecodeRules.motif_for_tag(22), "PGP", "AprilTag 22 = PGP")
	r.check_eq(DecodeRules.ramp_colors("GPP"), "GPPGPPGPP", "el MOTIF se repite 3 veces en la rampa")
	return true


## La rampa guarda 9; la décima es OVERFLOW. El patrón cuenta 2 por posición que coincide.
func test_decode_ramp_and_pattern() -> bool:
	r.check_eq(DecodeRules.classify(8), "classified", "cabe la novena")
	r.check_eq(DecodeRules.classify(9), "overflow", "la décima rebosa")
	r.check_eq(DecodeRules.pattern_points("GPPGPPGPP", "GPP"), 18, "rampa perfecta = 18")
	r.check_eq(DecodeRules.pattern_points("PPG", "GPP"), 2, "solo coincide la del medio")
	r.check_eq(DecodeRules.pattern_points("", "PPG"), 0, "rampa vacía")
	return true


## Base: completa si todo el chasis cabe en el cuadro de 18 in, parcial si toca; los dos = +10.
func test_decode_base_and_rp() -> bool:
	var red := FieldSpec.Alliance.RED
	var c := DecodeSpec.base_center(red)
	var half := 0.2
	r.check_eq(DecodeRules.base_state(c, red, half), "full", "centrado = completa")
	r.check_eq(DecodeRules.base_state(c + Vector3(0.3, 0, 0), red, half), "partial", "a medias = parcial")
	r.check_eq(DecodeRules.base_state(Vector3.ZERO, red, half), "", "lejos = nada")
	r.check_eq(DecodeRules.base_events(["full", "full"]), ["base_full", "base_full", "base_both"], "los dos")
	var rp := DecodeRules.ranking_points(
		{"won": 1, "movement": 16, "through_square": 40, "pattern": 10}, Tournament.Level.REGIONAL
	)
	r.check_eq(rp["total"], 5, "ganar 3 + MOVEMENT + GOAL")
	r.check(not rp["pattern"], "PATTERN pide 18 en un regional")
	var tie := DecodeRules.ranking_points({"won": 0, "pattern": 22}, Tournament.Level.WORLDS)
	r.check_eq(tie["total"], 2, "empate 1 + PATTERN")
	return true


## Medidas: cada portería en una esquina del fondo, rampa por el muro contrario, zonas en su lugar.
func test_decode_field_layout() -> bool:
	var red := FieldSpec.Alliance.RED
	var blue := FieldSpec.Alliance.BLUE
	r.check(DecodeSpec.goal_corner(red).z < 0 and DecodeSpec.goal_corner(blue).z > 0, "porterías cruzadas")
	r.check(DecodeSpec.goal_corner(red).x < 0, "al fondo (lejos del público)")
	r.check(DecodeSpec.loading_zone_center(red).z > 0 and DecodeSpec.loading_zone_center(red).x > 0,
		"zona de carga roja en la esquina del público, junto al área roja")
	var slot0 := DecodeSpec.ramp_slot(red, 0)
	var slot8 := DecodeSpec.ramp_slot(red, 8)
	r.check(slot8.y > slot0.y and slot8.x < slot0.x, "la rampa baja hacia la compuerta")
	r.check(slot8.x > DecodeSpec.ramp_start_x(), "las 9 caben en la rampa")
	r.check(DecodeSpec.in_launch_zone(Vector3(-1.0, 0, 0.2)), "el fondo es zona de lanzamiento")
	r.check(not DecodeSpec.in_launch_zone(Vector3(0.5, 0, 1.2)), "a media cancha de lado, no")
	r.check(DecodeSpec.in_launch_zone(Vector3(1.7, 0, 0.0)), "el triángulo chico del público, sí")
	r.check_eq(DecodeSpec.spike_centers(red).size(), 3, "3 marcas por lado")
	r.check_eq(DecodeSpec.PURPLE_ARTIFACTS + DecodeSpec.GREEN_ARTIFACTS, 36, "36 pelotas")
	return true


## Arma el campo de CIFRA en un nodo nuevo (con el clasificador de cada alianza).
func _decode_world() -> Dictionary:
	var world := Node3D.new()
	r.root.add_child(world)
	var builder := DecodeFieldBuilder.new()
	var zones := builder.build(world)
	var classifiers := {}
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var classifier := DecodeClassifier.new()
		world.add_child(classifier)
		classifier.setup(builder, alliance, zones["squares"][alliance])
		classifiers[alliance] = classifier
	await r._frames(2)
	return {"world": world, "builder": builder, "classifiers": classifiers}


## Pone a rodar una pelota (con el giro que corresponde, sin patinar).
func _roll(ball: GameArtifact, velocity: Vector3) -> void:
	ball.linear_velocity = velocity
	ball.angular_velocity = Vector3.UP.cross(velocity) / DecodeSpec.ARTIFACT_RADIUS


func _ball(world: Node3D, color: String, pos: Vector3) -> GameArtifact:
	var ball := GameArtifact.create(color)
	world.add_child(ball)
	ball.global_position = pos
	return ball


## Rebotes (pedido del usuario, 2026-12-18): contra el foami rebota poco (hueca y con agujeros),
## contra otra pelota le pasa casi todo el impulso y contra el muro rebota más que en el piso.
func test_artifact_bounces() -> bool:
	var setup: Dictionary = await _decode_world()
	var world: Node3D = setup["world"]
	var drop := _ball(world, "P", Vector3(0.6, 1.0, 0.6))
	var peak := 0.0
	var bounced := false
	for i in 150:
		await r.physics_frame
		if drop.linear_velocity.y > 0.05:
			bounced = true
		if bounced:
			peak = maxf(peak, drop.global_position.y - DecodeSpec.ARTIFACT_RADIUS)
		if bounced and drop.linear_velocity.y < -0.05:
			break
	var drop_height := 1.0 - DecodeSpec.ARTIFACT_RADIUS
	r.check(peak > drop_height * 0.15 and peak < drop_height * 0.4, "rebote en el foami de 15-40 %% (salió %.2f m)" % peak)
	# Una pelota rodando choca de frente con otra quieta.
	var mover := _ball(world, "G", Vector3(0.2, DecodeSpec.ARTIFACT_RADIUS, -0.6))
	var still := _ball(world, "P", Vector3(0.6, DecodeSpec.ARTIFACT_RADIUS, -0.6))
	await r._frames(10)
	_roll(mover, Vector3(1.5, 0, 0))
	var kicked := 0.0
	var mover_after := 9.0
	for i in 40:
		await r.physics_frame
		kicked = maxf(kicked, still.linear_velocity.x)
		if kicked > 0.1:
			mover_after = minf(mover_after, mover.linear_velocity.x)
	print("  pelota contra pelota: la quieta sale a %.2f m/s, la otra queda en %.2f" % [kicked, mover_after])
	r.check(kicked > 0.6, "la quieta sale disparada (%.2f m/s)" % kicked)
	r.check(mover_after < kicked, "y la que pegó se frena")
	# Contra el muro del público.
	var wall_ball := _ball(world, "P", Vector3(DecodeSpec.HALF - 0.4, DecodeSpec.ARTIFACT_RADIUS, 0.9))
	await r._frames(10)
	_roll(wall_ball, Vector3(2.0, 0, 0))
	var back := 0.0
	var before := 0.0
	for i in 40:
		await r.physics_frame
		if wall_ball.linear_velocity.x > 0:
			before = wall_ball.linear_velocity.x
		back = minf(back, wall_ball.linear_velocity.x)
	print("  contra el muro: llega a %.2f m/s y regresa a %.2f" % [before, -back])
	r.check(back < -0.4, "rebota en el muro (%.2f m/s)" % back)
	world.queue_free()
	await r._frames(2)
	return true


## Un tiro desde la zona de lanzamiento entra por arriba, rebota adentro, rueda por el arco a la
## rampa y queda CLASSIFIED; con la rampa llena la siguiente es OVERFLOW y pasa sobre la compuerta;
## al abrir la compuerta la rampa se vacía.
func test_shot_reaches_goal() -> bool:
	var setup: Dictionary = await _decode_world()
	var world: Node3D = setup["world"]
	var red := FieldSpec.Alliance.RED
	var classifier: DecodeClassifier = setup["classifiers"][red]
	var aim := DecodeSpec.goal_aim(red)
	var shots := [Vector3(-0.2, 0.35, -0.1), Vector3(-0.6, 0.35, 0.5), Vector3(-1.2, 0.35, 0.3)]
	var balls: Array[GameArtifact] = []
	for n in 10:
		var from: Vector3 = shots[n % shots.size()]
		r.check(DecodeSpec.in_launch_zone(from), "se tira desde la zona de lanzamiento")
		var ball := _ball(world, "PG"[n % 2], from)
		balls.append(ball)
		ball.launch(from, GameArtifact.launch_velocity(from, aim, 0.35))
		await r._frames(150)
	await r._frames(120)
	var classified := balls.filter(func(b: GameArtifact) -> bool: return b.classified == "classified").size()
	r.check_eq(classified, 9, "9 clasificadas")
	r.check_eq(balls[9].classified, "overflow", "la décima es overflow")
	r.check_eq(classifier.ramp_colors().length(), 9, "9 en la rampa")
	r.check_eq(classifier.ramp_colors(), "PGPGPGPGP", "en el orden en que entraron")
	var over_at := balls[9].global_position
	r.check(over_at.x > DecodeSpec.gate_x(), "la de overflow pasó sobre la compuerta (%s)" % over_at)
	r.check_eq(classifier.through_square, 10, "10 pasaron por el SQUARE")
	classifier.set_gate_open(true)
	await r._frames(300)
	r.check(classifier.ramp_colors().length() <= 1, "al abrir la compuerta se vacía la rampa")
	world.queue_free()
	await r._frames(2)
	return true


## Un robot que pasa por encima de una pelota sin tragársela la golpea y la manda rodando.
func test_robot_knocks_artifact() -> bool:
	var setup: Dictionary = await _decode_world()
	var world: Node3D = setup["world"]
	var ball := _ball(world, "G", Vector3(0.9, DecodeSpec.ARTIFACT_RADIUS, 1.1))
	var robot := Robot.new()
	robot.position = Vector3(1.5, 0.07, 1.1)
	world.add_child(robot)
	robot.driver_forward = Vector3(-1, 0, 0)
	robot.driver_right = Vector3(0, 0, -1)
	await r._frames(10)
	robot.drive_input = Vector2(0, 1)
	var fastest := 0.0
	for i in 60:
		await r.physics_frame
		fastest = maxf(fastest, ball.linear_velocity.length())
	r.check(fastest > 0.8, "el golpe la lanza (%.2f m/s)" % fastest)
	r.check(ball.global_position.x < 0.7, "y rueda hacia donde iba el robot")
	world.queue_free()
	await r._frames(2)
	return true
