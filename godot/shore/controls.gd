extends RefCounted
## Commandes de la créature, ajoutées au démarrage à celles du projet. Le déplacement reprend
## les actions `swim_*` : mêmes touches physiques, même stick.

const KEYS := {
	"creature_run": [KEY_SHIFT],
	"creature_jump": [KEY_SPACE],
	"creature_crouch": [KEY_CTRL],
	"creature_act": [KEY_E],
	"creature_call": [KEY_V],
}
const PADS := {
	"creature_jump": JOY_BUTTON_A,
	"creature_act": JOY_BUTTON_X,
	"creature_call": JOY_BUTTON_Y,
}
const AXES := {
	"creature_run": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	"creature_crouch": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
}


static func ensure() -> void:
	if InputMap.has_action("creature_run"):
		return
	for action: String in KEYS.keys() + AXES.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
	for action: String in KEYS:
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	for action: String in PADS:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = PADS[action]
		InputMap.action_add_event(action, event)
	for action: String in AXES:
		var event := InputEventJoypadMotion.new()
		event.device = -1
		event.axis = AXES[action][0]
		event.axis_value = AXES[action][1]
		InputMap.action_add_event(action, event)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("creature_act", click)
