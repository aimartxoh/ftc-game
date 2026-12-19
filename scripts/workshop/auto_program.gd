class_name AutoProgram
extends RefCounted
## Programa del autónomo hecho con bloques (estilo LEGO/Arduino por bloques) y su ejecución.
## Un programa es una lista de bloques: {"op": String, "value": float}.

signal block_started(index: int)
signal finished

## op -> [clave de texto, categoría, valor por defecto, mínimo, máximo, paso]
## Categorías: "move" (azul), "mech" (naranja), "control" (amarillo).
const BLOCKS := {
	"forward": ["BLOCK_FORWARD", "move", 60.0, 1.0, 300.0, 1.0],
	"backward": ["BLOCK_BACKWARD", "move", 30.0, 1.0, 300.0, 1.0],
	"strafe_left": ["BLOCK_STRAFE_LEFT", "move", 30.0, 1.0, 300.0, 1.0],
	"strafe_right": ["BLOCK_STRAFE_RIGHT", "move", 30.0, 1.0, 300.0, 1.0],
	"turn_left": ["BLOCK_TURN_LEFT", "move", 90.0, 5.0, 360.0, 5.0],
	"turn_right": ["BLOCK_TURN_RIGHT", "move", 90.0, 5.0, 360.0, 5.0],
	"lift": ["BLOCK_LIFT", "mech", 2.0, 0.0, 5.0, 1.0],
	"raise_arm": ["BLOCK_RAISE_ARM", "mech", 10.0, 1.0, 125.0, 1.0],
	"lower_arm": ["BLOCK_LOWER_ARM", "mech", 10.0, 1.0, 125.0, 1.0],
	## Corredera horizontal: posición absoluta en cm (0 = recogida).
	"extend_arm": ["BLOCK_EXTEND_ARM", "mech", 20.0, 0.0, 30.0, 1.0],
	"intake": ["BLOCK_INTAKE", "mech", 0.0, 0.0, 0.0, 0.0],
	"release": ["BLOCK_RELEASE", "mech", 0.0, 0.0, 0.0, 0.0],
	"wait": ["BLOCK_WAIT", "control", 1.0, 0.25, 10.0, 0.25],
	## Gancho: tubo a una altura (cm sobre lo recogido) y "ascender": subirlo sobre la barra baja
	## y bajarlo hasta tocarla (nivel 1 = 3 puntos al final del autónomo).
	"hook_to": ["BLOCK_HOOK_TO", "mech", 30.0, 0.0, 85.0, 1.0],
	"ascend": ["BLOCK_ASCEND", "mech", 0.0, 0.0, 0.0, 0.0],
	## Sensores: avanzar hasta quedar a X cm de lo que haya enfrente (sensor de distancia),
	## girar hacia la muestra más cercana (cámara) y recoger solo muestras propias (garra con
	## sensor de color).
	"forward_until": ["BLOCK_FORWARD_UNTIL", "sense", 15.0, 3.0, 150.0, 1.0],
	"align_sample": ["BLOCK_ALIGN_SAMPLE", "sense", 0.0, 0.0, 0.0, 0.0],
	"intake_color": ["BLOCK_INTAKE_COLOR", "sense", 0.0, 0.0, 0.0, 0.0],
}
const BLOCK_ORDER: Array[String] = [
	"forward", "backward", "strafe_left", "strafe_right", "turn_left", "turn_right",
	"lift", "raise_arm", "lower_arm", "extend_arm", "intake", "release", "hook_to", "ascend",
	"forward_until", "align_sample", "intake_color", "wait",
]
## Mecanismo de cada bloque (para «al mismo tiempo»; ver can_join).
const SUBSYSTEMS := {
	"forward": "drive", "backward": "drive", "strafe_left": "drive", "strafe_right": "drive",
	"forward_until": "drive", "turn_left": "turn", "turn_right": "turn", "align_sample": "turn",
	"lift": "lift", "raise_arm": "lift", "lower_arm": "lift", "extend_arm": "slide",
	"intake": "claw", "release": "claw", "intake_color": "claw", "hook_to": "hook", "ascend": "hook",
}
const CATEGORY_COLORS := {
	"move": Color(0.22, 0.45, 0.85), "mech": Color(0.92, 0.5, 0.15), "control": Color(0.85, 0.7, 0.15),
	"sense": Color(0.18, 0.75, 0.62),
}
## Lo que el robot necesita tener montado para cada bloque (ver missing_part).
const NEEDS := {
	"strafe_left": "strafe", "strafe_right": "strafe", "lift": "lift", "raise_arm": "lift",
	"lower_arm": "lift", "extend_arm": "slide", "intake": "claw", "release": "claw",
	"hook_to": "hook", "ascend": "hook", "forward_until": "distance", "align_sample": "camera",
	"intake_color": "color_claw",
}
## La cámara ve muestras hasta esta distancia (m) y dentro de este ángulo a cada lado.
const CAMERA_RANGE := 1.6
const CAMERA_HALF_ANGLE := deg_to_rad(70.0)
## Alturas del bloque "lift": 0 abajo, 1 canasta baja, 2 canasta alta (o lo máximo que llegue),
## 3 barra alta y 4 barra baja (la garra queda 4 cm arriba de la barra: al bajar se cuelga),
## 5 pared (a la altura de los especímenes que cuelga el human player).
const LIFT_TARGETS := [0.0, 0.7, 99.0, 0.60, 0.27, 0.19]
const BLOCK_TIMEOUT := 6.0

