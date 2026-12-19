class_name FoulReferee
extends RefCounted
## Los árbitros: vigilan el contacto entre robots de alianzas distintas y anotan las faltas
## del Competition Manual de INTO THE DEEP (sección 11.4) que se pueden juzgar en el juego.
## Al marcarla, el HUD muestra el banderín amarillo (señal `foul_called`); los puntos se
## suman al final: cada falta le da puntos a la otra alianza (MENOR = 5, MAYOR = 15; tabla 10-4).
## - G404: en el autónomo, tocar a un robot rival que está en su mitad del campo = MAYOR.
## - G423: inmovilizar (PIN) a un rival más de 5 s = MENOR, y otra MENOR cada 5 s más.
## - G425: tocar a un rival dentro de su zona de red = MAYOR (una por contacto).
## - G426: meterse en la zona de observación del rival = MENOR, y otra cada 5 s.
## - G421: embestir a alta velocidad a un rival y dañarlo = MAYOR (lo detecta RobotDamage).
## - G427: en los últimos 30 s, tocar a un rival en su zona de ascenso = MAYOR y ese robot
##   recibe el ASCENSO NIVEL 3.
## Contacto = chasis a menos de CONTACT de distancia (aproximación del juego).

signal foul_called(foul: Dictionary)

enum Kind { MINOR, MAJOR }

const CONTACT := 0.47
const PIN_SECONDS := 5.0
const ZONE_REPEAT := 5.0
## Un robot está inmovilizado si quiere moverse y casi no avanza.
const PIN_SPEED := 0.15
const NET_ZONE_RADIUS := 0.6

## Faltas anotadas: {"rule", "kind", "alliance" (la que la cometió), "time"}.
var fouls: Array = []
## Robots que reciben el nivel 3 por la regla G427.
var awarded_ascent: Array[Robot] = []
var robots: Array[Robot] = []
var _pin_time := {}
var _touching := {}
var _zone_time := {}


func update(delta: float, clock: MatchClock) -> void:
	if not clock.is_running() or clock.phase == MatchClock.Phase.TRANSITION:
		return
	var now := _elapsed(clock)
	for a: Robot in robots:
		_check_observation_zone(a, delta, now)
		for b: Robot in robots:
			if a.alliance == b.alliance or a.get_instance_id() > b.get_instance_id():
				continue
			_check_pair(a, b, delta, clock, now)


func count(alliance: FieldSpec.Alliance, kind: Kind) -> int:
	var n := 0
	for foul: Dictionary in fouls:
		if foul["alliance"] == alliance and foul["kind"] == kind:
			n += 1
	return n


func _check_pair(a: Robot, b: Robot, delta: float, clock: MatchClock, now: float) -> void:
	var key := "%d_%d" % [a.get_instance_id(), b.get_instance_id()]
	var flat := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z)
	var touching := flat.length() < CONTACT
	var was_touching: bool = _touching.get(key, false)
	_touching[key] = touching
	if not touching:
		_pin_time.erase(key)
		return
	var started := not was_touching
	if clock.phase == MatchClock.Phase.AUTO and started:
		# Quien está en la mitad del otro es quien cruzó (G404).
		for pair: Array in [[a, b], [b, a]]:
			if _on_own_half(pair[1]) and not _on_own_half(pair[0]):
				_add("G404", Kind.MAJOR, pair[0].alliance, now)
	if clock.phase == MatchClock.Phase.TELEOP:
		if started:
			for pair: Array in [[a, b], [b, a]]:
				var victim: Robot = pair[1]
				if _in_own_net_zone(victim):
					_add("G425", Kind.MAJOR, pair[0].alliance, now)
				if clock.time_left <= 30.0 and _in_own_ascent_zone(victim) and not awarded_ascent.has(victim):
					_add("G427", Kind.MAJOR, pair[0].alliance, now)
					awarded_ascent.append(victim)
		_check_pin(key, a, b, delta, now)


