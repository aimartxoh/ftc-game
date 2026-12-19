class_name MatchHud
extends CanvasLayer
## Marcador, reloj y ayudas del match. Todos los textos pasan por tr() (español/inglés).

signal choice_made(choice: String)
signal choice_confirmed

## Texto del aviso durante el autónomo (cambia si corre el programa del jugador).
var auto_note := "AUTO_NOTE"
## Anuncio del ganador a pantalla completa.
var winner: WinnerScreen
## Junta de estrategia (la arma el match): se ve antes de empezar. Ver Match._plan_autos.
var strategy := {}:
	set(value):
		strategy = value
		_strategy_dirty = true
## Qué partido es y con quién vas (se ve antes de empezar).
var match_title := ""
## Banderín amarillo de las faltas.
var foul_banner: FoulBanner
## Marcador de transmisión de abajo y quién le da los datos (Match.broadcast_info).
var score_bar: ScoreBar
var bar_source: Callable
var _red_score: Label
var _blue_score: Label
var _phase: Label
var _note: Label
var _status: Label
var _controls: Label
var _flash: Label
var _caption: Label
var _damage: Label
var _damage_tween: Tween
var _caption_tween: Tween
var _strategy_dirty := false
var _strategy_panel: PanelContainer
var _strategy_text: Label
var _choice_row: HBoxContainer
var _choice_buttons := {}
var _confirm_button: Button
var _data_labels := {}


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_red_score = _label(root, 56, Color(1.0, 0.45, 0.4))
	_red_score.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_red_score.position = Vector2(32, 16)

	_blue_score = _label(root, 56, Color(0.5, 0.65, 1.0))
	_blue_score.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_blue_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_blue_score.offset_left = -360
	_blue_score.offset_right = -32
	_blue_score.offset_top = 16

	_phase = _label(root, 40, Color.WHITE)
	_phase.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_phase.offset_left = -300
	_phase.offset_right = 300
	_phase.offset_top = 16

	_note = _label(root, 22, Color(1, 1, 1, 0.85))
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.offset_left = -500
	_note.offset_right = 500
	_note.offset_top = 72

	_status = _label(root, 22, Color.WHITE)
	_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_status.offset_left = 32
	_status.offset_top = -176
	_status.offset_bottom = -100
	_status.offset_right = 600

	_controls = _label(root, 16, Color(1, 1, 1, 0.75))
	_controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_controls.offset_left = 32
	_controls.offset_right = -32
	_controls.offset_top = -96
	_controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_controls.add_theme_font_size_override("font_size", 13)
	_controls.offset_bottom = -12

	_build_strategy_panel(root)

	_flash = _label(root, 44, GameTheme.GOLD)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.offset_left = -600
	_flash.offset_right = 600
	_flash.offset_top = 150
	_flash.modulate.a = 0.0

	# Banderín amarillo cuando el árbitro marca una falta, arriba al centro.
	foul_banner = FoulBanner.new()
	foul_banner.anchor_left = 0.5
	foul_banner.anchor_right = 0.5
	foul_banner.offset_left = -280
	foul_banner.offset_right = 280
	foul_banner.offset_top = 210
	foul_banner.offset_bottom = 306
	root.add_child(foul_banner)

	# Aviso de pieza rota en un choque.
	_damage = _label(root, 24, Color(1.0, 0.5, 0.35))
	_damage.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_damage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_damage.offset_left = -600
	_damage.offset_right = 600
	_damage.offset_top = 316
	_damage.add_theme_constant_override("outline_size", 6)
	_damage.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.12))
	_damage.modulate.a = 0.0

	# Subtítulos de los comentaristas, abajo al centro.
	_caption = _label(root, 22, GameTheme.CREAM)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.offset_left = -560
	_caption.offset_right = 560
	_caption.offset_top = -150
	_caption.offset_bottom = -78
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_caption.add_theme_constant_override("outline_size", 6)
	_caption.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.12))
	_caption.modulate.a = 0.0

	# Marcador de transmisión abajo (reemplaza los puntajes de arriba).
	score_bar = ScoreBar.new()
	root.add_child(score_bar)
	_red_score.visible = false
	_blue_score.visible = false

	# Anuncio del ganador a pantalla completa, encima de todo lo demás.
	winner = WinnerScreen.new()
	root.add_child(winner)


