class_name SoundControls
extends HBoxContainer
## Fila de sonido (Configuración y pausa del partido): encendido / apagado y volumen general.
## Se guarda con la temporada (GameState.sound_on / volume).

var toggle: Button
var slider: HSlider


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var state := get_node("/root/GameState")
	var caption := Label.new()
	caption.text = tr("SETTINGS_SOUND")
	caption.add_theme_font_size_override("font_size", 20)
	caption.add_theme_color_override("font_color", Color(1.0, 0.82, 0.5))
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(caption)
	toggle = Button.new()
	toggle.custom_minimum_size = Vector2(170, 40)
	toggle.pressed.connect(func() -> void:
		state.sound_on = not bool(state.sound_on)
		_refresh())
	add_child(toggle)
	slider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(260, 40)
	slider.value = float(state.volume)
	slider.value_changed.connect(func(value: float) -> void: state.volume = value)
	add_child(slider)
	_refresh()


func _refresh() -> void:
	var on := bool(get_node("/root/GameState").sound_on)
	toggle.text = tr("SOUND_ON") if on else tr("SOUND_OFF")
	toggle.theme_type_variation = "PrimaryButton" if on else ""
	slider.editable = on
