extends SceneTree
## Mide cuánto anota la IA en el campo real: 4 robots de la IA del nivel pedido juegan un partido
## completo sin pantalla. Uso:
##   godot --headless --fixed-fps 60 --path . --script res://tests/tools/ai_bench.gd -- <nivel 0-3> [semilla]

const MATCH_SCENE := "res://scenes/match/match.tscn"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var tier := int(args[0]) if args.size() > 0 else 2
	var seed_value := int(args[1]) if args.size() > 1 else 1
	var state := root.get_node("GameState")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var teams := {}
	for alliance: int in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var list := []
		for slot in 2:
			var weights := [0.0, 0.0, 0.0, 0.0]
			weights[tier] = 1.0
			var profile := TeamProfile.generate(rng, str(70000 + alliance * 10 + slot), weights)
			list.append({"number": profile.number, "name": profile.name, "tier": tier, "ai": profile.ai_params(),
				"is_player": false})
		teams[alliance] = list
	state.set("current_match", {"kind": "qual", "label": seed_value, "id": 0, "player_alliance": 0, "teams": teams})
	state.set("attract_mode", false)
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	root.add_child(match_node)
	await process_frame
	await process_frame
	match_node._audio.muted = true
	# El robot del jugador también lo maneja la IA.
	var first: Robot = match_node.robots[0]
	var ai := RobotAI.new(first, match_node.samples, match_node._high_basket(first.alliance),
		FieldSpec.observation_zone_center(first.alliance))
	ai.configure(teams[first.alliance][0]["ai"], -0.27, seed_value)
	for other: Robot in match_node.robots:
		if other != first:
			(ai.partners if other.alliance == first.alliance else ai.opponents).append(other)
	match_node.ais.append(ai)
	match_node.set("attract", true)  # sin controles del jugador
	var clock: MatchClock = match_node.clock
	clock.start()
	var auto_scores := {}
	var state_time := {}
	# Choques: en modo demostración el match no los cuenta; aquí sí, para medir cuántos hay.
	var damage: RobotDamage = match_node.damage
	var breaks := []
	var rams := [0]
	var lost := []
	damage.broke.connect(func(r: Robot, socket: String, _id: String) -> void: breaks.append("%s:%s" % [r.name, socket]))
	damage.rammed.connect(func(_a: Robot, _b: Robot) -> void: rams[0] += 1)
	while clock.phase != MatchClock.Phase.ENDED:
		await physics_frame
		damage.update(1.0 / 60.0, clock)
		if clock.phase == MatchClock.Phase.AUTO:
			match_node._check_auto_bumps()
			for each: RobotAI in match_node.ais:
				if each.auto_lost and not lost.has(each.robot.name):
					lost.append(each.robot.name)
		if OS.has_environment("BENCH_STATES"):
			for each: RobotAI in match_node.ais:
				var key := "%s:%s%s" % [each.robot.name, RobotAI.State.keys()[each.state],
					"(auto)" if clock.phase == MatchClock.Phase.AUTO else ""]
				state_time[key] = float(state_time.get(key, 0.0)) + 1.0 / 60.0
			if Engine.get_physics_frames() % 300 == 0:
				for each: RobotAI in match_node.ais:
					var r := each.robot
					print("  t=%.0f %s %s pos=(%.2f,%.2f) yaw=%.2f in=(%.2f,%.2f) turn=%.2f basket=%s user=%s held=%s" % [
						clock.time_left, r.name, RobotAI.State.keys()[each.state], r.global_position.x,
						r.global_position.z, r.rotation.y, r.drive_input.x, r.drive_input.y, r.turn_input,
						each.basket.global_position, RobotAI.basket_users.get(each.basket).robot.name
						if RobotAI.basket_users.has(each.basket) else "-", r.held_sample != null])
		if clock.phase == MatchClock.Phase.TRANSITION and auto_scores.is_empty():
			for a: int in [0, 1]:
				auto_scores[a] = (match_node.scores[a] as AllianceScore).match_points()
	for a: int in [0, 1]:
		var s: AllianceScore = match_node.scores[a]
		print("BENCH tier=%d seed=%d alliance=%d auto=%d total=%d endgame=%d" % [
			tier, seed_value, a, auto_scores.get(a, 0), s.match_points(), s.endgame_points()])
	print("LOST tier=%d seed=%d autos_lost=%s" % [tier, seed_value, lost])
	print("DAMAGE tier=%d seed=%d breaks=%d rams=%d %s" % [tier, seed_value, breaks.size(), rams[0], breaks])
	var keys := state_time.keys()
	keys.sort()
	for key: String in keys:
		if float(state_time[key]) > 1.0:
			print("  %s %.1f s" % [key, state_time[key]])
	quit()
