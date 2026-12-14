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
## Ajustado el 2026-12-14 a lo que la IA anota de verdad en el campo (tests/tools/ai_bench.gd,
## alianzas de 2: débil ~45, media ~70, buena ~125, élite ~190 con el final), para que la tabla
## y los partidos que juega el jugador cuenten la misma historia.
const CONTRIBUTION := {
	Tier.WEAK: [20.0, 8.0], Tier.MID: [32.0, 10.0], Tier.GOOD: [55.0, 13.0], Tier.ELITE: [80.0, 16.0],
}
## De lo anterior, cuánto es del autónomo, [media, desv.].
const AUTO := {Tier.WEAK: [3.0, 3.0], Tier.MID: [7.0, 4.0], Tier.GOOD: [12.0, 5.0], Tier.ELITE: [16.0, 6.0]}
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
	var c: Array = CONTRIBUTION[team.tier]
	team.contribution = maxf(4.0, rng.randfn(c[0], c[1] * 0.5))
	var a: Array = AUTO[team.tier]
	team.auto_mean = clampf(rng.randfn(a[0], a[1] * 0.5), 0.0, team.contribution * 0.6)
	team.endgame = _pick_plan(rng, ENDGAME_PLANS[team.tier])
	team.endgame_success = clampf(ENDGAME_SUCCESS[team.tier] + rng.randf_range(-0.1, 0.1), 0.2, 1.0)
	team.foul_rate = FOULS_PER_MATCH[team.tier] * rng.randf_range(0.5, 1.6)
	team.judged = clampf(rng.randfn(0.35 + 0.15 * team.tier, 0.18), 0.0, 1.0)
	team.aggression = 0.04 if rng.randf() < 0.15 else 0.0
	return team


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
	var params: Dictionary = AI[tier].duplicate()
	var level: Dictionary = DIFFICULTY[difficulty]
	params["speed"] = float(params["speed"]) * float(level["speed"])
	params["pause"] = float(params["pause"]) * float(level["pause"])
	params["grab_miss"] = minf(float(params["grab_miss"]) * float(level["miss"]), 0.6)
	params["endgame"] = endgame
	params["endgame_success"] = endgame_success
	params["aggression"] = aggression
	params["tier"] = tier
	params["auto"] = AutoStrategy.routine_for(number, tier)
	return params


func to_dict() -> Dictionary:
	var data := {}
	for key: String in [
		"number", "name", "tier", "is_player", "contribution", "auto_mean", "endgame", "endgame_success",
		"foul_rate", "judged", "aggression", "plays", "wins", "losses", "ties", "ranking_points",
		"auto_sum", "ascent_sum", "points_sum", "high_score",
	]:
		data[key] = get(key)
	return data


static func from_dict(data: Dictionary) -> TeamProfile:
	var team := TeamProfile.new()
	for key: String in data:
		team.set(key, data[key])
	return team


## Piezas visibles del robot de un equipo de la IA según su nivel (solo cambia cómo se ve; su
## desempeño sale del perfil). Así cada equipo trae un robot distinto, como en un torneo real.
static func visual_parts(tier_value: int, team_number: String) -> Dictionary:
	var pick := absi(team_number.hash())
	var options := [
		[{"drive": "drive_traction", "front_claw": "claw_basic"},
			{"drive": "drive_traction", "front_claw": "claw_wrist", "left": "bumper", "right": "bumper"}],
		[{"drive": "drive_mecanum", "front_claw": "claw_wrist", "back_hook": "hook_l2"},
			{"drive": "drive_mecanum", "front_claw": "claw_basic", "top": "camera", "back_hook": "hook_l1"}],
		[{"drive": "drive_mecanum", "gearbox": "gear_speed", "electronics": "expansion_hub", "bottom": "odometry_pods",
			"front_claw": "claw_wrist", "back_hook": "hook_l3"},
			{"drive": "drive_omni_x", "electronics": "expansion_hub", "bottom": "odometry_2wheel",
			"front_claw": "claw_sensor", "back_hook": "hook_l2", "left": "bumper_alu", "right": "bumper_alu"}],
		[{"drive": "drive_mecanum_pro", "gearbox": "gear_brushless", "electronics": "expansion_hub",
			"bottom": "odometry_pods", "top": "camera_apriltag", "front_claw": "claw_roller", "back_hook": "hook_l3_fast",
			"battery": "battery_hd"},
			{"drive": "drive_swerve", "electronics": "expansion_hub", "bottom": "odometry_pods", "top": "camera_apriltag",
			"front_claw": "claw_diff", "back_hook": "hook_l3", "frame": "frame_light"}],
	]
	var level: Array = options[clampi(tier_value, 0, options.size() - 1)]
	return (level[pick % level.size()] as Dictionary).duplicate()
