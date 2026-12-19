class_name SeasonProgress
extends RefCounted
## Avance de una temporada (pedido del usuario, 2026-12-13):
## - Hasta 3 regionales de unos 24 equipos (5 partidos de clasificación, tabla, 6 alianzas,
##   playoffs, premios). Pasan a nacional la alianza campeona y la subcampeona (los premios dan
##   dinero, no pase; pedido del usuario, 2026-12-18). Quien ya pasó puede jugar el regional siguiente de práctica
##   (no cambia nada) o no presentarse e ir directo al nacional.
## - Nacional de unos 24 equipos: lo mismo; pasan las 2 alianzas finalistas.
## - Mundial de 256 equipos (jugamos una división de 64): solo gana la alianza campeona.
## - Al terminar (o al quedar fuera) empieza la temporada siguiente.
## El programa del autónomo se guarda con la temporada y se puede ajustar antes de cada partido.
## Lógica pura, sin nodos: se guarda en user:// con ConfigFile.

enum Stage { REGIONAL, NATIONAL, WORLDS, DONE }

## Temporadas en orden. Nombres de juego ficticios; la referencia real va solo en documentación y créditos.
## "playable": false = el campo de esa temporada todavía no está construido en el juego.
const SEASONS := [
	{"title": "SEASON_1_TITLE", "game": "ABISAL", "playable": true},
	{"title": "SEASON_2_TITLE", "game": "CIFRA", "playable": false},
]
const REGIONALS := 3
const SAVE_PATH := "user://season.cfg"
const LEVEL := {
	Stage.REGIONAL: Tournament.Level.REGIONAL, Stage.NATIONAL: Tournament.Level.NATIONAL,
	Stage.WORLDS: Tournament.Level.WORLDS,
}

var season := 0
var stage := Stage.REGIONAL
## Regional que toca (0, 1 o 2).
var regional := 0
## Ya ganó el pase a nacional en un regional.
var qualified := false
## El regional actual es de práctica (ya clasificado: el resultado no cambia nada).
var practice := false
## Tras clasificar con regionales por delante: elegir entre practicar o ir al nacional.
var choice_pending := false
## Evento en curso (null = no ha empezado).
var tournament: Tournament = null
## Resúmenes de los eventos de esta temporada.
var results: Array = []
var finished_worlds := false
var world_champion := false
## Programa del autónomo (se guarda; cada partido se puede ajustar).
var program: Array = []
var team_number := "90417"
var team_name := "Engranes del Valle"
## El jugador ya registró su equipo (nombre y número) en la primera pantalla.
var team_registered := false
## País del equipo del jugador (bandera en el Mundial).
var team_country := "mx"
## Dificultad que eligió el jugador (TeamProfile.DIFFICULTY): 0 fácil, 1 normal, 2 difícil.
var difficulty := 1
## Sonido del juego (Configuración): encendido o apagado y volumen general (0 a 1).
## Lo que hizo el programa en la última práctica de 30 s (taller de programación): puntos,
## especímenes, muestras, si se estacionó y su recorrido. La junta de estrategia lo usa en vez de
## la estimación cuando el programa y el robot son los mismos (ver `measured_plan`).
var practice_result := {}
## Eventos cuyo letrero de campeones ya se mostró (clave de evento), para no repetirlo.
var celebrated_events: Array = []
## Programa del autónomo de cada temporada que no se está jugando ({"0": [...], "1": [...]}).
var saved_programs := {}
var sound_on := true
var volume := 0.8
## Dinero, piezas e inventario del robot (taller de ingeniería).
var garage := RobotGarage.new()


func season_info() -> Dictionary:
	return SEASONS[mini(season, SEASONS.size() - 1)]


func is_playable() -> bool:
	return season < SEASONS.size() and bool(season_info()["playable"]) and stage != Stage.DONE


## Identificador del evento actual (para saber si ya se pasó por el taller antes de este evento).
func event_id() -> String:
	return "%d-%d-%d-%s" % [season, stage, regional, practice]


## Clave de texto del evento actual.
func event_key() -> String:
	match stage:
		Stage.REGIONAL:
			return "EVENT_REGIONAL_PRACTICE" if practice else "EVENT_REGIONAL"
		Stage.NATIONAL:
			return "EVENT_NATIONAL"
		Stage.WORLDS:
			return "EVENT_WORLDS"
		_:
			return "EVENT_NONE"


func event_label(translate: Callable) -> String:
	var text: String = translate.call(event_key())
	return text % (regional + 1) if stage == Stage.REGIONAL else text


## Torneo del evento actual (lo crea la primera vez con una semilla fija por evento).
func current_tournament() -> Tournament:
	if tournament == null and is_playable() and not choice_pending:
		var me := TeamProfile.new()
		me.number = team_number
		me.name = team_name
		me.is_player = true
		me.judged = 0.55
		me.country = team_country if LEVEL[stage] == Tournament.Level.WORLDS else ""
		tournament = Tournament.create(LEVEL[stage], hash([season, stage, regional, practice]), me)
	return tournament


