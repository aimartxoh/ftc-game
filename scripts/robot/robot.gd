class_name Robot
extends RigidBody3D
## Robot holonómico (estilo mecanum) controlado por velocidad.
## Lleva un elevador vertical con una garra que sujeta como máximo 1 muestra (regla G410).
## Con un espécimen en la garra: si baja el brazo y el espécimen toca la barra de su alianza
## (alta o baja), se cuelga. Los especímenes de la pared de la zona de observación se toman
## poniendo la garra en contacto con el clip y pulsando recoger.

## Se colgó un espécimen: "high_chamber" o "low_chamber".
signal specimen_hung(level: String)
## Se colgó de una barra de ascenso con el gancho trasero (2 o 3).
signal hung(level: int)

const CHASSIS_SIZE := Vector3(0.42, 0.12, 0.42)
const CLAW_BASE_HEIGHT := 0.10
## La muestra suelta hereda la velocidad del robot y nada más: no se lanza (regla G417).
const RELEASE_COLLISION_GRACE := 0.5
## Contacto real del clip con la barra: la distancia horizontal entre el centro del espécimen
## (en la garra) y el eje de la barra no puede pasar de medio espécimen + radio del tubo
## + 1 cm de holgura. Si no, al bajar el brazo el clip pasa de largo y no se cuelga.
const HANG_REACH := FieldSpec.SAMPLE_SIZE.z * 0.5 + FieldSpec.CHAMBER_PIPE * 0.5 + 0.01
## Para tomar un espécimen de la pared, la garra debe tocar su clip: distancia horizontal y
## diferencia de altura máximas.
## Espécimen de la pared: la garra tiene que estar casi encima del clip (pedido del usuario,
## 2026-12-18: antes lo tomaba a 9 cm, "a distancia").
const WALL_GRAB_REACH := 0.06
const WALL_GRAB_HEIGHT := 0.035
## Del piso: la muestra tiene que quedar entre las mandíbulas (hasta 6 cm menos que el ancho de
## la garra a cada lado y 6 cm menos que su fondo), no en cualquier parte de la caja de la garra.
const JAW_MARGIN := 0.06
## Distancia mínima entre la garra y la cara interior del muro.
const CLAW_WALL_GAP := 0.012
## A qué distancia de la barra se detiene el clip (queda tocándola).
const BAR_STOP_GAP := 0.01
## Medio ancho de la garra (con la muestra) y del poste del elevador, para chocar con las canastas.
const CLAW_HALF_WIDTH := 0.06
const COLUMN_HALF_WIDTH := 0.04
## Distancia del poste del elevador detrás de la garra (ver RobotVisual).
const COLUMN_BEHIND_CLAW := 0.10

@export var stats: RobotStats = RobotStats.new()
@export var alliance: FieldSpec.Alliance = FieldSpec.Alliance.RED

## Entrada relativa al driver: x = derecha, y = adelante, en [-1, 1].
var drive_input := Vector2.ZERO
## Giro: positivo = a la derecha (horario visto desde arriba).
var turn_input := 0.0
## Elevador: -1 baja, 1 sube.
var lift_input := 0.0
var lift_height := 0.0
## Corredera horizontal: -1 recoge, 1 estira. `extension` en metros, de 0 a stats.extension_max.
var extension_input := 0.0
var extension := 0.0
var held_sample: GameSample = null
## Dirección "adelante" y "derecha" del driver en coordenadas del campo.
var driver_forward := Vector3.FORWARD
var driver_right := Vector3.RIGHT

