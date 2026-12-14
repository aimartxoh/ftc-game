class_name PartsCatalog
extends RefCounted
## Piezas de mejora del robot y sus reglas (módulo de ingeniería, pedido del usuario 2026-12-13).
## Todos empiezan con el chasis base: marco de aluminio, Control Hub, batería y ruedas de tracción
## con 2 motores (chasis tipo tanque, no se mueve de lado). Lo demás se compra.
##
## Reglas reales del Competition Manual de INTO THE DEEP que se revisan al montar cada pieza:
## - R101: en la configuración inicial el robot cabe en un cubo de 18 in (45.72 cm).
## - R104: extendido, cabe en un rectángulo de 20 × 42 in (50.8 × 106.7 cm); la altura no tiene límite.
## - R503: máximo 8 motores y 12 servos. El Control Hub tiene 4 puertos de motor y 6 de servo;
##   el hub de expansión suma otros 4 y 6 (así es el hardware real del kit).
## Precios en dólares, APROX, inspirados en piezas de kit reales (sin marcas). La mecánica de
## compatibilidad (lados, gancho contra elevador) es nuestra.

const INCH := 0.0254
const CUBE := 18.0 * INCH
const EXPANDED := Vector2(20.0 * INCH, 42.0 * INCH)
const MAX_MOTORS := 8
const MAX_SERVOS := 12
const HUB_MOTORS := 4
const HUB_SERVOS := 6
## Chasis base: largo (eje del robot) y ancho con ruedas; alto con la electrónica.
const BASE_LENGTH := 0.42
const BASE_WIDTH := 0.43
const BASE_HEIGHT := 0.15
const BASE_MASS := 7.0
## Arriba de este peso (kg) el robot acelera menos (ver stats_for).
const HEAVY := 12.5
const START_MONEY := 2000
## Elevador: largo de cada pieza y cuánto se enciman (ver RobotVisual).
const STAGE_LENGTH := 0.38
const STAGE_OVERLAP := 0.065
const SLIDE_BOTTOM := 0.075
## La garra trabaja a 32 cm del centro y su punta 5 cm más allá (ver Robot).
const CLAW_REACH := 0.32

## Categorías en el orden del catálogo.
const CATEGORIES := [
	["mobility", ["drive", "gearbox"]],
	["lifting", ["lift", "slide"]],
	["grabbing", ["claw"]],
	["ascent", ["hook"]],
	["control", ["odometry", "camera", "sensor", "electronics", "battery"]],
	["structure", ["bumper", "ballast", "frame"]],
]

## Lugares del chasis donde se monta una pieza. `side`: -1 adelante, 1 atrás, 0 centro.
## `pos`: punto del marcador en el visor (coordenadas del robot, adelante = -Z).
const SOCKETS := {
	"drive": {"cats": ["drive"], "side": 0, "pos": Vector3(0.24, 0.05, 0.15)},
	"gearbox": {"cats": ["gearbox"], "side": 0, "pos": Vector3(-0.11, 0.09, 0.15)},
	"electronics": {"cats": ["electronics"], "side": 0, "pos": Vector3(0.07, 0.16, 0.08)},
	"bottom": {"cats": ["odometry"], "side": 0, "pos": Vector3(0.0, 0.02, 0.0)},
	"top": {"cats": ["camera", "ballast"], "side": 0, "pos": Vector3(-0.08, 0.2, 0.02)},
	"battery": {"cats": ["battery"], "side": 0, "pos": Vector3(-0.07, 0.15, 0.13)},
	"frame": {"cats": ["frame"], "side": 0, "pos": Vector3(0.15, 0.07, 0.17)},
	"left": {"cats": ["bumper"], "side": 0, "pos": Vector3(-0.23, 0.08, 0.0)},
	"right": {"cats": ["bumper"], "side": 0, "pos": Vector3(0.23, 0.08, -0.05)},
	# Sensores aparte de las defensas: en cada lado caben defensa y sensor a la vez.
	"left_sensor": {"cats": ["sensor"], "side": 0, "pos": Vector3(-0.23, 0.13, 0.12)},
	"right_sensor": {"cats": ["sensor"], "side": 0, "pos": Vector3(0.23, 0.13, 0.12)},
	"front_lift": {"cats": ["lift"], "side": -1, "pos": Vector3(0.0, 0.42, -0.2)},
	"front_slide": {"cats": ["slide"], "side": -1, "pos": Vector3(0.05, 0.16, -0.26)},
	"front_claw": {"cats": ["claw"], "side": -1, "pos": Vector3(0.0, 0.12, -0.36)},
	"front_hook": {"cats": ["hook"], "side": -1, "pos": Vector3(0.0, 0.28, -0.24)},
	"back_lift": {"cats": ["lift"], "side": 1, "pos": Vector3(0.0, 0.42, 0.2)},
	"back_slide": {"cats": ["slide"], "side": 1, "pos": Vector3(0.05, 0.16, 0.26)},
	"back_claw": {"cats": ["claw"], "side": 1, "pos": Vector3(0.0, 0.12, 0.36)},
	"back_hook": {"cats": ["hook"], "side": 1, "pos": Vector3(0.0, 0.28, 0.24)},
}

