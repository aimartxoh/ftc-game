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
var index := -1
var done := false
var skipped: Array[int] = []

var _timer := 0.0
var _start_pos := Vector3.ZERO
var _start_yaw := 0.0
var _target := 0.0
var _rng := RandomNumberGenerator.new()
var _ascend_phase := 0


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


func update(delta: float) -> void:
	if done:
		return
	if index < 0:
		_next()
		return
	_timer += delta
	var block: Dictionary = blocks[index]
	var finished_block := _run(block, delta) or _timer > BLOCK_TIMEOUT
	if finished_block:
		_stop()
		_next()


func _next() -> void:
	index += 1
	_timer = 0.0
	if index >= blocks.size():
		done = true
		_stop()
		finished.emit()
		return
	# Cada bloque empieza con los mecanismos quietos (si no, el anterior seguiría moviéndolos).
	robot.lift_input = 0.0
	robot.extension_input = 0.0
	_start_pos = robot.global_position
	_start_yaw = robot.global_rotation.y
	var block: Dictionary = blocks[index]
	var op: String = block["op"]
	var error := _rng.randf_range(-1.0, 1.0) * (1.0 - robot.stats.auto_precision)
	match op:
		"forward", "backward", "strafe_left", "strafe_right":
			_target = float(block["value"]) / 100.0 * (1.0 + error)
		"turn_left", "turn_right":
			_target = deg_to_rad(float(block["value"])) * (1.0 + error * 0.5)
		"lift":
			_target = minf(LIFT_TARGETS[int(block["value"])], robot.stats.lift_max_height)
		"raise_arm":
			_target = minf(robot.lift_height + float(block["value"]) / 100.0, robot.stats.lift_max_height)
		"lower_arm":
			_target = maxf(robot.lift_height - float(block["value"]) / 100.0, 0.0)
		"extend_arm":
			_target = clampf(float(block["value"]) / 100.0, 0.0, robot.stats.extension_max)
		"hook_to":
			_target = clampf(float(block["value"]) / 100.0, 0.0, robot.hook.max_extension())
		"ascend":
			_ascend_phase = 0
			_target = minf(FieldSpec.LOW_RUNG_TOP - RobotHook.BASE_HEIGHT + 0.06, robot.hook.max_extension())
		"forward_until":
			_target = float(block["value"]) / 100.0
		"align_sample":
			_target = _sample_heading()
	if not missing_part(op, robot.stats).is_empty() and not skipped.has(index):
		skipped.append(index)
	block_started.emit(index)


## Ejecuta un paso del bloque. Devuelve true cuando el bloque terminó.
func _run(block: Dictionary, _delta: float) -> bool:
	var op: String = block["op"]
	var heading := Vector3(-sin(_start_yaw), 0, -cos(_start_yaw))
	var side := Vector3(cos(_start_yaw), 0, -sin(_start_yaw))
	var finished_block := true
	match op:
		"forward":
			finished_block = _move(heading)
		"backward":
			finished_block = _move(-heading)
		"strafe_left", "strafe_right":
			if robot.stats.can_strafe:
				finished_block = _move(-side if op == "strafe_left" else side)
		"turn_left", "turn_right":
			finished_block = _turn(_start_yaw + (_target if op == "turn_left" else -_target))
		"lift", "raise_arm", "lower_arm":
			var difference := _target - robot.lift_height
			robot.lift_input = clampf(difference * 8.0, -1.0, 1.0)
			finished_block = absf(difference) < 0.015
		"extend_arm":
			var gap := _target - robot.extension
			robot.extension_input = clampf(gap * 8.0, -1.0, 1.0)
			finished_block = absf(gap) < 0.01 or _timer > 1.5
		"intake":
			robot.try_intake()
			finished_block = _timer > 0.3
		"release":
			robot.release()
			finished_block = _timer > 0.5
		"wait":
			finished_block = _timer >= float(block["value"])
		"hook_to":
			finished_block = robot.hook.side() == 0 or _hook_toward(_target)
		"ascend":
			finished_block = robot.hook.side() == 0 or _run_ascend()
		"forward_until":
			finished_block = _forward_until(heading)
		"align_sample":
			finished_block = is_nan(_target) or _turn(_target)
		"intake_color":
			# El sensor de color rechaza lo que no es de su alianza (ni amarillo): ni lo toma.
			if robot.try_intake() and not robot.held_sample.can_score_for(robot.alliance):
				robot.release()
			finished_block = _timer > 0.3
	if skipped.has(index):
		return true
	return finished_block


func _hook_toward(goal: float) -> bool:
	var gap := goal - robot.hook.extension
	robot.hook.input = clampf(gap * 8.0, -1.0, 1.0)
	return absf(gap) < 0.01 or _timer > 3.0


## Sube el gancho sobre la barra baja y lo baja hasta tocarla (el robot tiene que estar de
## espaldas a la barra, como en el periodo manual).
func _run_ascend() -> bool:
	if _ascend_phase == 0:
		if _hook_toward(_target):
			_ascend_phase = 1
			_timer = 0.0
		return false
	if robot.hook.touches_low_rung():
		robot.hook.input = 0.0
		return true
	return _hook_toward(_target - 0.12)


## Avanza (lento, como con el sensor) hasta tener algo a `_target` m enfrente o 3 m recorridos.
func _forward_until(heading: Vector3) -> bool:
	var space := robot.get_world_3d().direct_space_state
	var front := robot.global_position + heading * (PartsCatalog.BASE_LENGTH * 0.5) + Vector3(0, 0.1, 0)
	var query := PhysicsRayQueryParameters3D.create(front, front + heading * 2.0)
	query.exclude = [robot.get_rid()]
	var hit := space.intersect_ray(query)
	var gap: float = front.distance_to(hit["position"]) if not hit.is_empty() else 2.0
	var travelled := (robot.global_position - _start_pos).dot(heading)
	if gap <= _target or travelled > 3.0:
		robot.drive_input = Vector2.ZERO
		return true
	var speed := clampf((gap - _target) * 2.0, 0.15, 0.5)
	robot.drive_input = Vector2(heading.dot(robot.driver_right), heading.dot(robot.driver_forward)) * speed
	return false


## Rumbo (yaw) para que la garra quede de frente a la muestra propia o amarilla más cercana que
## ve la cámara; NAN si no ve ninguna.
func _sample_heading() -> float:
	var claw_back := robot.stats.claw_side > 0
	var looking := Vector3(-sin(_start_yaw), 0, -cos(_start_yaw)) * (-1.0 if claw_back else 1.0)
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


func _turn(goal: float) -> bool:
	var error := wrapf(goal - robot.global_rotation.y, -PI, PI)
	robot.turn_input = clampf(-error * 2.5, -1.0, 1.0)
	if absf(robot.turn_input) < 0.12:
		robot.turn_input = -signf(error) * 0.12
	return absf(error) < 0.025


func _move(direction: Vector3) -> bool:
	var travelled := (robot.global_position - _start_pos).dot(direction)
	var remaining := _target - travelled
	var speed := clampf(remaining * 3.0, 0.2, 0.8)
	robot.drive_input = Vector2(direction.dot(robot.driver_right), direction.dot(robot.driver_forward)) * speed
	robot.turn_input = 0.0
	return remaining <= 0.01


func _stop() -> void:
	if robot.hook.side() != 0:
		robot.hook.input = 0.0
	robot.drive_input = Vector2.ZERO
	robot.turn_input = 0.0
	robot.lift_input = 0.0
	robot.extension_input = 0.0
