extends Control
## Paso 1 de cada competencia: arma el autónomo con bloques (arrastrar y soltar, o clic para añadir),
## pruébalo en el campo de práctica y ve al match como driver. Sin al menos un bloque no se compite.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const TEST_SECONDS := 30.0


## Bloque de la paleta: se arrastra al programa o se añade con un clic.
class PaletteBlock:
	extends Button
	var op := ""
	var workshop: Control

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if disabled:
			return null
		var preview := Label.new()
		preview.text = tr(AutoProgram.BLOCKS[op][0])
		set_drag_preview(preview)
		return {"new_op": op}


## Lista del programa: recibe bloques soltados y permite reordenarlos arrastrando.
class ProgramList:
	extends VBoxContainer
	var workshop: Control

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		return data is Dictionary and (data.has("new_op") or data.has("move_from"))

	func _drop_data(at_position: Vector2, data: Variant) -> void:
		var at := _index_at(at_position.y)
		if data.has("new_op"):
			workshop.insert_block(AutoProgram.make_block(data["new_op"]), at)
		else:
			workshop.move_block(int(data["move_from"]), at)

	func _index_at(y: float) -> int:
		var index := 0
		for child: Control in get_children():
			if child.has_meta("block_index") and y > child.position.y + child.size.y * 0.5:
				index = int(child.get_meta("block_index")) + 1
		return index


