extends Control
## La Trame (spec 011, décision 90) : le joueur compose le corps qui sortira de l'eau, en quatre
## temps : squelette, chair et peau, yeux et bouche, robe.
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
const Chip := preload("res://editor/trame_chip.gd")
const Breath := preload("res://editor/trame_breath.gd")
const Steps := preload("res://editor/trame_steps.gd")
const Placing := preload("res://editor/trame_placing.gd")
const RobePanel := preload("res://editor/trame_robe_panel.gd")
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
## Au dernier temps, tenir « agir » `HOLD` secondes fait sortir de l'eau ; le bouton se remplit
## après `TAP`.
const HOLD := 3.0
const TAP := 0.35
const REPEAT := 0.14
const BREATHE := "Inspirer (maintiens)"
const MARGIN := 40.0
## La phrase du haut se pose sous la frise des temps.
const CAPTION_TOP := 128.0
## Degrés par seconde de la rotation lente du dernier temps.
const SPIN := 9.0
## Le plus petit texte de l'écran : lisible sur une télévision.
const SMALL_PX := 22
## Au plus ce temps derrière le rideau à attendre les peaux.
const WARM_MS := 8000

## Faux : pas de construction à l'ouverture (essais).
var intro := true
## Vrai tant que le rideau couvre l'écran : rien ne commence.
var warming := false
## Vrai (à poser avant `add_child`) : l'écran se monte par `build`, un morceau par image.
var staged := false
var choices := {}
var gesture := DIET
## Le temps à l'écran (`Steps`).
var step := Steps.SKELETON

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
var _strip := Steps.new()
## Le temps le plus avancé déjà ouvert.
var _seen := 0
var _heading: Label
var _facts: Label
var _note: Label
var _face: VBoxContainer
var _coat := RobePanel.new()
var _replay: Button
var _back: Button
var _next: Button
## Le joueur a tourné la créature : la rotation lente s'arrête.
var _spun := false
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
	visible = false
	if staged:
		return
	for piece in _pieces():
		piece.call()
	if not _asked.is_empty():
		open(_asked[0], _asked[1])


## Monte l'écran caché, un morceau par image ; à attendre avant `open`.
func build() -> void:
	for piece in _pieces():
		await get_tree().process_frame
		piece.call()


## Les morceaux de l'écran, dans l'ordre de leur montage.
func _pieces() -> Array[Callable]:
	return [_build_base, _build_left, _build_right, _build_bottom, _build_over]


func _build_base() -> void:
	Bindings.apply()
	ShoreControls.ensure()
	_build_stage()
	add_child(_marks)


func _build_over() -> void:
	_strip.place = func(extent: Vector2) -> Vector2:
		return Vector2(roundf((size.x - extent.x) * 0.5), MARGIN * 0.5)
	_strip.picked.connect(go_to)
	add_child(_strip)
	add_child(_caption)
	_waiting_words = _label("", &"Lead")
	_waiting.add_line(_waiting_words)
	_waiting.visible = false
	add_child(_waiting)
	add_child(_sound)
	_breath = Breath.new(_stage, _sound)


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
	step = Steps.SKELETON
	gesture = DIET
	_seen = 0
	visible = true
	_show_step()
	_done = false
	_greeted = false
	_breath.to_bones(_body["recipe"], intro)


## Un corps dont la peau pousse depuis avant l'ouverture.
func adopt(recipe: PackedByteArray, body: Node3D) -> void:
	_stage.adopt(recipe, body)


## Derrière le rideau : monte d'avance ce qui sera montré, puis laisse l'écran commencer.
func warm_up() -> void:
	await _stage.warm_up(_breath, Time.get_ticks_msec() + WARM_MS)
	warming = false


## Ouvre un temps (`Steps`). La frise ne permet que ceux déjà vus ; « Continuer » mène au suivant.
func go_to(wanted: int) -> void:
	var next := clampi(wanted, Steps.SKELETON, Steps.COAT)
	if next == step:
		_strip.show_step(step, _seen)
		return
	var was := step
	step = next
	_seen = maxi(_seen, step)
	_release(_holding)
	_dragging = false
	_spun = false
	if not _done:
		if step == Steps.SKELETON:
			_breath.to_bones(_body["recipe"])
		elif step == Steps.FLESH and was < Steps.FLESH:
			_breath.to_flesh(_body["recipe"])
		else:
			_breath.to_living()
	_show_step()


## Change de geste au temps des yeux et de la bouche : 0 régime, 1 bouche, 2 yeux.
func select_gesture(index: int) -> void:
	var next := posmod(index, GESTURES.size())
	if next != gesture and not _done:
		_sound.gesture(SOUNDS[next], 0.0)
	gesture = next
	if step == Steps.FACE:
		_show_step()
	else:
		go_to(Steps.FACE)