## Piezas. `protrude`: cuánto sobresale del chasis plegada (configuración inicial, en su lado);
## `height`: altura plegada; `fx`: efecto en el robot.
const PARTS := {
	"drive_traction": {"cat": "drive", "price": 90, "mass": 1.0, "motors": 2, "servos": 0,
		"fx": {"speed": 1.05, "turn": 2.6, "accel": 4.6, "strafe": false}},
	"drive_mecanum": {"cat": "drive", "price": 280, "mass": 1.6, "motors": 4, "servos": 0,
		"fx": {"speed": 1.3, "turn": 3.2, "accel": 5.0, "strafe": true}},
	"gear_speed": {"cat": "gearbox", "price": 120, "mass": 0.2, "motors": 0, "servos": 0,
		"fx": {"speed_mul": 1.08, "accel_mul": 1.0}},
	"gear_torque": {"cat": "gearbox", "price": 120, "mass": 0.2, "motors": 0, "servos": 0,
		"fx": {"speed_mul": 0.92, "accel_mul": 1.25}},
	"lift_2": {"cat": "lift", "price": 190, "mass": 0.7, "motors": 1, "servos": 0,
		"height": 0.455, "fx": {"stages": 2, "lift_speed": 0.8}},
	"lift_3": {"cat": "lift", "price": 330, "mass": 0.95, "motors": 1, "servos": 0,
		"height": 0.455, "fx": {"stages": 3, "lift_speed": 0.85}},
	"lift_4": {"cat": "lift", "price": 520, "mass": 1.4, "motors": 2, "servos": 0,
		"height": 0.455, "fx": {"stages": 4, "lift_speed": 0.9}},
	"slide_15": {"cat": "slide", "price": 120, "mass": 0.3, "motors": 0, "servos": 1, "protrude": 0.005,
		"fx": {"ext": 0.15, "ext_speed": 0.5}},
	"slide_30": {"cat": "slide", "price": 240, "mass": 0.5, "motors": 1, "servos": 0, "protrude": 0.005,
		"fx": {"ext": 0.30, "ext_speed": 0.8}},
	"slide_45": {"cat": "slide", "price": 380, "mass": 0.7, "motors": 1, "servos": 0, "protrude": 0.008,
		"fx": {"ext": 0.45, "ext_speed": 1.0}},
	"claw_basic": {"cat": "claw", "price": 70, "mass": 0.15, "motors": 0, "servos": 1, "protrude": 0.008,
		"fx": {"intake": Vector3(0.20, 0.3, 0.17)}},
	"claw_wrist": {"cat": "claw", "price": 160, "mass": 0.25, "motors": 0, "servos": 2, "protrude": 0.012,
		"fx": {"intake": Vector3(0.26, 0.3, 0.22)}},
	"claw_roller": {"cat": "claw", "price": 290, "mass": 0.45, "motors": 0, "servos": 2, "protrude": 0.025,
		"fx": {"intake": Vector3(0.34, 0.3, 0.28)}},
	"hook_l2": {"cat": "hook", "price": 120, "mass": 0.3, "motors": 0, "servos": 1, "protrude": 0.01,
		"height": 0.32, "fx": {"hook_ext": 0.45}},
	"hook_l3": {"cat": "hook", "price": 340, "mass": 0.6, "motors": 1, "servos": 0, "protrude": 0.02,
		"height": 0.32, "fx": {"hook_ext": 0.85}},
	"odometry_pods": {"cat": "odometry", "price": 240, "mass": 0.3, "motors": 0, "servos": 0,
		"fx": {"precision": 0.99}},
	"camera": {"cat": "camera", "price": 110, "mass": 0.15, "motors": 0, "servos": 0, "height": 0.40,
		"fx": {"precision_add": 0.03}},
	"expansion_hub": {"cat": "electronics", "price": 275, "mass": 0.25, "motors": 0, "servos": 0,
		"fx": {"motor_ports": 4, "servo_ports": 6}},
	"bumper": {"cat": "bumper", "price": 35, "mass": 0.35, "motors": 0, "servos": 0, "protrude": 0.012, "fx": {}},
	"ballast": {"cat": "ballast", "price": 30, "mass": 1.5, "motors": 0, "servos": 0, "height": 0.18, "fx": {}},
	# --- Se desbloquean al avanzar en la temporada (`tier`: 1 = desde el 2.º evento, 2 = nacional,
	# 3 = mundial). Las de arriba son tier 0 (desde el primer regional).
	"hook_l1": {"cat": "hook", "price": 45, "mass": 0.15, "motors": 0, "servos": 0, "protrude": 0.008,
		"height": 0.3, "fx": {"hook_ext": 0.3}},
	"odometry_2wheel": {"cat": "odometry", "price": 150, "mass": 0.2, "motors": 0, "servos": 0,
		"fx": {"precision": 0.975}},
	"distance_sensor": {"cat": "sensor", "price": 60, "mass": 0.05, "motors": 0, "servos": 0, "protrude": 0.006,
		"fx": {"precision_add": 0.01}},
	"drive_mecanum_pro": {"cat": "drive", "price": 420, "mass": 1.7, "motors": 4, "servos": 0, "tier": 1,
		"fx": {"speed": 1.35, "turn": 3.4, "accel": 5.8, "strafe": true}},
	"drive_omni_x": {"cat": "drive", "price": 340, "mass": 1.4, "motors": 4, "servos": 0, "tier": 1,
		"fx": {"speed": 1.45, "turn": 3.0, "accel": 4.4, "strafe": true}},
	"lift_3_dual": {"cat": "lift", "price": 450, "mass": 1.15, "motors": 2, "servos": 0, "tier": 1,
		"height": 0.455, "fx": {"stages": 3, "lift_speed": 1.2}},
	"claw_sensor": {"cat": "claw", "price": 240, "mass": 0.3, "motors": 0, "servos": 2, "protrude": 0.012, "tier": 1,
		"fx": {"intake": Vector3(0.29, 0.3, 0.24), "precision_add": 0.01}},
	"battery_hd": {"cat": "battery", "price": 90, "mass": 0.2, "motors": 0, "servos": 0, "tier": 1,
		"fx": {"speed_mul": 1.03, "lift_mul": 1.05}},
	"bumper_alu": {"cat": "bumper", "price": 70, "mass": 0.9, "motors": 0, "servos": 0, "protrude": 0.012, "tier": 1,
		"fx": {}},
	"lift_4_fast": {"cat": "lift", "price": 780, "mass": 1.5, "motors": 2, "servos": 0, "tier": 2,
		"height": 0.455, "fx": {"stages": 4, "lift_speed": 1.4}},
	"claw_diff": {"cat": "claw", "price": 420, "mass": 0.5, "motors": 0, "servos": 3, "protrude": 0.02, "tier": 2,
		"fx": {"intake": Vector3(0.38, 0.3, 0.3)}},
	"hook_l3_fast": {"cat": "hook", "price": 560, "mass": 0.8, "motors": 2, "servos": 0, "protrude": 0.02,
		"height": 0.32, "tier": 2, "fx": {"hook_ext": 0.85, "hook_speed": 1.3}},
	"camera_apriltag": {"cat": "camera", "price": 260, "mass": 0.2, "motors": 0, "servos": 0, "height": 0.40, "tier": 2,
		"fx": {"precision_add": 0.05}},
	"drive_swerve": {"cat": "drive", "price": 980, "mass": 3.0, "motors": 4, "servos": 4, "tier": 3,
		"fx": {"speed": 1.6, "turn": 3.8, "accel": 6.2, "strafe": true}},
	"gear_brushless": {"cat": "gearbox", "price": 520, "mass": 0.3, "motors": 0, "servos": 0, "tier": 3,
		"fx": {"speed_mul": 1.12, "accel_mul": 1.2}},
	"slide_carbon": {"cat": "slide", "price": 560, "mass": 0.35, "motors": 1, "servos": 0, "protrude": 0.006,
		"tier": 3, "fx": {"ext": 0.45, "ext_speed": 1.6}},
	"frame_light": {"cat": "frame", "price": 380, "mass": -1.5, "motors": 0, "servos": 0, "tier": 3, "fx": {}},
}

