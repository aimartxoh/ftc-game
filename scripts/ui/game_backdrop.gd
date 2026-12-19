class_name GameBackdrop
extends ColorRect
## Fondo animado de los menús (ver shaders/ui_backdrop.gdshader). Se pone primero en la pantalla.

const SHADER := preload("res://shaders/ui_backdrop.gdshader")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = SHADER
	material = shader_material
	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	(material as ShaderMaterial).set_shader_parameter("size", size)
