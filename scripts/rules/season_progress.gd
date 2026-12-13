class_name SeasonProgress
extends RefCounted
## Avance de una temporada: 3 regionales → nacional → mundial.
## - Regional: clasifica a nacional quien queda entre los 4 primeros o gana un premio con pase.
##   Al clasificar ya no se juegan los regionales que faltan.
## - Nacional: los 4 primeros van al mundial.
## - Al terminar (o al quedar fuera) empieza la temporada siguiente.
## Lógica pura, sin nodos: se guarda en user:// con ConfigFile.

enum Stage { REGIONAL, NATIONAL, WORLDS, DONE }

## Temporadas en orden. Nombres de juego ficticios; la referencia real va solo en documentación y créditos.
## "playable": false = el campo de esa temporada todavía no está construido en el juego.
const SEASONS := [
	{"title": "SEASON_1_TITLE", "game": "ABISAL", "playable": true},
	{"title": "SEASON_2_TITLE", "game": "CIFRA", "playable": false},
]
const REGIONALS := 3
const ADVANCE_RANK := 4
## APROX (balance del juego, no del manual): equipos por evento y puntuación de alianza
## de los rivales simulados, como [media, desviación]. Sube en cada nivel.
const TEAMS := {Stage.REGIONAL: 24, Stage.NATIONAL: 32, Stage.WORLDS: 48}
const RIVAL_SCORE := {Stage.REGIONAL: [70.0, 30.0], Stage.NATIONAL: [100.0, 30.0], Stage.WORLDS: [135.0, 30.0]}
## Premio Autónomo (ficticio): en un regional da pase a nacional si la alianza
## hace al menos estos puntos en el autónomo.
const AUTO_AWARD_POINTS := 25
const SAVE_PATH := "user://season.cfg"

var season := 0
var stage := Stage.REGIONAL
## Regional que toca (0, 1 o 2).
var regional := 0
## Resultados de esta temporada: {event, score, auto, rank, teams, award, advanced}.
var results: Array = []
## La temporada acabó por clasificar al mundial y jugarlo (true) o por quedar fuera (false).
var finished_worlds := false


func season_info() -> Dictionary:
	return SEASONS[mini(season, SEASONS.size() - 1)]


func is_playable() -> bool:
	return season < SEASONS.size() and bool(season_info()["playable"]) and stage != Stage.DONE


## Clave de texto del evento actual y su número (regional 1, 2 o 3).
func event_key() -> String:
	match stage:
		Stage.REGIONAL:
			return "EVENT_REGIONAL"
		Stage.NATIONAL:
			return "EVENT_NATIONAL"
		Stage.WORLDS:
			return "EVENT_WORLDS"
		_:
			return "EVENT_NONE"


func event_label(translate: Callable) -> String:
	var text: String = translate.call(event_key())
	return text % (regional + 1) if stage == Stage.REGIONAL else text


## Lugar de nuestra alianza entre los equipos del evento. Simplificación: un solo match
## decide el lugar comparando nuestra puntuación con la de rivales simulados (semilla fija por evento).
func simulate_rank(our_score: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([season, stage, regional])
	var spec: Array = RIVAL_SCORE[stage]
	var rank := 1
	for i in int(TEAMS[stage]) - 1:
		if rng.randfn(spec[0], spec[1]) > our_score:
			rank += 1
	return rank


## Registra el match del evento actual y avanza. Devuelve el resultado guardado.
func record(score: int, auto_points: int) -> Dictionary:
	var rank := simulate_rank(score)
	var award := stage == Stage.REGIONAL and auto_points >= AUTO_AWARD_POINTS
	var result := {
		"event": event_key(), "regional": regional + 1, "score": score, "auto": auto_points,
		"rank": rank, "teams": TEAMS[stage], "award": award, "advanced": false,
	}
	match stage:
		Stage.REGIONAL:
			if rank <= ADVANCE_RANK or award:
				result["advanced"] = true
				stage = Stage.NATIONAL
			else:
				regional += 1
				if regional >= REGIONALS:
					stage = Stage.DONE
		Stage.NATIONAL:
			result["advanced"] = rank <= ADVANCE_RANK
			stage = Stage.WORLDS if result["advanced"] else Stage.DONE
		Stage.WORLDS:
			finished_worlds = true
			stage = Stage.DONE
	results.append(result)
	return result


func next_season() -> void:
	season += 1
	stage = Stage.REGIONAL
	regional = 0
	results = []
	finished_worlds = false


func save(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value("season", "season", season)
	config.set_value("season", "stage", stage)
	config.set_value("season", "regional", regional)
	config.set_value("season", "results", results)
	config.set_value("season", "finished_worlds", finished_worlds)
	return config.save(path)


static func load_or_new(path := SAVE_PATH) -> SeasonProgress:
	var progress := SeasonProgress.new()
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return progress
	progress.season = int(config.get_value("season", "season", 0))
	progress.stage = int(config.get_value("season", "stage", Stage.REGIONAL)) as Stage
	progress.regional = int(config.get_value("season", "regional", 0))
	progress.results = config.get_value("season", "results", [])
	progress.finished_worlds = bool(config.get_value("season", "finished_worlds", false))
	return progress
