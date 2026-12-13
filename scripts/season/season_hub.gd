extends Control
## Pantalla del evento y la temporada (pedido del usuario, 2026-12-13):
## - Arriba: la temporada (3 regionales, nacional, mundial) con lo que pasó en cada evento.
## - Izquierda, según la fase del evento: tu próximo partido (alianza, compañero, rivales y sus
##   estadísticas), la selección de alianzas (elegir o aceptar/rechazar con los datos de cada
##   equipo), la llave de playoffs o los premios y quién avanza.
## - Derecha: la tabla de clasificación con puntos, como en ftc-events.
## Cada partido empieza en el taller de programación (el programa se guarda y se ajusta).

const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"
const ENGINEERING_SCENE := "res://scenes/workshop/engineering_workshop.tscn"
const GOLD := Color(1.0, 0.82, 0.5)
const DIM := Color(1, 1, 1, 0.55)
const GOOD := Color(0.55, 0.9, 0.55)
const BAD := Color(0.95, 0.5, 0.45)
const RED_TEXT := Color(1.0, 0.5, 0.45)
const BLUE_TEXT := Color(0.55, 0.7, 1.0)
const BG := Color(0.09, 0.06, 0.15)
const PANEL := Color(0.13, 0.09, 0.22, 0.92)

## Botón de la acción principal (jugar, continuar, siguiente temporada...).
var next_button: Button
var _column: VBoxContainer
## Último aviso de la selección (por ejemplo, un equipo que rechazó tu invitación).
var _notice := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = BG
	add_child(background)
	_column = VBoxContainer.new()
	_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_column.offset_left = 40
	_column.offset_right = -40
	_column.offset_top = 24
	_column.offset_bottom = -24
	_column.add_theme_constant_override("separation", 12)
	add_child(_column)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_language"):
		I18n.toggle_language()
		_build()


## Acción principal: jugar el siguiente partido, cerrar el evento o empezar otra temporada.
func next_step() -> void:
	var season := GameState.season
	var t := GameState.tournament()
	if t != null and t.phase == Tournament.Phase.DONE:
		GameState.close_event()
	elif t != null and not GameState.match_setup().is_empty():
		var next := ENGINEERING_SCENE if GameState.needs_engineering() else PROGRAMMING_SCENE
		get_tree().change_scene_to_file(next)
		return
	elif t != null and t.phase == Tournament.Phase.PLAYOFFS:
		t.next_playoff()  # el jugador ya no juega: se simula el resto
		GameState.save()
	elif season.stage == SeasonProgress.Stage.DONE:
		GameState.start_next_season()
	_build()


func _build() -> void:
	for child: Node in _column.get_children():
		child.queue_free()
	var season := GameState.season
	var info := season.season_info()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	_column.add_child(header)
	var title := _label(tr(info["title"]) % info["game"], 30, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_child(title)
	var money := _label(tr("HUB_MONEY") % season.garage.money, 18, GOOD)
	money.tooltip_text = tr("HUB_PRIZE_RULES")
	money.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_child(money)
	header.add_child(_ladder(season))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	_column.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	left.add_theme_constant_override("separation", 10)
	body.add_child(_scroll(left))
	var t := GameState.tournament()
	if t != null:
		_event_panel(t, left)
		body.add_child(_rankings_panel(t))
	else:
		_season_panel(season, left)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 12)
	_column.add_child(bar)
	bar.add_child(_button("BTN_MENU", func() -> void: get_tree().change_scene_to_file(MENU_SCENE)))
	bar.add_child(_button("BTN_RESET_SEASON", func() -> void:
		GameState.reset_season()
		_build()))
	if GameState.engineering_open() and not GameState.needs_engineering():
		bar.add_child(_button("BTN_ENGINEERING", func() -> void: get_tree().change_scene_to_file(ENGINEERING_SCENE)))
	var key := _next_key(season, t)
	next_button = _button(key, next_step)
	next_button.custom_minimum_size = Vector2(380, 50)
	next_button.add_theme_color_override("font_color", GOLD)
	next_button.disabled = key == "BTN_COMING_SOON" or key == "BTN_WAIT_SELECTION"
	next_button.visible = not season.choice_pending
	bar.add_child(next_button)
	if not next_button.disabled:
		next_button.call_deferred("grab_focus")


