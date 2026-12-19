class_name Tournament
extends RefCounted
## Un evento completo, como en FIRST Tech Challenge (Competition Manual, sección 13):
## 1. Clasificación: cada ronda, todos los equipos juegan en alianzas 2 contra 2 al azar.
##    Ganar = 2 puntos de ranking, empatar = 1. La tabla se ordena por el promedio de puntos de
##    ranking y desempata por puntos sin faltas, autónomo y ascenso promedio (APROX al manual).
## 2. Selección de alianzas: 11-20 equipos = 4 alianzas de 2; 41-64 = 8 (tabla 13-2). El líder
##    mejor clasificado elige primero; un equipo que rechaza no puede ser invitado por otro.
## 3. Playoffs de doble eliminación (dos derrotas y fuera) con la final como en el manual.
## 4. Premios de los jueces y avance: pasan la alianza ganadora y la finalista, y los premios
##    Inspire (1.er lugar), Think y Connect dan pase directo (orden de avance de FIRST).
##    En el Mundial solo gana la alianza campeona.
## El jugador juega sus partidos en el campo; el resto se simula con TeamProfile.

enum Level { REGIONAL, NATIONAL, WORLDS }
enum Phase { QUALS, SELECTION, PLAYOFFS, FINALS, DONE }

## Equipos por evento [mínimo, máximo] (pedido del usuario, 2026-12-18: regionales y nacional
## de unos 24 equipos, como los de México; cada evento sale con su número). En el Mundial
## jugamos en una división de 64 (256 en 4 divisiones, como en el FIRST Championship).
const TEAMS := {Level.REGIONAL: [21, 27], Level.NATIONAL: [21, 27], Level.WORLDS: [64, 64]}
const WORLD_TEAMS := 256
const WORLD_DIVISIONS := 4
## Partidos de clasificación por equipo (regional: 4, pedido del usuario; el manual dice 5 o 6).
const QUAL_MATCHES := {Level.REGIONAL: 5, Level.NATIONAL: 5, Level.WORLDS: 6}
## Probabilidad de cada nivel de equipo (WEAK, MID, GOOD, ELITE) según el evento.
const TIER_WEIGHTS := {
	Level.REGIONAL: [0.3, 0.45, 0.2, 0.05],
	Level.NATIONAL: [0.1, 0.45, 0.35, 0.1],
	Level.WORLDS: [0.0, 0.25, 0.5, 0.25],
}
const MINOR_FOUL := 5
## Premios de los jueces, en el orden en que se entregan.
const AWARDS := [
	"inspire_1", "inspire_2", "inspire_3", "think", "connect", "innovate", "control", "design", "motivate",
]
## Premios que dan pase directo al siguiente nivel (además de ganadores y finalistas).
## Llaves de playoffs: [id, fuente roja, fuente azul]. Fuente = [tipo, n]: "S" = alianza n,
## "W"/"L" = ganador/perdedor del partido n. La final es el último; si gana quien venía de la
## llave de abajo, se juega uno más ("if required" en el manual).
const BRACKET_4 := [
	[1, ["S", 1], ["S", 4]], [2, ["S", 2], ["S", 3]],
	[3, ["L", 1], ["L", 2]], [4, ["W", 1], ["W", 2]],
	[5, ["L", 4], ["W", 3]], [6, ["W", 4], ["W", 5]],
]
## 6 alianzas (cuadro del regional de Toluca que mandó el usuario, 2026-12-18): la 1 y la 2
## descansan la primera ronda; partidos 1-10 de doble eliminación.
const BRACKET_6 := [
	[1, ["S", 4], ["S", 5]], [2, ["S", 3], ["S", 6]],
	[3, ["S", 1], ["W", 1]], [4, ["S", 2], ["W", 2]],
	[5, ["L", 3], ["L", 2]], [6, ["L", 4], ["L", 1]],
	[7, ["W", 3], ["W", 4]], [8, ["W", 6], ["W", 5]],
	[9, ["L", 7], ["W", 8]], [10, ["W", 7], ["W", 9]],
]
const BRACKET_8 := [
	[1, ["S", 1], ["S", 8]], [2, ["S", 4], ["S", 5]], [3, ["S", 2], ["S", 7]], [4, ["S", 3], ["S", 6]],
	[5, ["L", 1], ["L", 2]], [6, ["L", 3], ["L", 4]],
	[7, ["W", 1], ["W", 2]], [8, ["W", 3], ["W", 4]],
	[9, ["L", 7], ["W", 6]], [10, ["L", 8], ["W", 5]],
	[11, ["W", 7], ["W", 8]], [12, ["W", 10], ["W", 9]],
	[13, ["L", 11], ["W", 12]], [14, ["W", 11], ["W", 13]],
]

