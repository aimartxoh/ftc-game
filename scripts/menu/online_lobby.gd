extends Control
## Sala del partido en línea: crear (da un código) o unirse con el código del amigo. Al
## conectarse, cada uno manda su equipo, su robot y su programa ("hello"); el anfitrión arma el
## partido (los dos en la alianza roja contra 2 equipos de bots) y lo manda ("start").

const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const MATCH_SCENE := "res://scenes/match/match.tscn"

var code_edit: LineEdit
var status_label: Label
var start_button: Button
var _create: Button
var _join: Button
var _online: Node


func _ready() -> void:
	GameState.attract_mode = false
	_online = get_node("/root/Online")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(GameBackdrop.new())
	_build()
	_online.status_changed.connect(func(_s: int) -> void: _refresh())
	_online.room_ready.connect(func(_c: String) -> void: _refresh())
	_online.failed.connect(func(reason: String) -> void: _show_error(reason))
	_online.peer_joined.connect(_say_hello)
	_online.message.connect(_on_message)
	if _online.is_connected_to_peer():
		_say_hello()
	_refresh()
	_autotest()


func _autotest() -> void:
	var mode: String = _online.autotest()
	if mode == "host" and _online.status == 0:
		_online.room_ready.connect(func(code: String) -> void: print("AUTOTEST ROOM ", code))
		_online.message.connect(func(kind: String, _d: Variant) -> void:
			if kind == "hello":
				start_match.call_deferred())
		_online.host_online()
	elif mode.begins_with("guest-") and _online.status == 0:
		_online.join_online(mode.trim_prefix("guest-"))


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(760, 0)
	card.add_theme_stylebox_override("panel", GameTheme.box(GameTheme.PANEL, GameTheme.CREAM, Vector4(3, 3, 3, 3), 0.0, 8,
		Vector4(40, 32, 40, 32), 12))
	card.rotation_degrees = -1.2
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	box.add_child(GameTheme.header(tr("ONLINE_KICKER"), GameTheme.CYAN, 22))
	box.add_child(GameTheme.title(tr("ONLINE_TITLE"), 64))
	box.add_child(_label(tr("ONLINE_INTRO"), 18, GameTheme.DIM))
	var web: bool = _online.online_available()
	if not web:
		box.add_child(_label(tr("ONLINE_WEB_ONLY"), 16, GameTheme.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_create = Button.new()
	_create.text = tr("ONLINE_CREATE") if web else tr("ONLINE_LOCAL_CREATE")
	_create.pressed.connect(func() -> void:
		if web:
			_online.host_online()
		else:
			_online.host_local())
	row.add_child(_create)
	code_edit = LineEdit.new()
	code_edit.max_length = 4
	code_edit.placeholder_text = tr("ONLINE_CODE_HINT")
	code_edit.custom_minimum_size = Vector2(170, 0)
	code_edit.add_theme_font_size_override("font_size", 34)
	code_edit.add_theme_font_override("font", GameTheme.FONT_TITLE)
	code_edit.visible = web
	code_edit.text_changed.connect(func(t: String) -> void:
		var caret := code_edit.caret_column
		code_edit.text = t.to_upper()
		code_edit.caret_column = caret
		_refresh())
	row.add_child(code_edit)
	_join = Button.new()
	_join.text = tr("ONLINE_JOIN") if web else tr("ONLINE_LOCAL_JOIN")
	_join.pressed.connect(func() -> void:
		if web:
			_online.join_online(code_edit.text)
		else:
			_online.join_local())
	row.add_child(_join)
	status_label = _label("", 22, GameTheme.CREAM)
	box.add_child(status_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var back := Button.new()
	back.text = tr("BTN_MENU")
	back.pressed.connect(func() -> void:
		_online.leave()
		get_tree().change_scene_to_file(MENU_SCENE))
	buttons.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	start_button = Button.new()
	start_button.text = tr("ONLINE_START")
	start_button.theme_type_variation = "PrimaryButton"
	start_button.pressed.connect(start_match)
	buttons.add_child(start_button)


func _refresh() -> void:
	var status: int = _online.status
	var busy := _busy(status)
	_create.disabled = busy
	_join.disabled = busy or (code_edit.visible and code_edit.text.length() != 4)
	start_button.visible = status == 4 and _online.hosting
	start_button.disabled = _online.peer_info.is_empty()
	match status:
		1:
			status_label.text = tr("ONLINE_CONNECTING")
		2:
			status_label.text = tr("ONLINE_ROOM") % _online.room_code
		3:
			status_label.text = tr("ONLINE_LINKING")
		4:
			var info: Dictionary = _online.peer_info
			var line := tr("ONLINE_CONNECTED_WAIT") if info.is_empty() \
				else tr("ONLINE_CONNECTED") % [String(info.get("name", "")), String(info.get("number", ""))]
			if not _online.hosting:
				line += "\n" + tr("ONLINE_WAIT_HOST")
			status_label.text = line
		_:
			if status == 0:
				status_label.text = "" if GameState.ready_to_compete() else tr("ONLINE_NEED_PROGRAM")


## Estados de `Online.Status`: 0 OFF, 1 CONNECTING, 2 WAITING, 3 LINKING, 4 CONNECTED, 5 FAILED.
static func _busy(status: int) -> bool:
	return status >= 1 and status <= 4


func _show_error(reason: String) -> void:
	status_label.text = tr("ONLINE_ERR_" + reason)
	_create.disabled = false
	_join.disabled = false


func _say_hello() -> void:
	_online.send("hello", OnlineSetup.my_info(GameState))
	_refresh()


func _on_message(kind: String, data: Variant) -> void:
	if kind == "hello":
		_refresh()
	elif kind == "start" and data is Dictionary and not _online.hosting:
		var setup: Dictionary = (data as Dictionary).duplicate(true)
		setup["online"] = "guest"
		GameState.current_match = setup
		get_tree().change_scene_to_file(MATCH_SCENE)


## Anfitrión: arma el partido y se lo manda al invitado.
func start_match() -> void:
	if not _online.is_connected_to_peer() or _online.peer_info.is_empty():
		return
	var seed_value := randi()
	var setup := OnlineSetup.build(OnlineSetup.my_info(GameState), _online.peer_info, seed_value)
	_online.send("start", setup)
	setup["online"] = "host"
	GameState.current_match = setup
	get_tree().change_scene_to_file(MATCH_SCENE)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
