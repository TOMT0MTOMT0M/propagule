extends RefCounted
## Touches et boutons réassignables (décision 49). Les valeurs par défaut sont celles du projet
## et de `shore/controls.gd` ; seuls les changements sont enregistrés (`user://settings.cfg`).

const ShoreControls := preload("res://shore/controls.gd")
const Prefs := preload("res://ui/prefs.gd")
const PATH := Prefs.SETTINGS
## [action, mots] ; les actions d'un même groupe ne partagent jamais une touche.
const GROUPS := {
	"water":
	[
		["swim_up", "Nager vers le haut"],
		["swim_down", "Nager vers le bas"],
		["swim_left", "Nager à gauche"],
		["swim_right", "Nager à droite"],
		["burst", "Effort, inspirer"],
		["divide", "Se diviser"],
		["cyst", "Former le Kyste"],
		["choose_1", "Première ébauche"],
		["choose_2", "Deuxième ébauche"],
		["choose_3", "Troisième ébauche"],
	],
	"shore":
	[
		["swim_up", "Avancer"],
		["swim_down", "Reculer"],
		["swim_left", "Aller à gauche"],
		["swim_right", "Aller à droite"],
		["creature_run", "Courir"],
		["creature_jump", "Bondir, voler, remonter"],
		["creature_crouch", "Se baisser, piquer, plonger"],
		["creature_act", "Manger, boire, dormir"],
		["creature_call", "Crier"],
		["creature_bite", "Mordre"],
	],
}
## Gestes que le menu « Touches » ne propose pas : le monde ouvert n'écoute pas encore « Crier ».
## L'action, sa touche et le réglage déjà enregistré restent, et l'ancienne rive l'entend. À vider
## avec le lot S6 de `docs/specs/041-se-montrer.md`, où le geste devient « Se montrer ».
## « Mordre » non plus n'est pas encore écouté : retirer `"creature_bite"` avec le lot C de
## `docs/specs/054-la-carcasse-entamee.md`, le jour où `open_life.gd` lit la touche.
const UNOFFERED: Array[String] = ["creature_call", "creature_bite"]
## Gestes ajoutés après coup : si le joueur a déjà donné leur touche d'origine à un autre, la sienne
## reste, et le geste neuf prend la première libre de ces listes.
const LATE: Array[String] = ["creature_bite"]
const SPARE := {
	"keys": [KEY_F, KEY_G, KEY_T, KEY_R, KEY_B],
	"pads":
	[
		["button", JOY_BUTTON_RIGHT_SHOULDER],
		["button", JOY_BUTTON_LEFT_SHOULDER],
		["button", JOY_BUTTON_RIGHT_STICK],
		["button", JOY_BUTTON_LEFT_STICK],
	],
}
const PAD_NAMES := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Select",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "Croix haut",
	JOY_BUTTON_DPAD_DOWN: "Croix bas",
	JOY_BUTTON_DPAD_LEFT: "Croix gauche",
	JOY_BUTTON_DPAD_RIGHT: "Croix droite",
}
## Autant de manettes que Godot en suit.
const PADS := 16
const KEY_NAMES := {
	KEY_SPACE: "Espace",
	KEY_SHIFT: "Maj",
	KEY_CTRL: "Ctrl",
	KEY_ALT: "Alt",
	KEY_ENTER: "Entrée",
	KEY_TAB: "Tab",
	KEY_UP: "Haut",
	KEY_DOWN: "Bas",
	KEY_LEFT: "Gauche",
	KEY_RIGHT: "Droite",
	KEY_BACKSPACE: "Retour",
	KEY_DELETE: "Suppr",
}

static var _defaults := {}


## À appeler au démarrage, et sans danger ensuite.
static func apply() -> void:
	_load()
	_make_room()


## Les touches d'origine, puis celles du joueur.
static func _load() -> void:
	_prepare()
	var file := Prefs.read(PATH)
	for action: String in _defaults:
		_set_events(action, _defaults[action])
		var code: int = Prefs.fit(file.get_value("keys", action, 0), 0)
		if code > 0:
			_put_key(action, code)
		var packed: Variant = file.get_value("pads", action, [])
		if _is_pad(packed):
			_put_pad(action, packed)