## Número de equipo en las placas (ficticio).
var team_number := "00000"
## Lugares (sockets) de piezas rotas en choques durante este partido (`RobotDamage`).
var broken_parts: Array[String] = []
## Último espécimen que colgó (para la revisión del fin de periodo).
var last_hung: GameSample
## Copia de un robot que simula otra computadora (partido en línea, lado del invitado): no corre
## física ni mecanismos; solo dibuja lo que llega en las fotos del estado (`MatchNet`).
var replica := false
## Pista del HUD que calculó el anfitrión para este robot (solo en una copia).
var hint_override := ""
var visual: RobotVisual
## Gancho trasero para ascender (ver RobotHook).
var hook := RobotHook.new(self)
var lift_tip: Area3D
var _intake_area: Area3D
## Altura de la garra en el frame anterior: para saber si bajó y cruzó una barra.
## true mientras el elevador sube (subiendo, el espécimen sí choca con la barra de arriba).
var _raising := false
var _last_claw_y := 0.0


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
	visual.build(self, alliance, team_number, stats)
	var kit := visual.materials()
	if stats.hook_side != 0:
		hook.build_visual(kit[0], kit[1])

	_intake_area = Area3D.new()
	_intake_area.collision_layer = 0
	_intake_area.collision_mask = FieldBuilder.SAMPLE_LAYER
	_intake_area.monitorable = false
	var intake_shape := CollisionShape3D.new()
	var intake_box := BoxShape3D.new()
	intake_box.size = stats.intake_size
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
	if replica:
		return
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
	planar = _claw_stops_at_walls(planar)
	var target_spin := -turn_input * stats.turn_speed
	var spin := move_toward(state.angular_velocity.y, target_spin, stats.turn_acceleration * dt)
	spin = _chassis_turn_clear_of_walls(state.transform, spin, dt)
	var motion := _arm_stops_at_baskets(state.transform, Vector3(planar.x, planar.y, spin), dt)
	state.linear_velocity = Vector3(motion.x, velocity.y, motion.y)
	state.angular_velocity = Vector3(0, motion.z, 0)
	_return_to_field(state)


## Al girar pegado al muro, las esquinas del chasis cuadrado se meterían en él; como el giro se
## impone en cada paso, la física acababa expulsando al robot fuera del campo o bajo el piso.
## Si el giro mete más una esquina en el muro, no se gira (primero hay que despegarse).
func _chassis_turn_clear_of_walls(xform: Transform3D, spin: float, dt: float) -> float:
	if absf(spin) < 0.001:
		return spin
	var turned := Transform3D(Basis(Vector3.UP, spin * dt * 2.0) * xform.basis, xform.origin)
	return 0.0 if _corner_depth(turned) > maxf(_corner_depth(xform), 0.0) + 0.0005 else spin


## Cuánto se mete en el muro la esquina más metida del chasis (negativo si ninguna toca).
func _corner_depth(xform: Transform3D) -> float:
	var deepest := -INF
	var h := CHASSIS_SIZE * 0.5
	for corner: Vector3 in [Vector3(h.x, 0, h.z), Vector3(-h.x, 0, h.z), Vector3(h.x, 0, -h.z), Vector3(-h.x, 0, -h.z)]:
		var p := xform * corner
		deepest = maxf(deepest, maxf(absf(p.x), absf(p.z)) - FieldSpec.HALF)
	return deepest


## Red de seguridad: si un choque saca al robot del campo o lo hunde en el piso, vuelve adentro.
func _return_to_field(state: PhysicsDirectBodyState3D) -> void:
	var origin := state.transform.origin
	var limit := FieldSpec.HALF - CHASSIS_SIZE.x * 0.5
	# Solo si de verdad salió (centro fuera del muro o hundido): rozar el muro es normal.
	if origin.y > -0.08 and absf(origin.x) < FieldSpec.HALF and absf(origin.z) < FieldSpec.HALF:
		return
	var inside := Vector3(clampf(origin.x, -limit, limit), 0.0, clampf(origin.z, -limit, limit))
	state.transform = Transform3D(state.transform.basis, inside)
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO


