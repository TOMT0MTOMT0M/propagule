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
const FramePanel := preload("res://editor/trame_frame_panel.gd")
const FacePanel := preload("res://editor/trame_face_panel.gd")
const Sound := preload("res://audio/trame/trame_sound.gd")
const THEME := preload("res://ui/membrane_theme.tres")
const DIET := FacePanel.DIET
const HEAD := FacePanel.HEAD
const MOUTH := FacePanel.MOUTH
const EYES := FacePanel.EYES
## Le son et la prise de vue (`trame_stage.gd`, `view`) de chaque geste : une tête se choisit en
## gros plan, le reste se règle en voyant le corps.
const SOUNDS: Array[StringName] = [&"diet", &"diet", &"mouth", &"eyes"]
const VIEWS: Array[int] = [0, Stage.PORTRAIT, 1, 2]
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
const APART := 8.0
## Force de l'ombre du corps hérité, par temps : sur la chair, elle ne doit pas la voiler.
const SHADOW: Array[float] = [1.0, 0.5, 0.0, 0.0]
## Les touches de déplacement, par leur place sur le clavier.
const WAYS := {KEY_W: SIDE_TOP, KEY_A: SIDE_LEFT, KEY_S: SIDE_BOTTOM, KEY_D: SIDE_RIGHT}
## La phrase du haut se pose sous la frise des temps.
const CAPTION_TOP := 128.0
## Degrés par seconde de la rotation lente du dernier temps.
const SPIN := 9.0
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
var _hints := Hints.new()
var _strip := Steps.new()
## Le temps le plus avancé déjà ouvert.
var _seen := 0
var _heading: Label
var _facts: Label
var _note: Label
var _face := FacePanel.new()
var _coat := RobePanel.new()
## Les choix des os et de la chair, par temps.
var _frames: Array = [FramePanel.new(["size", "legs"]), FramePanel.new(["brawn", "flesh"])]
var _right_title: Label
var _against: Label
var _inherited_body := {}
var _replay: Button
var _back: Button
var _next: Button
## Le joueur a tourné la créature : la rotation lente s'arrête.
var _spun := false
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
## Ce que le joueur a réglé, avant ce qu'une tête étroite en réduit : chaque pas de tête et chaque
## changement de régime en repart. Tout autre choix accepte l'état montré (`_remember`).
var _own := {}
## La tête retenue pour chaque régime : y revenir la rend.
var _heads := {}
## Vrai si l'étoffe seule réduit la bouche portée (`_ease`) : `_own` garde la grande.
var _short := false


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
	Chip.accept_with_pad()
	_build_stage()
	add_child(_marks)


func _build_over() -> void:
	_strip.place = func(extent: Vector2) -> Vector2:
		return Vector2(roundf((size.x - extent.x) * 0.5), MARGIN * 0.5)
	_strip.picked.connect(go_to)
	add_child(_strip)
	add_child(_caption)
	_waiting_words = Words.label("", &"Lead")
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
	_cell = life.get("cell", PackedByteArray())
	if _cell.is_empty():
		var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
		bridge.start_game({})
		_cell = bridge.lineage()["recipe"]
	_rules = Rules.new(life.merged({"cell": _cell}, true), site)
	_stage.set_cell(_cell)
	choices = _fresh()
	_own = choices
	_heads = {}
	_short = false
	_body = _compose(choices)
	if _body.is_empty():
		push_error("TRAME: the cell was refused")
		return
	_inherited = _senses_of(_body)
	_inherited_body = _body["capabilities"]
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


## Change de geste au temps du visage (`DIET`, `HEAD`, `MOUTH`, `EYES`). Sans crâne, pas de tête à
## choisir : on passe à la bouche.
func select_gesture(index: int) -> void:
	var next := posmod(index, FacePanel.GESTURES.size())
	if next == HEAD and not _skulled():
		next = MOUTH
	if next != gesture and not _done:
		_sound.gesture(SOUNDS[next], 0.0)
	gesture = next
	if step == Steps.FACE:
		_show_step()
	else:
		go_to(Steps.FACE)


