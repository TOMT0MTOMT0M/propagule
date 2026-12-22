extends Control
## La Trame (spec 011, tranche 1) : le joueur compose le corps qui sortira de l'eau.
## Branchement : `var t := preload("res://editor/trame.gd").new()`, `add_child(t)`, `t.open(life,
## site)` ; `life` = `bridge.cell_life()` plus `"cell": bridge.lineage()["recipe"]`, `site` = clé du
## lieu ; `composed(choices)` rend les choix (forme de `TrameSim.choices()`, plus `bytes` et
## `recipe` du corps), `cancelled` referme sans rien composer. L'appelant libère l'écran.

signal composed(choices: Dictionary)
signal cancelled

const Membrane := preload("res://ui/membrane.gd")
const Caption := preload("res://ui/caption.gd")
const Bindings := preload("res://ui/bindings.gd")
const ShoreControls := preload("res://shore/controls.gd")
const Rules := preload("res://editor/trame_rules.gd")
const Stage := preload("res://editor/trame_stage.gd")
const Card := preload("res://editor/trame_card.gd")
const Readout := preload("res://editor/trame_readout.gd")
const Cloth := preload("res://editor/trame_cloth.gd")
const Marks := preload("res://editor/trame_marks.gd")
const Hints := preload("res://editor/trame_hints.gd")
const Words := preload("res://editor/trame_words.gd")
const Breath := preload("res://editor/trame_breath.gd")
const Sound := preload("res://audio/trame/trame_sound.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const GESTURES := ["Régime", "Bouche", "Yeux"]
const DIET := 0
const MOUTH := 1
const EYES := 2
const SOUNDS: Array[StringName] = [&"diet", &"mouth", &"eyes"]
const SIZES := {MOUTH: ["mouth_size", 60, 160], EYES: ["eyes_size", 60, 200]}
## Sortes de pièces rendues par `TrameSim.compose`.
const PART_MOUTH := 1
const PART_EYES := 2
## Tenir « agir » ce temps fait sortir de l'eau ; relâché avant `TAP`, la touche garde son autre
## sens (geste suivant, corps hérité).
const HOLD := 3.0
const TAP := 0.35
const REPEAT := 0.14
const BREATHE := "Inspirer (maintiens)"
const MARGIN := 40.0
## Le plus petit texte de l'écran : lisible sur une télévision.
const SMALL_PX := 22

## Faux : pas de construction à l'ouverture (essais).
var intro := true
var choices := {}
var gesture := DIET

var _rules: Rules
var _cell := PackedByteArray()
var _body := {}
var _inherited := {}
var _lines: Array = []
var _stage: Stage
var _marks := Marks.new()
var _left: Card
var _right: Card
var _bottom: Card
var _caption := Caption.new()
var _waiting := Caption.new()
var _waiting_words: Label
var _waited := 0.0
var _said := ""
var _readout := Readout.new()
var _cloth := Cloth.new()
var _sound := Sound.new()
var _tabs: Array[Button] = []
var _pages: Array[VBoxContainer] = []
var _diets: Array[Button] = []
var _pairs: Array[Button] = []
var _size_words := {}
var _more := {}
var _place_words := {}
var _extra_words := {}
var _hints := Hints.new()
var _state: Label
var _breathe: Button
var _keep: Button
var _fill := Control.new()
var _pad := false
var _holding := ""
var _held := 0.0
var _wait := 0.0
var _dragging := false
var _turning := false
var _clock := 0.0
var _done := true
var _asked: Array = []
## Le cran sous la souris, pour le préparer une fois.
var _aimed := {}
var _breath: Breath
var _greeted := false
## Yeux du corps hérité : il n'en a pas toujours deux.
var _heir_eyes := 2


func _init() -> void:
	theme = THEME
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	Bindings.apply()
	ShoreControls.ensure()
	_build_stage()
	add_child(_marks)
	_build_left()
	_build_right()
	_build_bottom()
	add_child(_caption)
	_waiting_words = _label("", &"Lead")
	_waiting.add_line(_waiting_words)
	_waiting.visible = false
	add_child(_waiting)
	add_child(_sound)
	_breath = Breath.new(_stage, _sound)
	visible = false
	if not _asked.is_empty():
		open(_asked[0], _asked[1])


## `life` : `PropaguleBridge.cell_life()`, plus `cell` (recette de la cellule, sinon celle de
## départ). `site` : clé du lieu, "" : aucun.
func open(life: Dictionary, site: String) -> void:
	if not is_node_ready():
		_asked = [life, site]
		return
	_rules = Rules.new(life, site)
	_cell = life.get("cell", PackedByteArray())
	if _cell.is_empty():
		var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
		bridge.start_game({})
		_cell = bridge.lineage()["recipe"]
	_stage.set_cell(_cell)
	choices = _fresh()
	_body = _compose(choices)
	if _body.is_empty():
		push_error("TRAME: the cell was refused")
		return
	_inherited = _senses_of(_body)
	_heir_eyes = _eyes_of(_body)
	_wear()
	select_gesture(DIET)
	_done = false
	visible = true
	_greeted = false
	if intro:
		_breath.open(_body["recipe"])


## Change de geste : 0 régime, 1 bouche, 2 yeux.
func select_gesture(index: int) -> void:
	var next := posmod(index, GESTURES.size())
	if next != gesture and not _done:
		_sound.gesture(SOUNDS[next], 0.0)
	gesture = next
	_stage.view = gesture
	_stage.yaw = 0.0
	_stage.pitch = 0.0
	for i in GESTURES.size():
		_tabs[i].set_pressed_no_signal(i == gesture)
		_pages[i].visible = i == gesture
	_refresh()
	_first_of(gesture).grab_focus.call_deferred()


## Essaie ces choix ; faux s'ils sont trop chers ou refusés.
func try_choices(wanted: Dictionary) -> bool:
	var next := choices.duplicate(true)
	next.merge(wanted, true)
	if next == choices:
		return true
	var asked := _rules.price(next)
	if not _rules.accepts(asked) and asked > _rules.price(choices):
		_cloth.refuse(asked)
		_flash_refused(wanted)
		_sound.refuse()
		_say("Ta cellule n'a pas amassé assez d'étoffe pour ça.")
		_show_controls()
		return false
	var made := _compose(next)
	if made.is_empty():
		return false
	choices = next
	_body = made
	_breath.changed()
	_wear()
	_refresh()
	var spent := float(_rules.price(choices) - Rules.INHERITED)
	_sound.gesture(SOUNDS[gesture], clampf(spent / _rules.budget(), 0.0, 1.0))
	return true


## Fait pousser d'avance le corps que donneraient ces choix, s'ils sont abordables.
func prepare(wanted: Dictionary) -> void:
	var next := choices.duplicate(true)
	next.merge(wanted, true)
	if _done or next == choices or not _rules.accepts(_rules.price(next)):
		return
	var made := _compose(next)
	if not made.is_empty():
		_stage.prepare(made["recipe"])


## Survol ou focus d'un bouton : on prépare ce qu'il donnerait.
func _foresees(button: Button, wanted: Callable) -> void:
	var soon := func() -> void: prepare(wanted.call())
	button.mouse_entered.connect(soon)
	button.focus_entered.connect(soon)


## Le bouton dont le choix vient d'être refusé rougit un instant.
func _flash_refused(wanted: Dictionary) -> void:
	var button: Button = null
	if wanted.has("eye_pairs"):
		button = _pairs[int(wanted["eye_pairs"]) - 1]
	elif wanted.has("diet"):
		button = _diets[int(wanted["diet"]) - 1]
	for which: int in SIZES:
		if wanted.has(SIZES[which][0]):
			button = _more[which]
	if button == null:
		return
	# L'encre des cartes ignore `modulate` : le refus se lit sur un bord rouge-orangé.
	var box: StyleBoxFlat = button.get_theme_stylebox("normal")
	if box.border_color == Membrane.DANGER:
		return
	var hover: StyleBox = button.get_theme_stylebox("hover")
	var red := box.duplicate() as StyleBoxFlat
	red.set_border_width_all(4)
	red.border_color = Membrane.DANGER
	button.add_theme_stylebox_override("normal", red)
	button.add_theme_stylebox_override("hover", red)
	# Attaché au bouton : rien ne reste à rappeler si l'écran se ferme avant.
	var back := button.create_tween()
	back.tween_interval(Cloth.SHOWN)
	back.tween_callback(
		func() -> void:
			button.add_theme_stylebox_override("normal", box)
			button.add_theme_stylebox_override("hover", hover)
	)


func _fresh() -> Dictionary:
	return {
		"diet": int(_rules.leanings()["diet"]),
		"mouth": {},
		"mouth_size": 100,
		"eyes": {},
		"eyes_size": 100,
		"eye_pairs": 1,
	}


func _compose(wanted: Dictionary) -> Dictionary:
	var bytes: PackedByteArray = ClassDB.class_call_static("TrameSim", "choice_bytes", wanted)
	if bytes.is_empty():
		return {}
	var made: Dictionary = ClassDB.class_call_static("TrameSim", "compose", _cell, bytes)
	if not made.is_empty():
		made["bytes"] = bytes
	return made


func _eyes_of(body: Dictionary) -> int:
	var count := 0
	for part: Dictionary in body.get("parts", []):
		if part["kind"] == PART_EYES:
			count += part["positions"].size()
	return count


func _senses_of(body: Dictionary) -> Dictionary:
	return _rules.sharpen(body["capabilities"]["senses"])


func _wear() -> void:
	_stage.wear(_body["recipe"])
	_lines = ClassDB.class_call_static("TrameSim", "lines", _body["recipe"])
	var lean := 0.0
	for line: Dictionary in _lines:
		if line["eyes"]:
			for point: Vector3 in line["positions"]:
				lean += point.x
	_stage.side = -1.0 if lean < 0.0 else 1.0


# --- Construction de l'écran ---


func _build_stage() -> void:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(frame)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.handle_input_locally = false
	frame.add_child(view)
	_stage = Stage.new()
	view.add_child(_stage)


func _build_left() -> void:
	_left = Card.new(430.0, 10)
	_left.place = func(extent: Vector2) -> Vector2:
		return Vector2(MARGIN, roundf((size.y - extent.y) * 0.42))
	add_child(_left)
	_left.add(_label("La Trame", &"CardTitle"))
	_state = _label("Le corps qui sortira de l'eau.", &"Small")
	_left.add(_state)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for i in GESTURES.size():
		var tab := _chip(GESTURES[i], true)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(select_gesture.bind(i))
		tabs.add_child(tab)
		_tabs.append(tab)
	_left.add(tabs)
	for i in GESTURES.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		_pages.append(page)
	for diet: int in [1, 2]:
		var button := _chip("", true)
		button.custom_minimum_size.y = 78.0
		button.pressed.connect(func() -> void: try_choices({"diet": diet}))
		_pages[DIET].add_child(button)
		_foresees(button, func() -> Dictionary: return {"diet": diet})
		_diets.append(button)
	_build_part(MOUTH, "mouth", "Reprendre la place héritée")
	_build_part(EYES, "eyes", "Reprendre les yeux hérités")
	for count: int in [1, 2]:
		var button := _chip("", true)
		button.pressed.connect(func() -> void: try_choices({"eye_pairs": count}))
		_pages[EYES].add_child(button)
		_foresees(button, func() -> Dictionary: return {"eye_pairs": count})
		_pairs.append(button)
	for page in _pages:
		_left.add(page)
	_left.add(_hints)


func _build_part(which: int, key: String, back_words: String) -> void:
	var page := _pages[which]
	var place := _label("", &"Value")
	page.add_child(place)
	_place_words[which] = place
	var back := _chip(back_words, false)
	back.pressed.connect(func() -> void: try_choices({key: {}}))
	page.add_child(back)
	_foresees(back, func() -> Dictionary: return {key: {}})
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var less := _chip("−", false)
	var words := _label("", &"Value")
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := _chip("+", false)
	for pair: Array in [[less, -1], [more, 1]]:
		var button: Button = pair[0]
		button.custom_minimum_size.x = 76.0
		button.pressed.connect(_step_size.bind(pair[1]))
		var size_key: String = SIZES[which][0]
		_foresees(button, func() -> Dictionary: return {size_key: _sized(which, pair[1])})
	row.add_child(less)
	row.add_child(words)
	row.add_child(more)
	_more[which] = more
	page.add_child(row)
	_size_words[which] = words
	var extra := _label("", &"Small")
	extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra.custom_minimum_size.x = 430.0
	page.add_child(extra)
	_extra_words[which] = extra


func _build_right() -> void:
	_right = Card.new(330.0, 8)
	_right.place = func(extent: Vector2) -> Vector2:
		return Vector2(size.x - extent.x - MARGIN, roundf((size.y - extent.y) * 0.42))
	add_child(_right)
	_right.add(_label("Ses sens", &"CardTitle"))
	_readout.custom_minimum_size.x = 330.0
	_right.add(_readout)


func _build_bottom() -> void:
	_bottom = Card.new(820.0, 8)
	_bottom.place = func(extent: Vector2) -> Vector2:
		return Vector2(roundf((size.x - extent.x) * 0.5), size.y - extent.y - MARGIN * 0.7)
	add_child(_bottom)
	_bottom.add(_cloth)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_keep = _chip("Garder le corps hérité", false)
	_keep.pressed.connect(func() -> void: _finish(_fresh()))
	_breathe = _chip(BREATHE, false)
	_breathe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var goal := Membrane.chip(Color(Membrane.GOAL, 0.85), 22.0)
	for state: String in ["normal", "hover", "pressed"]:
		_breathe.add_theme_stylebox_override(state, goal)
	_breathe.button_down.connect(_begin.bind("button"))
	_breathe.button_up.connect(_release.bind("button"))
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fill.draw.connect(_draw_fill)
	_breathe.add_child(_fill)
	row.add_child(_keep)
	row.add_child(_breathe)
	_bottom.add(row)
	_keep.focus_neighbor_left = _keep.get_path_to(_tabs[0])


func _label(words: String, kind: StringName) -> Label:
	var label := Label.new()
	label.text = words
	label.theme_type_variation = kind
	label.add_theme_color_override("font_color", Membrane.INK)
	if kind == &"Small":
		label.add_theme_font_size_override("font_size", SMALL_PX)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Une pastille : remplie quand elle est choisie, cerclée d'encre quand elle a le focus.
func _chip(words: String, toggle: bool) -> Button:
	var button := Button.new()
	button.text = words
	button.toggle_mode = toggle
	button.custom_minimum_size.y = 52.0
	var plain := Membrane.chip(Color(0.05, 0.20, 0.22, 0.13), 22.0)
	var over := Membrane.chip(Color(0.05, 0.20, 0.22, 0.22), 22.0)
	var chosen := Membrane.chip(Color(1.0, 1.0, 0.98, 0.95), 22.0)
	chosen.set_border_width_all(2)
	chosen.border_color = Color(0.05, 0.33, 0.36)
	var ring := Membrane.chip(Color(1.0, 1.0, 1.0, 0.0), 22.0)
	ring.draw_center = false
	ring.set_border_width_all(4)
	ring.border_color = Membrane.INK
	ring.set_expand_margin_all(4.0)
	for box: StyleBoxFlat in [plain, over, chosen]:
		box.content_margin_left = 16.0
		box.content_margin_right = 16.0
	button.add_theme_stylebox_override("normal", plain)
	button.add_theme_stylebox_override("hover", over)
	button.add_theme_stylebox_override("pressed", chosen)
	button.add_theme_stylebox_override("hover_pressed", chosen)
	button.add_theme_stylebox_override("focus", ring)
	for state: String in ["font", "font_hover", "font_pressed", "font_hover_pressed", "font_focus"]:
		button.add_theme_color_override(state + "_color", Membrane.INK)
	return button


func _first_of(which: int) -> Button:
	if which == DIET:
		return _diets[int(choices["diet"]) - 1]
	return _tabs[which]


# --- Ce que l'écran dit ---


func _refresh() -> void:
	var senses := _senses_of(_body)
	var asked := _rules.price(choices)
	_cloth.show_cloth(_rules.budget(), asked, _rules.spare(asked))
	_show_senses(senses)
	_show_controls()
	_say(_sentence(senses))


func _show_controls() -> void:
	var leaning: int = _rules.leanings()["diet"]
	var names := ["Brouteur", "Mêle-tout"]
	for i in 2:
		var cost := _rules.price(_with("diet", i + 1)) - _rules.price(_with("diet", leaning))
		var note := "offert par ta cellule" if i + 1 == leaning else "+ %d %% d'étoffe" % cost
		_diets[i].text = "%s\n%s" % [names[i], note]
		_diets[i].set_pressed_no_signal(int(choices["diet"]) == i + 1)
	var extra := _rules.price(_with("eye_pairs", 2)) - _rules.price(_with("eye_pairs", 1))
	var kept: bool = choices["eyes"].is_empty() and _heir_eyes != 2
	_pairs[0].text = "Yeux hérités : %d" % _heir_eyes if kept else "Une paire d'yeux"
	_pairs[1].text = "Deux paires · + %d %% d'étoffe" % extra
	for i in 2:
		_pairs[i].set_pressed_no_signal(int(choices["eye_pairs"]) == i + 1)
	for which: int in SIZES:
		var key: String = SIZES[which][0]
		var cost := _rules.price(choices) - _rules.price(_with(key, 100))
		var words := "Taille %d %%" % choices[key]
		_size_words[which].text = words + (" · + %d %%" % cost if cost > 0 else "")
	_place_words[MOUTH].text = (
		"Place : héritée" if choices["mouth"].is_empty() else "Place : choisie"
	)
	_place_words[EYES].text = (
		"Place : héritée" if choices["eyes"].is_empty() else "Place : choisie"
	)
	var lean := _rules.leanings()
	_extra_words[MOUTH].text = (
		"Ta Cornue : l'agrandir ne donne pas plus faim."
		if lean["easy_mouth"]
		else "Plus grande : plus vite rassasié, tête plus lourde."
	)
	_extra_words[EYES].text = (
		"Ta Braise : tu vois plus loin la nuit."
		if int(lean["night"]) > 100
		else "Plus grands : la nuit s'éclaire, la faim monte."
	)
	if kept:
		_extra_words[EYES].text = "Les placer remplace tous les yeux hérités par une paire."
	_show_hint()


func _with(key: String, value: Variant) -> Dictionary:
	var other := choices.duplicate()
	other[key] = value
	return other


## Les commandes du geste en cours, pour le périphérique en main.
func _show_hint() -> void:
	_hints.show_for(_pad, gesture != DIET)


func _show_senses(senses: Dictionary) -> void:
	var old := _inherited
	var rows: Array = []
	for row: Array in [
		["Champ de vue", "field", TAU],
		["Vu des deux yeux", "overlap", TAU],
		["Vue de nuit", "night", 1.0],
	]:
		var now := roundi(float(senses[row[1]]) / row[2] * 100.0)
		var was := roundi(float(old[row[1]]) / row[2] * 100.0)
		var danger: bool = row[1] == "night" and now - was <= -15
		rows.append([row[0], now / 100.0, was / 100.0, "%d %%" % now, _gap(now - was), danger])
	for row: Array in [
		["Portée de bouche", "mouth_reach"],
		["Bouchée", "bite"],
		["Hauteur d’œil", "eye_height"],
	]:
		var now := roundi(float(senses[row[1]]) / maxf(float(old[row[1]]), 0.001) * 100.0)
		rows.append([row[0], now / 200.0, 0.5, "%d %%" % now, _gap(now - 100), false])
	var more := _rules.upkeep(choices)
	rows.append(["Faim", (100 + more) / 200.0, 0.5, "%d %%" % (100 + more), _gap(more), false])
	# Ce qui change d'abord ; le reste attend en gris, en dessous.
	var first := rows.filter(func(row: Array) -> bool: return row[4] != "=")
	var rest := rows.filter(func(row: Array) -> bool: return row[4] == "=")
	_readout.eyes = _eyes_of(_body)
	_readout.show_senses(senses["field"], senses["overlap"], old["field"], first + rest)


static func _gap(points: int) -> String:
	if points == 0:
		return "="
	return "%s %d" % ["+" if points > 0 else "−", absi(points)]


func _sentence(senses: Dictionary) -> String:
	if gesture == DIET:
		return Words.diet(int(choices["diet"]))
	if gesture == MOUTH:
		return Words.mouth(senses, _inherited)
	return Words.eyes(senses, _eyes_of(_body))


func _say(words: String) -> void:
	if words == _said:
		return
	_said = words
	_caption.clear()
	var label := _label(words, &"Lead")
	_caption.add_line(label)


# --- En marche ---


func _process(delta: float) -> void:
	if _done or not visible:
		return
	_clock += delta
	if not _greeted and _sound.is_ready():
		_greeted = true
		_sound.open()
	Membrane.advance(_clock, Vector2(_stage.yaw, _stage.pitch) * 4.0)
	_caption.position = Vector2(size.x * 0.5, MARGIN * 0.7)
	_show_waiting(delta)
	_turn(delta)
	_push(delta)
	_show_marks()
	var senses := _senses_of(_body)
	var living := not _stage.shows_build()
	_stage.show_field(senses["field"], senses["overlap"], gesture == EYES and living)
	_stage.show_reach(senses["mouth_reach"], gesture == MOUTH and living)
	_stage.look_toward(_stage.camera.position if gesture == DIET else Vector3.INF)
	if _holding != "":
		_held += delta
		# Le remplissage écrit « Inspire… » : les mots du bouton s'effacent dessous.
		if _held > TAP:
			_breathe.text = ""
		_fill.queue_redraw()
		if _held > TAP:
			_breath.inhale(delta, HOLD - _held, _body["recipe"])
		if _held >= HOLD:
			_holding = ""
			_breathe.text = "Inspire…"
			_finish(choices)
	_breath.advance(delta, _holding != "", _body["recipe"])


## Une goutte discrète pendant que la peau pousse ; l'ancien corps reste, vivant.
func _show_waiting(delta: float) -> void:
	_waited = 0.0 if _stage.is_settled() or _breath.opening else _waited + delta
	_waiting.visible = _waited > 0.12
	if not _waiting.visible:
		return
	var dots := 3 if Membrane.reduced else 1 + int(_waited * 3.0) % 3
	_waiting_words.text = "La peau se referme " + "·".repeat(dots)
	_waiting_words.custom_minimum_size.x = 300.0
	# Sous la phrase du haut : rien ne recouvre le corps.
	_waiting.position = Vector2(size.x * 0.5, MARGIN * 0.7 + 100.0)


func _turn(delta: float) -> void:
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	)
	if stick.length() > 0.25:
		_stage.yaw -= stick.x * 120.0 * delta
		_stage.pitch = clampf(_stage.pitch + stick.y * 70.0 * delta, -20.0, 50.0)


