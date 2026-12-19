class_name RobotAI
extends RefCounted
## Piloto automático de los robots que no maneja el jugador:
## busca una muestra válida, la recoge, la lleva a su canasta alta, la suelta y repite.
## Al final hace lo que planea su equipo (estacionarse o colgarse, ver AiEndgame).
## Cada equipo tiene un perfil (TeamProfile.ai_params): velocidad, pausas entre ciclos, fallos
## al recoger, cuántas muestras mete en el autónomo, plan del final y qué tanto defiende.

enum State { SEEK, APPROACH, TO_BASKET, LIFT, OVER_BASKET, DROP, LOWER, PARK, AUTO_DONE, DEFEND, BACKOFF }

const GRAB_DISTANCE := 0.05
const STUCK_SECONDS := 2.5
const BLACKLIST_SECONDS := 12.0
## Distancia extra para rodear el sumergible (medio robot y un margen).
const SUBMERSIBLE_CLEARANCE := 0.35
## Antes de subir el brazo se queda así de lejos de la canasta, para que la garra suba por
## fuera y luego avance por encima del borde (si no, la garra atravesaría la canasta).
const BASKET_CLEARANCE := 0.2
## Distancia del centro del robot al borde del sumergible cuando toma muestras de adentro
## (medio chasis + margen para no chocar con la barrera ni los postes).
const SUBMERSIBLE_STANDOFF := 0.25
## Si un estado dura más que esto, algo se trabó: suelta todo y vuelve a empezar.
const WATCHDOG_SECONDS := 15.0
## Cuánto retrocede (s) cuando se atora contra otro robot o la pared, antes de reintentar.
const BACKOFF_SECONDS := 0.9
## Si el autónomo del jugador corre (acordado en la junta): distancia a la que el compañero no
## se le acerca, radio alrededor de su recorrido y cuántos segundos hacia adelante se respeta.
const YIELD_DISTANCE := 0.75
const KEEP_OUT_RADIUS := 0.55
const YIELD_LOOKAHEAD := 3.0

## Muestras que ya persigue algún robot, para que no vayan dos a la misma.
static var claimed: Dictionary[GameSample, RobotAI] = {}
## Qué robot está usando cada canasta: el otro espera a un lado (si no, lo empujaba contra el muro).
static var basket_users: Dictionary[ScoringZone, RobotAI] = {}

var robot: Robot
var samples: Array[GameSample]
var basket: ScoringZone
var park_point: Vector3
var state := State.SEEK
## Rutina de autónomo de su equipo (ver AutoStrategy): zona del campo donde busca muestras
## (en la vista de su alianza; vacía = todo el campo), espera inicial, cuántas muestras mete,
## si se estaciona al terminar y si guarda la muestra hasta el manual para no estorbar.
var auto_zone := Rect2()
var auto_delay := 0.0
var auto_cycles := -1
var auto_park := false
var auto_hold := false
## Robot del jugador al que se le cede el paso en el autónomo (null = nadie) y su recorrido
## previsto: (x, z, segundo) en coordenadas del campo.
var yield_to: Robot = null
var keep_out: Array[Vector3] = []
## Perfil del equipo (ver TeamProfile.ai_params). Vacío = robot fuerte por defecto.
var profile := {}
## En el autónomo, después de un choque el robot ya no sabe dónde está y deja su rutina (pedido
## del usuario, 2026-12-18: en FTC un autónomo chocado pierde su camino), salvo que se guíe por lo
## que ve: cámara (AprilTags y colores) o garra con sensor de color.
var auto_lost := false
var endgame: AiEndgame

## Robots rivales del match (para defender); lo llena el match.
var opponents: Array[Robot] = []
## Robots de su propia alianza (para no atorarse con ellos); lo llena el match.
var partners: Array[Robot] = []

var _scored_in_auto := 0
var _retry := 0.0
var _defend_target: Robot = null

