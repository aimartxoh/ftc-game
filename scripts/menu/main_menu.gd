extends Node
## Menú principal: un match de demostración corre detrás (cámara orbitando, robots de la IA)
## y encima se explica el orden de cada competencia: 1) programar el autónomo, 2) competir como driver.
## Los textos usan claves que Godot traduce solo.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const SETTINGS_SCENE := "res://scenes/menu/controls_settings.tscn"
const ENGINEERING_SCENE := "res://scenes/workshop/engineering_workshop.tscn"
const GOLD := Color(1.0, 0.82, 0.5)

var start_button: Button


func _ready() -> void:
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
	get_tree().change_scene_to_file(SEASON_SCENE)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.08, 0.05, 0.14, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 60
	column.offset_right = -60
	column.offset_top = 60
	column.offset_bottom = -40
	column.add_theme_constant_override("separation", 14)
	root.add_child(column)

	column.add_child(_label("MENU_TITLE", 76, GOLD, 10))
	column.add_child(_label("MENU_SUBTITLE", 24, Color(1, 1, 1, 0.9), 6))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 16)
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(steps)
	steps.add_child(_step_card("STEP_0_TITLE", "STEP_0_DESC"))
	steps.add_child(_step_card("STEP_1_TITLE", "STEP_1_DESC"))
	steps.add_child(_step_card("STEP_2_TITLE", "STEP_2_DESC"))

	var center := CenterContainer.new()
	column.add_child(center)
	start_button = Button.new()
	start_button.text = "MENU_CONTINUE" if not GameState.season.results.is_empty() else "MENU_START"
	start_button.custom_minimum_size = Vector2(360, 56)
	start_button.add_theme_font_size_override("font_size", 26)
	start_button.add_theme_color_override("font_color", GOLD)
	start_button.pressed.connect(start_competition)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	center.add_child(buttons)
	buttons.add_child(start_button)
	var workshop := Button.new()
	workshop.text = "BTN_ENGINEERING"
	workshop.custom_minimum_size = Vector2(300, 56)
	workshop.add_theme_font_size_override("font_size", 22)
	workshop.disabled = not GameState.season.is_playable()
	workshop.pressed.connect(func() -> void:
		GameState.attract_mode = false
		get_tree().change_scene_to_file(ENGINEERING_SCENE))
	buttons.add_child(workshop)
	var settings := Button.new()
	settings.text = "MENU_SETTINGS"
	settings.custom_minimum_size = Vector2(240, 56)
	settings.add_theme_font_size_override("font_size", 22)
	settings.pressed.connect(func() -> void:
		GameState.attract_mode = false
		get_tree().change_scene_to_file(SETTINGS_SCENE))
	buttons.add_child(settings)
	start_button.call_deferred("grab_focus")

	column.add_child(_label("MENU_FOOTER", 16, Color(1, 1, 1, 0.7), 4))


func _step_card(title_key: String, desc_key: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(340, 150)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.09, 0.22, 0.82)
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	box.add_child(_label(title_key, 28, GOLD, 4, HORIZONTAL_ALIGNMENT_LEFT))
	var desc := _label(desc_key, 17, Color(1, 1, 1, 0.85), 2, HORIZONTAL_ALIGNMENT_LEFT)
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
