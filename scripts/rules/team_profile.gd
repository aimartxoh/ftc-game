class_name TeamProfile
extends RefCounted
## Un equipo de un torneo: su nivel, cómo juega y sus estadísticas del evento.
## Los niveles se calibraron con tablas reales de INTO THE DEEP en ftc-events.firstinspires.org
## (2024-25): en regionales de México el autónomo promedio va de 0 a ~28 y los máximos de
## alianza de 60 a 200; en el Mundial (división Franklin) el autónomo va de ~25 a 90 y los
## máximos de 180 a 480. Valores de balance APROX: no son datos de un equipo real.
## Nombres y números ficticios.

enum Tier { WEAK, MID, GOOD, ELITE }

const TIER_KEYS := ["TIER_WEAK", "TIER_MID", "TIER_GOOD", "TIER_ELITE"]
## Puntos de partido que aporta un equipo sin contar el final (autónomo + manual), [media, desv.].
## Ajustado el 2026-12-14 a lo que la IA anota de verdad en el campo con sus robots armados con
## piezas (tests/tools/ai_bench.gd, 4 partidos por nivel, alianzas de 2: débil ~30, media ~44,
## buena ~112, élite ~193 con el final), para que la tabla y los partidos que juega el jugador
## cuenten la misma historia. Referencia real (INTO THE DEEP): regionales, alianzas débiles 20-40
## y fuertes 100-200; el mejor equipo del mundo ~150 de OPR.
const CONTRIBUTION := {
	Tier.WEAK: [12.0, 5.0], Tier.MID: [19.0, 8.0], Tier.GOOD: [43.0, 12.0], Tier.ELITE: [71.0, 15.0],
}
## De lo anterior, cuánto es del autónomo, [media, desv.].
const AUTO := {Tier.WEAK: [2.0, 2.0], Tier.MID: [4.5, 3.0], Tier.GOOD: [9.5, 4.0], Tier.ELITE: [11.0, 5.0]}
## Plan del final por nivel: [plan, probabilidad de elegirlo].
const ENDGAME_PLANS := {
	Tier.WEAK: [["none", 0.25], ["park", 0.55], ["ascent_1", 0.2]],
	Tier.MID: [["park", 0.45], ["ascent_1", 0.3], ["ascent_2", 0.25]],
	Tier.GOOD: [["park", 0.15], ["ascent_1", 0.15], ["ascent_2", 0.4], ["ascent_3", 0.3]],
	Tier.ELITE: [["ascent_2", 0.3], ["ascent_3", 0.7]],
}
const ENDGAME_POINTS := {"none": 0, "park": 3, "ascent_1": 3, "ascent_2": 15, "ascent_3": 30}
## Probabilidad de que su final salga bien (si falla, no suma nada).
const ENDGAME_SUCCESS := {Tier.WEAK: 0.6, Tier.MID: 0.75, Tier.GOOD: 0.85, Tier.ELITE: 0.95}
## Faltas menores por match en promedio (las de un equipo dan 5 puntos a la otra alianza).
const FOULS_PER_MATCH := {Tier.WEAK: 0.9, Tier.MID: 0.6, Tier.GOOD: 0.4, Tier.ELITE: 0.25}
## Cómo maneja la IA en el campo real según su nivel (ver RobotAI.configure).
const AI := {
	Tier.WEAK: {"speed": 0.55, "pause": 3.0, "grab_miss": 0.35, "auto_cycles": 0},
	Tier.MID: {"speed": 0.62, "pause": 2.4, "grab_miss": 0.28, "auto_cycles": 1},
	Tier.GOOD: {"speed": 0.9, "pause": 0.5, "grab_miss": 0.08, "auto_cycles": 2},
	Tier.ELITE: {"speed": 1.12, "pause": 0.1, "grab_miss": 0.02, "auto_cycles": 4},
}
## Cada equipo es la suma de tres cosas que no siempre van juntas (como en FTC: hay robots
## buenísimos con drivers novatos y equipos de robot sencillo con un autónomo excelente):
## - su robot, armado con piezas del mismo catálogo que el jugador (ROBOTS: plantillas por nivel;
##   uno de cada 4 equipos trae un robot del nivel de al lado);
## - la habilidad de sus drivers (`driver`, 0.55 a 1.25: velocidad, pausas y fallos al recoger);
## - la calidad de su autónomo (`auto_skill`, 0.1 a 1.7: cuántas muestras mete en el autónomo).
## En FTC el autónomo pesa ~25-30 % de lo que aporta un buen equipo (p. ej. OPR 126 = 36 de
## autónomo + 101 del manual, temporada INTO THE DEEP; un OPR de ~150 ya era el 4 % mejor de
## ~7,600 equipos), y la mayoría de los equipos nuevos casi no anota en el autónomo.
const ROBOTS := {
	Tier.WEAK: [
		{"drive": "drive_traction", "front_lift": "lift_3", "front_claw": "claw_basic"},
		{"drive": "drive_traction", "front_lift": "lift_3", "front_claw": "claw_basic", "back_hook": "hook_l1",
			"left": "bumper", "right": "bumper"},
		{"drive": "drive_mecanum", "electronics": "expansion_hub", "front_lift": "lift_3", "front_claw": "claw_basic"},
	],
	Tier.MID: [
		{"drive": "drive_mecanum", "electronics": "expansion_hub", "front_lift": "lift_3", "front_slide": "slide_15",
			"front_claw": "claw_basic", "back_hook": "hook_l1"},
		{"drive": "drive_mecanum", "electronics": "expansion_hub", "front_lift": "lift_4", "front_claw": "claw_basic",
			"back_hook": "hook_l2"},
		{"drive": "drive_traction", "electronics": "expansion_hub", "front_lift": "lift_4", "front_slide": "slide_30",
			"front_claw": "claw_wrist", "back_hook": "hook_l2", "bottom": "odometry_2wheel"},
	],
	Tier.GOOD: [
		{"drive": "drive_mecanum", "gearbox": "gear_speed", "electronics": "expansion_hub", "front_lift": "lift_4",
			"front_slide": "slide_30", "front_claw": "claw_wrist", "back_hook": "hook_l2", "bottom": "odometry_2wheel"},
		PartsCatalog.COMPETITIVE_BUILD,
		{"drive": "drive_omni_x", "electronics": "expansion_hub", "front_lift": "lift_4", "front_slide": "slide_30",
			"front_claw": "claw_sensor", "back_hook": "hook_l3", "bottom": "odometry_pods", "top": "camera"},
	],
	Tier.ELITE: [
		{"drive": "drive_mecanum_pro", "gearbox": "gear_brushless", "electronics": "expansion_hub",
			"bottom": "odometry_pods", "top": "camera_apriltag", "front_lift": "lift_4_fast", "front_slide": "slide_30",
			"front_claw": "claw_sensor", "back_hook": "hook_l3", "battery": "battery_hd"},
		{"drive": "drive_mecanum", "gearbox": "gear_speed", "electronics": "expansion_hub", "bottom": "odometry_pods",
			"front_lift": "lift_4_fast", "front_slide": "slide_30", "front_claw": "claw_sensor", "back_hook": "hook_l3"},
	],
}
## Habilidad media de los drivers y del autónomo por nivel [media, desv.].
const DRIVER := {Tier.WEAK: [0.68, 0.07], Tier.MID: [0.92, 0.08], Tier.GOOD: [1.0, 0.08], Tier.ELITE: [1.18, 0.05]}
const AUTO_SKILL := {Tier.WEAK: [0.5, 0.35], Tier.MID: [0.8, 0.35], Tier.GOOD: [1.0, 0.3], Tier.ELITE: [1.2, 0.25]}
## Nivel de ascenso más alto que deja cada gancho (sin gancho: estacionarse).
const HOOK_LEVEL := {"": 0, "hook_l1": 1, "hook_l2": 2, "hook_l3": 3, "hook_l3_fast": 3}