func _show_step() -> void:
	var face := step == Steps.FACE
	_stage.view = VIEWS[gesture] if face else 0
	_stage.framed = step <= Steps.FLESH
	if _stage.framed:
		_hold_frame()
	_stage.yaw = 0.0
	_stage.pitch = 0.0
	_strip.show_step(step, _seen)
	_heading.text = Words.TITLES[step]
	_note.text = Words.NOTES[step]
	_note.visible = _note.text != ""
	_facts.visible = step == Steps.SKELETON
	_replay.visible = step == Steps.FLESH
	_face.visible = face
	for i in _frames.size():
		_frames[i].visible = step == i
	_right_title.text = "Ses sens" if step > Steps.FLESH else "Son corps"
	_coat.turn(step == Steps.COAT)
	_next.focus_neighbor_top = NodePath()
	if step < _frames.size():
		_frames[step].reach_from([_back, _keep, _next] if step == Steps.SKELETON else [_replay])
		if step == Steps.FLESH:
			for button: Button in [_back, _keep, _next]:
				button.focus_neighbor_top = button.get_path_to(_replay)
	_face.show_gesture(gesture)
	_back.visible = step > Steps.SKELETON
	_back.focus_neighbor_left = _back.get_path_to(_face.tabs[0]) if face else NodePath()
	_next.visible = step < Steps.COAT
	_breathe.visible = step == Steps.COAT
	_focus()
	_refresh()
	_grab_default.call_deferred()


## Le plus grand corps que ce temps puisse donner et l'hérité tiennent dans le cadre : la prise de
## vue ne bouge pas d'un choix à l'autre.
func _hold_frame() -> void:
	var most := choices.duplicate(true)
	for key: String in _frames[step].inherited():
		most[key] = 3
	var made := _compose(most)
	var largest: PackedByteArray = (_body if made.is_empty() else made)["recipe"]
	_stage.frame.hold([largest, _compose(_rules.fresh_choices())["recipe"]])


## Le bouton que la manette et le clavier trouvent en arrivant sur un temps.
func _grab_default() -> void:
	if step == Steps.FACE:
		_face.first_of(gesture).grab_focus()
	elif step == Steps.COAT:
		_breathe.grab_focus()
	else:
		_frames[step].first().grab_focus()


## Vrai quand un point se pose sur la peau : la bouche, ou des yeux. La première paire d'un crâne
## est dans ses orbites.
func _placing() -> bool:
	if gesture == EYES and _skulled() and int(choices["eye_pairs"]) < 2:
		return false
	return _stepping() and gesture != HEAD


## Vrai quand une tête ou une taille se règle par pas.
func _stepping() -> bool:
	return step == Steps.FACE and gesture != DIET


