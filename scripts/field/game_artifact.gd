class_name GameArtifact
extends RigidBody3D
## Pieza de CIFRA (temporada 2): pelota hueca de plástico de 5 in con agujeros (morada o verde).
## Es un cuerpo físico de verdad (pedido del usuario, 2026-12-18): rebota con las demás pelotas,
## con los robots que la golpean sin tragársela, con el piso de foami y con las paredes de la
## portería. Los valores de rebote y fricción están medidos en `tests/decode_tests.gd`
## (`test_artifact_bounces`) y son APROX: el manual no da el peso ni el rebote de la pelota.

const PURPLE := Color(0.55, 0.3, 0.85)
const GREEN := Color(0.2, 0.78, 0.35)
## Rebote propio de la pelota. Godot (también con Jolt) suma el rebote de los dos cuerpos que chocan
## (medido: pelota 0.42 + piso 0 → e 0.42; 0.42 + 0.42 → e 0.8), así que cada superficie lleva el
## suyo: pelota con pelota 0.5, con el foami 0.5, con las paredes de la portería y el muro 0.6.
const BOUNCE := 0.25
const FRICTION := 0.55
## Resistencia del aire de una pelota con agujeros (frena más que una lisa) y del rodar en el foami.
const AIR_DAMP := 0.12
const ROLL_DAMP := 0.15

static var _materials := {}
static var _physics: PhysicsMaterial

## "P" (morada) o "G" (verde).
var color := "P"
## Entró por la abertura de la portería de esta alianza (-1 = no).
var in_goal := -1
## Ya pasó por el SQUARE (contó para el RP de GOAL): "classified" u "overflow".
var classified := ""
## La controla un robot (adentro de su sistema): no choca con nada mientras tanto.
var held := false
## Último robot que la tocó o la lanzó.
var last_robot: Node = null


static func create(ball_color: String) -> GameArtifact:
	var ball := GameArtifact.new()
	ball.color = ball_color
	ball.name = "Artifact%s" % ball_color
	ball.mass = DecodeSpec.ARTIFACT_MASS
	ball.collision_layer = FieldBuilder.SAMPLE_LAYER
	ball.collision_mask = FieldBuilder.FIELD_LAYER | FieldBuilder.ROBOT_LAYER | FieldBuilder.SAMPLE_LAYER
	# Un tiro de lanzador va a 6-9 m/s: sin CCD la pelota atravesaría los paneles de 2 cm.
	ball.continuous_cd = true
	ball.linear_damp = AIR_DAMP
	ball.angular_damp = ROLL_DAMP
	ball.physics_material_override = physics()
	ball.can_sleep = true
	ball.add_to_group("artifacts")
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = DecodeSpec.ARTIFACT_RADIUS
	shape.shape = sphere
	ball.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = DecodeSpec.ARTIFACT_RADIUS
	mesh.height = DecodeSpec.ARTIFACT_DIAMETER
	mesh.radial_segments = 20
	mesh.rings = 10
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material_for(ball_color)
	ball.add_child(mesh_instance)
	return ball


static func physics() -> PhysicsMaterial:
	if _physics == null:
		_physics = PhysicsMaterial.new()
		_physics.bounce = BOUNCE
		_physics.friction = FRICTION
	return _physics


static func material_for(ball_color: String) -> StandardMaterial3D:
	if not _materials.has(ball_color):
		var material := StandardMaterial3D.new()
		material.albedo_color = GREEN if ball_color == "G" else PURPLE
		material.roughness = 0.5
		_materials[ball_color] = material
	return _materials[ball_color]


## Adentro de un robot (intake/indexador): sin choques. Al salir (lanzada o soltada) vuelve a chocar.
func set_held(value: bool) -> void:
	held = value
	collision_layer = 0 if value else FieldBuilder.SAMPLE_LAYER
	collision_mask = 0 if value else FieldBuilder.FIELD_LAYER | FieldBuilder.ROBOT_LAYER | FieldBuilder.SAMPLE_LAYER
	freeze = value


## Lanza la pelota desde `from` con velocidad `velocity` (la suelta el robot).
func launch(from: Vector3, velocity: Vector3, by: Node = null) -> void:
	set_held(false)
	global_position = from
	linear_velocity = velocity
	angular_velocity = Vector3.ZERO
	last_robot = by
	sleeping = false


## Velocidad para que una pelota lanzada desde `from` pase por `to` bajando, con la cima `apex`
## metros por encima del más alto de los dos. Tiene en cuenta el frenado del aire: simula el vuelo
## con el mismo amortiguamiento que la física (el de la pelota + el del proyecto) y corrige la
## velocidad unas veces hasta que el tiro llega (medido en `test_shot_reaches_goal`).
static func launch_velocity(from: Vector3, to: Vector3, apex: float) -> Vector3:
	var g := 9.8
	var top := maxf(from.y, to.y) + apex
	var up := sqrt(2.0 * g * (top - from.y))
	var t_flight := up / g + sqrt(2.0 * (top - to.y) / g)
	var flat_dir := Vector3(to.x - from.x, 0, to.z - from.z)
	var target := flat_dir.length()
	flat_dir = flat_dir.normalized()
	var flat := target / t_flight
	var damp := AIR_DAMP + float(ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1))
	for _i in 8:
		var flight := _simulate(flat, up, from.y, to.y, damp)
		if flight.x <= 0.0:
			break
		flat *= target / flight.x
		up *= sqrt(maxf(top - from.y, 0.01) / maxf(flight.y - from.y, 0.01))
	return flat_dir * flat + Vector3(0, up, 0)


## Vuelo de prueba: devuelve (distancia horizontal al bajar a `end_y`, altura máxima).
static func _simulate(flat: float, up: float, start_y: float, end_y: float, damp: float) -> Vector2:
	var dt := 1.0 / 60.0
	var x := 0.0
	var y := start_y
	var vx := flat
	var vy := up
	var peak := y
	for _step in 600:
		vy -= 9.8 * dt
		var keep := maxf(1.0 - damp * dt, 0.0)
		vx *= keep
		vy *= keep
		x += vx * dt
		y += vy * dt
		peak = maxf(peak, y)
		if vy < 0.0 and y <= end_y:
			return Vector2(x, peak)
	return Vector2(x, peak)
