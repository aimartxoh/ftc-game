extends RefCounted
## Pruebas del torneo, la temporada, el gancho, las faltas, los controles del piso y la
## configuración de controles. Las corre tests/test_runner.gd (comparten sus ayudas).

const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"
const MATCH_SCENE := "res://scenes/match/match.tscn"
const HUB_SCENE := "res://scenes/season/season_hub.tscn"
const RED := FieldSpec.Alliance.RED

## El runner (SceneTree): check, check_eq, _frames, _load_match, root...
var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Juega un evento completo con resultados inventados: siempre gana (o siempre pierde) el jugador.
func _play_event(season: SeasonProgress, player_wins: bool) -> Tournament:
	var t := season.current_tournament()
	var guard := 0
	while t.phase != Tournament.Phase.DONE and guard < 60:
		guard += 1
		match t.phase:
			Tournament.Phase.QUALS:
				var ours := "red" if t.player_match["red"].has(t.player) else "blue"
				var theirs := "blue" if ours == "red" else "red"
				var result := {}
				for color: String in ["red", "blue"]:
					var mine := color == ours
					var points := 300 if mine == player_wins else 10
					result[color + "_score"] = points
					result[color + "_points"] = points
					result[color + "_auto"] = 40 if mine else 0
					result[color + "_ascent"] = 30 if mine else 0
				r.check(result[ours + "_score"] != result[theirs + "_score"], "partido simulado sin empate")
				t.record_qual(result)
			Tournament.Phase.SELECTION:
				var state := t.advance_selection()
				if state == "pick":
					for idx: int in t.rankings():
						if idx != t.player and t.can_be_invited(idx) and t.player_pick(idx):
							break
				elif state == "invited":
					t.player_answer(true)
			Tournament.Phase.PLAYOFFS:
				var next := t.next_playoff()
				if not next.is_empty():
					var ours_red: bool = next["red"] == t.player_alliance()
					var win := 300 if player_wins else 10
					var lose := 10 if player_wins else 300
					t.record_playoff(next["id"], win if ours_red else lose, lose if ours_red else win)
			Tournament.Phase.FINALS:
				var final := t.next_final()
				t.record_final(final["id"], 300 if player_wins else 10, 10 if player_wins else 300)
	return t


func test_season_qualifies_on_rank() -> bool:
	var season := SeasonProgress.new()
	r.check(season.is_playable(), "la temporada 1 se puede jugar")
	var t := season.current_tournament()
	r.check(t.teams.size() >= 21 and t.teams.size() <= 27, "el regional tiene unos 24 equipos (%d)" % t.teams.size())
	r.check_eq(t.qual_count(), 5, "5 partidos de clasificación en el regional")
	r.check_eq(t.alliance_count(), 6, "el regional tiene 6 alianzas (12 equipos a playoffs, como el regional real)")
	r.check_eq(t.bracket().size(), 10, "10 partidos de doble eliminación")
	r.check_eq(t.bracket()[2][1], ["S", 1], "la alianza 1 descansa y espera al ganador del 1")
	t = _play_event(season, true)
	r.check_eq(t.rank_of(t.player), 1, "ganando todo queda primero en la tabla")
	r.check_eq(t.player_finish(), "FINISH_WINNER", "y su alianza gana los playoffs")
	r.check(t.player_advanced(), "la alianza ganadora pasa al nacional")
	var summary := season.finish_event()
	r.check(summary["advanced"] and season.qualified, "queda clasificado")
	r.check(season.choice_pending, "con regionales por delante puede elegir practicar o ir al nacional")
	season.choose_practice()
	r.check(season.practice and season.regional == 1, "el regional 2 es de práctica")
	_play_event(season, false)
	season.finish_event()
	r.check(season.qualified, "perder el regional de práctica no quita el pase")
	season.choose_nationals()
	r.check_eq(season.stage, SeasonProgress.Stage.NATIONAL, "no presentarse al regional 3 e ir al nacional")
	t = season.current_tournament()
	r.check(t.teams.size() >= 21 and t.teams.size() <= 27, "el nacional tiene unos 24 equipos")
	r.check_eq(t.alliance_count(), 6, "el nacional tiene 6 alianzas")
	r.check_eq(t.qual_count(), 5, "y 5 partidos de clasificación")
	_play_event(season, true)
	season.finish_event()
	r.check_eq(season.stage, SeasonProgress.Stage.WORLDS, "las alianzas finalistas del nacional van al mundial")
	t = season.current_tournament()
	r.check_eq(t.teams.size(), 64, "en el mundial jugamos una división de 64 (de 256)")
	t = _play_event(season, true)
	r.check_eq(t.player_finish(), "FINISH_WORLD_CHAMPION", "ganando todo son campeones del mundo")
	season.finish_event()
	r.check(season.stage == SeasonProgress.Stage.DONE and season.world_champion, "tras el mundial termina la temporada")
	season.next_season()
	r.check_eq(season.season, 1, "empieza la temporada 2")
	r.check(not season.is_playable(), "el campo de la temporada 2 aún no está construido")
	return true


