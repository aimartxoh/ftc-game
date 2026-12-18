class_name MatchCommentary
extends Node
## Comentaristas del partido: una narradora (jugada por jugada) y un analista (contexto: rachas,
## marcador, quién va ganando). Reaccionan a canastas, especímenes, cambios de líder, el reloj
## y los ratos sin anotaciones.
##
## La voz es la de texto a voz del sistema (DisplayServer.tts_*: voces de macOS/Windows/Linux o
## del navegador en la versión web): no hay grabaciones. Siempre se muestran como subtítulos.
## Modo (Configuración, se guarda en la temporada): 0 apagados, 1 solo subtítulos, 2 voz.

signal line_said(speaker: String, text: String)

enum Mode { OFF, SUBTITLES, VOICE }

## Pausa mínima entre comentarios (s) para que no se encimen; una jugada importante interrumpe.
const GAP := 3.2
## Sin anotaciones durante este tiempo en el periodo manual, el analista dice algo.
const QUIET_SECONDS := 16.0
const SPEAKERS := ["CAST_A", "CAST_B"]
const PRIORITY_LOW := 0
const PRIORITY_NORMAL := 1
const PRIORITY_HIGH := 2

## Plantillas por evento: [español, inglés] con {team}, {alliance}, {red}, {blue}, {n}.
## El primer orador de cada lista es la narradora (0) o el analista (1).
const LINES := {
	"high_basket": [0, [
		[
			"¡{team} la mete en la canasta alta! Ocho puntos para {alliance}.",
			"{team} drops it in the high basket! Eight for {alliance}.",
		],
		["¡Arriba! Canasta alta de {team}.", "Up and in! High basket for {team}."],
		[
			"Muestra de {team} a la canasta alta; {alliance} ya suma {own}.",
			"{team} puts one in the high basket; {alliance} now on {own}.",
		],
		["¡Qué precisión de {team} sobre la canasta alta!", "What precision from {team} over the high basket!"],
	]],
	"low_basket": [0, [
		["Canasta baja de {team}: cuatro puntos.", "Low basket from {team}: four points."],
		["{team} se va por la segura, canasta baja.", "{team} plays it safe, low basket."],
	]],
	"high_chamber": [0, [
		[
			"¡Espécimen colgado en la barra alta por {team}! Diez puntos.",
			"Specimen hung on the high chamber by {team}! Ten points.",
		],
		["¡Clip perfecto de {team} en la barra alta!", "Perfect clip from {team} on the high chamber!"],
		["¡Lo engancha {team} arriba, diez para {alliance}!", "{team} clips it up top, ten for {alliance}!"],
	]],
	"low_chamber": [0, [
		["Espécimen de {team} en la barra baja para {alliance}.", "Specimen from {team} on the low chamber."],
		["{team} cuelga en la barra baja: seis puntos.", "{team} hangs one on the low chamber: six points."],
	]],
	"streak": [1, [
		["Van {n} seguidas de {team}. Están imparables.", "That's {n} in a row from {team}. Unstoppable."],
		["{team} encontró el ritmo: {n} seguidas.", "{team} has found a rhythm: {n} straight."],
	]],
	"lead": [0, [
		["¡Y {alliance} pasa al frente, {red} a {blue}!", "And {alliance} takes the lead, {red} to {blue}!"],
		["¡Cambio de líder! Ahora manda {alliance}.", "Lead change! {alliance} is in front now."],
	]],
	"tie": [1, [
		["¡Empatados a {red}! Esto está muy parejo.", "All square at {red}! This is tight."],
	]],
	"auto_start": [0, [
		["¡Arranca el autónomo! Treinta segundos sin manos.", "Autonomous is underway! Thirty seconds, hands off."],
		["¡Comenzamos! Los robots corren su programa.", "We're off! The robots run their programs."],
	]],
	"auto_end": [1, [
		[
			"Termina el autónomo: {red} para el rojo, {blue} para el azul.",
			"End of auto: {red} for red, {blue} for blue.",
		],
	]],
	"teleop_start": [0, [
		["¡Drivers a los controles, empieza el periodo manual!", "Drivers take control, teleop is on!"],
	]],
	"one_minute": [1, [
		["Queda un minuto. {leader}", "One minute left. {leader}"],
	]],
	"endgame": [0, [
		["¡Treinta segundos! Hora de pensar en el ascenso.", "Thirty seconds! Time to think about the ascent."],
		["Entramos al final: a ver quién se cuelga.", "Endgame time: let's see who climbs."],
	]],
	"ten": [0, [
		["¡Diez segundos!", "Ten seconds!"],
	]],
	"end": [0, [
		["¡Se acabó! Final del partido.", "That's it! End of the match."],
	]],
	"quiet": [1, [
		["¡Partido muy reñido: {red} a {blue}!", "A hard-fought match: {red} to {blue}!"],
		[
			"Mucho movimiento en el sumergible, ¡alguien está por anotar!",
			"Plenty of action at the submersible, someone is about to score!",
		],
		["{leader} Falta ver la respuesta.", "{leader} Let's see the answer."],
	]],
	"leader_red": [1, [["Va ganando el rojo, {red} a {blue}.", "Red is ahead, {red} to {blue}."]]],
	"leader_blue": [1, [["Va ganando el azul, {blue} a {red}.", "Blue is ahead, {blue} to {red}."]]],
	"leader_tie": [1, [["Van empatados a {red}.", "It's level at {red}."]]],
}