## Essaie ces choix ; faux s'ils sont trop chers ou refusés.
func try_choices(wanted: Dictionary) -> bool:
	if _merged(wanted) == choices:
		return true
	var given := _resolved(wanted)
	var next: Dictionary = given["choices"]
	var lost: Array[String] = given["lost"]
	var asked := _rules.price(next)
	if not _affords(asked):
		_cloth.refuse(asked)
		_face.flash_refused(wanted)
		for panel in _frames:
			panel.flash_refused(wanted)
		_sound.refuse()
		var short := asked - _rules.budget()
		_say("Trop cher : il manque %d d'étoffe. Rends un autre choix." % short)
		_show_controls()
		return false
	var made := _compose(next)
	if made.is_empty():
		# Le pont a écrit pourquoi au journal. Rien ne change, et l'écran reste utilisable.
		_sound.refuse()
		_show_controls()
		_say(Words.NOT_UNDERSTOOD)
		return false
	var said: Array[String] = []
	var turned: bool = next["diet"] != choices["diet"] and not wanted.has("head")
	if turned and int(choices["head"]) != 0 and int(next["head"]) == 0:
		said.append(Words.LOST["head"])
	for key in lost:
		# D'une tête étroite à l'autre, la même perte ne se redit pas.
		if key == "cloth":
			if not _short:
				said.append(Words.LOST[key])
		elif next[key] != choices[key]:
			said.append(Words.LOST["second_eyes" if key == "eyes" and _skulled() else key])
	_remember(wanted, next, "cloth" in lost)
	choices = next
	_body = made
	_wear()
	if step == Steps.SKELETON:
		_breath.change_bones(_body["recipe"])
	elif step == Steps.FLESH:
		_breath.change_flesh(_body["recipe"])
	_refresh()
	if not said.is_empty():
		_say("\n".join(said))
	var spent := float(_rules.price(choices) - Rules.INHERITED)
	var kind := SOUNDS[gesture] if step == Steps.FACE else SOUNDS[DIET]
	_sound.gesture(kind, clampf(spent / _rules.budget(), 0.0, 1.0))
	return true


## Fait pousser d'avance le corps que donneraient ces choix, s'ils sont abordables.
func prepare(wanted: Dictionary) -> void:
	if _done:
		return
	var next := _outcome(wanted)
	var asked := _rules.price(next)
	if asked < 0:
		return
	_cloth.aim(asked)
	if next == choices or not _rules.accepts(asked):
		return
	var made := _compose(next)
	if not made.is_empty():
		_stage.prepare(made["recipe"])


## Les choix du joueur avec ceux-là. Un pas de tête ou de régime repart de `_own` : ce que la tête
## d'avant a réduit revient. Un régime rend la tête retenue pour lui, sinon l'héritée, dans le même
## choix (`Rules.settled`).
func _merged(wanted: Dictionary) -> Dictionary:
	var next := choices.duplicate(true)
	if _browses(wanted) and wanted != {wanted.keys()[0]: choices[wanted.keys()[0]]}:
		next = _own.duplicate(true)
		next["diet"] = choices["diet"]
		if wanted.has("diet"):
			next["head"] = _heads.get(wanted["diet"], 0)
	next.merge(wanted, true)
	return Rules.settled(next, _skulled())


## Ce que ce geste donnerait vraiment : `choices`, et `lost`, ce qui a cédé. Le clic, sa préparation
## et le prix écrit sur un bouton passent tous par ici : ils ne peuvent pas se contredire.
func _resolved(wanted: Dictionary) -> Dictionary:
	var next := _merged(wanted)
	var lost: Array[String] = []
	# Avant le prix : une bouche que cette tête réduit ne se paie pas.
	if next != choices:
		lost = _fit(next)
		if _browses(wanted) and _ease(next):
			lost.erase("mouth_size")
			lost.append("cloth")
	return {"choices": next, "lost": lost}


func _outcome(wanted: Dictionary) -> Dictionary:
	return _resolved(wanted)["choices"]


## Vrai si le joueur ne fait que passer à une autre tête, ou à un autre régime.
func _browses(wanted: Dictionary) -> bool:
	return wanted.keys() in [["head"], ["diet"]]


## Vrai si l'étoffe suffit, ou si ce corps ne coûte pas plus que celui porté.
func _affords(asked: int) -> bool:
	return _rules.accepts(asked) or asked <= _rules.price(choices)


## Une bouche rendue par une tête ou un régime s'arrête à ce que l'étoffe permet (`next` est
## changé), jamais sous celle qui est portée : changer de tête ne se refuse donc jamais pour un prix.
## Vrai si elle a cédé.
func _ease(next: Dictionary) -> bool:
	var full := int(next["mouth_size"])
	var least := mini(full, int(choices["mouth_size"]))
	if least == full or _affords(_rules.price(next)):
		return false
	# `full` est trop cher ; `least` est ce qui reste quand rien de plus ne passe.
	var most := full
	while most - least > 1:
		var middle := (least + most) / 2
		next["mouth_size"] = middle
		if _affords(_rules.price(next)):
			least = middle
		else:
			most = middle
	next["mouth_size"] = least
	return true


