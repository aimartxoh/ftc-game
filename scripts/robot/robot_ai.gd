class_name RobotAI
extends RefCounted
## Piloto automático sencillo para los robots que no maneja el jugador:
## busca una muestra válida, la recoge, la lleva a su canasta alta, la suelta y repite.
## En los últimos segundos se va a estacionar. Pensado para dar vida al mockup, no para ganar.

enum State { SEEK, APPROACH, TO_BASKET, LIFT, DROP, LOWER, PARK }

const ENDGAME_PARK_SECONDS := 12.0
const GRAB_DISTANCE := 0.05
const STUCK_SECONDS := 2.5
const BLACKLIST_SECONDS := 12.0
## Distancia extra para rodear el sumergible (medio robot y un margen).
const SUBMERSIBLE_CLEARANCE := 0.35

## Muestras que ya persigue algún robot, para que no vayan dos a la misma.
static var claimed: Dictionary[GameSample, RobotAI] = {}

var robot: Robot
var samples: Array[GameSample]
var basket: ScoringZone
var park_point: Vector3
var state := State.SEEK
## En el autónomo solo va por muestras con x menor que esto: deja libre el carril del
## programa del jugador (los equipos de una alianza se reparten el campo en el autónomo).
var auto_lane_max_x := INF

var _target: GameSample
var _timer := 0.0
var _stuck_timer := 0.0
var _blacklist: Dictionary[GameSample, float] = {}
var _rng := RandomNumberGenerator.new()
var _in_auto := false


func _init(ai_robot: Robot, all_samples: Array[GameSample], own_basket: ScoringZone, own_park: Vector3) -> void:
	robot = ai_robot
	samples = all_samples
	basket = own_basket
	park_point = own_park
	_rng.seed = hash(robot.name)


func update(delta: float, clock: MatchClock) -> void:
	_timer += delta
	_in_auto = clock.phase == MatchClock.Phase.AUTO
	for sample: GameSample in _blacklist.keys():
		_blacklist[sample] -= delta
		if _blacklist[sample] <= 0.0:
			_blacklist.erase(sample)
	if clock.phase == MatchClock.Phase.TELEOP and clock.time_left <= ENDGAME_PARK_SECONDS and state != State.PARK:
		_release_claim()
		if robot.held_sample:
			robot.release()
		_set_state(State.PARK)

	match state:
		State.SEEK:
			_stop()
			_target = _pick_sample()
			if _target:
				claimed[_target] = self
				_set_state(State.APPROACH)
		State.APPROACH:
			_approach()
		State.TO_BASKET:
			# Con carril limitado, el compañero guarda la muestra hasta el periodo manual.
			if _in_auto and auto_lane_max_x < INF:
				_stop()
				return
			var stand := _basket_stand_point()
			var waypoint := _around_submersible(stand)
			if waypoint != stand:
				_drive_to(waypoint, stand, 0.08)
			elif _drive_to(stand, basket.global_position, 0.03):
				_set_state(State.LIFT)
		State.LIFT:
			_stop()
			robot.lift_input = 1.0
			if robot.lift_height >= robot.stats.lift_max_height - 0.01:
				robot.lift_input = 0.0
				robot.release()
				_set_state(State.DROP)
		State.DROP:
			_stop()
			if _timer > 0.6:
				_set_state(State.LOWER)
		State.LOWER:
			_stop()
			robot.lift_input = -1.0
			robot.drive_input = _to_driver_frame(-_forward()) * 0.3
			if robot.lift_height <= 0.0:
				robot.lift_input = 0.0
				_set_state(State.SEEK)
		State.PARK:
			robot.lift_input = -1.0
			_drive_to(park_point, park_point + _forward(), 0.05)


func _approach() -> void:
	if _target == null or not is_instance_valid(_target) or _target.held or _target.scored:
		_release_claim()
		_set_state(State.SEEK)
		return
	var to_sample := _target.global_position - robot.global_position
	to_sample.y = 0.0
	var dir := to_sample.normalized()
	var stand := _target.global_position - dir * robot.stats.intake_reach
	_drive_to(stand, _target.global_position, 0.0)
	var claw := robot.claw_position()
	var gap := Vector2(claw.x - _target.global_position.x, claw.z - _target.global_position.z).length()
	if gap < GRAB_DISTANCE and robot.try_intake():
		_release_claim()
		_set_state(State.TO_BASKET)
	elif _timer > 6.0 or _is_stuck():
		_blacklist[_target] = BLACKLIST_SECONDS
		_release_claim()
		_set_state(State.SEEK)