func _next_key(season: SeasonProgress, t: Tournament) -> String:
	if t != null:
		if t.phase == Tournament.Phase.DONE:
			return "BTN_CONTINUE"
		if t.phase == Tournament.Phase.SELECTION:
			return "BTN_WAIT_SELECTION"
		if not GameState.match_setup().is_empty():
			return "BTN_GO_ENGINEERING" if GameState.needs_engineering() else "BTN_PLAY_MATCH"
		return "BTN_SIM_PLAYOFFS"
	if season.stage == SeasonProgress.Stage.DONE and season.season + 1 < SeasonProgress.SEASONS.size():
		return "BTN_NEXT_SEASON"
	return "BTN_COMING_SOON"


# --- Temporada -----------------------------------------------------------------------------

## Fila de eventos con lo que pasó en cada uno.
func _ladder(season: SeasonProgress) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var played := {}
	for result: Dictionary in season.results:
		var key := String(result["event"]).replace("_PRACTICE", "")
		if key == "EVENT_REGIONAL":
			key += str(result["regional"])
		played[key] = result
	var events := [
		["EVENT_REGIONAL1", tr("EVENT_REGIONAL") % 1], ["EVENT_REGIONAL2", tr("EVENT_REGIONAL") % 2],
		["EVENT_REGIONAL3", tr("EVENT_REGIONAL") % 3], ["EVENT_NATIONAL", tr("EVENT_NATIONAL")],
		["EVENT_WORLDS", tr("EVENT_WORLDS")],
	]
	var current := season.event_key().replace("_PRACTICE", "")
	if season.stage == SeasonProgress.Stage.REGIONAL:
		current += str(season.regional + 1)
	for event: Array in events:
		var text: String = event[1]
		var color := DIM
		if played.has(event[0]):
			var result: Dictionary = played[event[0]]
			text += "\n" + tr(String(result.get("finish", "FINISH_NO_PLAYOFFS")))
			text += "  $%d" % int(result.get("prize", 0))
			color = GOOD if result.get("advanced", false) else (GOLD if result.get("practice", false) else BAD)
		elif event[0] == current and season.is_playable():
			text += "\n" + tr("EVENT_CURRENT")
			color = GOLD
		else:
			text += "\n-"
		row.add_child(_card(_label(text, 15, color), Vector2(150, 64), color))
	return row


func _season_panel(season: SeasonProgress, parent: VBoxContainer) -> void:
	parent.add_child(_label(tr("SEASON_RULES"), 18, Color(1, 1, 1, 0.85)))
	_last_event(parent)
	if season.choice_pending:
		parent.add_child(_label(tr("CHOICE_QUALIFIED") % (season.regional + 2), 22, GOLD))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 16)
		row.add_child(_button(tr("BTN_PRACTICE") % (season.regional + 2), func() -> void:
			season.choose_practice()
			GameState.save()
			_build()))
		row.add_child(_button("BTN_GO_NATIONALS", func() -> void:
			season.choose_nationals()
			GameState.save()
			_build()))
		parent.add_child(row)
	elif season.stage == SeasonProgress.Stage.DONE:
		var key := "SEASON_OVER_OUT"
		if season.world_champion:
			key = "SEASON_OVER_CHAMPION"
		elif season.finished_worlds:
			key = "SEASON_OVER_WORLDS"
		parent.add_child(_label(tr(key), 22, GOLD))
	elif not season.is_playable():
		parent.add_child(_label(tr("SEASON_NOT_BUILT") % season.season_info()["game"], 22, GOLD))


