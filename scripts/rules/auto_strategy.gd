class_name AutoStrategy
extends RefCounted
## Rutinas de autónomo de los equipos de la IA y el acuerdo entre compañeros de alianza.
##
## Cada equipo tiene su propia rutina (sale de su número y su nivel, así se repite de un partido
## a otro como en un torneo real): en qué zona del campo busca muestras, cuántas mete en la
## canasta alta, si espera unos segundos al empezar y si se estaciona al final del autónomo.
## Antes de cada partido los dos equipos de una alianza comparan rutinas; si se cruzan en la
## misma zona, el que anota menos se ajusta (cambia de zona, espera o solo se estaciona). Con el
## jugador, el compañero propone quién corre su autónomo y el jugador decide.
##
## Coordenadas en la vista de la alianza (la roja tal cual; la azul con FieldSpec.mirror).

## Zonas donde se buscan muestras, Rect2(x, z, ancho, largo) en la vista de la alianza.
## near_yellow: marcas amarillas junto a la salida; far_yellow: marcas amarillas junto a la
## canasta; own_color: marcas del color de la alianza; submersible: el centro del campo.
const ZONES := {
	"near_yellow": Rect2(-1.25, 0.75, 0.85, 1.1),
	"far_yellow": Rect2(0.4, -1.85, 0.85, 1.1),
	"own_color": Rect2(0.75, 0.45, 1.1, 0.8),
	"submersible": Rect2(-0.38, -0.58, 0.76, 1.16),
}
const ZONE_ORDER := ["near_yellow", "far_yellow", "own_color", "submersible"]
## Puntos por muestra en la canasta alta y por estacionarse (manual de INTO THE DEEP).
const SAMPLE_POINTS := 8
const PARK_POINTS := 3
## El robot ocupa unos 45 cm: el recorrido del jugador "ocupa" esto alrededor de su camino.
const PATH_MARGIN := 0.3
## Si el compañero cede pero puede esperar a que el jugador termine, espera hasta este tope.
const MAX_DELAY := 18.0
## Velocidad media del robot del jugador en su programa (m/s, con arranques y frenados).
const PLAYER_SPEED := 0.6
## Dos centros a menos de esto = los robots se tocan (cada chasis mide ~45 cm).
const ROBOT_GAP := 0.5
## Los tiempos de los recorridos son aproximados: también cuenta pasar por el mismo lugar con
## esta diferencia de segundos.
const TIME_SLACK := 2.0


## Rutina propia de un equipo: {"zone", "alt", "cycles", "delay", "park"}.
## zone = "" (no busca muestras) o una de ZONES; alt = otra zona que también sabe hacer ("" si no).
static func routine_for(number: String, tier: int, skill := 1.0, robot_build := {}) -> Dictionary:
	var routine := _base_routine(number, tier)
	if robot_build.is_empty():
		return routine
	# Su autónomo depende de lo bien que lo programaron (`skill`) y de su robot.
	var stats := PartsCatalog.stats_for(robot_build)
	routine["each"] = SAMPLE_POINTS if stats.lift_max_height >= FieldSpec.HIGH_BASKET_LIP + 0.05 else 4
	if stats.extension_max <= 0.0:
		for key: String in ["zone", "alt"]:
			if routine[key] == "submersible":
				routine[key] = "near_yellow" if key == "zone" else ""
	if int(routine["cycles"]) > 0:
		routine["cycles"] = clampi(roundi(float(routine["cycles"]) * skill), 0, 5)
		if int(routine["cycles"]) == 0:
			routine["zone"] = ""
	if not stats.has_claw:
		routine["cycles"] = 0
		routine["zone"] = ""
	return routine