## El evento terminó: guarda el resumen y decide qué sigue. Devuelve el resumen.
func finish_event() -> Dictionary:
	var t := tournament
	var summary := {
		"event": event_key(), "regional": regional + 1, "rank": t.rank_of(t.player), "teams": t.teams.size(),
		"finish": t.player_finish(), "awards": t.player_awards(), "advanced": t.player_advanced(),
		"practice": practice, "alliance": t.player_alliance(),
	}
	summary["prize"] = RobotGarage.prize_for(summary)
	garage.money += int(summary["prize"])
	results.append(summary)
	tournament = null
	match stage:
		Stage.REGIONAL:
			if summary["advanced"] and not practice:
				qualified = true
			if qualified:
				if regional + 1 < REGIONALS:
					choice_pending = true
				else:
					_go_to(Stage.NATIONAL)
			else:
				regional += 1
				if regional >= REGIONALS:
					stage = Stage.DONE
		Stage.NATIONAL:
			_go_to(Stage.WORLDS if summary["advanced"] else Stage.DONE)
		Stage.WORLDS:
			finished_worlds = true
			world_champion = summary["finish"] == "FINISH_WORLD_CHAMPION"
			stage = Stage.DONE
	# Piezas nuevas: desde el segundo evento, al llegar al nacional y al llegar al mundial.
	garage.unlock(1)
	if stage == Stage.NATIONAL:
		garage.unlock(2)
	elif stage == Stage.WORLDS:
		garage.unlock(3)
	return summary


## Ya clasificado: jugar el regional siguiente como práctica.
func choose_practice() -> void:
	if not choice_pending:
		return
	choice_pending = false
	regional += 1
	practice = true


## Ya clasificado: no presentarse a más regionales e ir al nacional.
func choose_nationals() -> void:
	if not choice_pending:
		return
	choice_pending = false
	_go_to(Stage.NATIONAL)


func _go_to(next: Stage) -> void:
	stage = next
	practice = false
	choice_pending = false


func next_season() -> void:
	start_season(season + 1)


## Empieza desde cero la temporada `index` (pedido del usuario, 2026-12-18: al acabar la 1 se
## sigue con la 2 o se repite la 1, y desde el menú se elige cuál jugar). El equipo se queda.
func start_season(index: int) -> void:
	season = clampi(index, 0, SEASONS.size() - 1)
	stage = Stage.REGIONAL
	regional = 0
	qualified = false
	practice = false
	choice_pending = false
	tournament = null
	results = []
	finished_worlds = false
	world_champion = false
	practice_result = {}
	garage.start_season()


## Ya hay avance en la temporada (para pedir confirmación antes de cambiarla o reiniciarla).
func has_progress() -> bool:
	return not results.is_empty() or tournament != null or stage != Stage.REGIONAL or regional > 0


## Firma de un programa con un robot: si cambia cualquiera, la práctica guardada ya no vale.
static func program_key(program_blocks: Array, build: Dictionary) -> int:
	return hash([JSON.stringify(program_blocks), JSON.stringify(build)])


## Plan medido en la práctica para este programa y este robot ({} si no se ha probado así).
func measured_plan(program_blocks: Array) -> Dictionary:
	if practice_result.is_empty():
		return {}
	if int(practice_result.get("key", 0)) != program_key(program_blocks, garage.installed):
		return {}
	return practice_result


func save(path := SAVE_PATH) -> Error:
	var config := ConfigFile.new()
	for key: String in [
		"season", "stage", "regional", "qualified", "practice", "choice_pending", "results",
		"finished_worlds", "world_champion", "program", "team_number", "team_name", "team_registered", "team_country",
		"difficulty", "sound_on", "volume", "practice_result", "celebrated_events", "saved_programs",
	]:
		config.set_value("season", key, get(key))
	config.set_value("season", "tournament", tournament.to_dict() if tournament else {})
	config.set_value("season", "garage", garage.to_dict())
	return config.save(path)


static func load_or_new(path := SAVE_PATH) -> SeasonProgress:
	var progress := SeasonProgress.new()
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return progress
	for key: String in [
		"season", "stage", "regional", "qualified", "practice", "choice_pending", "results",
		"finished_worlds", "world_champion", "program", "team_number", "team_name", "team_registered", "team_country",
		"difficulty", "sound_on", "volume", "practice_result", "celebrated_events", "saved_programs",
	]:
		if config.has_section_key("season", key):
			progress.set(key, config.get_value("season", key))
	var garage_data: Dictionary = config.get_value("season", "garage", {})
	if not garage_data.is_empty():
		progress.garage = RobotGarage.from_dict(garage_data)
	var data: Dictionary = config.get_value("season", "tournament", {})
	# Guardados viejos (antes de los torneos) no tienen torneo: se empieza el evento de nuevo.
	if not data.is_empty() and data.has("rng_state"):
		progress.tournament = Tournament.from_dict(data)
	# Guardados de antes del taller de ingeniería: el evento en curso deja pasar por el taller una vez.
	if garage_data.is_empty():
		progress.garage.unlocked_event = progress.event_id()
	return progress
