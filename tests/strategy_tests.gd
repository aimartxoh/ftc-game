extends RefCounted
## Pruebas de los autónomos de la IA, el acuerdo de alianza, la dificultad y el público.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const RED := FieldSpec.Alliance.RED

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Cada equipo trae su propia rutina (de su número y nivel) y siempre la misma; entre varios
## equipos hay zonas, esperas y cantidades distintas.
func test_auto_routines_differ() -> bool:
	var zones := {}
	var cycles := {}
	for n in 40:
		var routine := AutoStrategy.routine_for(str(70000 + n), n % 4)
		zones[routine["zone"]] = true
		cycles[routine["cycles"]] = true
		r.check_eq(AutoStrategy.routine_for(str(70000 + n), n % 4), routine, "la rutina de un equipo no cambia")
	r.check(zones.size() >= 4, "hay rutinas en varias zonas (%d)" % zones.size())
	r.check(cycles.size() >= 3, "y con distintas cantidades de muestras (%d)" % cycles.size())
	var elite := AutoStrategy.routine_for("70003", TeamProfile.Tier.ELITE)
	r.check(int(elite["cycles"]) >= 3, "un equipo élite mete 3 o más en su autónomo")
	# Dos de la IA en la misma zona: el que anota menos se ajusta.
	var a := {"zone": "submersible", "alt": "near_yellow", "cycles": 3, "delay": 0.0, "park": true}
	var b := {"zone": "submersible", "alt": "", "cycles": 1, "delay": 0.0, "park": false}
	var deal := AutoStrategy.settle_pair([a, b], [TeamProfile.Tier.ELITE, TeamProfile.Tier.MID])
	r.check(deal["conflict"] and deal["yields"] == 1, "cede el que mete menos")
	r.check(b["zone"] == "submersible" and float(b["delay"]) > 0.0, "sin otra rutina, espera a que el otro termine")
	return true


## El caso del usuario: su programa cuelga un espécimen y va a la pared de la zona de observación
## por un clip; un compañero que "solo se estaciona" va justo ahí. El análisis por recorridos lo
## detecta, y para la opción 1 el compañero no se estaciona (o se queda quieto).
func test_partner_parking_blocks_clips() -> bool:
	var program: Array = AutoProgram.EXAMPLE.duplicate(true)
	program.append({"op": "lift", "value": 5.0})
	program.append({"op": "intake", "value": 0.0})
	var plan := AutoStrategy.player_plan(program, Vector2(0.6, 1.55))
	r.check_eq(int(plan["specimens"]), 1, "el plan ve el espécimen colgado")
	r.check_eq(int(plan["clips"]), 1, "y el clip de la pared")
	var park_only := {"zone": "", "alt": "", "cycles": 0, "delay": 0.0, "park": true}
	var verdict := AutoStrategy.versus_player(park_only, Vector2(-0.6, 1.55), TeamProfile.Tier.WEAK, plan)
	r.check(verdict["conflict"], "estacionarse en la zona de observación sí estorba al que toma clips")
	# Para llegar a la zona de observación cruza frente a nuestra salida: ahí se topan primero.
	r.check(AutoStrategy.place_key(verdict["hit"]["where"]) in ["PLACE_START", "PLACE_OBSERVATION"],
		"y dice dónde (%s)" % AutoStrategy.place_key(verdict["hit"]["where"]))
	var fixed := park_only.duplicate()
	var change := AutoStrategy.fit_around(fixed, Vector2(-0.6, 1.55), TeamProfile.Tier.WEAK, plan)
	r.check(change in ["AUTO_NO_PARK", "AUTO_STAY"], "el compañero ya no se estaciona ahí (%s)" % change)
	r.check(AutoStrategy.find_conflict(plan["track"],
		AutoStrategy.partner_track(fixed, Vector2(-0.6, 1.55), TeamProfile.Tier.WEAK)).is_empty(),
		"con el ajuste ya no se estorban")
	# Las amarillas junto a su salida quedan lejos, pero su canasta está de nuestro lado: al ir
	# a ella cruza frente a nuestro chamber. Si espera a que terminemos, ya no se estorban.
	var far := {"zone": "near_yellow", "alt": "", "cycles": 1, "delay": 0.0, "park": false}
	var crossing := AutoStrategy.versus_player(far, Vector2(-0.6, 1.55), TeamProfile.Tier.MID, plan)
	r.check(crossing["conflict"], "cruzar frente al chamber mientras colgamos sí estorba")
	far["delay"] = 9.0
	var none := AutoStrategy.versus_player(far, Vector2(-0.6, 1.55), TeamProfile.Tier.MID, plan)
	r.check(not none["conflict"], "esperando a que terminemos no se estorban")
	return true


