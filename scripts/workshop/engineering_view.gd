class_name EngineeringView
extends Control
## Visor 3D del taller de ingeniería (estilo CAD): el robot en armado sobre una cuadrícula, con
## los puntos de montaje del chasis encima. Arrastrar una pieza del catálogo enciende en verde los
## puntos donde se puede montar y en rojo donde no (al pasar encima dice por qué); se suelta sobre
## un punto verde. También: clic en una pieza del catálogo y clic en el punto.
## Ratón: arrastrar en vacío gira la vista, la rueda acerca y aleja.

signal socket_clicked(socket: String)
signal part_dropped(socket: String, part_id: String)

enum Mode { BUILD, STOWED, EXPANDED }

const PICK_RADIUS := 26.0
const OK_COLOR := Color(0.35, 0.95, 0.55)
const BAD_COLOR := Color(1.0, 0.4, 0.35)
const IDLE_COLOR := Color(1, 1, 1, 0.45)
const FILLED_COLOR := Color(1.0, 0.82, 0.5)

## Pieza que se está arrastrando o que está elegida en el catálogo ("" = ninguna).
var active_part := ""
var hover_socket := ""
var mode := Mode.BUILD
## Para saber si un punto acepta la pieza: Callable(socket, part) -> String (motivo o "").
var checker: Callable
var build := {}
var robot: Robot
var camera: Camera3D
var _viewport: SubViewport
var _world_root: Node3D
var _guides: MeshInstance3D
## Capa 2D encima del 3D con los puntos de montaje.
var _overlay: Control
var _yaw := PI + 0.7
var _pitch := -0.42
var _distance := 1.75
var _orbiting := false


func _ready() -> void:
	clip_contents = true
	var container := SubViewportContainer.new()
	container.stretch = true
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(_viewport)
	_world_root = Node3D.new()
	_viewport.add_child(_world_root)
	_build_stage()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_sockets)
	add_child(_overlay)


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.1, 0.05, 0.17)  # fondo de plano morado oscuro
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.77, 0.8)
	env.environment.ambient_light_energy = 1.0
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_world_root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.6, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	_world_root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.4, -2.4, 0)
	fill.light_energy = 0.45
	_world_root.add_child(fill)
	# Cuadrícula de 10 cm en el piso.
	var grid := MeshInstance3D.new()
	var lines := ImmediateMesh.new()
	var grid_mat := StandardMaterial3D.new()
	grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_mat.albedo_color = Color(0.42, 0.22, 0.55)
	lines.surface_begin(Mesh.PRIMITIVE_LINES, grid_mat)
	for i in range(-10, 11):
		var t := i * 0.1
		lines.surface_add_vertex(Vector3(t, 0.0005, -1.0))
		lines.surface_add_vertex(Vector3(t, 0.0005, 1.0))
		lines.surface_add_vertex(Vector3(-1.0, 0.0005, t))
		lines.surface_add_vertex(Vector3(1.0, 0.0005, t))
	lines.surface_end()
	grid.mesh = lines
	_world_root.add_child(grid)
	_guides = MeshInstance3D.new()
	_world_root.add_child(_guides)
	camera = Camera3D.new()
	camera.fov = 40.0
	_world_root.add_child(camera)
	_update_camera()


## Vuelve a armar el robot del visor con `stats` (piezas de `build`).
func show_robot(stats: RobotStats, alliance: FieldSpec.Alliance, number: String) -> void:
	build = stats.parts
	if robot:
		robot.queue_free()
	robot = Robot.new()
	robot.stats = stats
	robot.alliance = alliance
	robot.team_number = number
	robot.freeze = true
	robot.process_mode = Node.PROCESS_MODE_DISABLED
	_world_root.add_child(robot)
	apply_mode()


func set_mode(next: Mode) -> void:
	mode = next
	_distance = 2.6 if mode == Mode.EXPANDED else 1.75
	_update_camera()
	apply_mode()


## Pose del robot y guías del reglamento según el modo: armado, inicio (cubo de 18 in, brazo
## plegado) o extendido (rectángulo de 20 × 42 in, brazo arriba y corredera afuera).
func apply_mode() -> void:
	if robot == null:
		return
	var stats := robot.stats
	robot.lift_height = stats.lift_max_height if mode == Mode.EXPANDED else 0.0
	robot.extension = stats.extension_max if mode == Mode.EXPANDED else 0.0
	robot._update_lift_nodes()
	if robot.hook.side() != 0:
		robot.hook.extension = robot.hook.max_extension() if mode == Mode.EXPANDED else 0.0
		robot.hook.deployed = mode != Mode.STOWED
		robot.hook._update_visual()
	if mode == Mode.STOWED and robot.visual.claw:
		# Configuración inicial: la garra se pliega hacia arriba junto al elevador.
		var claw := robot.visual.claw
		claw.position = Vector3(0, 0.33, stats.claw_side * (PartsCatalog.BASE_LENGTH * 0.5 - 0.02))
		claw.rotation = Vector3(stats.claw_side * PI * 0.5, 0.0 if stats.claw_side < 0 else PI, 0)
	elif robot.visual.claw:
		robot.visual.claw.rotation = Vector3(0, 0.0 if stats.claw_side < 0 else PI, 0)
	_draw_guides()
	queue_redraw_sockets()


