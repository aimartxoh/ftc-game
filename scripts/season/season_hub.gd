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
const GOLD := GameTheme.GOLD
const DIM := GameTheme.DIM
const GOOD := GameTheme.GOOD
const BAD := GameTheme.BAD
const RED_TEXT := Color(1.0, 0.5, 0.45)
const BLUE_TEXT := Color(0.55, 0.72, 1.0)

## Botón de la acción principal (jugar, continuar, siguiente temporada...).
var next_button: Button
var workshop_button: Button
var simulate_button: Button
## "Volver a jugar la temporada" (solo al terminarla).
var restart_button: Button
var _column: VBoxContainer
## Último aviso de la selección (por ejemplo, un equipo que rechazó tu invitación).
var _notice := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(GameBackdrop.new())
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
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -6)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	var kicker := _label(tr("HUB_KICKER") % [season.team_number, season.team_name], 18, GameTheme.CYAN)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	titles.add_child(kicker)
	titles.add_child(GameTheme.title(tr(info["title"]) % info["game"], 52))
	header.add_child(_money_chip(season))
	_column.add_child(_ladder(season))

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
	_damage_alert(left)
	_maybe_celebrate.call_deferred(t)
	if t != null:
		_event_panel(t, left)
		body.add_child(_rankings_panel(t))
	else:
		_season_panel(season, left)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	bar.add_theme_constant_override("separation", 12)
	_column.add_child(bar)
	bar.add_child(_button("BTN_MENU", func() -> void: get_tree().change_scene_to_file(MENU_SCENE)))
	bar.add_child(_button("BTN_RESET_SEASON", func() -> void:
		Confirm.ask(self, tr("CONFIRM_RESET_SEASON"), tr("CONFIRM_YES_RESET"), func() -> void:
			GameState.reset_season()
			_build())))
	if season.is_playable():
		workshop_button = _button("BTN_ENGINEERING", func() -> void: get_tree().change_scene_to_file(ENGINEERING_SCENE))
		bar.add_child(workshop_button)
		if not season.garage.damaged.is_empty():
			_glow(workshop_button)
	var key := _next_key(season, t)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	if key == "BTN_PLAY_MATCH":
		simulate_button = _button("BTN_SIMULATE_MATCH", simulate_match)
		simulate_button.custom_minimum_size = Vector2(240, 62)
		simulate_button.tooltip_text = tr("SIMULATE_TIP")
		bar.add_child(simulate_button)
	next_button = _button(key, next_step)
	next_button.custom_minimum_size = Vector2(420, 62)
	next_button.theme_type_variation = "PrimaryButton"
	next_button.disabled = key == "BTN_COMING_SOON" or key == "BTN_WAIT_SELECTION"
	next_button.visible = not season.choice_pending
	bar.add_child(next_button)
	if not next_button.disabled:
		next_button.call_deferred("grab_focus")


## «Simular partido»: el siguiente partido del jugador se resuelve sin jugarlo.
func simulate_match() -> void:
	var result := GameState.simulate_match()
	if not result.is_empty():
		GameTheme.play("confirm")
	_build()


## Robot dañado en el último partido: aviso grande con las piezas rotas y botón al taller.
## Letrero de campeones al terminar un evento ganado (una vez por evento; se guarda).
func _maybe_celebrate(t: Tournament) -> void:
	if t == null or t.phase != Tournament.Phase.DONE:
		return
	var season := GameState.season
	var key := "%d:%s:%d" % [season.season, season.event_key(), t.seed_value]
	if season.celebrated_events.has(key):
		return
	var screen := champion_screen(t, season.event_label(tr))
	if screen == null:
		return
	season.celebrated_events.append(key)
	GameState.save()
	add_child(screen)


