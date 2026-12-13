class_name MatchCameras
extends Node3D
## Cámaras del match (tecla C o Back para cambiar). Todas se mueven con suavizado exponencial,
## sin saltos:
## - BROADCAST: como la transmisión de un torneo. Alta, desde el lado del público (+X), con el
##   campo entero; se desplaza un poco hacia nuestro robot, como un camarógrafo que lo sigue.
## - CHASE: tercera persona detrás de nuestro robot (la más cómoda para manejar).
## - DRIVER: los ojos del driver en la estación roja; la cabeza sigue al robot sola y el ratón
##   la ajusta (clic para capturar el ratón, Esc para soltarlo).
## - ROBOT: primera persona sobre el chasis, mirando hacia la garra.
## - OVERVIEW: vista general del campo desde arriba.

enum View { BROADCAST, CHASE, DRIVER, ROBOT, OVERVIEW }

const VIEW_NAMES := ["CAM_BROADCAST", "CAM_CHASE", "CAM_DRIVER", "CAM_ROBOT", "CAM_OVERVIEW"]
const SMOOTH := 5.0
const MOUSE_SENSITIVITY := 0.003
const MAX_LOOK_YAW := 0.6
const MAX_LOOK_PITCH := 0.35
const EYE_HEIGHT := 1.55
const BROADCAST_BASE := Vector3(FieldSpec.HALF + 4.0, 4.4, 0.0)
## La cámara de persecución no sale del campo (si no, quedaría entre la gente de la estación).
const CHASE_LIMIT := FieldSpec.HALF + 0.25

var view := View.BROADCAST
var robot: Robot
## Nuestro driver (lo pone el match): sus ojos son la vista DRIVER y se oculta en esa vista.
var driver: Node3D
## Menú de fondo: la cámara gira despacio alrededor del campo.
var orbit := false
var cameras: Array[Camera3D] = []
var _look_yaw := 0.0
var _look_pitch := 0.0
var _orbit_angle := 0.6
var _broadcast_focus := Vector3(-0.4, 0.0, 0.0)
var _driver_focus := Vector3.ZERO


func setup(target: Robot) -> void:
	robot = target
	for i in View.size():
		var camera := Camera3D.new()
		camera.name = "Camera" + VIEW_NAMES[i].trim_prefix("CAM_").capitalize()
		camera.fov = [36.0, 62.0, 60.0, 78.0, 50.0][i]
		camera.near = 0.02 if i == View.ROBOT else 0.05
		if i == View.ROBOT:
			camera.position = Vector3(0.15, 0.3, -0.1)
			camera.rotation.x = deg_to_rad(-14.0)
			robot.add_child(camera)
		else:
			add_child(camera)
		cameras.append(camera)
	_driver_focus = robot.global_position
	_snap_all()
	set_view(View.BROADCAST)


func set_view(new_view: View) -> void:
	view = new_view
	cameras[view].current = true
	if driver:
		driver.visible = view != View.DRIVER


func next_view() -> void:
	set_view(((int(view) + 1) % View.size()) as View)


func current() -> Camera3D:
	return cameras[view]


## Dirección "adelante" de WASD en el piso. En las vistas fijas (transmisión y general) se
## redondea al eje del campo más cercano, para que la cámara pueda moverse sin que W cambie.
func control_forward() -> Vector3:
	var forward := -current().global_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = -current().global_basis.y
		forward.y = 0.0
	forward = forward.normalized()
	if view == View.BROADCAST or view == View.OVERVIEW:
		forward = Vector3(signf(forward.x), 0, 0) if absf(forward.x) > absf(forward.z) else Vector3(0, 0, signf(forward.z))
	return forward


## Mover la cabeza del driver con el ratón (solo en la vista DRIVER).
func look(relative: Vector2) -> void:
	_look_yaw = clampf(_look_yaw - relative.x * MOUSE_SENSITIVITY, -MAX_LOOK_YAW, MAX_LOOK_YAW)
	_look_pitch = clampf(_look_pitch - relative.y * MOUSE_SENSITIVITY, -MAX_LOOK_PITCH, MAX_LOOK_PITCH)


func _process(delta: float) -> void:
	if robot == null:
		return
	var blend := 1.0 - exp(-SMOOTH * delta)
	if orbit:
		_orbit_angle += delta * 0.08
		var eye := Vector3(sin(_orbit_angle) * 4.4, 2.4, cos(_orbit_angle) * 4.4)
		_place(cameras[View.OVERVIEW], eye, Vector3(0, 0.25, 0), 1.0)
		return
	_update_broadcast(blend)
	_update_chase(blend)
	_update_driver(blend)
	_place(cameras[View.OVERVIEW], Vector3(0.0, 4.9, 2.4), Vector3(0, 0, -0.15), 1.0)


func _update_broadcast(blend: float) -> void:
	# El foco va un 35 % hacia el robot: el campo siempre queda completo en cuadro.
	var target := Vector3(-0.4, 0.0, 0.0).lerp(Vector3(robot.global_position.x, 0, robot.global_position.z), 0.35)
	_broadcast_focus = _broadcast_focus.lerp(target, blend * 0.5)
	var eye := BROADCAST_BASE + Vector3(0, 0, _broadcast_focus.z * 0.5)
	_place(cameras[View.BROADCAST], eye, _broadcast_focus, 1.0)


func _update_chase(blend: float) -> void:
	var forward := -robot.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var eye := robot.global_position - forward * 1.0 + Vector3(0, 1.5, 0)
	eye.x = clampf(eye.x, -CHASE_LIMIT, CHASE_LIMIT)
	eye.z = clampf(eye.z, -CHASE_LIMIT, CHASE_LIMIT)
	var focus := robot.global_position + forward * 0.9
	_place(cameras[View.CHASE], eye, focus, blend)


func _update_driver(blend: float) -> void:
	# La cabeza sigue al robot a medias (como mira un driver real) y el ratón suma un ajuste.
	var target := Vector3.ZERO.lerp(robot.global_position, 0.7)
	_driver_focus = _driver_focus.lerp(target, blend * 0.6)
	var camera := cameras[View.DRIVER]
	var eyes := _driver_eyes()
	camera.global_position = eyes
	var basis := Basis.looking_at(_driver_focus - eyes, Vector3.UP)
	basis = basis * Basis.from_euler(Vector3(_look_pitch, _look_yaw, 0))
	camera.global_basis = camera.global_basis.slerp(basis.orthonormalized(), blend)


func _driver_eyes() -> Vector3:
	if driver:
		return driver.global_position + Vector3(0, EYE_HEIGHT, -0.15)
	return Vector3(-0.525, EYE_HEIGHT, FieldSpec.HALF + 0.4)


func _place(camera: Camera3D, eye: Vector3, focus: Vector3, blend: float) -> void:
	var goal := Transform3D(Basis.looking_at(focus - eye, Vector3.UP), eye)
	if blend >= 1.0:
		camera.global_transform = goal
		return
	camera.global_position = camera.global_position.lerp(goal.origin, blend)
	camera.global_basis = camera.global_basis.slerp(goal.basis, blend)


func _snap_all() -> void:
	_update_broadcast(1.0)
	_update_chase(1.0)
	_update_driver(1.0)
	_place(cameras[View.OVERVIEW], Vector3(0.0, 4.9, 2.4), Vector3(0, 0, -0.15), 1.0)