var _target: GameSample
var _timer := 0.0
var _stuck_timer := 0.0
var _blacklist: Dictionary[GameSample, float] = {}
var _rng := RandomNumberGenerator.new()
var _in_auto := false
var _auto_elapsed := 0.0
var _backoff_dir := Vector3.ZERO
var _after_backoff := State.SEEK
var _stuck_anchor := Vector3.ZERO
var _turn_anchor := 0.0
var _turn_blocked := 0.0
var _still_near := 0.0


func _init(ai_robot: Robot, all_samples: Array[GameSample], own_basket: ScoringZone, own_park: Vector3) -> void:
	robot = ai_robot
	samples = all_samples
	basket = own_basket
	park_point = own_park
	_rng.seed = hash(robot.name)
	endgame = AiEndgame.new(self, "park", true, 0.0)


## Aplica el perfil del equipo. `slot_z`: dónde se cuelga en su barra (los dos robots de la
## alianza no van al mismo lugar).
func configure(team_profile: Dictionary, slot_z: float, seed_value: int) -> void:
	profile = team_profile
	_rng.seed = seed_value
	robot.stats.max_speed *= float(profile.get("speed", 1.0))
	robot.stats.lift_speed *= float(profile.get("speed", 1.0))
	var succeeds := _rng.randf() < float(profile.get("endgame_success", 1.0))
	endgame = AiEndgame.new(self, String(profile.get("endgame", "park")), succeeds, slot_z)
	if profile.has("auto"):
		apply_routine(profile["auto"])


## Rutina de autónomo de este partido (ver AutoStrategy).
func apply_routine(routine: Dictionary) -> void:
	var zone := String(routine.get("zone", ""))
	auto_zone = AutoStrategy.zone_rect(zone)
	auto_cycles = int(routine.get("cycles", 0)) if not zone.is_empty() else 0
	auto_delay = float(routine.get("delay", 0.0))
	auto_park = bool(routine.get("park", false))
	auto_hold = bool(routine.get("hold", false))


func update(delta: float, clock: MatchClock) -> void:
	if auto_lost and clock.phase == MatchClock.Phase.AUTO:
		stop()
		robot.lift_input = -1.0 if robot.held_sample == null else 0.0
		return
	_think(delta, clock)
	if _in_auto and yield_to != null:
		_respect_player()
	elif _in_auto:
		_give_way_to_partners()


## Lo chocaron (o chocó) en el autónomo. Devuelve true si perdió su rutina.
func on_bumped() -> bool:
	if auto_lost or not _in_auto or guided_by_vision():
		return false
	auto_lost = true
	_release_claim()
	_release_basket()
	_set_state(State.AUTO_DONE)
	return true


## Con cámara o garra con sensor de color se ubica por lo que ve y sigue.
func guided_by_vision() -> bool:
	var build: Dictionary = profile.get("build", {})
	for id: Variant in build.values():
		if String(id) in ["camera", "camera_apriltag", "claw_sensor"]:
			return true
	return false


## Acordado en la junta: corre el autónomo del jugador. El compañero no elige muestras que se
## toman parado en el camino del jugador, no se le acerca y, si se queda en un lugar por el que el
## jugador va a pasar pronto, se quita. (La predicción de la junta es aproximada; esto asegura
## en el partido real lo que se prometió.)
func _respect_player() -> void:
	var here := Vector2(robot.global_position.x, robot.global_position.z)
	var player := Vector2(yield_to.global_position.x, yield_to.global_position.z)
	# 1) Lugar por el que el jugador pasa en los próximos segundos: quitarse de ahí.
	var soon := _player_path_near(here, _auto_elapsed, _auto_elapsed + YIELD_LOOKAHEAD)
	if soon != Vector2.INF:
		var away := (here - soon).normalized() if here.distance_to(soon) > 0.01 else (here - player).normalized()
		_drive_away(away)
		return
	# 2) No acercarse al robot del jugador.
	var to_player := player - here
	if to_player.length() < YIELD_DISTANCE:
		var moving := Vector2(robot.linear_velocity.x, robot.linear_velocity.z)
		var wish := _wish_direction()
		if wish.dot(to_player) > 0.0 or moving.dot(to_player) > 0.05:
			stop()
			_timer = 0.0  # esperar al jugador es a propósito, no una traba