## El brazo (garra y poste del elevador) no atraviesa las canastas: si el movimiento del
## siguiente paso lo metería en una, se anula la parte que lo mete (avance, lado o giro).
## `motion` = (velocidad x, velocidad z, giro).
func _arm_stops_at_baskets(xform: Transform3D, motion: Vector3, dt: float) -> Vector3:
	if arm_hits_field(xform, lift_height, extension, hook.extension):
		return motion  # ya estaba dentro (no debería pasar): se deja salir
	var lookahead := dt * 2.0
	var candidates := [
		motion,
		Vector3(0.0, motion.y, motion.z),
		Vector3(motion.x, 0.0, motion.z),
		Vector3(motion.x, motion.y, 0.0),
		Vector3(0.0, 0.0, motion.z),
		Vector3(motion.x, 0.0, 0.0),
		Vector3(0.0, motion.y, 0.0),
	]
	for candidate: Vector3 in candidates:
		var next := Transform3D(
			Basis(Vector3.UP, candidate.z * lookahead) * xform.basis,
			xform.origin + Vector3(candidate.x, 0.0, candidate.y) * lookahead
		)
		if not arm_hits_field(next, lift_height, extension, hook.extension):
			return candidate
	return Vector3.ZERO


## Si con el robot en `xform`, el elevador en `lift` y la corredera en `ext`, la garra o el
## poste del elevador tocan una canasta.
func arm_hits_basket(xform: Transform3D, lift: float, ext: float) -> bool:
	return arm_hits_field(xform, lift, ext, hook.extension)


## Si algún mecanismo (garra, poste del elevador, corredera, gancho) toca la estructura del campo
## con el robot en `xform`: canastas, postes y marco del sumergible, barras de ascenso, chambers y
## muros. Excepciones a propósito (las maneja la lógica de juego): la garra con un espécimen no
## choca con las barras de los chambers (así se cuelga) ni la garra con los muros (se detiene antes
## y toma los clips de la pared); la punta del gancho no choca con las barras de ascenso (así se
## engancha), pero su tubo sí.
func arm_hits_field(xform: Transform3D, lift: float, ext: float, hook_ext: float) -> bool:
	for probe: Array in _mechanism_probes(xform, lift, ext, hook_ext):
		var p: Vector3 = probe[0]
		var half: float = probe[3]
		var box := AABB(Vector3(p.x - half, probe[1], p.z - half), Vector3(half * 2.0, probe[2] - probe[1], half * 2.0))
		for solid: AABB in FieldSpec.basket_solids():
			if box.intersects(solid):
				return true
		var skip: Array = probe[4]
		for item: Array in FieldSpec.structure_solids():
			if not skip.has(item[1]) and box.intersects(item[0]):
				return true
	return false


## Volúmenes de los mecanismos: [centro en el piso, y mínima, y máxima, medio ancho, tipos que ignora].
func _mechanism_probes(xform: Transform3D, lift: float, ext: float, hook_ext: float) -> Array:
	var probes := []
	var reach := stats.intake_reach
	var side := float(stats.claw_side)
	var claw_y := CLAW_BASE_HEIGHT + lift
	if stats.has_claw or stats.extension_max > 0.0 or stats.lift_stages > 0:
		var claw_skip := ["wall"]
		var claw_at := xform * Vector3(0, 0, side * (reach + ext))
		var claw_half := CLAW_HALF_WIDTH
		if held_sample != null and held_sample.is_specimen:
			# Con un espécimen la garra choca con las barras como el espécimen (su grosor: 1.5 in).
			# Solo pasa por la barra al bajar justo encima de ella: así se engancha el clip.
			claw_half = FieldSpec.SAMPLE_SIZE.z * 0.5 + 0.005
			if not _raising and _over_chamber(claw_at):
				claw_skip.append("chamber")
		probes.append([claw_at, claw_y - 0.035, claw_y + 0.06, claw_half, claw_skip])
		if ext > 0.12:
			probes.append([xform * Vector3(0, 0, side * (reach + ext * 0.5)), claw_y + 0.0, claw_y + 0.05, 0.03, claw_skip])
	if stats.lift_stages > 0:
		# El poste mide lo que mide su pieza de abajo, o más cuando las etapas salen.
		var column_top := maxf(RobotVisual.SLIDE_BOTTOM + stats.stage_length, claw_y + RobotVisual.CLAW_TOP)
		probes.append([xform * Vector3(0, 0, side * (reach - COLUMN_BEHIND_CLAW)), 0.075, column_top, COLUMN_HALF_WIDTH, []])
	if stats.hook_side != 0:
		var hook_top := RobotHook.BASE_HEIGHT + hook_ext
		probes.append([xform * Vector3(0, 0, stats.hook_side * RobotHook.BACK), 0.05, hook_top, 0.018, []])
	return probes