var level := Level.REGIONAL
var seed_value := 0
var teams: Array[TeamProfile] = []
var player := 0
var phase := Phase.QUALS
## Ronda de clasificación que toca (0..QUAL_MATCHES-1) y el partido del jugador en ella.
var round_index := 0
var player_match := {}
## Resultados de clasificación de todos los partidos jugados (para la tabla de partidos).
var history: Array = []
# Selección de alianzas.
var alliances: Array = []  # [[líder, elegido], ...] (índices de equipos)
var declined: Array[int] = []
var selection_turn := 0
## Invitación de un líder de la IA al jugador que espera respuesta (-1 = ninguna).
var invited_by := -1
# Playoffs: resultados por id de partido {"red": alianza, "blue": alianza, "winner": alianza}.
var playoff_results := {}
var champion := -1
var finalist := -1
## Mundial: finales entre los campeones de división (nuestra división contra otras 3).
var finals := []
var awards := {}
var advanced: Array[int] = []
var _rng := RandomNumberGenerator.new()
## Partidos de la ronda de clasificación actual.
var _round_matches := []


static func create(event_level: Level, event_seed: int, player_team: TeamProfile) -> Tournament:
	var t := Tournament.new()
	t.level = event_level
	t.seed_value = event_seed
	t._rng.seed = event_seed
	var used := {player_team.number: true}
	var span: Array = TEAMS[event_level]
	var count: int = t._rng.randi_range(int(span[0]), int(span[1]))
	t.player = t._rng.randi_range(0, count - 1)
	for i in count:
		if i == t.player:
			t.teams.append(player_team)
			continue
		var number := str(t._rng.randi_range(TeamProfile.NUMBER_MIN, TeamProfile.NUMBER_MAX))
		while used.has(number):
			number = str(t._rng.randi_range(TeamProfile.NUMBER_MIN, TeamProfile.NUMBER_MAX))
		used[number] = true
		t.teams.append(TeamProfile.generate(t._rng, number, TIER_WEIGHTS[event_level]))
	if event_level == Level.WORLDS:
		# En el Mundial cada equipo representa a su país; el del jugador, al suyo.
		for team: TeamProfile in t.teams:
			if team.country.is_empty():
				team.country = Flags.pick(t._rng)
	t._schedule_round()
	return t


func me() -> TeamProfile:
	return teams[player]


# --- Clasificación ------------------------------------------------------------------------

func qual_count() -> int:
	return QUAL_MATCHES[level]