## En el autónomo los compañeros no se chocan entre sí (como los equipos reales, que acuerdan sus
## caminos): si el compañero está cerca y vamos hacia él, cede el de número de equipo mayor.
## (Desde el 2026-12-18 un choque en el autónomo hace perder la rutina.)
func _give_way_to_partners() -> void:
	var here := Vector2(robot.global_position.x, robot.global_position.z)
	var wish := _wish_direction()
	for other: Robot in partners:
		var to_other := Vector2(other.global_position.x, other.global_position.z) - here
		if to_other.length() > YIELD_DISTANCE:
			continue
		var other_moving := Vector2(other.linear_velocity.x, other.linear_velocity.z).length() > 0.05
		var i_yield := robot.team_number > other.team_number or not other_moving
		if i_yield and wish.dot(to_other.normalized()) > 0.2:
			stop()
			_timer = 0.0
			return


## Hacia dónde quiere ir el robot según su entrada (en coordenadas del campo).
func _wish_direction() -> Vector2:
	var world := robot.driver_right * robot.drive_input.x + robot.driver_forward * robot.drive_input.y
	return Vector2(world.x, world.z)


func _drive_away(direction: Vector2) -> void:
	var world := Vector3(direction.x, 0, direction.y)
	robot.drive_input = Vector2(world.dot(robot.driver_right), world.dot(robot.driver_forward)) * 0.7
	robot.turn_input = 0.0
	if not robot.stats.can_strafe:
		# Un chasis de tracción solo avanza o retrocede: lo que más lo aleje.
		robot.drive_input = _to_driver_frame(forward() * signf(forward().dot(world) + 0.001) * 0.7)
	_timer = 0.0


## Punto del recorrido del jugador entre `from` y `to` segundos que queda cerca de `pos`
## (o Vector2.INF si ninguno).
func _player_path_near(pos: Vector2, from: float, to: float) -> Vector2:
	for point: Vector3 in keep_out:
		if point.z < from - 1.5 or point.z > to:
			continue
		var p := Vector2(point.x, point.y)
		if p.distance_to(pos) < KEEP_OUT_RADIUS:
			return p
	return Vector2.INF


