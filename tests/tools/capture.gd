extends SceneTree
## Captura de pantalla para revisar el aspecto.
## xvfb-run godot --rendering-driver vulkan --fixed-fps 60 --resolution 1600x900 --path . \
##   --script res://tests/tools/capture.gd -- <salida.png>
##   [broadcast|chase|driver|robot|overhead|auto|menu|programming|season]
##   [segundos_de_juego]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/capture.png"
	var mode := args[1] if args.size() > 1 else "broadcast"
	var seconds := float(args[2]) if args.size() > 2 else 0.0
	var scenes := {
		"menu": "res://scenes/menu/main_menu.tscn",
		"programming": "res://scenes/workshop/programming_workshop.tscn",
		"season": "res://scenes/season/season_hub.tscn",
	}
	var state := root.get_node("GameState")
	state.set("persist", false)
	if mode == "season":
		state.reset_season()
		state.finish_event(118, 13)
	elif mode == "auto":
		# Match con el programa de ejemplo: cuelga el espécimen en la barra alta.
		state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var scene: String = scenes.get(mode, "res://scenes/match/match.tscn")
	var node: Node = (load(scene) as PackedScene).instantiate()
	root.add_child(node)
	for i in 20:
		await process_frame
	if mode == "programming":
		node.program = AutoProgram.EXAMPLE.duplicate(true)
		node._run_test()
	elif mode != "menu" and mode != "season":
		if seconds > 0.0:
			node.clock.start()
		var presses := {"broadcast": 0, "chase": 1, "auto": 1, "driver": 2, "robot": 3, "overhead": 4}.get(mode, 0) as int
		for i in presses:
			var ev := InputEventAction.new()
			ev.action = "toggle_camera"
			ev.pressed = true
			node._unhandled_input(ev)
	for i in int(seconds * 60.0) + 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