## Arma la ronda: alianzas de 2 contra 2 al azar. Si no alcanza, otros equipos completan como
## suplentes (su resultado no cuenta para ellos). Los otros partidos se simulan al registrar
## el del jugador.
func _schedule_round() -> void:
	var order: Array[int] = []
	for i in teams.size():
		order.append(i)
	_shuffle(order)
	var surrogates: Array[int] = []
	while order.size() % 4 != 0:
		var extra := _rng.randi_range(0, teams.size() - 1)
		if not surrogates.has(extra) and extra != player:
			surrogates.append(extra)
			order.append(extra)
	var matches := []
	for m in order.size() / 4:
		var group := order.slice(m * 4, m * 4 + 4)
		var match_data := {"red": [group[0], group[1]], "blue": [group[2], group[3]], "surrogates": []}
		# Un suplente aparece dos veces en la ronda; solo su segundo partido es de suplente.
		for idx: int in group:
			if surrogates.has(idx) and order.find(idx) < m * 4:
				match_data["surrogates"].append(idx)
		matches.append(match_data)
	_round_matches = matches
	for match_data: Dictionary in matches:
		if match_data["red"].has(player) or match_data["blue"].has(player):
			player_match = match_data.duplicate(true)
			player_match["kind"] = "qual"
			player_match["label"] = round_index + 1
			return


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp


## El jugador terminó su partido de clasificación: `result` = puntos de cada alianza.
## Simula los demás partidos de la ronda y pasa a la siguiente (o a la selección de alianzas).
func record_qual(result: Dictionary) -> void:
	for match_data: Dictionary in _round_matches:
		var is_player: bool = match_data["red"].has(player) or match_data["blue"].has(player)
		var outcome := result if is_player else simulate_match(match_data["red"], match_data["blue"])
		_apply_qual(match_data, outcome)
	round_index += 1
	if round_index >= qual_count():
		phase = Phase.SELECTION
		_start_selection()
	else:
		_schedule_round()


func _apply_qual(match_data: Dictionary, outcome: Dictionary) -> void:
	var red_final := int(outcome["red_score"])
	var blue_final := int(outcome["blue_score"])
	for color: String in ["red", "blue"]:
		var won := signi(red_final - blue_final) * (1 if color == "red" else -1)
		for idx: int in match_data[color]:
			if match_data["surrogates"].has(idx):
				continue
			teams[idx].record_match(
				int(outcome[color + "_points"]), int(outcome[color + "_auto"]), int(outcome[color + "_ascent"]),
				int(outcome[color + "_score"]), won
			)
	history.append({"round": round_index + 1, "red": match_data["red"], "blue": match_data["blue"],
		"red_score": red_final, "blue_score": blue_final})


## Simula un partido entre dos alianzas (índices de equipos). Las faltas de una alianza
## suman puntos a la otra. Los empates se quedan como empate (en playoffs se repite).
func simulate_match(red: Array, blue: Array) -> Dictionary:
	var out := {}
	var fouls := {"red": 0, "blue": 0}
	for color: String in ["red", "blue"]:
		var points := 0
		var auto_points := 0
		var ascent := 0
		for idx: int in (red if color == "red" else blue):
			var play := teams[idx].simulate(_rng)
			points += int(play["points"])
			auto_points += int(play["auto"])
			ascent += int(play["ascent"])
			fouls[color] += int(play["fouls"])
		out[color + "_points"] = points
		out[color + "_auto"] = auto_points
		out[color + "_ascent"] = ascent
	out["red_score"] = int(out["red_points"]) + int(fouls["blue"]) * MINOR_FOUL
	out["blue_score"] = int(out["blue_points"]) + int(fouls["red"]) * MINOR_FOUL
	return out


## Índices de equipos ordenados por la tabla.
func rankings() -> Array[int]:
	var order: Array[int] = []
	for i in teams.size():
		order.append(i)
	var tiebreak := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 99
	for i in teams.size():
		tiebreak[i] = rng.randf()
	order.sort_custom(func(a: int, b: int) -> bool:
		var ta := teams[a]
		var tb := teams[b]
		for pair: Array in [
			[ta.ranking_score(), tb.ranking_score()], [ta.average(ta.points_sum), tb.average(tb.points_sum)],
			[ta.average(ta.auto_sum), tb.average(tb.auto_sum)], [ta.average(ta.ascent_sum), tb.average(tb.ascent_sum)],
		]:
			if not is_equal_approx(pair[0], pair[1]):
				return pair[0] > pair[1]
		return tiebreak[a] > tiebreak[b])
	return order


