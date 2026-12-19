extends RefCounted
## Pruebas del armado y la programación según las piezas (2026-12-14): bloques que dependen de
## lo montado, desplazar con y sin mecanum, el campo de práctica que se congela a los 30 s, mover
## piezas al otro lado, defensas en los dos lados, el gancho plegado dentro del cubo y consejos.

const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Corre `program` en un campo de práctica con un robot armado con `build`; devuelve el robot.
func _run_program(build: Dictionary, program: Array, seconds: float) -> Robot:
	var world := Node3D.new()
	r.root.add_child(world)
	FieldBuilder.new().build(world)
	FieldBuilder.spawn_samples(world)
	var robot := Robot.new()
	robot.stats = PartsCatalog.stats_for(build)
	robot.position = Vector3(0.0, 0, 0.9)
	world.add_child(robot)
	await r._frames(3)
	var runner := AutoProgram.new(robot, program)
	for i in int(seconds * 60.0):
		runner.update(1.0 / 60.0)
		await r.physics_frame
	robot.set_meta("runner", runner)
	robot.set_meta("world", world)
	return robot


func _free(robot: Robot) -> void:
	(robot.get_meta("world") as Node).queue_free()


## "Desplazar" no movía al robot del usuario: tenía ruedas de tracción (no se mueven de lado).
## Con mecanum sí se desplaza; con tracción el bloque se salta y lo dice.
func test_strafe_needs_mecanum() -> bool:
	var program := [{"op": "strafe_right", "value": 40.0}]
	var tank := await _run_program({"drive": "drive_traction"}, program, 3.0)
	r.check(absf(tank.global_position.x) < 0.05, "con tracción no se desplaza (x=%.2f)" % tank.global_position.x)
	r.check((tank.get_meta("runner") as AutoProgram).skipped.has(0), "y el bloque queda marcado como saltado")
	_free(tank)
	var mecanum := await _run_program({"drive": "drive_mecanum"}, program, 3.0)
	r.check(mecanum.global_position.x > 0.3, "con mecanum se desplaza a la derecha (x=%.2f)" % mecanum.global_position.x)
	_free(mecanum)
	r.check_eq(AutoProgram.missing_part("strafe_left", PartsCatalog.stats_for({"drive": "drive_traction"})),
		"NEED_STRAFE", "la paleta lo marca en gris")
	return true


## Los bloques nuevos existen solo con la pieza: gancho, sensor de distancia, cámara, garra con color.
func test_blocks_follow_parts() -> bool:
	var base := PartsCatalog.stats_for({"drive": "drive_mecanum"})
	for op: String in ["hook_to", "ascend", "forward_until", "align_sample", "intake_color", "lift", "intake"]:
		r.check(not AutoProgram.missing_part(op, base).is_empty(), "sin piezas, %s no está disponible" % op)
	var full := PartsCatalog.stats_for({"drive": "drive_mecanum", "electronics": "expansion_hub",
		"front_lift": "lift_3", "front_claw": "claw_sensor", "back_hook": "hook_l2", "left_sensor": "distance_sensor",
		"top": "camera"})
	for op: String in ["hook_to", "ascend", "forward_until", "align_sample", "intake_color", "lift", "intake"]:
		r.check(AutoProgram.missing_part(op, full).is_empty(), "con las piezas, %s sí" % op)
	var robot := await _run_program({"drive": "drive_mecanum", "back_hook": "hook_l2"},
		[{"op": "hook_to", "value": 30.0}], 2.0)
	r.check(absf(robot.hook.extension - 0.30) < 0.03, "el bloque Gancho a 30 cm lo sube (%.2f)" % robot.hook.extension)
	r.check(robot.hook.deployed, "y el gancho se despliega")
	_free(robot)
	var sensed := await _run_program({"drive": "drive_mecanum", "left_sensor": "distance_sensor"},
		[{"op": "forward_until", "value": 20.0}], 6.0)
	# Desde z = 0.9 hacia el sumergible: se detiene antes de chocar con su marco.
	r.check(sensed.global_position.z < 0.85 and sensed.global_position.z > 0.5,
		"avanza hasta el sumergible y se detiene (z=%.2f)" % sensed.global_position.z)
	_free(sensed)
	return true


