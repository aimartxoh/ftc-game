class_name MatchNet
extends Node
## Partido en línea de 2 personas (anfitrión + invitado, misma alianza) contra 2 bots.
##
## El anfitrión corre toda la física y las reglas; el robot del invitado (lugar 1 de la alianza)
## lo mueven los controles que llegan por la red y, en el autónomo, el programa del invitado.
## Cada 3 pasos de física (20 por segundo) el anfitrión manda una foto del estado: reloj, robots
## (posición, giro, elevador, corredera, gancho) y las muestras que se movieron. El invitado no
## simula nada: congela todos los cuerpos y los acerca suavemente a la última foto. Los puntos,
## las faltas y el marcador final llegan como eventos confiables para que los dos vean lo mismo.

const SNAPSHOT_EVERY := 3
const FULL_EVERY := 60
const ROBOT_FLOATS := 11
const SAMPLE_FLOATS := 9
## Suavizado del invitado hacia la última foto (por segundo).
const SMOOTHING := 18.0
const MOVED := 0.002

var match_node: Node
var is_host := true
## Robot que maneja la otra persona (en el anfitrión) o el propio (en el invitado).
var remote_robot: Robot
var remote_program: AutoProgram
var peer_ready := false
var snapshots_sent := 0
var snapshots_applied := 0

var _online: Node
var _frame := 0
var _sent_samples: Dictionary = {}
var _robot_targets: Dictionary = {}
var _sample_targets: Dictionary = {}


func setup(owner_match: Node, host: bool) -> void:
	match_node = owner_match
	is_host = host
	_online = get_node_or_null("/root/Online")
	remote_robot = match_node.robots[1]
	if _online:
		_online.message.connect(_on_message)
		_online.peer_left.connect(_on_peer_left)
	if is_host:
		var program: Array = match_node.setup.get("guest_program", [])
		if not program.is_empty():
			remote_program = AutoProgram.new(remote_robot, program)
	else:
		for each: Robot in match_node.robots:
			each.replica = true
			each.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			each.freeze = true
		for sample: GameSample in match_node.samples:
			sample.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			sample.freeze = true
			sample.set_carried(true)
		send("ready", true)


func send(kind: String, data: Variant, reliable: bool = true) -> void:
	if _online:
		_online.send(kind, data, reliable)


## Anfitrión: el partido empieza cuando el invitado ya cargó el campo.
func can_start() -> bool:
	return not is_host or peer_ready


## Anfitrión, cada paso de física: aplica los controles del invitado y manda fotos.
func host_step(delta: float) -> void:
	var clock: MatchClock = match_node.clock
	match clock.phase:
		MatchClock.Phase.AUTO:
			if remote_program:
				remote_program.update(delta)
		MatchClock.Phase.TELEOP:
			_apply_input(_online.take_latest("input") if _online else null)
		_:
			_stop(remote_robot)
	_frame += 1
	if _frame % SNAPSHOT_EVERY == 0:
		send("snapshot", snapshot(_frame % FULL_EVERY == 0), false)


## Invitado, cada paso de física: manda sus controles y toma la última foto.
func guest_step() -> void:
	var clock: MatchClock = match_node.clock
	if clock.driver_controls_enabled():
		send("input", read_input(remote_robot), false)
	var snap: Variant = _online.take_latest("snapshot") if _online else null
	if snap is Array:
		apply_snapshot(snap)


## Controles del invitado en el marco del campo (ya alineados a su cámara).
static func read_input(each: Robot) -> PackedFloat32Array:
	var drive := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	return PackedFloat32Array([drive.x, drive.y, Input.get_axis("turn_left", "turn_right"),
		Input.get_axis("lift_down", "lift_up"), Input.get_axis("retract_arm", "extend_arm"),
		Input.get_axis("hook_down", "hook_up"), each.driver_forward.x, each.driver_forward.z,
		each.driver_right.x, each.driver_right.z])


func _apply_input(data: Variant) -> void:
	if not data is PackedFloat32Array or (data as PackedFloat32Array).size() < 10:
		return  # sin dato nuevo se mantiene el último (la red puede saltarse un paquete)
	var v: PackedFloat32Array = data
	remote_robot.drive_input = Vector2(v[0], v[1]).limit_length(1.0)
	remote_robot.turn_input = clampf(v[2], -1.0, 1.0)
	remote_robot.lift_input = clampf(v[3], -1.0, 1.0)
	remote_robot.extension_input = clampf(v[4], -1.0, 1.0)
	remote_robot.hook.input = clampf(v[5], -1.0, 1.0)
	var forward := Vector3(v[6], 0, v[7])
	if forward.length() > 0.5:
		remote_robot.driver_forward = forward.normalized()
		remote_robot.driver_right = Vector3(v[8], 0, v[9]).normalized()


static func _stop(each: Robot) -> void:
	each.drive_input = Vector2.ZERO
	each.turn_input = 0.0
	each.lift_input = 0.0
	each.extension_input = 0.0
	each.hook.input = 0.0


