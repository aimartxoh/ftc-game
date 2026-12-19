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
## Lo que tarda el human player (pedido del usuario, 2026-12-18: que se le vea): a los PICK_AT s
## tiene la muestra en las manos, a los CLIP_AT le pone el clip y de PLACE_FROM a PLACE_TO la
## cuelga en la pared (el "cristal" de la zona de observación).
const PICK_AT := 0.45
const CLIP_AT := 0.95
const PLACE_FROM := 1.2
const PLACE_TO := 1.55
## Un espécimen que se cayó de la pared ya trae su clip: el human player lo levanta y lo vuelve a
## colgar casi de inmediato (pedido del usuario, 2026-12-18), en cuanto queda quieto en su zona.
const REHANG_REST := 0.25
const REHANG_SPEED := 1.8

var samples: Array[GameSample] = []
var robots: Array[Robot] = []
var alliances: Array[FieldSpec.Alliance] = [FieldSpec.Alliance.RED, FieldSpec.Alliance.BLUE]
## Human player que se ve en el pabellón (alianza -> Person); sin él (campo de práctica) la
## muestra hace el mismo recorrido sin persona.
var people := {}
## Clip en curso por alianza: {"sample", "slot", "t", "from"}. Uno a la vez, como una persona.
var jobs := {}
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
			if sample.is_specimen and FieldSpec.in_observation_zone(pos, alliance):
				# Se cayó de la pared: en cuanto queda quieto, el human player lo vuelve a colgar.
				var resting := sample.linear_velocity.length() < 0.05
				_time_in_zone[sample] = (_time_in_zone.get(sample, 0.0) + delta) if resting else 0.0
				if _time_in_zone[sample] >= REHANG_REST:
					ready.append(sample)
			elif not sample.is_specimen and FieldSpec.touches_observation_wall(pos, alliance):
				ready.append(sample)
			elif FieldSpec.in_observation_zone(pos, alliance):
				_time_in_zone[sample] = _time_in_zone.get(sample, 0.0) + delta
				if _time_in_zone[sample] >= FieldSpec.SPECIMEN_CLIP_SECONDS:
					ready.append(sample)
			else:
				_time_in_zone.erase(sample)
		for sample: GameSample in ready:
			if jobs.has(alliance):
				break  # está ocupado con otro clip
			var slot := _free_wall_slot(alliance)
			if slot < 0:
				break
			_time_in_zone.erase(sample)
			_start_job(sample, alliance, slot)
		_work(alliance, delta)
	_knock_wall_specimens()


## El human player toma la muestra: ya no la puede tomar un robot ni choca con nada.
func _start_job(sample: GameSample, alliance: FieldSpec.Alliance, slot: int) -> void:
	sample.held = true
	sample.set_carried(true)
	sample.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	sample.freeze = true
	jobs[alliance] = {"sample": sample, "slot": slot, "t": 0.0, "from": sample.global_position,
		"speed": REHANG_SPEED if sample.is_specimen else 1.0}
	var person: Person = people.get(alliance)
	if person and is_instance_valid(person):
		person.start_work(1.5 * float(jobs[alliance]["speed"]))


func _work(alliance: FieldSpec.Alliance, delta: float) -> void:
	if not jobs.has(alliance):
		return
	var job: Dictionary = jobs[alliance]
	var sample: GameSample = job["sample"]
	if not is_instance_valid(sample):
		jobs.erase(alliance)
		return
	job["t"] = float(job["t"]) + delta * float(job.get("speed", 1.0))
	var t: float = job["t"]
	var wall := FieldSpec.wall_specimen_slot(alliance, int(job["slot"]))
	var hands := _hands(alliance, wall)
	var at: Vector3 = job["from"]
	if t >= PLACE_FROM:
		at = hands.lerp(wall, clampf((t - PLACE_FROM) / (PLACE_TO - PLACE_FROM), 0.0, 1.0))
	elif t >= PICK_AT:
		at = (job["from"] as Vector3).lerp(hands, clampf((t - PICK_AT) / 0.15, 0.0, 1.0))
	if t >= CLIP_AT and not sample.is_specimen:
		sample.make_specimen()
	sample.global_transform = Transform3D(Basis.IDENTITY, at)
	if t >= PLACE_TO:
		jobs.erase(alliance)
		sample.held = false
		if not sample.is_specimen:
			sample.make_specimen()
		hang_on_wall(sample, alliance, int(job["slot"]))
		var person: Person = people.get(alliance)
		if person and is_instance_valid(person):
			person.end_work()


func _hands(alliance: FieldSpec.Alliance, wall: Vector3) -> Vector3:
	var person: Person = people.get(alliance)
	if person and is_instance_valid(person) and person.is_inside_tree():
		return person.hands_world()
	# Sin persona: arriba del muro, del lado de afuera.
	return wall + Vector3(0, 0.25, 0.2 * signf(wall.z))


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
		for job: Dictionary in jobs.values():
			if int(job["slot"]) == slot and FieldSpec.wall_specimen_slot(alliance, slot).distance_to(spot) < 0.01:
				taken = true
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
