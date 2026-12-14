extends SceneTree
## Captura de la junta de estrategia antes del partido (compañero cuyo autónomo se cruza con el
## programa de ejemplo). Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/strategy_shot.gd -- <salida.png> [es|en]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		TranslationServer.set_locale(args[1])
	var state := root.get_node("GameState")
	state.set("persist", false)
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var routine := {"zone": "own_color", "alt": "", "cycles": 3, "delay": 0.0, "park": true}
	var teams := {
		FieldSpec.Alliance.RED: [{"number": "77777", "is_player": true},
			{"number": "60002", "name": "Pumas Bots", "tier": 2, "ai": {"auto": routine, "tier": 2}}],
		FieldSpec.Alliance.BLUE: [{"number": "61111", "name": "Titan Sharks", "tier": 3},
			{"number": "62222", "name": "Volt Lobos", "tier": 1}],
	}
	state.set("current_match", {"kind": "qual", "label": 2, "id": 0, "player_alliance": 0, "teams": teams})
	var m: Node3D = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