## La prueba del autónomo se detiene a los 30 s: todo se congela y se ve hasta dónde llegó.
func test_practice_stops_at_30_seconds() -> bool:
	var state := r.root.get_node("GameState")
	state.set("program", [{"op": "forward", "value": 300.0}, {"op": "wait", "value": 10.0},
		{"op": "backward", "value": 300.0}, {"op": "wait", "value": 10.0}])
	var workshop: Control = (load(PROGRAMMING_SCENE) as PackedScene).instantiate()
	r.root.add_child(workshop)
	await r._frames(3)
	workshop._run_test()
	for i in int(31.0 * 60.0):
		await r.physics_frame
	r.check(workshop._auto_over, "a los 30 s se acaba la prueba")
	r.check_eq(workshop._test_time, 30.0, "el reloj se queda en 30.0")
	var robot: Robot = workshop._robot
	var frozen_at := robot.global_position
	for i in 60:
		await r.physics_frame
	r.check(robot.global_position.distance_to(frozen_at) < 0.001, "el robot se queda congelado")
	r.check(workshop._status.text.contains("30"), "y el estado dice que terminó")
	workshop.queue_free()
	await r._frames(2)
	return true


## Mover una pieza al otro lado (gratis); defensas en los dos lados con sensor; el gancho
## plegado cabe en el cubo; y consejos de peso.
func test_workshop_moves_and_tips() -> bool:
	var build := {"drive": "drive_mecanum", "electronics": "expansion_hub", "front_lift": "lift_3",
		"front_claw": "claw_wrist", "back_hook": "hook_l2", "left": "bumper", "right": "bumper",
		"left_sensor": "distance_sensor"}
	r.check(PartsCatalog.inspect(build)["cube_ok"], "defensas en los dos lados y un sensor caben en 18 in")
	var garage := RobotGarage.with_build(build)
	r.check_eq(garage.move("front_lift"), "", "el elevador pasa atrás")
	r.check(garage.working.has("back_lift") and garage.working.has("back_claw") and garage.working.has("front_hook"),
		"con todo el brazo, y el gancho pasa adelante")
	r.check_eq(garage.pending_cost(), 0, "moverlo no cuesta")
	r.check_eq(garage.move("left_sensor"), "", "el sensor pasa a la derecha")
	r.check(garage.working.has("right_sensor"), "y queda del lado derecho")
	r.check_eq(PartsCatalog.mirror_socket("drive"), "", "el tren motriz no tiene otro lado")
	# Gancho plegado al empezar: con el tubo en su lugar no sale del cubo de 18 in.
	r.check(RobotHook.BACK + 0.015 <= PartsCatalog.CUBE * 0.5, "el tubo del gancho queda dentro del cubo")
	var heavy := build.merged({"top": "ballast", "left": "bumper_alu", "right": "bumper_alu",
		"gearbox": "gear_speed"}, true)
	var keys := PartsCatalog.advice(heavy).map(func(tip: Array) -> String: return tip[0])
	r.check(keys.has("ENG_TIP_HEAVY"), "un robot pesado recibe el aviso de peso")
	r.check(keys.has("ENG_TIP_TORQUE") and keys.has("ENG_TIP_BALLAST"), "y sugiere torque y quitar el lastre")
	var tank_keys := PartsCatalog.advice({"drive": "drive_traction"}).map(func(tip: Array) -> String: return tip[0])
	r.check(tank_keys.has("ENG_TIP_STRAFE"), "con tracción sugiere mecanum para desplazarse")
	return true