## Dificultad elegida por el jugador: cambia qué tan rápido juega la IA en el campo, cuánto
## anotan los equipos en los partidos simulados y qué tan fuertes salen los equipos de cada evento.
## shift = probabilidad de que un equipo salga un nivel arriba (+) o abajo (-) de lo que le tocaba.
const DIFFICULTY := [
	{"key": "DIFF_EASY", "speed": 0.85, "pause": 1.6, "miss": 1.5, "points": 0.8, "shift": -0.35},
	{"key": "DIFF_NORMAL", "speed": 1.0, "pause": 1.0, "miss": 1.0, "points": 1.0, "shift": 0.0},
	{"key": "DIFF_HARD", "speed": 1.12, "pause": 0.55, "miss": 0.6, "points": 1.15, "shift": 0.35},
]
const NAME_START := [
	"Robo", "Mecha", "Tecno", "Volt", "Ciber", "Titan", "Quantum", "Circuit", "Gear", "Nova",
	"Hydra", "Axon", "Pixel", "Turbo", "Byte", "Astro", "Kodiak", "Fénix", "Jaguar", "Halcón",
]
const NAME_END := [
	"Bots", "Lobos", "Titanes", "Knights", "Raptors", "Engranes", "Águilas", "Sharks", "Coyotes",
	"Builders", "Makers", "Dragons", "Pumas", "Linces", "Comets", "Sparks", "Rangers", "Krakens",
]

