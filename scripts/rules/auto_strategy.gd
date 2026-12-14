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


## Rutina propia de un equipo: {"zone", "alt", "cycles", "delay", "park"}.
## zone = "" (no busca muestras) o una de ZONES; alt = otra zona que también sabe hacer ("" si no).
static func routine_for(number: String, tier: int) -> Dictionary:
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
	return int(routine["cycles"]) * SAMPLE_POINTS + (PARK_POINTS if routine["park"] else 0)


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


## Ajusta `routine` para no estorbar en `busy` (zona o recorrido del otro robot) y devuelve qué
## hizo: "AUTO_SWITCH" (cambió a su otra zona), "AUTO_WAIT" (espera a que el otro termine y mete
## menos), "AUTO_HOLD" (toma la muestra pero la guarda hasta el manual) o "AUTO_PARK_ONLY".
static func adjust(routine: Dictionary, busy: Rect2, other_seconds: float, tier: int) -> String:
	var alt := String(routine["alt"])
	if not alt.is_empty() and not zone_rect(alt).intersects(busy):
		routine["zone"] = alt
		routine["alt"] = ""
		return "AUTO_SWITCH"
	var delay := clampf(other_seconds + 1.0, 0.0, MAX_DELAY)
	# Un ciclo (ir, tomar, subir, soltar) le toma ~7 s a un buen equipo y más a uno débil.
	var cycle_time := 7.0 + 3.0 * (TeamProfile.Tier.ELITE - tier)
	var fits := int((MatchClock.AUTO_SECONDS - delay) / cycle_time)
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


## Lo que hace el programa de bloques del jugador, sin correrlo: el rectángulo que recorre (vista
## de su alianza, con el tamaño del robot), puntos que espera y cuánto dura más o menos.
static func player_plan(program: Array, start: Vector2) -> Dictionary:
	var pos := start
	var yaw := 0.0
	var min_p := pos
	var max_p := pos
	var seconds := 0.0
	var lift := 0
	var points := 0
	for block: Dictionary in program:
		var value := float(block.get("value", 0.0))
		var heading := Vector2(-sin(yaw), -cos(yaw))
		var side := Vector2(cos(yaw), -sin(yaw))
		match String(block.get("op", "")):
			"forward":
				pos += heading * value / 100.0
				seconds += value / 100.0 / 0.5
			"backward":
				pos -= heading * value / 100.0
				seconds += value / 100.0 / 0.5
			"strafe_left":
				pos -= side * value / 100.0
				seconds += value / 100.0 / 0.5
			"strafe_right":
				pos += side * value / 100.0
				seconds += value / 100.0 / 0.5
			"turn_left":
				yaw += deg_to_rad(value)
				seconds += 0.8
			"turn_right":
				yaw -= deg_to_rad(value)
				seconds += 0.8
			"lift":
				lift = int(value)
				seconds += 1.5
			"lower_arm":
				if lift in [3, 4]:
					points += 10 if lift == 3 else 6
				seconds += 0.6
			"release":
				points += [0, 4, 8][lift] if lift <= 2 else 0
				seconds += 0.5
			"wait":
				seconds += value
			_:
				seconds += 0.5
		min_p = Vector2(minf(min_p.x, pos.x), minf(min_p.y, pos.y))
		max_p = Vector2(maxf(max_p.x, pos.x), maxf(max_p.y, pos.y))
	var area := Rect2(min_p, max_p - min_p).grow(PATH_MARGIN)
	var observation := FieldSpec.observation_zone_center(FieldSpec.Alliance.RED)
	if pos.distance_to(Vector2(observation.x, observation.z)) < 0.5:
		points += PARK_POINTS
	return {"area": area, "points": points, "seconds": minf(seconds, MatchClock.AUTO_SECONDS)}


## Plan del compañero frente al programa del jugador. Devuelve {"conflict", "partner_points",
## "player_points", "recommend": "mine"/"theirs"}.
static func versus_player(routine: Dictionary, plan: Dictionary) -> Dictionary:
	var crosses := int(routine["cycles"]) > 0 and zone_rect(routine["zone"]).intersects(plan["area"])
	var partner_points := expected_points(routine)
	var player_points := int(plan["points"])
	return {
		"conflict": crosses, "partner_points": partner_points, "player_points": player_points,
		"recommend": "theirs" if partner_points > player_points + PARK_POINTS else "mine",
	}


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