func _draw_guides() -> void:
	var lines := ImmediateMesh.new()
	_guides.mesh = lines
	if mode == Mode.BUILD:
		return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.95, 0.6, 0.05)
	material.no_depth_test = true
	lines.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var report := PartsCatalog.inspect(build)
	if mode == Mode.STOWED:
		var h := PartsCatalog.CUBE * 0.5
		var box := AABB(Vector3(-h, 0, -h), Vector3.ONE * PartsCatalog.CUBE)
		for e in 12:
			var edge := _box_edge(box, e)
			lines.surface_add_vertex(edge[0])
			lines.surface_add_vertex(edge[1])
	else:
		# Rectángulo de expansión en el piso, del lado del brazo.
		var w := PartsCatalog.EXPANDED.x * 0.5
		var side := float(robot.stats.claw_side)
		var start: float = -side * (PartsCatalog.BASE_LENGTH * 0.5 + 0.02)
		var end: float = start + side * PartsCatalog.EXPANDED.y
		var corners := [Vector3(-w, 0.002, start), Vector3(w, 0.002, start), Vector3(w, 0.002, end), Vector3(-w, 0.002, end)]
		for i in 4:
			lines.surface_add_vertex(corners[i])
			lines.surface_add_vertex(corners[(i + 1) % 4])
	lines.surface_end()
	set_meta("report", report)


static func _box_edge(box: AABB, index: int) -> Array:
	var a := box.position
	var b := box.end
	var corners := [
		Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z),
		Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z),
	]
	var pairs := [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]
	return [corners[pairs[index][0]], corners[pairs[index][1]]]


func set_view(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = pitch
	_update_camera()


func _update_camera() -> void:
	var target := Vector3(0, 0.22, 0)
	var offset := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * Vector3(0, 0, _distance)
	camera.position = target + offset
	camera.look_at(target)
	queue_redraw_sockets()


## Posición en pantalla de cada punto de montaje.
func socket_screen(socket: String) -> Vector2:
	var local: Vector3 = PartsCatalog.SOCKETS[socket]["pos"]
	return camera.unproject_position(local)


## Punto de montaje bajo `point` (o "" si no hay uno cerca). Con una pieza activa solo cuentan
## los lugares de su categoría.
func socket_at(point: Vector2) -> String:
	var best := ""
	var best_distance := PICK_RADIUS
	for socket: String in PartsCatalog.SOCKETS:
		if not _visible_socket(socket):
			continue
		var d := socket_screen(socket).distance_to(point)
		if d < best_distance:
			best = socket
			best_distance = d
	return best


func _visible_socket(socket: String) -> bool:
	if active_part.is_empty():
		return true
	var cat := PartsCatalog.category_of(active_part)
	return PartsCatalog.SOCKETS[socket]["cats"].has(cat)


## Motivo por el que la pieza activa no va en `socket` ("" = sí va).
func reason_for(socket: String) -> String:
	if active_part.is_empty() or not checker.is_valid():
		return ""
	return checker.call(socket, active_part)


func queue_redraw_sockets() -> void:
	if _overlay:
		_overlay.queue_redraw()


func _draw_sockets() -> void:
	if camera == null:
		return
	var draw_on := _overlay
	var font := get_theme_default_font()
	for socket: String in PartsCatalog.SOCKETS:
		if not _visible_socket(socket):
			continue
		var at := socket_screen(socket)
		var filled := build.has(socket)
		var color := FILLED_COLOR if filled else IDLE_COLOR
		var radius := 7.0
		if not active_part.is_empty():
			color = OK_COLOR if reason_for(socket).is_empty() else BAD_COLOR
			radius = 12.0
		if socket == hover_socket:
			radius += 4.0
		draw_on.draw_circle(at, radius, Color(color, 0.35))
		draw_on.draw_arc(at, radius, 0, TAU, 24, color.darkened(0.25), 2.0, true)
		if filled:
			draw_on.draw_circle(at, 3.5, color.darkened(0.4))
		if socket == hover_socket or not active_part.is_empty():
			var text := tr("SOCK_" + socket.to_upper())
			var at_text := at + Vector2(radius + 6, 5)
			draw_on.draw_string_outline(font, at_text, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.8))
			draw_on.draw_string(font, at_text, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_distance = maxf(0.8, _distance - 0.1)
			_update_camera()
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_distance = minf(3.5, _distance + 0.1)
			_update_camera()
		elif button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				var socket := socket_at(button.position)
				if socket.is_empty():
					_orbiting = true
				else:
					socket_clicked.emit(socket)
			else:
				_orbiting = false
		return
	var motion := event as InputEventMouseMotion
	if motion:
		if _orbiting:
			_yaw -= motion.relative.x * 0.01
			_pitch = clampf(_pitch - motion.relative.y * 0.01, -1.4, 0.1)
			_update_camera()
		_set_hover(socket_at(motion.position))


func _set_hover(socket: String) -> void:
	if socket != hover_socket:
		hover_socket = socket
		queue_redraw_sockets()


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("part")):
		return false
	if active_part != data["part"]:
		active_part = data["part"]
		queue_redraw_sockets()
	_set_hover(socket_at(at_position))
	return true


func _drop_data(at_position: Vector2, data: Variant) -> void:
	part_dropped.emit(socket_at(at_position), String(data["part"]))