## Evento desde el que se puede comprar cada nivel de pieza.
const TIER_EVENTS := ["EVENT_REGIONAL", "TIER_SECOND_EVENT", "EVENT_NATIONAL", "EVENT_WORLDS"]

## Robot de inicio de temporada y robot competitivo completo (para pruebas y para la IA de nivel élite).
const BASE_BUILD := {"drive": "drive_traction"}
const COMPETITIVE_BUILD := {
	"drive": "drive_mecanum", "gearbox": "gear_speed", "electronics": "expansion_hub",
	"bottom": "odometry_pods", "front_lift": "lift_4", "front_slide": "slide_30",
	"front_claw": "claw_wrist", "back_hook": "hook_l3",
}


static func part(id: String) -> Dictionary:
	return PARTS.get(id, {})


static func category_of(id: String) -> String:
	return String(part(id).get("cat", ""))


static func tier_of(id: String) -> int:
	return int(part(id).get("tier", 0))


## Altura máxima del elevador (sobre la posición baja de la garra) con `stages` piezas.
static func lift_max(stages: int) -> float:
	if stages <= 0:
		return 0.0
	var top := SLIDE_BOTTOM + STAGE_LENGTH + (stages - 1) * (STAGE_LENGTH - STAGE_OVERLAP)
	return top - RobotVisual.CLAW_TOP - Robot.CLAW_BASE_HEIGHT