## Números de equipo del juego: FIRST ya asignó números hasta los 33,000 y tantos (temporada
## 2025-26, ftcscout.org); del 60000 al 99999 no hay equipos reales y no los habrá en años.
const NUMBER_MIN := 60000
const NUMBER_MAX := 99999

## Dificultad actual (la pone GameState desde la temporada guardada).
static var difficulty := 1

var number := ""
var name := ""
var tier := Tier.MID
var is_player := false
var contribution := 38.0
var auto_mean := 9.0
var endgame := "park"
var endgame_success := 0.75
var foul_rate := 0.6
## Qué tan bien le iría con los jueces (portafolio, entrevista): 0 a 1.
var judged := 0.5
## Si defiende a veces (se mete en el camino de los rivales): 0 a ~0.06 por decisión.
var aggression := 0.0
## Su robot (piezas por lugar, como el del jugador), sus drivers y su autónomo (ver ROBOTS).
var build := {}
var driver := 1.0
var auto_skill := 1.0
## País que representa en el Mundial (código ISO de 2 letras, bandera en assets/flags); "" fuera.
var country := ""

# Estadísticas de clasificación (sin los partidos de suplente).
var plays := 0
var wins := 0
var losses := 0
var ties := 0
var ranking_points := 0
var auto_sum := 0.0
var ascent_sum := 0.0
## Puntos de partido de su alianza sin faltas (para el desempate y para elegir alianzas).
var points_sum := 0.0
var high_score := 0


## Equipo al azar para un evento: `weights` = probabilidad de cada nivel (WEAK..ELITE).
static func generate(rng: RandomNumberGenerator, team_number: String, weights: Array) -> TeamProfile:
	var team := TeamProfile.new()
	team.number = team_number
	team.name = "%s %s" % [NAME_START[rng.randi() % NAME_START.size()], NAME_END[rng.randi() % NAME_END.size()]]
	var roll := rng.randf()
	team.tier = Tier.ELITE
	for i in weights.size():
		roll -= float(weights[i])
		if roll <= 0.0:
			team.tier = i as Tier
			break
	var shift := float(DIFFICULTY[difficulty]["shift"])
	if rng.randf() < absf(shift):
		team.tier = clampi(team.tier + int(signf(shift)), Tier.WEAK, Tier.ELITE) as Tier
	team.build = robot_for(team.tier, rng)
	team.driver = clampf(rng.randfn(DRIVER[team.tier][0], DRIVER[team.tier][1]), 0.55, 1.25)
	team.auto_skill = clampf(rng.randfn(AUTO_SKILL[team.tier][0], AUTO_SKILL[team.tier][1]), 0.1, 1.7)
	# Lo que aporta en un partido simulado sale de su robot y de sus drivers (con el promedio de su
	# nivel calibrado en el campo), y el autónomo de su calidad de autónomo.
	var c: Array = CONTRIBUTION[team.tier]
	var relative := robot_power(team.build) / typical_power(team.tier) * team.driver / float(DRIVER[team.tier][0])
	team.contribution = maxf(4.0, float(c[0]) * relative * rng.randfn(1.0, 0.08))
	var a: Array = AUTO[team.tier]
	team.auto_mean = clampf(float(a[0]) * team.auto_skill / float(AUTO_SKILL[team.tier][0]) * relative,
		0.0, team.contribution * 0.6)
	team.endgame = _cap_plan(_pick_plan(rng, ENDGAME_PLANS[team.tier]), team.build)
	team.endgame_success = clampf(ENDGAME_SUCCESS[team.tier] + rng.randf_range(-0.1, 0.1), 0.2, 1.0)
	team.foul_rate = FOULS_PER_MATCH[team.tier] * rng.randf_range(0.5, 1.6)
	team.judged = clampf(rng.randfn(0.35 + 0.15 * team.tier, 0.18), 0.0, 1.0)
	team.aggression = 0.04 if rng.randf() < 0.15 else 0.0
	return team