func _last_event(parent: VBoxContainer) -> void:
	var result := GameState.last_result
	if result.is_empty() or not result.has("finish"):
		return
	var lines: Array[String] = [
		tr("RESULT_PLACE") % [result["rank"], result["teams"]], tr(String(result["finish"])),
	]
	for award: String in result["awards"]:
		lines.append(tr("AWARD_WON") % tr("AWARD_" + award))
	lines.append(tr("HUB_PRIZE") % int(result.get("prize", 0)))
	if result["practice"]:
		lines.append(tr("RESULT_PRACTICE"))
	elif result["advanced"]:
		lines.append(tr("RESULT_ADVANCED"))
	elif result["event"] != "EVENT_WORLDS":
		lines.append(tr("RESULT_NOT_ADVANCED"))
	parent.add_child(_label("\n".join(lines), 20, GOLD))


# --- Evento --------------------------------------------------------------------------------

func _event_panel(t: Tournament, parent: VBoxContainer) -> void:
	var season := GameState.season
	var heading := "%s · %s" % [season.event_label(tr), tr("LEVEL_TEAMS") % _team_count(t)]
	parent.add_child(_label(heading, 24, GOLD))
	_last_match(parent)
	match t.phase:
		Tournament.Phase.QUALS:
			_next_match_card(t, parent)
		Tournament.Phase.SELECTION:
			_selection_panel(t, parent)
		Tournament.Phase.PLAYOFFS, Tournament.Phase.FINALS:
			_playoff_panel(t, parent)
			_next_match_card(t, parent)
		Tournament.Phase.DONE:
			_playoff_panel(t, parent)
			_awards_panel(t, parent)


func _team_count(t: Tournament) -> int:
	return Tournament.WORLD_TEAMS if t.level == Tournament.Level.WORLDS else t.teams.size()


## Resultado del partido que se acaba de jugar.
func _last_match(parent: VBoxContainer) -> void:
	var last := GameState.last_match
	if last.is_empty():
		return
	var ours: int = last["player_alliance"]
	var mine := int(last["red_score"] if ours == FieldSpec.Alliance.RED else last["blue_score"])
	var theirs := int(last["blue_score"] if ours == FieldSpec.Alliance.RED else last["red_score"])
	var key := "LAST_MATCH_TIE"
	if mine > theirs:
		key = "LAST_MATCH_WIN"
	elif mine < theirs:
		key = "LAST_MATCH_LOSS"
	var text := tr(key) % [int(last["red_score"]), int(last["blue_score"])]
	parent.add_child(_label(text, 18, GOOD if mine > theirs else (BAD if mine < theirs else DIM)))


## Tu próximo partido: tu alianza, tu compañero y los rivales con sus estadísticas.
func _next_match_card(t: Tournament, parent: VBoxContainer) -> void:
	var setup := GameState.match_setup()
	if setup.is_empty():
		if t.phase == Tournament.Phase.PLAYOFFS:
			parent.add_child(_label(tr("PLAYOFFS_OUT"), 20, DIM))
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var title: String
	match String(setup["kind"]):
		"qual":
			title = tr("MATCH_QUAL") % [int(setup["label"]), t.qual_count()]
		"playoff":
			title = tr("MATCH_PLAYOFF") % int(setup["label"])
		_:
			title = tr("MATCH_FINAL_SEMI") if int(setup["label"]) == 1 else tr("MATCH_FINAL")
	box.add_child(_label(tr("NEXT_MATCH") % title, 22, Color.WHITE))
	var mine: FieldSpec.Alliance = setup["player_alliance"]
	var rival := FieldSpec.Alliance.BLUE if mine == FieldSpec.Alliance.RED else FieldSpec.Alliance.RED
	for alliance: FieldSpec.Alliance in [mine, rival]:
		var color := RED_TEXT if alliance == FieldSpec.Alliance.RED else BLUE_TEXT
		var key := "YOUR_ALLIANCE" if alliance == mine else "RIVAL_ALLIANCE"
		var name_key := "HUD_RED" if alliance == FieldSpec.Alliance.RED else "HUD_BLUE"
		box.add_child(_label(tr(key) % tr(name_key), 19, color))
		for team: Dictionary in setup["teams"][alliance]:
			box.add_child(_team_line(t, String(team["number"]), color))
	parent.add_child(_card(box, Vector2(0, 0), GOLD))


