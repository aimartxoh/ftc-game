extends Node
## Aspecto de videojuego para todas las pantallas, en la línea de MIXTAPE y del anuncio del ganador
## (pedido del usuario, 2026-12-13: "que no parezca una presentación ni un programa para nerds"):
## colores de atardecer (morado, magenta, naranja, amarillo), estampas recortadas con borde crema y
## sombra dura, títulos en cursiva condensada, marcatextos detrás de los encabezados y fondo con
## grano de papel y medio tono. Arma un Theme de Godot en código y lo mezcla con el tema por
## defecto, así todos los botones, paneles, barras y textos lo heredan (también los de CanvasLayer):
## - Letras Barlow (texto) y Barlow Condensed (títulos y botones), las dos OFL.
## - Botones inclinados (paralelogramos) con borde que se ilumina, variante dorada para la acción
##   principal, variante fantasma para acciones menores.
## - Paneles oscuros con barra de color arriba; tarjetas con barra de color a la izquierda.
## - Al pasar el ratón el botón crece un poco y suena; al hacer clic suena; las pantallas entran
##   con un fundido.
## Sonidos de interfaz sintetizados por código (tools/make_ui_sounds.py).

const BG := Color("1a0d2b")
const PANEL := Color(0.15, 0.08, 0.25, 0.94)
const PANEL_LIGHT := Color(0.22, 0.12, 0.35, 0.96)
const LINE := Color("6a4a9c")
const GOLD := Color("ffd23f")
const GOLD_DARK := Color("2a1300")
const CYAN := Color("2ee6c8")
const PINK := Color("ff4f8b")
const ORANGE := Color("ff8a3d")
const CREAM := Color("fff4e6")
const TEXT := Color("fff4e6")
const DIM := Color("c9b6de")
const GOOD := Color("6ef09a")
const BAD := Color("ff5a6a")
const SHADOW := Color(0.05, 0.0, 0.1, 0.85)
const RED := Color("e8423f")
const BLUE := Color("3b7bff")
const SKEW := 0.18

const FONT_TEXT := preload("res://assets/fonts/Barlow-Medium.ttf")
const FONT_TEXT_BOLD := preload("res://assets/fonts/Barlow-SemiBold.ttf")
const FONT_TITLE := preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const FONT_HEAD := preload("res://assets/fonts/BarlowCondensed-BoldItalic.ttf")
const FONT_BUTTON := preload("res://assets/fonts/BarlowCondensed-Bold.ttf")
## Flechas y símbolos (▼ ↓ ✕ ✔ ⚠ …) que Barlow no trae: en el navegador no hay fuentes del
## sistema y salían como cuadritos. Subconjunto de DejaVu Sans Bold (licencia libre de Bitstream Vera).
const FONT_SYMBOLS := preload("res://assets/fonts/SymbolsFallback-DejaVuSansBold.ttf")

const SOUNDS := {
	"hover": preload("res://assets/audio/ui/hover.ogg"),
	"click": preload("res://assets/audio/ui/click.ogg"),
	"confirm": preload("res://assets/audio/ui/confirm.ogg"),
	"purchase": preload("res://assets/audio/ui/purchase.ogg"),
	"error": preload("res://assets/audio/ui/error.ogg"),
	"install": preload("res://assets/audio/ui/install.ogg"),
	"whoosh": preload("res://assets/audio/ui/whoosh.ogg"),
}

var theme: Theme
var _players: Array[AudioStreamPlayer] = []
var _fade: ColorRect
var _next_player := 0


func _ready() -> void:
	for font: FontFile in [FONT_TEXT, FONT_TEXT_BOLD, FONT_TITLE, FONT_HEAD, FONT_BUTTON]:
		font.fallbacks = [FONT_SYMBOLS]
	theme = build_theme()
	# Mezclado con el tema por defecto: así lo usan también los nodos dentro de CanvasLayer.
	ThemeDB.get_default_theme().merge_with(theme)
	ThemeDB.get_default_theme().default_font = FONT_TEXT
	ThemeDB.get_default_theme().default_font_size = 18
	get_tree().root.theme = theme
	for i in 4:
		var player := AudioStreamPlayer.new()
		player.volume_db = -8.0
		add_child(player)
		_players.append(player)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = BG
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.modulate.a = 0.0
	layer.add_child(_fade)
	get_tree().node_added.connect(_on_node_added)
	get_tree().scene_changed.connect(_on_scene_changed)


func play(sound: String) -> void:
	if not SOUNDS.has(sound) or _players.is_empty():
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = SOUNDS[sound]
	player.play()


## Cada pantalla nueva entra con un fundido desde el fondo.
func _on_scene_changed() -> void:
	if GameState.attract_mode:
		return
	_fade.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)