var mode := Mode.VOICE
## Nombres de equipo por robot (los pone el match).
var team_names := {}
## Lo que se dijo, en orden (subtítulos y pruebas): [orador, texto].
var said: Array = []

var _scores := {}
var _clock: MatchClock
var _rng := RandomNumberGenerator.new()
var _since_line := 99.0
var _since_score := 0.0
var _last_priority := PRIORITY_LOW
var _streak_robot: Node = null
var _streak := 0
var _voices: Array[String] = []
var _used := {}
var _said_minute := false
var _said_endgame := false
var _said_ten := false
var _turn := 0


func setup(clock: MatchClock, scores: Dictionary, seed_value: int) -> void:
	_clock = clock
	_scores = scores
	_rng.seed = seed_value
	if mode == Mode.VOICE:
		_voices = _pick_voices()


func _process(delta: float) -> void:
	_since_line += delta
	if mode == Mode.OFF or _clock == null:
		return
	if _clock.phase == MatchClock.Phase.TELEOP:
		_since_score += delta
		var left := _clock.time_left
		if left <= 60.0 and not _said_minute:
			_said_minute = true
			say("one_minute", {}, PRIORITY_NORMAL)
		elif left <= 30.0 and not _said_endgame:
			_said_endgame = true
			say("endgame", {}, PRIORITY_HIGH)
		elif left <= 10.0 and not _said_ten:
			_said_ten = true
			say("ten", {}, PRIORITY_HIGH)
		elif _since_score > QUIET_SECONDS:
			_since_score = 0.0
			say("quiet", {}, PRIORITY_LOW)


## Una alianza anotó `event` con `robot` (puede ser null).
func on_scored(event: String, alliance: FieldSpec.Alliance, robot: Node) -> void:
	if not LINES.has(event):
		return
	_since_score = 0.0
	var team := String(team_names.get(robot, "")) if robot else ""
	var vars := {"team": team if not team.is_empty() else _alliance_name(alliance), "alliance": _alliance_name(alliance)}
	vars["own"] = (_scores[alliance] as AllianceScore).match_points()
	if robot != null and robot == _streak_robot:
		_streak += 1
	else:
		_streak_robot = robot
		_streak = 1
	if _streak >= 3 and robot != null and not team.is_empty():
		vars["n"] = _streak
		say("streak", vars, PRIORITY_NORMAL)
		return
	say(event, vars, PRIORITY_NORMAL)


