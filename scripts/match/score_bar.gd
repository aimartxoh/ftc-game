class_name ScoreBar
extends Control
## Marcador de transmisión abajo de la pantalla durante el partido, como el de las transmisiones
## reales de los torneos (pedido del usuario, 2026-12-18, con fotos de INTO THE DEEP y DECODE):
## franja negra con el evento a la izquierda y el partido a la derecha, y abajo por alianza sus
## indicadores, los números de sus equipos y su marcador grande, con el reloj al centro.
## En CIFRA (DECODE) el reloj lleva debajo el MOTIF del partido (3 pelotas de color).
## Sin logos reales: el nombre de la liga y el del juego de la temporada son ficticios.
## Los textos van en inglés como en los torneos. Todo escala con la altura de la ventana.

const FONT_HEAVY := preload("res://assets/fonts/barlow-condensed-latin-900-italic.woff2")
const FONT_BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-italic.woff2")
const RED := Color(0.86, 0.1, 0.13)
const BLUE := Color(0.09, 0.36, 0.78)
const STRIP := Color(0.03, 0.03, 0.04)
const PANEL := Color(0.98, 0.98, 0.98)
const INK := Color(0.08, 0.08, 0.1)
## Alto del marcador como fracción de la ventana (la franja negra es 30 % de eso).
const HEIGHT := 0.15

