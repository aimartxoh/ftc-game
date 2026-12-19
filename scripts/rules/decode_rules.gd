class_name DecodeRules
extends RefCounted
## Reglas puras de CIFRA (temporada 2, basada en DECODE 2025-26): puntos, rampa del clasificador,
## patrón contra el MOTIF, base y puntos de ranking. Fuente: Competition Manual de DECODE,
## sección 10.5 (puntos y momento en que se evalúan) y 13.6 (umbrales de los RP).

## Puntos por acción (iguales en autónomo y manual salvo LEAVE, DEPOT y BASE).
const POINTS := {
	"leave": 3,
	"classified": 3,
	"overflow": 1,
	"depot": 1,
	"pattern": 2,
	"base_partial": 5,
	"base_full": 10,
	"base_both": 10,
}
## MOTIF que muestra el obelisco según su AprilTag.
const MOTIFS := {21: "GPP", 22: "PGP", 23: "PPG"}
const RAMP_CAPACITY := DecodeSpec.RAMP_CAPACITY
## Puntos de ranking: ganar 3, empatar 1, y uno por cada umbral (MOVEMENT, GOAL, PATTERN).
const WIN_RP := 3
const TIE_RP := 1
## Umbrales [MOVEMENT (LEAVE + BASE), GOAL (pelotas por el SQUARE), PATTERN (puntos de patrón)].
const THRESHOLDS := {
	Tournament.Level.REGIONAL: [16, 36, 18],
	Tournament.Level.NATIONAL: [21, 42, 22],  # como los Regional Championships
	Tournament.Level.WORLDS: [21, 67, 22],
}


## Colores de las 9 posiciones de la rampa para un MOTIF ("GPP" → GPPGPPGPP), desde la compuerta.
static func ramp_colors(motif: String) -> String:
	return motif.repeat(3)


static func motif_for_tag(tag: int) -> String:
	return MOTIFS.get(tag, "GPP")


## Lo que pasa con una pelota que sale del SQUARE: si cabe en la rampa queda CLASSIFIED;
## si ya hay 9, OVERFLOW (rueda por encima y sigue).
static func classify(ramp_count: int) -> String:
	return "classified" if ramp_count < RAMP_CAPACITY else "overflow"


## Puntos de patrón: 2 por cada pelota de la rampa cuyo color coincide con el MOTIF en su
## posición (0 = junto a la compuerta). `ramp` es un texto de "P" y "G".
static func pattern_matches(ramp: String, motif: String) -> int:
	var expected := ramp_colors(motif)
	var matches := 0
	for i in mini(ramp.length(), RAMP_CAPACITY):
		if ramp[i] == expected[i]:
			matches += 1
	return matches


static func pattern_points(ramp: String, motif: String) -> int:
	return pattern_matches(ramp, motif) * int(POINTS["pattern"])


## Estado de un robot en su base al final: "full" si todo su chasis está sobre la loseta de la
## base, "partial" si solo una parte, "" si nada.
static func base_state(pos: Vector3, alliance: FieldSpec.Alliance, half_size: float) -> String:
	if DecodeSpec.in_base(pos, alliance, half_size):
		return "full"
	if DecodeSpec.in_base(pos, alliance, -half_size):
		return "partial"
	return ""


## Eventos de base de una alianza con los estados de sus dos robots.
static func base_events(states: Array) -> Array[String]:
	var events: Array[String] = []
	var full := 0
	for state: String in states:
		if state == "full":
			events.append("base_full")
			full += 1
		elif state == "partial":
			events.append("base_partial")
	if full >= 2:
		events.append("base_both")
	return events


## Puntos de ranking de una alianza en un partido de clasificación. `stats`: "won" (1, 0, -1),
## "movement" (puntos de LEAVE + BASE), "through_square" (pelotas que pasaron por el SQUARE) y
## "pattern" (puntos de patrón de los dos periodos). Devuelve {"total", "movement", "goal", "pattern"}.
static func ranking_points(stats: Dictionary, level: Tournament.Level) -> Dictionary:
	var limits: Array = THRESHOLDS[level]
	var result := {
		"movement": int(stats.get("movement", 0)) >= int(limits[0]),
		"goal": int(stats.get("through_square", 0)) >= int(limits[1]),
		"pattern": int(stats.get("pattern", 0)) >= int(limits[2]),
	}
	var won := int(stats.get("won", 0))
	var total := WIN_RP if won > 0 else (TIE_RP if won == 0 else 0)
	for key: String in ["movement", "goal", "pattern"]:
		if result[key]:
			total += 1
	result["total"] = total
	return result