## Ejemplo para el robot rojo: sube el espécimen precargado sobre la barra alta, avanza hasta
## que el clip queda pegado a la barra, baja el brazo 10 cm para que el clip la toque y se
## cuelgue (10 puntos); luego baja el elevador y se estaciona en la zona de observación
## (3 puntos al final del autónomo).
const EXAMPLE := [
	{"op": "strafe_left", "value": 45.0},
	{"op": "lift", "value": 3.0},
	{"op": "forward", "value": 71.0},
	{"op": "lower_arm", "value": 10.0},
	{"op": "backward", "value": 73.0},
	{"op": "lift", "value": 0.0},
	{"op": "strafe_right", "value": 121.0},
]
## Ejemplo anterior: muestra roja de la marca más cercana a la canasta alta.
const EXAMPLE_BASKET := [
	{"op": "release", "value": 0.0},
	{"op": "forward", "value": 43.0},
	{"op": "strafe_right", "value": 41.0},
	{"op": "intake", "value": 0.0},
	{"op": "strafe_right", "value": 55.0},
	{"op": "forward", "value": 258.0},
	{"op": "lift", "value": 2.0},
	{"op": "release", "value": 0.0},
	{"op": "wait", "value": 0.5},
	{"op": "lift", "value": 0.0},
]

var robot: Robot
var blocks: Array = []
## Primer bloque del paso que corre (un paso son los bloques unidos con «al mismo tiempo»).
var index := -1
## Índices de todos los bloques que corren ahora mismo.
var active: Array[int] = []
var done := false
var skipped: Array[int] = []

var _tasks: Array[Dictionary] = []
var _next_index := 0
var _rng := RandomNumberGenerator.new()


func _init(program_robot: Robot, program: Array) -> void:
	robot = program_robot
	blocks = program.duplicate(true)
	_rng.seed = 90417


## Qué le falta al robot (`stats` del taller) para correr `op`: clave de texto, o "" si puede.
static func missing_part(op: String, stats: RobotStats) -> String:
	var need := String(NEEDS.get(op, ""))
	if need.is_empty():
		return ""
	var parts := stats.parts.values()
	var has := {
		"strafe": stats.can_strafe, "lift": stats.lift_stages > 0, "slide": stats.extension_max > 0.0,
		"claw": stats.has_claw, "hook": stats.hook_side != 0, "distance": parts.has("distance_sensor"),
		"camera": parts.has("camera") or parts.has("camera_apriltag"), "color_claw": parts.has("claw_sensor"),
	}
	return "" if has[need] else "NEED_" + need.to_upper()


