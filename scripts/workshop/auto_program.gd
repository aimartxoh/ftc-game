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
}
const BLOCK_ORDER: Array[String] = [
	"forward", "backward", "strafe_left", "strafe_right", "turn_left", "turn_right",
	"lift", "raise_arm", "lower_arm", "extend_arm", "intake", "release", "wait",
]
const CATEGORY_COLORS := {
	"move": Color(0.22, 0.45, 0.85), "mech": Color(0.92, 0.5, 0.15), "control": Color(0.85, 0.7, 0.15),
}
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


func _init(program_robot: Robot, program: Array) -> void:
	robot = program_robot
	blocks = program.duplicate(true)
	_rng.seed = 90417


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
			elif not skipped.has(index):
				skipped.append(index)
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
	return finished_block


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
	robot.drive_input = Vector2.ZERO
	robot.turn_input = 0.0
	robot.lift_input = 0.0
	robot.extension_input = 0.0
