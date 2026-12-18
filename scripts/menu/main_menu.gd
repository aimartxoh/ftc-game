extends Node
## Menú principal: un match de demostración corre detrás (cámara orbitando, robots de la IA)
## y encima, como en un juego: título, menú vertical (continuar, taller, configuración) y los 3 pasos
## de cada competencia (mejorar el robot, programar el autónomo, competir como driver).
## Los textos usan claves que Godot traduce solo.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const SETTINGS_SCENE := "res://scenes/menu/controls_settings.tscn"
const ENGINEERING_SCENE := "res://scenes/workshop/engineering_workshop.tscn"
const TEAM_SCENE := "res://scenes/menu/team_setup.tscn"
const ONLINE_SCENE := "res://scenes/menu/online_lobby.tscn"

var start_button: Button


func _ready() -> void:
	if not (get_node("/root/Online").autotest() as String).is_empty():
		GameState.attract_mode = false
		get_tree().change_scene_to_file.call_deferred(ONLINE_SCENE)
		return
	GameState.attract_mode = true
	var background := (load(MATCH_SCENE) as PackedScene).instantiate()
	add_child(background)
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_language"):
		I18n.toggle_language()


## Lleva a la pantalla de temporada; desde ahí cada evento empieza en el taller de programación.
func start_competition() -> void:
	GameState.attract_mode = false
	var next := SEASON_SCENE if GameState.season.team_registered else TEAM_SCENE
	get_tree().change_scene_to_file(next)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	# Sombra a la izquierda (donde va el menú) que se abre hacia la derecha: el partido se ve.
	var shade := TextureRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	var gradient := Gradient.new()
	gradient.set_color(0, Color(GameTheme.BG, 0.95))
	gradient.set_color(1, Color(GameTheme.BG, 0.05))
	gradient.add_point(0.45, Color(GameTheme.BG, 0.7))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(1, 0)
	shade.texture = texture
	root.add_child(shade)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 80
	column.offset_right = -60
	column.offset_top = 70
	column.offset_bottom = -40
	column.add_theme_constant_override("separation", 10)
	root.add_child(column)
	var kicker := _label("MENU_KICKER", 22, GameTheme.CYAN, 0, HORIZONTAL_ALIGNMENT_LEFT)
	kicker.add_theme_font_override("font", GameTheme.FONT_HEAD)
	column.add_child(kicker)
	var title := GameTheme.title(tr("MENU_TITLE"), 112, Color.WHITE)
	title.text = "MENU_TITLE"
	column.add_child(title)
	var underline := ColorRect.new()
	underline.color = GameTheme.GOLD
	underline.custom_minimum_size = Vector2(420, 6)
	underline.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(underline)
	column.add_child(_label("MENU_SUBTITLE", 24, Color(1, 1, 1, 0.9), 0, HORIZONTAL_ALIGNMENT_LEFT))

	# Menú vertical de botones grandes.
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0, 40)
	column.add_child(top_gap)
	column.add_child(buttons)
	start_button = Button.new()
	start_button.text = "MENU_CONTINUE" if not GameState.season.results.is_empty() else "MENU_START"
	start_button.theme_type_variation = "PrimaryButton"
	start_button.custom_minimum_size = Vector2(430, 70)
	start_button.add_theme_font_size_override("font_size", 34)
	start_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	start_button.pressed.connect(start_competition)
	buttons.add_child(start_button)
	var workshop := _menu_button("BTN_ENGINEERING", ENGINEERING_SCENE)
	workshop.disabled = not GameState.season.is_playable()
	buttons.add_child(workshop)
	var online := _menu_button("MENU_ONLINE", ONLINE_SCENE)
	online.disabled = not GameState.season.team_registered
	buttons.add_child(online)
	if GameState.season.team_registered:
		buttons.add_child(_menu_button("MENU_TEAM", TEAM_SCENE))
	buttons.add_child(_menu_button("MENU_SETTINGS", SETTINGS_SCENE))
	start_button.call_deferred("grab_focus")

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 14)
	column.add_child(steps)
	steps.add_child(_step_card("01", "STEP_0_TITLE", "STEP_0_DESC"))
	steps.add_child(_step_card("02", "STEP_1_TITLE", "STEP_1_DESC"))
	steps.add_child(_step_card("03", "STEP_2_TITLE", "STEP_2_DESC"))
	column.add_child(_label("MENU_FOOTER", 15, Color(1, 1, 1, 0.55), 0, HORIZONTAL_ALIGNMENT_LEFT))


func _menu_button(key: String, scene: String) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size = Vector2(400, 54)
	button.add_theme_font_size_override("font_size", 26)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(func() -> void:
		GameState.attract_mode = false
		get_tree().change_scene_to_file(scene))
	return button


func _step_card(number: String, title_key: String, desc_key: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(330, 0)
	card.add_theme_stylebox_override("panel", GameTheme.card_style(GameTheme.GOLD, Color(GameTheme.PANEL, 0.85)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var big := GameTheme.title(number, 44, GameTheme.GOLD)
	row.add_child(big)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	row.add_child(box)
	var heading := _label(title_key, 22, Color.WHITE, 0, HORIZONTAL_ALIGNMENT_LEFT)
	heading.add_theme_font_override("font", GameTheme.FONT_HEAD)
	heading.uppercase = true
	box.add_child(heading)
	var desc := _label(desc_key, 15, Color(1, 1, 1, 0.8), 0, HORIZONTAL_ALIGNMENT_LEFT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
	return card


func _label(key: String, size: int, color: Color, outline: int, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = key
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.15, 0.9))
	label.add_theme_constant_override("outline_size", outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
