class_name RobotDamage
extends RefCounted
## Daño por choques entre robots (pedido del usuario, 2026-12-14). Un golpe fuerte puede
## romper una pieza del lado que recibe el golpe: adelante o atrás, la garra, la corredera,
## el gancho o el elevador; de lado, el sensor o un módulo de ruedas. Las defensas laterales
## (policarbonato o aluminio) protegen su lado. No es una regla del manual: en FTC los
## robots sí se rompen en los choques, y el equipo lo arregla en el pit antes del siguiente
## partido. Choca con cualquiera: rival o compañero. Chocar con el compañero no es falta; dañar
## a un rival embistiéndolo a alta velocidad sí (G421, señal `rammed`).
## Las probabilidades son APROX, pensadas para que pase de vez en cuando, no en cada roce.

signal broke(robot: Robot, socket: String, part_id: String)
## Un robot embistió a alta velocidad a un rival y le rompió algo (G421 del manual).
signal rammed(rammer: Robot, victim: Robot)

## Distancia entre centros a la que los chasis se tocan (la misma que usan los árbitros).
const CONTACT := 0.47
## Velocidad con la que se acercan (m/s) desde la que un choque puede romper algo.
const HARD_HIT := 0.7
## A esta velocidad o más, la probabilidad es la máxima.
const FULL_HIT := 2.0
const MAX_CHANCE := 0.35
## Defensas: cuánto queda de la probabilidad con cada una en ese lado.
const BUMPER_PROTECTION := {"bumper": 0.35, "bumper_alu": 0.15}
const PAIR_COOLDOWN := 1.5
## G421 "This is not combat robotics": embestir a alta velocidad a un rival y dañarlo es falta
## MAYOR (y tarjeta amarilla, que el juego no simula). Cuenta como embestida si el que pega
## venía a esta velocidad o más hacia el otro y más rápido que él.
const RAM_SPEED := 0.8
## Repararla en el pit cuesta esta parte de su precio (refacciones), mínimo MIN_REPAIR.
const REPAIR_SHARE := 0.2
const MIN_REPAIR := 10

var robots: Array[Robot] = []
var rng := RandomNumberGenerator.new()
var _touching := {}
var _cooldown := {}


func update(delta: float, clock: MatchClock) -> void:
	if not clock.is_running() or clock.phase == MatchClock.Phase.TRANSITION:
		return
	for key: String in _cooldown.keys():
		_cooldown[key] = float(_cooldown[key]) - delta
	for i in robots.size():
		for j in range(i + 1, robots.size()):
			_check_pair(robots[i], robots[j])


func _check_pair(a: Robot, b: Robot) -> void:
	var key := "%d_%d" % [a.get_instance_id(), b.get_instance_id()]
	var between := b.global_position - a.global_position
	between.y = 0.0
	var touching := between.length() < CONTACT
	var was: bool = _touching.get(key, false)
	_touching[key] = touching
	if not touching or was or float(_cooldown.get(key, 0.0)) > 0.0:
		return
	_cooldown[key] = PAIR_COOLDOWN
	var normal := between.normalized()
	var closing := (a.linear_velocity - b.linear_velocity).dot(normal)
	if closing < HARD_HIT:
		return
	var a_speed := a.linear_velocity.dot(normal)
	var b_speed := -b.linear_velocity.dot(normal)
	if not hit(a, normal, closing).is_empty():
		_check_ram(b, a, b_speed, a_speed)
	if not hit(b, -normal, closing).is_empty():
		_check_ram(a, b, a_speed, b_speed)


func _check_ram(rammer: Robot, victim: Robot, rammer_speed: float, victim_speed: float) -> void:
	if rammer.alliance != victim.alliance and rammer_speed >= RAM_SPEED and rammer_speed > victim_speed:
		rammed.emit(rammer, victim)


## Un robot recibe un golpe que viene en la dirección `toward` (del robot hacia el otro).
func hit(robot: Robot, toward: Vector3, closing: float) -> String:
	var xform := robot.global_transform if robot.is_inside_tree() else robot.transform
	var side := side_hit(xform, toward)
	var build: Dictionary = robot.stats.parts
	var chance := chance_for(closing) * protection(build, side)
	if build.is_empty() or rng.randf() >= chance:
		return ""
	var socket := pick_part(build, side, robot.broken_parts, rng)
	if socket.is_empty():
		return ""
	robot.break_part(socket, String(build[socket]))
	broke.emit(robot, socket, String(build[socket]))
	return socket


static func chance_for(closing: float) -> float:
	return clampf((closing - HARD_HIT) / (FULL_HIT - HARD_HIT), 0.0, 1.0) * MAX_CHANCE


## Qué lado del robot recibe el golpe: "front", "back", "left" o "right".
static func side_hit(xform: Transform3D, toward: Vector3) -> String:
	var local := xform.basis.inverse() * toward
	if absf(local.z) >= absf(local.x):
		return "front" if local.z < 0.0 else "back"
	return "left" if local.x < 0.0 else "right"


static func protection(build: Dictionary, side: String) -> float:
	if side != "left" and side != "right":
		return 1.0
	return float(BUMPER_PROTECTION.get(String(build.get(side, "")), 1.0))


## Piezas que se pueden romper de ese lado, con su peso: [[lugar, peso], ...].
static func candidates(build: Dictionary, side: String) -> Array:
	var out := []
	var weights := {}
	if side == "front" or side == "back":
		weights = {side + "_claw": 0.45, side + "_slide": 0.25, side + "_hook": 0.2, side + "_lift": 0.1, "drive": 0.1}
	else:
		weights = {side + "_sensor": 0.4, "drive": 0.6}
	for socket: String in weights:
		if build.has(socket):
			out.append([socket, weights[socket]])
	return out


static func pick_part(build: Dictionary, side: String, already: Array, random: RandomNumberGenerator) -> String:
	var options := []
	var total := 0.0
	for option: Array in candidates(build, side):
		if not already.has(option[0]):
			options.append(option)
			total += float(option[1])
	var roll := random.randf() * total
	for option: Array in options:
		roll -= float(option[1])
		if roll <= 0.0:
			return String(option[0])
	return ""


## Lo que pierde el robot con esa pieza rota (en el partido; se arregla en el pit).
static func apply(stats: RobotStats, part_id: String) -> void:
	match PartsCatalog.category_of(part_id):
		"claw":
			stats.grip = 0.45
		"slide":
			stats.extension_max *= 0.4
			stats.extension_speed *= 0.6
		"lift":
			stats.lift_speed *= 0.45
		"hook":
			stats.hook_max_extension *= 0.55
		"drive":
			stats.max_speed *= 0.7
			stats.turn_speed *= 0.75
		"sensor":
			stats.auto_precision -= 0.04


static func repair_cost(part_id: String) -> int:
	return maxi(MIN_REPAIR, int(round(float(PartsCatalog.part(part_id).get("price", 0)) * REPAIR_SHARE)))
