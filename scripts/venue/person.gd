class_name Person
extends Node3D
## Persona del pabellón: uno de los 12 modelos de TRELLIS con huesos y clips
## (ver tools/rig_people.py), con color de ropa por equipo y un rol que decide qué clips usa.
## Cambia de clip cada pocos segundos con transición, con velocidad y fase distintas,
## para que nadie se mueva igual que el de al lado.

## Los roles de público quedan para pantallas futuras; el match ya no tiene público.
enum Role { DRIVER, COACH, HUMAN_PLAYER, REFEREE, AUDIENCE_STANDING, AUDIENCE_SEATED, DRIVER_WAITING }
## El control de un driver: en el piso (autónomo), pasando a las manos, o en las manos.
enum Controller { NONE, ON_FLOOR, PICKING, HELD }

## Clips por rol con su peso. Un solo clip = no cambia.
const ROLE_CLIPS := {
	Role.DRIVER: {"drive": 1.0},
	Role.DRIVER_WAITING: {"wait": 1.0},
	Role.COACH: {"talk": 0.5, "point": 0.3, "clap": 0.2},
	Role.HUMAN_PLAYER: {"ready": 0.6, "idle": 0.25, "clap": 0.15},
	Role.REFEREE: {"watch": 0.8, "idle": 0.2},
	Role.AUDIENCE_STANDING: {"idle": 0.3, "clap": 0.3, "cheer": 0.2, "wave": 0.1, "point": 0.1},
	Role.AUDIENCE_SEATED: {"sit": 0.65, "sit_cheer": 0.35},
}
const BLEND := 0.45
const MODEL_HEIGHT := 1.7  ## Los modelos vienen normalizados a 1.0 de alto.
const RECOLOR_SHADER := preload("res://shaders/person_recolor.gdshader")
const GAMEPAD := preload("res://assets/props/gamepad.glb")
## Ancho real de un control (m): el modelo viene normalizado a 1.0 de ancho.
const GAMEPAD_WIDTH := 0.155
## Clip "pickup" (tools/rig_people.py): baja hasta 0.7 s, las manos cierran sobre el control
## hasta 0.95 s, y a 1.8 s termina exactamente en la pose de "drive".
const PICKUP_GRAB_FROM := 0.7
const PICKUP_GRAB_TO := 0.95
const PICKUP_LENGTH := 1.8
## Control en las manos: cara hacia arriba y el borde de los gatillos lejos del driver,
## inclinado hacia su cara. En el piso: igual, sin inclinar.
const HELD_TILT := -0.5
## Del hueso de la muñeca al centro de la palma (modelos de 1 de alto, antes de escalar).
const PALM_FROM_WRIST := 0.035

var role := Role.AUDIENCE_STANDING
var player: AnimationPlayer
var controller_state := Controller.NONE
## Human player trabajando un clip (recoger, poner el clip y colgarlo): no cambia de clip solo.
var busy := false
var _rng := RandomNumberGenerator.new()
var _next_change := 0.0
var _skeleton: Skeleton3D
var _controller: Node3D
## Dónde queda el control en el piso (local), justo debajo de las manos cuando se agacha.
var _floor_spot := Vector3(0, 0.04, 0.3)
var _pickup_delay := -1.0
var _hand_l := -1
var _hand_r := -1


## `clothes`: {} = ropa original, o {"hue_min", "hue_max", "sat_min", "target_hue", "sat_scale", "value_scale"}.
static func create(model: PackedScene, person_role: Role, clothes: Dictionary, seed_value: int) -> Person:
	var person := Person.new()
	person.role = person_role
	person._rng.seed = seed_value
	var body := model.instantiate() as Node3D
	body.scale = Vector3.ONE * MODEL_HEIGHT
	body.position.y = MODEL_HEIGHT * 0.5
	person.add_child(body)
	person.player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for node: Node in body.find_children("*", "Skeleton3D", true, false):
		person._skeleton = node as Skeleton3D
	for node: Node in body.find_children("*", "MeshInstance3D", true, false):
		person._apply_clothes(node as MeshInstance3D, clothes)
	return person


func _ready() -> void:
	for clip: StringName in player.get_animation_list():
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.speed_scale = _rng.randf_range(0.88, 1.12)
	_change_clip(0.0)
	player.seek(_rng.randf_range(0.0, player.current_animation_length), true)
	player.get_animation("pickup").loop_mode = Animation.LOOP_NONE
	_hand_l = _skeleton.find_bone("hand.L") if _skeleton else -1
	_hand_r = _skeleton.find_bone("hand.R") if _skeleton else -1
	if role in [Role.DRIVER, Role.DRIVER_WAITING]:
		_add_controller()
		if role == Role.DRIVER_WAITING:
			drop_controller()
		else:
			controller_state = Controller.HELD


func _process(delta: float) -> void:
	if _pickup_delay >= 0.0:
		_pickup_delay -= delta
		if _pickup_delay < 0.0:
			_start_pickup()
	if controller_state == Controller.PICKING:
		_update_pickup()
	elif busy:
		pass  # lo dirige HumanPlayer (work_step)
	else:
		_next_change -= delta
		if _next_change <= 0.0:
			_change_clip(BLEND)
	if _controller:
		_place_controller()


## Durante el autónomo el control está en el piso y el driver espera con las manos libres.
func drop_controller() -> void:
	if _controller == null:
		return
	role = Role.DRIVER_WAITING
	controller_state = Controller.ON_FLOOR
	_pickup_delay = -1.0
	player.play("wait", BLEND)