func _pick_sample() -> GameSample:
	var best: GameSample = null
	var best_cost := INF
	for sample: GameSample in samples:
		if sample.held or sample.scored or sample.on_wall or not sample.can_score_for(robot.alliance):
			continue
		if claimed.has(sample) or _blacklist.has(sample) or not _reachable(sample.global_position):
			continue
		if _in_auto and sample.global_position.x > auto_lane_max_x:
			continue
		var cost := robot.global_position.distance_to(sample.global_position) + _rng.randf() * 0.3
		if cost < best_cost:
			best_cost = cost
			best = sample
	return best


## Las muestras del centro del sumergible quedan fuera del alcance del brazo.
func _reachable(pos: Vector3) -> bool:
	var half_l := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5
	var half_w := FieldSpec.SUBMERSIBLE_ZONE.y * 0.5
	var inside := absf(pos.x) < half_l and absf(pos.z) < half_w
	if not inside:
		return absf(pos.x) < FieldSpec.HALF - 0.15 and absf(pos.z) < FieldSpec.HALF - 0.15
	var edge_distance := minf(half_l - absf(pos.x), half_w - absf(pos.z))
	return edge_distance < robot.stats.intake_reach - 0.22


## Si el camino recto cruza el sumergible de un lado al otro, primero va a un punto al costado.
func _around_submersible(point: Vector3) -> Vector3:
	var half_l := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5 + SUBMERSIBLE_CLEARANCE
	var half_w := FieldSpec.SUBMERSIBLE_ZONE.y * 0.5
	var pos := robot.global_position
	var opposite_sides := signf(pos.z) != signf(point.z) and absf(pos.z) > half_w and absf(point.z) > half_w
	if opposite_sides and absf(pos.x) < half_l:
		var side := signf(point.x) if absf(point.x) > 0.01 else 1.0
		return Vector3(side * (half_l + 0.05), 0.0, pos.z)
	return point


func _basket_stand_point() -> Vector3:
	var b := basket.global_position
	var into_field := Vector3(0, 0, -signf(b.z))
	return Vector3(b.x, 0.0, b.z) + into_field * robot.stats.intake_reach


## Conduce hacia `point` mirando hacia `face`. Devuelve true al llegar y estar alineado.
func _drive_to(point: Vector3, face: Vector3, tolerance: float) -> bool:
	var to_point := point - robot.global_position
	to_point.y = 0.0
	var to_face := face - robot.global_position
	to_face.y = 0.0
	var yaw_error := _forward().signed_angle_to(to_face.normalized(), Vector3.UP) if to_face.length() > 0.01 else 0.0
	robot.turn_input = clampf(-yaw_error * 2.5, -1.0, 1.0)
	var distance := to_point.length()
	var speed := clampf(distance * 3.0, 0.15, 1.0)
	robot.drive_input = _to_driver_frame(to_point.normalized() * speed) if distance > tolerance else Vector2.ZERO
	return distance <= maxf(tolerance, 0.03) and absf(yaw_error) < 0.08


func _to_driver_frame(world: Vector3) -> Vector2:
	return Vector2(world.dot(robot.driver_right), world.dot(robot.driver_forward))


func _forward() -> Vector3:
	var forward := -robot.global_basis.z
	forward.y = 0.0
	return forward.normalized()


func _is_stuck() -> bool:
	var moving := Vector2(robot.linear_velocity.x, robot.linear_velocity.z).length() > 0.05
	var wants_to := robot.drive_input.length() > 0.2
	_stuck_timer = 0.0 if moving or not wants_to else _stuck_timer + robot.get_physics_process_delta_time()
	return _stuck_timer > STUCK_SECONDS


func _stop() -> void:
	robot.drive_input = Vector2.ZERO
	robot.turn_input = 0.0


func _set_state(new_state: State) -> void:
	state = new_state
	_timer = 0.0
	_stuck_timer = 0.0


func _release_claim() -> void:
	if _target and claimed.get(_target) == self:
		claimed.erase(_target)
	_target = null
