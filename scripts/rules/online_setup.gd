class_name OnlineSetup
extends RefCounted
## Datos del partido amistoso en línea (sin nodos, para poder probarlo).

## Niveles de los bots rivales: débil, medio, bueno, élite.
const RIVAL_WEIGHTS := [0.15, 0.35, 0.35, 0.15]


## Lo que el otro jugador necesita de nosotros para armar el partido (`game_state` = GameState).
static func my_info(game_state: Node) -> Dictionary:
	return {"name": String(game_state.team_name), "number": String(game_state.team_number),
		"build": (game_state.season.garage.installed as Dictionary).duplicate(true),
		"program": (game_state.program as Array).duplicate(true)}


## Anfitrión (lugar 0) e invitado (lugar 1) en la roja; 2 equipos de bots en la azul.
## Con la misma semilla sale el mismo partido (los bots se arman con su generador).
static func build(host: Dictionary, guest: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var red := [
		{"number": String(host["number"]), "name": String(host["name"]), "build": host["build"], "is_player": true},
		{"number": String(guest["number"]), "name": String(guest["name"]), "build": guest["build"],
			"is_remote": true},
	]
	var blue := []
	var used := [String(host["number"]), String(guest["number"])]
	while blue.size() < 2:
		var number := str(rng.randi_range(TeamProfile.NUMBER_MIN, TeamProfile.NUMBER_MAX))
		if used.has(number):
			continue
		used.append(number)
		var team := TeamProfile.generate(rng, number, RIVAL_WEIGHTS)
		blue.append({"number": team.number, "name": team.name, "tier": team.tier, "ai": team.ai_params()})
	return {"kind": "online", "label": seed_value % 1000, "id": 0, "player_alliance": FieldSpec.Alliance.RED,
		"guest_program": guest.get("program", []),
		"teams": {FieldSpec.Alliance.RED: red, FieldSpec.Alliance.BLUE: blue}}
