class_name PauseMenu
extends CanvasLayer
## Pausa del partido (pedido del usuario, 2026-12-18): Esc o P (o Start con el partido corriendo).
## Detiene el partido y deja elegir la vista, ver qué tecla y qué botón hace cada cosa, cambiar
## el sonido, reiniciar el partido o salir (un partido que no se termina no cuenta). En línea el
## partido no se puede detener: el menú se abre encima mientras el partido sigue.

signal view_chosen(view: int)
signal restart_requested
signal exit_requested

const CAMERA_KEYS := ["CAM_BROADCAST", "CAM_CHASE", "CAM_DRIVER", "CAM_ROBOT", "CAM_OVERVIEW"]

## true en el partido en línea: no se pausa el árbol y no se puede reiniciar ni salir.
var online := false
var current_view := 0
var _panel: PanelContainer
var _views: HBoxContainer
var _resume: Button


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.02, 0.1, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(980, 0)
	_panel.add_theme_stylebox_override("panel", GameTheme.panel_style(GameTheme.CYAN))
	center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	var title := GameTheme.title(tr("PAUSE_TITLE") if not online else tr("PAUSE_TITLE_ONLINE"), 54)
	box.add_child(title)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	box.add_child(actions)
	_resume = _button(tr("PAUSE_RESUME"), close)
	_resume.theme_type_variation = "PrimaryButton"
	actions.add_child(_resume)
	if not online:
		actions.add_child(_button(tr("PAUSE_RESTART"), func() -> void:
			Confirm.ask(self, tr("CONFIRM_RESTART_MATCH"), tr("PAUSE_RESTART"), func() -> void:
				close()
				restart_requested.emit())))
		actions.add_child(_button(tr("PAUSE_EXIT"), func() -> void:
			Confirm.ask(self, tr("CONFIRM_EXIT_MATCH"), tr("PAUSE_EXIT"), func() -> void:
				close()
				exit_requested.emit())))
	box.add_child(_heading(tr("PAUSE_CAMERA")))
	_views = HBoxContainer.new()
	_views.add_theme_constant_override("separation", 10)
	box.add_child(_views)
	_build_views()
	box.add_child(SoundControls.new())
	box.add_child(_heading(tr("PAUSE_CONTROLS")))
	box.add_child(_controls_table())
	var note := Label.new()
	note.text = tr("PAUSE_CONTROLS_NOTE")
	note.add_theme_font_size_override("font_size", 15)
	note.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	box.add_child(note)
	visible = false


func open(view: int) -> void:
	current_view = view
	_build_views()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not online:
		get_tree().paused = true
	_resume.call_deferred("grab_focus")


func close() -> void:
	visible = false
	if not online:
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause_menu") or event.is_action_pressed("ui_cancel") \
			or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_P):
		close()
		get_viewport().set_input_as_handled()


func _build_views() -> void:
	if _views == null:
		return
	for child: Node in _views.get_children():
		child.queue_free()
	for i in CAMERA_KEYS.size():
		var button := _button(tr(String(CAMERA_KEYS[i])), func() -> void:
			current_view = i
			view_chosen.emit(i)
			_build_views())
		button.custom_minimum_size = Vector2(170, 44)
		if i == current_view:
			button.theme_type_variation = "PrimaryButton"
		_views.add_child(button)


## Tabla con cada acción, su tecla y su botón del control (los que están asignados ahora).
func _controls_table() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	var input := get_node("/root/GameInput")
	for action: String in input.REBINDABLE:
		var action_label := Label.new()
		action_label.text = tr("ACTION_" + action)
		action_label.add_theme_font_size_override("font_size", 16)
		grid.add_child(action_label)
		var key := Label.new()
		key.text = String(input.binding_text(action, "key"))
		key.add_theme_font_size_override("font_size", 16)
		key.add_theme_color_override("font_color", GameTheme.GOLD)
		grid.add_child(key)
		var pad := Label.new()
		pad.text = String(input.binding_text(action, "pad"))
		pad.add_theme_font_size_override("font_size", 16)
		pad.add_theme_color_override("font_color", GameTheme.CYAN)
		grid.add_child(pad)
	return grid


func _heading(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", GameTheme.GOLD)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(220, 50)
	button.pressed.connect(action)
	return button
