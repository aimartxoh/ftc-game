class_name PartCatalog
extends RefCounted
## Catálogo de la tienda (VOLT Robotics, estilo REV; Gear Tork, estilo goBILDA) y reglas para
## convertir lo comprado en estadísticas del robot y en una revisión de inspección.
## Marcas y piezas ficticias. Precios inspirados en las tiendas reales (consultadas 2026-12-11)
## y redondeados; se ajustan al balancear.

const BUDGET := 5000
const MAX_MOTORS := 8  ## Regla del manual: como máximo 8 motores.
const CONTROL_HUB_MOTOR_PORTS := 4

## id -> datos. "slot" agrupa piezas excluyentes (solo una del mismo slot).
const PARTS := {
	"chassis_tank": {
		"name": "PART_CHASSIS_TANK", "store": "Gear Tork", "category": "CAT_CHASSIS", "price": 320,
		"slot": "chassis", "max": 1, "desc": "PART_DESC_CHASSIS_TANK",
	},
	"chassis_mecanum": {
		"name": "PART_CHASSIS_MECANUM", "store": "VOLT Robotics", "category": "CAT_CHASSIS", "price": 470,
		"slot": "chassis", "max": 1, "desc": "PART_DESC_CHASSIS_MECANUM",
	},
	"motor_hd": {
		"name": "PART_MOTOR_HD", "store": "VOLT Robotics", "category": "CAT_MOTORS", "price": 50,
		"slot": "drive_motor", "max": 4, "desc": "PART_DESC_MOTOR_HD",
	},
	"motor_fast": {
		"name": "PART_MOTOR_FAST", "store": "Gear Tork", "category": "CAT_MOTORS", "price": 58,
		"slot": "drive_motor", "max": 4, "desc": "PART_DESC_MOTOR_FAST",
	},
	"control_hub": {
		"name": "PART_CONTROL_HUB", "store": "VOLT Robotics", "category": "CAT_ELECTRONICS", "price": 380,
		"slot": "control_hub", "max": 1, "desc": "PART_DESC_CONTROL_HUB",
	},
	"expansion_hub": {
		"name": "PART_EXPANSION_HUB", "store": "VOLT Robotics", "category": "CAT_ELECTRONICS", "price": 290,
		"slot": "expansion_hub", "max": 1, "desc": "PART_DESC_EXPANSION_HUB",
	},
	"battery": {
		"name": "PART_BATTERY", "store": "VOLT Robotics", "category": "CAT_ELECTRONICS", "price": 75,
		"slot": "battery", "max": 3, "desc": "PART_DESC_BATTERY",
	},
	"power_switch": {
		"name": "PART_SWITCH", "store": "VOLT Robotics", "category": "CAT_ELECTRONICS", "price": 30,
		"slot": "switch", "max": 1, "desc": "PART_DESC_SWITCH",
	},
	"slide_2": {
		"name": "PART_SLIDE_2", "store": "Gear Tork", "category": "CAT_LIFT", "price": 185,
		"slot": "slide", "max": 1, "desc": "PART_DESC_SLIDE_2",
	},
	"slide_3": {
		"name": "PART_SLIDE_3", "store": "Gear Tork", "category": "CAT_LIFT", "price": 265,
		"slot": "slide", "max": 1, "desc": "PART_DESC_SLIDE_3",
	},
	"lift_motor": {
		"name": "PART_LIFT_MOTOR", "store": "Gear Tork", "category": "CAT_LIFT", "price": 58,
		"slot": "lift_motor", "max": 2, "desc": "PART_DESC_LIFT_MOTOR",
	},
	"claw": {
		"name": "PART_CLAW", "store": "VOLT Robotics", "category": "CAT_INTAKE", "price": 65,
		"slot": "intake", "max": 1, "desc": "PART_DESC_CLAW",
	},
	"active_intake": {
		"name": "PART_ACTIVE_INTAKE", "store": "Gear Tork", "category": "CAT_INTAKE", "price": 140,
		"slot": "intake", "max": 1, "desc": "PART_DESC_ACTIVE_INTAKE",
	},
	"odometry": {
		"name": "PART_ODOMETRY", "store": "Gear Tork", "category": "CAT_SENSORS", "price": 240,
		"slot": "odometry", "max": 1, "desc": "PART_DESC_ODOMETRY",
	},
	"channel_pack": {
		"name": "PART_CHANNEL", "store": "Gear Tork", "category": "CAT_STRUCTURE", "price": 80,
		"slot": "channel", "max": 2, "desc": "PART_DESC_CHANNEL",
	},
	"spare_servo": {
		"name": "PART_SPARE_SERVO", "store": "VOLT Robotics", "category": "CAT_SPARES", "price": 35,
		"slot": "spare_servo", "max": 3, "desc": "PART_DESC_SPARE_SERVO",
	},
}