static func _base_routine(number: String, tier: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("auto-" + number)
	var routine := {"zone": "", "alt": "", "cycles": 0, "delay": 0.0, "park": true}
	match tier:
		TeamProfile.Tier.WEAK:
			var roll := rng.randf()
			if roll < 0.25:
				routine["park"] = false  # no tiene autónomo: se queda quieto
			elif roll > 0.65:
				routine["zone"] = ["near_yellow", "own_color"][rng.randi() % 2]
				routine["cycles"] = 1
				routine["delay"] = float(rng.randi_range(0, 4))
				routine["park"] = rng.randf() < 0.5
		TeamProfile.Tier.MID:
			routine["zone"] = _pick(rng, [["near_yellow", 0.35], ["own_color", 0.3], ["far_yellow", 0.2],
				["submersible", 0.15]])
			routine["cycles"] = rng.randi_range(1, 2)
			routine["delay"] = [0.0, 0.0, 3.0][rng.randi() % 3]
			routine["park"] = rng.randf() < 0.5
			if rng.randf() < 0.4:
				routine["alt"] = _other_zone(rng, routine["zone"])
		TeamProfile.Tier.GOOD:
			routine["zone"] = _pick(rng, [["near_yellow", 0.3], ["far_yellow", 0.25], ["own_color", 0.2],
				["submersible", 0.25]])
			routine["cycles"] = rng.randi_range(2, 3)
			routine["park"] = rng.randf() < 0.6
			if rng.randf() < 0.75:
				routine["alt"] = _other_zone(rng, routine["zone"])
		_:
			routine["zone"] = _pick(rng, [["near_yellow", 0.3], ["far_yellow", 0.35], ["submersible", 0.35]])
			routine["cycles"] = rng.randi_range(3, 4)
			routine["park"] = rng.randf() < 0.8
			routine["alt"] = _other_zone(rng, routine["zone"])
	return routine


## La rutina de este partido: casi siempre la de siempre; a veces el equipo prueba su otra
## versión, y la espera inicial varía un poco (cada partido se siente distinto).
static func for_match(routine: Dictionary, match_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var out := routine.duplicate()
	if not String(out["alt"]).is_empty() and rng.randf() < 0.25:
		out["zone"] = routine["alt"]
		out["alt"] = routine["zone"]
	if int(out["cycles"]) > 0:
		out["delay"] = maxf(0.0, float(out["delay"]) + rng.randf_range(-0.5, 1.0))
	return out


static func expected_points(routine: Dictionary) -> int:
	return int(routine["cycles"]) * int(routine.get("each", SAMPLE_POINTS)) + (PARK_POINTS if routine["park"] else 0)


static func zone_rect(zone: String) -> Rect2:
	return ZONES.get(zone, Rect2())


## Dos equipos de la IA de la misma alianza: si van a la misma zona, el que anota menos se
## ajusta. Devuelve {"conflict": bool, "yields": 0/1 (quién cede), "change": texto clave}.
static func settle_pair(routines: Array, tiers: Array) -> Dictionary:
	var a: Dictionary = routines[0]
	var b: Dictionary = routines[1]
	if int(a["cycles"]) == 0 or int(b["cycles"]) == 0 or a["zone"] != b["zone"]:
		return {"conflict": false}
	var yields := 1 if expected_points(a) >= expected_points(b) else 0
	var change := adjust(routines[yields], zone_rect(routines[1 - yields]["zone"]), 10.0, int(tiers[yields]))
	return {"conflict": true, "yields": yields, "change": change}


## Ajusta `routine` para no estorbar en `busy` (zona del otro robot de la IA) y devuelve qué
## hizo: "AUTO_SWITCH" (cambió a su otra zona), "AUTO_WAIT" (espera a que el otro termine y mete
## menos), "AUTO_HOLD" (toma la muestra pero la guarda hasta el manual) o "AUTO_PARK_ONLY".
static func adjust(routine: Dictionary, busy: Rect2, other_seconds: float, tier: int) -> String:
	var alt := String(routine["alt"])
	if not alt.is_empty() and not zone_rect(alt).intersects(busy):
		routine["zone"] = alt
		routine["alt"] = ""
		return "AUTO_SWITCH"
	var delay := clampf(other_seconds + 1.0, 0.0, MAX_DELAY)
	var fits := int((MatchClock.AUTO_SECONDS - delay) / cycle_seconds(tier))
	if fits >= 1 and tier >= TeamProfile.Tier.MID:
		routine["delay"] = delay
		routine["cycles"] = mini(int(routine["cycles"]), fits)
		return "AUTO_WAIT"
	if tier >= TeamProfile.Tier.MID:
		routine["hold"] = true
		routine["cycles"] = 1
		return "AUTO_HOLD"
	routine["cycles"] = 0
	routine["park"] = true
	return "AUTO_PARK_ONLY"


## Un ciclo (ir, tomar, subir, soltar) le toma ~7 s a un equipo élite y más a uno débil.
static func cycle_seconds(tier: int) -> float:
	return 7.0 + 3.0 * (TeamProfile.Tier.ELITE - tier)


## Lo que hace el programa de bloques del jugador, sin correrlo: su recorrido en el tiempo
## (`track`: Vector3(x, z, segundo) en la vista de su alianza), puntos que espera, muestras,
## especímenes y clips, si termina estacionado y cuánto dura más o menos.
static func player_plan(program: Array, start: Vector2, max_lift := 0.9) -> Dictionary:
	var pos := start
	var yaw := 0.0
	var t := 0.0
	# Altura de la garra (como el robot real: CLAW_BASE_HEIGHT + elevador). Se cuelga un espécimen
	# cuando la garra baja cruzando el tope de una barra; se anota una muestra al soltarla arriba
	# del borde de una canasta. Así cuentan también los bloques «Subir/Bajar brazo (cm)».
	var lift := 0.0
	var carrying := "specimen"  # empieza con el espécimen precargado
	var info := {"points": 0, "samples": 0, "specimens": 0, "clips": 0, "parks": false, "measured": false}
	var track: Array[Vector3] = [Vector3(pos.x, pos.y, 0.0)]
	# Bloques unidos con «a la vez» (AutoProgram.groups): el paso dura lo que el más largo y los
	# movimientos se suman (avanzar + desplazar = diagonal).
	for group: Array in AutoProgram.groups(program):
		var step_time := 0.0
		var step_move := Vector2.ZERO
		var step_yaw := yaw
		for index: int in group:
			var block: Dictionary = program[index]
			var value := float(block.get("value", 0.0))
			var move := _block_move(block, step_yaw)
			var block_time := 0.0
			var before := Robot.CLAW_BASE_HEIGHT + lift
			match String(block.get("op", "")):
				"turn_left":
					yaw += deg_to_rad(value)
					block_time = 0.8
				"turn_right":
					yaw -= deg_to_rad(value)
					block_time = 0.8
				"lift":
					lift = minf(AutoProgram.LIFT_TARGETS[clampi(int(value), 0, AutoProgram.LIFT_TARGETS.size() - 1)], max_lift)
					block_time = 1.5
				"raise_arm":
					lift = minf(lift + value / 100.0, max_lift)
					block_time = 0.6
				"lower_arm":
					lift = maxf(lift - value / 100.0, 0.0)
					block_time = 0.6
				"intake", "intake_color":
					if carrying.is_empty():
						var wall := absf(lift - AutoProgram.LIFT_TARGETS[5]) < 0.07
						carrying = "specimen" if wall else "sample"
						if wall:
							info["clips"] += 1
					block_time = 0.6
				"release":
					var claw := Robot.CLAW_BASE_HEIGHT + lift
					if carrying == "sample" and claw > FieldSpec.LOW_BASKET_LIP:
						var high := claw > FieldSpec.HIGH_BASKET_LIP
						info["points"] += 8 if high else 4
						info["samples"] += 1
					carrying = ""
					block_time = 0.5
				"wait":
					block_time = value
				"ascend":
					block_time = 3.0
				"forward", "backward", "strafe_left", "strafe_right":
					block_time = move.length() / PLAYER_SPEED
				_:
					block_time = 0.5
			var after := Robot.CLAW_BASE_HEIGHT + lift
			if carrying == "specimen" and after < before:
				for bar: Array in [[FieldSpec.HIGH_CHAMBER_TOP, 10], [FieldSpec.LOW_CHAMBER_TOP, 6]]:
					if before > float(bar[0]) and after <= float(bar[0]):
						info["points"] += int(bar[1])
						info["specimens"] += 1
						carrying = ""
						break
			step_move += move
			step_time = maxf(step_time, block_time)
		var moving_time := step_move.length() / PLAYER_SPEED
		var still_time := maxf(step_time - moving_time, 0.0)
		if step_move != Vector2.ZERO:
			var steps := maxi(1, ceili(step_move.length() / 0.15))
			for k in steps:
				pos += step_move / steps
				t += moving_time / steps
				track.append(Vector3(pos.x, pos.y, t))
			t += still_time
		else:
			t += step_time
			track.append(Vector3(pos.x, pos.y, t))
	var observation := FieldSpec.observation_zone_center(FieldSpec.Alliance.RED)
	if pos.distance_to(Vector2(observation.x, observation.z)) < 0.5:
		info["points"] += PARK_POINTS
		info["parks"] = true
	info["track"] = track
	info["seconds"] = minf(t, MatchClock.AUTO_SECONDS)
	info["area"] = _track_area(track)
	return info


static func _block_move(block: Dictionary, yaw: float) -> Vector2:
	var meters := float(block.get("value", 0.0)) / 100.0
	var heading := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(cos(yaw), -sin(yaw))
	match String(block.get("op", "")):
		"forward":
			return heading * meters
		"backward":
			return -heading * meters
		"strafe_left":
			return -side * meters
		"strafe_right":
			return side * meters
	return Vector2.ZERO


## Recorrido aproximado de un robot de la IA con su rutina: sale de `start`, espera, va a su zona
## por una muestra, la lleva a la canasta alta (rodeando el sumergible), repite y se estaciona.
static func partner_track(routine: Dictionary, start: Vector2, tier: int) -> Array[Vector3]:
	var speed := 1.4 * float(TeamProfile.AI[tier]["speed"]) * 0.75
	var track: Array[Vector3] = [Vector3(start.x, start.y, 0.0)]
	var t := float(routine.get("delay", 0.0))
	var pos := start
	track.append(Vector3(pos.x, pos.y, t))
	var zone := String(routine.get("zone", ""))
	var cycles := int(routine.get("cycles", 0)) if not zone.is_empty() else 0
	var basket_stand := Vector2(FieldSpec.HALF - 0.27, -FieldSpec.HALF + 0.55)
	for cycle in cycles:
		var target := zone_rect(zone).get_center()
		t = _go(track, pos, target, t, speed)
		pos = target
		t += 1.5  # tomar la muestra
		track.append(Vector3(pos.x, pos.y, t))
		if routine.get("hold", false):
			break
		t = _go(track, pos, basket_stand, t, speed)
		pos = basket_stand
		t += 3.0  # subir, soltar y bajar
		track.append(Vector3(pos.x, pos.y, t))
		if t > MatchClock.AUTO_SECONDS:
			break
	if routine.get("park", false):
		var observation := FieldSpec.observation_zone_center(FieldSpec.Alliance.RED)
		_go(track, pos, Vector2(observation.x, observation.z), t, speed)
	return track


## Dónde y cuándo se estorban dos recorridos (cada robot ocupa ~45 cm; los tiempos son
## aproximados, así que también cuenta pasar por el mismo lugar con pocos segundos de
## diferencia, y un robot ya detenido sigue ocupando su lugar el resto del autónomo).
## Devuelve {} si no se estorban o {"t": segundo, "where": Vector2}.
static func find_conflict(a: Array[Vector3], b: Array[Vector3]) -> Dictionary:
	var step := 0.25
	var times := int(MatchClock.AUTO_SECONDS / step) + 1
	var pa: Array[Vector2] = []
	var pb: Array[Vector2] = []
	for k in times:
		pa.append(_at(a, k * step))
		pb.append(_at(b, k * step))
	var window := int(TIME_SLACK / step)
	for i in times:
		for j in range(maxi(0, i - window), mini(times, i + window + 1)):
			if pa[i].distance_to(pb[j]) < ROBOT_GAP:
				return {"t": maxi(i, j) * step, "where": (pa[i] + pb[j]) * 0.5}
	return {}


## El compañero frente al programa del jugador: si se estorban (dónde y cuándo) y los puntos de
## cada autónomo para decidir. "recommend": "mine" o "theirs".
static func versus_player(routine: Dictionary, partner_start: Vector2, tier: int, plan: Dictionary) -> Dictionary:
	var hit := find_conflict(plan["track"], partner_track(routine, partner_start, tier))
	var partner_points := expected_points(routine)
	var player_points := int(plan["points"])
	var theirs_better := partner_points > player_points + PARK_POINTS
	return {
		"conflict": not hit.is_empty(), "hit": hit, "partner_points": partner_points,
		"player_points": player_points, "recommend": "theirs" if not hit.is_empty() and theirs_better else "mine",
	}


## Mejor rutina del compañero que no estorba al jugador: prueba quedarse igual, no estacionarse,
## su otra zona, esperar a que el jugador termine, tomar una y guardarla, o quedarse quieto.
## Cambia `routine` y devuelve la clave de lo que hizo ("AUTO_KEEP" si no hizo falta nada).
static func fit_around(routine: Dictionary, partner_start: Vector2, tier: int, plan: Dictionary) -> String:
	var options: Array = [["AUTO_KEEP", {}], ["AUTO_NO_PARK", {"park": false}]]
	var alt := String(routine.get("alt", ""))
	if not alt.is_empty():
		options.append(["AUTO_SWITCH", {"zone": alt, "alt": ""}])
		options.append(["AUTO_SWITCH_NO_PARK", {"zone": alt, "alt": "", "park": false}])
	var delay := clampf(float(plan["seconds"]) + 1.0, 0.0, MAX_DELAY)
	var fits := int((MatchClock.AUTO_SECONDS - delay) / cycle_seconds(tier))
	if fits >= 1 and int(routine["cycles"]) > 0:
		var cycles := mini(int(routine["cycles"]), fits)
		options.append(["AUTO_WAIT", {"delay": delay, "cycles": cycles}])
		options.append(["AUTO_WAIT_NO_PARK", {"delay": delay, "cycles": cycles, "park": false}])
	if int(routine["cycles"]) > 0:
		options.append(["AUTO_HOLD", {"hold": true, "cycles": 1, "park": false}])
	var best_key := "AUTO_STAY"
	var best: Dictionary = routine.merged({"cycles": 0, "park": false, "hold": false}, true)
	var best_points := -1
	for option: Array in options:
		var candidate: Dictionary = routine.merged(option[1], true)
		if not find_conflict(plan["track"], partner_track(candidate, partner_start, tier)).is_empty():
			continue
		var points := expected_points(candidate) - (4 if candidate.get("hold", false) else 0)
		if points > best_points:
			best_points = points
			best_key = option[0]
			best = candidate
	routine.merge(best, true)
	return best_key


## Nombre del lugar del campo más cercano a `where` (vista de la alianza), para explicar dónde
## se estorban.
static func place_key(where: Vector2) -> String:
	var observation := FieldSpec.observation_zone_center(FieldSpec.Alliance.RED)
	var places := {
		"PLACE_OBSERVATION": Vector2(observation.x, observation.z),
		"PLACE_BASKET": Vector2(FieldSpec.HALF - 0.4, -FieldSpec.HALF + 0.5),
		"PLACE_CHAMBER": Vector2(0.0, FieldSpec.SUBMERSIBLE_ZONE.y * 0.5 + 0.25),
		"PLACE_SUBMERSIBLE": Vector2.ZERO,
		"PLACE_START": Vector2(0.0, FieldSpec.HALF - 0.3),
		"PLACE_OWN_MARKS": zone_rect("own_color").get_center(),
		"PLACE_NEAR_YELLOW": zone_rect("near_yellow").get_center(),
		"PLACE_FAR_YELLOW": zone_rect("far_yellow").get_center(),
	}
	var best := "PLACE_FIELD"
	var best_d := 0.7
	for key: String in places:
		var d := where.distance_to(places[key])
		if d < best_d:
			best_d = d
			best = key
	return best


static func _go(track: Array[Vector3], from: Vector2, to: Vector2, t: float, speed: float) -> float:
	var via := RobotAI.route(Vector3(from.x, 0, from.y), Vector3(to.x, 0, to.y))
	var points: Array[Vector2] = [from]
	if Vector2(via.x, via.z) != to:
		points.append(Vector2(via.x, via.z))
	points.append(to)
	for k in range(1, points.size()):
		var a: Vector2 = points[k - 1]
		var b: Vector2 = points[k]
		var steps := maxi(1, ceili(a.distance_to(b) / 0.15))
		for s in steps:
			var p := a.lerp(b, float(s + 1) / steps)
			t += a.distance_to(b) / steps / speed
			track.append(Vector3(p.x, p.y, t))
	return t


## Posición en el segundo `t` (interpolada; antes del primer punto o después del último se queda).
static func _at(track: Array[Vector3], t: float) -> Vector2:
	if t <= track[0].z:
		return Vector2(track[0].x, track[0].y)
	for k in range(1, track.size()):
		if track[k].z >= t:
			var a := track[k - 1]
			var b := track[k]
			var w := 0.0 if b.z - a.z < 0.001 else (t - a.z) / (b.z - a.z)
			return Vector2(lerpf(a.x, b.x, w), lerpf(a.y, b.y, w))
	return Vector2(track[-1].x, track[-1].y)


static func _track_area(track: Array[Vector3]) -> Rect2:
	var area := Rect2(Vector2(track[0].x, track[0].y), Vector2.ZERO)
	for p: Vector3 in track:
		area = area.expand(Vector2(p.x, p.y))
	return area.grow(PATH_MARGIN)


## Texto corto (ya traducido) de una rutina, para la junta de estrategia.
static func describe(routine: Dictionary) -> String:
	if int(routine["cycles"]) == 0:
		return TranslationServer.translate("AUTO_DESC_PARK" if routine["park"] else "AUTO_DESC_NONE")
	var text := TranslationServer.translate("AUTO_DESC_SAMPLES") % [
		int(routine["cycles"]), TranslationServer.translate("ZONE_" + String(routine["zone"]).to_upper())]
	if float(routine["delay"]) >= 1.0:
		text = TranslationServer.translate("AUTO_DESC_DELAY") % int(round(float(routine["delay"]))) + text
	if routine.get("hold", false):
		text += TranslationServer.translate("AUTO_DESC_HOLD")
	elif routine["park"]:
		text += TranslationServer.translate("AUTO_DESC_AND_PARK")
	return text


static func _pick(rng: RandomNumberGenerator, options: Array) -> String:
	var roll := rng.randf()
	for option: Array in options:
		roll -= float(option[1])
		if roll <= 0.0:
			return option[0]
	return options[-1][0]


static func _other_zone(rng: RandomNumberGenerator, zone: String) -> String:
	var others := ZONE_ORDER.filter(func(z: String) -> bool: return z != zone)
	return others[rng.randi() % others.size()]
