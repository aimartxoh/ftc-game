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


## Si el programa del jugador pasa por la zona del compañero, el compañero propone quién corre
## su autónomo; con "mine" corre nuestro programa y el compañero se ajusta; con "theirs" nuestro
## robot solo se estaciona y el compañero hace su rutina completa.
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
	r.check(strategy.get("conflict", false), "el ejemplo pasa por las marcas de la alianza: se cruzan")
	r.check_eq(strategy.get("recommend", ""), "theirs", "su rutina (27 pts) conviene más que el ejemplo (13)")
	r.check(match_node._program == null, "con la recomendación, nuestro robot solo se estaciona")
	r.check(partner.auto_zone == AutoStrategy.zone_rect("own_color"), "y el compañero hace su rutina completa")
	match_node.choose_auto("mine")
	r.check(match_node._program != null, "si elijo el mío, corre mi programa")
	r.check(partner.auto_delay > 5.0 or partner.auto_hold or partner.auto_cycles == 0,
		"y el compañero se ajusta (espera, guarda la muestra o solo se estaciona)")
	r.check(String(match_node.strategy.get("change", "")).begins_with("AUTO_"), "queda dicho qué cambió")
	match_node._hud._fill_strategy()
	r.check(match_node._hud._strategy_text.text.length() > 40, "la junta de estrategia explica el acuerdo")
	r.check(match_node.needs_confirmation(), "hay que confirmar antes de empezar")
	r.check(match_node._hud._confirm_button.visible, "con el botón Confirmar")
	var enter := InputEventAction.new()
	enter.action = "start_match"
	enter.pressed = true
	match_node._unhandled_input(enter)
	r.check(match_node.clock.phase == MatchClock.Phase.PRE_MATCH, "el primer Enter confirma, no empieza")
	r.check(not match_node.needs_confirmation(), "queda confirmado")
	match_node.choose_auto("theirs")
	r.check(match_node._program != null, "ya confirmado no se cambia")
	match_node._unhandled_input(enter)
	r.check(match_node.clock.phase != MatchClock.Phase.PRE_MATCH, "el segundo Enter empieza el partido")
	match_node.queue_free()
	await r._frames(2)
	state.set("current_match", {})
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
	await r._frames(int((MatchAudio.CHANT_DELAY + 0.3) * 60.0))
	r.check(audio.cues.has("crowd_chant.ogg"), "echa porra")
	r.check(audio.cues.has("crowd_chatter.ogg"), "y se queda platicando")
	for file: String in ["crowd_roar.ogg", "crowd_chant.ogg", "crowd_chatter.ogg"]:
		r.check(ResourceLoader.exists("res://assets/audio/" + file), file + " existe")
	match_node.queue_free()
	await r._frames(2)
	return true