func refresh(clock: MatchClock, red: AllianceScore, blue: AllianceScore, robot: Robot) -> void:
	# Durante el partido solo se ven los puntos del campo: las faltas se suman al final.
	_red_score.text = "%s  %d" % [tr("HUD_RED"), red.match_points()]
	_blue_score.text = "%d  %s" % [blue.match_points(), tr("HUD_BLUE")]
	_phase.text = _phase_name(clock)
	if bar_source.is_valid():
		score_bar.update_bar(bar_source.call())
	# Lo de abajo (estado, controles) va arriba del marcador.
	var bar_h := get_viewport().get_visible_rect().size.y * ScoreBar.HEIGHT
	_controls.offset_bottom = -bar_h - 8
	_controls.offset_top = -bar_h - 92
	_status.offset_bottom = -bar_h - 96
	_status.offset_top = -bar_h - 172
	match clock.phase:
		MatchClock.Phase.PRE_MATCH:
			var pending: bool = strategy.get("conflict", false) and not strategy.get("confirmed", false)
			var prompt := tr("PRESS_CONFIRM_FIRST" if pending else "PRESS_START")
			_note.text = prompt if match_title.is_empty() else "%s\n%s" % [match_title, prompt]
		MatchClock.Phase.AUTO:
			_note.text = tr(auto_note)
		MatchClock.Phase.STOPPED:
			_note.text = tr("MATCH_STOPPED")
		MatchClock.Phase.TELEOP:
			var hint := robot.hint_key()
			_note.text = tr(hint) if not hint.is_empty() else ""
		_:
			_note.text = ""
	var holding := tr("HOLDING_NONE")
	if robot.held_sample:
		holding = tr(["COLOR_YELLOW", "COLOR_RED", "COLOR_BLUE"][robot.held_sample.color])
	_status.text = "%s\n%s" % [tr("HOLDING") % holding, tr("LIFT") % robot.lift_height]
	_controls.text = "%s\n%s %s" % [GameInput.controls_summary("key"), tr("CTRL_PAD"), GameInput.controls_summary("pad")]

	if clock.phase != MatchClock.Phase.ENDED:
		winner.visible = false
	_strategy_panel.visible = clock.phase == MatchClock.Phase.PRE_MATCH and not strategy.is_empty()
	if _strategy_dirty and _strategy_panel.visible:
		_strategy_dirty = false
		_fill_strategy()


## Subtítulo de un comentarista ("LUCÍA: ¡Canasta alta!") que se desvanece solo.
func show_caption(speaker: String, text: String) -> void:
	_caption.text = "%s: %s" % [tr(speaker), text]
	_caption.modulate.a = 1.0
	if _caption_tween:
		_caption_tween.kill()
	_caption_tween = create_tween()
	_caption_tween.tween_interval(3.2 + text.length() * 0.03)
	_caption_tween.tween_property(_caption, "modulate:a", 0.0, 0.6)


func show_foul(foul: Dictionary) -> void:
	foul_banner.show_foul(foul)


## Un choque rompió una pieza: el nuestro lo dice claro (hay que ir al pit); de otros, breve.
func show_damage(team: String, part_id: String, ours: bool) -> void:
	var part_name := tr("PART_" + part_id.to_upper())
	part_name = part_name.substr(0, 1).to_lower() + part_name.substr(1)
	_damage.text = tr("DAMAGE_OURS") % part_name if ours else tr("DAMAGE_OTHER") % [team, part_name]
	_damage.modulate.a = 1.0
	if _damage_tween:
		_damage_tween.kill()
	_damage_tween = create_tween()
	_damage_tween.tween_interval(3.5 if ours else 2.5)
	_damage_tween.tween_property(_damage, "modulate:a", 0.0, 0.6)


