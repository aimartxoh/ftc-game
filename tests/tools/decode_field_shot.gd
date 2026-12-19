extends SceneTree
## Captura del campo de CIFRA (temporada 2) con las pelotas en su lugar inicial. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/decode_field_shot.gd -- <salida.png> [broadcast|top|goal|shots]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var view := args[1] if args.size() > 1 else "broadcast"
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.3, 0.36)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-70), deg_to_rad(25), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var builder := DecodeFieldBuilder.new()
	var zones := builder.build(world)
	if view == "shots":
		await _shots(world, builder, zones)
		return
	var mats := {"P": _ball_mat(Color(0.55, 0.3, 0.85)), "G": _ball_mat(Color(0.2, 0.8, 0.35))}
	for alliance: FieldSpec.Alliance in [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]:
		var spikes := DecodeSpec.spike_centers(alliance)
		for i in spikes.size():
			var pattern: String = DecodeSpec.SPIKE_PATTERNS[i]
			for j in 3:
				_ball(world, mats[pattern[j]], spikes[i] + Vector3(0, 0, (j - 1) * DecodeSpec.ARTIFACT_DIAMETER))
		var lz := DecodeSpec.loading_zone_center(alliance)
		for j in 3:
			_ball(world, mats[DecodeSpec.LOADING_ZONE_ARTIFACTS[j]], lz + Vector3((j - 1) * 0.14, 0, 0))
		# Rampa de ejemplo: 5 pelotas clasificadas.
		for j in 5:
			var slot := DecodeSpec.ramp_slot(alliance, j)
			_ball(world, mats["GPP"[j % 3]], Vector3(slot.x, slot.y - DecodeSpec.ARTIFACT_RADIUS, slot.z))
	var cam := Camera3D.new()
	world.add_child(cam)
	await process_frame
	match view:
		"top":
			cam.position = Vector3(0, 5.2, 0.01)
			cam.look_at(Vector3.ZERO, Vector3(-1, 0, 0))
		"goal":
			cam.position = Vector3(-0.6, 1.1, -0.6)
			cam.look_at(Vector3(-1.6, 0.6, -1.6))
		_:
			cam.position = Vector3(3.6, 2.6, 0.0)
			cam.look_at(Vector3(-0.3, 0, 0))
	cam.fov = 60
	cam.current = true
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()


## Física de verdad: 11 tiros a la portería roja (9 clasificadas, 2 overflow) y foto de la rampa.
func _shots(world: Node3D, builder: DecodeFieldBuilder, zones: Dictionary) -> void:
	var red := FieldSpec.Alliance.RED
	var classifier := DecodeClassifier.new()
	world.add_child(classifier)
	classifier.setup(builder, red, zones["squares"][red])
	var cam := Camera3D.new()
	world.add_child(cam)
	await process_frame
	cam.position = Vector3(0.55, 0.85, -0.75)
	cam.look_at(Vector3(-0.8, 0.35, -1.75))
	cam.fov = 62
	cam.current = true
	var aim := DecodeSpec.goal_aim(red)
	var spots := [Vector3(-0.2, 0.35, -0.1), Vector3(-0.6, 0.35, 0.5), Vector3(-1.2, 0.35, 0.3)]
	for n in 11:
		var from: Vector3 = spots[n % 3]
		var ball := GameArtifact.create("PG"[n % 2])
		world.add_child(ball)
		ball.launch(from, GameArtifact.launch_velocity(from, aim, 0.35))
		for i in 75:
			await physics_frame
	for i in 150:
		await physics_frame
	print("rampa ", classifier.ramp_colors())
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()


func _ball_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.45
	return m


func _ball(parent: Node3D, mat: Material, pos: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = DecodeSpec.ARTIFACT_RADIUS
	mesh.height = DecodeSpec.ARTIFACT_DIAMETER
	ball.mesh = mesh
	ball.material_override = mat
	ball.position = pos + Vector3(0, DecodeSpec.ARTIFACT_RADIUS, 0)
	parent.add_child(ball)