## Pantalla de campeones para el resultado del jugador (null si no ganó nada que festejar).
func champion_screen(t: Tournament, event_name: String) -> ChampionScreen:
	var screen := ChampionScreen.new()
	match t.player_finish():
		"FINISH_WORLD_CHAMPION":
			screen.kind = "world"
			screen.title_text = tr("CHAMPION_WORLD")
		"FINISH_DIVISION_CHAMPION":
			screen.kind = "division"
			screen.title_text = tr("CHAMPION_DIVISION")
		"FINISH_WINNER":
			screen.kind = "champion"
			screen.title_text = tr("CHAMPION_NATIONAL") if t.level == Tournament.Level.NATIONAL \
				else tr("CHAMPION_REGIONAL")
		"FINISH_FINALIST":
			screen.kind = "finalist"
			screen.title_text = tr("CHAMPION_FINALIST")
		_:
			screen.free()
			return null
	screen.subtitle = event_name.to_upper()
	if t.level != Tournament.Level.WORLDS and t.player_advanced():
		screen.detail = tr("CHAMPION_TO_WORLDS") if t.level == Tournament.Level.NATIONAL \
			else tr("CHAMPION_TO_NATIONAL")
	var ours := t.player_alliance()
	var members: Array = t.alliances[ours - 1] if ours > 0 else [t.player]
	for idx: int in members:
		var team: TeamProfile = t.teams[idx]
		var team_name := GameState.team_name if idx == t.player else team.name
		screen.teams.append({"number": team.number, "name": team_name, "country": team.country})
	return screen


func _damage_alert(parent: VBoxContainer) -> void:
	var garage := GameState.season.garage
	if garage.damaged.is_empty():
		return
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var names: Array[String] = []
	for socket: String in garage.damaged:
		var id := String(garage.installed.get(socket, ""))
		if not id.is_empty():
			names.append(tr("PART_" + id.to_upper()))
	box.add_child(GameTheme.title(tr("DAMAGE_ALERT_TITLE"), 34, GameTheme.GOLD))
	box.add_child(_label(tr("DAMAGE_ALERT_TEXT") % ", ".join(names), 19, Color.WHITE))
	var go := _button("BTN_REPAIR_NOW", func() -> void: get_tree().change_scene_to_file(ENGINEERING_SCENE))
	go.custom_minimum_size = Vector2(320, 54)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(go)
	_glow(go)
	parent.add_child(_card(box, Vector2(0, 0), BAD))


## Hace latir un botón (brillo dorado) para que no se pase por alto.
func _glow(button: Button) -> void:
	if button.theme_type_variation != "PrimaryButton":
		button.add_theme_color_override("font_color", GameTheme.GOLD)
	var tween := button.create_tween().set_loops()
	tween.tween_property(button, "modulate", Color(1.35, 1.2, 0.7), 0.55)
	tween.tween_property(button, "modulate", Color.WHITE, 0.55)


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

## Presupuesto del equipo (con las reglas del dinero al pasar el ratón).
func _money_chip(season: SeasonProgress) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", GameTheme.box(Color(0.06, 0.16, 0.1, 0.95), GOOD,
		Vector4(2, 2, 2, 2), GameTheme.SKEW, 3, Vector4(22, 6, 22, 6)))
	chip.tooltip_text = tr("HUB_PRIZE_RULES")
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(box)
	var caption := _label(tr("HUB_BUDGET"), 14, Color(GOOD, 0.8))
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	box.add_child(caption)
	var amount := GameTheme.title("$%s" % _thousands(season.garage.money), 38, GOOD)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(amount)
	return chip


static func _thousands(value: int) -> String:
	var text := str(absi(value))
	var out := ""
	while text.length() > 3:
		out = "," + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return ("-" if value < 0 else "") + text + out


## Camino de la temporada: 5 eventos unidos por una línea, con lo que pasó en cada uno.
func _ladder(season: SeasonProgress) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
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
	for i in events.size():
		var event: Array = events[i]
		var detail := "—"
		var color := Color(DIM, 0.7)
		var is_current := false
		if played.has(event[0]):
			var result: Dictionary = played[event[0]]
			detail = "%s · $%d" % [tr(String(result.get("finish", "FINISH_NO_PLAYOFFS"))), int(result.get("prize", 0))]
			color = GOOD if result.get("advanced", false) else (GOLD if result.get("practice", false) else GOLD)
		elif event[0] == current and season.is_playable():
			detail = tr("EVENT_CURRENT")
			color = GameTheme.CYAN
			is_current = true
		if i > 0:
			var link := ColorRect.new()
			link.color = Color(color, 0.5)
			link.custom_minimum_size = Vector2(0, 3)
			link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			link.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(link)
		row.add_child(_ladder_node(String(event[1]), detail, color, is_current))
	return row


func _ladder_node(name_text: String, detail: String, color: Color, is_current: bool) -> PanelContainer:
	var node := PanelContainer.new()
	var bg := Color(color, 0.22) if is_current else GameTheme.PANEL
	node.add_theme_stylebox_override("panel", GameTheme.box(bg, color, Vector4(2, 2, 2, 2), GameTheme.SKEW, 3,
		Vector4(18, 6, 18, 6)))
	node.custom_minimum_size = Vector2(190, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -2)
	node.add_child(box)
	var name_label := Label.new()
	name_label.text = name_text
	name_label.uppercase = true
	name_label.add_theme_font_override("font", GameTheme.FONT_HEAD)
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", Color.WHITE if is_current else color.lightened(0.2))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var detail_label := _label(detail, 13, color)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	detail_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(detail_label)
	return node