func rank_of(idx: int) -> int:
	return rankings().find(idx) + 1


# --- Selección de alianzas ----------------------------------------------------------------

## Tabla 13-2 del manual (la que mandó el usuario): 4-10 equipos = 2 alianzas, 11-20 = 4,
## 21-40 = 6, 41-64 = 8. Regionales y nacional de ~24 equipos: 6; la división del Mundial: 8.
## Los primeros de la tabla son capitanes y eligen en orden.
func alliance_count() -> int:
	var count := teams.size()
	if count <= 10:
		return 2
	if count <= 20:
		return 4
	if count <= 40:
		return 6
	return 8


func _start_selection() -> void:
	alliances = []
	selection_turn = 0
	_next_lead()


## El líder de la alianza que toca es el mejor clasificado que todavía no está en una alianza.
func _next_lead() -> void:
	if alliances.size() >= alliance_count():
		return
	for idx: int in rankings():
		if not in_alliance(idx):
			alliances.append([idx])
			return


func in_alliance(idx: int) -> bool:
	for alliance: Array in alliances:
		if alliance.has(idx):
			return true
	return false


func can_be_invited(idx: int) -> bool:
	return not in_alliance(idx) and not declined.has(idx)


## Qué espera la selección: "pick" (el jugador lidera y elige), "invited" (un líder invitó al
## jugador), "done" o "" (sigue la IA: llamar advance_selection()).
func selection_state() -> String:
	if phase != Phase.SELECTION:
		return "done"
	if invited_by >= 0:
		return "invited"
	var current: Array = alliances[selection_turn]
	if current[0] == player and current.size() == 1:
		return "pick"
	return ""


## Avanza la selección con las decisiones de la IA hasta que el jugador tenga que decidir.
func advance_selection() -> String:
	var state := selection_state()
	while state == "":
		_ai_pick()
		state = selection_state()
	return state


func _ai_pick() -> void:
	var lead: int = alliances[selection_turn][0]
	var choice := _best_available(lead)
	if choice < 0:
		_finish_selection()
		return
	if choice == player:
		invited_by = lead
		return
	# Un líder que vendrá después puede rechazar para liderar su propia alianza.
	var would_lead := rank_of(choice) <= alliance_count() and _rng.randf() < 0.3
	if would_lead and teams[choice].contribution > teams[lead].contribution:
		declined.append(choice)
		return
	_accept(choice)


## Mejor equipo disponible para el líder: el que más puntos aporta en promedio (con algo de
## criterio propio de cada líder, como en la vida real).
func _best_available(lead: int) -> int:
	var best := -1
	var best_value := -INF
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + lead * 31
	for idx in teams.size():
		if idx == lead or not can_be_invited(idx):
			continue
		var t := teams[idx]
		var value := t.average(t.points_sum) * 0.5 + t.average(t.auto_sum) * 0.8 + t.average(t.ascent_sum) * 0.6
		value += rng.randf_range(-6.0, 6.0)
		if value > best_value:
			best_value = value
			best = idx
	return best


## El jugador (líder) invita a un equipo. La IA acepta casi siempre.
func player_pick(idx: int) -> bool:
	if selection_state() != "pick" or not can_be_invited(idx):
		return false
	var would_lead := rank_of(idx) <= alliance_count() and _rng.randf() < 0.3
	if would_lead and teams[idx].contribution > me().contribution:
		declined.append(idx)
		return false
	_accept(idx)
	return true


## El jugador acepta o rechaza la invitación. Si rechaza, ya no puede unirse a otra alianza
## (solo liderar una si le toca por la tabla).
func player_answer(accept: bool) -> void:
	if invited_by < 0:
		return
	invited_by = -1
	if accept:
		_accept(player)
	else:
		declined.append(player)


