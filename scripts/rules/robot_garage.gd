class_name RobotGarage
extends RefCounted
## Dinero, piezas e inventario del equipo durante la temporada (taller de ingeniería).
## - `installed`: robot confirmado (el que compite). `working`: lo que se está armando en el taller.
## - El dinero solo se descuenta al confirmar los cambios. Una pieza que ya es tuya no se vuelve
##   a pagar: quitarla la manda al inventario (sin reembolso) y se puede volver a montar gratis,
##   en el mismo lugar o en otro.
## - Premios en dinero al terminar cada evento (ver `prize_for`).

## Premio por cómo terminó el evento (pedido del usuario; los montos son suyos).
const PRIZE_FINISH := {
	"FINISH_WORLD_CHAMPION": 1500, "FINISH_DIVISION_CHAMPION": 1500, "FINISH_WINNER": 1500,
	"FINISH_FINALIST": 1000, "FINISH_ELIMINATED": 500, "FINISH_NO_PLAYOFFS": 250,
}
## Cada premio de jueces suma esto aparte (se acumula con el lugar: los jueces premian otra cosa).
const PRIZE_AWARD := 750
## Ajustes nuestros: el regional de práctica paga la mitad (si no, conviene repetir regionales
## solo por dinero) y los eventos más difíciles pagan más.
const PRIZE_MULTIPLIER := {"practice": 0.5, "regional": 1.0, "national": 1.5, "worlds": 2.0}

## Si se pone una pieza del brazo del otro lado, el brazo entero (elevador, corredera, garra) se
## pasa a ese lado; `arm_moved` lo avisa a la pantalla.
var arm_moved := false
var money := PartsCatalog.START_MONEY
## Piezas compradas: {id: cantidad}.
var owned := {"drive_traction": 1}
var installed := PartsCatalog.BASE_BUILD.duplicate()
var working := PartsCatalog.BASE_BUILD.duplicate()
## Evento para el que ya se pasó por el taller (no se vuelve a pedir antes de programar).
var engineered_event := ""
## Piezas desbloqueadas (nivel más alto alcanzado, ver PartsCatalog.TIER_EVENTS) y el que ya se vio
## en el taller (para avisar de piezas nuevas).
var unlocked_tier := 0
## Lugares (sockets) del robot confirmado con piezas rotas en un choque del último partido.
## Hay que repararlas en el pit (taller) antes del siguiente partido.
var damaged: Array = []
var seen_tier := 0
## Evento que ya estaba empezado cuando apareció el taller (guardados viejos): se abre una vez igual.
var unlocked_event := ""


static func with_build(build: Dictionary) -> RobotGarage:
	var garage := RobotGarage.new()
	garage.owned = {}
	for socket: String in build:
		garage.owned[build[socket]] = int(garage.owned.get(build[socket], 0)) + 1
	garage.installed = build.duplicate()
	garage.working = build.duplicate()
	return garage


func stats() -> RobotStats:
	return PartsCatalog.stats_for(installed)


func working_stats() -> RobotStats:
	return PartsCatalog.stats_for(working)


static func _counts(build: Dictionary) -> Dictionary:
	var counts := {}
	for socket: String in build:
		counts[build[socket]] = int(counts.get(build[socket], 0)) + 1
	return counts


## Piezas tuyas que no están montadas en lo que se está armando: {id: cantidad}.
func inventory() -> Dictionary:
	var used := _counts(working)
	var free := {}
	for id: String in owned:
		var left := int(owned[id]) - int(used.get(id, 0))
		if left > 0:
			free[id] = left
	return free


## Piezas que habría que comprar para confirmar: {id: cantidad}.
func purchases() -> Dictionary:
	var used := _counts(working)
	var buy := {}
	for id: String in used:
		var missing := int(used[id]) - int(owned.get(id, 0))
		if missing > 0:
			buy[id] = missing
	return buy


func pending_cost() -> int:
	var total := 0
	var buy := purchases()
	for id: String in buy:
		total += int(PartsCatalog.part(id)["price"]) * int(buy[id])
	return total


func has_changes() -> bool:
	return working != installed


## Cuánto cuesta montar `id` en `socket` ahora (0 si hay una en el inventario).
func cost_to_install(id: String) -> int:
	return 0 if inventory().has(id) else int(PartsCatalog.part(id).get("price", 0))


## Monta `id` en `socket` del robot en armado. Devuelve "" o la clave del motivo para no hacerlo.
func is_unlocked(id: String) -> bool:
	return PartsCatalog.tier_of(id) <= unlocked_tier or owned.has(id)


## Sube el nivel de piezas desbloqueadas (nunca baja).
func unlock(tier: int) -> void:
	unlocked_tier = maxi(unlocked_tier, tier)


