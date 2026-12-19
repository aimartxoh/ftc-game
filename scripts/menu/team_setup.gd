extends Control
## Lo primero del juego (pedido del usuario, 2026-12-13): registrar tu equipo. Le pones nombre y
## eliges su número (se propone uno al azar). Los números van del 60000 al 99999: FIRST ha asignado
## hasta los 33,000 y tantos, así que ninguno es de un equipo real. Se guarda con la partida y se
## queda en todas las temporadas.

const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
## Nombres ficticios para «Nombre al azar» (por si en el celular no aparece el teclado).
const RANDOM_NAMES := [
	"Engranes del Valle", "Tornillos Locos", "Chispa Robótica", "Los Ingeniosos", "Circuito Jaguar",
	"Robo Halcones", "Piñones de Fuego", "Código Volcán", "Mecha Colibrí", "Rueda Libre",
]

var name_edit: LineEdit
var number_edit: LineEdit
var go_button: Button
var _error: Label
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(GameBackdrop.new())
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
	box.add_child(GameTheme.header(tr("TEAM_SETUP_KICKER"), GameTheme.PINK, 22))
	box.add_child(GameTheme.title(tr("TEAM_SETUP_TITLE"), 64))
	var intro := _label(tr("TEAM_SETUP_INTRO"), 18, GameTheme.DIM)
	box.add_child(intro)
	box.add_child(_label(tr("TEAM_NAME"), 20, GameTheme.GOLD))
	name_edit = LineEdit.new()
	name_edit.max_length = 28
	name_edit.placeholder_text = tr("TEAM_NAME_HINT")
	name_edit.add_theme_font_size_override("font_size", 30)
	name_edit.add_theme_font_override("font", GameTheme.FONT_HEAD)
	name_edit.text_changed.connect(func(_t: String) -> void: _validate())
	name_edit.gui_input.connect(_touch_prompt.bind(name_edit, "TEAM_NAME"))
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 12)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_edit)
	var random_name := Button.new()
	random_name.text = tr("TEAM_NAME_RANDOM")
	random_name.pressed.connect(roll_name)
	name_row.add_child(random_name)
	box.add_child(name_row)
	box.add_child(_label(tr("TEAM_NUMBER"), 20, GameTheme.GOLD))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	number_edit = LineEdit.new()
	number_edit.max_length = 5
	number_edit.custom_minimum_size = Vector2(220, 0)
	number_edit.add_theme_font_size_override("font_size", 40)
	number_edit.add_theme_font_override("font", GameTheme.FONT_TITLE)
	number_edit.text_changed.connect(func(_t: String) -> void: _validate())
	number_edit.gui_input.connect(_touch_prompt.bind(number_edit, "TEAM_NUMBER"))
	row.add_child(number_edit)
	var dice := Button.new()
	dice.text = tr("TEAM_NUMBER_RANDOM")
	dice.pressed.connect(roll_number)
	row.add_child(dice)
	box.add_child(_label(tr("TEAM_NUMBER_RULE") % [TeamProfile.NUMBER_MIN, TeamProfile.NUMBER_MAX], 15, GameTheme.DIM))
	_error = _label("", 16, GameTheme.BAD)
	box.add_child(_error)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var back := Button.new()
	back.text = tr("BTN_MENU")
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	buttons.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	go_button = Button.new()
	go_button.text = tr("TEAM_SETUP_GO")
	go_button.theme_type_variation = "PrimaryButton"
	go_button.pressed.connect(register)
	buttons.add_child(go_button)
	var season := GameState.season
	name_edit.text = season.team_name if season.team_registered else ""
	number_edit.text = season.team_number if season.team_registered else ""
	if number_edit.text.is_empty():
		roll_number()
	_validate()
	name_edit.call_deferred("grab_focus")


func roll_name() -> void:
	name_edit.text = RANDOM_NAMES[_rng.randi() % RANDOM_NAMES.size()]
	_validate()


## En el navegador del celular (pedido del usuario, 2026-12-18: "no me registra nada") el teclado
## del teléfono no sale para los campos de Godot. Al tocarlos se abre el cuadro de texto del propio
## navegador (window.prompt) y lo escrito pasa al campo. Si el navegador no deja abrirlo (algunos
## marcos lo bloquean), queda «Nombre al azar».
func _touch_prompt(event: InputEvent, edit: LineEdit, title_key: String) -> void:
	if not OS.has_feature("web") or not DisplayServer.is_touchscreen_available():
		return
	var tapped := event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed
	var clicked := event is InputEventMouseButton and not (event as InputEventMouseButton).pressed
	if not (tapped or clicked):
		return
	var script := "prompt(%s, %s)" % [JSON.stringify(tr(title_key)), JSON.stringify(edit.text)]
	var asked: Variant = JavaScriptBridge.eval(script, true)
	if asked is String:
		edit.text = String(asked).strip_edges().left(edit.max_length)
		_validate()
	edit.release_focus()


func roll_number() -> void:
	number_edit.text = str(_rng.randi_range(TeamProfile.NUMBER_MIN, TeamProfile.NUMBER_MAX))
	_validate()


## "" si el nombre y el número sirven; si no, la clave del problema.
func problem() -> String:
	if name_edit.text.strip_edges().length() < 2:
		return "TEAM_ERR_NAME"
	if not number_edit.text.is_valid_int():
		return "TEAM_ERR_NUMBER"
	var number := number_edit.text.to_int()
	if number < TeamProfile.NUMBER_MIN or number > TeamProfile.NUMBER_MAX:
		return "TEAM_ERR_NUMBER"
	return ""


func _validate() -> void:
	var key := problem()
	go_button.disabled = not key.is_empty()
	_error.text = "" if key.is_empty() or name_edit.text.is_empty() else tr(key)


func register() -> void:
	if not problem().is_empty():
		GameTheme.play("error")
		return
	GameState.register_team(name_edit.text, number_edit.text)
	GameTheme.play("confirm")
	get_tree().change_scene_to_file(SEASON_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ENTER:
		register()


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
