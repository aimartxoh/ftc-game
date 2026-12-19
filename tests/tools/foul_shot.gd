extends SceneTree
## Captura del banderín de falta y del aviso de pieza rota a medio partido. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/foul_shot.gd -- <salida.png> [es|en]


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
	m.referee.call_foul("G421", FoulReferee.Kind.MAJOR, FieldSpec.Alliance.BLUE, m.clock)
	m.robot.break_part("front_claw", String(m.robot.stats.parts.get("front_claw", "claw_wrist")))
	m._on_part_broke(m.robot, "front_claw", String(m.robot.stats.parts.get("front_claw", "claw_wrist")))
	for i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