## Lado (-1 adelante, 1 atrás) del brazo con la garra: lo define la garra, el elevador o la
## corredera, el primero que esté montado. 0 = sin brazo.
static func arm_side(build: Dictionary) -> int:
	for kind: String in ["claw", "lift", "slide"]:
		for side: String in ["front", "back"]:
			if build.has("%s_%s" % [side, kind]):
				return -1 if side == "front" else 1
	return 0


## `build` con el brazo (elevador, corredera, garra) pasado al lado `side` ("front" o "back"); si en
## ese lado había gancho, el gancho se pasa al otro lado (no caben los dos juntos).
static func arm_moved_to(build: Dictionary, side: String) -> Dictionary:
	var other := "back" if side == "front" else "front"
	var out := build.duplicate()
	for kind: String in ["lift", "slide", "claw"]:
		if out.has("%s_%s" % [other, kind]):
			out["%s_%s" % [side, kind]] = out["%s_%s" % [other, kind]]
			out.erase("%s_%s" % [other, kind])
	var hook := "%s_hook" % side
	if out.has(hook) and out.has("%s_lift" % side):
		out["%s_hook" % other] = out[hook]
		out.erase(hook)
	return out


static func hook_side(build: Dictionary) -> int:
	if build.has("front_hook"):
		return -1
	return 1 if build.has("back_hook") else 0


