extends SceneTree
## Captura de la pantalla del evento en una fase. Uso:
##   xvfb-run godot --rendering-driver vulkan --resolution 1600x900 --path . \
##     --script res://tests/tools/hub_shot.gd -- <salida.png> [quals|selection|playoffs|done|damaged|worlds] [es|en]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[1] if args.size() > 1 else "quals"
	var state := root.get_node("GameState")
	if args.size() > 2:
		root.get_node("I18n").ready.connect(TranslationServer.set_locale.bind(args[2]), CONNECT_ONE_SHOT)
		TranslationServer.set_locale.call_deferred(args[2])
	state.set("persist", false)
	var season := SeasonProgress.new()
	state.set("season", season)
	if phase == "damaged":
		season.garage.installed = PartsCatalog.COMPETITIVE_BUILD.duplicate()
		season.garage.engineered_event = season.event_id()
		season.garage.damaged = ["front_claw", "drive"]
		season.program = AutoProgram.EXAMPLE.duplicate(true)
	if phase == "worlds":
		season.stage = SeasonProgress.Stage.WORLDS
		season.qualified = true
	var t := season.current_tournament()
	var rounds := 2 if phase in ["quals", "damaged", "worlds"] else t.qual_count()
	for i in rounds:
		t.record_qual(t.simulate_match(t.player_match["red"], t.player_match["blue"]))
	if phase in ["done", "playoffs"]:
		var guard := 0
		while t.phase == Tournament.Phase.SELECTION and guard < 30:
			guard += 1
			var s := t.advance_selection()
			if s == "invited":
				t.player_answer(true)
			elif s == "pick":
				for idx: int in t.rankings():
					if idx != t.player and t.can_be_invited(idx) and t.player_pick(idx):
						break
		guard = 0
		while t.phase != Tournament.Phase.DONE and guard < (20 if phase == "done" else 3):
			guard += 1
			var next := t.next_playoff()
			if next.is_empty():
				break
			t.record_playoff(next["id"], 120, 80)
	var hub: Control = (load("res://scenes/season/season_hub.tscn") as PackedScene).instantiate()
	root.add_child(hub)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(args[0])
	quit()
