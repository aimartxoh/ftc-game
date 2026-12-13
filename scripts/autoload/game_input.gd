extends Node
## Registra las acciones de entrada (teclado + gamepad) al arrancar.
## Se hace en código para que el mapa quede legible y versionado en un solo sitio.

const STICK_DEADZONE := 0.15

## acción -> lista de eventos. Formato: ["key", Key] | ["button", JoyButton] | ["axis", JoyAxis, signo]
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
	"intake": [["key", KEY_SPACE], ["button", JOY_BUTTON_A]],
	"release": [["key", KEY_F], ["button", JOY_BUTTON_B]],
	"start_match": [["key", KEY_ENTER], ["button", JOY_BUTTON_START]],
	"stop_match": [["key", KEY_BACKSPACE], ["button", JOY_BUTTON_Y]],
	"toggle_camera": [["key", KEY_C], ["button", JOY_BUTTON_BACK]],
	"toggle_language": [["key", KEY_L]],
	"toggle_paint": [["key", KEY_V]],
}


func _ready() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, STICK_DEADZONE)
		for binding: Array in BINDINGS[action]:
			InputMap.action_add_event(action, _make_event(binding))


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