## La garra no atraviesa los muros del campo: si ya los toca, el robot no avanza hacia afuera
## (sin esto, la garra pasaría de largo los especímenes colgados en la pared).
func _claw_stops_at_walls(planar: Vector2) -> Vector2:
	var claw := claw_position()
	var limit := FieldSpec.HALF - CLAW_WALL_GAP
	if claw.x > limit:
		planar.x = minf(planar.x, 0.0)
	elif claw.x < -limit:
		planar.x = maxf(planar.x, 0.0)
	if claw.z > limit:
		planar.y = minf(planar.y, 0.0)
	elif claw.z < -limit:
		planar.y = maxf(planar.y, 0.0)
	planar = _chassis_stops_at_walls(planar)
	return _specimen_stops_at_bar(planar, claw)


## El chasis tampoco se empuja contra el muro: con la velocidad impuesta en cada paso,
## el robot acababa metido varios centímetros y la física lo expulsaba bajo el piso.
func _chassis_stops_at_walls(planar: Vector2) -> Vector2:
	var yaw := global_rotation.y
	var extent := CHASSIS_SIZE.x * 0.5 * (absf(cos(yaw)) + absf(sin(yaw)))
	var limit := FieldSpec.HALF - extent
	var p := global_position
	if p.x > limit:
		planar.x = minf(planar.x, 0.0)
	elif p.x < -limit:
		planar.x = maxf(planar.x, 0.0)
	if p.z > limit:
		planar.y = minf(planar.y, 0.0)
	elif p.z < -limit:
		planar.y = maxf(planar.y, 0.0)
	return planar


## Con un espécimen en la garra a la altura de las barras, el clip choca con la barra de su
## alianza: el robot se detiene con el clip tocándola (y entonces bajar el brazo lo cuelga).
func _specimen_stops_at_bar(planar: Vector2, claw: Vector3) -> Vector2:
	if held_sample == null or not held_sample.is_specimen:
		return planar
	if absf(claw.x) > FieldSpec.CHAMBER_WIDTH * 0.5:
		return planar
	if claw.y < FieldSpec.LOW_CHAMBER_TOP - 0.1 or claw.y > FieldSpec.HIGH_CHAMBER_TOP + 0.12:
		return planar
	var bar_z := FieldSpec.chamber_z(alliance)
	var outside := signf(bar_z)  # de qué lado de la barra llega el robot de esta alianza
	var gap := (claw.z - bar_z) * outside
	if gap > -0.03 and gap < BAR_STOP_GAP:
		planar.y = maxf(planar.y, 0.0) if outside > 0.0 else minf(planar.y, 0.0)
	return planar


func _physics_process(delta: float) -> void:
	if replica:
		_update_lift_nodes()
		hook.refresh_visual()
		return
	hook.update(delta)
	if hook.is_hanging():
		return
	var next_extension := clampf(
		extension + extension_input * stats.extension_speed * delta, 0.0, stats.extension_max
	)
	if not arm_hits_basket(global_transform, lift_height, next_extension) \
			or arm_hits_basket(global_transform, lift_height, extension):
		extension = next_extension
	var next_lift := clampf(lift_height + lift_input * stats.lift_speed * delta, 0.0, stats.lift_max_height)
	_raising = next_lift > lift_height
	# El elevador tampoco mete la garra en una canasta desde abajo o desde arriba.
	if not arm_hits_basket(global_transform, next_lift, extension) \
			or arm_hits_basket(global_transform, lift_height, extension):
		lift_height = next_lift
	_update_lift_nodes()
	var claw := claw_position()
	if held_sample:
		held_sample.global_transform = Transform3D(global_basis, claw)
		if held_sample.is_specimen:
			var level := crossed_chamber(_last_claw_y, claw)
			if not level.is_empty():
				var sample := held_sample
				held_sample = null
				_hang(sample, level)
	_last_claw_y = claw.y