func _show_step() -> void:
	var face := step == Steps.FACE
	_stage.view = gesture if face else DIET
	_stage.yaw = 0.0
	_stage.pitch = 0.0
	_strip.show_step(step, _seen)
	# Aux temps les plus chargés, la carte de gauche ne passe pas sous la frise.
	_state.visible = step < Steps.FACE
	_heading.text = Words.TITLES[step]
	_note.text = Words.NOTES[step]
	_note.visible = not face
	_facts.visible = step == Steps.SKELETON
	_replay.visible = step == Steps.FLESH
	_face.visible = face
	_coat.turn(step == Steps.COAT)
	for i in GESTURES.size():
		_tabs[i].set_pressed_no_signal(i == gesture)
		_pages[i].visible = i == gesture
	_back.visible = step > Steps.SKELETON
	_back.focus_neighbor_left = _back.get_path_to(_tabs[0]) if face else NodePath()
	_next.visible = step < Steps.COAT
	_breathe.visible = step == Steps.COAT
	_focus()
	_refresh()
	_grab_default.call_deferred()


## Le bouton que la manette et le clavier trouvent en arrivant sur un temps.
func _grab_default() -> void:
	if step == Steps.FACE:
		_first_of(gesture).grab_focus()
	elif step == Steps.COAT:
		_breathe.grab_focus()
	else:
		_next.grab_focus()


## Vrai quand un point se pose sur la peau.
func _placing() -> bool:
	return step == Steps.FACE and gesture != DIET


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
	Chip.refuse(button, Cloth.SHOWN)


func _fresh() -> Dictionary:
	return _rules.fresh_choices()


func _compose(wanted: Dictionary) -> Dictionary:
	return Rules.composed_body(_cell, wanted)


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
	_focus()


## Ce que le gros plan du geste doit montrer : ses lignes et la pièce portée, du côté regardé.
func _focus() -> void:
	var out := PackedVector3Array()
	var mouth := gesture == MOUTH
	for line: Dictionary in _lines:
		if line["mouth" if mouth else "eyes"]:
			out.append_array(line["positions"])
	for part: Dictionary in _body.get("parts", []):
		if part["kind"] == (PART_MOUTH if mouth else PART_EYES):
			out.append_array(part["positions"])
	_stage.focus = PackedVector3Array()
	for point in out:
		if point.x * _stage.side > -0.02:
			_stage.focus.append(point)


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
	_heading = _label("", &"Value")
	_left.add(_heading)
	_facts = _label("", &"Value")
	_left.add(_facts)
	_note = _label("", &"Small")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 430.0
	_left.add(_note)
	_replay = Chip.make("Revoir la construction", false)
	_replay.pressed.connect(func() -> void: _breath.to_flesh(_body["recipe"]))
	_left.add(_replay)
	_face = VBoxContainer.new()
	_face.add_theme_constant_override("separation", 10)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for i in GESTURES.size():
		var tab := Chip.make(GESTURES[i], true)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(select_gesture.bind(i))
		tabs.add_child(tab)
		_tabs.append(tab)
	_face.add_child(tabs)
	for i in GESTURES.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 10)
		_pages.append(page)
	for diet: int in [1, 2]:
		var button := Chip.make("", true)
		button.custom_minimum_size.y = 78.0
		button.pressed.connect(func() -> void: try_choices({"diet": diet}))
		_pages[DIET].add_child(button)
		_foresees(button, func() -> Dictionary: return {"diet": diet})
		_diets.append(button)
	_build_part(MOUTH, "mouth", "Reprendre la place héritée")
	_build_part(EYES, "eyes", "Reprendre les yeux hérités")
	for count: int in [1, 2]:
		var button := Chip.make("", true)
		button.pressed.connect(func() -> void: try_choices({"eye_pairs": count}))
		_pages[EYES].add_child(button)
		_foresees(button, func() -> Dictionary: return {"eye_pairs": count})
		_pairs.append(button)
	for page in _pages:
		_face.add_child(page)
	_left.add(_face)
	_left.add(_coat)
	_left.add(_hints)


func _build_part(which: int, key: String, back_words: String) -> void:
	var page := _pages[which]
	var place := _label("", &"Value")
	page.add_child(place)
	_place_words[which] = place
	var back := Chip.make(back_words, false)
	back.pressed.connect(func() -> void: try_choices({key: {}}))
	page.add_child(back)
	_foresees(back, func() -> Dictionary: return {key: {}})
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var less := Chip.make("−", false)
	var words := _label("", &"Value")
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := Chip.make("+", false)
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
	_back = Chip.make("Retour", false)
	_back.custom_minimum_size.x = 150.0
	_back.pressed.connect(func() -> void: go_to(step - 1))
	_keep = Chip.make("Garder le corps hérité", false)
	_keep.pressed.connect(func() -> void: _finish(_fresh()))
	_breathe = Chip.make(BREATHE, false)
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
	_next = Chip.make("Continuer", false)
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state: String in ["normal", "hover", "pressed"]:
		_next.add_theme_stylebox_override(state, goal)
	_next.pressed.connect(func() -> void: go_to(step + 1))
	for button: Button in [_back, _keep, _next, _breathe]:
		row.add_child(button)
	_bottom.add(row)
	_coat.wire(_stage, _sound, [_back, _keep, _breathe])