## Met `_own`, `_heads` et `_short` à jour, juste avant que `next` remplace `choices`. `eased` :
## l'étoffe a réduit la bouche. Tant que le joueur ne règle pas la bouche, `_own` garde la grande.
func _remember(wanted: Dictionary, next: Dictionary, eased: bool) -> void:
	if _browses(wanted):
		_short = eased
	else:
		_short = _short and not wanted.has("mouth_size")
		var mouth: int = _own["mouth_size"]
		_own = next.duplicate(true)
		if _short:
			_own["mouth_size"] = mouth
		if wanted.has("diet"):
			# Un corps entier, rouvert ou rendu : l'autre régime n'a plus de tête à lui.
			_heads = {}
	_heads[next["diet"]] = next["head"]


## Ramène ces choix à ce que leur corps peut porter (`next` est changé), et dit ce qui a cédé : une
## place qu'il n'a pas, une bouche agrandie que sa tête ne montre pas.
func _fit(next: Dictionary) -> Array[String]:
	var lost := Placing.forget_lost(next, _compose)
	if int(next["mouth_size"]) > 100:
		var most := maxi(Rules.mouth_most(_compose(next)), 100)
		if int(next["mouth_size"]) > most:
			next["mouth_size"] = most
			lost.append("mouth_size")
	return lost


## Vrai si ce corps porte un crâne : sa première paire d'yeux est dans ses orbites.
func _skulled() -> bool:
	return int(_body.get("head", 0)) > 0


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
	var mouth := gesture in [HEAD, MOUTH]
	var eyes := gesture != MOUTH
	for line: Dictionary in _lines:
		if (mouth and line["mouth"]) or (eyes and line["eyes"]):
			out.append_array(line["positions"])
	for part: Dictionary in _body.get("parts", []):
		if (mouth and part["kind"] == PART_MOUTH) or (eyes and part["kind"] == PART_EYES):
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
	_left.place = func(extent: Vector2) -> Vector2: return Vector2(MARGIN, _beside(extent.y))
	add_child(_left)
	_left.add(Words.label("La Trame", &"CardTitle"))
	_heading = Words.label("", &"Value")
	_left.add(_heading)
	_facts = Words.label("", &"Value")
	_left.add(_facts)
	for panel in _frames:
		panel.wanted.connect(try_choices)
		panel.aimed.connect(prepare)
		_left.add(panel)
	_note = Words.label("", &"Small")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 430.0
	_left.add(_note)
	_replay = Chip.make("Revoir la construction", false)
	_replay.pressed.connect(func() -> void: _breath.to_flesh(_body["recipe"]))
	_left.add(_replay)
	_face.outcome = _outcome
	_face.picked.connect(select_gesture)
	_face.wanted.connect(try_choices)
	_face.aimed.connect(prepare)
	_face.stepped.connect(_take_step)
	_left.add(_face)
	_left.add(_coat)
	_left.add(_hints)


## Le haut d'une carte de côté : un peu au-dessus du milieu, entre les temps et l'étoffe tant
## qu'elle y tient.
func _beside(tall: float) -> float:
	var top := _strip.position.y + _strip.tall() + APART
	var least := _bottom.position.y - APART - tall if _bottom != null else INF
	var wanted := (size.y - tall) * 0.42
	return roundf(minf(maxf(wanted, top), least) if least >= top else wanted)


