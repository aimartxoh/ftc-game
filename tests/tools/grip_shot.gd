extends SceneTree
## Primer plano de un driver con el control en las manos: desde enfrente y desde sus ojos.
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x800 --path . \
##     --script res://tests/tools/grip_shot.gd -- <salida.png> [modelo]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var model := args[1] if args.size() > 1 else "2"
	var scene := load("res://assets/characters/rigged/person_%s.glb" % model) as PackedScene
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.85, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	world.add_child(sun)
	var person := Person.create(scene, Person.Role.DRIVER, {}, 1)
	world.add_child(person)
	for i in 30:
		await process_frame
	var images: Array[Image] = []
	var head_y := 1.55
	var views: Array = [
		[Vector3(0.25, 1.2, 0.7), Vector3(0, 1.0, 0.1)],
		[Vector3(0.0, head_y, 0.12), Vector3(0, 0.95, 0.45)],
	]
	for view: Array in views:
		var cam := Camera3D.new()
		cam.fov = 50.0
		world.add_child(cam)
		cam.position = view[0]
		cam.look_at(view[1])
		cam.current = true
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		images.append(root.get_viewport().get_texture().get_image())
		cam.queue_free()
	var out := Image.create(images[0].get_width() * 2, images[0].get_height(), false, images[0].get_format())
	out.blit_rect(images[0], Rect2i(Vector2i.ZERO, images[0].get_size()), Vector2i.ZERO)
	out.blit_rect(images[1], Rect2i(Vector2i.ZERO, images[1].get_size()), Vector2i(images[0].get_width(), 0))
	out.save_png(args[0])
	quit()
