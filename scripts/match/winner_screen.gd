class_name WinnerScreen
extends Control
## Cierre del partido a pantalla completa, como en la transmisión de un torneo
## (pedido del usuario, 2026-12-13), en tres pasos:
## 1. MATCH POINTS: los puntos que cada alianza hizo en el campo (sin faltas).
## 2. RED/BLUE ALLIANCE WINS (o IT'S A TIE): el ganador ya se decide con las faltas.
## 3. FINAL SCORE: el marcador real, con autónomo, manual, final y los puntos por faltas.
## Letra condensada, gruesa e inclinada (Barlow Condensed, OFL). Todo escala con la ventana.

signal winner_revealed(winner: int)

const FONT_HEAVY := preload("res://assets/fonts/barlow-condensed-latin-900-italic.woff2")
const FONT_BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-italic.woff2")
const RED_BG := Color(0.78, 0.07, 0.09)
const BLUE_BG := Color(0.06, 0.24, 0.72)
const TIE_BG := Color(0.22, 0.22, 0.25)
## Segundos de cada paso antes de pasar al siguiente.
const POINTS_SECONDS := 3.0
const WINS_SECONDS := 3.5

## Texto principal que se muestra (para las pruebas).
var headline := ""
## Paso actual: "", "points", "wins", "final".
var step := ""
## Datos de la pantalla de resultados (Match.results_info); vacío = el paso 3 de siempre.
var results_info := {}
var results: MatchResults
var _bg: ColorRect
var _halves: Array[ColorRect] = []
var _band: Polygon2D
var _stripe: Polygon2D
var _line1: Label
var _line2: Label
var _score: Label
var _hint: Label
var _side_big: Array[Label] = []
var _side_rows: Array[Label] = []
var _sequence: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_bg = _rect(TIE_BG)
	for color: Color in [RED_BG, BLUE_BG]:
		_halves.append(_rect(color))
	# Banda diagonal oscura y franja blanca: el look de los gráficos de transmisión.
	_band = Polygon2D.new()
	_band.color = Color(0, 0, 0, 0.28)
	add_child(_band)
	_stripe = Polygon2D.new()
	_stripe.color = Color(1, 1, 1, 0.9)
	add_child(_stripe)
	_line1 = _label(FONT_HEAVY)
	_line2 = _label(FONT_HEAVY)
	_score = _label(FONT_BOLD)
	_hint = _label(FONT_BOLD)
	_hint.modulate = Color(1, 1, 1, 0.75)
	for i in 2:
		_side_big.append(_label(FONT_HEAVY))
		var rows := _label(FONT_BOLD)
		rows.modulate = Color(1, 1, 1, 0.9)
		_side_rows.append(rows)
	results = MatchResults.new()
	results.visible = false
	add_child(results)
	resized.connect(_layout)


## Pasa por los tres pasos. `red`/`blue`: marcador de cada alianza con las faltas ya sumadas.
func show_sequence(red: AllianceScore, blue: AllianceScore, hint: String) -> void:
	visible = true
	_hint.text = hint
	if _sequence:
		_sequence.kill()
	_show_points("MATCH POINTS", red, blue, false)
	_sequence = create_tween()
	_sequence.tween_interval(POINTS_SECONDS)
	_sequence.tween_callback(func() -> void: show_result(red.total(), blue.total()))
	_sequence.tween_interval(WINS_SECONDS)
	_sequence.tween_callback(func() -> void: _show_points("FINAL SCORE", red, blue, true))
	_sequence.tween_callback(_show_results)


## Paso 3 como en la transmisión: "Match Results" (si el partido mandó sus datos).
func _show_results() -> void:
	if results_info.is_empty():
		return
	results.show_results(results_info)
	results.modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(results, "modulate", Color.WHITE, 0.25)


