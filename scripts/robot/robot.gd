class_name Robot
extends RigidBody3D
## Robot holonómico (estilo mecanum) controlado por velocidad.
## Lleva un elevador vertical con una garra que sujeta como máximo 1 muestra (regla G410).

const CHASSIS_SIZE := Vector3(0.42, 0.12, 0.42)
const CLAW_BASE_HEIGHT := 0.10
## La muestra suelta hereda la velocidad del robot y nada más: no se lanza (regla G417).
const RELEASE_COLLISION_GRACE := 0.5

@export var stats: RobotStats = RobotStats.new()
@export var alliance: FieldSpec.Alliance = FieldSpec.Alliance.RED

## Entrada relativa al driver: x = derecha, y = adelante, en [-1, 1].
var drive_input := Vector2.ZERO
## Giro: positivo = a la derecha (horario visto desde arriba).
var turn_input := 0.0
## Elevador: -1 baja, 1 sube.
var lift_input := 0.0
var lift_height := 0.0
var held_sample: GameSample = null
## Dirección "adelante" y "derecha" del driver en coordenadas del campo.
var driver_forward := Vector3.FORWARD
var driver_right := Vector3.RIGHT

## Número de equipo en las placas (ficticio).
var team_number := "00000"
var visual: RobotVisual
var lift_tip: Area3D
var _intake_area: Area3D


func _ready() -> void:
	mass = stats.mass
	collision_layer = FieldBuilder.ROBOT_LAYER
	collision_mask = FieldBuilder.FIELD_LAYER | FieldBuilder.ROBOT_LAYER | FieldBuilder.SAMPLE_LAYER
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	can_sleep = false
	# Sin fricción: las ruedas se simulan con el control de velocidad de _integrate_forces.
	# Con fricción, el contacto con el suelo frenaba más de lo que acelera el control
	# y el robot quedaba clavado.
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = 0.0
	physics_material_override = physics_material
	_build_body()


func _build_body() -> void:
	var chassis_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = CHASSIS_SIZE
	chassis_shape.shape = box
	chassis_shape.position.y = CHASSIS_SIZE.y * 0.5 + 0.015
	add_child(chassis_shape)

	visual = RobotVisual.new()
	visual.build(self, alliance, team_number, stats.intake_reach)

	_intake_area = Area3D.new()
	_intake_area.collision_layer = 0
	_intake_area.collision_mask = FieldBuilder.SAMPLE_LAYER
	_intake_area.monitorable = false
	var intake_shape := CollisionShape3D.new()
	var intake_box := BoxShape3D.new()
	intake_box.size = Vector3(0.26, 0.3, 0.22)
	intake_shape.shape = intake_box
	_intake_area.add_child(intake_shape)
	add_child(_intake_area)

	lift_tip = Area3D.new()
	lift_tip.collision_layer = FieldBuilder.LIFT_TIP_LAYER
	lift_tip.collision_mask = 0
	lift_tip.monitoring = false
	var tip_shape := CollisionShape3D.new()
	var tip_sphere := SphereShape3D.new()
	tip_sphere.radius = 0.05
	tip_shape.shape = tip_sphere
	lift_tip.add_child(tip_shape)
	add_child(lift_tip)
	_update_lift_nodes()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var input := drive_input.limit_length(1.0)
	var target := (driver_right * input.x + driver_forward * input.y) * stats.max_speed
	if not stats.can_strafe:
		# Chasis tanque: solo se mueve en la dirección a la que apunta.
		var heading := -global_basis.z
		heading.y = 0.0
		heading = heading.normalized()
		target = heading * target.dot(heading)
	var velocity := state.linear_velocity
	var planar := Vector2(velocity.x, velocity.z).move_toward(
		Vector2(target.x, target.z), stats.acceleration * dt
	)
	state.linear_velocity = Vector3(planar.x, velocity.y, planar.y)
	var target_spin := -turn_input * stats.turn_speed
	var spin := move_toward(state.angular_velocity.y, target_spin, stats.turn_acceleration * dt)
	state.angular_velocity = Vector3(0, spin, 0)


func _physics_process(delta: float) -> void:
	lift_height = clampf(lift_height + lift_input * stats.lift_speed * delta, 0.0, stats.lift_max_height)
	_update_lift_nodes()
	if held_sample:
		held_sample.global_transform = Transform3D(global_basis, claw_position())


func _update_lift_nodes() -> void:
	var local_claw := Vector3(0, CLAW_BASE_HEIGHT + lift_height, -stats.intake_reach)
	visual.update_lift(local_claw, stats.intake_reach)
	lift_tip.position = local_claw
	_intake_area.position = Vector3(0, 0.15, -stats.intake_reach)


func claw_position() -> Vector3:
	return to_global(Vector3(0, CLAW_BASE_HEIGHT + lift_height, -stats.intake_reach))


## Recoge la muestra más cercana a la garra si el elevador está abajo.
func try_intake() -> bool:
	if held_sample or lift_height > 0.12:
		return false
	var best: GameSample = null
	var best_distance := INF
	for body: Node3D in _intake_area.get_overlapping_bodies():
		var sample := body as GameSample
		if sample == null or sample.held or sample.scored:
			continue
		# G411: no se controla una muestra de la alianza rival.
		if not sample.can_score_for(alliance):
			continue
		var d := sample.global_position.distance_to(claw_position())
		if d < best_distance:
			best = sample
			best_distance = d
	if best == null:
		return false
	held_sample = best
	best.held = true
	best.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	best.freeze = true
	add_collision_exception_with(best)
	return true


func release() -> void:
	if held_sample == null:
		return
	var sample := held_sample
	held_sample = null
	sample.global_transform = Transform3D(global_basis, claw_position())
	sample.freeze = false
	sample.held = false
	sample.linear_velocity = linear_velocity
	get_tree().create_timer(RELEASE_COLLISION_GRACE, true, true).timeout.connect(
		func() -> void:
			if is_instance_valid(sample) and is_instance_valid(self):
				remove_collision_exception_with(sample)
	)