## "Drivers, pick up your controllers": se agacha y toma el control (tras `delay` segundos).
func pick_up_controller(delay: float) -> void:
	if controller_state == Controller.ON_FLOOR:
		_pickup_delay = maxf(delay, 0.0)


func _start_pickup() -> void:
	controller_state = Controller.PICKING
	player.play("pickup", 0.2)


func _update_pickup() -> void:
	if player.current_animation != "pickup" or player.current_animation_position >= PICKUP_LENGTH - 0.02:
		# Termina en la pose de "drive": sigue manejando sin salto.
		controller_state = Controller.HELD
		role = Role.DRIVER
		player.play("drive", 0.1)
		_next_change = _rng.randf_range(4.0, 9.0)


## Human player: se agacha a recoger (clip "pickup", 1.5 veces más rápido).
func start_work(speed := 1.5) -> void:
	busy = true
	player.speed_scale = speed
	player.play("pickup", 0.15)


## Termina el trabajo del clip y vuelve a su pose de espera.
func end_work() -> void:
	busy = false
	player.speed_scale = _rng.randf_range(0.88, 1.12)
	player.play("ready", 0.3)
	_next_change = _rng.randf_range(3.0, 6.0)


## Centro de las dos palmas en el mundo (donde lleva lo que tiene en las manos).
func hands_world() -> Vector3:
	if _hand_l < 0 or _hand_r < 0:
		return global_position + Vector3(0, 1.0, 0)
	return to_global(_hands_local())


## Todos a festejar un momento (por ejemplo, cuando su alianza mete puntos).
func celebrate() -> void:
	if role == Role.AUDIENCE_SEATED:
		player.play("sit_cheer", BLEND)
	elif role in [Role.AUDIENCE_STANDING, Role.COACH, Role.HUMAN_PLAYER] and not busy:
		player.play("cheer" if _rng.randf() < 0.6 else "clap", BLEND)
	else:
		return
	_next_change = _rng.randf_range(2.0, 3.5)


func _change_clip(blend: float) -> void:
	var clips: Dictionary = ROLE_CLIPS[role]
	var roll := _rng.randf() * float(clips.values().reduce(func(a: float, b: float) -> float: return a + b))
	var chosen: String = clips.keys()[0]
	for clip: String in clips:
		roll -= float(clips[clip])
		if roll <= 0.0:
			chosen = clip
			break
	if player.current_animation != chosen:
		player.play(chosen, blend)
	_next_change = _rng.randf_range(4.0, 9.0)


func _apply_clothes(mesh: MeshInstance3D, clothes: Dictionary) -> void:
	var original := mesh.get_active_material(0) as BaseMaterial3D
	var material := ShaderMaterial.new()
	material.shader = RECOLOR_SHADER
	if original:
		material.set_shader_parameter("albedo_texture", original.albedo_texture)
	material.set_shader_parameter("recolor", not clothes.is_empty())
	for key: String in clothes:
		material.set_shader_parameter(key, clothes[key])
	mesh.material_override = material
	# Los brazos en alto salen de la caja de la pose de reposo.
	mesh.extra_cull_margin = 0.4


## Control del driver (modelo del usuario, aligerado a 4.2k triángulos). El punto del piso
## es donde quedan sus manos en lo más bajo del clip "pickup", para que al agacharse lo toque.
func _add_controller() -> void:
	_hand_l = _skeleton.find_bone("hand.L")
	_hand_r = _skeleton.find_bone("hand.R")
	if _hand_l < 0 or _hand_r < 0:
		return
	_controller = Node3D.new()
	add_child(_controller)
	var model := GAMEPAD.instantiate() as Node3D
	_controller.add_child(model)
	var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var bounds := mesh.get_aabb()
	model.scale = Vector3.ONE * (GAMEPAD_WIDTH / bounds.size.x)
	model.position = -bounds.get_center() * model.scale
	# Manos en lo más bajo del clip de recoger (medido en este mismo esqueleto).
	player.play("pickup")
	player.seek(PICKUP_GRAB_FROM + 0.1, true)
	var hands := _hands_local()
	var half_thickness := bounds.size.z * model.scale.z * 0.5
	_floor_spot = Vector3(hands.x, half_thickness + 0.002, hands.z)
	player.play("drive")


## Punto de agarre: el centro de las dos palmas (no las muñecas), donde va el control.
func _hands_local() -> Vector3:
	var left := _skeleton.get_bone_global_pose(_hand_l)
	var right := _skeleton.get_bone_global_pose(_hand_r)
	var palm_l := left.origin + left.basis.y.normalized() * PALM_FROM_WRIST
	var palm_r := right.origin + right.basis.y.normalized() * PALM_FROM_WRIST
	return to_local(_skeleton.global_transform * ((palm_l + palm_r) * 0.5))


func _place_controller() -> void:
	var flat := Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0))
	var held := Transform3D(Basis(Vector3.RIGHT, HELD_TILT) * flat, _hands_local())
	var on_floor := Transform3D(flat, _floor_spot)
	match controller_state:
		Controller.ON_FLOOR:
			_controller.transform = on_floor
		Controller.HELD:
			_controller.transform = held
		Controller.PICKING:
			# Sigue en el piso hasta que las manos llegan; luego pasa suave a las manos.
			var t := player.current_animation_position
			var w := clampf((t - PICKUP_GRAB_FROM) / (PICKUP_GRAB_TO - PICKUP_GRAB_FROM), 0.0, 1.0)
			w = w * w * (3.0 - 2.0 * w)
			_controller.transform = on_floor.interpolate_with(held, w)