func _label(words: String, kind: StringName) -> Label:
	var label := Label.new()
	label.text = words
	label.theme_type_variation = kind
	label.add_theme_color_override("font_color", Membrane.INK)
	if kind == &"Small":
		label.add_theme_font_size_override("font_size", SMALL_PX)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _first_of(which: int) -> Button:
	if which == DIET:
		return _diets[int(choices["diet"]) - 1]
	return _tabs[which]


# --- Ce que l'écran dit ---


func _refresh() -> void:
	var senses := _senses_of(_body)
	var asked := _rules.price(choices)
	_cloth.show_cloth(_rules.budget(), asked, _rules.spare(asked))
	_readout.eyes = _eyes_of(_body)
	_readout.show_body(senses, _inherited, _rules.upkeep(choices))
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


## Les commandes du temps en cours, pour le périphérique en main.
func _show_hint() -> void:
	_hints.show_for(_pad, step, _placing())


func _sentence(senses: Dictionary) -> String:
	if step != Steps.FACE:
		return Words.CAPTIONS[step]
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
	if not warming:
		_clock += delta
	if not warming and not _greeted and _sound.is_ready():
		_greeted = true
		_sound.open()
	Membrane.advance(_clock, Vector2(_stage.yaw, _stage.pitch) * 4.0)
	_caption.position = Vector2(size.x * 0.5, CAPTION_TOP)
	_show_waiting(delta)
	_turn(delta)
	_push(delta)
	_show_marks()
	if step == Steps.SKELETON and _stage.player != null:
		_facts.text = Words.frame(_stage.player.plan.legs.size(), _stage.player.plan.wings.size())
	if step == Steps.COAT and not (_spun or warming or Membrane.reduced):
		_stage.yaw = wrapf(_stage.yaw + SPIN * delta, -180.0, 180.0)
	var senses := _senses_of(_body)
	var living := _placing() and not _stage.shows_build()
	_stage.show_field(senses["field"], senses["overlap"], gesture == EYES and living)
	_stage.show_reach(senses["mouth_reach"], gesture == MOUTH and living)
	_stage.look_toward(Vector3.INF if _placing() else _stage.camera.position)
	if _holding != "":
		_held += delta
		# Le remplissage écrit « Inspire… » : les mots du bouton s'effacent dessous.
		if _held > TAP:
			_breathe.text = ""
		_fill.queue_redraw()
		if _held >= HOLD:
			_holding = ""
			_breathe.text = "Inspire…"
			_finish(choices)
	if not warming:
		_breath.advance(delta, _body["recipe"])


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
	_waiting.position = Vector2(size.x * 0.5, CAPTION_TOP + 100.0)


func _turn(delta: float) -> void:
	if warming:
		return
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	)
	if stick.length() > 0.25:
		_spun = true
		_stage.yaw -= stick.x * 120.0 * delta
		_stage.pitch = clampf(_stage.pitch + stick.y * 70.0 * delta, -20.0, 50.0)


## Stick gauche ou ZQSD : le point passe au voisin dans la direction poussée.
func _push(delta: float) -> void:
	if not _placing():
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
		if Placing.move_key_down(pair[0]):
			way += pair[1]
	_wait -= delta
	if way == Vector2.ZERO:
		_wait = 0.0
		return
	if _wait > 0.0:
		return
	_wait = REPEAT
	nudge(way)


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
	return Placing.neighbor(_spots(), _placed(), way)


func _put(place: Dictionary) -> void:
	try_choices(_at(place))


func _at(place: Dictionary) -> Dictionary:
	return {"mouth" if gesture == MOUTH else "eyes": place}


## [point à l'écran, place] de chaque cran visible des lignes du geste en cours.
func _spots() -> Array:
	if not _placing():
		return []
	return Placing.spots(_stage, _lines, "mouth" if gesture == MOUTH else "eyes")


## D'où le point part : le premier de la pièce du geste, même caché.
func _placed() -> Vector2:
	var kind := PART_MOUTH if gesture == MOUTH else PART_EYES
	var worn := Placing.worn(_stage, _body.get("parts", []), kind, true)
	return Vector2.INF if worn.is_empty() else worn[0]


