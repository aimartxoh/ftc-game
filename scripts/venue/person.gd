class_name Person
extends Node3D
## Persona del pabellón: uno de los 12 modelos de TRELLIS con huesos y clips
## (ver tools/rig_people.py), con color de ropa por equipo y un rol que decide qué clips usa.
## Cambia de clip cada pocos segundos con transición, con velocidad y fase distintas,
## para que nadie se mueva igual que el de al lado.

## Los roles de público quedan para pantallas futuras; el match ya no tiene público.
enum Role { DRIVER, COACH, HUMAN_PLAYER, REFEREE, AUDIENCE_STANDING, AUDIENCE_SEATED }

## Clips por rol con su peso. Un solo clip = no cambia.
const ROLE_CLIPS := {
	Role.DRIVER: {"drive": 1.0},
	Role.COACH: {"talk": 0.5, "point": 0.3, "clap": 0.2},
	Role.HUMAN_PLAYER: {"ready": 0.6, "idle": 0.25, "clap": 0.15},
	Role.REFEREE: {"watch": 0.8, "idle": 0.2},
	Role.AUDIENCE_STANDING: {"idle": 0.3, "clap": 0.3, "cheer": 0.2, "wave": 0.1, "point": 0.1},
	Role.AUDIENCE_SEATED: {"sit": 0.65, "sit_cheer": 0.35},
}
const BLEND := 0.45
const MODEL_HEIGHT := 1.7  ## Los modelos vienen normalizados a 1.0 de alto.
const RECOLOR_SHADER := preload("res://shaders/person_recolor.gdshader")

var role := Role.AUDIENCE_STANDING
var player: AnimationPlayer
var _rng := RandomNumberGenerator.new()
var _next_change := 0.0
var _skeleton: Skeleton3D
var _controller: MeshInstance3D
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
	if role == Role.DRIVER:
		_add_controller()


func _process(delta: float) -> void:
	_next_change -= delta
	if _next_change <= 0.0:
		_change_clip(BLEND)
	if _controller:
		_place_controller()


## Todos a festejar un momento (por ejemplo, cuando su alianza mete puntos).
func celebrate() -> void:
	if role == Role.AUDIENCE_SEATED:
		player.play("sit_cheer", BLEND)
	elif role in [Role.AUDIENCE_STANDING, Role.COACH, Role.HUMAN_PLAYER]:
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


## Control con cable entre las dos manos del driver.
func _add_controller() -> void:
	_hand_l = _skeleton.find_bone("hand.L")
	_hand_r = _skeleton.find_bone("hand.R")
	if _hand_l < 0 or _hand_r < 0:
		return
	_controller = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.035, 0.09)
	_controller.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.05, 0.05, 0.06)
	material.roughness = 0.4
	_controller.material_override = material
	add_child(_controller)


func _place_controller() -> void:
	var to_world := _skeleton.global_transform
	var left := to_world * _skeleton.get_bone_global_pose(_hand_l).origin
	var right := to_world * _skeleton.get_bone_global_pose(_hand_r).origin
	_controller.global_position = (left + right) * 0.5
	_controller.global_rotation = Vector3(-0.4, global_rotation.y, 0.0)