func test_season_award_and_elimination() -> bool:
	var out := SeasonProgress.new()
	for i in SeasonProgress.REGIONALS:
		var t := _play_event(out, false)
		r.check_eq(t.rank_of(t.player), t.teams.size(), "perdiendo todo queda último en el regional %d" % (i + 1))
		var summary := out.finish_event()
		r.check(not summary["advanced"], "solo pasan la alianza campeona y la finalista (los premios no dan pase)")
	r.check_eq(out.stage, SeasonProgress.Stage.DONE, "sin clasificar en 3 regionales termina la temporada")
	r.check(not out.finished_worlds, "no llegó al mundial")
	return true


func test_season_save_load() -> bool:
	var season := SeasonProgress.new()
	season.program = AutoProgram.EXAMPLE.duplicate(true)
	var t := season.current_tournament()
	var first_round := t.player_match.duplicate(true)
	var path := "user://test_season.cfg"
	r.check_eq(season.save(path), OK, "se guarda el progreso")
	var loaded := SeasonProgress.load_or_new(path)
	r.check(loaded.tournament != null, "se guarda el torneo en curso")
	r.check_eq(loaded.tournament.player_match["red"], first_round["red"], "con el mismo calendario")
	r.check_eq(loaded.program.size(), AutoProgram.EXAMPLE.size(), "y el programa del autónomo")
	r.check_eq(loaded.tournament.teams.size(), season.tournament.teams.size(), "y todos los equipos")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return true


## Playoffs de doble eliminación con 4 alianzas: a la final se llega sin perder o desde abajo,
## y si gana quien viene de abajo se juega otra final.
func test_double_elimination() -> bool:
	var t := Tournament.new()
	for i in 8:
		var team := TeamProfile.new()
		team.number = str(100 + i)
		t.teams.append(team)
	t.player = 7
	t.alliances = [[0, 1], [2, 3], [4, 5], [6, 7]]
	t.phase = Tournament.Phase.PLAYOFFS
	# El jugador (alianza 4) pierde el primero y gana todo lo demás, también la final.
	var played: Array[int] = []
	var guard := 0
	while t.phase == Tournament.Phase.PLAYOFFS and guard < 20:
		guard += 1
		var next := t.next_playoff()
		if next.is_empty():
			break
		played.append(int(next["id"]))
		var ours_red: bool = next["red"] == 4
		var win: bool = next["id"] != 1
		t.record_playoff(next["id"], 50 if win == ours_red else 10, 10 if win == ours_red else 50)
	r.check_eq(played, [1, 3, 5, 6, 7], "pierde el 1 y sube por abajo: 3, 5, final y final extra")
	r.check_eq(t.champion, 4, "la alianza 4 gana el evento con una derrota")
	r.check_eq(t.phase, Tournament.Phase.DONE, "y el evento termina con premios")
	r.check_eq(t.awards.size(), mini(Tournament.AWARDS.size(), t.teams.size()), "se entregan los premios (uno por equipo)")
	return true