## Antes de cada partido con programa y compañero, la junta muestra los datos de los dos
## autónomos y lo que daría cada opción; se elige "mine" o "theirs" (siempre, haya o no cruce) y
## se confirma. Con "theirs" nuestro programa no corre.
func test_partner_agrees_on_auto() -> bool:
	var state := r.root.get_node("GameState")
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	# Sin otra rutina: así el partido no la cambia por su versión alterna (ver AutoStrategy.for_match).
	var routine := {"zone": "own_color", "alt": "", "cycles": 3, "delay": 0.0, "park": true}
	var teams := {
		FieldSpec.Alliance.RED: [{"number": "77777", "is_player": true},
			{"number": "60002", "name": "Pumas Bots", "tier": 2, "ai": {"auto": routine, "tier": 2}}],
		FieldSpec.Alliance.BLUE: [{"number": "61111", "name": "A"}, {"number": "62222", "name": "B"}],
	}
	state.set("current_match", {"kind": "qual", "label": 4, "id": 0, "player_alliance": RED, "teams": teams})
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	var partner: RobotAI = match_node.ais[0]
	var strategy: Dictionary = match_node.strategy
	r.check(strategy.get("conflict", false), "el ejemplo y las marcas de su color se estorban")
	r.check(strategy.has("options"), "hay dos opciones con sus puntos")
	match_node.choose_auto("mine")
	r.check(match_node._program != null, "opción 1: corre mi programa")
	var mine: Dictionary = strategy["options"]["mine"]
	r.check(String(mine["change"]) != "AUTO_KEEP", "y el compañero se ajusta (%s)" % mine["change"])
	match_node.choose_auto("theirs")
	r.check(match_node._program == null, "opción 2: no corre mi programa")
	r.check(partner.auto_zone == AutoStrategy.zone_rect("own_color"), "y el compañero hace su rutina completa")
	match_node._hud._fill_strategy()
	var text: String = match_node._hud._strategy_text.text
	r.check(text.length() > 80, "la junta explica dónde se estorban y qué da cada opción")
	r.check(match_node._hud._data_labels["mine"].text.length() > 10, "con los datos de mi autónomo")
	r.check(match_node.needs_confirmation(), "hay que confirmar antes de empezar")
	r.check(match_node._hud._confirm_button.visible, "con el botón Confirmar")
	var enter := InputEventAction.new()
	enter.action = "start_match"
	enter.pressed = true
	match_node._unhandled_input(enter)
	r.check(match_node.clock.phase == MatchClock.Phase.PRE_MATCH, "el primer Enter confirma, no empieza")
	r.check(not match_node.needs_confirmation(), "queda confirmado")
	match_node.choose_auto("mine")
	r.check(match_node._program == null, "ya confirmado no se cambia")
	match_node._unhandled_input(enter)
	r.check(match_node.clock.phase != MatchClock.Phase.PRE_MATCH, "el segundo Enter empieza el partido")
	match_node.queue_free()
	await r._frames(2)
	state.set("current_match", {})
	return true


## Confirmado "mi autónomo", el compañero lo respeta en el partido real, no solo en la junta:
## antes, uno que tomaba del sumergible llegaba por la cara del chamber justo cuando el jugador
## colgaba el clip (la predicción decía que no se estorbaban).
func test_partner_respects_player_auto_on_field() -> bool:
	var state := r.root.get_node("GameState")
	state.set("program", AutoProgram.EXAMPLE.duplicate(true))
	var season: SeasonProgress = state.get("season")
	var saved_garage := season.garage
	season.garage = RobotGarage.with_build(PartsCatalog.COMPETITIVE_BUILD)
	var routine := {"zone": "submersible", "alt": "", "cycles": 4, "delay": 0.0, "park": false}
	var build: Dictionary = TeamProfile.ROBOTS[TeamProfile.Tier.ELITE][0]
	var teams := {
		FieldSpec.Alliance.RED: [{"number": "77777", "is_player": true},
			{"number": "60003", "name": "Halcones", "tier": 3,
				"ai": {"auto": routine, "tier": 3, "build": build, "driver": 1.2, "auto_skill": 1.2}}],
		FieldSpec.Alliance.BLUE: [{"number": "61111", "name": "A"}, {"number": "62222", "name": "B"}],
	}
	state.set("current_match", {"kind": "qual", "label": 1, "id": 0, "player_alliance": RED, "teams": teams})
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	match_node._audio.muted = true
	match_node.choose_auto("mine")
	match_node.confirm_auto()
	var partner: RobotAI = match_node.ais[0]
	r.check(partner.yield_to == match_node.robot and not partner.keep_out.is_empty(),
		"el compañero sabe por dónde va a pasar mi robot")
	match_node.clock.start()
	var closest := 99.0
	while match_node.clock.phase == MatchClock.Phase.AUTO:
		await r.physics_frame
		var gap: Vector3 = match_node.robot.global_position - partner.robot.global_position
		closest = minf(closest, Vector2(gap.x, gap.z).length())
	var score: AllianceScore = match_node.scores[RED]
	r.check(int(score.counts.get("high_chamber", 0)) >= 1, "mi autónomo cuelga su espécimen")
	r.check(closest > 0.6, "el compañero nunca se me acerca (%.2f m)" % closest)
	match_node.queue_free()
	await r._frames(2)
	state.set("current_match", {})
	season.garage = saved_garage
	return true