## Paso 2: el ganador (con las faltas ya contadas).
func show_result(red_points: int, blue_points: int) -> void:
	step = "wins"
	results.visible = false
	var color := TIE_BG
	var winner := -1
	if red_points > blue_points:
		color = RED_BG
		winner = FieldSpec.Alliance.RED
		_line1.text = "RED ALLIANCE"
		_line2.text = "WINS"
	elif blue_points > red_points:
		color = BLUE_BG
		winner = FieldSpec.Alliance.BLUE
		_line1.text = "BLUE ALLIANCE"
		_line2.text = "WINS"
	else:
		_line1.text = "IT'S A"
		_line2.text = "TIE"
	headline = "%s %s" % [_line1.text, _line2.text]
	_bg.color = color
	_score.text = "RED  %d   —   %d  BLUE" % [red_points, blue_points]
	_set_mode(false)
	visible = true
	_layout()
	modulate = Color(1, 1, 1, 0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "modulate", Color.WHITE, 0.25)
	for i in 2:
		var label := _line1 if i == 0 else _line2
		var final_x := label.position.x
		label.position.x = final_x - size.x * 0.6
		tween.tween_property(label, "position:x", final_x, 0.45).set_delay(0.1 + 0.12 * i) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	winner_revealed.emit(winner)


## Pasos 1 y 3: las dos alianzas lado a lado. En el 3 se ven las faltas y el desglose.
func _show_points(title: String, red: AllianceScore, blue: AllianceScore, final_score: bool) -> void:
	step = "final" if final_score else "points"
	headline = title
	_line1.text = title
	var scores: Array[AllianceScore] = [red, blue]
	for i in 2:
		var score := scores[i]
		_side_big[i].text = str(score.total() if final_score else score.match_points())
		if final_score:
			var lines: Array[String] = [
				"AUTO  %d" % score.auto_points,
				"TELEOP  %d" % (score.teleop_points - score.endgame_points()),
				"ENDGAME  %d" % score.endgame_points(),
				"PENALTY  +%d" % score.foul_points,
				# Faltas que cometió esta alianza: sus puntos se los lleva la rival (regla de FTC).
				"FOULS  %d PTS TO RIVAL" % scores[1 - i].foul_points,
			]
			_side_rows[i].text = "\n".join(lines)
		else:
			_side_rows[i].text = ""
	_set_mode(true)
	visible = true
	_layout()
	modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.2)


func _set_mode(split: bool) -> void:
	_bg.visible = not split
	for half: ColorRect in _halves:
		half.visible = split
	_band.visible = not split
	_stripe.visible = not split
	_line2.visible = not split
	_score.visible = not split
	for label: Label in _side_big + _side_rows:
		label.visible = split


func _layout() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	_halves[0].position = Vector2.ZERO
	_halves[0].size = Vector2(w * 0.5, h)
	_halves[1].position = Vector2(w * 0.5, 0)
	_halves[1].size = Vector2(w * 0.5, h)
	_band.polygon = PackedVector2Array([
		Vector2(0, h * 0.14), Vector2(w, h * 0.06), Vector2(w, h * 0.80), Vector2(0, h * 0.88),
	])
	_stripe.polygon = PackedVector2Array([
		Vector2(0, h * 0.885), Vector2(w, h * 0.805), Vector2(w, h * 0.82), Vector2(0, h * 0.90),
	])
	if step == "wins":
		_place(_line1, h * 0.17, h * 0.10, 0.0, w)
	else:
		_place(_line1, h * 0.12, h * 0.05, 0.0, w)
	_place(_line2, h * 0.40, h * 0.24, 0.0, w)
	_place(_score, h * 0.09, h * 0.665, 0.0, w)
	_place(_hint, h * 0.035, h * 0.93, 0.0, w)
	for i in 2:
		var x := w * 0.5 * i
		var big := h * (0.34 if step == "points" else 0.24)
		_place(_side_big[i], big, h * 0.22, x, w * 0.5)
		_place(_side_rows[i], h * 0.055, h * 0.52, x, w * 0.5)
		_side_rows[i].size.y = h * 0.4


func _place(label: Label, font_size: float, top: float, left: float, width: float) -> void:
	label.add_theme_font_size_override("font_size", int(font_size))
	label.position = Vector2(left, top)
	label.size = Vector2(width, font_size * 1.15)


func _rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect


func _label(font: Font) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	label.add_theme_constant_override("shadow_offset_x", 6)
	label.add_theme_constant_override("shadow_offset_y", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label