## La selección de alianzas sigue la tabla: el 1.º lidera la alianza 1; si te invitan y
## rechazas, ya no te pueden invitar.
func test_alliance_selection() -> bool:
	var season := SeasonProgress.new()
	var t := season.current_tournament()
	for i in t.qual_count():
		t.record_qual(t.simulate_match(t.player_match["red"], t.player_match["blue"]))
	r.check_eq(t.phase, Tournament.Phase.SELECTION, "tras la clasificación sigue la selección")
	t.advance_selection()
	r.check_eq(t.alliances[0][0], t.rankings()[0], "el primero de la tabla lidera la alianza 1")
	var declined_once := false
	var guard := 0
	while t.phase == Tournament.Phase.SELECTION and guard < 40:
		guard += 1
		var state := t.advance_selection()
		if state == "invited" and not declined_once:
			declined_once = true
			t.player_answer(false)
			r.check(not t.can_be_invited(t.player), "quien rechaza ya no puede ser invitado")
		elif state == "invited":
			t.player_answer(true)
		elif state == "pick":
			for idx: int in t.rankings():
				if idx != t.player and t.can_be_invited(idx) and t.player_pick(idx):
					break
	r.check_eq(t.phase, Tournament.Phase.PLAYOFFS, "la selección termina")
	var teams_in := 0
	for alliance: Array in t.alliances:
		r.check_eq(alliance.size(), 2, "cada alianza tiene 2 equipos")
		teams_in += alliance.size()
	r.check_eq(teams_in, 12, "12 equipos en playoffs")
	return true


## Los niveles de equipo se notan: los de élite hacen mucho más que los débiles.
func test_team_tiers() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var weak := TeamProfile.generate(rng, "1", [1.0, 0.0, 0.0, 0.0])
	var elite := TeamProfile.generate(rng, "2", [0.0, 0.0, 0.0, 1.0])
	var weak_sum := 0
	var elite_sum := 0
	for i in 50:
		weak_sum += int(weak.simulate(rng)["points"])
		elite_sum += int(elite.simulate(rng)["points"])
	var text := "un equipo de élite hace más del triple que uno débil (%d vs %d)" % [elite_sum, weak_sum]
	r.check(elite_sum > weak_sum * 3, text)
	r.check(elite.ai_params()["speed"] > weak.ai_params()["speed"], "y su robot va más rápido en el campo")
	return true


## Colgarse con el gancho trasero usando solo las teclas (T sube, G baja), como un jugador.
func test_hook_hang_with_keys() -> bool:
	var match_node: Node3D = await r._load_match()
	var robot: Robot = match_node.robot
	var rung_x := FieldSpec.rung_x(RED)
	robot.global_position = Vector3(rung_x + 0.7, 0, 0.1)
	robot.rotation.y = -PI * 0.5  # de espaldas a la barra
	match_node.clock.start()
	match_node.clock._enter(MatchClock.Phase.TELEOP)
	await r._frames(3)
	var high_enough := func() -> bool: return robot.hook.tip_position().y > FieldSpec.HIGH_RUNG_TOP + 0.05
	await r._hold_until("hook_up", high_enough, 3.0)
	r.check_eq(robot.hint_key(), "HINT_HOOK_BACK", "el HUD dice que retroceda")
	# En la cámara de transmisión, W aleja el robot de la cámara (hacia la barra).
	await r._hold_until("move_forward", func() -> bool: return absf(robot.hook.tip_position().x - rung_x) < 0.02, 6.0, 0.4)
	await r._frames(20)
	r.check_eq(robot.hint_key(), "HINT_HOOK_LOWER", "con el gancho sobre la barra dice que lo baje")
	await r._hold_until("hook_down", func() -> bool: return robot.hook.is_hanging(), 3.0)
	await r._frames(120)
	r.check_eq(robot.hook.hung_level, 3, "colgado de la barra alta = nivel 3")
	r.check(robot.global_position.y > FieldSpec.LOW_RUNG_TOP, "el robot queda por encima de la barra baja")
	match_node.clock._enter(MatchClock.Phase.ENDED)
	r.check_eq((match_node.scores[RED] as AllianceScore).counts.get("ascent_3", 0), 1, "suma el ascenso nivel 3")
	match_node.queue_free()
	await r._frames(2)
	return true