func _think(delta: float, clock: MatchClock) -> void:
	_timer += delta
	_in_auto = clock.phase == MatchClock.Phase.AUTO
	_auto_elapsed = MatchClock.AUTO_SECONDS - clock.time_left if _in_auto else 99.0
	for sample: GameSample in _blacklist.keys():
		_blacklist[sample] -= delta
		if _blacklist[sample] <= 0.0:
			_blacklist.erase(sample)
	_retry = maxf(_retry - delta, 0.0)
	# Un autónomo que se estaciona deja lo que esté haciendo a tiempo para llegar (como los
	# programas reales, que cortan por tiempo). Si está anotando, termina eso primero.
	if _in_auto and auto_park and not state in [State.AUTO_DONE, State.LIFT, State.OVER_BASKET, State.DROP]:
		var trip := robot.global_position.distance_to(park_point) / 0.55 + 2.5
		if clock.time_left < trip:
			_release_claim()
			_release_basket()
			robot.lift_input = -1.0
			_set_state(State.AUTO_DONE)
	var endgame_time := clock.phase == MatchClock.Phase.TELEOP and clock.time_left <= endgame.start_time()
	if endgame_time and state != State.PARK:
		_release_claim()
		_release_basket()
		if robot.held_sample:
			robot.release()
		_set_state(State.PARK)

	if not state in [State.PARK, State.SEEK, State.AUTO_DONE] and _timer > WATCHDOG_SECONDS:
		_release_claim()
		_release_basket()
		if robot.held_sample:
			robot.release()
		robot.lift_input = -1.0
		_set_state(State.LOWER)

	match state:
		State.SEEK:
			stop()
			if robot.held_sample:
				# Ya trae algo (le quedó de un intento anterior): a la canasta o lo suelta.
				if robot.held_sample.can_score_for(robot.alliance):
					_set_state(State.TO_BASKET)
				else:
					robot.release()
				return
			# Equipos más lentos se toman su tiempo entre ciclos.
			if _timer < float(profile.get("pause", 0.0)):
				return
			if _in_auto and _auto_elapsed < auto_delay:
				return
			if _in_auto and _scored_in_auto >= _auto_cycle_limit():
				_set_state(State.AUTO_DONE)
				return
			if not _in_auto and _rng.randf() < float(profile.get("aggression", 0.0)):
				_defend_target = _nearest_opponent()
				if _defend_target:
					_set_state(State.DEFEND)
					return
			_target = _pick_sample()
			if _target:
				claimed[_target] = self
				_set_state(State.APPROACH)
		State.APPROACH:
			_approach()
		State.TO_BASKET:
			# Acordado con el compañero: guarda la muestra hasta el periodo manual.
			if _in_auto and auto_hold:
				stop()
				_timer = 0.0  # esperar aquí es a propósito, no una traba
				return
			var ready_point := _basket_stand_point(BASKET_CLEARANCE)
			var user: RobotAI = basket_users.get(basket)
			var waiting := user != null and user != self
			if waiting:
				ready_point = _basket_wait_point()
			else:
				basket_users[basket] = self
			var arrived := drive_routed(ready_point, basket.global_position, 0.03)
			if waiting and arrived:
				_timer = 0.0  # esperar turno en su lugar no es una traba
			if arrived and not waiting:
				_set_state(State.LIFT)
			elif _is_stuck():
				# Atorado contra el compañero o la pared: le deja la canasta y se hace a un lado.
				_release_basket()
				_back_off(State.TO_BASKET)
		State.LIFT:
			stop()
			robot.lift_input = 1.0
			if robot.lift_height >= robot.stats.lift_max_height - 0.01:
				robot.lift_input = 0.0
				_set_state(State.OVER_BASKET)
		State.OVER_BASKET:
			# Avanza con la garra por encima del borde hasta quedar sobre la canasta.
			if drive_to(_basket_stand_point(0.0), basket.global_position, 0.02) or _timer > 3.0:
				stop()
				robot.release()
				if _in_auto:
					_scored_in_auto += 1
				_set_state(State.DROP)
		State.DROP:
			# Deja caer la muestra y se aleja antes de bajar el brazo.
			if _timer < 0.5:
				stop()
			elif drive_to(_basket_stand_point(BASKET_CLEARANCE), basket.global_position, 0.03) or _timer > 2.5:
				_set_state(State.LOWER)
		State.LOWER:
			stop()
			robot.lift_input = -1.0
			if robot.lift_height <= 0.0:
				robot.lift_input = 0.0
				_release_basket()
				_set_state(State.SEEK)
		State.PARK:
			endgame.update()
		State.AUTO_DONE:
			# Ya hizo lo que su autónomo sabe hacer: se estaciona (si su rutina lo hace) y espera
			# al periodo manual.
			if auto_park and _in_auto:
				drive_routed(park_point, park_point + Vector3(0, 0, -signf(park_point.z)), 0.05)
			else:
				stop()
			if not _in_auto:
				auto_lost = false
				_set_state(State.SEEK)
		State.BACKOFF:
			robot.lift_input = -1.0
			robot.turn_input = 0.6
			robot.drive_input = _to_driver_frame(_backoff_dir * 0.6)
			if _timer > BACKOFF_SECONDS:
				stop()
				_set_state(_after_backoff)
		State.DEFEND:
			# Defensa: se mete en el camino del rival más cercano (de aquí salen choques y faltas).
			if _defend_target == null or _timer > 3.5:
				_set_state(State.SEEK)
			else:
				drive_to(_defend_target.global_position, _defend_target.global_position, 0.0)