## Una línea con los datos de un equipo: número, nombre, lugar y promedios.
func _team_line(t: Tournament, number: String, color: Color) -> Label:
	var idx := -1
	for i in t.teams.size():
		if t.teams[i].number == number:
			idx = i
	if idx < 0:
		return _label(number, 17, color)
	var team := t.teams[idx]
	var you := " (%s)" % tr("YOU") if idx == t.player else ""
	var text := "%s %s%s" % [team.number, team.name, you]
	if team.plays > 0:
		text += "  ·  " + tr("TEAM_STATS") % [
			t.rank_of(idx), team.average(team.points_sum), team.average(team.auto_sum), team.average(team.ascent_sum),
		]
	else:
		text += "  ·  " + tr("TEAM_NO_STATS")
	var label := _label(text, 17, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


# --- Selección de alianzas -----------------------------------------------------------------

func _selection_panel(t: Tournament, parent: VBoxContainer) -> void:
	var state := t.advance_selection()
	GameState.save()
	parent.add_child(_label(tr("SELECTION_TITLE") % t.alliance_count(), 22, Color.WHITE))
	parent.add_child(_label(tr("SELECTION_RULES"), 16, DIM))
	parent.add_child(_alliances_list(t))
	if not _notice.is_empty():
		parent.add_child(_label(_notice, 18, BAD))
		_notice = ""
	match state:
		"pick":
			parent.add_child(_label(tr("SELECTION_YOUR_PICK") % (t.selection_turn + 1), 20, GOLD))
			for idx: int in _pick_options(t):
				parent.add_child(_option_row(t, idx))
		"invited":
			var lead := t.teams[t.invited_by]
			var text := tr("SELECTION_INVITED") % [t.selection_turn + 1, lead.number, lead.name, t.rank_of(t.invited_by)]
			parent.add_child(_label(text, 20, GOLD))
			parent.add_child(_team_line(t, lead.number, Color.WHITE))
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 16)
			row.add_child(_button("BTN_ACCEPT", func() -> void:
				t.player_answer(true)
				GameState.save()
				_build()))
			row.add_child(_button("BTN_DECLINE", func() -> void:
				t.player_answer(false)
				GameState.save()
				_build()))
			parent.add_child(row)
		"done":
			if t.player_alliance() == 0:
				parent.add_child(_label(tr("SELECTION_LEFT_OUT"), 20, BAD))
			_build.call_deferred()


