extends SceneTree
## Captura del taller de ingeniería. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \\
##     --script res://tests/tools/engineering_shot.gd -- <salida.png> [build|drag|stowed|side|expanded|damaged]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[1] if args.size() > 1 else "build"
	var state := root.get_node("GameState")
	state.set("persist", false)
	await process_frame
	TranslationServer.set_locale("es")
	var season := SeasonProgress.new()
	state.set("season", season)
	var shop: Control = (load("res://scenes/workshop/engineering_workshop.tscn") as PackedScene).instantiate()
	root.add_child(shop)
	for i in 3:
		await process_frame
	shop.install("electronics", "expansion_hub")
	shop.install("drive", "drive_mecanum")
	shop.install("front_lift", "lift_3")
	shop.install("front_claw", "claw_wrist")
	shop.install("back_hook", "hook_l2")
	if phase == "build":
		shop.select_part("claw_roller")
	if phase == "drag":
		shop.select_part("slide_30")
		shop.view.hover_socket = "back_slide"
		shop._status(tr(shop.view.reason_for("back_slide")), Color(1.0, 0.5, 0.45))
	elif phase == "stowed":
		shop.view.set_mode(EngineeringView.Mode.STOWED)
	elif phase == "side":
		# El robot del usuario (2026-12-14): tracción, gancho atrás, brazo adelante, de lado.
		shop.install("drive", "drive_traction")
		shop.install("front_slide", "slide_30")
		shop.install("left", "bumper")
		shop.view.set_mode(EngineeringView.Mode.STOWED)
		shop.view.set_view(PI * 0.5, 0.0)
	elif phase == "damaged":
		# Después de un choque: la garra y un módulo de ruedas rotos, hay que repararlos.
		shop.confirm()
		shop.garage.damage(["front_claw", "drive"])
		shop.refresh()
	elif phase == "expanded":
		shop.view.set_mode(EngineeringView.Mode.EXPANDED)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
