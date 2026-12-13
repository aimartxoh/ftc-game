class_name MatchHud
extends CanvasLayer
## Marcador, reloj y ayudas del match. Todos los textos pasan por tr() (español/inglés).

## Texto del aviso durante el autónomo (cambia si corre el programa del jugador).
var auto_note := "AUTO_NOTE"
## Anuncio del ganador a pantalla completa.
var winner: WinnerScreen
## Qué partido es y con quién vas (se ve antes de empezar).
var match_title := ""
var _red_score: Label
var _blue_score: Label
var _phase: Label
var _note: Label
var _status: Label
var _controls: Label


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

	# Anuncio del ganador a pantalla completa, encima de todo lo demás.
	winner = WinnerScreen.new()
	root.add_child(winner)


func refresh(clock: MatchClock, red: AllianceScore, blue: AllianceScore, robot: Robot) -> void:
	# Durante el partido solo se ven los puntos del campo: las faltas se suman al final.
	_red_score.text = "%s  %d" % [tr("HUD_RED"), red.match_points()]
	_blue_score.text = "%d  %s" % [blue.match_points(), tr("HUD_BLUE")]
	_phase.text = "%s  %s" % [_phase_name(clock), _format_time(clock.time_left)]
	match clock.phase:
		MatchClock.Phase.PRE_MATCH:
			_note.text = tr("PRESS_START") if match_title.is_empty() else "%s\n%s" % [match_title, tr("PRESS_START")]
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


## Cierre del partido: puntos del campo, ganador y marcador final con faltas.
func show_winner(red: AllianceScore, blue: AllianceScore) -> void:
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