func _season_panel(season: SeasonProgress, parent: VBoxContainer) -> void:
	parent.add_child(_card(_label(tr("SEASON_RULES"), 18, Color(1, 1, 1, 0.85)), Vector2.ZERO, GameTheme.CYAN))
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
		# Al acabar (ganando o no): seguir con la siguiente temporada (botón principal) o repetir esta.
		restart_button = _button("BTN_RESTART_SEASON_N", func() -> void:
			Confirm.ask(self, tr("CONFIRM_RESTART_DONE"), tr("CONFIRM_YES_RESET"), func() -> void:
				GameState.reset_season()
				_build()))
		restart_button.text = tr("BTN_RESTART_SEASON_N") % (season.season + 1)
		restart_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		parent.add_child(restart_button)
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
	parent.add_child(GameTheme.header(heading, GOLD, 30))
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
	parent.add_child(_label(text, 18, GOOD if mine > theirs else (GOLD if mine < theirs else DIM)))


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
	box.add_child(GameTheme.title(tr("NEXT_MATCH") % title, 30))
	var mine: FieldSpec.Alliance = setup["player_alliance"]
	var rival := FieldSpec.Alliance.BLUE if mine == FieldSpec.Alliance.RED else FieldSpec.Alliance.RED
	var versus := HBoxContainer.new()
	versus.add_theme_constant_override("separation", 10)
	box.add_child(versus)
	for alliance: FieldSpec.Alliance in [mine, rival]:
		if alliance == rival:
			var vs := GameTheme.title("VS", 46, GameTheme.GOLD)
			vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			versus.add_child(vs)
		versus.add_child(_alliance_sticker(t, setup, alliance, alliance == mine))
	parent.add_child(_card(box, Vector2(0, 0), GOLD))


## Estampa de una alianza: su color de fondo, quién es y los equipos con sus datos.
func _alliance_sticker(t: Tournament, setup: Dictionary, alliance: FieldSpec.Alliance, mine: bool) -> PanelContainer:
	var red := alliance == FieldSpec.Alliance.RED
	var bg := Color(0.72, 0.14, 0.2) if red else Color(0.16, 0.3, 0.78)
	var sticker := PanelContainer.new()
	sticker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sticker.add_theme_stylebox_override("panel", GameTheme.box(bg, GameTheme.CREAM, Vector4(3, 3, 3, 3), 0.0, 6,
		Vector4(14, 10, 14, 10), 6))
	sticker.rotation_degrees = -1.0 if mine else 1.0
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	sticker.add_child(col)
	var key := "YOUR_ALLIANCE" if mine else "RIVAL_ALLIANCE"
	var heading := GameTheme.title(tr(key) % tr("HUD_RED" if red else "HUD_BLUE"), 24)
	col.add_child(heading)
	for team: Dictionary in setup["teams"][alliance]:
		col.add_child(_team_line(t, String(team["number"]), GameTheme.CREAM))
	return sticker


## Una línea con los datos de un equipo: número, nombre, lugar y promedios.
func _team_line(t: Tournament, number: String, color: Color) -> Control:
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
	if team.country.is_empty():
		return label
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(Flags.icon(team.country, 18.0))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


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
				parent.add_child(_label(tr("SELECTION_LEFT_OUT"), 20, GOLD))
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
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.add_child(GameTheme.title(tr("BRACKET_TITLE"), 30))
	var bracket := PlayoffBracket.new()
	bracket.tournament = t
	bracket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(bracket)
	box.add_child(_alliance_grid(t))
	for id: Variant in t.playoff_results:
		var r: Dictionary = t.playoff_results[id]
		if typeof(id) != TYPE_INT and r.has("won"):
			var stage_name := tr("MATCH_FINAL_SEMI") if id == "semi" else tr("MATCH_FINAL")
			box.add_child(_label(tr("FINALS_LINE") % [stage_name, int(r["red_score"]), int(r["blue_score"])], 16,
				Color.WHITE))
	parent.add_child(_card(box, Vector2.ZERO, DIM))


