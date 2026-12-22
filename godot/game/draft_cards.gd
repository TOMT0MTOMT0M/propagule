extends HBoxContainer
## Deux ou trois ébauches côte à côte : une image vivante, un gain, un coût, une touche.
## La partie continue pendant le choix ; rien ne prend le focus, on nage encore.

signal chosen(index: int)

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const Bindings := preload("res://ui/bindings.gd")
const Keycap := preload("res://ui/keycap.gd")
const CARD := Vector2(336.0, 318.0)
const CELL_PX := 64.0
const NAMES: Array[String] = ["Battants", "Cornue", "Grenier", "Braise"]
## Anneau qui désigne l'organite changé : encre cernée de clair, ni rouge ni jaune.
const RING := Color(0.05, 0.30, 0.32)
const RING_EDGE := Color(1.0, 1.0, 0.97, 0.9)
## Mesure que chaque organite améliore : clé de `cell_traits`, et ses mots.
const GAINS: Array[Array] = [
	["thrust", "Poussée"], ["digestion", "Digestion"], ["reserve", "Réserve"], ["burst", "Effort"]
]

var _body := GlassBody.new()
var _ink: ShaderMaterial
var _slots: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", 26)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	# Verre plus laiteux : on lit ces cartes en nageant.
	_body.tune({"milk": 0.62})
	_ink = Membrane.make_material(Membrane.INK_SHADER)
	_body.share_ink(_ink)
	for i in 3:
		var slot := Button.new()
		slot.custom_minimum_size = CARD
		slot.focus_mode = Control.FOCUS_NONE
		slot.pressed.connect(func() -> void: chosen.emit(i))
		slot.mouse_entered.connect(_body.set_focus.bind(slot, true))
		slot.mouse_exited.connect(_body.set_focus.bind(slot, false))
		add_child(slot)
		_body.follow(slot, 40.0, 7.0)
		slot.hide()
		_slots.append(slot)
	hide()


func offer(drafts: Array, world: Node) -> void:
	var now := {}
	var worn: Array = []
	for cell: Dictionary in world.source().call("cells"):
		if cell["id"] == world.me["id"]:
			now = _traits(world, cell["recipe"])
			worn = world.source().call("cell_organelles", cell["recipe"])
	for i in _slots.size():
		var slot := _slots[i]
		for child in slot.get_children():
			child.queue_free()
		slot.visible = i < drafts.size()
		if not slot.visible:
			continue
		var draft: Dictionary = drafts[i]
		var middle := Vector2(CARD.x * 0.5, 86.0)
		slot.add_child(world.make_preview(draft["recipe"], CELL_PX, middle))
		var made: Array = world.source().call("cell_organelles", draft["recipe"])
		_point_out(slot, _changed(worn, made, draft["kind"]), middle)
		_line(slot, NAMES[draft["kind"]], &"CardTitle", 154.0)
		var then := _traits(world, draft["recipe"])
		_line(slot, _gain(draft["kind"], now, then), &"Value", 199.0)
		_line(slot, _cost(now, then), &"Detail", 233.0)
		_keys(slot, i, 262.0)
	Membrane.ink(self, _ink)
	reset_size()
	modulate.a = 0.0
	show()
	create_tween().tween_property(self, "modulate:a", 1.0, Membrane.seconds(0.25))


## Organites du genre de l'ébauche absents ou différents sur le corps actuel.
func _changed(worn: Array, made: Array, kind: int) -> Array:
	var all := made.filter(func(o: Dictionary) -> bool: return o["kind"] == kind)
	var fresh := all.filter(
		func(o: Dictionary) -> bool:
			return not worn.any(
				func(w: Dictionary) -> bool:
					return (
						w["kind"] == kind
						and w["pos"].distance_to(o["pos"]) < 0.12
						and absf(w["size"] - o["size"]) < 0.01
					)
			)
	)
	return all if fresh.is_empty() else fresh


## L'aperçu nage vers le haut : le repère de la recette est tourné d'un quart de tour.
func _point_out(slot: Control, organelles: Array, middle: Vector2) -> void:
	var rings := Node2D.new()
	rings.draw.connect(
		func() -> void:
			for item: Dictionary in organelles:
				var at: Vector2 = middle + item["pos"].rotated(-PI * 0.5) * CELL_PX
				var reach := maxf(item["size"] * CELL_PX * 1.25, 10.0)
				rings.draw_arc(at, reach, 0.0, TAU, 40, RING_EDGE, 5.5, true)
				rings.draw_arc(at, reach, 0.0, TAU, 40, RING, 2.5, true)
	)
	slot.add_child(rings)


## Les deux façons de choisir : la touche du clavier et la croix de la manette.
func _keys(slot: Control, index: int, top: float) -> void:
	var caps: Array[Keycap] = [
		Keycap.new(&"key", Bindings.key_name("choose_%d" % (index + 1))), _pad_cap(index)
	]
	var left := (CARD.x - caps[0].width - caps[1].width - 14.0) * 0.5
	for cap in caps:
		cap.position = Vector2(left, top)
		left += cap.width + 14.0
		slot.add_child(cap)


## La croix dessinée tant qu'on n'a rien changé, sinon le nom du bouton choisi.
func _pad_cap(index: int) -> Keycap:
	var words := Bindings.pad_name("choose_%d" % (index + 1))
	if words == ["Croix gauche", "Croix haut", "Croix droite"][index]:
		return Keycap.new(&"dpad", "", index)
	return Keycap.new(&"pad", words)


func _traits(world: Node, recipe: PackedByteArray) -> Dictionary:
	return world.source().call("cell_traits", recipe, world.me["radius"])


func _gain(kind: int, now: Dictionary, then: Dictionary) -> String:
	var key: String = GAINS[kind][0]
	var more := _percent(now, then, key)
	# Au plafond de durée, une braise plus grosse garde l'autre avantage de la règle de nage.
	if kind == 3 and more <= 0:
		return "Nage plus économe"
	return "%s +%d %%" % [GAINS[kind][1], more]


func _cost(now: Dictionary, then: Dictionary) -> String:
	return (
		"Masse +%d %%, entretien +%d %%"
		% [_percent(now, then, "mass"), _percent(now, then, "upkeep")]
	)


func _percent(now: Dictionary, then: Dictionary, key: String) -> int:
	if now.is_empty() or then.is_empty() or now[key] <= 0:
		return 0
	return roundi(100.0 * (float(then[key]) / float(now[key]) - 1.0))


func _line(slot: Control, words: String, role: StringName, top: float) -> void:
	var made := Label.new()
	made.text = words
	made.theme_type_variation = role
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.position = Vector2(0.0, top)
	made.size = Vector2(CARD.x, 0.0)
	slot.add_child(made)
