extends RefCounted
## Commandes de la créature, ajoutées au démarrage à celles du projet. Le déplacement reprend
## les actions `swim_*` : mêmes touches physiques, même stick.

const Settings := preload("res://ui/settings.gd")

const KEYS := {
	"creature_run": [KEY_SHIFT],
	"creature_jump": [KEY_SPACE],
	"creature_crouch": [KEY_CTRL],
	"creature_act": [KEY_E],
	"creature_call": [KEY_V],
	"creature_bite": [KEY_F],
}
const PADS := {
	"creature_jump": JOY_BUTTON_A,
	"creature_act": JOY_BUTTON_X,
	"creature_call": JOY_BUTTON_Y,
	"creature_bite": JOY_BUTTON_RIGHT_SHOULDER,
}
const CLICKS := {
	"creature_act": MOUSE_BUTTON_LEFT,
	"creature_bite": MOUSE_BUTTON_RIGHT,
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
	for action: String in CLICKS:
		var click := InputEventMouseButton.new()
		click.button_index = CLICKS[action]
		InputMap.action_add_event(action, click)


## Un réglage du joueur, ou `fallback` tant que la clé n'existe pas.
static func option(key: String, fallback: Variant) -> Variant:
	if not Settings.DEFAULTS.has(key):
		return fallback
	var value: Variant = Settings.value(key)
	return fallback if value == null else value


## Un stick à zone morte ronde, puis réponse progressive (`curve` > 1 : fin près du centre).
static func stick(
	left: String, right: String, up: String, down: String, dead_key: String, curve: float
) -> Vector2:
	var raw := Input.get_vector(left, right, up, down, 0.0)
	var dead := clampf(float(option(dead_key, 0.2)), 0.0, 0.9)
	var far := raw.length()
	if far <= dead:
		return Vector2.ZERO
	return raw / far * pow(minf((far - dead) / (1.0 - dead), 1.0), curve)
