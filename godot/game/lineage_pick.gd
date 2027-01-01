extends Control
## « Nouvelle lignée » : les trois lignées de départ, chacune vivante, avec ce que sa forme
## donne d'après les règles. Une lignée déjà en cours se reprend ou se recommence ; recommencer
## passe par sa page (`lineage_page.gd`), d'où l'on peut encore revenir.

## `temper` : allure d'une nouvelle lignée (0 calme, 1 vive, 2 rude) ; ignorée à la reprise.
signal picked(id: String, resume: bool, temper: int)
signal cancelled
## Un autre écran a pris la place des cartes : ses boutons sont neufs.
signal turned

const Colony := preload("res://ui/colony.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const Lineages := preload("res://editor/lineages.gd")
const LivingCell := preload("res://editor/living_cell.gd")
const LineagePage := preload("res://game/lineage_page.gd")
const Membrane := preload("res://ui/membrane.gd")
const Traits := preload("res://editor/trait_bars.gd")
const WIDE := 500.0
const GAP := 70.0
const CELL_PX := 100.0
const AGAIN := "Recommencer"
## Après un changement d'écran, les boutons restent muets un instant (s) : le second appui d'un
## double appui tomberait sur l'écran suivant. Une image longue n'en compte que `LONGEST`.
const CALM := 0.45
const LONGEST := 0.05
## Derrière la page, les cellules, leurs repères et la nourriture du menu s'effacent en ce temps
## (s) ; l'eau et ce qui flotte au fond restent.
const HUSH := 0.25
## Les trois allures de la règle `Temper` : [mot, ce qu'elle change].
const TEMPERS := [
	["Calme", "Plus à manger, et le temps de fuir. Pour apprendre."],
	["Vive", "Le monde tel qu'il est. Chaque jour est un peu plus dur."],
	["Rude", "Moins à manger, des chasseuses tenaces. Pour qui connaît déjà."],
]
## Assez pour que chaque allure tienne sur une ligne.
const PACES_WIDE := 740.0
## Mesures montrées : [mot, clé], tirées de `cell_traits`.
const SHOWN := [
	["Vitesse", "speed"],
	["Digestion", "digestion"],
	["Réserve", "reserve"],
	["Effort", "burst"],
	["Autonomie", "autonomy"],
]

var _cards: Array[Colony] = []
var _first: Control
## Le choix de l'allure, quand il est à l'écran ; et la lignée qui l'attend.
var _paces: Colony
var _chosen := ""
var _over: Control
## La page de la lignée à laisser, quand on y est passé.
var _page: LineagePage
## Lit la partie d'une lignée.
var _read: Callable
var _calm := 0.0
## L'appui en cours a commencé dans le calme : lui seul agira, au relâchement.
var _armed := false
## Les cellules du menu, leurs noms et leurs anneaux ; et la part déjà effacée.
var _swarm: CanvasItem
var _hush := 0.0
var _leaving := false


## `held` : identifiant -> « Cellule, palier IV, Saumure » pour les lignées en cours.
## `read` : identifiant -> ce que sa partie contient, demandé à chaque ouverture de sa page.
func _init(world: Node, held: Dictionary, read: Callable) -> void:
	_read = read
	_swarm = world.get("_world")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.05, 0.06, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var all := {}
	for entry: Dictionary in Lineages.ALL:
		all[entry["id"]] = measures(world.source(), Lineages.recipe(entry["id"]), world.me)
	for i in Lineages.ALL.size():
		var entry: Dictionary = Lineages.ALL[i]
		var id: String = entry["id"]
		var card := Colony.new(WIDE)
		card.add_theme_constant_override("separation", 16)
		add_child(card)
		card.add_title(entry["name"])
		var water := Control.new()
		water.custom_minimum_size.y = 250.0
		card.add_vesicle(water, null, 120.0)
		var cell := LivingCell.new(world, i * 1.7)
		cell.radius = CELL_PX
		cell.position = Vector2(WIDE * 0.5, 125.0)
		water.add_child(cell)
		cell.show_recipe(Lineages.recipe(id))
		var words := MarginContainer.new()
		for side: String in ["left", "right", "top", "bottom"]:
			words.add_theme_constant_override("margin_" + side, 26)
		card.add_vesicle(words)
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override("separation", 6)
		words.add_child(lines)
		for pair: Array in [[entry["line"], &"Value"], [entry["play"], &"Detail"]]:
			var label := Label.new()
			label.text = pair[0]
			label.theme_type_variation = pair[1]
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.custom_minimum_size = Vector2(WIDE - 56.0, 0.0)
			lines.add_child(label)
		var bars := Traits.new(SHOWN)
		# Deux lignes réservées à la phrase : les barres s'alignent d'une carte à l'autre.
		(lines.get_child(1) as Label).custom_minimum_size.y = 58.0
		bars.custom_minimum_size.x = WIDE - 56.0
		lines.add_child(bars)
		var parts := shares(all, id)
		var percents := {}
		for key: String in parts:
			percents[key] = "%d %%" % roundi(parts[key] * 100.0)
		bars.show_shares(parts, {}, percents)
		_add_choices(card, id, held.get(id, ""), world)
		card.show()
		_cards.append(card)
	var back := Colony.new(260.0)
	back.name = "Back"
	add_child(back)
	var button := back.add_button(VesicleButton.new("Retour", &"back", 60.0))
	button.pressed.connect(_when_calm.bind(func() -> void: cancelled.emit()))
	back.show()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for card: Colony in _cards + [get_node("Back")]:
		card.steady(0.55)
		_listen(card)
	_place.call_deferred()
	_first.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_calm += minf(delta, LONGEST)
	var wanted := 1.0 if _page != null and _page.visible else 0.0
	if _hush != wanted:
		_quiet(wanted if Membrane.reduced else move_toward(_hush, wanted, delta / HUSH))
	if not _leaving:
		_place()
	elif _calm >= CALM:
		queue_free()


## Quel que soit le chemin de sortie, l'eau du menu se retrouve entière.
func _exit_tree() -> void:
	_quiet(0.0)


## Rien ne passe derrière le corps : la part `share` de ce calque est effacée. Les
## couleurs de ces couches portent déjà leur opacité (`blend_premul_alpha`) : les quatre baissent.
func _quiet(share: float) -> void:
	_hush = share
	if is_instance_valid(_swarm):
		_swarm.modulate = Color.WHITE * (1.0 - share)
		_swarm.visible = share < 1.0


## Vers le menu : il est là tout de suite, mais le second appui d'un double appui n'y presse rien.
func leave() -> void:
	_leaving = true
	_calm = 0.0
	hide()


func _input(event: InputEvent) -> void:
	if _leaving and (event.is_action("ui_accept") or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()


## Un bouton agit au relâchement : c'est le début de l'appui qui doit tomber dans le calme, au
## clavier, à la manette comme à la souris.
func _listen(where: Control) -> void:
	for button: BaseButton in where.find_children("*", "BaseButton", true, false):
		button.button_down.connect(func() -> void: _armed = _calm >= CALM)


func _when_calm(act: Callable) -> void:
	if _armed:
		_armed = false
		act.call()


static func measures(source: Object, recipe: PackedByteArray, me: Dictionary) -> Dictionary:
	var found: Dictionary = source.call("cell_traits", recipe, me.get("radius", 20.0))
	if found.is_empty():
		return found
	found["speed"] = float(found["thrust"]) / float(found["mass"])
	# Le temps de jeûne : la réserve rapportée à ce que le corps consomme.
	found["autonomy"] = float(found["reserve"]) / float(found["upkeep"])
	return found


## Chaque mesure rapportée à la meilleure des trois.
static func shares(all: Dictionary, id: String) -> Dictionary:
	var out := {}
	for pair: Array in SHOWN:
		var best := 0.0
		for other: String in all:
			best = maxf(best, float(all[other].get(pair[1], 0.0)))
		out[pair[1]] = float(all[id].get(pair[1], 0.0)) / maxf(best, 0.000001)
	return out


func _add_choices(card: Colony, id: String, held: String, world: Node) -> void:
	var words := "Choisir" if held.is_empty() else "Reprendre"
	var main := card.add_button(VesicleButton.new(words, &"resume" if held else &"seed", 70.0))
	var go := func() -> void:
		if held.is_empty():
			ask_temper(id, main)
		else:
			picked.emit(id, true, 1)
	main.pressed.connect(_when_calm.bind(go))
	if _first == null:
		_first = main
	if held.is_empty():
		return
	var note := Label.new()
	note.text = held
	note.theme_type_variation = &"Small"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.custom_minimum_size.y = 40.0
	card.add_vesicle(note)
	var over := card.add_button(VesicleButton.new(AGAIN, &"", 56.0))
	over.pressed.connect(_when_calm.bind(func() -> void: _open_page(id, over, world)))


## Avant de laisser la place d'une lignée : sa page. Rien n'est encore écrit ni déplacé ; l'ancienne
## partie est mise de côté à la première écriture de la neuve (`open_door.gd`, `start_over`).
func _open_page(id: String, from: Control, world: Node) -> void:
	_over = from
	_page = LineagePage.new(Lineages.find(id)["name"], _read.call(id), world)
	_page.left_alone.connect(_when_calm.bind(func() -> void: ask_temper(id, from)))
	_page.turned_back.connect(_when_calm.bind(_drop_page))
	_show_cards(false)
	add_child(_page)
	_listen(_page)
	_page.open()
	_turn()


func _drop_page() -> void:
	_page.queue_free()
	_page = null
	_show_cards(true)
	_over.grab_focus()
	_turn()


func _show_cards(on: bool) -> void:
	for card: Colony in _cards + [get_node("Back")]:
		card.visible = on


func _turn() -> void:
	_calm = 0.0
	_armed = false
	_place()
	turned.emit()


## Second temps d'une nouvelle lignée : à quelle allure ? `from` reprend le focus au retour.
func ask_temper(id: String, from: Control = null) -> void:
	_chosen = id
	_over = from
	_show_cards(false)
	if _page != null:
		_page.hide()
	_paces = Colony.new(PACES_WIDE)
	add_child(_paces)
	_paces.add_title("Quelle allure ?")
	var choices: Array[VesicleButton] = []
	for i in TEMPERS.size():
		var button := VesicleButton.new(TEMPERS[i][0], &"seed", 96.0)
		button.add_detail(TEMPERS[i][1])
		button.pressed.connect(_when_calm.bind(func() -> void: picked.emit(_chosen, false, i)))
		_paces.add_button(button)
		choices.append(button)
	var back := _paces.add_button(VesicleButton.new("Retour", &"back", 60.0))
	back.pressed.connect(_when_calm.bind(_drop_temper))
	_listen(_paces)
	_paces.steady(0.66)
	_paces.show()
	_turn()
	choices[1].grab_focus.call_deferred()


func _drop_temper() -> void:
	_paces.queue_free()
	_paces = null
	if _page != null:
		_page.open()
	else:
		_show_cards(true)
		if _over != null:
			_over.grab_focus()
	_turn()


func _place() -> void:
	var total := _cards.size() * WIDE + (_cards.size() - 1) * GAP
	var left := (size.x - total) * 0.5
	for i in _cards.size():
		_cards[i].reset_size()
		_cards[i].position = Vector2(left + i * (WIDE + GAP), 40.0)
	var back: Control = get_node("Back")
	back.reset_size()
	back.position = Vector2((size.x - back.size.x) * 0.5, size.y - back.size.y - 24.0)
	for step: Colony in [_page, _paces]:
		if step != null:
			step.reset_size()
			step.position = ((size - step.size) * 0.5).round()


func _unhandled_input(event: InputEvent) -> void:
	if not _leaving and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _paces != null:
			_drop_temper()
		elif _page != null:
			_drop_page()
		else:
			cancelled.emit()