## Foto del estado: [números, pista del HUD para el robot del invitado].
func snapshot(full: bool) -> Array:
	var clock: MatchClock = match_node.clock
	var data := PackedFloat32Array([float(clock.phase), clock.time_left])
	for each: Robot in match_node.robots:
		var q := each.global_basis.get_rotation_quaternion()
		var p := each.global_position
		data.append_array([p.x, p.y, p.z, q.x, q.y, q.z, q.w, each.lift_height, each.extension,
			each.hook.extension, float(each.hook.hung_level)])
	var list: Array[GameSample] = match_node.samples
	for i in list.size():
		var sample := list[i]
		var p := sample.global_position
		var last: Variant = _sent_samples.get(i)
		if not full and last is Vector3 and (last as Vector3).distance_to(p) < MOVED \
				and not sample.linear_velocity.length() > 0.01:
			continue
		_sent_samples[i] = p
		var q := sample.global_basis.get_rotation_quaternion()
		data.append_array([float(i), p.x, p.y, p.z, q.x, q.y, q.z, q.w, 1.0 if sample.is_specimen else 0.0])
	snapshots_sent += 1
	return [data, remote_robot.hint_key()]


func apply_snapshot(snap: Array) -> void:
	if snap.size() < 2 or not snap[0] is PackedFloat32Array:
		return
	var data: PackedFloat32Array = snap[0]
	var robots: Array[Robot] = match_node.robots
	if data.size() < 2 + robots.size() * ROBOT_FLOATS:
		return
	(match_node.clock as MatchClock).sync(int(data[0]) as MatchClock.Phase, data[1])
	var k := 2
	for each: Robot in robots:
		_robot_targets[each] = Transform3D(Basis(Quaternion(data[k + 3], data[k + 4], data[k + 5], data[k + 6])),
			Vector3(data[k], data[k + 1], data[k + 2]))
		each.lift_height = data[k + 7]
		each.extension = data[k + 8]
		each.hook.extension = data[k + 9]
		each.hook.hung_level = int(data[k + 10])
		k += ROBOT_FLOATS
	var list: Array[GameSample] = match_node.samples
	while k + SAMPLE_FLOATS <= data.size():
		var i := int(data[k])
		if i >= 0 and i < list.size():
			var sample := list[i]
			_sample_targets[sample] = Transform3D(
				Basis(Quaternion(data[k + 4], data[k + 5], data[k + 6], data[k + 7])),
				Vector3(data[k + 1], data[k + 2], data[k + 3]))
			if data[k + 8] > 0.5 and not sample.is_specimen:
				sample.make_specimen()
		k += SAMPLE_FLOATS
	remote_robot.hint_override = String(snap[1])
	snapshots_applied += 1
	if snapshots_applied in [1, 20]:
		print("ONLINE snapshots ", snapshots_applied)


## Invitado, cada cuadro: acerca robots y muestras a la última foto (sin saltos).
func smooth(delta: float) -> void:
	var t := 1.0 - exp(-SMOOTHING * delta)
	for targets: Dictionary in [_robot_targets, _sample_targets]:
		for body: Node3D in targets:
			if not is_instance_valid(body):
				continue
			var goal: Transform3D = targets[body]
			if body.global_position.distance_to(goal.origin) > 0.5:
				body.global_transform = goal  # muy lejos (primera foto, reinicio): directo
			else:
				body.global_transform = body.global_transform.interpolate_with(goal, t)


## Eventos confiables. Anfitrión → invitado: "points", "foul", "broke", "scores", "phase",
## "restart", "finish". Invitado → anfitrión: "ready", "intake", "release".
func _on_message(kind: String, data: Variant) -> void:
	if is_host:
		match kind:
			"ready":
				peer_ready = true
				match_node.on_peer_ready()
			"intake":
				if match_node.clock.driver_controls_enabled():
					remote_robot.try_intake()
			"release":
				if match_node.clock.driver_controls_enabled():
					remote_robot.release()
		return
	match kind:
		"points":
			var info: Array = data
			match_node.apply_remote_points(int(info[0]) as FieldSpec.Alliance, String(info[1]), bool(info[2]),
				int(info[3]))
		"foul":
			match_node.apply_remote_foul(data)
		"broke":
			var info: Array = data
			match_node.apply_remote_break(int(info[0]), String(info[1]))
		"scores":
			apply_scores(match_node.scores, data)
		"phase":
			var info: Array = data
			(match_node.clock as MatchClock).sync(int(info[0]) as MatchClock.Phase, float(info[1]))
		"restart":
			match_node.get_tree().reload_current_scene()
		"finish":
			match_node.leave_online_match()


func _on_peer_left() -> void:
	match_node.on_peer_left()


## Marcador completo (al final de cada periodo, con ascensos y faltas ya contados).
static func scores_dict(scores: Dictionary) -> Dictionary:
	var out := {}
	for alliance: int in scores:
		var score: AllianceScore = scores[alliance]
		out[alliance] = {"auto": score.auto_points, "teleop": score.teleop_points, "fouls": score.foul_points,
			"counts": score.counts.duplicate()}
	return out


static func apply_scores(scores: Dictionary, data: Variant) -> void:
	if not data is Dictionary:
		return
	for alliance: int in data:
		var score: AllianceScore = scores.get(alliance)
		if score == null:
			continue
		var info: Dictionary = data[alliance]
		score.auto_points = int(info["auto"])
		score.teleop_points = int(info["teleop"])
		score.foul_points = int(info["fouls"])
		score.counts.clear()
		for key: String in info["counts"]:
			score.counts[key] = int(info["counts"][key])