static func make_block(op: String) -> Dictionary:
	return {"op": op, "value": float(BLOCKS[op][2])}


## Mecanismo que usa cada bloque. Dos bloques al mismo tiempo no pueden usar el mismo, salvo dos
## de movimiento (avanzar + desplazar = diagonal) o moverse y girar (gira mientras avanza).
static func subsystem(op: String) -> String:
	return String(SUBSYSTEMS.get(op, op))


## Si el bloque `i` se puede unir con el siguiente («al mismo tiempo»): no comparten mecanismo
## con ninguno del grupo, salvo varios de movimiento (se suman: diagonal).
static func can_join(program: Array, i: int) -> bool:
	if i + 1 >= program.size():
		return false
	var start := i
	while start > 0 and bool(program[start - 1].get("with_next", false)):
		start -= 1
	var next_sub := subsystem(String(program[i + 1]["op"]))
	if next_sub == "wait":
		return false
	for k in range(start, i + 1):
		var sub := subsystem(String(program[k]["op"]))
		if sub == "wait":
			return false
		if sub == next_sub and sub != "drive":
			return false
	return true


## Grupos de índices que corren a la vez (bloques unidos con «with_next»).
static func groups(program: Array) -> Array:
	var result := []
	var current := []
	for i in program.size():
		current.append(i)
		if not bool(program[i].get("with_next", false)) or i == program.size() - 1:
			result.append(current)
			current = []
	return result


func update(delta: float) -> void:
	if done:
		return
	if _tasks.is_empty():
		_next()
		return
	var drive := Vector2.ZERO
	var turning := false
	var all_done := true
	for task: Dictionary in _tasks:
		if task["done"]:
			continue
		task["timer"] = float(task["timer"]) + delta
		var finished_block := _run(task) or float(task["timer"]) > BLOCK_TIMEOUT
		drive += task.get("drive", Vector2.ZERO)
		turning = turning or task.has("turn")
		if task.has("turn"):
			robot.turn_input = float(task["turn"])
		if finished_block:
			task["done"] = true
			_stop_part(subsystem(String(task["block"]["op"])))
		else:
			all_done = false
	# Los movimientos del paso se suman (avanzar + desplazar = diagonal) sin pasar de la potencia máxima.
	robot.drive_input = drive.limit_length(1.0)
	if not turning:
		robot.turn_input = 0.0
	if all_done:
		_stop()
		_next()


func _next() -> void:
	_tasks.clear()
	active.clear()
	if _next_index >= blocks.size():
		done = true
		_stop()
		finished.emit()
		return
	index = _next_index
	# Cada paso empieza con los mecanismos quietos (si no, el anterior seguiría moviéndolos).
	robot.lift_input = 0.0
	robot.extension_input = 0.0
	var i := _next_index
	while i < blocks.size():
		_tasks.append(_start_task(i))
		active.append(i)
		var linked := bool(blocks[i].get("with_next", false))
		i += 1
		if not linked:
			break
	_next_index = i
	for each: int in active:
		block_started.emit(each)


