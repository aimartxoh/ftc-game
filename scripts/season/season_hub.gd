extends Control
## Pantalla de temporada: los 5 eventos (3 regionales, nacional, mundial), el resultado del
## último evento y el siguiente paso. Cada evento empieza en el taller de programación.

const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"
const GOLD := Color(1.0, 0.82, 0.5)
const DIM := Color(1, 1, 1, 0.55)
const GOOD := Color(0.55, 0.9, 0.55)
const BAD := Color(0.95, 0.5, 0.45)

var next_button: Button
var _column: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.09, 0.06, 0.15)
	add_child(background)
	_column = VBoxContainer.new()
	_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_column.offset_left = 60
	_column.offset_right = -60
	_column.offset_top = 40
	_column.offset_bottom = -40
	_column.add_theme_constant_override("separation", 14)
	add_child(_column)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_language"):
		I18n.toggle_language()
		_build()


## Siguiente paso: programar el autónomo del evento o empezar la temporada siguiente.
func next_step() -> void:
	var season := GameState.season
	if season.is_playable():
		get_tree().change_scene_to_file(PROGRAMMING_SCENE)
	elif season.stage == SeasonProgress.Stage.DONE:
		GameState.start_next_season()
		_build()


func _build() -> void:
	for child: Node in _column.get_children():
		child.queue_free()
	var season := GameState.season
	var info := season.season_info()
	_column.add_child(_label(tr(info["title"]) % info["game"], 40, GOLD))
	_column.add_child(_label(tr("SEASON_RULES"), 17, Color(1, 1, 1, 0.8)))
	_column.add_child(_ladder(season))
	_column.add_child(_result_panel())
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(spacer)
	_column.add_child(_label(_status_text(season), 20, Color(1, 1, 1, 0.9)))

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	_column.add_child(bar)
	bar.add_child(_button("BTN_MENU", func() -> void: get_tree().change_scene_to_file(MENU_SCENE)))
	bar.add_child(_button("BTN_RESET_SEASON", func() -> void:
		GameState.reset_season()
		_build()))
	next_button = _button(_next_key(season), next_step)
	next_button.custom_minimum_size = Vector2(380, 50)
	next_button.add_theme_color_override("font_color", GOLD)
	next_button.disabled = not season.is_playable() and season.stage != SeasonProgress.Stage.DONE
	bar.add_child(next_button)
	next_button.call_deferred("grab_focus")


func _next_key(season: SeasonProgress) -> String:
	if season.is_playable():
		return "BTN_PROGRAM_EVENT"
	if season.stage == SeasonProgress.Stage.DONE and season.season + 1 < SeasonProgress.SEASONS.size():
		return "BTN_NEXT_SEASON"
	return "BTN_COMING_SOON"


func _status_text(season: SeasonProgress) -> String:
	if season.is_playable():
		return tr("SEASON_NEXT_EVENT") % season.event_label(tr)
	if season.stage != SeasonProgress.Stage.DONE:
		return tr("SEASON_NOT_BUILT") % season.season_info()["game"]
	return tr("SEASON_OVER_WORLDS") if season.finished_worlds else tr("SEASON_OVER_OUT")


## Fila de eventos con su estado: jugado (lugar), actual, pendiente u omitido.
func _ladder(season: SeasonProgress) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var played := {}
	for result: Dictionary in season.results:
		var key: String = result["event"]
		if key == "EVENT_REGIONAL":
			key += str(result["regional"])
		played[key] = result
	var events := [
		["EVENT_REGIONAL1", tr("EVENT_REGIONAL") % 1], ["EVENT_REGIONAL2", tr("EVENT_REGIONAL") % 2],
		["EVENT_REGIONAL3", tr("EVENT_REGIONAL") % 3], ["EVENT_NATIONAL", tr("EVENT_NATIONAL")],
		["EVENT_WORLDS", tr("EVENT_WORLDS")],
	]
	var current := season.event_key()
	if season.stage == SeasonProgress.Stage.REGIONAL:
		current += str(season.regional + 1)
	for event: Array in events:
		var text: String = event[1]
		var color := DIM
		if played.has(event[0]):
			var result: Dictionary = played[event[0]]
			text += "\n" + tr("RESULT_PLACE") % [result["rank"], result["teams"]]
			color = GOOD if result["advanced"] else BAD
		elif event[0] == current and season.is_playable():
			text += "\n" + tr("EVENT_CURRENT")
			color = GOLD
		else:
			text += "\n-"
		row.add_child(_event_card(text, color))
	return row


func _result_panel() -> Label:
	var result := GameState.last_result
	if result.is_empty():
		return _label("", 18, Color.WHITE)
	var lines: Array[String] = [
		tr("RESULT_SCORE") % [result["score"], result["auto"]],
		tr("RESULT_PLACE") % [result["rank"], result["teams"]],
	]
	if result["award"]:
		lines.append(tr("RESULT_AWARD"))
	if result["advanced"]:
		lines.append(tr("RESULT_ADVANCED"))
	elif result["event"] != "EVENT_WORLDS":
		lines.append(tr("RESULT_NOT_ADVANCED"))
	return _label("\n".join(lines), 20, GOLD)


func _event_card(text: String, color: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(200, 92)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.09, 0.22, 0.9)
	style.border_color = color
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", style)
	var label := _label(text, 18, color)
	card.add_child(label)
	return card


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.add_theme_font_size_override("font_size", 20)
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
