extends SceneTree
## Prueba del partido en línea con dos procesos en esta computadora (WebSocket local):
##   godot --headless --path . --script res://tests/tools/online_peer.gd -- host
##   godot --headless --path . --script res://tests/tools/online_peer.gd -- guest
## El anfitrión arma el partido, lo empieza, salta al periodo manual y anota una canasta; el
## invitado maneja hacia adelante. Al final el invitado reporta lo que ve y el anfitrión compara:
## imprime "ONLINE OK" o "ONLINE FAIL ..." (y sale con 1).

const MATCH_SCENE := "res://scenes/match/match.tscn"
const PORT := 18911
const DRIVE_SECONDS := 2.5

var role := "host"
var online: Node
var stage := "connect"
var timer := 0.0
var total := 0.0
var match_node: Node
var start_pos := Vector3.ZERO
var report: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "host"
	stage = "boot"


func _try_join() -> void:
	online.join_local("127.0.0.1", PORT)


func _hello() -> Dictionary:
	var info: Dictionary = OnlineSetup.my_info(root.get_node("/root/GameState"))
	info["number"] = "61001" if role == "host" else "61002"
	info["name"] = "Anfitrión" if role == "host" else "Invitado"
	info["build"] = PartsCatalog.COMPETITIVE_BUILD.duplicate(true)
	return info


func _on_message(kind: String, data: Variant) -> void:
	if kind == "start" and role == "guest":
		var setup: Dictionary = (data as Dictionary).duplicate(true)
		setup["online"] = "guest"
		root.get_node("/root/GameState").current_match = setup
		change_scene_to_file(MATCH_SCENE)
		stage = "match"
	elif kind == "report" and role == "host":
		report = data


func _process(delta: float) -> bool:
	total += delta
	timer += delta
	if total > 120.0:
		print("ONLINE FAIL timeout en ", stage)
		quit(1)
		return true
	match stage:
		"boot":
			online = root.get_node("/root/Online")
			online.message.connect(_on_message)
			if role == "host":
				online.host_local(PORT)
			else:
				_try_join()
			stage = "connect"
		"connect":
			if online.is_connected_to_peer():
				online.send("hello", _hello())
				stage = "hello"
			elif role == "guest" and timer > 1.0 and online.status != 3:
				timer = 0.0
				_try_join()
		"hello":
			if role == "host" and not online.peer_info.is_empty():
				var setup: Dictionary = OnlineSetup.build(_hello(), online.peer_info, 1234)
				online.send("start", setup)
				setup["online"] = "host"
				root.get_node("/root/GameState").current_match = setup
				change_scene_to_file(MATCH_SCENE)
				stage = "match"
		"match":
			match_node = current_scene
			if match_node and match_node.get("net") != null and match_node.net != null:
				stage = "wait_ready" if role == "host" else "guest_wait"
				timer = 0.0
		"wait_ready":
			if match_node.net.peer_ready:
				match_node.clock.start()
				match_node.clock._enter(MatchClock.Phase.TELEOP)
				start_pos = match_node.robots[1].global_position
				stage = "play"
				timer = 0.0
		"guest_wait":
			if match_node.clock.phase == MatchClock.Phase.TELEOP:
				Input.action_press("move_forward")
				stage = "guest_drive"
				timer = 0.0
		"guest_drive":
			if timer > DRIVE_SECONDS:
				Input.action_release("move_forward")
				stage = "guest_report"
				timer = 0.0
		"guest_report":
			if timer > 1.0:
				var mine: Robot = match_node.robots[1]
				online.send("report", {"pos": mine.global_position, "score": match_node.scores[0].total(),
					"phase": match_node.clock.phase, "time": match_node.clock.time_left,
					"applied": match_node.net.snapshots_applied})
				stage = "done"
				timer = 0.0
		"done":
			if timer > 2.0:
				quit(0)
		"play":
			if timer > 0.5 and timer - delta <= 0.5:
				match_node._add_points(0, "high_basket", false, match_node.robots[0])
			if not report.is_empty():
				_check()
	return false


func _check() -> void:
	var host_pos: Vector3 = match_node.robots[1].global_position
	var moved := start_pos.distance_to(host_pos)
	var seen: Vector3 = report["pos"]
	var gap := seen.distance_to(host_pos)
	var score: int = match_node.scores[0].total()
	print("ONLINE host moved=%.2f m gap=%.3f m host_score=%d guest_score=%d sent=%d applied=%d clock_gap=%.2f" % [
		moved, gap, score, int(report["score"]), match_node.net.snapshots_sent, int(report["applied"]),
		absf(float(report["time"]) - match_node.clock.time_left)])
	var problems := []
	if moved < 0.3:
		problems.append("el robot del invitado no se movió")
	if gap > 0.05:
		problems.append("el invitado ve su robot en otro lugar")
	if score != int(report["score"]) or score < 8:
		problems.append("marcadores distintos")
	if int(report["applied"]) < 20:
		problems.append("llegaron pocas fotos")
	if problems.is_empty():
		print("ONLINE OK")
		quit(0)
	else:
		print("ONLINE FAIL ", problems)
		quit(1)