## Fila de un bloque del programa: se arrastra para reordenar.
class BlockRow:
	extends PanelContainer
	var index := 0

	func _get_drag_data(_at_position: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = "="
		set_drag_preview(preview)
		return {"move_from": index}

	func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
		return (get_parent() as Control)._can_drop_data(at_position + position, data)

	func _drop_data(at_position: Vector2, data: Variant) -> void:
		(get_parent() as Control)._drop_data(at_position + position, data)


var program: Array = []
var current_block := -1
var go_button: Button
var stop_button: Button

var _list: ProgramList
var _status: Label
var _preview_viewport: SubViewport
var _preview_world: Node3D
var _robot: Robot
var _runner: AutoProgram
var _zones: Dictionary
var _score := AllianceScore.new()
## Ya pasaron los 30 s de la prueba (se evaluó el estacionamiento).
var _auto_over := false
var _test_time := 0.0
## Recorrido del robot en la práctica (x, z, segundo), un punto cada 0.25 s.
var _practice_track: Array[Vector3] = []
## El human player también trabaja en el campo de práctica: así se prueban los clips del autónomo.
var _human_player := HumanPlayer.new()


func _ready() -> void:
	program = GameState.program.duplicate(true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(GameBackdrop.new())

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	for side: String in ["left", "top", "right", "bottom"]:
		root.set("offset_" + side, 16 if side in ["left", "top"] else -16)
	add_child(root)
	root.add_child(_top_bar())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	root.add_child(columns)
	columns.add_child(_palette_panel())
	columns.add_child(_program_panel())
	columns.add_child(_preview_panel())
	_rebuild_list()
	_reset_preview()


func _physics_process(delta: float) -> void:
	if _runner == null or _auto_over:
		return
	_test_time = minf(_test_time + delta, TEST_SECONDS)
	if _practice_track.is_empty() or _test_time - _practice_track[-1].z >= 0.25:
		_practice_track.append(Vector3(_robot.global_position.x, _robot.global_position.z, _test_time))
	_runner.update(delta)
	_human_player.update(delta)
	for zone: ScoringZone in _zones["baskets"]:
		for sample: GameSample in zone.settled_samples(0.5):
			if zone.alliance == FieldSpec.Alliance.RED and sample.can_score_for(FieldSpec.Alliance.RED):
				sample.scored = true
				_score.add(zone.event, true)
	if _test_time >= TEST_SECONDS and not _auto_over:
		_end_test()
		return
	if _runner.done:
		_robot.drive_input = Vector2.ZERO
		_robot.turn_input = 0.0
		_robot.lift_input = 0.0
		_robot.extension_input = 0.0
	_status.text = tr("PROG_STATUS") % [_test_time, TEST_SECONDS, _score.total()]


## A los 30 s el autónomo termina como en un partido: todo se congela donde quedó (robot,
## mecanismos y muestras) y se cuentan estacionarse o el ascenso de nivel 1.
func _end_test(complete := true) -> void:
	_auto_over = true
	stop_button.visible = false
	_runner.done = true
	_robot.drive_input = Vector2.ZERO
	_robot.turn_input = 0.0
	_robot.lift_input = 0.0
	_robot.extension_input = 0.0
	if _robot.hook.side() != 0:
		_robot.hook.input = 0.0
	if _robot.hook.side() != 0 and _robot.hook.touches_low_rung():
		_score.add("ascent_1", true)
	elif (_zones["observation"][FieldSpec.Alliance.RED] as ScoringZone).contains(_robot):
		_score.add("park", true)
	for body: Node in _preview_world.find_children("*", "RigidBody3D", true, false):
		(body as RigidBody3D).freeze = true
	current_block = -1
	if complete:
		_save_practice()
	_rebuild_list()
	_status.text = tr("PROG_STATUS_END") % [TEST_SECONDS, _score.total()]


## Guarda lo que de verdad hizo el programa (pedido del usuario, 2026-12-18: la práctica decía
## 30 puntos y la junta de estrategia estimaba 0). La junta usa esto si no cambió nada.
func _save_practice() -> void:
	var counts := _score.counts
	var finished_at := TEST_SECONDS
	for i in range(_practice_track.size() - 1, 0, -1):
		if _practice_track[i - 1].distance_to(Vector3(_practice_track[i].x, _practice_track[i].y,
				_practice_track[i - 1].z)) > 0.01:
			finished_at = _practice_track[i].z
			break
	GameState.season.practice_result = {
		"key": SeasonProgress.program_key(program, GameState.season.garage.installed),
		"points": _score.total(),
		"specimens": int(counts.get("high_chamber", 0)) + int(counts.get("low_chamber", 0)),
		"samples": int(counts.get("high_basket", 0)) + int(counts.get("low_basket", 0))
			+ int(counts.get("net_zone", 0)),
		"clips": 0,
		"parks": int(counts.get("park", 0)) > 0,
		"seconds": finished_at,
		"track": _practice_track.duplicate(),
		"measured": true,
	}
	GameState.save()


# --- Edición del programa ---------------------------------------------------------------

func insert_block(block: Dictionary, at: int) -> void:
	program.insert(clampi(at, 0, program.size()), block)
	_rebuild_list()


func move_block(from: int, to: int) -> void:
	if from < 0 or from >= program.size():
		return
	var block: Dictionary = program[from]
	program.remove_at(from)
	if to > from:
		to -= 1
	program.insert(clampi(to, 0, program.size()), block)
	_rebuild_list()


func remove_block(index: int) -> void:
	program.remove_at(index)
	_rebuild_list()


## Paso 2: competir como driver con este autónomo.
func go_to_match() -> void:
	if program.is_empty():
		return
	GameState.program = program.duplicate(true)
	GameState.prepare_match()
	get_tree().change_scene_to_file(MATCH_SCENE)


## El programa se guarda en cada cambio (pedido del usuario, 2026-12-18: que no se pierda si
## se deja el juego a medias). Vacío no se guarda encima de uno que ya había.
func _autosave() -> void:
	if not program.is_empty() or GameState.program.is_empty():
		GameState.program = program.duplicate(true)


func _rebuild_list() -> void:
	_autosave()
	if go_button:
		go_button.disabled = program.is_empty()
		go_button.tooltip_text = tr("PROG_NEED_BLOCK") if program.is_empty() else ""
	for child: Node in _list.get_children():
		child.queue_free()
	var hat := _block_panel(Color(0.3, 0.7, 0.35))
	hat.add_child(_text("PROG_HAT", 18, Color.WHITE))
	_list.add_child(hat)
	for i in program.size():
		_list.add_child(_block_row(i))
		if bool(program[i].get("with_next", false)) and i + 1 < program.size():
			# Conector: este bloque y el de abajo corren al mismo tiempo.
			var link := _text("PROG_TOGETHER_LINK", 14, GameTheme.GOLD)
			link.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_list.add_child(link)
	var hint := _text("PROG_DROP_HINT", 14, Color(1, 1, 1, 0.5))
	_list.add_child(hint)


func _block_row(i: int) -> BlockRow:
	var block: Dictionary = program[i]
	var info: Array = AutoProgram.BLOCKS[block["op"]]
	var row := BlockRow.new()
	row.index = i
	row.set_meta("block_index", i)
	var color: Color = AutoProgram.CATEGORY_COLORS[info[1]]
	if i == current_block or (_runner != null and not _runner.done and _runner.active.has(i)):
		color = color.lightened(0.35)
	row.add_theme_stylebox_override("panel", _style(color, 8))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	row.add_child(line)
	var label := Label.new()
	label.text = tr(info[0])
	label.add_theme_font_size_override("font_size", 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var missing := AutoProgram.missing_part(block["op"], GameState.robot_stats())
	if not missing.is_empty():
		# El robot ya no tiene la pieza (se quitó en el taller): el bloque se salta.
		label.text += "  " + tr("PROG_BLOCK_SKIPPED") % tr(missing)
		label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85))
		row.modulate = Color(1, 1, 1, 0.6)
	if block["op"] == "lift":
		var options := OptionButton.new()
		for key: String in ["LIFT_DOWN", "LIFT_LOW", "LIFT_HIGH", "LIFT_CHAMBER_HIGH", "LIFT_CHAMBER_LOW", "LIFT_WALL"]:
			options.add_item(tr(key))
		options.selected = int(block["value"])
		options.item_selected.connect(func(item: int) -> void:
			block["value"] = float(item)
			_autosave())
		line.add_child(options)
	elif float(info[5]) > 0.0:
		var spin := SpinBox.new()
		spin.min_value = info[3]
		spin.max_value = info[4]
		spin.step = info[5]
		spin.value = block["value"]
		spin.suffix = _unit(block["op"])
		spin.value_changed.connect(func(value: float) -> void:
			block["value"] = value
			_autosave())
		line.add_child(spin)
	# «A la vez»: une este bloque con el de abajo (corren al mismo tiempo, como un ParallelAction de
	# los equipos reales). No se puede si comparten mecanismo (salvo dos movimientos = diagonal).
	if i + 1 < program.size():
		var together := Button.new()
		together.toggle_mode = true
		together.button_pressed = bool(block.get("with_next", false))
		together.text = ("✔ " if together.button_pressed else "") + tr("PROG_TOGETHER")
		if not together.button_pressed:
			together.modulate = Color(1, 1, 1, 0.55)
		var allowed := AutoProgram.can_join(program, i)
		together.disabled = not allowed and not together.button_pressed
		together.tooltip_text = tr("PROG_TOGETHER_TIP") if allowed or together.button_pressed else tr("PROG_TOGETHER_NO")
		together.toggled.connect(func(on: bool) -> void:
			block["with_next"] = on
			_rebuild_list())
		line.add_child(together)
	for action: Array in [["^", -1], ["v", 2], ["x", 0]]:
		var button := Button.new()
		button.text = action[0]
		button.custom_minimum_size = Vector2(34, 0)
		var shift: int = action[1]
		if shift == 0:
			button.pressed.connect(remove_block.bind(i))
		else:
			button.pressed.connect(move_block.bind(i, i + shift))
		line.add_child(button)
	return row


func _unit(op: String) -> String:
	if op.begins_with("turn"):
		return "°"
	if op == "wait":
		return "s"
	if op in ["ascend", "align_sample", "intake_color"]:
		return ""
	return "cm"


# --- Prueba en el campo de práctica ----------------------------------------------------

func _run_test() -> void:
	_reset_preview()
	_runner = AutoProgram.new(_robot, program)
	stop_button.visible = true
	_runner.block_started.connect(func(index: int) -> void:
		current_block = index
		_rebuild_list())
	_runner.finished.connect(func() -> void:
		current_block = -1
		_rebuild_list())


## Con un programa vacío no hay nada que perder; si no, se pregunta antes.
func _confirm_replace(message: String, yes_text: String, action: Callable) -> void:
	if program.is_empty():
		action.call()
	else:
		Confirm.ask(self, tr(message) % program.size(), tr(yes_text), action)


## Detener la práctica antes de los 30 s (pedido del usuario, 2026-12-18). Una práctica detenida
## no se guarda como "medida" para la junta de estrategia: solo las completas.
func stop_test() -> void:
	if _runner == null or _auto_over:
		return
	_end_test(false)
	_status.text = tr("PROG_STATUS_STOPPED") % [_test_time, _score.total()]


func _reset_preview() -> void:
	if stop_button:
		stop_button.visible = false
	_runner = null
	_test_time = 0.0
	_practice_track.clear()
	_score = AllianceScore.new()
	_auto_over = false
	current_block = -1
	if _preview_world:
		_preview_world.queue_free()
	_preview_world = Node3D.new()
	_preview_viewport.add_child(_preview_world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, 35, 0)
	light.light_color = Color(1.0, 0.82, 0.62)
	light.shadow_enabled = true
	_preview_world.add_child(light)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.16, 0.13, 0.24)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.6, 0.55, 0.85)
	_preview_world.add_child(environment)
	_zones = FieldBuilder.new().build(_preview_world)
	var preview_samples := FieldBuilder.spawn_samples(_preview_world)
	_robot = Robot.new()
	_robot.stats = GameState.robot_stats()
	_robot.team_number = GameState.team_number
	_robot.position = Vector3(0.6, 0, FieldSpec.HALF - FieldSpec.ROBOT_START_CUBE * 0.5 - 0.02)
	_preview_world.add_child(_robot)
	preview_samples.append(FieldBuilder.preload_specimen(_preview_world, _robot))
	_human_player = HumanPlayer.new()
	_human_player.samples = preview_samples
	_human_player.robots.append(_robot)
	_human_player.alliances.assign([FieldSpec.Alliance.RED])
	_robot.specimen_hung.connect(func(level: String) -> void: _score.add(level, true))
	var camera := Camera3D.new()
	camera.position = Vector3(3.2, 4.0, 3.2)
	camera.fov = 50.0
	_preview_world.add_child(camera)
	camera.look_at(Vector3(0.2, 0, 0))
	camera.current = true
	_status.text = tr("PROG_STATUS") % [0.0, TEST_SECONDS, 0]
	_rebuild_list()