func _approach() -> void:
	if _target == null or not is_instance_valid(_target) or _target.held or _target.scored:
		_release_claim()
		_set_state(State.SEEK)
		return
	var plan := _grab_plan(_target.global_position)
	var stand: Vector3 = plan[0]
	robot.lift_input = -1.0
	var arrived := drive_routed(stand, _target.global_position, 0.02)
	# Estira la corredera al llegar (y la recoge mientras viaja, para no barrer muestras).
	# Solo estira ya de frente a la muestra: estirada mientras gira, la garra pega en el marco del
	# sumergible y el giro se traba.
	var to_target := _target.global_position - robot.global_position
	to_target.y = 0.0
	var facing := absf(forward().signed_angle_to(to_target.normalized(), Vector3.UP)) < 0.2
	var near := arrived or robot.global_position.distance_to(stand) < 0.1
	var goal_extension: float = plan[1] if near and facing else 0.0
	robot.extension_input = clampf((goal_extension - robot.extension) * 8.0, -1.0, 1.0)
	var claw := robot.claw_position()
	var gap := Vector2(claw.x - _target.global_position.x, claw.z - _target.global_position.z).length()
	if gap < GRAB_DISTANCE and _retry <= 0.0 and _rng.randf() < float(profile.get("grab_miss", 0.0)):
		_retry = 0.8  # la garra no agarró bien: lo vuelve a intentar
	elif gap < GRAB_DISTANCE and _retry <= 0.0 and robot.try_intake():
		_release_claim()
		robot.extension_input = -1.0
		_set_state(State.TO_BASKET)
	elif _timer > 7.0 or _is_stuck():
		_blacklist[_target] = BLACKLIST_SECONDS
		_release_claim()
		_back_off(State.SEEK)


static func _side(value: float, fallback: float) -> float:
	if absf(value) > 0.01:
		return signf(value)
	return -1.0 if fallback < 0.0 else 1.0


## Dónde pararse y cuánto estirar la corredera para tomar una muestra en `pos`.
## Fuera del sumergible: se acerca de frente con el brazo recogido. Dentro: se queda afuera,
## del lado más cercano, y estira el brazo por encima de la barrera.
func _grab_plan(pos: Vector3) -> Array:
	var reach := robot.stats.intake_reach
	var half_l := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5
	var half_w := FieldSpec.SUBMERSIBLE_ZONE.y * 0.5
	if absf(pos.x) >= half_l or absf(pos.z) >= half_w:
		var to_sample := pos - robot.global_position
		to_sample.y = 0.0
		return [pos - to_sample.normalized() * reach, 0.0]
	# Del lado de la muestra; si está justo en el centro, del lado donde ya está el robot.
	var outward := Vector3(_side(pos.x, robot.global_position.x), 0, 0)
	var edge_distance := half_l - absf(pos.x)
	if half_w - absf(pos.z) < edge_distance:
		outward = Vector3(0, 0, _side(pos.z, robot.global_position.z))
		edge_distance = half_w - absf(pos.z)
	var needed := edge_distance + SUBMERSIBLE_STANDOFF
	var stand := pos + outward * maxf(needed, reach)
	return [stand, clampf(needed - reach, 0.0, robot.stats.extension_max)]


func _pick_sample() -> GameSample:
	var best: GameSample = null
	var best_cost := INF
	for sample: GameSample in samples:
		if sample.held or sample.scored or sample.on_wall or not sample.can_score_for(robot.alliance):
			continue
		if claimed.has(sample) or _blacklist.has(sample) or not _reachable(sample.global_position):
			continue
		if _in_auto and auto_zone.has_area() and not _in_zone(sample.global_position):
			continue
		# Las que quedaron en una esquina, bajo una canasta, no se alcanzan sin trabarse contra
		# el muro y el compañero que está anotando (y en la zona de red ya cuentan).
		if absf(sample.global_position.x) > 1.38 and absf(sample.global_position.z) > 1.38:
			continue
		if _in_auto and not keep_out.is_empty():
			var stand: Vector3 = _grab_plan(sample.global_position)[0]
			if _player_path_near(Vector2(stand.x, stand.z), _auto_elapsed, 99.0) != Vector2.INF:
				continue
		var cost := robot.global_position.distance_to(sample.global_position) + _rng.randf() * 0.3
		if cost < best_cost:
			best_cost = cost
			best = sample
	return best


