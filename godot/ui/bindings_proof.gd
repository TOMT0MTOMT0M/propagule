extends SceneTree
## Preuve des touches réassignables, de ce qui les nomme (guide, Kyste) et du plein écran à
## confirmer, sans affichage : les vrais menus « Touches » et « Image », de vrais appuis, un vrai
## fichier de réglages, les vraies règles de la cellule.
##
##   godot --headless --path godot --script res://ui/bindings_proof.gd
##
## `APPDATA` doit être un dossier d'essai : le nom de son dossier doit contenir `touches`, sinon
## rien n'est lancé. Rend `BINDINGS: PASS`. Sans affichage : ni le verre, ni une vraie manette.

const Bindings := preload("res://ui/bindings.gd")
const BindingsMenu := preload("res://ui/bindings_menu.gd")
const ImageMenu := preload("res://ui/image_menu.gd")
const Guide := preload("res://game/guide.gd")
const Keycap := preload("res://ui/keycap.gd")
const Kyste := preload("res://editor/kyste.gd")
const Lineages := preload("res://editor/lineages.gd")
## Les seules entrées que deux actions ont le droit de partager d'origine : l'une ne s'écoute que
## dans l'eau, l'autre qu'à terre. Dans un même groupe, aucune.
const WANTED := [
	["burst", "creature_jump", KEY_SPACE],
	["burst", "creature_jump", ["button", JOY_BUTTON_A]],
	["burst", "creature_run", ["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	["cyst", "creature_act", KEY_E],
	["cyst", "creature_act", ["button", JOY_BUTTON_X]],
	["divide", "creature_call", ["button", JOY_BUTTON_Y]],
	["divide", "creature_bite", KEY_F],
]
## Le regard n'est pas réassignable, mais s'écoute à terre avec le reste.
const LOOKS: Array[String] = ["look_left", "look_right", "look_up", "look_down"]
const DRAWS := 300
## Constats écrits en entier pour chaque contrôle ; les autres sont comptés.
const SAID := 4


## Ce que le Kyste demande au monde : les règles du pont, et une cellule à montrer.
class Water:
	extends Node
	var me := {"radius": 20.0}
	var rules: Object = ClassDB.instantiate("PropaguleBridge")

	func source() -> Object:
		return rules

	func make_preview(_recipe: PackedByteArray, _radius: float, _middle: Vector2) -> Node2D:
		var node := MultiMeshInstance2D.new()
		node.material = ShaderMaterial.new()
		node.multimesh = MultiMesh.new()
		node.multimesh.use_custom_data = true
		node.multimesh.instance_count = 1
		return node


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
	_late_gesture()
	_guide()
	_cyst()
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


## Des réglages d'avant « Mordre » : les touches du joueur restent, le geste neuf prend une touche
## libre.
func _late_gesture() -> void:
	Bindings.Prefs.put(Bindings.PATH, "keys", "swim_up", KEY_F)
	Bindings.Prefs.put(Bindings.PATH, "keys", "creature_run", KEY_G)
	Bindings.Prefs.put(
		Bindings.PATH, "pads", "creature_jump", ["button", JOY_BUTTON_RIGHT_SHOULDER]
	)
	Bindings.apply()
	_check("an old key stays", _keys("swim_up") == [KEY_F] and _keys("creature_run") == [KEY_G])
	_check("the new gesture yields", _keys("creature_bite") == [KEY_T], str(_keys("creature_bite")))
	var pad := ["button", JOY_BUTTON_LEFT_SHOULDER]
	_check("on the pad too", _pads("creature_bite") == [pad], str(_pads("creature_bite")))
	_check("nothing twice on land", _doubles(_names("shore")).is_empty())
	Bindings.restore()
	_check("its own key comes back", _keys("creature_bite") == [KEY_F])


## Le guide nomme les touches du joueur, pas celles d'origine.
func _guide() -> void:
	_said("1, 2 ou 3", "la croix directionnelle")
	_press("water", "choose_2", KEY_G)
	_press("water", "choose_2", ["button", JOY_BUTTON_LEFT_SHOULDER])
	_said("1, G ou 3", "Croix gauche, LB ou Croix droite")
	Bindings.restore()


func _said(by_key: String, by_pad: String) -> void:
	var guide := Guide.new()
	guide._current = {"raw": "{choose}", "values": {}}
	_check("the guide, keyboard", guide._words() == by_key, guide._words())
	guide._pad = true
	_check("the guide, pad", guide._words() == by_pad, guide._words())
	guide.free()


## Dans le Kyste, on pousse un organite avec les touches de la nage, sur n'importe quelle manette.
func _cyst() -> void:
	_kyste_with("WASD", "Stick G", [KEY_W, KEY_D], [KEY_G, KEY_UP])
	_press("water", "swim_up", KEY_G)
	_press("water", "cyst", ["button", JOY_BUTTON_RIGHT_STICK])
	_kyste_with("GASD", "Stick G", [KEY_G, KEY_D], [KEY_W, KEY_UP])
	# La nage prend le bouton « Reposer » : elle passe avant, et l'aide ne le propose plus.
	_press("water", "swim_up", ["button", JOY_BUTTON_Y])
	var water := Water.new()
	var kyste := _open_kyste(water)
	kyste._note.text = ""
	_push(_event(["button", JOY_BUTTON_Y]))
	_check("Y swims: it puts nothing back", kyste._note.text.is_empty(), kyste._note.text)
	_check("Y swims: the help forgets it", "Y" not in _caps(kyste), str(_caps(kyste)))
	_close_kyste(kyste, water)


func _kyste_with(keys: String, stick: String, on: Array, off: Array) -> void:
	var water := Water.new()
	var kyste := _open_kyste(water)
	var caps := _caps(kyste)
	_check("the help of the Kyste", keys in caps and stick in caps, str(caps))
	_check("nothing held", not _moves(kyste))
	for code: Key in on + off:
		var event := _event(code)
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		var words := "%s, %s" % [keys, OS.get_keycode_string(code)]
		_check("a key pushes", _moves(kyste) == (code in on), words)
		event = event.duplicate()
		event.pressed = false
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	for pad in 2:
		for tilt: float in [1.0, 0.0]:
			var event := InputEventJoypadMotion.new()
			event.device = pad
			event.axis = JOY_AXIS_LEFT_X
			event.axis_value = tilt
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			_check("the stick pushes", _moves(kyste) == (tilt > 0.0), "pad %d, %s" % [pad, tilt])
	kyste._note.text = ""
	_push(_event(["button", JOY_BUTTON_X]))
	_check("X puts away", not kyste._note.text.is_empty(), Bindings.pad_name("cyst"))
	_close_kyste(kyste, water)


func _open_kyste(water: Water) -> Kyste:
	root.add_child(water)
	var kyste := Kyste.new(water, Lineages.recipe("darter"), [])
	root.add_child(kyste)
	return kyste


func _close_kyste(kyste: Kyste, water: Water) -> void:
	kyste.free()
	if water.rules is Node:
		water.rules.free()
	water.free()


## Vrai si l'organite choisi bouge, ou s'apprête à passer au cran suivant.
func _moves(kyste: Kyste) -> bool:
	kyste._reset()
	kyste._wanted = Vector2.ZERO
	var before := kyste._organelles.duplicate(true)
	kyste._process(0.02)
	return kyste._wanted != Vector2.ZERO or kyste._organelles != before


func _caps(under: Node) -> Array:
	var out := []
	for child in under.get_children():
		if child is Keycap:
			out.append(child._words)
		out.append_array(_caps(child))
	return out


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
	_push(_event(entry))


func _push(event: InputEvent) -> void:
	root.push_input(event)


## Une touche, `["button", numéro]` ou `["axis", numéro, sens]`.
func _event(entry: Variant) -> InputEvent:
	if entry is not Array:
		var key := InputEventKey.new()
		key.physical_keycode = int(entry) as Key
		key.pressed = true
		return key
	if entry[0] == "button":
		var button := InputEventJoypadButton.new()
		button.button_index = int(entry[1]) as JoyButton
		button.pressed = true
		return button
	var stick := InputEventJoypadMotion.new()
	stick.axis = int(entry[1]) as JoyAxis
	stick.axis_value = float(entry[2])
	return stick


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
