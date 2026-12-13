extends SceneTree
## Hoja de 4 cuadros de un driver: control en el piso, agachándose, tomándolo y manejando.
## Uso: xvfb-run godot --rendering-driver vulkan --resolution 800x600 --path . \
##   --script res://tests/tools/controller_shot.gd -- <prefijo_salida>

func _initialize() -> void:
	var prefix := OS.get_cmdline_user_args()[0]
	root.get_node("GameState").set("persist", false)
	var node: Node = (load("res://scenes/match/match.tscn") as PackedScene).instantiate()
	root.add_child(node)
	for i in 10:
		await process_frame
	var venue: VenueBuilder = node._venue
	var driver: Person = null
	for p: Person in venue.people:
		if p.role == Person.Role.DRIVER_WAITING:
			driver = p
			break
	var cam := Camera3D.new()
	root.add_child(cam)
	var side := driver.global_basis.x
	var front := -driver.global_basis.z
	cam.global_position = driver.global_position - front * 0.9 + side * 0.5 + Vector3.UP * 2.0
	cam.look_at(driver.global_position + Vector3.UP * 0.3)
	node._hud.visible = false
	cam.fov = 45
	cam.current = true
	for i in 30:
		await process_frame
	await _shot(prefix + "_0floor.png")
	driver.pick_up_controller(0.0)
	var marks := [0.45, 0.85, 2.2]
	var elapsed := 0.0
	for k in marks.size():
		while elapsed < marks[k]:
			await process_frame
			elapsed += 1.0 / 60.0
		await _shot(prefix + "_%d.png" % (k + 1))
	quit()


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