## Robot de un equipo de su nivel; uno de cada 4 trae el de un nivel de al lado.
static func robot_for(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var pick_tier := level
	if rng.randf() < 0.25:
		pick_tier = clampi(level + (1 if rng.randf() < 0.5 else -1), Tier.WEAK, Tier.ELITE)
	var options: Array = ROBOTS[pick_tier]
	return (options[rng.randi() % options.size()] as Dictionary).duplicate()


## Qué tan capaz es un robot (1.0 = el robot competitivo): velocidad, si alcanza la canasta alta
## o solo la baja, alcance de la corredera, tamaño de la garra y si se mueve de lado.
static func robot_power(robot_build: Dictionary) -> float:
	var stats := PartsCatalog.stats_for(robot_build)
	if not stats.has_claw:
		return 0.2
	var basket := 1.0 if stats.lift_max_height >= FieldSpec.HIGH_BASKET_LIP + 0.05 else 0.5
	var power := basket * (stats.max_speed / 1.4) * (1.0 if stats.can_strafe else 0.85)
	power *= 1.0 + 0.25 * stats.extension_max + 0.4 * (stats.intake_size.x - 0.26)
	power *= 0.85 + 0.15 * stats.lift_speed
	return power


## Promedio de robot_power de las plantillas de un nivel (para escalar lo que aporta).
static func typical_power(level: int) -> float:
	var total := 0.0
	for robot_build: Dictionary in ROBOTS[level]:
		total += robot_power(robot_build)
	return total / float((ROBOTS[level] as Array).size())


## Partido simulado del jugador (botón «Simular partido»): su equipo rinde como un equipo
## con su robot y drivers promedio del nivel al que más se parece ese robot. El final es el
## mejor que deja su gancho (o estacionarse).
func fit_to_robot(robot_build: Dictionary) -> void:
	build = robot_build.duplicate()
	var power := robot_power(build)
	var best := Tier.WEAK
	for level: int in [Tier.MID, Tier.GOOD, Tier.ELITE]:
		if absf(power - typical_power(level)) < absf(power - typical_power(best)):
			best = level as Tier
	tier = best
	driver = float(DRIVER[tier][0])
	auto_skill = float(AUTO_SKILL[tier][0])
	var relative := power / typical_power(tier)
	contribution = maxf(4.0, float(CONTRIBUTION[tier][0]) * relative)
	auto_mean = clampf(float(AUTO[tier][0]) * relative, 0.0, contribution * 0.6)
	endgame = _cap_plan("ascent_3", build)
	endgame_success = ENDGAME_SUCCESS[tier]
	foul_rate = FOULS_PER_MATCH[tier]


## Su plan del final no puede pasar de lo que deja su gancho.
static func _cap_plan(plan: String, robot_build: Dictionary) -> String:
	if not plan.begins_with("ascent"):
		return plan
	var top := int(HOOK_LEVEL.get(String(robot_build.get("back_hook", robot_build.get("front_hook", ""))), 0))
	if top == 0:
		return "park"
	return "ascent_%d" % mini(int(plan.right(1)), top)


static func _pick_plan(rng: RandomNumberGenerator, plans: Array) -> String:
	var roll := rng.randf()
	for plan: Array in plans:
		roll -= float(plan[1])
		if roll <= 0.0:
			return plan[0]
	return plans[-1][0]


## Lo que hace este equipo en un partido simulado: {"points", "auto", "ascent", "fouls"}.
func simulate(rng: RandomNumberGenerator) -> Dictionary:
	var spread: float = CONTRIBUTION[tier][1]
	var points := maxf(0.0, rng.randfn(contribution, spread)) * float(DIFFICULTY[difficulty]["points"])
	var auto_points := clampf(rng.randfn(auto_mean, AUTO[tier][1]), 0.0, points)
	var ascent := 0
	if rng.randf() < endgame_success:
		ascent = int(ENDGAME_POINTS[endgame])
	var fouls := 0
	var expected := foul_rate
	while expected > 0.0:
		if rng.randf() < minf(expected, 1.0):
			fouls += 1
		expected -= 1.0
	return {"points": int(round(points)) + ascent, "auto": int(round(auto_points)), "ascent": ascent, "fouls": fouls}


## Promedios para la tabla y para elegir alianza.
func average(sum_value: float) -> float:
	return sum_value / plays if plays > 0 else 0.0


func ranking_score() -> float:
	return float(ranking_points) / plays if plays > 0 else 0.0


func record_match(alliance_points: int, alliance_auto: int, alliance_ascent: int, final_score: int, won: int) -> void:
	plays += 1
	points_sum += alliance_points
	auto_sum += alliance_auto
	ascent_sum += alliance_ascent
	high_score = maxi(high_score, final_score)
	if won > 0:
		wins += 1
		ranking_points += 2
	elif won == 0:
		ties += 1
		ranking_points += 1
	else:
		losses += 1


## Lo que necesita RobotAI para manejar como este equipo en el campo.
func ai_params() -> Dictionary:
	if build.is_empty():
		_fill_old_save()
	# Cómo manejan sus drivers: de lo peor (débil) a lo mejor (élite) según `driver`.
	var t := clampf((driver - 0.55) / 0.7, 0.0, 1.0)
	var params := {
		"speed": lerpf(AI[Tier.WEAK]["speed"], AI[Tier.ELITE]["speed"], t),
		"pause": lerpf(AI[Tier.WEAK]["pause"], AI[Tier.ELITE]["pause"], t),
		"grab_miss": lerpf(AI[Tier.WEAK]["grab_miss"], AI[Tier.ELITE]["grab_miss"], t),
	}
	var level: Dictionary = DIFFICULTY[difficulty]
	params["speed"] = float(params["speed"]) * float(level["speed"])
	params["pause"] = float(params["pause"]) * float(level["pause"])
	params["grab_miss"] = minf(float(params["grab_miss"]) * float(level["miss"]), 0.6)
	params["endgame"] = endgame
	params["endgame_success"] = endgame_success
	params["aggression"] = aggression
	params["tier"] = tier
	params["build"] = build.duplicate()
	params["driver"] = driver
	params["auto_skill"] = auto_skill
	params["auto"] = AutoStrategy.routine_for(number, tier, auto_skill, build)
	return params


## Partidas guardadas antes del 2026-12-14 no traían robot ni habilidades: salen de su número.
func _fill_old_save() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("robot-" + number)
	build = robot_for(tier, rng)
	driver = float(DRIVER[tier][0])
	auto_skill = float(AUTO_SKILL[tier][0])
	endgame = _cap_plan(endgame, build)


func to_dict() -> Dictionary:
	var data := {}
	for key: String in [
		"number", "name", "tier", "is_player", "contribution", "auto_mean", "endgame", "endgame_success",
		"foul_rate", "judged", "aggression", "build", "driver", "auto_skill", "plays", "wins", "losses", "ties",
		"ranking_points", "country",
		"auto_sum", "ascent_sum", "points_sum", "high_score",
	]:
		data[key] = get(key)
	return data


static func from_dict(data: Dictionary) -> TeamProfile:
	var team := TeamProfile.new()
	for key: String in data:
		team.set(key, data[key])
	if team.build.is_empty() and not team.is_player:
		team._fill_old_save()
	return team


## Robot de un equipo de la IA que no trae uno guardado (equipos de práctica): sale de su número.
static func visual_parts(tier_value: int, team_number: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("robot-" + team_number)
	return robot_for(clampi(tier_value, Tier.WEAK, Tier.ELITE), rng)