func _in_zone(pos: Vector3) -> bool:
	var own := FieldSpec.mirror(pos, robot.alliance)
	return auto_zone.has_point(Vector2(own.x, own.z))


## Una muestra del sumergible se alcanza si el brazo estirado llega desde afuera de la barrera.
func _reachable(pos: Vector3) -> bool:
	var half_l := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5
	var half_w := FieldSpec.SUBMERSIBLE_ZONE.y * 0.5
	var inside := absf(pos.x) < half_l and absf(pos.z) < half_w
	if not inside:
		return absf(pos.x) < FieldSpec.HALF - 0.15 and absf(pos.z) < FieldSpec.HALF - 0.15
	var edge_distance := minf(half_l - absf(pos.x), half_w - absf(pos.z))
	return edge_distance + SUBMERSIBLE_STANDOFF < robot.stats.intake_reach + robot.stats.extension_max


## Dónde pararse para que la garra quede sobre la canasta, más `back` metros hacia el campo.
func _basket_stand_point(back: float) -> Vector3:
	var b := basket.global_position
	var into_field := Vector3(0, 0, -signf(b.z))
	return Vector3(b.x, 0.0, b.z) + into_field * (robot.stats.intake_reach + back)


## Conduce hacia `point` mirando hacia `face`. Devuelve true al llegar y estar alineado.
func drive_to(point: Vector3, face: Vector3, tolerance: float) -> bool:
	var to_point := point - robot.global_position
	to_point.y = 0.0
	var to_face := face - robot.global_position
	to_face.y = 0.0
	if not robot.stats.can_strafe and to_point.length() > maxf(tolerance, 0.03) + 0.12:
		# Chasis tanque (ruedas de tracción): no se mueve de lado. Gira hacia donde va (de frente o
		# de reversa, lo que gire menos), avanza, y al llegar gira hacia donde debe quedar viendo.
		var travel := to_point.normalized()
		var reverse := forward().dot(travel) < -0.2
		var aim := -travel if reverse else travel
		var error := forward().signed_angle_to(aim, Vector3.UP)
		robot.turn_input = clampf(-error * 2.5, -1.0, 1.0)
		var along := clampf(to_point.length() * 3.0, 0.15, 1.0) * maxf(0.0, cos(error)) ** 3
		robot.drive_input = _to_driver_frame(travel * along)
		return false
	var yaw_error := forward().signed_angle_to(to_face.normalized(), Vector3.UP) if to_face.length() > 0.01 else 0.0
	robot.turn_input = clampf(-yaw_error * 2.5, -1.0, 1.0)
	var distance := to_point.length()
	var speed := clampf(distance * 3.0, 0.15, 1.0)
	robot.drive_input = _to_driver_frame(to_point.normalized() * speed) if distance > tolerance else Vector2.ZERO
	if _turn_is_blocked(yaw_error):
		# Pegado a un muro o a una canasta no puede girar (las esquinas o el brazo chocarían):
		# se aparta hacia el centro del campo mientras gira y luego vuelve.
		var center := -robot.global_position
		center.y = 0.0
		if robot.stats.can_strafe:
			robot.drive_input = _to_driver_frame(center.normalized() * 0.5)
		else:
			robot.drive_input = _to_driver_frame(forward() * signf(forward().dot(center) + 0.01) * 0.5)
		return false
	# Ya casi llegó pero algo lo frena (el brazo topa con la canasta, el muro, otro robot):
	# a pocos centímetros y quieto medio segundo cuenta como llegar.
	var close := distance <= maxf(tolerance, 0.03) + 0.07 and absf(yaw_error) < 0.15
	if close and robot.linear_velocity.length() < 0.08:
		_still_near += robot.get_physics_process_delta_time()
	else:
		_still_near = 0.0
	if _still_near > 0.5:
		_still_near = 0.0
		return true
	return distance <= maxf(tolerance, 0.03) and absf(yaw_error) < 0.08