## Alianzas como en la pantalla del torneo: número y sus dos equipos; la nuestra en dorado.
func _alliance_grid(t: Tournament) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	for i in t.alliances.size():
		var members: Array = t.alliances[i]
		var mine := members.has(t.player)
		var row := PanelContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", GameTheme.box(Color(0.93, 0.96, 0.97) if not mine else GameTheme.GOLD,
			GameTheme.CYAN, Vector4(0, 0, 0, 0), 0.0, 0, Vector4(10, 4, 10, 4), 0))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		line.add_child(_dark_label(str(i + 1) + "  "))
		for idx: int in members:
			if not t.teams[idx].country.is_empty():
				line.add_child(Flags.icon(t.teams[idx].country, 16.0))
			line.add_child(_dark_label(t.teams[idx].number + "   "))
		row.add_child(line)
		grid.add_child(row)
	return grid


func _dark_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.18))
	return label


func _awards_panel(t: Tournament, parent: VBoxContainer) -> void:
	var prize := RobotGarage.prize_for({
		"finish": t.player_finish(), "awards": t.player_awards(), "event": GameState.season.event_key(),
	})
	# Al terminar el evento, el pabellón celebra: ovación si ganaste un premio o pasaste, si no,
	# aplausos (en FIRST se aplaude a todos los equipos). Una vez por evento.
	var venue := get_node_or_null("/root/VenueAmbience")
	var key := "awards:%s" % GameState.season.event_key()
	if venue and not venue.get("celebrated").has(key):
		venue.get("celebrated")[key] = true
		var big := not t.player_awards().is_empty() or t.player_advanced()
		venue.call("celebrate", "ovation" if big else "clapping")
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
	const WIDTHS := [34, 230, 56, 70, 64, 56, 64, 56]
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	rows.add_child(_rank_row([tr("TBL_RANK"), tr("TBL_TEAM"), tr("TBL_RS"), tr("TBL_WLT"), tr("TBL_AVG"),
		tr("TBL_AUTO"), tr("TBL_ASCENT"), tr("TBL_HIGH")], WIDTHS, GameTheme.CYAN, Color.TRANSPARENT, Color.TRANSPARENT))
	var rank := 0
	for idx: int in t.rankings():
		rank += 1
		var team := t.teams[idx]
		var mine := idx == t.player
		var cells := [
			str(rank), "%s %s" % [team.number, team.name], "%.2f" % team.ranking_score(),
			"%d-%d-%d" % [team.wins, team.losses, team.ties], "%.1f" % team.average(team.points_sum),
			"%.1f" % team.average(team.auto_sum), "%.1f" % team.average(team.ascent_sum), str(team.high_score),
		]
		var bg := Color(GOLD, 0.18) if mine else Color(1, 1, 1, 0.035 if rank % 2 == 0 else 0.0)
		var accent := GOLD if mine else (Color(GameTheme.GOOD, 0.7) if rank <= t.alliance_count() else Color.TRANSPARENT)
		rows.add_child(_rank_row(cells, WIDTHS, GOLD if mine else GameTheme.TEXT, bg, accent, team.country))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.add_child(GameTheme.header(tr("RANKINGS_TITLE"), GameTheme.CYAN, 26))
	box.add_child(rows)
	var scroll := _scroll(box)
	scroll.size_flags_stretch_ratio = 1.25
	return _card(scroll, Vector2(0, 0), GameTheme.CYAN)


## Una fila de la tabla: fondo (alterno o dorado para tu equipo) y barra a la izquierda (verde =
## lugares que eligen alianza).
func _rank_row(cells: Array, widths: Array, color: Color, bg: Color, accent: Color, flag := "") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GameTheme.box(bg, accent, Vector4(3, 0, 0, 0), 0.0, 2, Vector4(8, 2, 6, 2)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	for i in cells.size():
		var cell := _cell(String(cells[i]), color)
		cell.custom_minimum_size = Vector2(widths[i], 0)
		cell.clip_text = true
		if i == 1 and not flag.is_empty():
			# Mundial: la bandera del país que representa, antes del número.
			var with_flag := HBoxContainer.new()
			with_flag.add_theme_constant_override("separation", 6)
			with_flag.add_child(Flags.icon(flag, 15.0))
			cell.custom_minimum_size.x -= 26
			with_flag.add_child(cell)
			row.add_child(with_flag)
			continue
		row.add_child(cell)
	return panel


func _cell(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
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
	card.add_theme_stylebox_override("panel", GameTheme.card_style(color, GameTheme.PANEL))
	card.add_child(content)
	return card


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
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
