extends RefCounted
## Pruebas del partido en línea sin red (2026-12-18). La conexión real entre dos procesos la
## prueba `tests/tools/online_peer.gd` (también en el CI) y entre dos navegadores
## `tests/tools/web_online_test.py`.

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## El anfitrión y el invitado en la roja con sus robots; 2 bots distintos en la azul; misma semilla,
## mismo partido.
func test_online_setup() -> bool:
	var host := {"name": "Uno", "number": "61001", "build": PartsCatalog.COMPETITIVE_BUILD, "program": []}
	var guest := {"name": "Dos", "number": "61002", "build": PartsCatalog.BASE_BUILD, "program": [{"op": "wait"}]}
	var setup := OnlineSetup.build(host, guest, 77)
	var red: Array = setup["teams"][FieldSpec.Alliance.RED]
	var blue: Array = setup["teams"][FieldSpec.Alliance.BLUE]
	r.check_eq(red.size(), 2, "dos personas en la roja")
	r.check(bool(red[0]["is_player"]) and bool(red[1]["is_remote"]), "anfitrión en el lugar 0, invitado en el 1")
	r.check_eq(String(red[1]["number"]), "61002", "el invitado con su número")
	r.check_eq(blue.size(), 2, "dos bots en la azul")
	r.check(blue[0]["number"] != blue[1]["number"] and not ["61001", "61002"].has(blue[0]["number"]),
		"números de los bots distintos")
	r.check(blue[0].has("ai") and not (blue[0]["ai"] as Dictionary).get("build", {}).is_empty(),
		"los bots arman su robot")
	r.check_eq((setup["guest_program"] as Array).size(), 1, "viaja el programa del invitado")
	r.check_eq(OnlineSetup.build(host, guest, 77), setup, "misma semilla, mismo partido")
	return true


## El reloj del invitado sigue al del anfitrión y nunca regresa a un periodo anterior.
func test_clock_follows_host() -> bool:
	var clock := MatchClock.new()
	var seen: Array = []
	clock.phase_changed.connect(func(p: MatchClock.Phase) -> void: seen.append(p))
	clock.sync(MatchClock.Phase.AUTO, 29.0)
	r.check_eq(clock.phase, MatchClock.Phase.AUTO, "entra al autónomo con el anfitrión")
	r.check_eq(clock.time_left, 29.0, "con su tiempo")
	clock.sync(MatchClock.Phase.AUTO, 28.9)
	r.check_eq(clock.time_left, 29.0, "un desfase pequeño no se corrige (sin brincos)")
	clock.sync(MatchClock.Phase.TELEOP, 100.0)
	clock.sync(MatchClock.Phase.TRANSITION, 3.0)
	r.check_eq(clock.phase, MatchClock.Phase.TELEOP, "una foto vieja no lo regresa")
	r.check_eq(seen, [MatchClock.Phase.AUTO, MatchClock.Phase.TELEOP], "avisos de cada cambio, una vez")
	return true


## El marcador completo viaja y se reconstruye igual (con faltas y conteos para el desglose).
func test_scores_travel() -> bool:
	var red := AllianceScore.new()
	red.add("high_basket", true)
	red.add("ascent_2", false)
	red.add_opponent_fouls(1, 0)
	var data := MatchNet.scores_dict({FieldSpec.Alliance.RED: red, FieldSpec.Alliance.BLUE: AllianceScore.new()})
	var copy := {FieldSpec.Alliance.RED: AllianceScore.new(), FieldSpec.Alliance.BLUE: AllianceScore.new()}
	MatchNet.apply_scores(copy, bytes_to_var(var_to_bytes(data)))  # como llega por la red
	r.check_eq((copy[FieldSpec.Alliance.RED] as AllianceScore).total(), red.total(), "mismo total")
	r.check_eq((copy[FieldSpec.Alliance.RED] as AllianceScore).endgame_points(), red.endgame_points(),
		"mismo final")
	return true