## G423: un robot empuja contra el otro (lo quiere atravesar) y el otro no se mueve: lo está
## inmovilizando contra el muro o una estructura. La falta es del que empuja.
func _check_pin(key: String, a: Robot, b: Robot, delta: float, now: float) -> void:
	var pinner: Robot = null
	if _pushes_into(a, b) and _speed(b) < PIN_SPEED:
		pinner = a
	elif _pushes_into(b, a) and _speed(a) < PIN_SPEED:
		pinner = b
	if pinner == null:
		_pin_time.erase(key)
		return
	_pin_time[key] = float(_pin_time.get(key, 0.0)) + delta
	if _pin_time[key] >= PIN_SECONDS:
		_add("G423", Kind.MINOR, pinner.alliance, now)
		_pin_time[key] = 0.0


func _pushes_into(robot: Robot, other: Robot) -> bool:
	if not _wants_to_move(robot):
		return false
	var input := robot.drive_input.limit_length(1.0)
	var push := robot.driver_right * input.x + robot.driver_forward * input.y
	var toward := other.global_position - robot.global_position
	push.y = 0.0
	toward.y = 0.0
	return push.normalized().dot(toward.normalized()) > 0.6


func _check_observation_zone(robot: Robot, delta: float, now: float) -> void:
	var rival := FieldSpec.Alliance.BLUE if robot.alliance == FieldSpec.Alliance.RED else FieldSpec.Alliance.RED
	var key := robot.get_instance_id()
	var pos := robot.global_position
	pos.y = 0.0
	if not FieldSpec.in_observation_zone(pos, rival):
		_zone_time.erase(key)
		return
	if not _zone_time.has(key):
		_zone_time[key] = 0.0
		_add("G426", Kind.MINOR, robot.alliance, now)
	_zone_time[key] = float(_zone_time[key]) + delta
	if _zone_time[key] >= ZONE_REPEAT:
		_zone_time[key] = 0.0
		_add("G426", Kind.MINOR, robot.alliance, now)


## Falta marcada desde fuera (G421, al romperle algo a un rival embistiéndolo).
func call_foul(rule: String, kind: Kind, alliance: FieldSpec.Alliance, clock: MatchClock) -> void:
	_add(rule, kind, alliance, _elapsed(clock))


func _add(rule: String, kind: Kind, alliance: FieldSpec.Alliance, now: float) -> void:
	var foul := {"rule": rule, "kind": kind, "alliance": alliance, "time": now}
	fouls.append(foul)
	foul_called.emit(foul)


## La mitad del campo de cada alianza: la roja es z > 0.
func _on_own_half(robot: Robot) -> bool:
	var local := FieldSpec.mirror(robot.global_position, robot.alliance)
	return local.z > Robot.CHASSIS_SIZE.z * 0.5


func _in_own_net_zone(robot: Robot) -> bool:
	var corner := FieldSpec.net_corner(robot.alliance)
	return Vector2(robot.global_position.x - corner.x, robot.global_position.z - corner.z).length() < NET_ZONE_RADIUS


## Zona de ascenso: junto a sus barras, del lado de afuera del sumergible.
func _in_own_ascent_zone(robot: Robot) -> bool:
	if robot.hook.is_hanging():
		return true
	var rung_x := FieldSpec.rung_x(robot.alliance)
	var outward := (robot.global_position.x - rung_x) * signf(rung_x)
	return outward > -0.05 and outward < 0.6 and absf(robot.global_position.z) < FieldSpec.RUNG_LENGTH * 0.5 + 0.1


func _wants_to_move(robot: Robot) -> bool:
	return robot.drive_input.length() > 0.3


func _speed(robot: Robot) -> float:
	return Vector2(robot.linear_velocity.x, robot.linear_velocity.z).length()


func _elapsed(clock: MatchClock) -> float:
	return clock.time_left