## Los equipos de la IA arman robots legales y varían: no todos los del mismo nivel son iguales.
func test_ai_teams_build_real_robots() -> bool:
	for level: int in TeamProfile.ROBOTS:
		for build: Dictionary in TeamProfile.ROBOTS[level]:
			r.check_eq(PartsCatalog._check_build(build, ""), "", "plantilla legal: %s" % [build.values()])
			r.check(PartsCatalog.inspect(build)["cube_ok"], "cabe en el cubo de 18 in: %s" % [build.values()])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var by_tier := {}
	var drivers: Array[float] = []
	var autos: Array[float] = []
	for i in 200:
		var team := TeamProfile.generate(rng, str(60000 + i), [0.25, 0.25, 0.25, 0.25])
		var sum: Array = by_tier.get(team.tier, [0.0, 0])
		by_tier[team.tier] = [float(sum[0]) + team.contribution, int(sum[1]) + 1]
		drivers.append(team.driver)
		autos.append(team.auto_skill)
		r.check(not team.build.is_empty(), "cada equipo tiene robot")
	var means: Array[float] = []
	for level in 4:
		means.append(float(by_tier[level][0]) / int(by_tier[level][1]))
	r.check(means[0] < means[1] and means[1] < means[2] and means[2] < means[3], "más nivel, más puntos: %s" % [means])
	r.check(drivers.max() - drivers.min() > 0.4, "la habilidad de los drivers varía")
	r.check(autos.max() - autos.min() > 0.8, "y la de programar el autónomo también")
	return true


## «A la vez» (pedido del usuario, 2026-12-18): avanzar + desplazar a la vez hace una diagonal y
## tarda menos que uno tras otro; avanzar mientras baja el brazo; no se juntan dos del mismo mecanismo.
func test_blocks_run_together() -> bool:
	var diagonal := [
		{"op": "backward", "value": 50.0, "with_next": true}, {"op": "strafe_right", "value": 50.0},
		{"op": "wait", "value": 5.0},
	]
	var robot := await _run_program(PartsCatalog.COMPETITIVE_BUILD, diagonal, 2.0)
	var moved := robot.global_position - Vector3(0.0, 0, 0.9)
	r.check(moved.x > 0.4 and moved.z > 0.4, "llega en diagonal (%.2f, %.2f)" % [moved.x, moved.z])
	var runner: AutoProgram = robot.get_meta("runner")
	r.check_eq(runner.index, 2, "a los 2 s ya va en el tercer bloque (los dos primeros corrieron juntos)")
	_free(robot)
	# Sube el brazo mientras se aleja del sumergible (así la garra no topa con la estructura).
	var arm := [{"op": "raise_arm", "value": 30.0, "with_next": true}, {"op": "backward", "value": 40.0}]
	robot = await _run_program(PartsCatalog.COMPETITIVE_BUILD, arm, 2.5)
	r.check(robot.global_position.z > 0.9 + 0.3, "retrocedió (z=%.2f)" % robot.global_position.z)
	r.check(robot.lift_height > 0.25, "mientras subía el brazo (%.2f m)" % robot.lift_height)
	_free(robot)
	var program := [{"op": "lift", "value": 1.0}, {"op": "raise_arm", "value": 5.0}, {"op": "forward", "value": 10.0}]
	r.check(not AutoProgram.can_join(program, 0), "dos del elevador no van a la vez")
	r.check(AutoProgram.can_join(program, 1), "elevador y avanzar sí")
	var with_wait := [{"op": "wait", "value": 1.0}, {"op": "forward", "value": 1.0}]
	r.check(not AutoProgram.can_join(with_wait, 0), "Esperar no se junta")
	r.check_eq(AutoProgram.groups([{"op": "forward", "with_next": true}, {"op": "lift"}, {"op": "wait"}]), [[0, 1], [2]],
		"grupos")
	var plan := AutoStrategy.player_plan(diagonal.slice(0, 2), Vector2.ZERO)
	var one_by_one := [{"op": "backward", "value": 50.0}, {"op": "strafe_right", "value": 50.0}]
	var line := AutoStrategy.player_plan(one_by_one, Vector2.ZERO)
	r.check(float(plan["seconds"]) < float(line["seconds"]), "la junta también cuenta el tiempo ahorrado")
	return true