## Un robot de la IA con plan de colgarse alto lo hace en los últimos segundos.
func test_ai_ascends() -> bool:
	var match_node: Node3D = await r._load_match()
	match_node._audio.muted = true
	var ai: RobotAI = match_node.ais[1]  # un robot azul: su barra está del lado -X
	ai.endgame = AiEndgame.new(ai, "ascent_3", true, 0.27)
	var clock: MatchClock = match_node.clock
	clock.start()
	clock._enter(MatchClock.Phase.TELEOP)
	clock.time_left = 31.0
	while clock.phase == MatchClock.Phase.TELEOP:
		await r.physics_frame
	r.check_eq(ai.robot.hook.hung_level, 3, "la IA se cuelga de su barra alta (nivel 3)")
	r.check(ai.robot.global_position.x < 0.0, "del lado de su alianza")
	match_node.queue_free()
	await r._frames(2)
	return true


## En el autónomo los controles están en el piso; al oír "drivers, pick up your controllers"
## cada driver se agacha y lo toma, y el control pasa a sus manos sin saltos.
func test_controllers_picked_up() -> bool:
	var match_node: Node3D = await r._load_match()
	match_node._audio.muted = true
	var drivers: Array[Person] = []
	for person: Person in match_node._venue.people:
		if person._controller != null:
			drivers.append(person)
	r.check_eq(drivers.size(), 8, "8 drivers con control")
	var on_floor := 0
	for person: Person in drivers:
		if person.controller_state == Person.Controller.ON_FLOOR and person._controller.position.y < 0.1:
			on_floor += 1
	r.check_eq(on_floor, 8, "antes del partido y en el autónomo el control está en el piso")
	var clock: MatchClock = match_node.clock
	clock.start()
	clock._enter(MatchClock.Phase.TRANSITION)
	clock.time_left = MatchAudio.ANNOUNCE_AT + 0.1
	var last := {}
	var biggest_jump := 0.0
	for i in 60 * 3:
		await r.process_frame
		for person: Person in drivers:
			var p: Vector3 = person._controller.global_position
			if last.has(person):
				biggest_jump = maxf(biggest_jump, p.distance_to(last[person]))
			last[person] = p
	var held := 0
	for person: Person in drivers:
		var hands := person.to_global(person._hands_local())
		if person.controller_state == Person.Controller.HELD and person._controller.global_position.distance_to(hands) < 0.02:
			held += 1
	r.check_eq(held, 8, "los 8 drivers terminan con el control en las manos")
	r.check(biggest_jump < 0.08, "el control nunca salta (máx. %.3f m por frame)" % biggest_jump)
	match_node.queue_free()
	await r._frames(2)
	return true


