extends Control
## Le Kyste en partie : la cellule à l'abri rearrange les organites qu'elle porte. On les
## déplace, on les range en poche, on les repose ; rien ne s'achète ici. Les effets montrés
## viennent des règles (`cell_traits`), qui refusent aussi toute forme impossible.

signal applied(recipe: PackedByteArray, pocket: Array)
signal closed

const Colony := preload("res://ui/colony.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const Membrane := preload("res://ui/membrane.gd")
const Recipe := preload("res://editor/recipe.gd")
const LivingCell := preload("res://editor/living_cell.gd")
const Traits := preload("res://editor/trait_bars.gd")
const KeyHints := preload("res://ui/key_hints.gd")
const Bindings := preload("res://ui/bindings.gd")
## Pousser un organite, c'est nager : mêmes touches, celles que le joueur a réglées.
const MOVES: Array[String] = ["swim_up", "swim_left", "swim_down", "swim_right"]
## Quatre boutons d'un même bloc se nomment d'un mot.
const BLOCKS := {"Stick g.": "Stick G", "Stick d.": "Stick D", "Croix": "Croix"}
const ARROWS := ["Haut", "Gauche", "Bas", "Droite"]
## Au-delà, quatre noms ne tiennent plus dans l'aide.
const LONGEST := 10
const SIZE := Vector2(1920.0, 1080.0)
const MIDDLE := Vector2(960.0, 500.0)
const CELL_PX := 300.0
const NOSE_UP := -PI * 0.5
## Vitesse d'un organite poussé au stick, en rayons par seconde.
const PUSH := 0.55
const SHOWN := [
	["Poussée", "thrust"],
	["Digestion", "digestion"],
	["Réserve", "reserve"],
	["Effort", "burst"],
	["Masse", "mass"],
	["Entretien", "upkeep"],
]

var _source: Object
var _radius_um := 20.0
var _rim := PackedByteArray()
var _organelles: Array = []
var _pocket: Array = []
var _start: PackedByteArray
var _start_traits := {}
var _start_pocket: Array
var _outline := PackedVector2Array()
var _selected := 0
var _symmetric := true
var _dragging := false

var _cell: LivingCell
var _marks := Node2D.new()
var _list := Colony.new(400.0)
var _effects := Colony.new(460.0)
var _tools := Colony.new(0.0)
var _bars := Traits.new(SHOWN)
var _rows := VBoxContainer.new()
var _note := Label.new()
var _verdict := Label.new()
var _remove: VesicleButton
var _place: VesicleButton
var _mirror: VesicleButton
var _confirm: VesicleButton
var _wanted := Vector2.ZERO


func _init(world: Node, recipe: PackedByteArray, pocket: Array) -> void:
	_source = world.source()
	_radius_um = world.me.get("radius", 20.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var parts := Recipe.unpack(recipe)
	_rim = parts["rim"]
	_organelles = parts["organelles"]
	_pocket = pocket.duplicate(true)
	_start = recipe
	_start_pocket = pocket.duplicate(true)
	_start_traits = _source.call("cell_traits", recipe, _radius_um)
	var shade := ColorRect.new()
	shade.color = Color(0.012, 0.06, 0.07, 0.72)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Plus large que le dessin : une fenêtre plus haute ou plus large reste couverte.
	shade.size = SIZE * 2.0
	shade.position = -SIZE * 0.5
	add_child(shade)
	var shell := Node2D.new()
	shell.draw.connect(_draw_shell.bind(shell))
	add_child(shell)
	_cell = LivingCell.new(world)
	_cell.radius = CELL_PX
	_cell.effort = 0.2
	_cell.still = true
	_cell.position = MIDDLE
	add_child(_cell)
	add_child(_marks)
	_marks.draw.connect(_draw_marks)
	_build_list()
	_build_effects()
	_build_tools()
	for part: Colony in [_list, _effects, _tools]:
		add_child(part)
		part.show()


func _ready() -> void:
	size = SIZE
	for part: Colony in [_list, _effects, _tools]:
		# Assez dense pour ne jamais basculer en verre sombre : les lignes de la liste, refaites
		# à chaque geste, gardent l'encre sombre.
		part.steady(Membrane.SOLID)
	_show_cell()
	_confirm.grab_focus.call_deferred()


func _process(delta: float) -> void:
	var push := Vector2(
		Bindings.strength("swim_right") - Bindings.strength("swim_left"),
		Bindings.strength("swim_down") - Bindings.strength("swim_up")
	)
	if push.length() < 0.25:
		push = Vector2.ZERO
	if push != Vector2.ZERO and _selected < _organelles.size():
		var at := _screen_of(_selected) + push.limit_length(1.0) * PUSH * CELL_PX * delta
		_wanted += at - (_screen_of(_selected) if _wanted == Vector2.ZERO else _wanted)
		# Les recettes sont en crans entiers : on accumule jusqu'à franchir le prochain.
		if _move_to(_selected, _wanted):
			_wanted = Vector2.ZERO
	else:
		_wanted = Vector2.ZERO
	_marks.queue_redraw()
	_place_panels()


func _input(event: InputEvent) -> void:
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
	elif _pushes(event):
		# Lu dans `_process` ; la croix parcourt les boutons.
		pass
	elif _shortcut(event):
		pass
	elif event.is_action_pressed("cyst"):
		closed.emit()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


## Pousser passe avant les raccourcis, qui ont chacun leur bouton à l'écran ; jamais avant
## « valider », sans quoi on ne sortirait plus.
func _pushes(event: InputEvent) -> bool:
	if event.is_action("ui_accept"):
		return false
	return MOVES.any(func(action: String) -> bool: return Bindings.is_shown(action, event))


## Les raccourcis de cet écran ; vrai si l'appui en était un. Le bouton du Kyste, X d'origine, y
## range un organite.
func _shortcut(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventJoypadButton:
		match event.button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				_select(_selected - 1)
			JOY_BUTTON_RIGHT_SHOULDER:
				_select(_selected + 1)
			JOY_BUTTON_X:
				_take_out()
			JOY_BUTTON_Y:
				_put_back()
			_:
				return false
		return true
	if event is InputEventKey:
		match event.keycode:
			KEY_TAB:
				_select(_selected + (-1 if event.shift_pressed else 1))
			KEY_DELETE, KEY_BACKSPACE:
				_take_out()
			KEY_R:
				_put_back()
			_:
				return false
		return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = false
		if event.pressed:
			var best := CELL_PX * 0.2
			for i in _organelles.size():
				var gap: float = _screen_of(i).distance_to(event.position)
				if gap < best:
					best = gap
					_select(i)
					_dragging = true
	elif event is InputEventMouseMotion and _dragging:
		_move_to(_selected, event.position)


func _screen_of(index: int) -> Vector2:
	var item: Dictionary = _organelles[index]
	var reach: float = _rim_at(item["bearing"]) * item["depth"] / 255.0
	var at := _direction(item["bearing"]) * reach
	return MIDDLE + at.rotated(NOSE_UP) * CELL_PX


static func _direction(turns: int) -> Vector2:
	return Vector2.from_angle(TAU * turns / 256.0)


func _rim_at(bearing: int) -> float:
	if _outline.is_empty():
		return 1.0
	return _outline[posmod(bearing, 256)].length()


## Vrai si l'organite a changé de cran. Une place impossible glisse vers la voisine valide.
func _move_to(index: int, screen: Vector2) -> bool:
	var local := ((screen - MIDDLE) / CELL_PX).rotated(-NOSE_UP)
	var item: Dictionary = _organelles[index]
	var bearing := posmod(roundi(local.angle() / TAU * 256.0), 256)
	var depth := 255
	if item["kind"] != Recipe.Kind.BEATER:
		depth = clampi(roundi(local.length() / _rim_at(bearing) * 255.0), 0, 255)
	if bearing == item["bearing"] and depth == item["depth"]:
		return false
	var partner := _partner(index) if _symmetric else -1
	var inward := 0 if item["kind"] == Recipe.Kind.BEATER else 8
	for nudge: Array in [[0, 0], [0, -1], [0, -2], [2, 0], [-2, 0], [0, -4], [4, -1], [-4, -1]]:
		var made := _organelles.duplicate(true)
		var moved: Dictionary = made[index]
		var turned := posmod(bearing + nudge[0], 256)
		moved["angle"] = posmod(turned + moved["angle"] - moved["bearing"], 256)
		moved["bearing"] = turned
		moved["depth"] = clampi(depth + nudge[1] * inward, 0, 255)
		if partner >= 0:
			var other: Dictionary = made[partner]
			other["bearing"] = posmod(-turned, 256)
			other["angle"] = posmod(-int(moved["angle"]), 256)
			other["depth"] = moved["depth"]
		if _valid(made):
			_organelles = made
			_show_cell()
			return true
	_note.text = "Pas de place ici."
	return false


## Le reflet de l'autre côté de l'axe, s'il existe.
func _partner(index: int) -> int:
	var item: Dictionary = _organelles[index]
	for i in _organelles.size():
		var other: Dictionary = _organelles[i]
		if (
			i != index
			and other["kind"] == item["kind"]
			and other["size"] == item["size"]
			and posmod(other["bearing"] + item["bearing"], 256) <= 1
		):
			return i
	return -1


func _valid(organelles: Array) -> bool:
	var bytes := Recipe.pack(_rim, organelles)
	return not _source.call("cell_traits", bytes, _radius_um).is_empty()


func _take_out() -> void:
	if _selected >= _organelles.size():
		return
	var gone := [_selected]
	var partner := _partner(_selected) if _symmetric else -1
	if partner >= 0:
		gone.append(partner)
	gone.sort()
	gone.reverse()
	var made := _organelles.duplicate(true)
	for i: int in gone:
		made.remove_at(i)
	if not _valid(made):
		var kind: int = _organelles[_selected]["kind"]
		_note.text = "Il en faut au moins un : %s." % Recipe.NAMES[kind]
		return
	for i: int in gone:
		_pocket.append(_organelles[i])
	_organelles = made
	_selected = clampi(_selected, 0, _organelles.size() - 1)
	_note.text = "Rangé en poche."
	_show_cell()


## Repose le dernier organite rangé à la place valide la plus proche de l'ancienne.
func _put_back() -> void:
	if _pocket.is_empty():
		_note.text = "La poche est vide."
		return
	var item: Dictionary = _pocket[-1]
	for spread in 64:
		for side: int in [1, -1]:
			for depth: int in [item["depth"], 160, 120, 190, 80]:
				var tried := item.duplicate()
				tried["bearing"] = posmod(item["bearing"] + side * spread * 4, 256)
				tried["angle"] = posmod(item["angle"] + side * spread * 4, 256)
				if tried["kind"] != Recipe.Kind.BEATER:
					tried["depth"] = depth
				var made := _organelles.duplicate(true)
				made.append(tried)
				if _valid(made):
					_pocket.pop_back()
					_organelles = made
					_selected = _organelles.size() - 1
					_note.text = "Reposé. Pousse-le où tu veux."
					_show_cell()
					return
	_note.text = "Plus de place : écarte les autres."


func _select(index: int) -> void:
	if _organelles.is_empty():
		return
	_selected = posmod(index, _organelles.size())
	_refresh_list()


func _reset() -> void:
	_organelles = Recipe.unpack(_start)["organelles"]
	_pocket = _start_pocket.duplicate(true)
	_selected = 0
	_note.text = "Forme d'origine."
	_show_cell()


func _accept() -> void:
	var made := Recipe.pack(_rim, _organelles)
	if made == _start:
		closed.emit()
	else:
		applied.emit(made, _pocket)


func _show_cell() -> void:
	var bytes := Recipe.pack(_rim, _organelles)
	_outline = _source.call("cell_outline", bytes, 256)
	_cell.show_recipe(bytes)
	var now: Dictionary = _source.call("cell_traits", bytes, _radius_um)
	var shares := {}
	var marks := {}
	var words := {}
	for pair: Array in SHOWN:
		var key: String = pair[1]
		var before := float(_start_traits[key])
		var after := float(now[key])
		var top := maxf(before, after) * 1.25 + 0.001
		shares[key] = after / top
		marks[key] = before / top
		var change := roundi(100.0 * (after / maxf(before, 0.001) - 1.0))
		words[key] = "%+d %%" % change
	_bars.show_shares(shares, marks, words)
	_verdict.text = _balance(bytes)
	_refresh_list()


## Ce que la disposition fait à la nage, d'après la poussée des battants.
func _balance(bytes: PackedByteArray) -> String:
	var push := Vector2.ZERO
	var turn := 0.0
	for item: Dictionary in _source.call("cell_organelles", bytes):
		if item["kind"] != Recipe.Kind.BEATER:
			continue
		var force: Vector2 = -Vector2.from_angle(item["angle"]) * item["size"] * item["size"]
		push += force
		turn += item["pos"].cross(force)
	if push.length() < 0.001:
		return "Aucune poussée : elle n'avance pas."
	if absf(turn) > 0.012:
		return "Elle tirera vers la %s." % ("droite" if turn > 0.0 else "gauche")
	return "Elle nage droit."


func _build_list() -> void:
	_list.add_theme_constant_override("separation", 12)
	_list.add_title("Kyste")
	var card := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 18)
	_list.add_vesicle(card)
	_rows.add_theme_constant_override("separation", 4)
	card.add_child(_rows)


func _refresh_list() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for i in _organelles.size():
		var kind: int = _organelles[i]["kind"]
		var row := Label.new()
		var mark := "●  " if i == _selected else "○  "
		row.text = "%s%s · %s" % [mark, Recipe.NAMES[kind], Recipe.ROLES[kind]]
		row.theme_type_variation = &"Value" if i == _selected else &"Detail"
		_rows.add_child(row)
	var held := Label.new()
	var names := PackedStringArray()
	for item: Dictionary in _pocket:
		names.append(Recipe.NAMES[item["kind"]])
	held.text = "En poche : " + (", ".join(names) if not names.is_empty() else "rien")
	held.theme_type_variation = &"Small"
	held.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	held.custom_minimum_size.x = 360.0
	_rows.add_child(HSeparator.new())
	_rows.add_child(held)
	if _place != null:
		_place.disabled = _pocket.is_empty()
		_place.modulate.a = 0.45 if _pocket.is_empty() else 1.0


func _build_effects() -> void:
	_effects.add_theme_constant_override("separation", 12)
	_effects.add_title("Ce que ça change")
	var card := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		card.add_theme_constant_override("margin_" + side, 24)
	_effects.add_vesicle(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 10)
	card.add_child(lines)
	_bars.custom_minimum_size.x = 412.0
	lines.add_child(_bars)
	_verdict.theme_type_variation = &"Value"
	_note.theme_type_variation = &"Small"
	for label: Label in [_verdict, _note]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(412.0, 0.0)
		lines.add_child(label)
	lines.add_child(HSeparator.new())
	lines.add_child(KeyHints.new(_help(), 412.0))


## [ce que ça fait, touches, boutons de manette]. Un raccourci pris par la nage n'y est plus.
static func _help() -> Array:
	var keys := MOVES.map(Bindings.key_name)
	var pads := MOVES.map(Bindings.pad_name)
	var key_left := func(cap: String) -> bool: return cap not in keys
	var pad_left := func(cap: String) -> bool: return cap not in pads
	return [
		["Choisir", ["Tab"].filter(key_left), ["LB", "RB"].filter(pad_left)],
		["Pousser", [_together(keys)], [_together(pads)]],
		["Ranger", ["Suppr"].filter(key_left), ["X"].filter(pad_left)],
		["Reposer", ["R"].filter(key_left), ["Y"].filter(pad_left)],
		["Glisser", ["Souris"], []],
	]


## Les quatre sens dans un seul capuchon : « ZQSD », « Flèches », « Stick G ».
static func _together(names: Array) -> String:
	if names == ARROWS:
		return "Flèches"
	for block: String in BLOCKS:
		if names.all(func(word: String) -> bool: return word.begins_with(block)):
			return BLOCKS[block]
	if names.all(func(word: String) -> bool: return word.length() == 1):
		return "".join(names)
	var words := " ".join(names)
	return words if words.length() <= LONGEST else "Comme nager"


func _build_tools() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_tools.add_child(row)
	_remove = _tool(row, "Ranger", 170.0, _take_out)
	_place = _tool(row, "Reposer", 170.0, _put_back)
	_mirror = _tool(row, "Symétrie : oui", 240.0, _toggle_mirror)
	_tool(row, "Rétablir", 170.0, _reset)
	_confirm = _tool(row, "Sortir du Kyste", 280.0, _accept)
	_tools.focus_first(_confirm)


func _tool(row: Container, words: String, width: float, act: Callable) -> VesicleButton:
	var button := VesicleButton.new(words, &"", 66.0)
	button.custom_minimum_size.x = width
	button.pressed.connect(act)
	return _tools.add_button(button, row)


func _toggle_mirror() -> void:
	_symmetric = not _symmetric
	_mirror.text = "Symétrie : oui" if _symmetric else "Symétrie : non"


func _place_panels() -> void:
	for part: Colony in [_list, _effects, _tools]:
		part.reset_size()
	_list.position = Vector2(40.0, maxf((900.0 - _list.size.y) * 0.5, 24.0))
	_effects.position = Vector2(SIZE.x - _effects.size.x - 40.0, (940.0 - _effects.size.y) * 0.5)
	_tools.position = Vector2((SIZE.x - _tools.size.x) * 0.5, SIZE.y - _tools.size.y - 30.0)


## La coque du Kyste : des parois pâles, grenues, autour de la cellule.
func _draw_shell(on: Node2D) -> void:
	var glow := CELL_PX * 1.34
	for i in 14:
		on.draw_circle(MIDDLE, glow - i * 9.0, Color(0.75, 0.90, 0.80, 0.016), true, -1.0, true)
	for wall: Array in [[1.36, 3.0, 0.55], [1.31, 10.0, 0.14], [1.27, 1.5, 0.35]]:
		var points := PackedVector2Array()
		for i in 181:
			var a := TAU * i / 180.0
			var lumpy: float = wall[0] + 0.008 * sin(a * 11.0 + wall[1]) + 0.012 * sin(a * 3.0)
			points.append(MIDDLE + Vector2.from_angle(a) * CELL_PX * lumpy)
		on.draw_polyline(points, Color(0.86, 0.95, 0.86, wall[2]), wall[1], true)


func _draw_marks() -> void:
	for i in _organelles.size():
		var at := _screen_of(i)
		var item: Dictionary = _organelles[i]
		var reach := maxf(item["size"] / 255.0 * CELL_PX * 1.25, 26.0)
		if i == _selected:
			_marks.draw_arc(at, reach, 0.0, TAU, 56, Color(0.02, 0.10, 0.10, 0.8), 8.0, true)
			_marks.draw_arc(at, reach, 0.0, TAU, 56, Color(0.97, 0.99, 0.94), 3.5, true)
		else:
			_marks.draw_circle(at, 7.0, Color(0.97, 0.99, 0.94, 0.85), true, -1.0, true)
			_marks.draw_arc(at, 7.0, 0.0, TAU, 24, Color(0.02, 0.10, 0.10, 0.8), 2.0, true)