## Quiere girar bastante pero en 0.8 s casi no giró: el giro está bloqueado.
func _turn_is_blocked(yaw_error: float) -> bool:
	var yaw := robot.global_rotation.y
	if absf(yaw_error) < 0.3 or absf(angle_difference(yaw, _turn_anchor)) > 0.1:
		_turn_anchor = yaw
		_turn_blocked = 0.0
		return false
	_turn_blocked += robot.get_physics_process_delta_time()
	if _turn_blocked > 1.4:
		_turn_anchor = yaw
		_turn_blocked = 0.0
	return _turn_blocked > 0.8


func _to_driver_frame(world: Vector3) -> Vector2:
	return Vector2(world.dot(robot.driver_right), world.dot(robot.driver_forward))


func forward() -> Vector3:
	var forward := -robot.global_basis.z
	forward.y = 0.0
	return forward.normalized()


## Atorado = quiere moverse pero en los últimos segundos no avanzó ni 6 cm (empujando algo,
## temblando contra una pared o girando en su lugar).
func _is_stuck() -> bool:
	var wants_to := robot.drive_input.length() > 0.1 or absf(robot.turn_input) > 0.5
	if not wants_to or robot.global_position.distance_to(_stuck_anchor) > 0.06:
		_stuck_anchor = robot.global_position
		_stuck_timer = 0.0
	else:
		_stuck_timer += robot.get_physics_process_delta_time()
	return _stuck_timer > STUCK_SECONDS


## Se aleja del robot más cercano (o hacia atrás) un momento y luego sigue en `next_state`.
func _back_off(next_state: State) -> void:
	var away := -forward()
	var nearest := 0.8
	for other: Robot in _all_robots():
		var d := other.global_position.distance_to(robot.global_position)
		if other != robot and d < nearest:
			nearest = d
			away = robot.global_position - other.global_position
	away.y = 0.0
	# Un poco hacia el centro del campo, para despegarse también de las paredes.
	away = away.normalized() + (-robot.global_position * Vector3(1, 0, 1)).normalized() * 0.5
	_backoff_dir = away.normalized()
	_after_backoff = next_state
	_set_state(State.BACKOFF)


func _all_robots() -> Array[Robot]:
	var list: Array[Robot] = opponents.duplicate()
	for other: RobotAI in basket_users.values():
		if other and is_instance_valid(other.robot) and not list.has(other.robot):
			list.append(other.robot)
	return list + partners


## Muestras que mete en el autónomo: lo de su rutina (o lo de su perfil si no tiene rutina).
func _auto_cycle_limit() -> int:
	return auto_cycles if auto_cycles >= 0 else int(profile.get("auto_cycles", 99))


func stop() -> void:
	robot.drive_input = Vector2.ZERO
	robot.turn_input = 0.0


func _set_state(new_state: State) -> void:
	state = new_state
	_timer = 0.0
	_stuck_timer = 0.0


func _release_basket() -> void:
	if basket_users.get(basket) == self:
		basket_users.erase(basket)


## Lugar de espera mientras el compañero usa la canasta: más adentro del campo y hacia el centro.
func _basket_wait_point() -> Vector3:
	var b := basket.global_position
	return _basket_stand_point(0.75) + Vector3(-signf(b.x) * 0.45, 0, 0)


func _release_claim() -> void:
	if _target and claimed.get(_target) == self:
		claimed.erase(_target)
	_target = null


func _nearest_opponent() -> Robot:
	var best: Robot = null
	var best_distance := 2.5
	for other: Robot in opponents:
		var d := other.global_position.distance_to(robot.global_position)
		if d < best_distance:
			best = other
			best_distance = d
	return best


## Como drive_to, pero rodea el sumergible si el camino recto lo cruza.
func drive_routed(point: Vector3, face: Vector3, tolerance: float) -> bool:
	var waypoint := route(robot.global_position, point)
	if waypoint != point:
		drive_to(waypoint, waypoint + (waypoint - robot.global_position), 0.06)
		return false
	return drive_to(point, face, tolerance)