func _alliances_list(t: Tournament) -> Label:
	var lines: Array[String] = []
	for i in t.alliances.size():
		var members: Array = t.alliances[i]
		var names := members.map(func(idx: int) -> String:
			return t.teams[idx].number + (" (%s)" % tr("YOU") if idx == t.player else ""))
		lines.append(tr("ALLIANCE_N") % [i + 1, ", ".join(names)])
	var label := _label("\n".join(lines), 17, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return label


## Los equipos que puedes invitar, ordenados por lugar en la tabla (los primeros 12).
func _pick_options(t: Tournament) -> Array[int]:
	var out: Array[int] = []
	for idx: int in t.rankings():
		if idx != t.player and t.can_be_invited(idx):
			out.append(idx)
		if out.size() >= 12:
			break
	return out


func _option_row(t: Tournament, idx: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var line := _team_line(t, t.teams[idx].number, Color.WHITE)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(line)
	var invite := _button("BTN_INVITE", func() -> void:
		if not t.player_pick(idx):
			_notice = tr("SELECTION_DECLINED") % t.teams[idx].number
		GameState.save()
		_build())
	invite.custom_minimum_size = Vector2(130, 36)
	row.add_child(invite)
	return row


# --- Playoffs y premios --------------------------------------------------------------------

func _playoff_panel(t: Tournament, parent: VBoxContainer) -> void:
	var lines: Array[String] = []
	lines.append(tr("ALLIANCES_TITLE"))
	for i in t.alliances.size():
		var members: Array = t.alliances[i]
		var mark := "  ◀ %s" % tr("YOU") if members.has(t.player) else ""
		var numbers := members.map(func(idx: int) -> String: return t.teams[idx].number)
		lines.append(tr("ALLIANCE_N") % [i + 1, ", ".join(numbers)] + mark)
	lines.append("")
	lines.append(tr("BRACKET_TITLE"))
	var ids: Array = t.playoff_results.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b) if typeof(a) != typeof(b) else a < b)
	for id: Variant in ids:
		var r: Dictionary = t.playoff_results[id]
		if typeof(id) == TYPE_INT:
			lines.append(tr("BRACKET_LINE") % [
				int(id), int(r["red"]), int(r["red_score"]), int(r["blue_score"]), int(r["blue"]), int(r["winner"]),
			])
		elif r.has("won"):
			var stage_name := tr("MATCH_FINAL_SEMI") if id == "semi" else tr("MATCH_FINAL")
			lines.append(tr("FINALS_LINE") % [stage_name, int(r["red_score"]), int(r["blue_score"])])
	var label := _label("\n".join(lines), 16, Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(_card(label, Vector2.ZERO, DIM))


func _awards_panel(t: Tournament, parent: VBoxContainer) -> void:
	var prize := RobotGarage.prize_for({
		"finish": t.player_finish(), "awards": t.player_awards(), "event": GameState.season.event_key(),
	})
	var lines: Array[String] = [tr(t.player_finish()), tr("HUB_PRIZE") % prize, ""]
	if t.champion > 0:
		lines.append(tr("EVENT_WINNERS") % t.champion)
	lines.append("")
	lines.append(tr("AWARDS_TITLE"))
	for award: String in Tournament.AWARDS:
		if t.awards.has(award):
			var idx: int = t.awards[award]
			var you := "  ◀ %s" % tr("YOU") if idx == t.player else ""
			lines.append("%s: %s %s%s" % [tr("AWARD_" + award), t.teams[idx].number, t.teams[idx].name, you])
	if t.level != Tournament.Level.WORLDS:
		lines.append("")
		lines.append(tr("ADVANCED_TITLE") % ", ".join(t.advanced.map(func(idx: int) -> String: return t.teams[idx].number)))
		lines.append(tr("RESULT_ADVANCED") if t.player_advanced() else tr("RESULT_NOT_ADVANCED"))
	var label := _label("\n".join(lines), 18, GOLD)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(_card(label, Vector2.ZERO, GOLD))


# --- Tabla ---------------------------------------------------------------------------------

## Tabla de clasificación: lugar, equipo, puntos de ranking, G-P-E, promedios y máximo.
func _rankings_panel(t: Tournament) -> Control:
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 3)
	for key: String in ["TBL_RANK", "TBL_TEAM", "TBL_RS", "TBL_WLT", "TBL_AVG", "TBL_AUTO", "TBL_ASCENT", "TBL_HIGH"]:
		grid.add_child(_cell(tr(key), GOLD))
	var rank := 0
	for idx: int in t.rankings():
		rank += 1
		var team := t.teams[idx]
		var color := GOLD if idx == t.player else Color(1, 1, 1, 0.88)
		var cells := [
			str(rank), "%s %s" % [team.number, team.name], "%.2f" % team.ranking_score(),
			"%d-%d-%d" % [team.wins, team.losses, team.ties], "%.1f" % team.average(team.points_sum),
			"%.1f" % team.average(team.auto_sum), "%.1f" % team.average(team.ascent_sum), str(team.high_score),
		]
		for text: String in cells:
			grid.add_child(_cell(text, color))
	var box := VBoxContainer.new()
	box.add_child(_label(tr("RANKINGS_TITLE"), 20, GOLD))
	box.add_child(grid)
	var scroll := _scroll(box)
	scroll.size_flags_stretch_ratio = 1.25
	return _card(scroll, Vector2(0, 0), DIM)


func _cell(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", color)
	return label


# --- Piezas --------------------------------------------------------------------------------

func _scroll(content: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll


func _card(content: Control, min_size: Vector2, color: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = min_size
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = color
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(12)
	card.add_theme_stylebox_override("panel", style)
	card.add_child(content)
	return card


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.add_theme_font_size_override("font_size", 19)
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
