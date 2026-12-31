extends SceneTree
## Preuve des touches réassignables et du plein écran à confirmer, sans affichage : les vrais menus
## « Touches » et « Image », de vrais appuis, un vrai fichier de réglages.
##
##   godot --headless --path godot --script res://ui/bindings_proof.gd
##
## `APPDATA` doit être un dossier d'essai : le nom de son dossier doit contenir `touches`, sinon
## rien n'est lancé. Rend `BINDINGS: PASS`. Sans affichage : ni le verre, ni une vraie manette.

const Bindings := preload("res://ui/bindings.gd")
const BindingsMenu := preload("res://ui/bindings_menu.gd")
const ImageMenu := preload("res://ui/image_menu.gd")
## Les seules entrées que deux actions ont le droit de partager d'origine : l'une ne s'écoute que
## dans l'eau, l'autre qu'à terre. Dans un même groupe, aucune.
const WANTED := [
	["burst", "creature_jump", KEY_SPACE],
	["burst", "creature_jump", ["button", JOY_BUTTON_A]],
	["burst", "creature_run", ["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	["cyst", "creature_act", KEY_E],
	["cyst", "creature_act", ["button", JOY_BUTTON_X]],
	["divide", "creature_call", ["button", JOY_BUTTON_Y]],
]
## Le regard n'est pas réassignable, mais s'écoute à terre avec le reste.
const LOOKS: Array[String] = ["look_left", "look_right", "look_up", "look_down"]
const DRAWS := 300
## Constats écrits en entier pour chaque contrôle ; les autres sont comptés.
const SAID := 4

var _bad := 0
var _count := 0
var _told := {}
var _menu: BindingsMenu


func _initialize() -> void:
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().contains("touches"):
		print("BINDINGS: REFUSED (APPDATA n'est pas un dossier d'essai)")
		quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	Bindings.restore()
	_origin()
	_menu = BindingsMenu.new()
	root.add_child(_menu)
	_menu.open()
	_water_and_land()
	_every_key()
	_many_in_a_row()
	Bindings.restore()
	_menu.queue_free()
	_full_screen()
	for what: String in _told:
		if _told[what] > SAID:
			print("BINDINGS: %s: %d in all" % [what, _told[what]])
	print("BINDINGS: %d cases" % _count)
	print("BINDINGS: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	quit()


## Les touches d'origine : rien de double dans un groupe, et entre l'eau et la terre la liste
## écrite, ni plus ni moins.
func _origin() -> void:
	for group: String in Bindings.GROUPS:
		_check("origin", _doubles(_names(group)).is_empty(), str(_doubles(_names(group))))
	var land := _names("shore")
	land.append_array(LOOKS)
	_check("origin, looking around", _doubles(land).is_empty(), str(_doubles(land)))
	var found := []
	for one in _names("water"):
		for other in _names("shore"):
			if one != other:
				for entry: Variant in _both(one, other):
					found.append([one, other, entry])
	for pair: Array in found:
		_check("shared on purpose", pair in WANTED, str(pair))
	for pair: Array in WANTED:
		_check("the written list is true", pair in found, str(pair))
	for group: String in Bindings.GROUPS:
		for action in _names(group):
			_check("a key and a button each", _keys(action).size() > 0 and _pads(action).size() > 0)


## Une action qui sert dans l'eau et à terre, changée depuis l'une, ne double rien dans l'autre.
func _water_and_land() -> void:
	_press("shore", "swim_up", KEY_F)
	_check("forward on F: the water", _clean(), _mess())
	_check("forward on F: dividing takes the old one", KEY_W in _keys("divide"))
	Bindings.restore()
	# « Avancer » ne peut pas reprendre Espace telle quelle : dans l'eau, c'est l'effort.
	_press("shore", "creature_jump", KEY_W)
	_check("jump on W: the water", _clean(), _mess())
	_check("jump on W: it jumps", _keys("creature_jump") == [KEY_W])
	Bindings.restore()
	_press("shore", "swim_up", ["button", JOY_BUTTON_Y])
	_check("forward on the Y button: the water", _clean(), _mess())
	Bindings.restore()


## Chaque geste sur chaque touche d'un autre, en repartant de l'origine.
func _every_key() -> void:
	for group: String in Bindings.GROUPS:
		var entries := []
		for action in _names(group):
			for entry: Variant in _wanted_from(action):
				if entry not in entries:
					entries.append(entry)
		for action in _names(group):
			if action in Bindings.UNOFFERED:
				continue
			for entry: Variant in entries:
				_press(group, action, entry)
				var words := "%s, %s on %s" % [group, action, entry]
				_check("one press", _clean(), "%s: %s" % [words, _mess()])
				_check("one press is heard", _holds(action, entry), words)
				Bindings.restore()


## Beaucoup de changements à la suite, dans les deux onglets, sans jamais rétablir.
func _many_in_a_row() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var entries := [KEY_G, KEY_UP, ["button", JOY_BUTTON_LEFT_SHOULDER]]
	for group: String in Bindings.GROUPS:
		for action in _names(group):
			entries.append_array(_wanted_from(action))
	for i in DRAWS:
		var group: String = Bindings.GROUPS.keys()[rng.randi() % 2]
		var names := _names(group)
		var action: String = names[rng.randi() % names.size()]
		if action in Bindings.UNOFFERED:
			continue
		var entry: Variant = entries[rng.randi() % entries.size()]
		_press(group, action, entry)
		_check("in a row", _clean(), "%d: %s" % [i, _mess()])


## Le plein écran n'est écrit qu'à « Garder » : ni pendant la question, ni au retour.
func _full_screen() -> void:
	var menu := ImageMenu.new()
	root.add_child(menu)
	menu.open()
	menu._screen.chosen.emit(1)
	_check("full screen is tried", ImageMenu.Video.value("fullscreen") == true)
	_check("closed during the question", _written() == null, str(_written()))
	menu._revert.pressed.emit()
	_check("back to the window", ImageMenu.Video.value("fullscreen") == false)
	_check("nothing is written on the way back", _written() == null, str(_written()))
	menu._screen.chosen.emit(1)
	menu._answer(true)
	_check("kept", _written() == true, str(_written()))
	menu._screen.chosen.emit(0)
	_check("a window tried, then closed", _written() == true, str(_written()))
	menu._process(ImageMenu.CONFIRM_SECONDS + 1.0)
	_check("out of time", ImageMenu.Video.value("fullscreen") == true)
	menu._screen.chosen.emit(0)
	menu.close()
	_check("the menu is left", ImageMenu.Video.value("fullscreen") == true and _written() == true)
	menu.queue_free()


## Ce que lirait le prochain lancement.
func _written() -> Variant:
	var file := ConfigFile.new()
	file.load(Bindings.PATH)
	if not file.has_section_key("video", "fullscreen"):
		return null
	return file.get_value("video", "fullscreen")


## Ce qu'on peut vouloir prendre à une action : tout ce qu'elle écoute.
func _wanted_from(action: String) -> Array:
	return _keys(action) + _pads(action)


## Le vrai geste : l'onglet, la case, puis l'appui.
func _press(group: String, action: String, entry: Variant) -> void:
	var kind := "pad" if entry is Array else "key"
	_menu.show_group(group)
	(_menu._cells[[action, kind]] as Button).pressed.emit()
	var event: InputEvent
	if kind == "key":
		var key := InputEventKey.new()
		key.physical_keycode = int(entry) as Key
		key.pressed = true
		event = key
	elif entry[0] == "button":
		var button := InputEventJoypadButton.new()
		button.button_index = int(entry[1]) as JoyButton
		button.pressed = true
		event = button
	else:
		var stick := InputEventJoypadMotion.new()
		stick.axis = int(entry[1]) as JoyAxis
		stick.axis_value = float(entry[2])
		event = stick
	root.push_input(event)


func _names(group: String) -> Array[String]:
	var names: Array[String] = []
	for entry: Array in Bindings.GROUPS[group]:
		names.append(entry[0])
	return names


func _keys(action: String) -> Array:
	var out := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			out.append(int(event.physical_keycode))
	return out


func _pads(action: String) -> Array:
	var out := []
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			out.append(["button", int(event.button_index)])
		elif event is InputEventJoypadMotion:
			out.append(["axis", int(event.axis), signf(event.axis_value)])
	return out


func _holds(action: String, entry: Variant) -> bool:
	return entry in (_pads(action) if entry is Array else _keys(action))


func _both(one: String, other: String) -> Array:
	return _wanted_from(one).filter(func(entry: Variant) -> bool: return _holds(other, entry))


func _doubles(names: Array[String]) -> Array:
	var out := []
	for i in names.size():
		for j in range(i + 1, names.size()):
			for entry: Variant in _both(names[i], names[j]):
				out.append([names[i], names[j], entry])
	return out


func _clean() -> bool:
	return _mess() == "[]"


func _mess() -> String:
	var out := []
	for group: String in Bindings.GROUPS:
		out.append_array(_doubles(_names(group)))
	return str(out)


func _check(what: String, good: bool, seen := "") -> void:
	_count += 1
	if good:
		return
	_bad += 1
	_told[what] = _told.get(what, 0) + 1
	if _told[what] <= SAID:
		print("BINDINGS: FAIL %s %s" % [what, seen])