# --- Interfaz ----------------------------------------------------------------------------

func _top_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	var title := GameTheme.title(tr("PROG_TITLE"), 34)
	if GameState.season.is_playable():
		title.text = "%s · %s" % [GameState.season.event_label(tr), tr("PROG_TITLE")]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	bar.add_child(_button("BTN_BACK_SEASON", func() -> void: get_tree().change_scene_to_file(SEASON_SCENE)))
	bar.add_child(title)
	bar.add_child(_button("BTN_EXAMPLE", func() -> void:
		_confirm_replace("CONFIRM_EXAMPLE", "CONFIRM_YES_EXAMPLE", func() -> void:
			program = AutoProgram.EXAMPLE.duplicate(true)
			_rebuild_list())))
	bar.add_child(_button("BTN_CLEAR", func() -> void:
		_confirm_replace("CONFIRM_CLEAR", "CONFIRM_YES_CLEAR", func() -> void:
			program.clear()
			_rebuild_list())))
	bar.add_child(_button("BTN_TEST", _run_test))
	stop_button = _button("BTN_STOP_TEST", stop_test)
	stop_button.visible = false
	bar.add_child(stop_button)
	bar.add_child(_button("BTN_RESET", _reset_preview))
	go_button = _button("BTN_TO_MATCH", go_to_match)
	go_button.theme_type_variation = "PrimaryButton"
	bar.add_child(go_button)
	return bar