## Aviso grande que aparece y se desvanece (cambios de ventaja en el marcador).
func flash(text: String, color: Color, hold := 1.6) -> void:
	_flash.move_to_front()  # encima de la pantalla del ganador
	_flash.text = text
	_flash.add_theme_color_override("font_color", color)
	_flash.modulate.a = 1.0
	_flash.scale = Vector2(1.15, 1.15)
	_flash.pivot_offset = _flash.size * 0.5
	var tween := create_tween()
	tween.tween_property(_flash, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	tween.tween_interval(hold)
	tween.tween_property(_flash, "modulate:a", 0.0, 0.5)


func _build_strategy_panel(root: Control) -> void:
	_strategy_panel = PanelContainer.new()
	_strategy_panel.add_theme_stylebox_override("panel", GameTheme.panel_style(GameTheme.CYAN))
	_strategy_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_strategy_panel.offset_left = -480
	_strategy_panel.offset_right = 480
	_strategy_panel.offset_top = -40
	_strategy_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_strategy_panel.visible = false
	root.add_child(_strategy_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_strategy_panel.add_child(column)
	column.add_child(GameTheme.header(tr("STRATEGY_TITLE")))
	# Datos de cada autónomo, lado a lado, para decidir.
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 14)
	column.add_child(cards)
	for key: String in ["mine", "theirs"]:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", GameTheme.card_style(
			GameTheme.GOLD if key == "mine" else GameTheme.PINK, Color(0.12, 0.06, 0.2, 0.9)))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(420, 0)
		label.add_theme_font_size_override("font_size", 17)
		card.add_child(label)
		_data_labels[key] = label
	_strategy_text = Label.new()
	_strategy_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_strategy_text.custom_minimum_size = Vector2(900, 0)
	_strategy_text.add_theme_font_size_override("font_size", 17)
	column.add_child(_strategy_text)
	_choice_row = HBoxContainer.new()
	_choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_row.add_theme_constant_override("separation", 16)
	column.add_child(_choice_row)
	for choice: String in ["mine", "theirs"]:
		var button := Button.new()
		button.text = tr("STRATEGY_RUN_" + choice.to_upper())
		button.custom_minimum_size = Vector2(330, 50)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: choice_made.emit(choice))
		_choice_row.add_child(button)
		_choice_buttons[choice] = button
	_confirm_button = Button.new()
	_confirm_button.custom_minimum_size = Vector2(260, 50)
	_confirm_button.focus_mode = Control.FOCUS_NONE
	_confirm_button.theme_type_variation = "PrimaryButton"
	_confirm_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_confirm_button.pressed.connect(func() -> void: choice_confirmed.emit())
	column.add_child(_confirm_button)


