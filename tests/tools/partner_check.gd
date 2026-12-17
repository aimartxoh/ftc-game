extends SceneTree
## Comprueba que, al confirmar "mi autónomo", el compañero de la IA no estorba al jugador.
## Corre el autónomo con el programa de ejemplo (clips) y mide la distancia mínima entre los
## dos robots de la alianza. Uso:
##   godot --headless --fixed-fps 60 --path . --script res://tests/tools/partner_check.gd -- <nivel 0-3> <semilla>

const MATCH_SCENE := "res://scenes/match/match.tscn"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var tier := int(args[0]) if args.size() > 0 else 1
	var seed_value := int(args[1]) if args.size() > 1 else 1
	var state := root.get_node("GameState")
	state.set("persist", false)
	var season: SeasonProgress = state.get("season")
	season.garage = RobotGarage.with_build(PartsCatalog.COMPETITIVE_BUILD)
	var program: Array = AutoProgram.EXAMPLE.duplicate(true)
	if args.size() > 2 and args[2] == "long":
		# Cuelga el precargado y luego va a la pared de la zona de observación por otro clip.
		program = program.slice(0, 6) + [{"op": "strafe_right", "value": 100.0}, {"op": "lift", "value": 1.0},
			{"op": "wait", "value": 3.0}, {"op": "intake", "value": 0.0}, {"op": "strafe_left", "value": 100.0},
			{"op": "lift", "value": 3.0}, {"op": "forward", "value": 70.0}, {"op": "lower_arm", "value": 10.0}]
	state.set("program", program)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var teams := {}
	for alliance: int in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var list := []
		for slot in 2:
			var weights := [0.0, 0.0, 0.0, 0.0]
			weights[tier] = 1.0
			var profile := TeamProfile.generate(rng, str(70000 + seed_value * 100 + alliance * 10 + slot), weights)
			list.append({"number": profile.number, "name": profile.name, "tier": tier, "ai": profile.ai_params(),
				"is_player": alliance == 0 and slot == 0})
		teams[alliance] = list
	state.set("current_match", {"kind": "qual", "label": seed_value, "id": 0, "player_alliance": 0, "teams": teams})
	var m: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	m._audio.muted = true
	m.choose_auto("mine")
	m.confirm_auto()
	var partner: RobotAI = m.ais[0]
	var change := String(m.strategy["options"]["mine"]["change"])
	var routine: Dictionary = m.strategy["options"]["mine"]["routine"]
	m.clock.start()
	var closest := 99.0
	var at := 0.0
	var where := ""
	while m.clock.phase == MatchClock.Phase.AUTO:
		await physics_frame
		var d := Vector2(m.robot.global_position.x - partner.robot.global_position.x,
			m.robot.global_position.z - partner.robot.global_position.z).length()
		if d < closest:
			closest = d
			at = MatchClock.AUTO_SECONDS - m.clock.time_left
			where = "%s %s (%.2f,%.2f)" % [RobotAI.State.keys()[partner.state], change,
				partner.robot.global_position.x, partner.robot.global_position.z]
	var score: AllianceScore = m.scores[0]
	var line := "CHECK tier=%d seed=%d change=%s zone=%s cycles=%s park=%s closest=%.2f at=%.1fs %s chamber=%d conflict=%s"
	print(line % [
		tier, seed_value, change, routine.get("zone", ""), routine.get("cycles", 0), routine.get("park", false),
		closest, at, where, int(score.counts.get("high_chamber", 0)), m.strategy.get("conflict", false)])
	quit()