func _build_right() -> void:
	_right = Card.new(330.0, 8)
	_right.place = func(extent: Vector2) -> Vector2:
		return Vector2(size.x - extent.x - MARGIN, _beside(extent.y))
	add_child(_right)
	_right_title = Words.label("Ses sens", &"CardTitle")
	_right.add(_right_title)
	_against = Words.label(Words.AGAINST[0], &"Small")
	_right.add(_against)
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
	_frames[Steps.SKELETON].wire(_compose, _next)
	_frames[Steps.FLESH].wire(_compose, _replay)
	_replay.focus_neighbor_bottom = _replay.get_path_to(_next)


# --- Ce que l'écran dit ---


func _refresh() -> void:
	var senses := _senses_of(_body)
	var asked := _rules.price(choices)
	_cloth.show_cloth(_rules.budget(), asked, _rules.spare(asked))
	_readout.eyes = _eyes_of(_body)
	if step <= Steps.FLESH:
		_readout.show_frame(_body["capabilities"], _inherited_body, _rules.upkeep(choices))
	else:
		_readout.show_body(senses, _compared(), _rules.upkeep(choices))
	_against.text = Words.AGAINST[int(step == Steps.FACE and gesture == HEAD)]
	_stage.shadow.wanted = SHADOW[step] if _reshaped() else 0.0
	_show_controls()
	_say(_sentence(senses))
	_foresee()


## Les sens auxquels ceux du corps montré se comparent. Dans l'onglet « Tête », ceux du même corps
## sous la tête héritée : sinon l'effet du régime semblerait venir d'elle.
func _compared() -> Dictionary:
	if step != Steps.FACE or gesture != HEAD:
		return _inherited
	var made := _compose(_outcome({"head": 0}))
	return _inherited if made.is_empty() else _senses_of(made)


## Les corps à un clic de celui-ci au temps de la chair : leur peau se calcule au calme.
func _foresee() -> void:
	var out: Array[PackedByteArray] = []
	if step == Steps.FLESH:
		for key: String in _frames[step].inherited():
			for code in 4:
				var next := choices.duplicate(true)
				next[key] = code
				if next == choices or not _rules.accepts(_rules.price(next)):
					continue
				var made := _compose(next)
				if not made.is_empty():
					out.append(made["recipe"])
	_stage.foreseen = out


func _show_controls() -> void:
	_face.show_choices(_rules, choices, _skulled(), _heir_eyes, Rules.mouth_most(_body))
	if step < _frames.size():
		_frames[step].show_choices(_rules, choices)
	_show_hint()


## Vrai si les os ou la chair ne sont plus ceux de la lignée.
func _reshaped() -> bool:
	return FramePanel.ROWS.keys().any(func(key: String) -> bool: return int(choices[key]) % 2 != 0)


func _with(key: String, value: Variant) -> Dictionary:
	return _merged({key: value})


## Les commandes du temps en cours, pour le périphérique en main.
func _show_hint() -> void:
	var stepped := ""
	if _stepping():
		stepped = "tête" if gesture == HEAD else "taille"
	var tabs := "régime, tête, bouche, yeux" if _skulled() else "régime, bouche, yeux"
	_hints.show_for(_pad, step, _placing(), stepped, tabs)


func _sentence(senses: Dictionary) -> String:
	if step == Steps.FLESH:
		return Words.body(_body["capabilities"], _inherited_body, _rules.upkeep(choices))
	if step != Steps.FACE:
		return Words.CAPTIONS[step]
	if gesture == DIET:
		return Words.diet(int(choices["diet"]))
	if gesture == HEAD:
		return Words.HEAD
	if gesture == MOUTH:
		return Words.mouth(senses, _inherited)
	return Words.eyes(senses, _eyes_of(_body), _placing())


