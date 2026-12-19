class_name ChampionScreen
extends CanvasLayer
## Letrero de campeones (pedido del usuario, 2026-12-18: que se le dé valor a ganar). Sale una vez
## por evento al terminarlo si nuestra alianza ganó (o quedó subcampeona, o campeona de división
## en el Mundial): pantalla completa con rayos dorados, trofeo, confeti, el título del logro, los
## equipos de la alianza y a dónde pasan. La ovación del público ya suena con el cierre del evento.

signal closed

const GOLD_TOP := Color("ffe27a")
const GOLD_DEEP := Color("b86b00")
const SILVER_TOP := Color("f2f6ff")
const SILVER_DEEP := Color("6f7d99")

## "champion", "finalist", "division" o "world".
var kind := "champion"
var title_text := ""
var subtitle := ""
var detail := ""
var teams: Array[Dictionary] = []  # {"number", "name", "country"}
var _root: Control
var _rays: Control


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var silver := kind == "finalist"
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("1b0a2e") if not silver else Color("141a2c")
	_root.add_child(bg)
	_rays = Rays.new()
	_rays.color = Color(1.0, 0.72, 0.18, 0.2) if not silver else Color(0.75, 0.82, 1.0, 0.16)
	_rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_rays)
	_add_confetti(silver)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var trophy := Trophy.new()
	trophy.top = GOLD_TOP if not silver else SILVER_TOP
	trophy.deep = GOLD_DEEP if not silver else SILVER_DEEP
	trophy.custom_minimum_size = Vector2(190, 210)
	trophy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(trophy)
	box.add_child(_text(subtitle, 30, GameTheme.CYAN if not silver else SILVER_TOP, GameTheme.FONT_HEAD))
	var big := _text(title_text, 128 if kind == "world" else 112, GOLD_TOP if not silver else SILVER_TOP,
		GameTheme.FONT_TITLE)
	big.add_theme_color_override("font_outline_color", GOLD_DEEP if not silver else SILVER_DEEP)
	big.add_theme_constant_override("outline_size", 14)
	big.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	big.add_theme_constant_override("shadow_offset_x", 6)
	big.add_theme_constant_override("shadow_offset_y", 8)
	box.add_child(big)
	var roster := HBoxContainer.new()
	roster.alignment = BoxContainer.ALIGNMENT_CENTER
	roster.add_theme_constant_override("separation", 40)
	for team: Dictionary in teams:
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", 10)
		if not String(team.get("country", "")).is_empty():
			one.add_child(Flags.icon(String(team["country"]), 30.0))
		one.add_child(_text("%s  %s" % [team["number"], team["name"]], 34, Color.WHITE, GameTheme.FONT_HEAD))
		roster.add_child(one)
	box.add_child(roster)
	if not detail.is_empty():
		box.add_child(_text(detail, 28, GameTheme.GOLD if not silver else SILVER_TOP, GameTheme.FONT_HEAD))
	var go := Button.new()
	go.text = tr("CHAMPION_CONTINUE")
	go.theme_type_variation = "PrimaryButton"
	go.custom_minimum_size = Vector2(300, 64)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(close)
	box.add_child(go)
	go.call_deferred("grab_focus")
	# Entrada: el título crece de golpe y luego late.
	big.pivot_offset = Vector2(600, 70)
	big.scale = Vector2(0.2, 0.2)
	var tween := create_tween()
	tween.tween_property(big, "scale", Vector2(1.08, 1.08), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(big, "scale", Vector2.ONE, 0.2)
	var pulse := create_tween().set_loops()
	pulse.tween_property(trophy, "modulate", Color(1.25, 1.2, 1.05), 0.7)
	pulse.tween_property(trophy, "modulate", Color.WHITE, 0.7)
	GameTheme.play("confirm")


func _process(delta: float) -> void:
	if _rays:
		_rays.rotation_offset += delta * 0.12
		_rays.queue_redraw()


func close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _text(text: String, size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


## Confeti que cae de toda la parte de arriba, en colores del juego (plata para subcampeones).
func _add_confetti(silver: bool) -> void:
	var colors := [GameTheme.GOLD, GameTheme.PINK, GameTheme.CYAN, GameTheme.ORANGE, Color.WHITE]
	if silver:
		colors = [SILVER_TOP, Color("b7c4e0"), GameTheme.CYAN, Color.WHITE]
	for color: Color in colors:
		var bits := CPUParticles2D.new()
		bits.amount = 40
		bits.lifetime = 4.5
		bits.preprocess = 2.0
		bits.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		bits.emission_rect_extents = Vector2(1100, 10)
		bits.position = Vector2(960, -20)
		bits.direction = Vector2(0, 1)
		bits.spread = 25.0
		bits.gravity = Vector2(0, 140)
		bits.initial_velocity_min = 60.0
		bits.initial_velocity_max = 180.0
		bits.angular_velocity_min = -360.0
		bits.angular_velocity_max = 360.0
		bits.scale_amount_min = 6.0
		bits.scale_amount_max = 12.0
		bits.color = color
		_root.add_child(bits)
	_root.resized.connect(func() -> void:
		for child: Node in _root.get_children():
			if child is CPUParticles2D:
				(child as CPUParticles2D).position.x = _root.size.x * 0.5
				(child as CPUParticles2D).emission_rect_extents.x = _root.size.x * 0.6)


## Rayos que giran detrás del trofeo.
class Rays:
	extends Control
	var color := Color(1, 0.9, 0.5, 0.16)
	var rotation_offset := 0.0

	func _draw() -> void:
		var middle := Vector2(size.x * 0.5, size.y * 0.32)
		var reach := size.length()
		for i in 16:
			var a := rotation_offset + TAU * float(i) / 16.0
			var b := a + TAU / 40.0
			draw_colored_polygon(PackedVector2Array([middle, middle + Vector2.from_angle(a) * reach,
				middle + Vector2.from_angle(b) * reach]), color)


## Copa dibujada (sin logos): copa, asas, tallo y base, con brillo.
class Trophy:
	extends Control
	var top := Color("ffe27a")
	var deep := Color("b86b00")

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		# Asas
		for s: float in [-1.0, 1.0]:
			draw_arc(Vector2(cx + s * w * 0.33, h * 0.25), w * 0.13, 0, TAU, 32, deep, 10.0)
		# Copa
		var shape := PackedVector2Array([Vector2(cx - w * 0.34, h * 0.08)])
		for i in 21:
			var t := float(i) / 20.0
			var x := lerpf(-w * 0.34, w * 0.34, t)
			shape.append(Vector2(cx + x, h * 0.08 + h * 0.42 * sqrt(maxf(0.0, 1.0 - pow(x / (w * 0.34), 2.0)))))
		shape.append(Vector2(cx + w * 0.34, h * 0.08))
		draw_colored_polygon(shape, top)
		draw_polyline(shape, deep, 4.0, true)
		draw_rect(Rect2(cx - w * 0.34, h * 0.06, w * 0.68, h * 0.05), deep)
		# Brillo
		draw_line(Vector2(cx - w * 0.18, h * 0.16), Vector2(cx - w * 0.12, h * 0.38), Color(1, 1, 1, 0.7), 6.0)
		# Tallo y base
		draw_rect(Rect2(cx - w * 0.05, h * 0.5, w * 0.1, h * 0.2), deep)
		draw_rect(Rect2(cx - w * 0.2, h * 0.7, w * 0.4, h * 0.07), top)
		draw_rect(Rect2(cx - w * 0.28, h * 0.77, w * 0.56, h * 0.14), deep)
		draw_rect(Rect2(cx - w * 0.22, h * 0.81, w * 0.44, h * 0.05), top)
