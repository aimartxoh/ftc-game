class_name MatchResults
extends Control
## Pantalla "Match Results" como la de las transmisiones reales (pedido del usuario, 2026-12-18,
## con la foto de un resultado de playoffs de INTO THE DEEP): barra de arriba con el partido, el
## marcador de cada alianza, la caja dorada WINNER del lado del ganador, el desglose (AUTO, final
## de la temporada, el resto del manual y FOUL), los números de equipo y, en playoffs, a qué
## partido pasa cada alianza. "★ Event High Score ★" si el ganador rompe el récord del evento.
## Roja a la izquierda y azul a la derecha, como en el marcador del partido. Textos en inglés.

const FONT_HEAVY := ScoreBar.FONT_HEAVY
const FONT_BOLD := ScoreBar.FONT_BOLD
const RED := Color(0.62, 0.06, 0.09)
const BLUE := Color(0.07, 0.2, 0.55)
const TOP := Color(0.05, 0.1, 0.32)
const GOLD := Color(1.0, 0.86, 0.12)
const INK := ScoreBar.INK
const PANEL := ScoreBar.PANEL

## {"title", "game", "event", "hint", "endgame_label" ("TELEOP ASCENT" o "TELEOP BASE"), "record",
## "red"/"blue": {"label", "total", "auto", "endgame", "teleop", "foul", "teams": [...], "advance": ""}}.
var data := {}
var _labels: Array[Label] = []
var _used := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func show_results(info: Dictionary) -> void:
	data = info
	visible = true
	queue_redraw()


func winner_side() -> String:
	var red := int(data.get("red", {}).get("total", 0))
	var blue := int(data.get("blue", {}).get("total", 0))
	if red == blue:
		return ""
	return "red" if red > blue else "blue"