## Faltas: inmovilizar a un rival más de 5 s y meterse en su zona de observación. No se ven
## durante el partido; al final le dan puntos a la otra alianza.
func test_fouls() -> bool:
	var match_node: Node3D = await r._load_match()
	var clock: MatchClock = match_node.clock
	clock.start()
	clock._enter(MatchClock.Phase.TELEOP)
	var red: Robot = match_node.robot
	var blue: Robot = match_node.robots[2]
	match_node.ais.clear()  # aquí manejamos nosotros los robots
	# La roja (jugador, sin teclas) queda contra el sumergible y la azul la sigue empujando: la falta es de la azul.
	blue.global_position = Vector3(0.0, 0.0, FieldSpec.HALF - 0.25)
	red.global_position = Vector3(0.0, 0.0, FieldSpec.HALF - 0.68)
	for i in 60 * 6:
		blue.drive_input = Vector2(0, -1)  # hacia el centro (vista azul)
		blue.turn_input = 0.0
		await r.physics_frame
	for i in 60 * 6:
		blue.drive_input = Vector2(0, -1)
		await r.physics_frame
	r.check(match_node.referee.count(FieldSpec.Alliance.BLUE, FoulReferee.Kind.MINOR) >= 1,
		"inmovilizar más de 5 s es falta menor")
	var blue_score: AllianceScore = match_node.scores[FieldSpec.Alliance.BLUE]
	var red_score: AllianceScore = match_node.scores[RED]
	r.check_eq(red_score.foul_points, 0, "durante el partido no se suman")
	var before: int = match_node.referee.fouls.size()
	red.global_position = FieldSpec.observation_zone_center(FieldSpec.Alliance.BLUE)
	await r._frames(5)
	r.check(match_node.referee.fouls.size() > before, "meterse en la zona de observación rival es falta")
	match_node._apply_fouls()
	r.check(blue_score.foul_points >= 5, "la azul recibe los puntos de la falta de la roja")
	r.check(red_score.foul_points >= 5, "la roja recibe los puntos de la falta de la azul")
	match_node.queue_free()
	await r._frames(2)
	return true


## El jugador no siempre es la alianza roja: con el calendario puede tocarle la azul.
## El mismo programa del autónomo sirve (el campo es simétrico).
func test_player_on_blue_alliance() -> bool:
	var state := r.root.get_node("GameState")
	var previous: Array = state.get("program")
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var partner := TeamProfile.generate(rng, "12345", [0.0, 1.0, 0.0, 0.0])
	state.set("current_match", {"kind": "qual", "label": 1, "id": 0, "player_alliance": FieldSpec.Alliance.BLUE,
		"teams": {
			FieldSpec.Alliance.BLUE: [{"number": "90417", "is_player": true}, {"number": "12345", "ai": partner.ai_params()}],
			FieldSpec.Alliance.RED: [
				{"number": "22222", "ai": partner.ai_params()}, {"number": "33333", "ai": partner.ai_params()},
			],
		}})
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	var robot: Robot = match_node.robot
	r.check_eq(robot.alliance, FieldSpec.Alliance.BLUE, "el jugador maneja un robot azul")
	r.check(robot.global_position.z < 0.0, "que sale del lado azul")
	r.check(match_node._venue.player_driver.global_position.z < 0.0, "y su driver está en la estación azul")
	match_node.clock.start()
	while match_node.clock.phase == MatchClock.Phase.AUTO:
		await r.physics_frame
	var blue: AllianceScore = match_node.scores[FieldSpec.Alliance.BLUE]
	r.check_eq(blue.counts.get("high_chamber", 0), 1, "el autónomo de ejemplo cuelga el espécimen en la barra azul")
	state.set("current_match", {})
	state.set("program", previous)
	match_node.queue_free()
	await r._frames(2)
	return true


