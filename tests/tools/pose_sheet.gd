extends SceneTree
## Hoja de poses: un personaje animado con cada clip, de frente y de lado.
## xvfb-run godot --rendering-driver vulkan --resolution 2000x800 --path . \
##   --script res://tests/tools/pose_sheet.gd -- out.png res://assets/characters/rigged/person_0.glb [segundo]
##   [clip@segundo,clip@segundo,...]  (p. ej. pickup@0,pickup@0.7,pickup@1.8 para ver un clip en el tiempo)

const ALL_CLIPS := ["idle", "drive", "clap", "cheer", "point", "sit", "sit_cheer", "watch", "talk", "ready", "wave"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var path := args[1]
	var at := float(args[2]) if args.size() > 2 else 0.4
	var entries: Array = []
	if args.size() > 3:
		for item: String in args[3].split(","):
			entries.append([item.get_slice("@", 0), float(item.get_slice("@", 1))])
	else:
		for clip: String in ALL_CLIPS:
			entries.append([clip, at])
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.85, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	for i in entries.size():
		for row in 2:
			var model: Node3D = (load(path) as PackedScene).instantiate()
			model.position = Vector3(i * 0.6, -row * 1.15, 0)
			model.rotation_degrees.y = 90.0 * row
			world.add_child(model)
			var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			player.play(entries[i][0])
			player.seek(entries[i][1], true)
			player.pause()
		var label := Label3D.new()
		label.text = "%s %.2f" % entries[i]
		label.position = Vector3(i * 0.6, 0.62, 0)
		label.pixel_size = 0.002
		label.modulate = Color.BLACK
		world.add_child(label)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.6
	cam.position = Vector3((entries.size() - 1) * 0.3, -0.5, 5)
	world.add_child(cam)
	cam.current = true
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