## Los líderes se nombran al llegar su turno: si un líder elige a un equipo que iba a liderar
## más abajo, el siguiente de la tabla sube a líder (como en el manual).
func _accept(idx: int) -> void:
	alliances[selection_turn].append(idx)
	selection_turn += 1
	if selection_turn >= alliance_count():
		_finish_selection()
		return
	_next_lead()


func _finish_selection() -> void:
	phase = Phase.PLAYOFFS
	invited_by = -1


## Número (1..N) de la alianza del jugador, o 0 si no quedó en ninguna.
func player_alliance() -> int:
	for i in alliances.size():
		if alliances[i].has(player):
			return i + 1
	return 0


# --- Playoffs -------------------------------------------------------------------------------

func bracket() -> Array:
	var count := alliance_count()
	if count <= 4:
		return BRACKET_4
	return BRACKET_6 if count == 6 else BRACKET_8


func _source_alliance(source: Array) -> int:
	match source[0]:
		"S":
			return source[1]
		"W", "L":
			var result: Dictionary = playoff_results.get(source[1], {})
			if result.is_empty():
				return -1
			var winner: int = result["winner"]
			if source[0] == "W":
				return winner
			return result["blue"] if winner == result["red"] else result["red"]
	return -1


## Siguiente partido de playoffs listo para jugarse: {"id", "red", "blue"} (alianzas 1..N).
## Los partidos sin el jugador se simulan aquí mismo. {} = terminaron los playoffs.
func next_playoff() -> Dictionary:
	while phase == Phase.PLAYOFFS:
		var pending := _first_ready_playoff()
		if pending.is_empty():
			_finish_playoffs()
			break
		var ours := player_alliance()
		if pending["red"] == ours or pending["blue"] == ours:
			pending["kind"] = "playoff"
			pending["label"] = pending["id"]
			pending["red_teams"] = alliances[pending["red"] - 1]
			pending["blue_teams"] = alliances[pending["blue"] - 1]
			return pending
		var sim := _simulate_alliances(pending["red"], pending["blue"])
		record_playoff(pending["id"], int(sim["red_score"]), int(sim["blue_score"]))
	return {}


func _first_ready_playoff() -> Dictionary:
	for entry: Array in bracket():
		var id: int = entry[0]
		if playoff_results.has(id):
			continue
		var red := _source_alliance(entry[1])
		var blue := _source_alliance(entry[2])
		if red > 0 and blue > 0:
			return {"id": id, "red": red, "blue": blue}
	var last: Array = bracket()[-1]
	var final_id: int = last[0]
	# Final extra si la ganó quien venía de abajo (ya tenía una derrota).
	if playoff_results.has(final_id):
		var result: Dictionary = playoff_results[final_id]
		if result["winner"] == result["blue"] and not playoff_results.has(final_id + 1):
			return {"id": final_id + 1, "red": result["red"], "blue": result["blue"]}
	return {}


func _simulate_alliances(red: int, blue: int) -> Dictionary:
	var sim := simulate_match(alliances[red - 1], alliances[blue - 1])
	while sim["red_score"] == sim["blue_score"]:
		sim = simulate_match(alliances[red - 1], alliances[blue - 1])  # empate: se repite
	return sim


## Registra un partido de playoffs. Un empate no cuenta: se vuelve a jugar.
func record_playoff(id: int, red_score: int, blue_score: int) -> void:
	if red_score == blue_score:
		return
	var entry := _playoff_sources(id)
	var winner: int = entry["red"] if red_score > blue_score else entry["blue"]
	playoff_results[id] = {"red": entry["red"], "blue": entry["blue"], "winner": winner,
		"red_score": red_score, "blue_score": blue_score}


