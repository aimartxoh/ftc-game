extends Node
## Registra las acciones de entrada (teclado + control) al arrancar y permite reasignarlas
## desde Configuración (pedido del usuario, 2026-12-13). Cada acción tiene una tecla y un
## botón/eje de control; lo que el jugador cambia se guarda en user://controls.cfg.

const STICK_DEADZONE := 0.15
const SAVE_PATH := "user://controls.cfg"

## acción -> [tecla, control]. Formato: ["key", Key] | ["button", JoyButton] | ["axis", JoyAxis, signo]
const BINDINGS := {
	"move_forward": [["key", KEY_W], ["axis", JOY_AXIS_LEFT_Y, -1.0]],
	"move_back": [["key", KEY_S], ["axis", JOY_AXIS_LEFT_Y, 1.0]],
	"move_left": [["key", KEY_A], ["axis", JOY_AXIS_LEFT_X, -1.0]],
	"move_right": [["key", KEY_D], ["axis", JOY_AXIS_LEFT_X, 1.0]],
	"turn_left": [["key", KEY_LEFT], ["axis", JOY_AXIS_RIGHT_X, -1.0]],
	"turn_right": [["key", KEY_RIGHT], ["axis", JOY_AXIS_RIGHT_X, 1.0]],
	"lift_up": [["key", KEY_UP], ["button", JOY_BUTTON_RIGHT_SHOULDER]],
	"lift_down": [["key", KEY_DOWN], ["button", JOY_BUTTON_LEFT_SHOULDER]],
	"extend_arm": [["key", KEY_E], ["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"retract_arm": [["key", KEY_Q], ["axis", JOY_AXIS_TRIGGER_LEFT, 1.0]],
	"hook_up": [["key", KEY_T], ["button", JOY_BUTTON_DPAD_UP]],
	"hook_down": [["key", KEY_G], ["button", JOY_BUTTON_DPAD_DOWN]],
	"intake": [["key", KEY_SPACE], ["button", JOY_BUTTON_A]],
	"release": [["key", KEY_F], ["button", JOY_BUTTON_B]],
	"start_match": [["key", KEY_ENTER], ["button", JOY_BUTTON_START]],
	"stop_match": [["key", KEY_BACKSPACE], ["button", JOY_BUTTON_Y]],
	"toggle_camera": [["key", KEY_C], ["button", JOY_BUTTON_BACK]],
	"toggle_language": [["key", KEY_L]],
	"toggle_paint": [["key", KEY_V]],
	"pause_menu": [["key", KEY_ESCAPE], ["key", KEY_P]],
}
## Acciones que se pueden reasignar (en este orden aparecen en Configuración).
const REBINDABLE := [
	"move_forward", "move_back", "move_left", "move_right", "turn_left", "turn_right",
	"lift_up", "lift_down", "extend_arm", "retract_arm", "hook_up", "hook_down",
	"intake", "release", "start_match", "stop_match", "toggle_camera",
]

## Asignación actual: acción -> {"key": binding, "pad": binding}.
var current := {}


func _ready() -> void:
	load_bindings()


func load_bindings() -> void:
	current = {}
	for action: String in BINDINGS:
		var defaults: Array = BINDINGS[action]
		current[action] = {"key": defaults[0], "pad": defaults[1] if defaults.size() > 1 else []}
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK:
		for action: String in REBINDABLE:
			for kind: String in ["key", "pad"]:
				var saved: Variant = config.get_value(action, kind, null)
				if saved is Array and _valid(saved):
					current[action][kind] = saved
	_apply()


func _apply() -> void:
	for action: String in current:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, STICK_DEADZONE)
		for kind: String in ["key", "pad"]:
			var binding: Array = current[action][kind]
			if not binding.is_empty():
				InputMap.action_add_event(action, _make_event(binding))


## Cambia la tecla ("key") o el botón/eje del control ("pad") de una acción. Si otra acción
## ya lo usaba, se intercambian (nunca quedan dos acciones con lo mismo).
func rebind(action: String, kind: String, event: InputEvent) -> bool:
	var binding := binding_from_event(event)
	if binding.is_empty() or not REBINDABLE.has(action):
		return false
	if (kind == "key") != (binding[0] == "key"):
		return false
	var previous: Array = current[action][kind]
	for other: String in current:
		if other != action and current[other][kind] == binding:
			current[other][kind] = previous
	current[action][kind] = binding
	_apply()
	return true


func reset_defaults() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	load_bindings()


func save() -> Error:
	var config := ConfigFile.new()
	for action: String in REBINDABLE:
		for kind: String in ["key", "pad"]:
			config.set_value(action, kind, current[action][kind])
	return config.save(SAVE_PATH)


## Convierte lo que el jugador presionó en una asignación ([] = no sirve).
static func binding_from_event(event: InputEvent) -> Array:
	if event is InputEventKey and event.pressed:
		var key := (event as InputEventKey).physical_keycode
		if key == KEY_ESCAPE or key == KEY_NONE:
			return []
		return ["key", key]
	if event is InputEventJoypadButton and event.pressed:
		return ["button", (event as InputEventJoypadButton).button_index]
	if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
		var motion := event as InputEventJoypadMotion
		return ["axis", motion.axis, signf(motion.axis_value)]
	return []


## Texto corto de lo asignado ("W", "Espacio", "A", "Stick izq. ↑"...).
func binding_text(action: String, kind: String) -> String:
	var binding: Array = current.get(action, {}).get(kind, [])
	if binding.is_empty():
		return "-"
	match binding[0]:
		"key":
			return OS.get_keycode_string(int(binding[1]))
		"button":
			var name_key := "PAD_BUTTON_%d" % int(binding[1])
			var translated := tr(name_key)
			return translated if translated != name_key else "B%d" % int(binding[1])
		_:
			return tr("PAD_AXIS_%d_%s" % [int(binding[1]), "+" if float(binding[2]) > 0.0 else "-"])


## Resumen de los controles para el HUD con lo que está asignado ahora (teclado o control).
func controls_summary(kind: String) -> String:
	var groups := [
		[["move_forward", "move_left", "move_back", "move_right"], "CTRL_MOVE"],
		[["turn_left", "turn_right"], "CTRL_TURN"],
		[["lift_up", "lift_down"], "CTRL_LIFT"],
		[["extend_arm", "retract_arm"], "CTRL_ARM"],
		[["hook_up", "hook_down"], "CTRL_HOOK"],
		[["intake"], "CTRL_INTAKE"],
		[["release"], "CTRL_RELEASE"],
		[["stop_match"], "CTRL_STOP"],
		[["toggle_camera"], "CTRL_CAMERA"],
	]
	var parts: Array[String] = []
	for group: Array in groups:
		var keys: Array = group[0].map(func(action: String) -> String: return binding_text(action, kind))
		parts.append("%s %s" % [_join_keys(keys), tr(group[1])])
	if kind == "key":
		parts.insert(0, "Esc %s" % tr("CTRL_PAUSE"))
		parts.append("V %s · L %s" % [tr("CTRL_PAINT"), tr("CTRL_LANGUAGE")])
	else:
		parts.insert(0, "Start %s" % tr("CTRL_PAUSE"))
	return " · ".join(parts)


## "Stick izq. ↑/Stick izq. ←/..." se lee mejor como "Stick izq.".
func _join_keys(keys: Array) -> String:
	var bases := {}
	for text: String in keys:
		bases[text.rstrip(" ↑↓←→+-")] = true
	if keys.size() > 1 and bases.size() == 1:
		return str(bases.keys()[0])
	return "/".join(keys)


func _valid(binding: Array) -> bool:
	return binding.size() >= 2 and binding[0] in ["key", "button", "axis"]


func _make_event(binding: Array) -> InputEvent:
	match binding[0]:
		"key":
			var key_event := InputEventKey.new()
			key_event.physical_keycode = binding[1]
			return key_event
		"button":
			var button_event := InputEventJoypadButton.new()
			button_event.button_index = binding[1]
			return button_event
		_:
			var axis_event := InputEventJoypadMotion.new()
			axis_event.axis = binding[1]
			axis_event.axis_value = binding[2]
			return axis_event
