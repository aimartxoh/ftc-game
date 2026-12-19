extends SceneTree
## Captura del menú de pausa a medio partido. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/pause_shot.gd -- <salida.png> [es|en]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	root.get_node("GameState").set("persist", false)
	if args.size() > 1:
		TranslationServer.set_locale(args[1])
	var m: Node3D = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 5:
		await process_frame
	m._audio.muted = true
	m.clock.start()
	m.clock._enter(MatchClock.Phase.TELEOP)
	for i in 4:
		await process_frame
	m._pause.open(0)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