func _fill_strategy() -> void:
	var lines: Array[String] = []
	var partner: Dictionary = strategy.get("partner", {})
	var deciding := strategy.has("options")
	_data_labels["mine"].get_parent().get_parent().visible = deciding
	if deciding:
		var plan: Dictionary = strategy["plan"]
		var routine: Dictionary = partner["routine"]
		_data_labels["mine"].text = tr("STRATEGY_DATA_YOU") % [int(plan["points"]), _program_details(plan),
			int(round(float(plan["seconds"])))]
		_data_labels["mine"].text += "\n" + tr("STRATEGY_MEASURED" if plan.get("measured", false) else "STRATEGY_ESTIMATED")
		_data_labels["theirs"].text = tr("STRATEGY_DATA_PARTNER") % [partner["number"], partner["name"],
			tr(TeamProfile.TIER_KEYS[int(partner["tier"])]), AutoStrategy.expected_points(routine),
			AutoStrategy.describe(routine)]
		var hit: Dictionary = strategy.get("hit", {})
		if hit.is_empty():
			lines.append(tr("STRATEGY_NO_HIT"))
		else:
			lines.append(tr("STRATEGY_HIT") % [tr(AutoStrategy.place_key(hit["where"])), int(round(float(hit["t"])))])
		var mine: Dictionary = strategy["options"]["mine"]
		var theirs: Dictionary = strategy["options"]["theirs"]
		lines.append(tr("STRATEGY_OPTION_MINE") % [int(plan["points"]), partner["name"], tr(String(mine["change"])),
			AutoStrategy.expected_points(mine["routine"]), int(mine["total"])])
		lines.append(tr("STRATEGY_OPTION_THEIRS") % [partner["name"], AutoStrategy.expected_points(theirs["routine"]),
			tr("STRATEGY_YOU_STAY" if theirs["you_stay"] else "STRATEGY_YOU_PARK"), int(theirs["total"])])
		lines.append(tr("STRATEGY_RECOMMENDS") % [partner["name"], 1 if strategy["recommend"] == "mine" else 2])
	elif not partner.is_empty():
		lines.append(tr("STRATEGY_PARTNER") % [partner["number"], partner["name"],
			AutoStrategy.describe(partner["routine"])])
	for rival: Array in strategy.get("rivals", []):
		var keeps: Dictionary = rival[0]
		var other: Dictionary = rival[2]
		if String(rival[1]).is_empty():
			lines.append(tr("STRATEGY_RIVALS_OK") % [keeps["name"], other["name"]])
		else:
			lines.append(tr("STRATEGY_RIVALS_DEAL") % [keeps["name"], other["name"], tr(String(rival[1]))])
	var confirmed: bool = strategy.get("confirmed", false)
	if deciding:
		lines.append(tr("STRATEGY_CONFIRMED") if confirmed else tr("STRATEGY_PICK_THEN_CONFIRM"))
	_strategy_text.text = "\n".join(lines)
	_choice_row.visible = deciding
	_confirm_button.visible = deciding
	_confirm_button.disabled = confirmed
	_confirm_button.text = tr("STRATEGY_CONFIRMED_BUTTON" if confirmed else "STRATEGY_CONFIRM")
	for choice: String in _choice_buttons:
		var button: Button = _choice_buttons[choice]
		var chosen := String(strategy.get("choice", "")) == choice
		# Elegida = color turquesa; el amarillo queda para la acción de confirmar.
		button.theme_type_variation = ""
		button.modulate = Color(0.55, 1.0, 0.92) if chosen else Color(1, 1, 1, 0.7 if confirmed else 1.0)
		button.disabled = confirmed
		button.text = ("✔ " if chosen else "") + tr("STRATEGY_RUN_" + choice.to_upper())


## "1 espécimen · 1 clip de la pared · se estaciona" a partir del plan del programa.
func _program_details(plan: Dictionary) -> String:
	var parts: Array[String] = []
	for key: String in ["specimens", "samples", "clips"]:
		if int(plan[key]) > 0:
			parts.append(tr("STRATEGY_COUNT_" + key.to_upper()) % int(plan[key]))
	if plan["parks"]:
		parts.append(tr("STRATEGY_PARKS"))
	return " · ".join(parts) if not parts.is_empty() else tr("STRATEGY_NOTHING")


## Cierre del partido: puntos del campo, ganador y marcador final con faltas.
func show_winner(red: AllianceScore, blue: AllianceScore, results := {}) -> void:
	winner.results_info = results
	winner.show_sequence(red, blue, tr("RESTART"))


func _phase_name(clock: MatchClock) -> String:
	match clock.phase:
		MatchClock.Phase.PRE_MATCH:
			return tr("PHASE_PRE")
		MatchClock.Phase.AUTO:
			return tr("PHASE_AUTO")
		MatchClock.Phase.TRANSITION:
			return tr("PHASE_TRANSITION")
		MatchClock.Phase.TELEOP:
			return tr("PHASE_ENDGAME") if clock.is_endgame() else tr("PHASE_TELEOP")
		MatchClock.Phase.STOPPED:
			return tr("PHASE_STOPPED")
		_:
			return tr("PHASE_ENDED")


func _format_time(seconds: float) -> String:
	var whole := ceili(maxf(seconds, 0.0))
	return "%d:%02d" % [whole / 60, whole % 60]


func _label(parent: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
