extends SceneTree
## Captura de pantalla del match para revisar el aspecto.
## xvfb-run godot --rendering-driver opengl3 --fixed-fps 60 --path . \
##   --script res://tests/tools/capture.gd -- <salida.png> [overhead]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/capture.png"
	var m: Node3D = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 20:
		await process_frame
	if args.size() > 1 and args[1] == "overhead":
		var ev := InputEventAction.new()
		ev.action = "toggle_camera"
		ev.pressed = true
		m._unhandled_input(ev)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