static func actions() -> Array:
	_prepare()
	return _defaults.keys()


## Change la touche d'une action ; celle qui l'avait reprend l'ancienne.
static func rebind_key(action: String, code: Key) -> void:
	_give("keys", action, int(code))
	_make_room()


static func rebind_pad(action: String, event: InputEvent) -> void:
	_give("pads", action, _pack(event))
	_make_room()


static func restore() -> void:
	Prefs.change(
		PATH,
		func(file: ConfigFile) -> void:
			for section: String in ["keys", "pads"]:
				if file.has_section(section):
					file.erase_section(section)
	)
	apply()


static func key_of(action: String) -> int:
	var shown: Variant = _shown("keys", action)
	return 0 if shown == null else shown


## Force d'appui, de 0 à 1, sur ce que le menu montre pour cette action, quelle que soit la manette.
## Les flèches, seconde touche de la nage, n'y comptent pas : dans un écran, elles vont d'un bouton
## à l'autre.
static func strength(action: String) -> float:
	if Input.is_physical_key_pressed(key_of(action) as Key):
		return 1.0
	var packed: Array = _shown("pads", action)
	var most := 0.0
	for pad in PADS:
		if packed[0] == "button":
			most = maxf(most, float(Input.is_joy_button_pressed(pad, packed[1])))
		else:
			most = maxf(most, Input.get_joy_axis(pad, packed[1]) * packed[2])
	return most


## Cet événement vient-il de ce que `strength` lit ? Un stick, dans un sens comme dans l'autre.
static func is_shown(action: String, event: InputEvent) -> bool:
	if event is InputEventKey:
		return _code(event) == key_of(action)
	if event is InputEventJoypadMotion:
		var packed: Array = _shown("pads", action)
		return packed[0] == "axis" and packed[1] == event.axis
	return event is InputEventJoypadButton and _pack(event) == _shown("pads", action)


## Nom de la touche sur le clavier du joueur (la touche physique W se lit Z en azerty).
static func key_name(action: String) -> String:
	var code := key_of(action)
	if code == 0:
		return "—"
	if KEY_NAMES.has(code):
		return KEY_NAMES[code]
	var local := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
	if KEY_NAMES.has(local):
		return KEY_NAMES[local]
	var words := OS.get_keycode_string(local if local != 0 else code as Key)
	return words if not words.is_empty() else OS.get_keycode_string(code as Key)


static func pad_name(action: String) -> String:
	var shown: Variant = _shown("pads", action)
	if shown == null:
		return "—"
	var packed: Array = shown
	if packed[0] == "button":
		return PAD_NAMES.get(int(packed[1]), "Bouton %d" % int(packed[1]))
	var axis := int(packed[1])
	if axis == JOY_AXIS_TRIGGER_LEFT:
		return "LT"
	if axis == JOY_AXIS_TRIGGER_RIGHT:
		return "RT"
	var stick := "Stick g." if axis < JOY_AXIS_RIGHT_X else "Stick d."
	var vertical := axis == JOY_AXIS_LEFT_Y or axis == JOY_AXIS_RIGHT_Y
	var way := ("haut" if float(packed[2]) < 0.0 else "bas") if vertical else ""
	if not vertical:
		way = "gauche" if float(packed[2]) < 0.0 else "droite"
	return "%s %s" % [stick, way]


static func _prepare() -> void:
	if not _defaults.is_empty():
		return
	ShoreControls.ensure()
	if not InputMap.has_action("cyst"):
		InputMap.add_action("cyst", 0.2)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		InputMap.action_add_event("cyst", key)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = JOY_BUTTON_X
		InputMap.action_add_event("cyst", button)
	for group: String in GROUPS:
		for entry: Array in GROUPS[group]:
			_defaults[entry[0]] = InputMap.action_get_events(entry[0]).duplicate()


