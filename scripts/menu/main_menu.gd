extends Node
## Menú principal: un match de demostración corre detrás (cámara orbitando, robots de la IA)
## y encima se elige el rol de la temporada. Los textos usan claves que Godot traduce solo.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const ROLES := [
	[GameState.Role.MECHANIC, "ROLE_MECHANIC", "ROLE_DESC_MECHANIC"],
	[GameState.Role.PROGRAMMER, "ROLE_PROGRAMMER", "ROLE_DESC_PROGRAMMER"],
	[GameState.Role.MARKETING, "ROLE_MARKETING", "ROLE_DESC_MARKETING"],
	[GameState.Role.DRIVER, "ROLE_DRIVER", "ROLE_DESC_DRIVER"],
	[GameState.Role.HUMAN_PLAYER, "ROLE_HUMAN_PLAYER", "ROLE_DESC_HUMAN_PLAYER"],
]
const GOLD := Color(1.0, 0.82, 0.5)

var play_buttons: Array[Button] = []


func _ready() -> void:
	GameState.attract_mode = true
	var background := (load(MATCH_SCENE) as PackedScene).instantiate()
	add_child(background)
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_language"):
		I18n.toggle_language()


func start_role(role: GameState.Role) -> void:
	GameState.role = role
	GameState.attract_mode = false
	match role:
		GameState.Role.MECHANIC:
			get_tree().change_scene_to_file("res://scenes/workshop/shop.tscn")
		GameState.Role.PROGRAMMER:
			get_tree().change_scene_to_file("res://scenes/workshop/programming_workshop.tscn")
		_:
			get_tree().change_scene_to_file(MATCH_SCENE)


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

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(cards)
	for entry: Array in ROLES:
		cards.add_child(_role_card(entry[0], entry[1], entry[2]))

	column.add_child(_label("MENU_FOOTER", 16, Color(1, 1, 1, 0.7), 4))
	for button: Button in play_buttons:
		if not button.disabled:
			button.call_deferred("grab_focus")
			break


func _role_card(role: GameState.Role, name_key: String, desc_key: String) -> PanelContainer:
	var playable := GameState.PLAYABLE_ROLES.has(role)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(205, 230)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.09, 0.22, 0.82)
	style.border_color = GOLD if playable else Color(1, 1, 1, 0.25)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(_label(name_key, 30, GOLD if playable else Color(1, 1, 1, 0.85), 4, HORIZONTAL_ALIGNMENT_LEFT))
	var desc := _label(desc_key, 17, Color(1, 1, 1, 0.82), 2, HORIZONTAL_ALIGNMENT_LEFT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(desc)

	var button := Button.new()
	button.text = "ROLE_PLAY" if playable else "ROLE_SOON"
	button.disabled = not playable
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(start_role.bind(role))
	box.add_child(button)
	play_buttons.append(button)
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
