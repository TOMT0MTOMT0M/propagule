extends Control
## « Nouvelle lignée » : les trois lignées de départ, chacune vivante, avec ce que sa forme
## donne d'après les règles. Une lignée déjà en cours se reprend ou se recommence.

signal picked(id: String, resume: bool)
signal cancelled

const Colony := preload("res://ui/colony.gd")
const VesicleButton := preload("res://ui/vesicle_button.gd")
const VesicleLabel := preload("res://ui/vesicle_label.gd")
const Lineages := preload("res://editor/lineages.gd")
const LivingCell := preload("res://editor/living_cell.gd")
const Traits := preload("res://editor/trait_bars.gd")
const WIDE := 500.0
const GAP := 70.0
const CELL_PX := 100.0
const AGAIN := "Effacer et recommencer ?"
## Mesures montrées : [mot, clé], tirées de `cell_traits`.
const SHOWN := [
	["Vitesse", "speed"],
	["Digestion", "digestion"],
	["Réserve", "reserve"],
	["Effort", "burst"],
	["Sobriété", "thrift"],
]

var _cards: Array[Colony] = []
var _first: Control


## `held` : identifiant -> « Cellule, palier IV, Saumure » pour les lignées en cours.
func _init(world: Node, held: Dictionary) -> void:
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
		bars.custom_minimum_size.x = WIDE - 56.0
		lines.add_child(bars)
		bars.show_shares(shares(all, id))
		_add_choices(card, id, held.get(id, ""))
		card.show()
		_cards.append(card)
	var back := Colony.new(260.0)
	back.name = "Back"
	add_child(back)
	var button := back.add_button(VesicleButton.new("Retour", &"back", 60.0))
	button.pressed.connect(func() -> void: cancelled.emit())
	back.show()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for card: Colony in _cards + [get_node("Back")]:
		card.steady(0.55)
	_place.call_deferred()
	_first.grab_focus.call_deferred()


func _process(_delta: float) -> void:
	_place()


static func measures(source: Object, recipe: PackedByteArray, me: Dictionary) -> Dictionary:
	var found: Dictionary = source.call("cell_traits", recipe, me.get("radius", 20.0))
	if found.is_empty():
		return found
	found["speed"] = float(found["thrust"]) / float(found["mass"])
	found["thrift"] = 1.0 / float(found["upkeep"])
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


func _add_choices(card: Colony, id: String, held: String) -> void:
	var words := "Choisir" if held.is_empty() else "Reprendre"
	var main := card.add_button(VesicleButton.new(words, &"resume" if held else &"seed", 70.0))
	main.pressed.connect(func() -> void: picked.emit(id, not held.is_empty()))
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
	var over := card.add_button(VesicleButton.new("Recommencer", &"", 56.0))
	over.pressed.connect(
		func() -> void:
			if over.text == AGAIN:
				picked.emit(id, false)
			else:
				over.text = AGAIN
	)
	over.focus_exited.connect(func() -> void: over.text = "Recommencer")


func _place() -> void:
	var total := _cards.size() * WIDE + (_cards.size() - 1) * GAP
	var left := (size.x - total) * 0.5
	for i in _cards.size():
		_cards[i].reset_size()
		_cards[i].position = Vector2(left + i * (WIDE + GAP), 40.0)
	var back: Control = get_node("Back")
	back.reset_size()
	back.position = Vector2((size.x - back.size.x) * 0.5, size.y - back.size.y - 24.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
