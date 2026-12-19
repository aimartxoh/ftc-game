extends Node
## Estado global de la partida.
## Cada partido sigue el mismo orden obligatorio: primero se programa el autónomo (taller de
## programación) y después se compite como driver. El programa se guarda con la temporada y
## se puede ajustar antes de cada partido.

## En modo demostración el match corre solo detrás del menú: sin HUD y con cámara orbitando.
var attract_mode := false
## Equipo del jugador (lo registra él mismo; se guarda con la temporada).
var team_number: String:
	get:
		return season.team_number
var team_name: String:
	get:
		return season.team_name
## Avance de la temporada (torneos, resultados, programa). Se guarda en user://.
var season := SeasonProgress.load_or_new():
	set(value):
		season = value
		TeamProfile.difficulty = season.difficulty
## Sonido encendido o apagado (Configuración y pausa); se guarda con la temporada.
var sound_on: bool:
	get:
		return season.sound_on
	set(value):
		season.sound_on = value
		apply_sound()
		save()
## Volumen general de 0 a 1.
var volume: float:
	get:
		return season.volume
	set(value):
		season.volume = clampf(value, 0.0, 1.0)
		apply_sound()
		save()
## Dificultad de los equipos de la IA (ver TeamProfile.DIFFICULTY); se guarda con la temporada.
var difficulty: int:
	get:
		return season.difficulty
	set(value):
		season.difficulty = clampi(value, 0, TeamProfile.DIFFICULTY.size() - 1)
		TeamProfile.difficulty = season.difficulty
		save()
## Programa del autónomo (lista de bloques de AutoProgram).
var program: Array:
	get:
		return season.program
	set(value):
		season.program = value
		if persist:
			season.save()
## Resultado del último evento (para mostrarlo en la pantalla de temporada).
var last_result: Dictionary = {}
## Resultado del último partido jugado: {"red_score", "blue_score", ...} y quién era el jugador.
var last_match: Dictionary = {}
## Partido que se va a jugar (lo arma match_setup() y lo lee el match). Vacío = match suelto.
var current_match: Dictionary = {}
## false en las pruebas: no tocar el archivo guardado del jugador.
var persist := true


func _ready() -> void:
	TeamProfile.difficulty = season.difficulty
	apply_sound()
	if OS.has_feature("web"):
		# Pide al navegador que no borre el guardado del juego cuando le falte espacio.
		JavaScriptBridge.eval("navigator.storage && navigator.storage.persist && navigator.storage.persist()", true)


## Aplica el sonido guardado al bus principal (todo el audio del juego pasa por él).
func apply_sound() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, not season.sound_on or season.volume <= 0.001)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(season.volume, 0.001)))


## Robot del equipo: el que se armó y confirmó en el taller de ingeniería.
func robot_stats() -> RobotStats:
	return season.garage.stats()


## El taller de ingeniería se abre antes del primer partido de cada evento.
## El taller está abierto entre partidos mientras la temporada siga en juego (como en FTC: los
## equipos reparan y cambian piezas en el pit entre partidos; el robot debe seguir siendo legal).
func engineering_open() -> bool:
	return season.is_playable()


## Todavía no pasa por el taller en este evento: el siguiente paso es ingeniería.
func needs_engineering() -> bool:
	if not engineering_open():
		return false
	if not season.garage.damaged.is_empty():
		return true
	if season.garage.engineered_event == season.event_id():
		return false
	var t := tournament()
	var fresh := t == null or (t.phase == Tournament.Phase.QUALS and t.history.is_empty())
	return fresh or season.garage.unlocked_event == season.event_id()


func finish_engineering() -> void:
	season.garage.engineered_event = season.event_id()
	save()


func tournament() -> Tournament:
	return season.current_tournament()


## Datos del próximo partido del jugador (o {} si el evento no tiene partido pendiente):
## {"kind", "label", "id", "player_alliance", "teams": {RED: [equipo, equipo], BLUE: [...]}}.
## Cada equipo: {"number", "name", "tier", "ai", "is_player"}.
func match_setup() -> Dictionary:
	var t := tournament()
	if t == null:
		return {}
	var raw := _raw_match(t)
	if raw.is_empty():
		return {}
	var setup := {"kind": raw["kind"], "label": raw["label"], "id": raw.get("id", 0), "teams": {}}
	if raw["kind"] == "playoff":
		setup["alliance_numbers"] = {FieldSpec.Alliance.RED: int(raw["red"]), FieldSpec.Alliance.BLUE: int(raw["blue"])}
	for color: Array in [["red_teams", FieldSpec.Alliance.RED], ["blue_teams", FieldSpec.Alliance.BLUE]]:
		var list := []
		for idx: int in raw[color[0]]:
			var team := t.teams[idx]
			list.append({"number": team.number, "name": team.name, "tier": team.tier,
				"ai": team.ai_params(), "is_player": idx == t.player})
			if idx == t.player:
				setup["player_alliance"] = color[1]
		# El jugador sale del lado de la zona de observación (lugar 0 de su alianza).
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["is_player"] and not b["is_player"])
		setup["teams"][color[1]] = list
	return setup


