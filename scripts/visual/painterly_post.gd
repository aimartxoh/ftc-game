class_name PainterlyPost
extends CanvasLayer
## Capa de postproceso pintado sobre la vista 3D (debajo del HUD). Tecla V: encender/apagar.

const SHADER := preload("res://shaders/painterly_post.gdshader")

var _rect: ColorRect


func _ready() -> void:
	layer = -1
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_rect.material = material
	add_child(_rect)


func toggle() -> void:
	_rect.visible = not _rect.visible
