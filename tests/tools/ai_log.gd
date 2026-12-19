extends SceneTree
## Diagnóstico: juega un match completo sin tocar el robot del jugador y registra cada 5 s
## qué hace cada robot de la IA. Uso:
##   godot --headless --fixed-fps 60 --path . --script res://tests/tools/ai_log.gd

const STATE_NAMES := ["SEEK", "APPROACH", "TO_BASKET", "LIFT", "OVER", "DROP", "LOWER", "PARK"]


func _initialize() -> void:
	var state := root.get_node("GameState")
	state.set("persist", false)
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var node: Node = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(node)
	for i in 5:
		await physics_frame
	node.clock.start()
	var frame := 0
	var arm_in_basket := 0
	var out_of_field := 0
	while node.clock.phase != MatchClock.Phase.ENDED:
		await physics_frame
		frame += 1
		for r: Robot in node.robots:
			if r.arm_hits_basket(r.global_transform, r.lift_height, r.extension):
				arm_in_basket += 1
			var p := r.global_position
			if p.y < -0.05 or absf(p.x) > FieldSpec.HALF or absf(p.z) > FieldSpec.HALF:
				out_of_field += 1
		if frame % 300 == 0:
			var line := "t=%5.1f %-10s" % [node.clock.time_left, MatchClock.Phase.keys()[node.clock.phase]]
			for ai: RobotAI in node.ais:
				var target := 0
				for s: GameSample in ai.samples:
					if not (s.held or s.scored or s.on_wall) and s.can_score_for(ai.robot.alliance):
						target += 1
				var stand: Vector3 = ai._basket_stand_point(0.0)
				line += " | %s %s v=%.2f free=%d pos=(%.2f,%.2f) stand=(%.2f,%.2f)" % [
					ai.robot.name, STATE_NAMES[ai.state],
					Vector2(ai.robot.linear_velocity.x, ai.robot.linear_velocity.z).length(),
					target, ai.robot.global_position.x, ai.robot.global_position.z, stand.x, stand.z,
				]
			print(line)
	print("frames con brazo dentro de una canasta: %d, robots fuera del campo: %d" % [arm_in_basket, out_of_field])
	print("red=%d blue=%d" % [node.scores[FieldSpec.Alliance.RED].total(), node.scores[FieldSpec.Alliance.BLUE].total()])
	quit()