func _show_marks() -> void:
	_marks.lines.clear()
	_marks.points = PackedVector2Array()
	if not _placing() or _stage.player == null or _stage.shows_build():
		return
	_marks.lines = Placing.runs(_stage, _lines, "mouth" if gesture == MOUTH else "eyes")
	var kind := PART_MOUTH if gesture == MOUTH else PART_EYES
	_marks.points = Placing.worn(_stage, _body.get("parts", []), kind)


func _draw_fill() -> void:
	if _held > TAP and _holding != "":
		Steps.draw_fill(_fill, _breathe, _held / HOLD)


func _begin(source: String) -> void:
	if _holding == "" and not _done and step == Steps.COAT:
		_holding = source
		_held = 0.0


func _release(source: String) -> void:
	if source == "" or _holding != source:
		return
	_holding = ""
	_breathe.text = BREATHE
	_fill.queue_redraw()


## Retour au corps hérité, sans sortir de l'eau.
func revert() -> void:
	try_choices(_fresh())


func _finish(chosen: Dictionary) -> void:
	var made := _compose(chosen)
	if made.is_empty() or _done:
		return
	_done = true
	_sound.close()
	var out := chosen.duplicate(true)
	out["bytes"] = made["bytes"]
	out["recipe"] = made["recipe"]
	out["robe"] = _coat.robe.duplicate()
	composed.emit(out)


func _step_size(way: int) -> void:
	if not _placing():
		return
	try_choices({SIZES[gesture][0]: _sized(gesture, way)})


func _sized(which: int, way: int) -> int:
	var key: String = SIZES[which][0]
	return clampi(int(choices[key]) + way * 10, SIZES[which][1], SIZES[which][2])


# --- Commandes ---


func _input(event: InputEvent) -> void:
	if _done or not visible:
		return
	# Sous le rideau : rien ne doit atteindre un bouton qu'on ne voit pas encore.
	if warming:
		get_viewport().set_input_as_handled()
		return
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if pad != _pad and (pad or event is InputEventKey or event is InputEventMouseButton):
		if not (event is InputEventJoypadMotion and absf(event.axis_value) < 0.4):
			_pad = pad
			_show_hint()
	if _breath.opening and Steps.abridges(event):
		_breath.abridge()
	var taken := false
	if event is InputEventKey:
		taken = _key(event)
	elif event is InputEventJoypadButton:
		taken = _button(event)
	elif event is InputEventJoypadMotion:
		# Le stick gauche glisse le point ; ailleurs il parcourt les boutons.
		taken = event.axis >= JOY_AXIS_RIGHT_X and event.axis <= JOY_AXIS_RIGHT_Y
		if event.axis <= JOY_AXIS_LEFT_Y:
			taken = _placing()
	if taken:
		get_viewport().set_input_as_handled()


func _key(event: InputEventKey) -> bool:
	var code := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var act := InputMap.has_action("creature_act") and event.is_action("creature_act", true)
	if act and step == Steps.COAT:
		var source := "tap_e" if code == KEY_E else "act"
		if event.pressed and not event.echo:
			_begin(source)
		elif not event.pressed:
			_release(source)
		return true
	# Avant le dernier temps, la touche E avance ; les autres touches d'« agir » ne font rien.
	if act and code != KEY_E:
		return true
	if not event.pressed:
		return false
	var taken := true
	match code:
		KEY_Q, KEY_ESCAPE:
			if not event.echo:
				go_to(step - 1)
		KEY_E:
			if not event.echo:
				go_to(step + 1)
		KEY_TAB:
			taken = step == Steps.FACE
			if taken and not event.echo:
				select_gesture(gesture + 1)
		KEY_R:
			if step == Steps.FACE:
				revert()
		KEY_LEFT, KEY_RIGHT:
			taken = _placing()
			if taken:
				_step_size(-1 if code == KEY_LEFT else 1)
		_:
			taken = _placing() and code in [KEY_W, KEY_A, KEY_S, KEY_D]
	return taken


func _button(event: InputEventJoypadButton) -> bool:
	var act := InputMap.has_action("creature_act") and event.is_action("creature_act", true)
	if act:
		var source := "pad_x" if event.button_index == JOY_BUTTON_X else "act"
		if step == Steps.COAT:
			if event.pressed:
				_begin(source)
			else:
				_release(source)
		elif event.pressed and step == Steps.FACE:
			revert()
		return true
	if not event.pressed:
		return false
	match event.button_index:
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_B:
			go_to(step - 1)
		JOY_BUTTON_RIGHT_SHOULDER:
			go_to(step + 1)
		JOY_BUTTON_Y:
			if step != Steps.FACE:
				return false
			select_gesture(gesture + 1)
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			if not _placing():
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
				_spun = true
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
