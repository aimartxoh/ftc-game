class_name FoulBanner
extends Control
## Aviso de falta: un banderín amarillo que ondea (como el que levanta el árbitro) y al lado
## la regla, si es menor o mayor, qué alianza la cometió y a quién le dan los puntos.
## Entra deslizándose, se queda unos segundos y se desvanece. Si llega otra falta mientras se
## ve, se reemplaza y cuenta cuántas van seguidas.

const SHOW_SECONDS := 3.6
const YELLOW := Color(1.0, 0.84, 0.1)
const POLE := Color(0.92, 0.92, 0.95)
const FLAG_SIZE := Vector2(74, 50)

var title := ""
var detail := ""
var _time := 0.0
var _left := 0.0
var _title_label: Label
var _detail_label: Label
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(560, 96)
	_title_label = _make_label(30, YELLOW, Vector2(118, 6))
	_detail_label = _make_label(18, Color(1, 1, 1, 0.92), Vector2(120, 48))
	modulate.a = 0.0


func _make_label(size: int, color: Color, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.08, 0.03, 0.12))
	label.add_theme_font_override("font", GameTheme.FONT_TITLE if size >= 28 else GameTheme.FONT_TEXT_BOLD)
	add_child(label)
	return label


## `foul`: {"rule", "kind", "alliance"} de FoulReferee.
func show_foul(foul: Dictionary) -> void:
	var major: bool = foul["kind"] == FoulReferee.Kind.MAJOR
	var offender: int = foul["alliance"]
	var name_key := "ALLIANCE_RED" if offender == FieldSpec.Alliance.RED else "ALLIANCE_BLUE"
	var gets_key := "ALLIANCE_BLUE" if offender == FieldSpec.Alliance.RED else "ALLIANCE_RED"
	title = "%s · %s" % [tr("FOUL_MAJOR" if major else "FOUL_MINOR"), String(foul["rule"])]
	detail = tr("FOUL_DETAIL") % [tr(name_key), 15 if major else 5, tr(gets_key)]
	detail = detail.substr(0, 1).to_upper() + detail.substr(1)
	_title_label.text = title
	_detail_label.text = detail
	_left = SHOW_SECONDS
	if _tween:
		_tween.kill()
	_tween = create_tween()
	modulate.a = 1.0
	# Entra con un pequeño salto (escala desde el centro; la posición la ponen las anclas del HUD).
	pivot_offset = size * 0.5
	scale = Vector2(1.18, 1.18)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_time += delta
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_tween = create_tween()
			_tween.tween_property(self, "modulate:a", 0.0, 0.5)
	if modulate.a > 0.0:
		queue_redraw()


func _draw() -> void:
	# Fondo: franja oscura inclinada (estilo del juego).
	var band := PackedVector2Array([Vector2(14, 0), Vector2(size.x, 0), Vector2(size.x - 14, size.y), Vector2(0, size.y)])
	draw_colored_polygon(band, Color(0.08, 0.03, 0.12, 0.82))
	draw_polyline(PackedVector2Array([band[0], band[1], band[2], band[3], band[0]]), YELLOW, 2.0)
	# Asta y banderín que ondea.
	var top := Vector2(30, 10)
	draw_line(top, Vector2(30, size.y - 8), POLE, 4.0)
	draw_circle(top, 4.0, POLE)
	var points := PackedVector2Array()
	var steps := 12
	for i in steps + 1:
		var u := float(i) / steps
		var wave := sin(_time * 9.0 - u * 5.0) * 6.0 * u
		points.append(top + Vector2(u * FLAG_SIZE.x, wave + 2.0))
	for i in range(steps, -1, -1):
		var u := float(i) / steps
		var wave := sin(_time * 9.0 - u * 5.0 + 0.4) * 6.0 * u
		points.append(top + Vector2(u * FLAG_SIZE.x * 0.96, FLAG_SIZE.y + wave - u * 4.0))
	draw_colored_polygon(points, YELLOW)
	# Sombra del pliegue para que se lea como tela.
	var fold := sin(_time * 9.0 - 2.5) * 0.5 + 0.5
	draw_line(top + Vector2(FLAG_SIZE.x * 0.5, 6), top + Vector2(FLAG_SIZE.x * 0.5, FLAG_SIZE.y - 4),
		Color(0.75, 0.55, 0.0, 0.25 + 0.35 * fold), 3.0)
