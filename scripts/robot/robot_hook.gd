class_name RobotHook
extends RefCounted
## Gancho trasero para ascender (pedido del usuario, 2026-12-13). Un tubo vertical atrás del
## chasis sube y baja un gancho. Para colgarse se hace como con los clips: el robot se pone de
## espaldas a la barra de su alianza, sube el gancho por encima, retrocede hasta tenerlo sobre la
## barra y lo baja: al cruzar la barra de arriba hacia abajo se engancha.
## - Barra baja (20 in): el robot queda colgado, sin tocar el piso = ASCENSO NIVEL 2 (15 puntos).
## - Barra alta (36 in): el gancho recoge el tubo y sube el robot por encima de la barra baja
##   = ASCENSO NIVEL 3 (30 puntos).
## - Gancho tocando la barra baja al final, con el robot en el piso = NIVEL 1 (3 puntos).
## Medidas y puntos del Competition Manual de INTO THE DEEP (tabla 10-2); la mecánica es nuestra.

## Distancia del gancho detrás del centro del chasis (el chasis mide 0.42: sobresale 2 cm).
## Tubo a 21 cm del centro: con su grosor queda dentro del cubo de 18 in (R101) al empezar.
const BACK := 0.21
## Altura de la punta del gancho con el tubo recogido.
const BASE_HEIGHT := 0.2
const MAX_EXTENSION := 0.85  ## La punta llega a 1.05 m: sobra para la barra alta (0.914).
const SPEED := 0.7  ## m/s
## Holgura horizontal entre la punta del gancho y el eje de la barra para engancharse.
const REACH := FieldSpec.RUNG_DIAMETER * 0.5 + 0.035
## Para el nivel 1: la punta toca la barra baja (distancia máxima al eje).
const TOUCH := FieldSpec.RUNG_DIAMETER * 0.5 + 0.03
## Altura final del chasis colgado (origen del robot) en cada nivel.
const HANG_ORIGIN := {2: 0.06, 3: FieldSpec.LOW_RUNG_TOP + 0.02}
const PULL_SPEED := 0.35  ## m/s al subir el robot colgado

## -1 baja, 1 sube.
var input := 0.0
var extension := 0.0
## 0 = no está colgado; 2 o 3 = nivel de ascenso.
var hung_level := 0
## Al empezar el partido el gancho en J va plegado hacia arriba y adentro (así el robot cabe en
## el cubo de 18 in); se despliega la primera vez que se sube el tubo.
var deployed := false
var _robot: Robot
var _last_tip_y := 0.0
var _rung_top := 0.0
var _tube: MeshInstance3D
var _hook: Node3D


func _init(robot: Robot) -> void:
	_robot = robot


func build_visual(material: Material, dark: Material) -> void:
	_tube = MeshInstance3D.new()
	var tube_mesh := BoxMesh.new()
	tube_mesh.size = Vector3(0.03, 1.0, 0.03)
	_tube.mesh = tube_mesh
	_tube.material_override = material
	_robot.add_child(_tube)
	# Base fija del tubo (no se mueve) para que se lea como un mecanismo atornillado al chasis.
	var base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(0.06, 0.1, 0.05)
	base.mesh = base_mesh
	base.material_override = dark
	base.position = Vector3(0, 0.12, side() * (BACK - 0.01))
	_robot.add_child(base)
	# Gancho en J: sale hacia atrás y baja (abre hacia la barra que queda detrás del robot).
	_hook = Node3D.new()
	_robot.add_child(_hook)
	for part: Array in [
		[Vector3(0.04, 0.025, 0.08), Vector3(0, 0, 0.04)],
		[Vector3(0.04, 0.06, 0.02), Vector3(0, -0.03, 0.08)],
	]:
		var piece := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		piece.mesh = mesh
		piece.material_override = material
		piece.position = part[1]
		_hook.add_child(piece)
	_update_visual()


## Punta del gancho (donde toca la barra) en coordenadas del mundo.
func tip_position() -> Vector3:
	return _robot.to_global(Vector3(0, BASE_HEIGHT + extension, side() * (BACK + 0.06)))


## Lado del gancho en el robot: 1 atrás, -1 adelante, 0 = el robot no tiene gancho.
func side() -> int:
	return _robot.stats.hook_side


func max_extension() -> float:
	return minf(_robot.stats.hook_max_extension, MAX_EXTENSION)


func is_hanging() -> bool:
	return hung_level > 0


func update(delta: float) -> void:
	if side() == 0:
		return
	if is_hanging():
		_pull_up(delta)
		_update_visual()
		return
	var next := clampf(extension + input * SPEED * _robot.stats.hook_speed * delta, 0.0, max_extension())
	# El tubo del gancho no atraviesa las barras ni el marco del sumergible.
	var xform := _robot.global_transform
	if not _robot.arm_hits_field(xform, _robot.lift_height, _robot.extension, next) \
			or _robot.arm_hits_field(xform, _robot.lift_height, _robot.extension, extension):
		extension = next
	if extension > 0.03:
		deployed = true
	_update_visual()
	var tip := tip_position()
	var level := _crossed_rung(_last_tip_y, tip)
	_last_tip_y = tip.y
	if level > 0:
		_hang(level)


