class_name AllianceScore
extends RefCounted
## Marcador de una alianza con los valores de INTO THE DEEP
## (resumen oficial de una página, rev. 1.0, y Competition Manual tabla 10-4).

const POINTS := {
	"net_zone": 2,
	"low_basket": 4,
	"high_basket": 8,
	"low_chamber": 6,
	"high_chamber": 10,
	"park": 3,
	"ascent_1": 3,
	"ascent_2": 15,
	"ascent_3": 30,
}
const MINOR_FOUL := 5
const MAJOR_FOUL := 15

var auto_points := 0
var teleop_points := 0
## Puntos que esta alianza recibe por faltas del rival.
var foul_points := 0
var counts: Dictionary[String, int] = {}


func add(event: String, in_auto: bool) -> int:
	assert(POINTS.has(event), "Evento de puntuación desconocido: %s" % event)
	var value: int = POINTS.get(event, 0)
	counts[event] = counts.get(event, 0) + 1
	if in_auto:
		auto_points += value
	else:
		teleop_points += value
	return value


## Revisión del fin de periodo: lo que se había contado y ya no está (un espécimen que se cayó).
func remove(event: String, in_auto: bool) -> int:
	var value: int = POINTS.get(event, 0)
	if counts.get(event, 0) <= 0:
		return 0
	counts[event] = counts[event] - 1
	if in_auto:
		auto_points -= value
	else:
		teleop_points -= value
	return value


func add_opponent_fouls(minor: int, major: int) -> void:
	foul_points += minor * MINOR_FOUL + major * MAJOR_FOUL


func total() -> int:
	return auto_points + teleop_points + foul_points


## Puntos ganados en el campo, sin las faltas del rival (los que se ven durante el partido).
func match_points() -> int:
	return auto_points + teleop_points


## Puntos del final (estacionarse y ascender).
func endgame_points() -> int:
	var points := 0
	for event: String in ["park", "ascent_1", "ascent_2", "ascent_3"]:
		points += counts.get(event, 0) * int(POINTS[event])
	return points
