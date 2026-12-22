extends HBoxContainer
## Deux ou trois ébauches côte à côte : une image vivante, un gain, un coût, une touche.
## La partie continue pendant le choix ; rien ne prend le focus, on nage encore.

signal chosen(index: int)

const Membrane := preload("res://ui/membrane.gd")
const GlassBody := preload("res://ui/glass_body.gd")
const CARD := Vector2(336.0, 318.0)
const CELL_PX := 64.0
const NAMES: Array[String] = ["Battants", "Cornue", "Grenier", "Braise"]
const PAD: Array[String] = ["◄", "▲", "►"]
## Mesure que chaque organite améliore : clé de `cell_traits`, et ses mots.
const GAINS: Array[Array] = [
	["thrust", "Poussée"], ["digestion", "Digestion"], ["reserve", "Réserve"], ["burst", "Effort"]
]

var _body := GlassBody.new()
var _ink: ShaderMaterial
var _bold := FontVariation.new()
var _slots: Array[Button] = []


func _init() -> void:
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = 0.35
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
	for cell: Dictionary in world.source().call("cells"):
		if cell["id"] == world.me["id"]:
			now = _traits(world, cell["recipe"])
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
		_line(slot, NAMES[draft["kind"]], 31, 156.0)
		var then := _traits(world, draft["recipe"])
		_line(slot, _gain(draft["kind"], now, then), 24, 197.0)
		_line(slot, _cost(now, then), 20, 230.0)
		_line(slot, "%d   %s" % [i + 1, PAD[i]], 23, 264.0)
	Membrane.ink(self, _ink)
	reset_size()
	modulate.a = 0.0
	show()
	create_tween().tween_property(self, "modulate:a", 1.0, Membrane.seconds(0.25))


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


func _line(slot: Control, words: String, tall: int, top: float) -> void:
	var made := Label.new()
	made.text = words
	made.add_theme_font_size_override("font_size", tall)
	made.add_theme_font_override("font", _bold)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.position = Vector2(0.0, top)
	made.size = Vector2(CARD.x, 0.0)
	slot.add_child(made)
