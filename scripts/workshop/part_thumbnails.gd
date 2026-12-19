class_name PartThumbnails
extends Node
## Hace las miniaturas 3D de las piezas (una vez por pieza y por partida): arma el modelo de
## PartModels en un SubViewport fuera de pantalla con fondo transparente, lo encuadra, toma la
## imagen y la guarda. Las tarjetas del catálogo piden su miniatura y la reciben con `ready`.

signal thumbnail_ready(id: String, texture: Texture2D)

const SIZE := Vector2i(192, 144)

static var cache := {}
var _queue: Array[String] = []
var _busy := false
var _viewport: SubViewport
var _stage: Node3D
var _camera: Camera3D


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.environment.ambient_light_energy = 0.8
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_viewport.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.9, 0.7, 0)
	key.light_energy = 1.5
	_viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, -2.5, 0)
	rim.light_energy = 0.8
	rim.light_color = Color(0.6, 0.8, 1.0)
	_viewport.add_child(rim)
	_stage = Node3D.new()
	_viewport.add_child(_stage)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_viewport.add_child(_camera)


## Pide la miniatura de `id`; si ya está hecha la entrega en el siguiente frame.
func request(id: String) -> void:
	if cache.has(id):
		thumbnail_ready.emit.call_deferred(id, cache[id])
		return
	if not _queue.has(id):
		_queue.append(id)
	if not _busy:
		_process_queue()


func _process_queue() -> void:
	_busy = true
	while not _queue.is_empty():
		var id: String = _queue.pop_front()
		for child: Node in _stage.get_children():
			child.queue_free()
		var model := PartModels.build(id)
		_stage.add_child(model)
		_frame(model)
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		var image := _viewport.get_texture().get_image()
		if image != null and not image.is_empty():
			var texture := ImageTexture.create_from_image(image)
			cache[id] = texture
			thumbnail_ready.emit(id, texture)
	_busy = false


## Encuadra el modelo: vista 3/4 desde arriba, centrado y llenando la imagen.
func _frame(model: Node3D) -> void:
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.transform * mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	var center := bounds.get_center()
	var radius := maxf(bounds.size.length() * 0.5, 0.02)
	var distance := radius / sin(deg_to_rad(_camera.fov * 0.5)) * 1.02
	var direction := Vector3(0.9, 0.75, 1.1).normalized()
	_camera.position = center + direction * distance
	_camera.look_at(center)