## El siguiente partido del jugador en el torneo (índices de equipos en "red_teams"/"blue_teams").
func _raw_match(t: Tournament) -> Dictionary:
	var raw := {}
	match t.phase:
		Tournament.Phase.QUALS:
			raw = t.player_match.duplicate(true)
			raw["red_teams"] = raw["red"]
			raw["blue_teams"] = raw["blue"]
		Tournament.Phase.PLAYOFFS:
			raw = t.next_playoff()
		Tournament.Phase.FINALS:
			raw = t.next_final()
	return raw


## «Simular partido» (pedido del usuario, 2026-12-18): el siguiente partido del jugador se
## simula como los demás, con su robot (TeamProfile.fit_to_robot). En playoffs y finales no hay
## empates (se repite). Cuenta igual que jugarlo; no rompe piezas.
func simulate_match() -> Dictionary:
	var t := tournament()
	if t == null:
		return {}
	prepare_match()
	var raw := _raw_match(t)
	if raw.is_empty() or current_match.is_empty():
		return {}
	t.me().fit_to_robot(season.garage.installed)
	var red: Array = raw["red_teams"]
	var blue: Array = raw["blue_teams"]
	var sim := t.simulate_match(red, blue)
	while String(raw["kind"]) != "qual" and int(sim["red_score"]) == int(sim["blue_score"]):
		sim = t.simulate_match(red, blue)
	sim["player_alliance"] = current_match.get("player_alliance", FieldSpec.Alliance.RED)
	sim["player_damage"] = []
	sim["simulated"] = true
	finish_match(sim)
	return last_match


## Prepara el partido que sigue para que lo lea la escena del match.
func prepare_match() -> void:
	current_match = match_setup()


## El partido terminó. `result`: puntos de cada alianza ("red_score"/"blue_score" con faltas,
## "red_points"/"blue_points" sin faltas, "*_auto", "*_ascent").
func finish_match(result: Dictionary) -> void:
	var t := tournament()
	last_match = result.duplicate()
	last_match["setup"] = current_match
	# Piezas rotas en choques: hay que pasar por el pit (taller) antes del siguiente partido.
	season.garage.damage(result.get("player_damage", []))
	if t == null or current_match.is_empty():
		return
	match String(current_match["kind"]):
		"qual":
			t.record_qual(result)
		"playoff":
			t.record_playoff(int(current_match["id"]), int(result["red_score"]), int(result["blue_score"]))
		"final":
			t.record_final(String(current_match["id"]), int(result["red_score"]), int(result["blue_score"]))
	current_match = {}
	if t.phase == Tournament.Phase.PLAYOFFS:
		t.next_playoff()  # simula lo que no juega el jugador; puede terminar el evento
	save()


## El evento terminó (fase DONE): resumen y lo que sigue.
func close_event() -> void:
	last_result = season.finish_event()
	save()


func start_next_season() -> void:
	season.saved_programs[str(season.season)] = season.program
	season.next_season()
	season.program = season.saved_programs.get(str(season.season), [])
	last_result = {}
	save()


## Empieza de cero la temporada `index` (-1 = la misma). El equipo, la dificultad y el sonido se
## quedan; el programa del autónomo se guarda por temporada (cada juego tiene sus propios bloques).
func reset_season(index := -1) -> void:
	var old := season
	var programs := old.saved_programs.duplicate(true)
	programs[str(old.season)] = old.program
	season = SeasonProgress.new()
	season.start_season(old.season if index < 0 else index)
	season.garage = RobotGarage.new()
	season.saved_programs = programs
	season.program = programs.get(str(season.season), [])
	season.team_country = old.team_country
	season.team_number = old.team_number
	season.team_name = old.team_name
	season.team_registered = old.team_registered
	season.difficulty = old.difficulty
	season.sound_on = old.sound_on
	season.volume = old.volume
	last_result = {}
	last_match = {}
	save()


## Registra el equipo del jugador (primera pantalla del juego).
func register_team(team_name_text: String, number: String) -> void:
	season.team_name = team_name_text.strip_edges()
	season.team_number = number
	season.team_registered = true
	var t := tournament()
	if t != null:
		t.teams[t.player].number = number
		t.teams[t.player].name = season.team_name
	save()


func save() -> void:
	if persist:
		season.save()


## Solo se puede ir al match con un autónomo de al menos un bloque.
func ready_to_compete() -> bool:
	return not program.is_empty()
