class_name HumanPlayer
extends RefCounted
## Los human players (uno por alianza) de la zona de observación. Lo usan el match y el campo
## de práctica del autónomo, así una muestra se vuelve clip igual en los dos.
## - Una muestra de su color con el centro dentro del cuadrado de su zona de observación, suelta
##   y en el suelo, se vuelve espécimen a los FieldSpec.SPECIMEN_CLIP_SECONDS (2 s, pedido del
##   usuario); si sale del cuadrado antes, la cuenta vuelve a empezar.
## - Si toca el muro del fondo de la zona, se vuelve espécimen al instante.
## - El espécimen se cuelga en la pared del fondo (5 lugares); si la garra lo choca a más de
##   KNOCK_SPEED, se cae (y vuelve a la pared tras otros 2 s en la zona).

const KNOCK_SPEED := 0.5

var samples: Array[GameSample] = []
var robots: Array[Robot] = []
var alliances: Array[FieldSpec.Alliance] = [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]
## Segundos que lleva cada muestra dentro del cuadrado de su alianza.
var _time_in_zone: Dictionary[GameSample, float] = {}


func update(delta: float) -> void:
	for alliance: FieldSpec.Alliance in alliances:
		var color := FieldSpec.sample_color_for(alliance)
		var ready: Array[GameSample] = []
		for sample: GameSample in samples:
			if not is_instance_valid(sample) or sample.color != color:
				continue
			if sample.held or sample.scored or sample.on_wall or sample.hung:
				_time_in_zone.erase(sample)
				continue
			var pos := sample.global_position
			# Un espécimen que la garra tiró de la pared no vuelve al instante (sí tras 2 s en la zona).
			if not sample.is_specimen and FieldSpec.touches_observation_wall(pos, alliance):
				ready.append(sample)
			elif FieldSpec.in_observation_zone(pos, alliance):
				_time_in_zone[sample] = _time_in_zone.get(sample, 0.0) + delta
				if _time_in_zone[sample] >= FieldSpec.SPECIMEN_CLIP_SECONDS:
					ready.append(sample)
			else:
				_time_in_zone.erase(sample)
		for sample: GameSample in ready:
			var slot := _free_wall_slot(alliance)
			if slot < 0:
				break
			_time_in_zone.erase(sample)
			sample.make_specimen()
			hang_on_wall(sample, alliance, slot)
	_knock_wall_specimens()


## Cuánto lleva una muestra dentro del cuadrado (para el HUD y las pruebas).
func time_in_zone(sample: GameSample) -> float:
	return _time_in_zone.get(sample, 0.0)


func hang_on_wall(sample: GameSample, alliance: FieldSpec.Alliance, slot: int) -> void:
	sample.on_wall = true
	# Estático: al moverlo a la pared no empuja nada por el camino (un cinemático sí lo haría).
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	sample.freeze = true
	sample.linear_velocity = Vector3.ZERO
	sample.global_transform = Transform3D(Basis.IDENTITY, FieldSpec.wall_specimen_slot(alliance, slot))


func _free_wall_slot(alliance: FieldSpec.Alliance) -> int:
	for slot in FieldSpec.WALL_SPECIMEN_SLOTS:
		var spot := FieldSpec.wall_specimen_slot(alliance, slot)
		var taken := false
		for sample: GameSample in samples:
			if is_instance_valid(sample) and sample.on_wall and sample.global_position.distance_to(spot) < 0.05:
				taken = true
				break
		if not taken:
			return slot
	return -1


## Si la garra choca un espécimen de la pared a más de KNOCK_SPEED, el espécimen se cae.
func _knock_wall_specimens() -> void:
	for sample: GameSample in samples:
		if not is_instance_valid(sample) or not sample.on_wall:
			continue
		for each: Robot in robots:
			var speed := Vector2(each.linear_velocity.x, each.linear_velocity.z).length()
			if speed > KNOCK_SPEED and each.claw_position().distance_to(sample.global_position) < 0.06:
				sample.on_wall = false
				sample.freeze = false
				sample.linear_velocity = each.linear_velocity * 0.6
				break