## Estadísticas del robot armado con `build` ({socket: id}).
static func stats_for(build: Dictionary) -> RobotStats:
	var stats := RobotStats.new()
	var mass := BASE_MASS
	for socket: String in build:
		mass += float(part(build[socket]).get("mass", 0.0))
	var drive: Dictionary = part(build.get("drive", "")).get("fx", {})
	var gear: Dictionary = part(build.get("gearbox", "")).get("fx", {})
	var battery: Dictionary = part(build.get("battery", "")).get("fx", {})
	stats.max_speed = float(drive.get("speed", 0.0)) * float(gear.get("speed_mul", 1.0)) * float(
		battery.get("speed_mul", 1.0))
	stats.turn_speed = float(drive.get("turn", 0.0))
	# Más peso, menos aceleración (APROX: 12 kg = la referencia).
	var weight := clampf(12.0 / mass, 0.85, 1.25)
	stats.acceleration = float(drive.get("accel", 0.0)) * float(gear.get("accel_mul", 1.0)) * weight
	stats.can_strafe = bool(drive.get("strafe", false))
	stats.mass = mass
	stats.auto_precision = 0.93
	if build.has("bottom"):
		stats.auto_precision = float(part(build["bottom"])["fx"]["precision"])
	var extra := 0.0
	for socket: String in build:
		extra += float(part(build[socket]).get("fx", {}).get("precision_add", 0.0))
	stats.auto_precision = minf(0.995, stats.auto_precision + extra)
	var side := arm_side(build)
	stats.claw_side = -1 if side == 0 else side
	var prefix := "front_" if stats.claw_side < 0 else "back_"
	var lift: Dictionary = part(build.get(prefix + "lift", "")).get("fx", {})
	stats.lift_stages = int(lift.get("stages", 0))
	stats.lift_max_height = lift_max(stats.lift_stages)
	stats.lift_speed = float(lift.get("lift_speed", 0.0)) * float(battery.get("lift_mul", 1.0))
	stats.stage_length = STAGE_LENGTH
	var slide: Dictionary = part(build.get(prefix + "slide", "")).get("fx", {})
	stats.extension_max = float(slide.get("ext", 0.0))
	stats.extension_speed = float(slide.get("ext_speed", 0.0))
	var claw_id: String = build.get(prefix + "claw", "")
	stats.has_claw = not claw_id.is_empty()
	if stats.has_claw:
		stats.intake_size = part(claw_id)["fx"]["intake"]
	stats.hook_side = hook_side(build)
	stats.hook_max_extension = 0.0
	if stats.hook_side != 0:
		var hook_id: String = build["front_hook" if stats.hook_side < 0 else "back_hook"]
		stats.hook_max_extension = float(part(hook_id)["fx"]["hook_ext"])
		stats.hook_speed = float(part(hook_id)["fx"].get("hook_speed", 1.0))
	stats.parts = build.duplicate()
	return stats


## Inspección del robot: medidas plegado y extendido, puertos de motor y servo.
static func inspect(build: Dictionary) -> Dictionary:
	var front := 0.0
	var back := 0.0
	var width := BASE_WIDTH
	var height := BASE_HEIGHT
	var motors := 0
	var servos := 0
	var motor_ports := HUB_MOTORS
	var servo_ports := HUB_SERVOS
	var sides := {}
	for socket: String in build:
		var p := part(build[socket])
		var protrude := float(p.get("protrude", 0.0))
		match int(SOCKETS[socket]["side"]):
			-1:
				front += protrude
			1:
				back += protrude
			_:
				# El sensor va detrás de la defensa de su lado: cuenta lo que más sobresale.
				var side_key := "left" if socket.begins_with("left") else ("right" if socket.begins_with("right") else socket)
				sides[side_key] = maxf(float(sides.get(side_key, 0.0)), protrude)
		height = maxf(height, float(p.get("height", 0.0)))
		motors += int(p.get("motors", 0))
		servos += int(p.get("servos", 0))
		motor_ports += int(p.get("fx", {}).get("motor_ports", 0))
		servo_ports += int(p.get("fx", {}).get("servo_ports", 0))
	for extra: float in sides.values():
		width += extra
	var stats := stats_for(build)
	# Extendido: la garra trabaja más allá del chasis y la corredera sale toda.
	var arm := 0.0
	if stats.has_claw or stats.extension_max > 0.0:
		arm = maxf(0.0, CLAW_REACH + 0.05 - BASE_LENGTH * 0.5) + stats.extension_max
	var length := BASE_LENGTH + front + back
	var expanded_length := BASE_LENGTH + maxf(arm, front if stats.claw_side < 0 else back) + (
		back if stats.claw_side < 0 else front)
	return {
		"cube": Vector3(width, height, length),
		"cube_ok": width <= CUBE + 0.0001 and height <= CUBE + 0.0001 and length <= CUBE + 0.0001,
		"expanded": Vector2(width, expanded_length),
		"expanded_ok": width <= EXPANDED.x and expanded_length <= EXPANDED.y,
		"motors": motors, "motor_ports": motor_ports, "servos": servos, "servo_ports": servo_ports,
	}


