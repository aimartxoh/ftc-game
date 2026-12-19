extends SceneTree
## Captura de revisión del brazo: elevador arriba, corredera estirada, sobre la canasta alta.
##   xvfb-run godot --rendering-driver vulkan --resolution 1280x720 --path . \
##     --script res://tests/tools/arm_shot.gd -- <salida.png>

func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	root.get_node("GameState").set("persist", false)
	var node: Node = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(node)
	await physics_frame
	var basket: Vector3 = FieldSpec.baskets(FieldSpec.Alliance.RED)[1][1]
	var robot: Robot = node.robot
	robot.freeze = true
	robot.global_position = Vector3(basket.x, 0, basket.z + robot.stats.intake_reach + 0.15)
	robot.lift_height = robot.stats.lift_max_height
	robot.extension = 0.15
	var partner: Robot = node.robots[1]
	partner.freeze = true
	partner.global_position = Vector3(basket.x - 0.7, 0, basket.z + 0.9)
	partner.lift_height = 0.0
	partner.extension = robot.stats.extension_max
	for i in 10:
		await process_frame
	var cam := Camera3D.new()
	node.add_child(cam)
	cam.fov = 50
	node._hud.visible = false
	cam.global_position = Vector3(basket.x - 1.6, 1.0, basket.z + 1.9)
	cam.look_at(Vector3(basket.x - 0.3, 0.75, basket.z + 0.5))
	cam.make_current()
	for i in 20:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	quit()