## A dónde pasa el ganador y el perdedor del partido de playoffs `id` (pantalla de resultados,
## como "Advances to: Playoff Match 5 / Will be Red Alliance"). {"W": [partido, "red"/"blue"] o
## [] si es campeón, "L": ... o [] si queda eliminado}. La final que gana el de abajo lleva a una más.
func advance_info(id: int) -> Dictionary:
	var info := {"W": [], "L": []}
	for entry: Array in bracket():
		for i: int in [1, 2]:
			var source: Array = entry[i]
			if source[0] in ["W", "L"] and int(source[1]) == id:
				info[source[0]] = [int(entry[0]), "red" if i == 1 else "blue"]
	return info


## Puntaje más alto del evento hasta ahora (clasificación y playoffs), para "Event High Score".
func high_score() -> int:
	var best := 0
	for match_data: Dictionary in history:
		best = maxi(best, maxi(int(match_data["red_score"]), int(match_data["blue_score"])))
	for result: Dictionary in playoff_results.values():
		best = maxi(best, maxi(int(result.get("red_score", 0)), int(result.get("blue_score", 0))))
	return best


func _playoff_sources(id: int) -> Dictionary:
	for entry: Array in bracket():
		if entry[0] == id:
			return {"red": _source_alliance(entry[1]), "blue": _source_alliance(entry[2])}
	var final_id: int = bracket()[-1][0]
	var final_result: Dictionary = playoff_results[final_id]
	return {"red": final_result["red"], "blue": final_result["blue"]}


func _finish_playoffs() -> void:
	var final_id: int = bracket()[-1][0]
	var decisive: Dictionary = playoff_results.get(final_id + 1, playoff_results[final_id])
	champion = decisive["winner"]
	finalist = decisive["blue"] if champion == decisive["red"] else decisive["red"]
	if level == Level.WORLDS and champion == player_alliance():
		phase = Phase.FINALS
		_setup_world_finals()
	else:
		_finish_event()


# --- Finales del Mundial ------------------------------------------------------------------

## Los campeones de las otras 3 divisiones: alianzas de equipos de élite (simulados).
func _setup_world_finals() -> void:
	finals = []
	for division in WORLD_DIVISIONS - 1:
		var alliance := []
		for k in 2:
			var number := str(_rng.randi_range(TeamProfile.NUMBER_MIN, TeamProfile.NUMBER_MAX))
			var team := TeamProfile.generate(_rng, number, [0.0, 0.0, 0.3, 0.7])
			team.country = Flags.pick(_rng)
			teams.append(team)
			alliance.append(teams.size() - 1)
		finals.append(alliance)


## Partido de las finales del Mundial: semifinal contra un campeón de división y final contra
## el ganador de la otra semifinal (simulada). Un partido cada una.
func next_final() -> Dictionary:
	if phase != Phase.FINALS:
		return {}
	var stage := "final" if playoff_results.has("semi") else "semi"
	var rival: Array = finals[0]
	if stage == "final":
		if not playoff_results.has("other_semi"):
			var sim := simulate_match(finals[1], finals[2])
			playoff_results["other_semi"] = 1 if sim["red_score"] >= sim["blue_score"] else 2
		rival = finals[int(playoff_results["other_semi"])]
	return {"id": stage, "kind": "final", "label": 1 if stage == "semi" else 2,
		"red_teams": alliances[player_alliance() - 1], "blue_teams": rival, "red": player_alliance(), "blue": 0}


func record_final(id: String, ours: int, rival: int) -> void:
	if ours == rival:
		return  # empate: se repite
	playoff_results[id] = {"won": ours > rival, "red_score": ours, "blue_score": rival}
	if ours < rival:
		champion = 0  # el título se lo lleva otra división
		_finish_event()
	elif id == "final":
		champion = player_alliance()
		_finish_event()


# --- Premios y avance ------------------------------------------------------------------------

func _finish_event() -> void:
	phase = Phase.DONE
	_give_awards()
	_compute_advancement()