func _draw() -> void:
	_used = 0
	var w := size.x
	var h := size.y
	if w <= 0.0 or data.is_empty():
		_hide_unused()
		return
	draw_rect(Rect2(0, 0, w * 0.5, h), RED)
	draw_rect(Rect2(w * 0.5, 0, w * 0.5, h), BLUE)
	# Barra de arriba.
	var bar := h * 0.075
	draw_rect(Rect2(0, 0, w, bar), TOP)
	var tag_w := w * 0.1
	draw_rect(Rect2(w - tag_w, 0, tag_w, bar), PANEL)
	_text("Match Results", Rect2(w * 0.02, 0, w * 0.3, bar), bar * 0.5, Color.WHITE, FONT_BOLD, HORIZONTAL_ALIGNMENT_LEFT)
	_text(String(data.get("title", "")), Rect2(w * 0.3, 0, w * 0.4, bar), bar * 0.5, Color.WHITE, FONT_BOLD)
	_text(String(data.get("game", "")), Rect2(w - tag_w, 0, tag_w, bar), bar * 0.45, INK, FONT_HEAVY)
	# Marcadores al centro.
	var box_w := w * 0.17
	var box_top := h * 0.13
	var box_h := h * 0.22
	var winner := winner_side()
	for side: String in ["red", "blue"]:
		var info: Dictionary = data.get(side, {})
		var x := w * 0.5 - box_w if side == "red" else w * 0.5
		var color := Color(0.85, 0.12, 0.15) if side == "red" else Color(0.12, 0.38, 0.85)
		draw_rect(Rect2(x, box_top, box_w, box_h), color)
		_text(String(info.get("label", "")), Rect2(x, box_top, box_w, box_h * 0.25), box_h * 0.17, Color.WHITE, FONT_BOLD)
		_text(str(int(info.get("total", 0))), Rect2(x, box_top + box_h * 0.18, box_w, box_h * 0.8), box_h * 0.62,
			Color.WHITE, FONT_HEAVY)
	if winner != "":
		var wx := w * 0.5 + box_w if winner == "blue" else w * 0.5 - box_w - w * 0.28
		var win_rect := Rect2(wx, box_top, w * 0.28, box_h * 0.62)
		draw_rect(win_rect, GOLD)
		_text("WINNER", Rect2(wx, box_top, w * 0.21, win_rect.size.y), box_h * 0.32, INK, FONT_HEAVY)
		_trophy(Vector2(wx + w * 0.24, box_top + win_rect.size.y * 0.5), box_h * 0.22)
		if bool(data.get("record", false)):
			var star := Rect2(w * 0.5 - box_w if winner == "red" else w * 0.5, box_top - h * 0.04, box_w, h * 0.04)
			draw_rect(star, GOLD)
			_text("★ Event High Score ★", star, h * 0.026, INK, FONT_BOLD)
	else:
		var tie := Rect2(w * 0.5 - box_w, box_top - h * 0.045, box_w * 2.0, h * 0.04)
		draw_rect(tie, GOLD)
		_text("TIE", tie, h * 0.03, INK, FONT_HEAVY)
	# Desglose.
	var rows := [
		["AUTO", "auto"], [String(data.get("endgame_label", "TELEOP ENDGAME")), "endgame"],
		["Other TELEOP", "teleop"], ["FOUL", "foul"],
	]
	var table_w := box_w * 2.0
	var row_h := h * 0.065
	var table_top := box_top + box_h + h * 0.02
	for i in rows.size():
		var y := table_top + i * row_h
		draw_rect(Rect2(w * 0.5 - table_w * 0.5, y, table_w, row_h - 2.0), PANEL if i % 2 == 0 else Color(0.9, 0.9, 0.92))
		_text(String(rows[i][0]), Rect2(w * 0.5 - table_w * 0.3, y, table_w * 0.6, row_h), row_h * 0.45, INK, FONT_BOLD)
		for side: String in ["red", "blue"]:
			var value := str(int(data.get(side, {}).get(rows[i][1], 0)))
			var vx := w * 0.5 - table_w * 0.5 if side == "red" else w * 0.5 + table_w * 0.3
			_text(value, Rect2(vx, y, table_w * 0.2, row_h), row_h * 0.6, INK, FONT_HEAVY)
	# Números de equipo y a dónde pasan (playoffs).
	for side: String in ["red", "blue"]:
		var info: Dictionary = data.get(side, {})
		var plate_w := w * 0.2
		var px := w * 0.03 if side == "red" else w - w * 0.03 - plate_w
		var teams: Array = info.get("teams", [])
		for i in teams.size():
			var plate := Rect2(px, h * (0.4 + 0.075 * i), plate_w, h * 0.06)
			draw_rect(plate, Color(0.85, 0.12, 0.15) if side == "red" else Color(0.12, 0.38, 0.85))
			_text(String(teams[i]), plate, h * 0.04, Color.WHITE, FONT_HEAVY)
		var advance := String(info.get("advance", ""))
		if advance != "":
			var adv := Rect2(px, h * 0.58, plate_w, h * 0.1)
			draw_rect(adv, PANEL)
			_text(advance, adv, h * 0.026, INK, FONT_BOLD)
	# Barra de abajo: evento y cómo seguir.
	draw_rect(Rect2(0, h * 0.92, w, h * 0.08), Color(1, 1, 1, 0.96))
	_text(String(data.get("event", "")), Rect2(w * 0.02, h * 0.92, w * 0.5, h * 0.08), h * 0.032, INK, FONT_BOLD,
		HORIZONTAL_ALIGNMENT_LEFT)
	_text(String(data.get("hint", "")), Rect2(w * 0.5, h * 0.92, w * 0.48, h * 0.08), h * 0.026, Color(0.3, 0.3, 0.35),
		FONT_BOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_hide_unused()


func _trophy(c: Vector2, s: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-s * 0.6, -s * 0.7), c + Vector2(s * 0.6, -s * 0.7), c + Vector2(s * 0.35, s * 0.05),
		c + Vector2(-s * 0.35, s * 0.05),
	]), INK)
	draw_rect(Rect2(c + Vector2(-s * 0.08, s * 0.05), Vector2(s * 0.16, s * 0.35)), INK)
	draw_rect(Rect2(c + Vector2(-s * 0.4, s * 0.4), Vector2(s * 0.8, s * 0.2)), INK)


func _text(text: String, rect: Rect2, font_size: float, color: Color, font: Font,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	if _used >= _labels.size():
		var label := Label.new()
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		_labels.append(label)
	var label := _labels[_used]
	_used += 1
	label.visible = true
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", maxi(int(font_size), 8))
	label.add_theme_color_override("font_color", color)
	# El tamaño al final (con la letra ya puesta); si no, la etiqueta crece y se desacomoda.
	label.reset_size()
	label.position = rect.position
	label.size = rect.size


func _hide_unused() -> void:
	for i in range(_used, _labels.size()):
		_labels[i].visible = false