static func _set_events(action: String, events: Array) -> void:
	InputMap.action_erase_events(action)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


static func _put_key(action: String, code: int) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)
	var made := InputEventKey.new()
	made.physical_keycode = code as Key
	InputMap.action_add_event(action, made)


## Ce que `_pack` a rangé, et non autre chose lu dans le fichier.
static func _is_pad(packed: Variant) -> bool:
	if packed is not Array or packed.size() < 2 or not (packed[1] is int or packed[1] is float):
		return false
	if packed[0] is not String or packed[0] != "axis":
		return packed[0] is String and packed[0] == "button"
	return packed.size() > 2 and (packed[2] is int or packed[2] is float)


static func _put_pad(action: String, packed: Array) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			InputMap.action_erase_event(action, event)
	var made: InputEvent
	if packed[0] == "button":
		made = InputEventJoypadButton.new()
		made.button_index = int(packed[1]) as JoyButton
	else:
		made = InputEventJoypadMotion.new()
		made.axis = int(packed[1]) as JoyAxis
		made.axis_value = float(packed[2])
	made.device = -1
	InputMap.action_add_event(action, made)


## Donne `wanted` à `action`. « Avancer » sert dans l'eau et à terre : on cherche qui l'avait dans
## tous ses groupes, pas seulement dans celui qu'on lit. Celle qui la perd reprend l'ancienne, et la
## cherche à son tour dans les siens. Celle qui ne l'avait qu'en second (RT pour l'effort) la perd
## et garde la première. `moved` : une action ne bouge qu'une fois.
static func _give(
	section: String, action: String, wanted: Variant, moved: Array[String] = []
) -> void:
	var old: Variant = _shown(section, action)
	if old == wanted:
		return
	moved.append(action)
	_store(section, action, wanted)
	_load()
	for other in _rivals(action):
		var held := _held(section, other)
		if other in moved or wanted not in held:
			continue
		if held[0] != wanted:
			_store(section, other, held[0])
			_load()
		elif old != null:
			_give(section, other, old, moved)


## Rien n'est enregistré : rétablir les touches rend au geste la sienne.
static func _make_room() -> void:
	for action in LATE:
		for section: String in SPARE:
			var taken := []
			for other in _rivals(action):
				taken.append_array(_held(section, other))
			if _shown(section, action) not in taken:
				continue
			for entry: Variant in SPARE[section]:
				if entry in taken:
					continue
				if section == "keys":
					_put_key(action, entry)
				else:
					_put_pad(action, entry)
				break


## Les actions qui partagent au moins un groupe avec celle-ci.
static func _rivals(action: String) -> Array[String]:
	var found: Array[String] = []
	for group: String in GROUPS:
		var names: Array = GROUPS[group].map(func(entry: Array) -> String: return entry[0])
		if action in names:
			for other: String in names:
				if other != action and other not in found:
					found.append(other)
	return found


## Ce que le menu montre pour cette action, ou `null`.
static func _shown(section: String, action: String) -> Variant:
	var held := _held(section, action)
	return null if held.is_empty() else held[0]


## Tout ce que cette action écoute, ce que le menu montre en premier : à la manette, le bouton
## passe devant la gâchette et le stick.
static func _held(section: String, action: String) -> Array:
	var first := []
	var second := []
	for event in InputMap.action_get_events(action):
		if section == "keys" and event is InputEventKey:
			first.append(_code(event))
		elif section == "pads" and event is InputEventJoypadButton:
			first.append(_pack(event))
		elif section == "pads" and event is InputEventJoypadMotion:
			second.append(_pack(event))
	return first + second


static func _code(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode != 0 else event.keycode


static func _pack(event: InputEvent) -> Array:
	if event is InputEventJoypadButton:
		return ["button", event.button_index]
	return ["axis", event.axis, signf(event.axis_value)]


static func _store(section: String, action: String, what: Variant) -> void:
	Prefs.put(PATH, section, action, what)