func on_lead(alliance: int) -> void:
	if alliance == -1:
		say("tie", {}, PRIORITY_NORMAL)
	else:
		say("lead", {"alliance": _alliance_name(alliance)}, PRIORITY_HIGH)


func on_phase(phase: MatchClock.Phase) -> void:
	match phase:
		MatchClock.Phase.AUTO:
			say("auto_start", {}, PRIORITY_HIGH)
		MatchClock.Phase.TRANSITION:
			say("auto_end", {}, PRIORITY_HIGH)
		MatchClock.Phase.TELEOP:
			say("teleop_start", {}, PRIORITY_HIGH)
		MatchClock.Phase.ENDED:
			say("end", {}, PRIORITY_HIGH)


## Dice una línea de `key` si toca (pausa mínima entre líneas; lo importante interrumpe).
func say(key: String, vars: Dictionary, priority: int) -> void:
	if mode == Mode.OFF:
		return
	if _since_line < GAP and priority <= _last_priority and priority < PRIORITY_HIGH:
		return
	var entry: Array = LINES[key]
	var options: Array = entry[1]
	var pick := _pick_index(key, options.size())
	var lang := 0 if TranslationServer.get_locale().begins_with("es") else 1
	var text := _fill(String(options[pick][lang]), vars)
	# La narradora y el analista se turnan cuando la línea puede ser de cualquiera.
	var speaker := int(entry[0])
	if key in ["quiet", "tie"]:
		speaker = _turn % 2
	_turn += 1
	_since_line = 0.0
	_last_priority = priority
	said.append([SPEAKERS[speaker], text])
	line_said.emit(SPEAKERS[speaker], text)
	if mode == Mode.VOICE and _voices.is_empty():
		# En el navegador la lista de voces llega un poco después de cargar: se vuelve a pedir.
		_voices = _pick_voices()
	if mode == Mode.VOICE and not _voices.is_empty():
		var voice := _voices[speaker % _voices.size()]
		# Con una sola voz, el analista habla más grave para distinguirlos.
		var pitch := 1.0 if _voices.size() > 1 or speaker == 0 else 0.82
		DisplayServer.tts_speak(text, voice, 80, pitch, 1.12, _turn, priority >= PRIORITY_HIGH)


func stop() -> void:
	if not _voices.is_empty():
		DisplayServer.tts_stop()


func _exit_tree() -> void:
	stop()


func _fill(template: String, vars: Dictionary) -> String:
	var red := (_scores[FieldSpec.Alliance.RED] as AllianceScore).match_points()
	var blue := (_scores[FieldSpec.Alliance.BLUE] as AllianceScore).match_points()
	var all := {"red": red, "blue": blue}
	all.merge(vars, true)
	if template.contains("{leader}"):
		var key := "leader_tie" if red == blue else ("leader_red" if red > blue else "leader_blue")
		var lang := 0 if TranslationServer.get_locale().begins_with("es") else 1
		all["leader"] = String(LINES[key][1][0][lang]).format({"red": red, "blue": blue})
	return template.format(all)


## Elige una variante sin repetir la última de esa clave.
func _pick_index(key: String, count: int) -> int:
	var pick := _rng.randi() % count
	if count > 1 and pick == int(_used.get(key, -1)):
		pick = (pick + 1) % count
	_used[key] = pick
	return pick


func _alliance_name(alliance: int) -> String:
	return tr("CAST_RED") if alliance == FieldSpec.Alliance.RED else tr("CAST_BLUE")


## Voces del sistema en el idioma del juego: una para cada comentarista si hay dos.
func _pick_voices() -> Array[String]:
	var found: Array[String] = []
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return found
	var lang := "es" if TranslationServer.get_locale().begins_with("es") else "en"
	var voices := DisplayServer.tts_get_voices_for_language(lang)
	for voice: String in voices:
		if not found.has(voice):
			found.append(voice)
		if found.size() == 2:
			break
	return found