## Simplificación: en el juego no hay portafolio ni entrevista, así que los jueces se simulan
## con el "judged" de cada equipo, su desempeño en el evento y algo de azar. El premio Control
## pesa el autónomo y Design/Innovate el robot. Un equipo gana a lo más un premio.
func _give_awards() -> void:
	awards = {}
	var taken := {}
	for award: String in AWARDS:
		var best := -1
		var best_value := -INF
		for idx in teams.size():
			if taken.has(idx):
				continue
			var value := _award_value(award, teams[idx])
			if value > best_value:
				best_value = value
				best = idx
		if best >= 0:
			awards[award] = best
			taken[best] = true


func _award_value(award: String, t: TeamProfile) -> float:
	var performance := clampf(t.average(t.points_sum) / 200.0, 0.0, 1.0)
	var auto_level := clampf(t.average(t.auto_sum) / 60.0, 0.0, 1.0)
	var value := t.judged + _rng.randf_range(0.0, 0.35)
	match award:
		"inspire_1", "inspire_2", "inspire_3":
			value += performance * 0.6
		"control":
			value += auto_level * 0.8
		"design", "innovate":
			value += performance * 0.5
	return value


func _compute_advancement() -> void:
	advanced = []
	if level == Level.WORLDS:
		return
	for alliance_number: int in [champion, finalist]:
		if alliance_number > 0:
			for idx: int in alliances[alliance_number - 1]:
				if not advanced.has(idx):
					advanced.append(idx)


func player_advanced() -> bool:
	return advanced.has(player)


## Premios que ganó el jugador (llaves de AWARDS).
func player_awards() -> Array[String]:
	var out: Array[String] = []
	for award: String in awards:
		if awards[award] == player:
			out.append(award)
	return out


## Cómo le fue a la alianza del jugador en los playoffs.
func player_finish() -> String:
	var ours := player_alliance()
	if ours == 0:
		return "FINISH_NO_PLAYOFFS"
	if level == Level.WORLDS and playoff_results.has("final") and playoff_results["final"]["won"]:
		return "FINISH_WORLD_CHAMPION"
	if level == Level.WORLDS and playoff_results.has("semi"):
		return "FINISH_DIVISION_CHAMPION"
	if champion == ours:
		return "FINISH_WINNER"
	if finalist == ours:
		return "FINISH_FINALIST"
	return "FINISH_ELIMINATED"


# --- Guardar --------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var team_data := []
	for t: TeamProfile in teams:
		team_data.append(t.to_dict())
	return {
		"level": level, "seed": seed_value, "teams": team_data, "player": player, "phase": phase,
		"round": round_index, "player_match": player_match, "round_matches": _round_matches,
		"history": history, "alliances": alliances, "declined": declined, "turn": selection_turn,
		"invited_by": invited_by, "playoffs": playoff_results,
		"champion": champion, "finalist": finalist, "finals": finals, "awards": awards,
		"advanced": advanced, "rng_state": _rng.state,
	}


static func from_dict(data: Dictionary) -> Tournament:
	var t := Tournament.new()
	t.level = int(data["level"]) as Level
	t.seed_value = int(data["seed"])
	for team: Dictionary in data["teams"]:
		t.teams.append(TeamProfile.from_dict(team))
	t.player = int(data["player"])
	t.phase = int(data["phase"]) as Phase
	t.round_index = int(data["round"])
	t.player_match = data["player_match"]
	t._round_matches = data["round_matches"]
	t.history = data["history"]
	t.alliances = data["alliances"]
	t.declined.assign(data["declined"])
	t.selection_turn = int(data["turn"])
	t.invited_by = int(data["invited_by"])
	t.playoff_results = data["playoffs"]
	t.champion = int(data["champion"])
	t.finalist = int(data["finalist"])
	t.finals = data["finals"]
	t.awards = data["awards"]
	t.advanced.assign(data["advanced"])
	t._rng.seed = t.seed_value
	t._rng.state = int(data["rng_state"])
	return t
