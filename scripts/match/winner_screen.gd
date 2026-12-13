class_name WinnerScreen
extends Control
## Anuncio del ganador a pantalla completa, como en la transmisión de un torneo:
## fondo del color de la alianza, "RED ALLIANCE / WINS" en letra condensada, gruesa e inclinada
## (Barlow Condensed, OFL) y el marcador. Empate: fondo gris y "TIE".
## Todo escala con la altura de la ventana, así llena la pantalla en cualquier resolución.

const FONT_HEAVY := preload("res://assets/fonts/barlow-condensed-latin-900-italic.woff2")
const FONT_BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-italic.woff2")
const RED_BG := Color(0.78, 0.07, 0.09)
const BLUE_BG := Color(0.06, 0.24, 0.72)
const TIE_BG := Color(0.22, 0.22, 0.25)

## Texto principal que se muestra (para las pruebas).
var headline := ""
var _bg: ColorRect
var _band: Polygon2D
var _stripe: Polygon2D
var _line1: Label
var _line2: Label
var _score: Label
var _details: Label
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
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
	_details = _label(FONT_BOLD)
	_details.modulate = Color(1, 1, 1, 0.85)
	_hint = _label(FONT_BOLD)
	_hint.modulate = Color(1, 1, 1, 0.75)
	resized.connect(_layout)


## Muestra el resultado. `details` son líneas extra (puntos por tipo, autónomo, manual).
func show_result(red_points: int, blue_points: int, details: Array[String], hint: String) -> void:
	var color := TIE_BG
	if red_points > blue_points:
		color = RED_BG
		_line1.text = "RED ALLIANCE"
		_line2.text = "WINS"
	elif blue_points > red_points:
		color = BLUE_BG
		_line1.text = "BLUE ALLIANCE"
		_line2.text = "WINS"
	else:
		_line1.text = "IT'S A"
		_line2.text = "TIE"
	headline = "%s %s" % [_line1.text, _line2.text]
	_bg.color = color
	_score.text = "RED  %d   —   %d  BLUE" % [red_points, blue_points]
	_details.text = "   ·   ".join(details)
	_hint.text = hint
	visible = true
	_layout()
	# Entrada: el texto llega deslizándose y la pantalla aparece con un destello.
	modulate = Color(1, 1, 1, 0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "modulate", Color.WHITE, 0.25)
	for i in 2:
		var label := _line1 if i == 0 else _line2
		var final_x := label.position.x
		label.position.x = final_x - size.x * 0.6
		tween.tween_property(label, "position:x", final_x, 0.45).set_delay(0.1 + 0.12 * i) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _layout() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	_band.polygon = PackedVector2Array([
		Vector2(0, h * 0.14), Vector2(w, h * 0.06), Vector2(w, h * 0.80), Vector2(0, h * 0.88),
	])
	_stripe.polygon = PackedVector2Array([
		Vector2(0, h * 0.885), Vector2(w, h * 0.805), Vector2(w, h * 0.82), Vector2(0, h * 0.90),
	])
	_place(_line1, h * 0.17, h * 0.10)
	_place(_line2, h * 0.40, h * 0.24)
	_place(_score, h * 0.09, h * 0.665)
	_place(_details, h * 0.032, h * 0.91)
	_place(_hint, h * 0.03, h * 0.95)


func _place(label: Label, font_size: float, top: float) -> void:
	label.add_theme_font_size_override("font_size", int(font_size))
	label.position = Vector2(0, top)
	label.size = Vector2(size.x, font_size * 1.15)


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
