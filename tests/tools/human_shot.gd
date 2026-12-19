extends SceneTree
## Captura del human player tomando una muestra de la zona de observación y poniéndole el clip.
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/human_shot.gd -- <salida.png> [segundos tras empezar el clip]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var extra := float(args[1]) if args.size() > 1 else 0.6
	root.get_node("GameState").set("persist", false)
	var m: Node3D = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 5:
		await process_frame
	m._audio.muted = true
	var sample: GameSample = null
	for each: GameSample in m.samples:
		if each.color == FieldSpec.SampleColor.RED and not each.is_specimen:
			sample = each
			break
	var center := FieldSpec.observation_zone_center(FieldSpec.Alliance.RED)
	sample.global_position = Vector3(center.x + 0.2, FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.002, center.z + 0.25)
	m.clock.start()
	var person: Person = m._venue.human_players[FieldSpec.Alliance.RED]
	var camera := Camera3D.new()
	m.add_child(camera)
	camera.global_position = person.global_position + Vector3(-1.6, 1.5, -1.4)
	camera.look_at(person.global_position + Vector3(-0.3, 0.7, -0.3))
	camera.current = true
	while not person.busy:
		await physics_frame
	for i in int(extra * 60.0):
		await physics_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