const CATEGORY_ORDER: Array[String] = [
	"CAT_CHASSIS", "CAT_MOTORS", "CAT_ELECTRONICS", "CAT_LIFT", "CAT_INTAKE", "CAT_SENSORS",
	"CAT_STRUCTURE", "CAT_SPARES",
]

## Compra de ejemplo con la que juega el driver si nadie pasó por la tienda.
const DEFAULT_BUILD := {
	"chassis_mecanum": 1, "motor_hd": 4, "control_hub": 1, "expansion_hub": 1, "battery": 1,
	"power_switch": 1, "slide_3": 1, "lift_motor": 1, "claw": 1, "odometry": 1,
}


static func spent(purchases: Dictionary) -> int:
	var total := 0
	for id: String in purchases:
		total += int(PARTS[id]["price"]) * int(purchases[id])
	return total


static func count_slot(purchases: Dictionary, slot: String) -> int:
	var total := 0
	for id: String in purchases:
		if PARTS[id]["slot"] == slot:
			total += int(purchases[id])
	return total


static func motor_count(purchases: Dictionary) -> int:
	return count_slot(purchases, "drive_motor") + count_slot(purchases, "lift_motor")


## Cuánto más se puede comprar de una pieza respetando presupuesto, máximo y piezas excluyentes.
static func can_add(purchases: Dictionary, id: String) -> bool:
	var part: Dictionary = PARTS[id]
	if spent(purchases) + int(part["price"]) > BUDGET:
		return false
	var slot: String = part["slot"]
	for other: String in purchases:
		if other != id and PARTS[other]["slot"] == slot and int(purchases[other]) > 0:
			return false
	if int(purchases.get(id, 0)) >= int(part["max"]):
		return false
	var adds_motor := slot == "drive_motor" or slot == "lift_motor"
	return not adds_motor or motor_count(purchases) < MAX_MOTORS


## Lista de fallas de inspección (claves de texto). Vacía = el robot puede competir.
static func inspection(purchases: Dictionary) -> Array[String]:
	var issues: Array[String] = []
	if count_slot(purchases, "chassis") == 0:
		issues.append("INSPECT_CHASSIS")
	if count_slot(purchases, "drive_motor") < 4:
		issues.append("INSPECT_DRIVE_MOTORS")
	if count_slot(purchases, "control_hub") == 0:
		issues.append("INSPECT_HUB")
	if count_slot(purchases, "battery") == 0:
		issues.append("INSPECT_BATTERY")
	if count_slot(purchases, "switch") == 0:
		issues.append("INSPECT_SWITCH")
	if motor_count(purchases) > CONTROL_HUB_MOTOR_PORTS and count_slot(purchases, "expansion_hub") == 0:
		issues.append("INSPECT_PORTS")
	if count_slot(purchases, "slide") > 0 and count_slot(purchases, "lift_motor") == 0:
		issues.append("INSPECT_LIFT_MOTOR")
	if count_slot(purchases, "intake") == 0:
		issues.append("INSPECT_INTAKE")
	if motor_count(purchases) > MAX_MOTORS:
		issues.append("INSPECT_MAX_MOTORS")
	return issues


## Estadísticas del robot a partir de lo comprado.
static func build_stats(purchases: Dictionary) -> RobotStats:
	var stats := RobotStats.new()
	var mecanum := count_slot(purchases, "chassis") > 0 and int(purchases.get("chassis_mecanum", 0)) > 0
	stats.can_strafe = mecanum
	stats.max_speed = 1.25 if mecanum else 1.15
	stats.acceleration = 4.5
	if int(purchases.get("motor_fast", 0)) > 0:
		stats.max_speed *= 1.18
		stats.acceleration *= 0.9
	var lift_motors := count_slot(purchases, "lift_motor")
	if int(purchases.get("slide_3", 0)) > 0:
		stats.lift_max_height = 1.25
	elif int(purchases.get("slide_2", 0)) > 0:
		stats.lift_max_height = 0.85
	else:
		stats.lift_max_height = 0.0
	stats.lift_speed = 0.55 + 0.3 * mini(lift_motors, 2)
	stats.intake_reach = 0.38 if int(purchases.get("active_intake", 0)) > 0 else 0.32
	stats.auto_precision = 0.995 if int(purchases.get("odometry", 0)) > 0 else 0.95
	stats.mass = 10.0 + 0.6 * count_slot(purchases, "channel")
	return stats