func _start_task(i: int) -> Dictionary:
	var block: Dictionary = blocks[i]
	var op: String = block["op"]
	var task := {
		"block": block, "index": i, "timer": 0.0, "done": false, "target": 0.0, "ascend_phase": 0,
		"start_pos": robot.global_position, "start_yaw": robot.global_rotation.y,
	}
	var error := _rng.randf_range(-1.0, 1.0) * (1.0 - robot.stats.auto_precision)
	match op:
		"forward", "backward", "strafe_left", "strafe_right":
			task["target"] = float(block["value"]) / 100.0 * (1.0 + error)
		"turn_left", "turn_right":
			task["target"] = deg_to_rad(float(block["value"])) * (1.0 + error * 0.5)
		"lift":
			task["target"] = minf(LIFT_TARGETS[int(block["value"])], robot.stats.lift_max_height)
		"raise_arm":
			task["target"] = minf(robot.lift_height + float(block["value"]) / 100.0, robot.stats.lift_max_height)
		"lower_arm":
			task["target"] = maxf(robot.lift_height - float(block["value"]) / 100.0, 0.0)
		"extend_arm":
			task["target"] = clampf(float(block["value"]) / 100.0, 0.0, robot.stats.extension_max)
		"hook_to":
			task["target"] = clampf(float(block["value"]) / 100.0, 0.0, robot.hook.max_extension())
		"ascend":
			task["target"] = minf(FieldSpec.LOW_RUNG_TOP - RobotHook.BASE_HEIGHT + 0.06, robot.hook.max_extension())
		"forward_until":
			task["target"] = float(block["value"]) / 100.0
		"align_sample":
			task["target"] = _sample_heading(task)
	if not missing_part(op, robot.stats).is_empty() and not skipped.has(i):
		skipped.append(i)
	return task


## Ejecuta un paso de un bloque. Devuelve true cuando el bloque terminó. Lo que pide al chasis lo
## deja en task["drive"] / task["turn"] (se suma con los demás bloques del paso).
func _run(task: Dictionary) -> bool:
	var block: Dictionary = task["block"]
	var op: String = block["op"]
	var yaw := float(task["start_yaw"])
	var heading := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var timer := float(task["timer"])
	var target := float(task["target"])
	task.erase("drive")
	task.erase("turn")
	var finished_block := true
	if skipped.has(int(task["index"])):
		return true
	match op:
		"forward":
			finished_block = _move(task, heading)
		"backward":
			finished_block = _move(task, -heading)
		"strafe_left", "strafe_right":
			if robot.stats.can_strafe:
				finished_block = _move(task, -side if op == "strafe_left" else side)
		"turn_left", "turn_right":
			finished_block = _turn(task, yaw + (target if op == "turn_left" else -target))
		"lift", "raise_arm", "lower_arm":
			var difference := target - robot.lift_height
			robot.lift_input = clampf(difference * 8.0, -1.0, 1.0)
			finished_block = absf(difference) < 0.015
		"extend_arm":
			var gap := target - robot.extension
			robot.extension_input = clampf(gap * 8.0, -1.0, 1.0)
			finished_block = absf(gap) < 0.01 or timer > 1.5
		"intake":
			robot.try_intake()
			finished_block = timer > 0.3
		"release":
			robot.release()
			finished_block = timer > 0.5
		"wait":
			finished_block = timer >= float(block["value"])
		"hook_to":
			finished_block = robot.hook.side() == 0 or _hook_toward(target, timer)
		"ascend":
			finished_block = robot.hook.side() == 0 or _run_ascend(task)
		"forward_until":
			finished_block = _forward_until(task, heading)
		"align_sample":
			finished_block = is_nan(target) or _turn(task, target)
		"intake_color":
			# El sensor de color rechaza lo que no es de su alianza (ni amarillo): ni lo toma.
			if robot.try_intake() and not robot.held_sample.can_score_for(robot.alliance):
				robot.release()
			finished_block = timer > 0.3
	return finished_block


func _hook_toward(goal: float, timer: float) -> bool:
	var gap := goal - robot.hook.extension
	robot.hook.input = clampf(gap * 8.0, -1.0, 1.0)
	return absf(gap) < 0.01 or timer > 3.0


## Sube el gancho sobre la barra baja y lo baja hasta tocarla (el robot tiene que estar de
## espaldas a la barra, como en el periodo manual).
func _run_ascend(task: Dictionary) -> bool:
	var target := float(task["target"])
	if int(task["ascend_phase"]) == 0:
		if _hook_toward(target, float(task["timer"])):
			task["ascend_phase"] = 1
			task["timer"] = 0.0
		return false
	if robot.hook.touches_low_rung():
		robot.hook.input = 0.0
		return true
	return _hook_toward(target - 0.12, float(task["timer"]))