func _palette_panel() -> PanelContainer:
	var panel := _panel(250)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(GameTheme.header(tr("PROG_PALETTE"), GameTheme.GOLD, 22))
	box.add_child(_text("PROG_PALETTE_HINT", 13, Color(1, 1, 1, 0.6)))
	box.add_child(_text("PROG_PARTS_HINT", 12, Color(0.75, 1.0, 0.95, 0.8)))
	# Los bloques dependen de las piezas montadas en el taller: lo que falta queda en gris.
	var stats := GameState.robot_stats()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var blocks := VBoxContainer.new()
	blocks.add_theme_constant_override("separation", 6)
	blocks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(blocks)
	box = blocks
	var last_category := ""
	for op: String in AutoProgram.BLOCK_ORDER:
		var info: Array = AutoProgram.BLOCKS[op]
		if info[1] != last_category:
			last_category = info[1]
			box.add_child(_text("CAT_BLOCK_" + last_category.to_upper(), 14, Color(1, 1, 1, 0.75)))
		var block := PaletteBlock.new()
		block.op = op
		block.workshop = self
		block.text = tr(info[0])
		block.alignment = HORIZONTAL_ALIGNMENT_LEFT
		block.add_theme_color_override("font_color", Color(0.1, 0.03, 0.12))
		block.add_theme_color_override("font_hover_color", Color(0.1, 0.03, 0.12))
		var color: Color = AutoProgram.CATEGORY_COLORS[info[1]]
		block.add_theme_stylebox_override("normal", _style(color, 8))
		block.add_theme_stylebox_override("hover", _style(color.lightened(0.15), 8))
		block.add_theme_stylebox_override("pressed", _style(color.darkened(0.1), 8))
		block.pressed.connect(func() -> void: insert_block(AutoProgram.make_block(op), program.size()))
		var missing := AutoProgram.missing_part(op, stats)
		if not missing.is_empty():
			block.disabled = true
			block.modulate = Color(1, 1, 1, 0.45)
			block.tooltip_text = tr(missing)
			block.add_theme_stylebox_override("disabled", _style(color.darkened(0.45), 8))
		box.add_child(block)
	return panel


