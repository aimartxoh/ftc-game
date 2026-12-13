extends SceneTree
## Captura de cualquier escena de menú. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/scene_shot.gd -- <salida.png> <res://escena.tscn> [es|en] [frames]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var state := root.get_node("GameState")
	state.set("persist", false)
	var season := SeasonProgress.new()
	season.garage = RobotGarage.with_build(PartsCatalog.COMPETITIVE_BUILD)
	state.set("season", season)
	await process_frame
	TranslationServer.set_locale(args[2] if args.size() > 2 else "es")
	var scene: Node = (load(args[1]) as PackedScene).instantiate()
	root.add_child(scene)
	for i in (int(args[3]) if args.size() > 3 else 12):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
