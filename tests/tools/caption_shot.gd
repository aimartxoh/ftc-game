extends SceneTree
## Captura de un subtítulo de los comentaristas a medio partido. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/caption_shot.gd -- <salida.png>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	root.get_node("GameState").set("persist", false)
	var m: Node3D = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 5:
		await process_frame
	m._audio.muted = true
	m.commentary.mode = MatchCommentary.Mode.SUBTITLES
	m.clock.start()
	m.clock._enter(MatchClock.Phase.TELEOP)
	m.commentary._since_line = 99.0
	m._add_points(FieldSpec.Alliance.RED, "high_chamber", false, m.robot)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