## Por qué no se puede montar `id` en `socket` (clave de texto) o "" si se puede. `build` es el
## robot actual; si el lugar está ocupado, la pieza nueva reemplaza a la anterior.
static func check_install(build: Dictionary, socket: String, id: String) -> String:
	var p := part(id)
	if p.is_empty() or not SOCKETS.has(socket):
		return "RULE_UNKNOWN"
	if not SOCKETS[socket]["cats"].has(p["cat"]):
		return "RULE_WRONG_PLACE"
	var after := build.duplicate()
	after[socket] = id
	return _check_build(after, socket)


## Consejos para mejorar el robot armado: [[clave de texto, argumentos], …], lo más importante
## primero. Son sugerencias; ninguna es obligatoria.
static func advice(build: Dictionary) -> Array:
	var tips: Array = []
	var stats := stats_for(build)
	var gear := String(build.get("gearbox", ""))
	if stats.mass > HEAVY:
		tips.append(["ENG_TIP_HEAVY", [stats.mass]])
		if gear != "gear_torque" and gear != "gear_brushless":
			tips.append(["ENG_TIP_TORQUE", []])
		if build.get("top", "") == "ballast":
			tips.append(["ENG_TIP_BALLAST", []])
		for side: String in ["left", "right"]:
			if build.get(side, "") == "bumper_alu":
				tips.append(["ENG_TIP_LIGHT_BUMPER", []])
				break
	if not stats.can_strafe:
		tips.append(["ENG_TIP_STRAFE", []])
	if stats.has_claw and stats.extension_max <= 0.0:
		tips.append(["ENG_TIP_SLIDE", []])
	if stats.hook_side == 0:
		tips.append(["ENG_TIP_HOOK", []])
	if not build.has("bottom"):
		tips.append(["ENG_TIP_ODOMETRY", []])
	var report := inspect(build)
	if int(report["motors"]) >= int(report["motor_ports"]) and not build.has("electronics"):
		tips.append(["ENG_TIP_HUB", []])
	return tips


## Lugar "espejo" de `socket` (adelante ↔ atrás, izquierda ↔ derecha) o "" si no tiene.
static func mirror_socket(socket: String) -> String:
	for pair: Array in [["front_", "back_"], ["back_", "front_"], ["left", "right"], ["right", "left"]]:
		if socket.begins_with(pair[0]):
			return pair[1] + socket.substr(String(pair[0]).length())
	return ""


## El robot con la pieza de `socket` pasada a su lugar espejo: el brazo (elevador, corredera,
## garra) se mueve entero; si en el destino ya había algo, cambian de lugar. {} si no se puede
## mover; "reason" dice por qué.
static func moved(build: Dictionary, socket: String) -> Dictionary:
	var target := mirror_socket(socket)
	if target.is_empty() or not build.has(socket):
		return {"reason": "RULE_CANT_MOVE"}
	var after: Dictionary
	var kind := socket.get_slice("_", 1)
	if kind in ["lift", "slide", "claw"]:
		after = arm_moved_to(build, target.get_slice("_", 0))
	else:
		after = build.duplicate()
		var here: String = after[socket]
		if after.has(target):
			after[socket] = after[target]
		else:
			after.erase(socket)
		after[target] = here
		if kind == "hook" and after.has(target.get_slice("_", 0) + "_lift"):
			# El gancho va del lado contrario al brazo: el brazo se pasa al otro lado.
			after = arm_moved_to(after, socket.get_slice("_", 0))
			after[target] = here
	var reason := _check_build(after, target)
	return {"build": after, "reason": reason}