## Nivel 1: el gancho toca la barra baja de su alianza (el robot sigue en el piso).
func touches_low_rung() -> bool:
	if is_hanging() or side() == 0:
		return false
	var tip := tip_position()
	return _near_rung_line(tip, TOUCH) and absf(tip.y - (FieldSpec.LOW_RUNG_TOP - FieldSpec.RUNG_DIAMETER * 0.5)) < TOUCH


## Qué barra cruzó la punta al bajar de `from_y` a `tip` (0 = ninguna; 2 = baja; 3 = alta).
func _crossed_rung(from_y: float, tip: Vector3) -> int:
	if tip.y >= from_y or not _near_rung_line(tip, REACH):
		return 0
	# Hay que empezar a colgarse con el chasis fuera del sumergible (regla G420).
	if not _chassis_outside_submersible():
		return 0
	for rung: Array in [[3, FieldSpec.HIGH_RUNG_TOP], [2, FieldSpec.LOW_RUNG_TOP]]:
		var top: float = rung[1]
		if from_y > top and tip.y <= top:
			_rung_top = top
			return rung[0]
	return 0


func _near_rung_line(tip: Vector3, reach: float) -> bool:
	var rung_x := FieldSpec.rung_x(_robot.alliance)
	return absf(tip.x - rung_x) < reach and absf(tip.z) < FieldSpec.RUNG_LENGTH * 0.5 - 0.04


func _chassis_outside_submersible() -> bool:
	var half_x := FieldSpec.SUBMERSIBLE_ZONE.x * 0.5
	var half := Robot.CHASSIS_SIZE.x * 0.5
	var pos := _robot.global_position
	return absf(pos.x) - half > half_x - 0.01 or absf(pos.z) - half > FieldSpec.SUBMERSIBLE_ZONE.y * 0.5


func _hang(level: int) -> void:
	hung_level = level
	input = 0.0
	# Estático: lo movemos a mano (un cuerpo cinemático teletransportado "barre" en Jolt).
	_robot.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_robot.freeze = true
	_robot.linear_velocity = Vector3.ZERO
	_robot.angular_velocity = Vector3.ZERO
	_robot.hung.emit(level)


## El gancho recoge el tubo y el robot sube hasta su altura final; la punta sigue en la barra.
func _pull_up(delta: float) -> void:
	var origin := _robot.global_position
	var target: float = HANG_ORIGIN[hung_level]
	if origin.y < target:
		origin.y = minf(origin.y + PULL_SPEED * _robot.stats.hook_speed * delta, target)
		_robot.global_position = origin
	extension = clampf(_rung_top - origin.y - BASE_HEIGHT, 0.0, max_extension())


## Ayuda para el HUD cuando el robot está cerca de sus barras de ascenso ("" si no).
func hint_key() -> String:
	if side() == 0:
		return ""
	if is_hanging():
		return "HINT_HOOK_DONE_%d" % hung_level
	var rung_x := FieldSpec.rung_x(_robot.alliance)
	var pos := _robot.global_position
	var outward := signf(rung_x)
	var distance := (pos.x - rung_x) * outward  # > 0 = afuera del sumergible
	var near := distance >= 0.0 and distance <= 0.75 and absf(pos.z) <= FieldSpec.RUNG_LENGTH * 0.5
	if not near or (extension < 0.05 and distance > 0.45):
		return ""
	var hint := "HINT_HOOK_LOWER"
	var tip := tip_position()
	# Gancho atrás: hay que darle la espalda a la barra; gancho adelante: el frente.
	var front := side() < 0
	if _robot.global_basis.z.x * side() * -outward < 0.85:
		hint = "HINT_HOOK_TURN_FRONT" if front else "HINT_HOOK_TURN"
	elif absf(tip.x - rung_x) > REACH:
		var far := "HINT_HOOK_FORWARD" if front else "HINT_HOOK_BACK"
		hint = "HINT_HOOK_RAISE" if tip.y < FieldSpec.LOW_RUNG_TOP + 0.03 else far
	return hint


## Dibuja el gancho con `extension` y `hung_level` actuales (copias del partido en línea).
func refresh_visual() -> void:
	if side() != 0:
		_update_visual()


func _update_visual() -> void:
	if _tube == null:
		return
	var top := BASE_HEIGHT + extension
	_tube.scale.y = top - 0.05
	_tube.position = Vector3(0, 0.05 + (top - 0.05) * 0.5, side() * BACK)
	_hook.position = Vector3(0, top, side() * BACK)
	# Plegado: la J gira hacia arriba y hacia adentro del robot.
	_hook.rotation = Vector3(0.0 if deployed else -PI * 0.5, (0.0 if side() > 0 else PI) + (0.0 if deployed else PI), 0)