func _update_lift_nodes() -> void:
	var local_claw := Vector3(0, CLAW_BASE_HEIGHT + lift_height, stats.claw_side * (stats.intake_reach + extension))
	visual.update_lift(local_claw)
	lift_tip.position = local_claw
	_intake_area.position = Vector3(0, 0.15, local_claw.z)


func claw_position() -> Vector3:
	return to_global(Vector3(0, CLAW_BASE_HEIGHT + lift_height, stats.claw_side * (stats.intake_reach + extension)))


## Recoge la muestra más cercana a la garra si el elevador está abajo, o el espécimen de la
## pared cuyo clip toca la garra.
## Se rompe una pieza en un choque: el robot sigue con menos rendimiento hasta el pit.
func break_part(socket: String, part_id: String) -> void:
	if broken_parts.has(socket):
		return
	broken_parts.append(socket)
	stats = stats.duplicate()  # los robots de la IA pueden compartir el mismo recurso
	RobotDamage.apply(stats, part_id)
	if is_inside_tree():
		_spark()


## Chispazo corto donde se rompió algo (partículas de CPU: funcionan también en la web).
func _spark() -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.amount = 28
	sparks.lifetime = 0.45
	sparks.explosiveness = 0.95
	sparks.direction = Vector3.UP
	sparks.spread = 80.0
	sparks.initial_velocity_min = 1.2
	sparks.initial_velocity_max = 2.6
	sparks.gravity = Vector3(0, -6.0, 0)
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.008
	mesh.height = 0.016
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.35)
	mesh.material = mat
	sparks.mesh = mesh
	sparks.position = Vector3(0, 0.15, 0)
	add_child(sparks)
	sparks.emitting = true
	get_tree().create_timer(1.0).timeout.connect(sparks.queue_free)


func try_intake() -> bool:
	if held_sample or not stats.has_claw:
		return false
	# Garra rota en un choque: a veces se le resbala la muestra al cerrar.
	if stats.grip < 1.0 and randf() > stats.grip:
		return false
	var on_wall := _wall_specimen_at_claw()
	if on_wall:
		on_wall.on_wall = false
		_grab(on_wall)
		return true
	if lift_height > 0.12:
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
		if not between_jaws(sample.global_position):
			continue
		var d := sample.global_position.distance_to(claw_position())
		if d < best_distance:
			best = sample
			best_distance = d
	if best == null:
		return false
	_grab(best)
	return true


## Si un punto del piso queda entre las mandíbulas de la garra (en el marco del robot).
func between_jaws(point: Vector3) -> bool:
	var local := global_transform.affine_inverse() * point
	var claw := to_local(claw_position())
	var half_side := maxf(stats.intake_size.x * 0.5 - JAW_MARGIN, 0.03)
	var half_depth := maxf(stats.intake_size.z * 0.5 - JAW_MARGIN, 0.025)
	return absf(local.x - claw.x) <= half_side and absf(local.z - claw.z) <= half_depth


func _grab(sample: GameSample) -> void:
	held_sample = sample
	sample.held = true
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	sample.freeze = true
	sample.set_carried(true)
	add_collision_exception_with(sample)


func _wall_specimen_at_claw() -> GameSample:
	var claw := claw_position()
	for node: Node in get_tree().get_nodes_in_group("samples"):
		var sample := node as GameSample
		if sample and sample.on_wall and sample.can_score_for(alliance):
			var offset := sample.global_position - claw
			if Vector2(offset.x, offset.z).length() < WALL_GRAB_REACH and absf(offset.y) < WALL_GRAB_HEIGHT:
				return sample
	return null


## La garra está sobre la línea del chamber de su alianza, a distancia de enganchar el clip.
func _over_chamber(claw_at: Vector3) -> bool:
	return absf(claw_at.x) < FieldSpec.CHAMBER_WIDTH * 0.5 - 0.03 \
		and absf(claw_at.z - FieldSpec.chamber_z(alliance)) <= HANG_REACH