## La dificultad cambia la IA en el campo y en los partidos simulados.
func test_difficulty_changes_ai() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var team := TeamProfile.generate(rng, "71000", [0.0, 0.0, 1.0, 0.0])
	var saved := TeamProfile.difficulty
	TeamProfile.difficulty = 0
	var easy := team.ai_params()
	TeamProfile.difficulty = 2
	var hard := team.ai_params()
	TeamProfile.difficulty = saved
	r.check(float(hard["speed"]) > float(easy["speed"]), "en difícil la IA va más rápido")
	r.check(float(hard["pause"]) < float(easy["pause"]), "y descansa menos entre ciclos")
	r.check(hard.has("auto") and hard["auto"] == easy["auto"], "su rutina de autónomo no depende de la dificultad")
	return true


## Al terminar el partido el público ruge con el zumbido; al anunciar al ganador festeja, echa
## porra y luego se queda platicando.
func test_crowd_after_match() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	var audio: MatchAudio = match_node._audio
	audio.muted = true
	var clock: MatchClock = match_node.clock
	clock.start()
	clock._enter(MatchClock.Phase.TELEOP)
	clock.time_left = 0.2
	await r._frames(int((MatchAudio.ROAR_DELAY + 0.4) * 60.0))
	r.check(audio.cues.has("crowd_roar.ogg"), "el público ruge al terminar")
	audio.play_cheer()
	r.check(audio.cues.has("crowd_cheer.ogg"), "festeja al anunciar al ganador")
	audio.muted = false  # para que el pabellón reciba su volumen (en headless no suena nada)
	audio.play_cheer()
	await r._frames(int((MatchAudio.MURMUR_BACK + 0.3) * 60.0))
	var venue := r.root.get_node("VenueAmbience")
	r.check(float(venue.get("target_db")) >= float(venue.get("FIELD_DB")), "y vuelve el murmullo del pabellón")
	r.check(audio.cues.has("celebrate_clapping"), "con aplausos para las dos alianzas")
	venue.call("celebrate", "ovation")
	r.check(venue.get("last_celebration") == "ovation", "los logros se ovacionan")
	venue.call("set_lobby", -14.0, 0.1)
	r.check(float(venue.get("lobby_db")) == -14.0, "el ambiente del pit se puede subir")
	venue.call("set_lobby", -60.0, 0.1)
	audio.muted = true
	for file: String in ["crowd_roar.ogg", "crowd_cheer.ogg", "crowd_murmur.ogg", "crowd_cheer_loop.ogg",
			"crowd_swell.ogg", "venue_lobby.ogg", "crowd_ovation.ogg", "crowd_clapping.ogg"]:
		r.check(ResourceLoader.exists("res://assets/audio/" + file), file + " existe")
	match_node.queue_free()
	await r._frames(2)
	return true


## A medio partido: murmullo de fondo desde el autónomo, festejo del público al anotar y
## comentaristas que narran canastas, especímenes, rachas y cambios de líder (subtítulos; la voz
## del sistema no existe en headless).
func test_commentary_and_crowd_during_match() -> bool:
	var match_node: Node3D = (load(MATCH_SCENE) as PackedScene).instantiate()
	r.root.add_child(match_node)
	await r._frames(3)
	var audio: MatchAudio = match_node._audio
	audio.muted = true
	var cast: MatchCommentary = match_node.commentary
	cast.mode = MatchCommentary.Mode.SUBTITLES
	match_node.clock.start()
	await r._frames(2)
	r.check(audio.cues.has("crowd_cheer_loop.ogg"), "el público festeja de fondo desde el autónomo")
	r.check(cast.said.size() >= 1, "los comentaristas abren el partido")
	var player: Robot = match_node.robot
	var name := String(cast.team_names[player])
	cast._since_line = 99.0
	match_node._add_points(RED, "high_basket", false, player)
	r.check(String(cast.said[-1][1]).contains(name), "narra la canasta con el nombre del equipo (%s)" % name)
	r.check(audio.cues.any(func(cue: String) -> bool: return cue.begins_with("crowd_pop_")), "y el público festeja")
	cast._since_line = 99.0
	match_node._add_points(RED, "high_chamber", false, player)
	var said: String = cast.said[-1][1]
	r.check(said.contains("barra") or said.contains("chamber") or said.contains("Clip") or said.contains("clip"),
		"narra el espécimen colgado")
	cast._since_line = 99.0
	match_node._add_points(RED, "high_basket", false, player)
	r.check(String(cast.said[-1][1]).contains("3"), "a la tercera seguida habla de la racha")
	var lines := cast.said.size()
	cast._since_line = 99.0
	cast.on_lead(FieldSpec.Alliance.BLUE)
	r.check(cast.said.size() == lines + 1, "comenta el cambio de líder")
	cast.mode = MatchCommentary.Mode.OFF
	cast.say("end", {}, MatchCommentary.PRIORITY_HIGH)
	r.check(cast.said.size() == lines + 1, "apagados no dicen nada")
	match_node.queue_free()
	await r._frames(2)
	return true
