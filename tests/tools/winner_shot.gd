extends SceneTree
## Captura del anuncio del ganador. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/winner_shot.gd -- <salida.png> [red|blue|tie]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var who := args[1] if args.size() > 1 else "red"
	root.get_node("GameState").set("persist", false)
	var node: Node = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(node)
	for i in 5:
		await process_frame
	var red: AllianceScore = node.scores[FieldSpec.Alliance.RED]
	var blue: AllianceScore = node.scores[FieldSpec.Alliance.BLUE]
	for i in 6:
		red.add("high_basket", false)
	red.add("high_chamber", true)
	red.add("park", true)
	var blue_baskets := {"red": 4, "blue": 9, "tie": 0}
	for i in blue_baskets[who]:
		blue.add("high_basket", false)
	if who == "tie":
		blue.counts = red.counts.duplicate()
		blue.auto_points = red.auto_points
		blue.teleop_points = red.teleop_points
	node.clock.phase = MatchClock.Phase.ENDED
	node._hud.show_winner(red, blue)
	for i in 70:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