## Ayuda para el HUD: qué falta para colgar o tomar un espécimen ("" si nada que decir).
func hint_key() -> String:
	if replica:
		return hint_override
	var hook_hint := hook.hint_key()
	if not hook_hint.is_empty():
		return hook_hint
	if held_sample and held_sample.is_specimen:
		return _hang_hint(claw_position())
	if held_sample == null:
		return _wall_hint(claw_position())
	return ""


func _hang_hint(claw: Vector3) -> String:
	var distance := absf(claw.z - FieldSpec.chamber_z(alliance))
	if distance > 0.3 or absf(claw.x) > FieldSpec.CHAMBER_WIDTH * 0.5:
		return ""
	var hint := "HINT_RAISE"
	if claw.y > FieldSpec.LOW_CHAMBER_TOP:
		hint = "HINT_APPROACH"
		if distance < HANG_REACH:
			hint = "HINT_LOWER_HIGH" if claw.y > FieldSpec.HIGH_CHAMBER_TOP else "HINT_LOWER_LOW"
	return hint


func _wall_hint(claw: Vector3) -> String:
	if _wall_specimen_at_claw():
		return "HINT_GRAB"
	for node: Node in get_tree().get_nodes_in_group("samples"):
		var sample := node as GameSample
		if sample and sample.on_wall and sample.can_score_for(alliance):
			var offset := sample.global_position - claw
			if Vector2(offset.x, offset.z).length() < 0.35:
				return "HINT_WALL_HEIGHT"
	return ""


## Empieza el match sujetando esta muestra o espécimen (precarga permitida por el manual).
func preload_sample(sample: GameSample) -> void:
	held_sample = sample
	sample.held = true
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	sample.freeze = true
	sample.set_carried(true)
	add_collision_exception_with(sample)
	sample.global_transform = Transform3D(global_basis, claw_position())


## Barra que el espécimen tocó al bajar la garra de `from_y` a `claw` ("" si ninguna):
## la garra está frente a la barra de su alianza y cruzó su altura de arriba hacia abajo.
func crossed_chamber(from_y: float, claw: Vector3) -> String:
	if claw.y >= from_y:
		return ""
	if absf(claw.x) > FieldSpec.CHAMBER_WIDTH * 0.5 - 0.03:
		return ""
	if absf(claw.z - FieldSpec.chamber_z(alliance)) > HANG_REACH:
		return ""
	for level: Array in [["high_chamber", FieldSpec.HIGH_CHAMBER_TOP], ["low_chamber", FieldSpec.LOW_CHAMBER_TOP]]:
		var top: float = level[1]
		if from_y > top and claw.y <= top:
			return level[0]
	return ""


func release() -> void:
	if held_sample == null:
		return
	var sample := held_sample
	held_sample = null
	sample.global_transform = Transform3D(global_basis, claw_position())
	sample.freeze = false
	sample.held = false
	sample.set_carried(false)
	sample.last_robot = self
	sample.linear_velocity = linear_velocity
	get_tree().create_timer(RELEASE_COLLISION_GRACE, true, true).timeout.connect(
		func() -> void:
			if is_instance_valid(sample) and is_instance_valid(self):
				remove_collision_exception_with(sample)
	)


## Cuelga el espécimen en la barra: la muestra queda abajo y el clip encima de la barra.
func _hang(sample: GameSample, level: String) -> void:
	var top := FieldSpec.HIGH_CHAMBER_TOP if level == "high_chamber" else FieldSpec.LOW_CHAMBER_TOP
	var claw := claw_position()
	sample.held = false
	sample.set_carried(false)
	sample.hung = true
	sample.scored = true
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	sample.global_transform = Transform3D(
		Basis.IDENTITY, Vector3(claw.x, top - FieldSpec.SAMPLE_SIZE.y * 0.5, FieldSpec.chamber_z(alliance))
	)
	last_hung = sample
	specimen_hung.emit(level)