func _program_panel() -> PanelContainer:
	var panel := _panel(430)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(GameTheme.header(tr("PROG_PROGRAM"), GameTheme.PINK, 22))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = ProgramList.new()
	_list.workshop = self
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	var stats := GameState.robot_stats()
	if not stats.can_strafe:
		box.add_child(_text("PROG_TANK_WARNING", 13, Color(1.0, 0.7, 0.5)))
	var missing: Array[String] = []
	var hardware := [
		[stats.has_claw, "HW_CLAW"], [stats.lift_stages > 0, "HW_LIFT"],
		[stats.extension_max > 0.0, "HW_SLIDE"],
	]
	for item: Array in hardware:
		if not item[0]:
			missing.append(tr(item[1]))
	if not missing.is_empty():
		var warning := _text("PROG_HARDWARE_WARNING", 13, Color(1.0, 0.7, 0.5))
		warning.text = tr("PROG_HARDWARE_WARNING") % ", ".join(missing)
		box.add_child(warning)
	return panel


func _preview_panel() -> PanelContainer:
	var panel := _panel(0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(GameTheme.header(tr("PROG_PREVIEW"), GameTheme.CYAN, 22))
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(container)
	_preview_viewport = SubViewport.new()
	_preview_viewport.own_world_3d = true
	container.add_child(_preview_viewport)
	_status = _text("", 17, Color(1.0, 0.82, 0.5))
	box.add_child(_status)
	return panel


func _panel(width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	panel.add_theme_stylebox_override("panel", GameTheme.panel_style(GameTheme.PINK))
	return panel


func _block_panel(color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(color, 8))
	return panel


## Bloque con aspecto de estampa: color de su categoría, borde crema y sombra dura.
func _style(color: Color, radius: int) -> StyleBoxFlat:
	return GameTheme.box(color, Color(GameTheme.CREAM, 0.85), Vector4(2, 2, 2, 2), 0.0, radius, Vector4(10, 7, 10, 7), 3)


func _text(key: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = key
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.pressed.connect(action)
	return button