func _say(words: String) -> void:
	if words == _said:
		return
	_said = words
	_caption.clear()
	var label := Words.label(Words.folded(words), &"Lead")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	var living := _stepping() and not _stage.shows_build()
	_stage.show_field(senses["field"], senses["overlap"], gesture == EYES and living)
	_stage.show_reach(senses["mouth_reach"], gesture == MOUTH and living)
	_stage.look_toward(Vector3.INF if _stepping() else _stage.camera.position)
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
	var calm := _stage.is_settled() or _breath.opening or step <= Steps.FLESH
	_waited = 0.0 if calm else _waited + delta
	_waiting.visible = _waited > 0.12
	if not _waiting.visible:
		return
	var dots := 3 if Membrane.reduced else 1 + int(_waited * 3.0) % 3
	_waiting_words.text = "La peau se referme " + "·".repeat(dots)
	_waiting_words.custom_minimum_size.x = 300.0
	# Sous la phrase du haut : rien ne recouvre le corps.
	_waiting.position = Vector2(
		size.x * 0.5, CAPTION_TOP + 100.0 + 36.0 * Words.folded(_said).count("\n")
	)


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


## Les pièces qui glissent : toutes, sauf la paire d'yeux d'un crâne, que le pont désigne.
func _sliding() -> Array:
	return _body.get("parts", []).filter(
		func(part: Dictionary) -> bool: return not part.get("orbit", false)
	)


## D'où le point part : le premier de la pièce du geste, même caché.
func _placed() -> Vector2:
	var kind := PART_MOUTH if gesture == MOUTH else PART_EYES
	var worn := Placing.worn(_stage, _sliding(), kind, true)
	return Vector2.INF if worn.is_empty() else worn[0]


func _show_marks() -> void:
	_marks.lines.clear()
	_marks.points = PackedVector2Array()
	if not _placing() or _stage.player == null or _stage.shows_build():
		return
	_marks.lines = Placing.runs(_stage, _lines, "mouth" if gesture == MOUTH else "eyes")
	var kind := PART_MOUTH if gesture == MOUTH else PART_EYES
	_marks.points = Placing.worn(_stage, _sliding(), kind)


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


## Rend l'hérité du temps en cours ; les choix des autres temps restent.
func revert() -> void:
	if step == Steps.COAT:
		_coat.try_robe(RobePanel.Robe.clean(null))
		return
	var wanted := {}
	if step < _frames.size():
		wanted = _frames[step].inherited()
	else:
		wanted = _fresh()
		for panel in _frames:
			for key: String in panel.inherited():
				wanted.erase(key)
	try_choices(wanted)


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


## Un pas de tête ou de taille, selon le geste ; au bout d'un réglage, il le dit.
func _take_step(way: int) -> void:
	if not _stepping():
		return
	var wanted := _face.step_of(gesture, way)
	var key: String = wanted.keys()[0]
	if gesture != HEAD and int(wanted[key]) == int(choices[key]):
		_say(Words.SIZE_ENDS[int(way > 0)])
		return
	try_choices(wanted)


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
			if not event.echo:
				revert()
		KEY_LEFT, KEY_RIGHT:
			taken = _stepping()
			if taken:
				_take_step(-1 if code == KEY_LEFT else 1)
		_:
			taken = WAYS.has(code)
			if taken and not _placing():
				_move_focus(WAYS[code])
	return taken


## ZQSD parcourt les lignes et leurs valeurs, comme les flèches et la croix.
func _move_focus(side: Side) -> void:
	var at := get_viewport().gui_get_focus_owner()
	var next: Control = at.find_valid_focus_neighbor(side) if at != null else null
	if next != null:
		next.grab_focus()
	elif at == null:
		_grab_default()


func _button(event: InputEventJoypadButton) -> bool:
	var act := InputMap.has_action("creature_act") and event.is_action("creature_act", true)
	if act:
		var source := "pad_x" if event.button_index == JOY_BUTTON_X else "act"
		if step == Steps.COAT:
			if event.pressed:
				_begin(source)
			else:
				var brief := _holding == source and _held < TAP
				_release(source)
				if brief:
					revert()
		elif event.pressed:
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
			if not _stepping():
				return false
			_take_step(-1 if event.button_index == JOY_BUTTON_DPAD_LEFT else 1)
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
					_take_step(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_take_step(-1)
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