## Stick gauche ou ZQSD : le point passe au voisin dans la direction poussée.
func _push(delta: float) -> void:
	if gesture == DIET:
		return
	var way := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	)
	if way.length() < 0.4:
		way = Vector2.ZERO
	for pair: Array in [
		["swim_left", Vector2.LEFT],
		["swim_right", Vector2.RIGHT],
		["swim_up", Vector2.UP],
		["swim_down", Vector2.DOWN],
	]:
		if _move_key_down(pair[0]):
			way += pair[1]
	_wait -= delta
	if way == Vector2.ZERO:
		_wait = 0.0
		return
	if _wait > 0.0:
		return
	_wait = REPEAT
	nudge(way)


## Les touches de déplacement du joueur, flèches exceptées : elles règlent la taille.
func _move_key_down(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key == null or key.physical_keycode >= KEY_SPECIAL:
			continue
		if key.physical_keycode != 0 and Input.is_physical_key_pressed(key.physical_keycode):
			return true
	return false


## Déplace le point du geste en cours vers son voisin, dans cette direction d'écran.
func nudge(way: Vector2) -> void:
	var place := _neighbor(way)
	if place.is_empty():
		return
	_put(place)
	# Le cran d'après dans la même direction : le plus probable.
	var after := _neighbor(way)
	if not after.is_empty():
		prepare(_at(after))


func _neighbor(way: Vector2) -> Dictionary:
	var spots := _spots()
	var here := _placed()
	if spots.is_empty() or here == Vector2.INF:
		return {}
	var best := -1
	var closest := INF
	for i in spots.size():
		var gap: Vector2 = spots[i][0] - here
		var aligned := gap.normalized().dot(way.normalized())
		if gap.length() < 6.0 or aligned < 0.5:
			continue
		var score := gap.length() / (aligned * aligned)
		if score < closest:
			closest = score
			best = i
	return {} if best < 0 else spots[best][1]


func _put(place: Dictionary) -> void:
	try_choices(_at(place))


func _at(place: Dictionary) -> Dictionary:
	return {"mouth" if gesture == MOUTH else "eyes": place}


## [point à l'écran, place] de chaque cran des lignes du geste en cours.
func _spots() -> Array:
	var out: Array = []
	if gesture == DIET:
		return out
	for line: Dictionary in _lines:
		if not line["mouth" if gesture == MOUTH else "eyes"]:
			continue
		for i in line["positions"].size():
			var at := _screen(line["positions"][i])
			if at != Vector2.INF:
				var place := {
					"segment": line["segment"][i],
					"attach": line["attach"][i],
					"angle": line["angle"][i],
				}
				out.append([at, place])
	return out


func _screen(point: Vector3) -> Vector2:
	# Sous le corps (bouche), la trame est rentrée vers l'os : elle ne pend pas sous le museau.
	var world := _stage.on_body(point, 0.3 if gesture == MOUTH else 0.0)
	if _stage.camera.is_position_behind(world):
		return Vector2.INF
	return _stage.camera.unproject_position(world)


## Les points à l'écran de la pièce du geste en cours.
func _worn() -> PackedVector2Array:
	var out := PackedVector2Array()
	for part: Dictionary in _body.get("parts", []):
		if part["kind"] != (PART_MOUTH if gesture == MOUTH else PART_EYES):
			continue
		for point: Vector3 in part["positions"]:
			var at := _screen(point)
			# Du côté opposé, l'œil est caché par la tête.
			if at != Vector2.INF and point.x * _stage.side > -0.001:
				out.append(at)
	return out


func _placed() -> Vector2:
	var worn := _worn()
	return Vector2.INF if worn.is_empty() else worn[0]


func _show_marks() -> void:
	_marks.lines.clear()
	_marks.points = PackedVector2Array()
	if gesture == DIET or _stage.player == null or _stage.shows_build():
		return
	for line: Dictionary in _lines:
		if not line["mouth" if gesture == MOUTH else "eyes"]:
			continue
		var drawn := PackedVector2Array()
		for point: Vector3 in line["positions"]:
			var at := _screen(point)
			if at != Vector2.INF:
				drawn.append(at)
		_marks.lines.append(drawn)
	_marks.points = _worn()


func _draw_fill() -> void:
	if _held <= TAP or _holding == "":
		return
	var share := clampf(_held / HOLD, 0.0, 1.0)
	var box := Membrane.chip(Color(Membrane.AMBER, 1.0), 22.0)
	_fill.draw_style_box(box, Rect2(0.0, 0.0, maxf(_fill.size.x * share, 44.0), _fill.size.y))
	var font := _breathe.get_theme_font("font")
	var px := _breathe.get_theme_font_size("font_size")
	var base := Vector2(0.0, _fill.size.y * 0.5 + px * 0.36)
	_fill.draw_string(
		font, base, "Inspire…", HORIZONTAL_ALIGNMENT_CENTER, _fill.size.x, px, Membrane.INK
	)


func _begin(source: String) -> void:
	if _holding == "" and not _done:
		_holding = source
		_held = 0.0


func _release(source: String) -> void:
	if _holding != source:
		return
	_holding = ""
	_breathe.text = BREATHE
	_fill.queue_redraw()
	if _held > TAP:
		_breath.release()
	if _held >= TAP:
		return
	if source == "tap_e":
		select_gesture(gesture + 1)
	elif source == "pad_x":
		revert()


## Retour au corps hérité, sans sortir de l'eau.
func revert() -> void:
	try_choices(_fresh())


func _finish(chosen: Dictionary) -> void:
	var made := _compose(chosen)
	if made.is_empty() or _done:
		return
	_done = true
	_breath.finish()
	_sound.close()
	var out := chosen.duplicate(true)
	out["bytes"] = made["bytes"]
	out["recipe"] = made["recipe"]
	composed.emit(out)


func _step_size(way: int) -> void:
	if not SIZES.has(gesture):
		return
	try_choices({SIZES[gesture][0]: _sized(gesture, way)})


func _sized(which: int, way: int) -> int:
	var key: String = SIZES[which][0]
	return clampi(int(choices[key]) + way * 10, SIZES[which][1], SIZES[which][2])


# --- Commandes ---


func _input(event: InputEvent) -> void:
	if _done or not visible:
		return
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if pad != _pad and (pad or event is InputEventKey or event is InputEventMouseButton):
		if not (event is InputEventJoypadMotion and absf(event.axis_value) < 0.4):
			_pad = pad
			_show_hint()
	if _breath.opening and _is_press(event):
		_breath.abridge()
	var taken := false
	if event is InputEventKey:
		taken = _key(event)
	elif event is InputEventJoypadButton:
		taken = _button(event)
	elif event is InputEventJoypadMotion:
		# Le stick gauche glisse le point ; au régime il parcourt les boutons.
		taken = event.axis >= JOY_AXIS_RIGHT_X and event.axis <= JOY_AXIS_RIGHT_Y
		if event.axis <= JOY_AXIS_LEFT_Y:
			taken = gesture != DIET
	if taken:
		get_viewport().set_input_as_handled()


## Un appui franc, qui abrège la construction et agit quand même.
func _is_press(event: InputEvent) -> bool:
	if event is InputEventJoypadMotion:
		return absf(event.axis_value) > 0.4
	return event.is_pressed() and not event.is_echo()


func _key(event: InputEventKey) -> bool:
	var code := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var act := InputMap.has_action("creature_act") and event.is_action("creature_act", true)
	if act:
		var source := "tap_e" if code == KEY_E else "act"
		if event.pressed and not event.echo:
			_begin(source)
		elif not event.pressed:
			_release(source)
		return true
	if not event.pressed:
		return false
	match code:
		KEY_Q:
			if not event.echo:
				select_gesture(gesture - 1)
		KEY_E:
			if not event.echo:
				select_gesture(gesture + 1)
		KEY_R:
			revert()
		KEY_ESCAPE:
			_cancel()
		KEY_LEFT, KEY_RIGHT:
			if gesture == DIET:
				return false
			_step_size(-1 if code == KEY_LEFT else 1)
		_:
			return gesture != DIET and code in [KEY_W, KEY_A, KEY_S, KEY_D]
	return true


func _button(event: InputEventJoypadButton) -> bool:
	var act := InputMap.has_action("creature_act") and event.is_action("creature_act", true)
	if act:
		var source := "pad_x" if event.button_index == JOY_BUTTON_X else "act"
		if event.pressed:
			_begin(source)
		else:
			_release(source)
		return true
	if not event.pressed:
		return false
	match event.button_index:
		JOY_BUTTON_LEFT_SHOULDER:
			select_gesture(gesture - 1)
		JOY_BUTTON_RIGHT_SHOULDER:
			select_gesture(gesture + 1)
		JOY_BUTTON_B:
			_cancel()
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			if gesture == DIET:
				return false
			_step_size(-1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1)
		_:
			return false
	return true


func _gui_input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = event.pressed and _drag(event.position, 70.0)
			MOUSE_BUTTON_RIGHT:
				_turning = event.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_step_size(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_step_size(-1)
	elif event is InputEventMouseMotion:
		if _turning:
			_stage.yaw -= event.relative.x * 0.3
			_stage.pitch = clampf(_stage.pitch + event.relative.y * 0.2, -20.0, 50.0)
		elif _dragging:
			_drag(event.position, INF)
		else:
			var spot := _spot_near(event.position, 40.0)
			if spot != _aimed:
				_aimed = spot
				if not spot.is_empty():
					prepare(_at(spot))


## Pose le point sur le cran le plus proche de la souris, s'il est à moins de `reach` pixels.
func _drag(at: Vector2, reach: float) -> bool:
	var best := _spot_near(at, reach)
	if best.is_empty():
		return false
	_put(best)
	return true


func _spot_near(at: Vector2, reach: float) -> Dictionary:
	var best := {}
	for spot: Array in _spots():
		var gap: float = spot[0].distance_to(at)
		if gap < reach:
			reach = gap
			best = spot[1]
	return best


func _cancel() -> void:
	_done = true
	_sound.close()
	cancelled.emit()