## Avanza (lento, como con el sensor) hasta tener algo a `target` m enfrente o 3 m recorridos.
func _forward_until(task: Dictionary, heading: Vector3) -> bool:
	var space := robot.get_world_3d().direct_space_state
	var front := robot.global_position + heading * (PartsCatalog.BASE_LENGTH * 0.5) + Vector3(0, 0.1, 0)
	var query := PhysicsRayQueryParameters3D.create(front, front + heading * 2.0)
	query.exclude = [robot.get_rid()]
	var hit := space.intersect_ray(query)
	var gap: float = front.distance_to(hit["position"]) if not hit.is_empty() else 2.0
	var target := float(task["target"])
	var travelled := (robot.global_position - (task["start_pos"] as Vector3)).dot(heading)
	if gap <= target or travelled > 3.0:
		return true
	var speed := clampf((gap - target) * 2.0, 0.15, 0.5)
	task["drive"] = Vector2(heading.dot(robot.driver_right), heading.dot(robot.driver_forward)) * speed
	return false


## Rumbo (yaw) para que la garra quede de frente a la muestra propia o amarilla más cercana que
## ve la cámara; NAN si no ve ninguna.
func _sample_heading(task: Dictionary) -> float:
	var claw_back := robot.stats.claw_side > 0
	var yaw := float(task["start_yaw"])
	var looking := Vector3(-sin(yaw), 0, -cos(yaw)) * (-1.0 if claw_back else 1.0)
	var best := NAN
	var best_distance := CAMERA_RANGE
	for node: Node in robot.get_tree().get_nodes_in_group("samples"):
		var sample := node as GameSample
		if sample == null or sample.held or sample.scored or sample.hung or not sample.can_score_for(robot.alliance):
			continue
		var to := sample.global_position - robot.global_position
		to.y = 0.0
		if to.length() > best_distance or looking.angle_to(to) > CAMERA_HALF_ANGLE:
			continue
		best_distance = to.length()
		var face := to if not claw_back else -to
		best = atan2(-face.x, -face.z)
	return best


func _turn(task: Dictionary, goal: float) -> bool:
	var error := wrapf(goal - robot.global_rotation.y, -PI, PI)
	var turn := clampf(-error * 2.5, -1.0, 1.0)
	if absf(turn) < 0.12:
		turn = -signf(error) * 0.12
	var reached := absf(error) < 0.025
	task["turn"] = 0.0 if reached else turn
	return reached


## La dirección queda fija en el campo desde que empezó el bloque: si al mismo tiempo gira, sigue
## yendo hacia el mismo lado (como el manejo "field centric" de los equipos reales).
func _move(task: Dictionary, direction: Vector3) -> bool:
	var travelled := (robot.global_position - (task["start_pos"] as Vector3)).dot(direction)
	var remaining := float(task["target"]) - travelled
	if remaining <= 0.01:
		return true
	var speed := clampf(remaining * 3.0, 0.2, 0.8)
	task["drive"] = Vector2(direction.dot(robot.driver_right), direction.dot(robot.driver_forward)) * speed
	return false


## Detiene solo el mecanismo de un bloque que terminó (los demás del paso siguen).
func _stop_part(part: String) -> void:
	match part:
		"lift":
			robot.lift_input = 0.0
		"slide":
			robot.extension_input = 0.0
		"hook":
			if robot.hook.side() != 0:
				robot.hook.input = 0.0


func _stop() -> void:
	if robot.hook.side() != 0:
		robot.hook.input = 0.0
	robot.drive_input = Vector2.ZERO
	robot.turn_input = 0.0
	robot.lift_input = 0.0
	robot.extension_input = 0.0