## Por qué no se puede quitar lo que hay en `socket`, o "".
static func check_remove(build: Dictionary, socket: String) -> String:
	if socket == "drive":
		return "RULE_NEED_DRIVE"
	var after := build.duplicate()
	after.erase(socket)
	return _check_build(after, "")


static func _check_build(build: Dictionary, changed: String) -> String:
	var reason := _check_sides(build, changed)
	if not reason.is_empty():
		return reason
	var report := inspect(build)
	var checks := [
		[report["motors"] > MAX_MOTORS or report["servos"] > MAX_SERVOS, "RULE_R503"],
		[report["motors"] > report["motor_ports"], "RULE_MOTOR_PORTS"],
		[report["servos"] > report["servo_ports"], "RULE_SERVO_PORTS"],
		[not report["cube_ok"], "RULE_R101"],
		[not report["expanded_ok"], "RULE_R104"],
	]
	for check: Array in checks:
		if check[0]:
			return check[1]
	return ""


## Reglas de lados: el brazo va todo de un lado, un solo gancho y del lado contrario al elevador.
static func _check_sides(build: Dictionary, changed: String) -> String:
	var side := int(SOCKETS[changed]["side"]) if not changed.is_empty() else 0
	if side == 0:
		return ""
	var other := "back_" if side < 0 else "front_"
	var cat := category_of(build[changed])
	var reason := ""
	if cat in ["lift", "slide", "claw"]:
		for kind: String in ["lift", "slide", "claw"]:
			if build.has(other + kind):
				reason = "RULE_ARM_ONE_SIDE"
		if reason.is_empty() and cat == "lift" and build.has(changed.replace("lift", "hook")):
			reason = "RULE_HOOK_VS_LIFT"
	elif cat == "hook":
		if build.has(other + "hook"):
			reason = "RULE_ONE_HOOK"
		elif build.has(changed.replace("hook", "lift")):
			reason = "RULE_HOOK_VS_LIFT"
	return reason


## Resumen corto de lo que hace una pieza (para la tarjeta del catálogo).
static func effect_text(id: String, translate: Callable) -> String:
	var p := part(id)
	var fx: Dictionary = p["fx"]
	var bits: Array[String] = []
	match String(p["cat"]):
		"drive":
			bits.append(translate.call("FX_SPEED") % fx["speed"])
			if fx["strafe"]:
				bits.append(translate.call("FX_STRAFE"))
		"gearbox":
			bits.append(translate.call("FX_GEAR") % [int(round((fx["speed_mul"] - 1.0) * 100)),
				int(round((fx["accel_mul"] - 1.0) * 100))])
		"lift":
			bits.append(translate.call("FX_LIFT") % lift_max(int(fx["stages"])))
			bits.append(translate.call("FX_SPEED") % fx["lift_speed"])
		"slide":
			bits.append(translate.call("FX_SLIDE") % int(round(fx["ext"] * 100)))
			bits.append(translate.call("FX_SPEED") % fx["ext_speed"])
		"hook":
			var level := "FX_HOOK_L3" if fx["hook_ext"] > 0.7 else ("FX_HOOK_L2" if fx["hook_ext"] > 0.35 else "FX_HOOK_L1")
			bits.append(translate.call(level))
		"claw":
			bits.append(translate.call("FX_CLAW") % int(round(fx["intake"].x * 100)))
		"odometry", "camera", "sensor":
			bits.append(translate.call("FX_PRECISION"))
		"battery":
			bits.append(translate.call("FX_BATTERY"))
		"frame":
			bits.append(translate.call("FX_LIGHTER") % -float(p["mass"]))
		"electronics":
			bits.append(translate.call("FX_PORTS"))
		_:
			bits.append(translate.call("FX_MASS") % p["mass"])
	if int(p["motors"]) > 0:
		bits.append(translate.call("FX_MOTORS") % p["motors"])
	if int(p["servos"]) > 0:
		bits.append(translate.call("FX_SERVOS") % p["servos"])
	return " · ".join(bits)