## Lo último que se dibujó (para las pruebas): {"red": {...}, "blue": {...}, "time", "motif", ...}.
var data := {}
var _strip_left: Label
var _strip_right: Label
var _game_tag: Label
var _time: Label
var _motif: Array[ColorRect] = []
var _sides := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_left = _label(FONT_BOLD, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_strip_right = _label(FONT_BOLD, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_game_tag = _label(FONT_HEAVY, INK, HORIZONTAL_ALIGNMENT_CENTER)
	_time = _label(FONT_HEAVY, INK, HORIZONTAL_ALIGNMENT_CENTER)
	for i in 3:
		var dot := ColorRect.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dot)
		_motif.append(dot)
	for side: String in ["red", "blue"]:
		var parts := {
			"name": _label(FONT_BOLD, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER),
			"score": _label(FONT_HEAVY, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER),
			"teams": [
				_label(FONT_HEAVY, INK, HORIZONTAL_ALIGNMENT_CENTER), _label(FONT_HEAVY, INK, HORIZONTAL_ALIGNMENT_CENTER),
			],
			"stats": [] as Array[Label],
		}
		_sides[side] = parts
	resized.connect(queue_redraw)


## `info`: {"event", "match", "game", "time", "motif" ("" = sin MOTIF),
## "red"/"blue": {"score": int, "teams": [num, num], "stats": [[icono, texto], ...]}}.
## Iconos: "sample", "specimen", "ascent", "park", "leave", "ball", "pattern", "base".
func update_bar(info: Dictionary) -> void:
	data = info
	_strip_left.text = String(info.get("event", ""))
	_strip_right.text = String(info.get("match", ""))
	_game_tag.text = String(info.get("game", ""))
	_time.text = String(info.get("time", "0:00"))
	var motif := String(info.get("motif", ""))
	for i in 3:
		_motif[i].visible = motif.length() == 3
		if motif.length() == 3:
			_motif[i].color = GameArtifact.GREEN if motif[i] == "G" else GameArtifact.PURPLE
	for side: String in ["red", "blue"]:
		var parts: Dictionary = _sides[side]
		var side_info: Dictionary = info.get(side, {})
		(parts["name"] as Label).text = String(side_info.get("name", "Red" if side == "red" else "Blue"))
		(parts["score"] as Label).text = str(int(side_info.get("score", 0)))
		var teams: Array = side_info.get("teams", ["", ""])
		for i in 2:
			(parts["teams"][i] as Label).text = String(teams[i]) if i < teams.size() else ""
		var stats: Array = side_info.get("stats", [])
		var labels: Array[Label] = parts["stats"]
		while labels.size() < stats.size():
			labels.append(_label(FONT_HEAVY, INK, HORIZONTAL_ALIGNMENT_CENTER))
		for i in labels.size():
			labels[i].visible = i < stats.size()
			if i < stats.size():
				labels[i].text = String(stats[i][1])
	queue_redraw()


func _draw() -> void:
	var h := size.y * HEIGHT
	var top := size.y - h
	var w := size.x
	var strip := h * 0.3
	var main := h - strip
	# Franja negra: evento | partido, con el juego de la temporada en la esquina derecha.
	draw_rect(Rect2(0, top, w, strip), STRIP)
	draw_rect(Rect2(w * 0.5 - 1, top, 2, strip), Color(1, 1, 1, 0.25))
	var tag_w := w * 0.09
	draw_rect(Rect2(w - tag_w, top, tag_w, strip), PANEL)
	_place(_strip_left, Rect2(0, top, w * 0.5, strip), strip * 0.62)
	_place(_strip_right, Rect2(w * 0.5, top, w * 0.5 - tag_w, strip), strip * 0.62)
	_place(_game_tag, Rect2(w - tag_w, top, tag_w, strip), strip * 0.6)
	# Reloj al centro, en blanco.
	var y := top + strip
	var clock_w := w * 0.12
	var cx := w * 0.5
	draw_rect(Rect2(cx - clock_w * 0.5, y, clock_w, main), PANEL)
	var has_motif := _motif[0].visible
	_place(_time, Rect2(cx - clock_w * 0.5, y + main * (0.02 if has_motif else 0.08), clock_w, main * 0.7), main * 0.6)
	for i in 3:
		var d := main * 0.2
		_motif[i].size = Vector2(d, d)
		_motif[i].position = Vector2(cx - d * 1.7 + i * d * 1.2, y + main * 0.74)
	# Cada alianza: marcador grande junto al reloj, números de equipo y sus indicadores.
	for side: String in ["red", "blue"]:
		var dir := -1.0 if side == "red" else 1.0
		var color := RED if side == "red" else BLUE
		var parts: Dictionary = _sides[side]
		var score_w := w * 0.1
		var teams_w := w * 0.075
		var half_x := cx + dir * clock_w * 0.5
		var score_x := half_x if dir > 0 else half_x - score_w
		var edge := 0.0 if dir < 0 else w
		var band_x := minf(edge, half_x)
		draw_rect(Rect2(band_x, y, absf(half_x - edge), main), color)
		draw_rect(Rect2(score_x, y, score_w, main), color.darkened(0.12))
		_place(parts["name"], Rect2(score_x, y + main * 0.02, score_w, main * 0.3), main * 0.24)
		_place(parts["score"], Rect2(score_x, y + main * 0.2, score_w, main * 0.78), main * 0.62)
		var teams_x := score_x + score_w + main * 0.1 if dir > 0 else score_x - teams_w - main * 0.1
		for i in 2:
			var box := Rect2(teams_x, y + main * (0.08 + 0.45 * i), teams_w, main * 0.4)
			draw_rect(box, PANEL)
			_place(parts["teams"][i], box, main * 0.32)
		# Indicadores: una caja blanca alta por indicador, con su icono en el color de la alianza y uno
		# o dos números encimados (en ABISAL: canasta alta/baja, barra alta/baja), del lado de afuera.
		var labels: Array[Label] = parts["stats"]
		var stats: Array = (data.get(side, {}) as Dictionary).get("stats", [])
		var box_w := main * 1.25
		var start := teams_x + teams_w + main * 0.25 if dir > 0 else teams_x - main * 0.25 - box_w
		var count := mini(stats.size(), labels.size())
		for i in count:
			# El primero va hasta afuera (como en las transmisiones: ascenso, canastas, barras).
			var bx := start + dir * (count - 1 - i) * (box_w + main * 0.14)
			var box := Rect2(bx, y + main * 0.1, box_w, main * 0.8)
			var icon_box := Rect2(box.position + Vector2(main * 0.06, main * 0.2), Vector2(main * 0.4, main * 0.4))
			draw_rect(Rect2(box.position, Vector2(main * 0.52, box.size.y)), color.lightened(0.1))
			draw_rect(Rect2(box.position + Vector2(main * 0.52, 0), Vector2(box_w - main * 0.52, box.size.y)), PANEL)
			_draw_icon(String(stats[i][0]), icon_box, Color.WHITE)
			var two := String(stats[i][1]).contains("\n")
			_place(labels[i], Rect2(box.position.x + main * 0.52, box.position.y, box_w - main * 0.52, box.size.y),
				main * (0.3 if two else 0.42))


## Iconos dibujados (no hay glifos de FIRST): muestra, espécimen, ascenso, estacionar, salir,
## pelota, patrón y base.
func _draw_icon(kind: String, r: Rect2, color: Color) -> void:
	var c := r.get_center()
	var s := r.size.x
	match kind:
		"sample":
			draw_rect(Rect2(c - Vector2(s * 0.45, s * 0.2), Vector2(s * 0.9, s * 0.4)), Color(0.95, 0.76, 0.15))
		"specimen":
			draw_rect(Rect2(c - Vector2(s * 0.45, s * 0.12), Vector2(s * 0.9, s * 0.4)), color)
			draw_rect(Rect2(c - Vector2(s * 0.22, s * 0.3), Vector2(s * 0.44, s * 0.16)), Color(0.6, 0.6, 0.65))
		"ascent":
			draw_line(c + Vector2(-s * 0.5, -s * 0.35), c + Vector2(s * 0.5, -s * 0.35), INK, s * 0.1)
			draw_rect(Rect2(c - Vector2(s * 0.25, s * 0.2), Vector2(s * 0.5, s * 0.5)), color)
		"park":
			draw_rect(Rect2(c - Vector2(s * 0.45, s * 0.45), Vector2(s * 0.9, s * 0.9)), INK, false, s * 0.08)
			draw_rect(Rect2(c - Vector2(s * 0.22, s * 0.22), Vector2(s * 0.44, s * 0.44)), color)
		"leave":
			draw_line(c - Vector2(s * 0.45, 0), c + Vector2(s * 0.3, 0), INK, s * 0.14)
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.5, 0), c + Vector2(s * 0.15, -s * 0.3),
				c + Vector2(s * 0.15, s * 0.3)]), INK)
		"ball":
			draw_circle(c, s * 0.45, GameArtifact.PURPLE)
			for o: Vector2 in [Vector2(-0.18, -0.12), Vector2(0.15, -0.18), Vector2(0.0, 0.15), Vector2(-0.2, 0.2)]:
				draw_circle(c + o * s, s * 0.07, Color.WHITE)
		"pattern":
			for i in 3:
				var dot := GameArtifact.GREEN if i == 0 else GameArtifact.PURPLE
				draw_circle(c + Vector2((i - 1) * s * 0.34, 0), s * 0.16, dot)
		"base":
			draw_rect(Rect2(c - Vector2(s * 0.45, s * 0.45), Vector2(s * 0.9, s * 0.9)), color, false, s * 0.12)
			draw_rect(Rect2(c - Vector2(s * 0.25, s * 0.1), Vector2(s * 0.5, s * 0.35)), INK)
		_:
			draw_circle(c, s * 0.3, color)


func _place(label: Label, rect: Rect2, font_size: float) -> void:
	label.position = rect.position
	label.size = rect.size
	label.add_theme_font_size_override("font_size", maxi(int(font_size), 8))


func _label(font: Font, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.add_theme_constant_override("line_spacing", -4)
	add_child(label)
	return label