func install(socket: String, id: String) -> String:
	arm_moved = false
	if not damaged.is_empty():
		return "RULE_DAMAGED"
	if not is_unlocked(id):
		return "RULE_LOCKED"
	var base := working
	var reason := PartsCatalog.check_install(base, socket, id)
	if reason == "RULE_ARM_ONE_SIDE":
		base = PartsCatalog.arm_moved_to(working, socket.get_slice("_", 0))
		reason = PartsCatalog.check_install(base, socket, id)
		arm_moved = reason.is_empty()
	if not reason.is_empty():
		return reason
	var before := working.duplicate()
	working = base.duplicate()
	working[socket] = id
	if pending_cost() > money:
		working = before
		return "RULE_MONEY"
	return ""


## Pasa la pieza de `socket` a su lugar espejo (adelante ↔ atrás, izquierda ↔ derecha); no cuesta.
func move(socket: String) -> String:
	if not damaged.is_empty():
		return "RULE_DAMAGED"
	var result := PartsCatalog.moved(working, socket)
	if not String(result["reason"]).is_empty():
		return result["reason"]
	working = result["build"]
	return ""


func remove(socket: String) -> String:
	if not working.has(socket):
		return "RULE_UNKNOWN"
	if not damaged.is_empty():
		return "RULE_DAMAGED"
	var reason := PartsCatalog.check_remove(working, socket)
	if reason.is_empty():
		working.erase(socket)
	return reason


## Piezas que se rompieron en un partido (solo cuentan las que el robot tiene montadas).
func damage(sockets: Array) -> void:
	for socket: String in sockets:
		if installed.has(socket) and not damaged.has(socket):
			damaged.append(socket)


func repair_cost() -> int:
	var cost := 0
	for socket: String in damaged:
		cost += RobotDamage.repair_cost(String(installed.get(socket, "")))
	return cost


## Repara todo en el pit. Si no alcanza el dinero, otro equipo presta las refacciones (así se
## ayudan los equipos en los pits de FTC) y no cuesta nada. Devuelve lo que se pagó.
func repair() -> int:
	var cost := repair_cost()
	if cost > money:
		cost = 0
	money -= cost
	damaged.clear()
	return cost


## Paga lo nuevo y deja el robot armado como el que compite.
func confirm() -> bool:
	var cost := pending_cost()
	if cost > money:
		return false
	var buy := purchases()
	for id: String in buy:
		owned[id] = int(owned.get(id, 0)) + int(buy[id])
	money -= cost
	installed = working.duplicate()
	return true


func discard() -> void:
	working = installed.duplicate()


## Temporada nueva (juego nuevo): el robot vuelve al chasis base, las piezas quedan en el
## inventario y se suman los $2,000 de inicio a lo que se ahorró.
func start_season() -> void:
	installed = PartsCatalog.BASE_BUILD.duplicate()
	working = installed.duplicate()
	if not owned.has("drive_traction"):
		owned["drive_traction"] = 1
	money += PartsCatalog.START_MONEY
	engineered_event = ""
	damaged.clear()


## Dinero que gana el equipo por un evento (`summary` de SeasonProgress.finish_event).
static func prize_for(summary: Dictionary) -> int:
	var amount := float(PRIZE_FINISH.get(String(summary.get("finish", "")), 250))
	amount += PRIZE_AWARD * (summary.get("awards", []) as Array).size()
	var kind := "regional"
	match String(summary.get("event", "")):
		"EVENT_REGIONAL_PRACTICE":
			kind = "practice"
		"EVENT_NATIONAL":
			kind = "national"
		"EVENT_WORLDS":
			kind = "worlds"
	return int(round(amount * PRIZE_MULTIPLIER[kind]))


func to_dict() -> Dictionary:
	return {
		"money": money, "owned": owned, "installed": installed, "working": working,
		"engineered_event": engineered_event, "unlocked_event": unlocked_event,
		"unlocked_tier": unlocked_tier, "seen_tier": seen_tier, "damaged": damaged,
	}


static func from_dict(data: Dictionary) -> RobotGarage:
	var garage := RobotGarage.new()
	garage.money = int(data.get("money", garage.money))
	garage.owned = data.get("owned", garage.owned)
	garage.installed = data.get("installed", garage.installed)
	garage.working = data.get("working", garage.installed).duplicate()
	garage.engineered_event = String(data.get("engineered_event", ""))
	garage.unlocked_event = String(data.get("unlocked_event", ""))
	garage.unlocked_tier = int(data.get("unlocked_tier", 0))
	garage.seen_tier = int(data.get("seen_tier", 0))
	garage.damaged = (data.get("damaged", []) as Array).duplicate()
	# Partidas de antes del 2026-12-14: los sensores iban en "left"/"right" (ahora son de defensas).
	for build: Dictionary in [garage.installed, garage.working]:
		for side: String in ["left", "right"]:
			if build.has(side) and PartsCatalog.category_of(String(build[side])) == "sensor":
				build[side + "_sensor"] = build[side]
				build.erase(side)
	return garage
