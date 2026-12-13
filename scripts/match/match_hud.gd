class_name MatchHud
extends CanvasLayer
## Marcador, reloj y ayudas del match. Todos los textos pasan por tr() (español/inglés).

## Texto del aviso durante el autónomo (cambia si corre el programa del jugador).
var auto_note := "AUTO_NOTE"
var _red_score: Label
var _blue_score: Label
var _phase: Label
var _note: Label
var _status: Label
var _controls: Label
var _final_panel: PanelContainer
var _final_text: Label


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
	_status.offset_top = -120
	_status.offset_right = 600

	_controls = _label(root, 16, Color(1, 1, 1, 0.75))
	_controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_controls.offset_left = 32
	_controls.offset_top = -56
	_controls.offset_bottom = -12

	_final_panel = PanelContainer.new()
	_final_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_final_panel.offset_left = -260
	_final_panel.offset_right = 260
	_final_panel.offset_top = -170
	_final_panel.offset_bottom = 170
	_final_panel.visible = false
	root.add_child(_final_panel)
	_final_text = _label(_final_panel, 24, Color.WHITE)
	_final_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_final_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func refresh(clock: MatchClock, red: AllianceScore, blue: AllianceScore, robot: Robot) -> void:
	_red_score.text = "%s  %d" % [tr("HUD_RED"), red.total()]
	_blue_score.text = "%d  %s" % [blue.total(), tr("HUD_BLUE")]
	_phase.text = "%s  %s" % [_phase_name(clock), _format_time(clock.time_left)]
	match clock.phase:
		MatchClock.Phase.PRE_MATCH:
			_note.text = tr("PRESS_START")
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
	_controls.text = "%s\n%s" % [tr("CONTROLS_KB"), tr("CONTROLS_PAD")]

	_final_panel.visible = clock.phase == MatchClock.Phase.ENDED
	if _final_panel.visible:
		var result := "%s %d  -  %d %s" % [tr("HUD_RED"), red.total(), blue.total(), tr("HUD_BLUE")]
		var lines: Array[String] = [tr("FINAL_SCORE"), result, ""]
		for event: String in red.counts:
			lines.append("%s × %d" % [tr("EVENT_" + event), red.counts[event]])
		lines.append(tr("AUTO_POINTS") % red.auto_points)
		lines.append(tr("TELEOP_POINTS") % red.teleop_points)
		lines.append("")
		lines.append(tr("RESTART"))
		_final_text.text = "\n".join(lines)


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