## Reasignar controles: la tecla nueva mueve el robot, la vieja se intercambia, y se guarda.
func test_rebind_controls() -> bool:
	var game_input := r.root.get_node("GameInput")
	r.check_eq(JOY_BUTTON_DPAD_UP, 11, "la cruceta arriba es el botón 11 (textos del control)")
	var press_h := InputEventKey.new()
	press_h.physical_keycode = KEY_H
	press_h.pressed = true
	r.check(game_input.rebind("hook_up", "key", press_h), "se reasigna Subir gancho a H")
	r.check_eq(game_input.binding_text("hook_up", "key"), "H", "el texto dice H")
	r.check(InputMap.action_has_event("hook_up", _key_event(KEY_H)), "H ya activa la acción")
	var press_w := InputEventKey.new()
	press_w.physical_keycode = KEY_W
	press_w.pressed = true
	game_input.rebind("hook_up", "key", press_w)
	r.check_eq(game_input.binding_text("move_forward", "key"), "H", "si otra acción usaba W, se intercambian")
	r.check(not game_input.rebind("hook_up", "pad", press_w), "una tecla no va en la columna del control")
	r.check(game_input.controls_summary("key").contains("W"), "el HUD muestra las teclas actuales")
	var screen: Control = (load("res://scenes/menu/controls_settings.tscn") as PackedScene).instantiate()
	r.root.add_child(screen)
	await r._frames(3)
	screen._start_waiting("intake", "key")
	var press_j := InputEventKey.new()
	press_j.physical_keycode = KEY_J
	press_j.pressed = true
	screen._input(press_j)
	r.check_eq(game_input.binding_text("intake", "key"), "J", "en Configuración se cambia con un clic y una tecla")
	screen.queue_free()
	game_input.reset_defaults()
	r.check_eq(game_input.binding_text("hook_up", "key"), "T", "restablecer vuelve a T")
	await r._frames(2)
	return true


func _key_event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	return event


## La pantalla del evento cambia con la fase: próximo partido, selección de alianzas (elegir o
## aceptar), playoffs y premios.
func test_event_screen_phases() -> bool:
	var state := r.root.get_node("GameState")
	var saved: SeasonProgress = state.get("season")
	var season := SeasonProgress.new()
	state.set("season", season)
	var t := season.current_tournament()
	var hub: Control = (load(HUB_SCENE) as PackedScene).instantiate()
	r.root.add_child(hub)
	await r._frames(3)
	r.check_eq(hub.next_button.text, "BTN_GO_ENGINEERING", "antes del primer partido: taller de ingeniería")
	state.finish_engineering()
	hub._build()
	await r._frames(2)
	r.check_eq(hub.next_button.text, "BTN_PLAY_MATCH", "después del taller: programar y jugar")
	var setup: Dictionary = state.match_setup()
	r.check(setup["teams"][setup["player_alliance"]][0]["is_player"], "el jugador es el lugar 0 de su alianza")
	for i in t.qual_count():
		t.record_qual(t.simulate_match(t.player_match["red"], t.player_match["blue"]))
	hub._build()
	await r._frames(3)
	var selection_state := t.selection_state()
	r.check(t.phase != Tournament.Phase.QUALS, "tras sus partidos termina la clasificación")
	if selection_state == "pick" or selection_state == "invited":
		r.check_eq(hub.next_button.text, "BTN_WAIT_SELECTION", "mientras elige, no se puede seguir")
	var guard := 0
	while t.phase == Tournament.Phase.SELECTION and guard < 30:
		guard += 1
		var s2 := t.advance_selection()
		if s2 == "invited":
			t.player_answer(true)
		elif s2 == "pick":
			for idx: int in t.rankings():
				if idx != t.player and t.can_be_invited(idx) and t.player_pick(idx):
					break
	hub._build()
	await r._frames(3)
	var playoff_steps := ["BTN_PLAY_MATCH", "BTN_SIM_PLAYOFFS", "BTN_CONTINUE"]
	r.check(hub.next_button.text in playoff_steps, "en playoffs se juega o se simula")
	guard = 0
	while t.phase != Tournament.Phase.DONE and guard < 20:
		guard += 1
		var next := t.next_playoff()
		if next.is_empty():
			break
		t.record_playoff(next["id"], 100, 50)
	hub._build()
	await r._frames(3)
	r.check_eq(hub.next_button.text, "BTN_CONTINUE", "al terminar se ven los premios y se continúa")
	hub.next_step()
	await r._frames(3)
	r.check(season.results.size() == 1, "el evento queda en los resultados de la temporada")
	hub.queue_free()
	state.set("season", saved)
	await r._frames(2)
	return true