## Todo botón nuevo suena y crece un poco al pasar el ratón, y suena al hacer clic.
func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null or button.has_meta("ui_fx"):
		return
	button.set_meta("ui_fx", true)
	button.mouse_entered.connect(_on_hover.bind(button))
	button.mouse_exited.connect(_on_unhover.bind(button))
	button.focus_entered.connect(_on_hover.bind(button, false))
	button.focus_exited.connect(_on_unhover.bind(button))
	button.pressed.connect(func() -> void:
		if not button.has_meta("silent"):
			play("click"))


func _on_hover(button: BaseButton, sound := true) -> void:
	if button.disabled:
		return
	if sound:
		play("hover")
	button.pivot_offset = button.size * 0.5
	var tween := button.create_tween()
	tween.tween_property(button, "scale", Vector2.ONE * 1.04, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_unhover(button: BaseButton) -> void:
	if not is_instance_valid(button):
		return
	var tween := button.create_tween()
	tween.tween_property(button, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)


# --- Tema ----------------------------------------------------------------------------------

static func box(bg: Color, border: Color = Color.TRANSPARENT, widths := Vector4.ZERO, skew := 0.0,
		radius := 3, margins := Vector4(14, 8, 14, 8), shadow := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = int(widths.x)
	style.border_width_top = int(widths.y)
	style.border_width_right = int(widths.z)
	style.border_width_bottom = int(widths.w)
	style.skew = Vector2(skew, 0.0)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	style.anti_aliasing = true
	# Sombra dura desplazada: se ve como una estampa recortada pegada encima.
	if shadow > 0:
		style.shadow_color = SHADOW
		style.shadow_size = 1
		style.shadow_offset = Vector2(shadow, shadow)
	return style


## Panel con barra de color arriba (encabezado de sección).
static func panel_style(accent: Color = CYAN) -> StyleBoxFlat:
	var style := box(PANEL, accent, Vector4(0, 5, 0, 0), 0.0, 6, Vector4(16, 14, 16, 14), 8)
	return style


## Tarjeta con barra de color a la izquierda.
static func card_style(accent: Color, bg := PANEL_LIGHT) -> StyleBoxFlat:
	return box(bg, accent, Vector4(5, 0, 0, 0), 0.0, 5, Vector4(14, 10, 12, 10), 4)


func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT_TEXT
	t.default_font_size = 18
	# Botón normal: paralelogramo oscuro con borde.
	t.set_font("font", "Button", FONT_BUTTON)
	t.set_font_size("font_size", "Button", 21)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GOLD_DARK)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.5))
	t.set_color("font_hover_pressed_color", "Button", GOLD_DARK)
	var m := Vector4(22, 9, 22, 9)
	var w := Vector4(3, 3, 3, 3)
	t.set_stylebox("normal", "Button", box(PANEL_LIGHT, CREAM, w, SKEW, 3, m, 5))
	t.set_stylebox("hover", "Button", box(PINK, CREAM, w, SKEW, 3, m, 7))
	t.set_stylebox("pressed", "Button", box(GOLD, CREAM, w, SKEW, 3, m, 2))
	t.set_stylebox("hover_pressed", "Button", box(GOLD.lightened(0.1), CREAM, w, SKEW, 3, m, 2))
	t.set_stylebox("disabled", "Button", box(Color(0.15, 0.1, 0.22, 0.7), Color(CREAM, 0.25), w, SKEW, 3, m, 3))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, GOLD, w, SKEW, 3, m))
	# Acción principal: amarilla, letras oscuras, sombra grande.
	t.add_type("PrimaryButton")
	t.set_type_variation("PrimaryButton", "Button")
	t.set_font_size("font_size", "PrimaryButton", 28)
	t.set_font("font", "PrimaryButton", FONT_TITLE)
	t.set_color("font_color", "PrimaryButton", GOLD_DARK)
	t.set_color("font_hover_color", "PrimaryButton", GOLD_DARK)
	t.set_color("font_focus_color", "PrimaryButton", GOLD_DARK)
	t.set_color("font_pressed_color", "PrimaryButton", GOLD_DARK)
	t.set_color("font_hover_pressed_color", "PrimaryButton", GOLD_DARK)
	var pm := Vector4(34, 10, 34, 10)
	var pw := Vector4(3, 3, 3, 3)
	t.set_stylebox("normal", "PrimaryButton", box(GOLD, GOLD_DARK, pw, SKEW, 3, pm, 8))
	t.set_stylebox("hover", "PrimaryButton", box(GOLD.lightened(0.2), GOLD_DARK, pw, SKEW, 3, pm, 10))
	t.set_stylebox("pressed", "PrimaryButton", box(ORANGE, GOLD_DARK, pw, SKEW, 3, pm, 2))
	t.set_stylebox("hover_pressed", "PrimaryButton", box(ORANGE, GOLD_DARK, pw, SKEW, 3, pm, 2))
	t.set_stylebox("focus", "PrimaryButton", box(Color.TRANSPARENT, CREAM, pw, SKEW, 3, pm))
	t.set_stylebox("disabled", "PrimaryButton", box(Color(0.35, 0.3, 0.2, 0.6), Color(GOLD_DARK, 0.4), pw, SKEW, 3, pm, 3))
	# Botón pequeño (chips, herramientas).
	t.add_type("SmallButton")
	t.set_type_variation("SmallButton", "Button")
	t.set_font_size("font_size", "SmallButton", 16)
	var sm := Vector4(12, 4, 12, 4)
	var sw := Vector4(2, 2, 2, 2)
	t.set_stylebox("normal", "SmallButton", box(PANEL_LIGHT, Color(CREAM, 0.7), sw, SKEW, 2, sm, 3))
	t.set_stylebox("hover", "SmallButton", box(PINK, CREAM, sw, SKEW, 2, sm, 4))
	t.set_stylebox("pressed", "SmallButton", box(CYAN, CREAM, sw, SKEW, 2, sm, 1))
	t.set_stylebox("hover_pressed", "SmallButton", box(CYAN.lightened(0.1), CREAM, sw, SKEW, 2, sm, 1))
	t.set_stylebox("focus", "SmallButton", box(Color.TRANSPARENT, GOLD, sw, SKEW, 2, sm))
	var faded := Color(0.15, 0.1, 0.22, 0.5)
	t.set_stylebox("disabled", "SmallButton", box(faded, Color.TRANSPARENT, Vector4.ZERO, SKEW, 2, sm))
	t.set_color("font_pressed_color", "SmallButton", GOLD_DARK)
	t.set_color("font_hover_pressed_color", "SmallButton", GOLD_DARK)
	# Paneles.
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.1, 0.05, 0.16, 0.97), GOLD, Vector4(2, 2, 2, 2), 0.0, 3,
		Vector4(10, 6, 10, 6), 4))
	t.set_font_size("font_size", "TooltipLabel", 16)
	t.set_color("font_color", "TooltipLabel", TEXT)
	# Textos.
	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("bold_font", "RichTextLabel", FONT_TEXT_BOLD)
	t.add_type("TitleLabel")
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", FONT_TITLE)
	t.set_color("font_color", "TitleLabel", Color.WHITE)
	t.set_color("font_shadow_color", "TitleLabel", Color(0, 0, 0, 0.6))
	t.set_constant("shadow_offset_x", "TitleLabel", 3)
	t.set_constant("shadow_offset_y", "TitleLabel", 3)
	t.add_type("HeaderLabel")
	t.set_type_variation("HeaderLabel", "Label")
	t.set_font("font", "HeaderLabel", FONT_HEAD)
	t.set_font_size("font_size", "HeaderLabel", 26)
	t.set_color("font_color", "HeaderLabel", Color.WHITE)
	# Barras de desplazamiento finas.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, box(Color(1, 1, 1, 0.04), Color.TRANSPARENT, Vector4.ZERO, 0.0, 3, Vector4(4, 4, 4, 4)))
		t.set_stylebox("grabber", bar, box(Color(PINK, 0.6), Color.TRANSPARENT, Vector4.ZERO, 0.0, 3, Vector4(4, 4, 4, 4)))
		t.set_stylebox("grabber_highlight", bar, box(CYAN, Color.TRANSPARENT, Vector4.ZERO, 0.0, 3, Vector4(4, 4, 4, 4)))
		t.set_stylebox("grabber_pressed", bar, box(GOLD, Color.TRANSPARENT, Vector4.ZERO, 0.0, 3, Vector4(4, 4, 4, 4)))
	# Campos de texto y números (programación).
	for kind: String in ["LineEdit", "SpinBox"]:
		t.set_stylebox("normal", kind, box(Color(0.08, 0.04, 0.13), Color(CREAM, 0.6), Vector4(2, 2, 2, 2), 0.0, 3,
			Vector4(10, 6, 10, 6), 3))
		t.set_stylebox("focus", kind, box(Color(0.08, 0.04, 0.13), GOLD, Vector4(3, 3, 3, 3), 0.0, 3,
			Vector4(10, 6, 10, 6), 3))
	t.set_color("font_color", "LineEdit", TEXT)
	return t


## Título grande en mayúsculas, cursiva condensada, con sombra dura (como el anuncio del ganador).
static func title(text: String, size := 48, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "TitleLabel"
	label.uppercase = true
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", SHADOW)
	label.add_theme_constant_override("shadow_offset_x", maxi(2, size / 16))
	label.add_theme_constant_override("shadow_offset_y", maxi(2, size / 16))
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.15))
	label.add_theme_constant_override("outline_size", maxi(0, size / 12))
	return label


## Encabezado de sección: texto oscuro sobre una franja de marcatextos inclinada.
static func header(text: String, accent := CYAN, size := 24) -> HBoxContainer:
	var row := HBoxContainer.new()
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", box(accent, Color.TRANSPARENT, Vector4.ZERO, SKEW, 2,
		Vector4(14, 0, 18, 0), 4))
	row.add_child(strip)
	var label := Label.new()
	label.text = text
	label.theme_type_variation = "HeaderLabel"
	label.uppercase = true
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(0.12, 0.03, 0.15))
	strip.add_child(label)
	return row
