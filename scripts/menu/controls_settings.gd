extends Control
## Configuración de controles (pedido del usuario, 2026-12-13): cada acción del robot con su
## tecla y su botón del control. Clic en uno y presiona la tecla o el botón nuevo (Esc cancela).
## Si ya lo usaba otra acción, se intercambian. Se guarda en user://controls.cfg.

const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const GOLD := Color(1.0, 0.82, 0.5)

## Acción y tipo ("key"/"pad") que espera una tecla o botón nuevo ("" = ninguna).
var waiting_action := ""
var waiting_kind := ""
var _rows: VBoxContainer
var _difficulty_row: HBoxContainer
var _commentary_row: HBoxContainer
var _status: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(GameBackdrop.new())
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 80
	column.offset_right = -80
	column.offset_top = 30
	column.offset_bottom = -30
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var title := GameTheme.title(tr("SETTINGS_TITLE"), 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(title)
	_difficulty_row = HBoxContainer.new()
	_difficulty_row.add_theme_constant_override("separation", 12)
	_difficulty_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	column.add_child(_difficulty_row)
	_build_difficulty()
	_commentary_row = HBoxContainer.new()
	_commentary_row.add_theme_constant_override("separation", 12)
	_commentary_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	column.add_child(_commentary_row)
	_build_commentary()
	column.add_child(_label(tr("SETTINGS_HELP"), 17, Color(1, 1, 1, 0.8)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", GameTheme.panel_style(GameTheme.PINK))
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.add_child(_rows)
	scroll.add_child(sheet)
	_status = _label("", 18, GOLD)
	column.add_child(_status)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 14)
	column.add_child(bar)
	bar.add_child(_button(tr("BTN_MENU"), func() -> void: get_tree().change_scene_to_file(MENU_SCENE)))
	bar.add_child(_button(tr("BTN_RESET_CONTROLS"), func() -> void:
		GameInput.reset_defaults()
		_status.text = tr("SETTINGS_RESET")
		_refresh()))
	_refresh()


## Dificultad de la IA (ver TeamProfile.DIFFICULTY): la elegida va en amarillo.
func _build_difficulty() -> void:
	for child: Node in _difficulty_row.get_children():
		child.queue_free()
	var caption := _label(tr("SETTINGS_DIFFICULTY"), 20, GOLD)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_difficulty_row.add_child(caption)
	for level in TeamProfile.DIFFICULTY.size():
		var button := _button(tr(String(TeamProfile.DIFFICULTY[level]["key"])), func() -> void:
			GameState.difficulty = level
			_status.text = tr("SETTINGS_DIFFICULTY_SAVED") % tr(String(TeamProfile.DIFFICULTY[level]["key"]))
			_build_difficulty())
		button.custom_minimum_size = Vector2(150, 40)
		if level == GameState.difficulty:
			button.theme_type_variation = "PrimaryButton"
		_difficulty_row.add_child(button)


## Comentaristas: apagados, solo subtítulos o voz (la del sistema) con subtítulos.
func _build_commentary() -> void:
	for child: Node in _commentary_row.get_children():
		child.queue_free()
	var caption := _label(tr("SETTINGS_COMMENTARY"), 20, GOLD)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_commentary_row.add_child(caption)
	for mode in 3:
		var key: String = ["COMMENTARY_OFF", "COMMENTARY_SUBTITLES", "COMMENTARY_VOICE"][mode]
		var button := _button(tr(key), func() -> void:
			GameState.commentary = mode
			_status.text = tr("SETTINGS_COMMENTARY_SAVED") % tr(key)
			_build_commentary())
		button.custom_minimum_size = Vector2(190, 40)
		if mode == GameState.commentary:
			button.theme_type_variation = "PrimaryButton"
		_commentary_row.add_child(button)


func _input(event: InputEvent) -> void:
	if waiting_action.is_empty():
		return
	if event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		waiting_action = ""
		_status.text = tr("SETTINGS_CANCELLED")
		_refresh()
		get_viewport().set_input_as_handled()
		return
	if GameInput.binding_from_event(event).is_empty():
		return
	get_viewport().set_input_as_handled()
	if GameInput.rebind(waiting_action, waiting_kind, event):
		GameInput.save()
		_status.text = tr("SETTINGS_SAVED") % tr("ACTION_" + waiting_action)
	else:
		_status.text = tr("SETTINGS_WRONG_KIND")
	waiting_action = ""
	_refresh()


func _refresh() -> void:
	for child: Node in _rows.get_children():
		child.queue_free()
	var header := HBoxContainer.new()
	header.add_child(_cell(tr("SETTINGS_ACTION"), GOLD, true))
	header.add_child(_cell(tr("SETTINGS_KEYBOARD"), GOLD, false))
	header.add_child(_cell(tr("SETTINGS_GAMEPAD"), GOLD, false))
	_rows.add_child(header)
	for action: String in GameInput.REBINDABLE:
		var row := HBoxContainer.new()
		row.add_child(_cell(tr("ACTION_" + action), Color.WHITE, true))
		for kind: String in ["key", "pad"]:
			var waiting := waiting_action == action and waiting_kind == kind
			var text := tr("SETTINGS_PRESS") if waiting else GameInput.binding_text(action, kind)
			var button := _button(text, _start_waiting.bind(action, kind))
			button.custom_minimum_size = Vector2(240, 34)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
		_rows.add_child(row)


func _start_waiting(action: String, kind: String) -> void:
	waiting_action = action
	waiting_kind = kind
	_status.text = tr("SETTINGS_WAITING") % tr("ACTION_" + action)
	_refresh()


func _cell(text: String, color: Color, wide: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size = Vector2(300 if wide else 240, 0)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(action)
	return button


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
