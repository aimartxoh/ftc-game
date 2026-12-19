class_name PlayoffBracket
extends Control
## Cuadro de playoffs dibujado como en los torneos (foto del regional de Toluca que mandó el
## usuario, 2026-12-18): cada partido es una caja con la alianza roja arriba y la azul abajo;
## mientras no se sabe quién llega dice de dónde viene ("M1 ▼" = ganador del partido 1,
## "M3 ↓" = perdedor del 3). Las líneas unen cada partido con el partido al que pasa su
## ganador. Se llena con los marcadores conforme se juega; nuestra alianza va en dorado y el
## siguiente partido por jugarse tiene borde dorado.

const BOX := Vector2(176, 64)
const TITLE_H := 18.0
const RED := Color(0.86, 0.2, 0.2)
const BLUE := Color(0.18, 0.55, 0.95)
const SOURCE := Color(0.2, 0.75, 0.72)
## Posición de cada partido (esquina superior izquierda, en px a escala 1) por tamaño de cuadro.
const LAYOUTS := {
	6: {"size": Vector2(830, 530), "boxes": {
		1: Vector2(0, 30), 2: Vector2(0, 210), 3: Vector2(215, 20), 4: Vector2(215, 200),
		7: Vector2(430, 110), 10: Vector2(650, 245), 6: Vector2(300, 350), 5: Vector2(300, 455),
		8: Vector2(470, 400), 9: Vector2(650, 375), 11: Vector2(650, 120)}},
	8: {"size": Vector2(850, 560), "boxes": {
		1: Vector2(0, 0), 2: Vector2(0, 85), 3: Vector2(0, 185), 4: Vector2(0, 270),
		7: Vector2(210, 40), 8: Vector2(210, 225), 11: Vector2(420, 130), 14: Vector2(670, 250),
		5: Vector2(110, 395), 6: Vector2(110, 480), 10: Vector2(300, 385), 9: Vector2(300, 470),
		12: Vector2(480, 430), 13: Vector2(670, 400), 15: Vector2(670, 120)}},
	4: {"size": Vector2(720, 340), "boxes": {
		1: Vector2(0, 0), 2: Vector2(0, 110), 4: Vector2(220, 55), 3: Vector2(150, 250),
		5: Vector2(360, 230), 6: Vector2(540, 140), 7: Vector2(540, 20)}},
}

var tournament: Tournament


func _ready() -> void:
	resized.connect(_fit)
	_fit()


func layout() -> Dictionary:
	var count := tournament.alliance_count() if tournament else 6
	return LAYOUTS[4 if count <= 4 else (6 if count == 6 else 8)]


func _fit() -> void:
	var full: Vector2 = layout()["size"]
	var scale_value := minf(1.0, size.x / full.x) if size.x > 0.0 else 1.0
	custom_minimum_size.y = full.y * scale_value
	queue_redraw()


func _draw() -> void:
	if tournament == null:
		return
	var plan := layout()
	var full: Vector2 = plan["size"]
	var scale_value := minf(1.0, size.x / full.x)
	draw_set_transform(Vector2((size.x - full.x * scale_value) * 0.5, 0), 0.0, Vector2(scale_value, scale_value))
	var boxes: Dictionary = plan["boxes"]
	var entries := tournament.bracket()
	# Líneas del ganador: de la caja de origen a la fila del partido al que pasa.
	for entry: Array in entries:
		for side in 2:
			var source: Array = entry[1 + side]
			if source[0] != "W" or not boxes.has(source[1]) or not boxes.has(entry[0]):
				continue
			var from: Vector2 = boxes[source[1]] + Vector2(BOX.x, TITLE_H + (BOX.y - TITLE_H) * 0.5)
			var to: Vector2 = boxes[entry[0]] + Vector2(0, TITLE_H + (BOX.y - TITLE_H) * (0.25 + 0.5 * side))
			var mid := (from.x + to.x) * 0.5 if to.x > from.x + 20 else from.x + 12
			draw_polyline(PackedVector2Array([from, Vector2(mid, from.y), Vector2(mid, to.y), to]),
				Color(1, 1, 1, 0.75), 3.0)
	var pending := tournament._first_ready_playoff() if tournament.phase == Tournament.Phase.PLAYOFFS else {}
	var last_id: int = entries[-1][0]
	for entry: Array in entries:
		_draw_match(boxes.get(entry[0], Vector2.ZERO), entry, pending)
	# Final extra ("si hace falta"): solo si se jugó o toca jugarla.
	if (tournament.playoff_results.has(last_id + 1) or int(pending.get("id", -1)) == last_id + 1) \
			and boxes.has(last_id + 1):
		var result: Dictionary = tournament.playoff_results.get(last_id, {})
		var extra := [last_id + 1, ["A", int(result.get("red", -1))], ["A", int(result.get("blue", -1))]]
		_draw_match(boxes[last_id + 1], extra, pending)


func _draw_match(at: Vector2, entry: Array, pending: Dictionary) -> void:
	var id: int = entry[0]
	var font := GameTheme.FONT_HEAD
	var result: Dictionary = tournament.playoff_results.get(id, {})
	var title := tr("BRACKET_MATCH") % id
	var title_w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	draw_string(font, at + Vector2((BOX.x - title_w) * 0.5, 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
	var ours := tournament.player_alliance()
	var row_h := (BOX.y - TITLE_H) * 0.5
	for side in 2:
		var source: Array = entry[1 + side]
		var alliance := int(source[1]) if source[0] in ["S", "A"] else tournament._source_alliance(source)
		var known := alliance > 0
		var rect := Rect2(at + Vector2(0, TITLE_H + row_h * side), Vector2(BOX.x, row_h))
		draw_rect(rect, (RED if side == 0 else BLUE) if known else SOURCE)
		var text := tr("BRACKET_ALLIANCE") % alliance if known else \
			"M%d %s" % [int(source[1]), "▼" if source[0] == "W" else "↓"]
		var won := not result.is_empty() and int(result["winner"]) == alliance
		var color := Color.WHITE
		if known and alliance == ours:
			color = GameTheme.GOLD
		draw_string(font, rect.position + Vector2(8, row_h - 6), text, HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 50,
			17 if won else 16, color)
		if not result.is_empty():
			var score := str(int(result["red_score" if side == 0 else "blue_score"]))
			var sw := font.get_string_size(score, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			draw_string(font, rect.position + Vector2(BOX.x - sw - 8, row_h - 6), score,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE if won else Color(1, 1, 1, 0.6))
		if won:
			draw_rect(Rect2(rect.position, Vector2(5, row_h)), Color.WHITE)
	var border := Rect2(at + Vector2(0, TITLE_H), Vector2(BOX.x, BOX.y - TITLE_H))
	var next := int(pending.get("id", -1)) == id
	draw_rect(border, GameTheme.GOLD if next else Color(1, 1, 1, 0.85), false, 4.0 if next else 2.0)
