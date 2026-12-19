class_name AiEndgame
extends RefCounted
## Final del match de un robot de la IA según el plan de su equipo (TeamProfile):
## "park" = estacionarse en su zona de observación; "ascent_1" = tocar la barra baja con el
## gancho; "ascent_2"/"ascent_3" = colgarse de la barra baja/alta con el gancho trasero,
## igual que el jugador (de espaldas a la barra, subir el gancho, retroceder, bajarlo).
## Si la tirada de éxito del equipo falla, el robot llega corto y el gancho no engancha.

## Segundos antes del final en que empieza cada plan (colgarse alto toma más tiempo).
const START := {"none": 0.0, "park": 12.0, "ascent_1": 16.0, "ascent_2": 22.0, "ascent_3": 28.0}
## Distancia del centro del robot a la barra con el gancho justo encima (ver RobotHook).
const HOOK_STAND := RobotHook.BACK + 0.06
const APPROACH_EXTRA := 0.3
## Cuánto se queda corto cuando falla (el gancho baja delante de la barra).
const MISS := 0.12

var plan := "park"
var success := true
## Referencia débil a su RobotAI (que también lo guarda a él): sin esto se quedaban vivos en un
## ciclo al cerrar el juego ("resources still in use at exit" en la CI).
var _ai: RobotAI:
	get:
		return _ai_ref.get_ref() as RobotAI
var _ai_ref: WeakRef
var _step := 0
var _slot_z := 0.0


func _init(ai: RobotAI, endgame_plan: String, succeeds: bool, slot_z: float) -> void:
	_ai_ref = weakref(ai)
	plan = endgame_plan
	success = succeeds
	_slot_z = slot_z


func start_time() -> float:
	return float(START.get(plan, 12.0))


## Un paso del final. El robot ya soltó su muestra y bajó el brazo.
func update() -> void:
	var robot := _ai.robot
	robot.extension_input = -1.0
	robot.lift_input = -1.0
	match plan:
		"none":
			_ai.stop()
		"park":
			_ai.drive_routed(_ai.park_point, _ai.park_point + _ai.forward(), 0.05)
		_:
			_ascend()


func _ascend() -> void:
	var robot := _ai.robot
	if robot.hook.is_hanging():
		_ai.stop()
		return
	var rung_x := FieldSpec.rung_x(robot.alliance)
	var outward := Vector3(signf(rung_x), 0, 0)
	var rung_line := Vector3(rung_x, 0, _slot_z)
	var high := plan == "ascent_3"
	var hook_target := (FieldSpec.HIGH_RUNG_TOP if high else FieldSpec.LOW_RUNG_TOP) + 0.06
	if plan == "ascent_1":
		hook_target = FieldSpec.LOW_RUNG_TOP - FieldSpec.RUNG_DIAMETER * 0.5
	var stand := rung_line + outward * HOOK_STAND
	if not success:
		stand += outward * MISS
	var approach := stand + outward * APPROACH_EXTRA
	# Mirando hacia afuera: el gancho (atrás) queda hacia la barra.
	var face := stand + outward * 2.0
	var tip_y := robot.hook.tip_position().y
	match _step:
		0:
			robot.hook.input = clampf((hook_target - tip_y) * 6.0, -1.0, 1.0)
			if _ai.drive_routed(approach, face, 0.04) and absf(hook_target - tip_y) < 0.02:
				_step = 1
		1:
			robot.hook.input = clampf((hook_target - tip_y) * 6.0, -1.0, 1.0)
			if _ai.drive_to(stand, face, 0.01):
				_ai.stop()
				_step = 2
		2:
			_ai.stop()
			# Nivel 1: el gancho se queda tocando la barra baja; 2 y 3: se baja para colgarse.
			robot.hook.input = 0.0 if plan == "ascent_1" else -1.0