## Primer punto del camino de `from` a `to` que no cruza el sumergible (con margen): `to` si
## el camino recto está libre; si no, la esquina libre que deja el camino más corto.
static func route(from: Vector3, to: Vector3) -> Vector3:
	var half := Vector2(FieldSpec.SUBMERSIBLE_ZONE.x * 0.5, FieldSpec.SUBMERSIBLE_ZONE.y * 0.5) \
		+ Vector2.ONE * (SUBMERSIBLE_CLEARANCE - 0.05)
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	if absf(b.x) < half.x and absf(b.y) < half.y:
		# El destino está pegado al sumergible (pararse a tomar una muestra de adentro): se llega
		# por la cara más cercana. Ya de ese lado, derecho; si no, rodea hasta ese lado.
		var gap_b := half - b.abs()
		var exit := Vector2(signf(b.x) * (half.x + 0.02), b.y) if gap_b.x < gap_b.y \
			else Vector2(b.x, signf(b.y) * (half.y + 0.02))
		# "De ese lado" = al menos tan afuera como el destino y sin cortar la esquina del marco.
		var inner := Vector2(absf(b.x) - 0.01, half.y) if gap_b.x < gap_b.y else Vector2(half.x, absf(b.y) - 0.01)
		var outward := a.x * signf(b.x) if gap_b.x < gap_b.y else a.y * signf(b.y)
		var same_side := outward >= (absf(b.x) if gap_b.x < gap_b.y else absf(b.y)) - 0.01 \
			and not _segment_hits_box(a, b, inner)
		if same_side or not _segment_hits_box(a, exit, half - Vector2.ONE * 0.01):
			return to if same_side else Vector3(exit.x, 0, exit.y)
		b = exit
	elif not _segment_hits_box(a, b, half):
		return to
	if absf(a.x) < half.x and absf(a.y) < half.y:
		# Ya está pegado al sumergible: primero se despega por el lado más cercano (si no, desde
		# adentro de la zona de margen ningún rodeo sirve y se quedaba empujando la estructura).
		var gap := half - a.abs()
		if gap.x < gap.y:
			return Vector3(signf(a.x) * (half.x + 0.1), 0, a.y)
		return Vector3(a.x, 0, signf(a.y) * (half.y + 0.1))
	var best := to
	var best_length := INF
	var corner_half := half + Vector2.ONE * 0.08
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := Vector2(sx * corner_half.x, sz * corner_half.y)
			# Una esquina en la que ya está no sirve de punto de paso (se quedaba quieto en ella).
			if a.distance_to(corner) < 0.1 or _segment_hits_box(a, corner, half):
				continue
			var length := a.distance_to(corner) + _tail_length(corner, b, corner_half, half)
			if length < best_length:
				best_length = length
				best = Vector3(corner.x, 0, corner.y)
	return best


## Lo que falta desde la esquina `c` hasta `b`: directo si está libre, si no por otra esquina.
static func _tail_length(c: Vector2, b: Vector2, corner_half: Vector2, half: Vector2) -> float:
	if not _segment_hits_box(c, b, half):
		return c.distance_to(b)
	var best := INF
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var other := Vector2(sx * corner_half.x, sz * corner_half.y)
			if other.distance_to(c) < 0.01 or _segment_hits_box(c, other, half) or _segment_hits_box(other, b, half):
				continue
			best = minf(best, c.distance_to(other) + other.distance_to(b))
	return best if best < INF else c.distance_to(b) + 10.0


## Si el segmento a-b corta el rectángulo centrado en el origen de medio tamaño `half`.
static func _segment_hits_box(a: Vector2, b: Vector2, half: Vector2) -> bool:
	var t_min := 0.0
	var t_max := 1.0
	var d := b - a
	for axis in 2:
		if absf(d[axis]) < 1e-6:
			if absf(a[axis]) > half[axis]:
				return false
			continue
		var t1 := (-half[axis] - a[axis]) / d[axis]
		var t2 := (half[axis] - a[axis]) / d[axis]
		t_min = maxf(t_min, minf(t1, t2))
		t_max = minf(t_max, maxf(t1, t2))
		if t_min > t_max:
			return false
	return true
