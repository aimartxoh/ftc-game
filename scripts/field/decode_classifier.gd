class_name DecodeClassifier
extends Node
## Clasificador de una alianza en CIFRA (temporada 2): lleva la cuenta de lo que pasa por el
## SQUARE y de lo que hay en la rampa. Todo lo mueve la física (la pelota rueda del embudo de la
## portería a la rampa y se forma contra la compuerta); aquí solo se decide si una pelota que sale
## por el SQUARE es CLASSIFIED (cabe en la rampa: hay menos de 9) u OVERFLOW (la rampa está llena:
## se sube sobre la fila y rueda por encima de la compuerta hacia el túnel), como en el manual 10.5.

signal scored(alliance: FieldSpec.Alliance, event: String, ball: GameArtifact)

const RESTING_SPEED := 0.05
## Velocidad a la que rueda una pelota de OVERFLOW sobre la fila (APROX).
const OVERFLOW_SPEED := 0.9

var alliance: FieldSpec.Alliance = FieldSpec.Alliance.RED
var field: DecodeFieldBuilder
## Pelotas que pasaron por el SQUARE en todo el partido (para el RP de GOAL).
var through_square := 0
var gate_open := false
var _square: Area3D
## Pelotas de OVERFLOW que todavía van sobre la fila (se guían hasta pasar la compuerta).
var _overflowing: Array[GameArtifact] = []


func setup(builder: DecodeFieldBuilder, which: FieldSpec.Alliance, square: Area3D) -> void:
	field = builder
	alliance = which
	_square = square
	_square.body_entered.connect(_on_square)


## Pelotas sobre la rampa (en el carril, por debajo de la altura de la fila), de la compuerta hacia arriba.
func ramp_balls() -> Array[GameArtifact]:
	var result: Array[GameArtifact] = []
	for node: Node in get_tree().get_nodes_in_group("artifacts"):
		var ball := node as GameArtifact
		if ball.held or ball.classified == "overflow":
			continue
		if on_ramp(ball.global_position):
			result.append(ball)
	result.sort_custom(func(x: GameArtifact, y: GameArtifact) -> bool: return x.global_position.x > y.global_position.x)
	return result


func on_ramp(pos: Vector3) -> bool:
	var s := DecodeSpec.side(alliance)
	var wall := DecodeSpec.ramp_wall_z(alliance)
	var inside_z := (pos.z - wall) * s >= 0.0 and (pos.z - wall) * s <= DecodeFieldBuilder.RAMP_WIDTH + 0.01
	var inside_x := pos.x >= DecodeSpec.ramp_start_x() - 0.12 and pos.x <= DecodeSpec.gate_x() + 0.02
	var floor_y := DecodeFieldBuilder.ramp_floor_y(pos.x)
	return inside_z and inside_x and pos.y < floor_y + DecodeSpec.ARTIFACT_DIAMETER * 0.9


## Colores de la rampa desde la compuerta ("PGP…"), para el patrón.
func ramp_colors() -> String:
	var text := ""
	for ball: GameArtifact in ramp_balls():
		text += ball.color
	return text.substr(0, DecodeSpec.RAMP_CAPACITY)


func pattern_points(motif: String) -> int:
	return DecodeRules.pattern_points(ramp_colors(), motif)


func set_gate_open(open: bool) -> void:
	gate_open = open
	field.set_gate_open(alliance, open)


func _on_square(body: Node) -> void:
	var ball := body as GameArtifact
	if ball == null or ball.classified != "" or ball.held:
		return
	# Las que ya están formadas cuentan; la que entra todavía no (por eso ramp_balls excluye esta).
	var count := 0
	for other: GameArtifact in ramp_balls():
		if other != ball:
			count += 1
	var event := DecodeRules.classify(count)
	ball.classified = event
	through_square += 1
	if event == "overflow":
		# Sube sobre la fila y sigue: pasa por encima de la compuerta (cae al túnel secreto rival).
		var x := ball.global_position.x
		var lane_z := DecodeSpec.ramp_wall_z(alliance) + DecodeFieldBuilder.RAMP_WIDTH * 0.5 * DecodeSpec.side(alliance)
		var top_y := DecodeFieldBuilder.ramp_floor_y(x) + DecodeSpec.ARTIFACT_RADIUS + DecodeSpec.ARTIFACT_DIAMETER * 0.98
		ball.global_position = Vector3(x, top_y, lane_z)
		_overflowing.append(ball)
	scored.emit(alliance, event, ball)


## La de OVERFLOW rueda sobre las pelotas de la fila: en la física la fila de esferas la frena y
## a veces la deja quieta encima, así que se le da el empujón que le da la pendiente real hasta que
## pasa la compuerta (luego cae al túnel por su cuenta).
func _physics_process(_delta: float) -> void:
	for ball: GameArtifact in _overflowing.duplicate():
		if not is_instance_valid(ball) or ball.held or ball.global_position.x > DecodeSpec.gate_x() + 0.06:
			_overflowing.erase(ball)
			continue
		var v := ball.linear_velocity
		var lane_z := DecodeSpec.ramp_wall_z(alliance) + DecodeFieldBuilder.RAMP_WIDTH * 0.5 * DecodeSpec.side(alliance)
		# Centrada sobre la fila (si se va de lado se mete entre la fila y la baranda y se atora).
		var pull := (lane_z - ball.global_position.z) * 6.0
		ball.linear_velocity = Vector3(maxf(v.x, OVERFLOW_SPEED), v.y, pull)
