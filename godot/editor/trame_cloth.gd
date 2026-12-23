extends Control
## L'étoffe : un capillaire. Plein, c'est ce qui reste : il se vide quand le corps dépense. En
## ambre, la part que prendrait le choix visé ; en rouge-orangé, ce qui manquerait.

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const Settings := preload("res://ui/settings.gd")
const FONT_PX := 22
const SHOWN := 4.0

var _budget := 100
var _price := 60
var _asked := 0
var _spare := 0
## Prix du corps visé (survol, focus) ; -1 : aucun.
var _aimed := -1
var _left := 0.0
var _clock := 0.0
var _strong := Fonts.face(&"Value")
var _plain := Fonts.face(&"Small")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(560.0, 76.0)


func show_cloth(budget: int, price: int, spare: int) -> void:
	_spare = spare
	_budget = budget
	_price = price
	_asked = 0
	_aimed = -1
	_left = 0.0
	queue_redraw()


## Le corps visé coûterait `asked`.
func aim(asked: int) -> void:
	_aimed = asked
	queue_redraw()


## Le corps demandé coûtait `asked` : refusé.
func refuse(asked: int) -> void:
	_asked = asked
	_left = SHOWN
	_clock = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_clock += delta
	if _left <= 0.0:
		_asked = 0
	queue_redraw()


func _draw() -> void:
	var px := roundi(FONT_PX * float(Settings.value("text")))
	var refused := _left > 0.0
	var shake := 0.0
	if refused and not Membrane.reduced and _clock < 0.35:
		shake = sin(_clock * 55.0) * 7.0 * (1.0 - _clock / 0.35)
	var free := _budget - _price
	var words := "Étoffe : %d sur %d" % [free, _budget]
	var aside := "réserves au départ + %d %%" % _spare
	var asked := _asked if refused else _aimed
	var cost := asked - _price if asked >= 0 else 0
	if refused:
		words = "Pas assez d'étoffe : il manque %d" % (_asked - _budget)
	elif cost > 0:
		aside = "ce choix en prend %d" % cost
	elif cost < 0:
		aside = "ce choix en rend %d" % -cost
	draw_string(_strong, Vector2(shake, px), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Membrane.INK)
	draw_string(
		_plain,
		Vector2(0.0, px),
		aside,
		HORIZONTAL_ALIGNMENT_RIGHT,
		size.x,
		px,
		Color(Membrane.INK, 0.8)
	)
	var most := float(maxi(_budget, 1))
	var from := Vector2(shake, px + 30.0)
	var teal := Color(0.07, 0.40, 0.44)
	_bar(from, size.x, Color(Membrane.INK, 0.14))
	if cost > free:
		# Ce qui manque déborde de ce qui reste.
		_bar(from, size.x * minf(cost / most, 1.0), Membrane.DANGER)
	elif cost < 0:
		_bar(from, size.x * (free - cost) / most, Color(teal, 0.45))
	if free > 0:
		_bar(from, size.x * free / most, teal)
	if cost > 0 and free > 0:
		var taken := minf(cost, free) / most * size.x
		var end := from.x + size.x * free / most
		var box := Rect2(end - taken, from.y - 12.0, taken, 24.0)
		draw_style_box(Membrane.chip(Membrane.AMBER, 6.0), box)


func _bar(from: Vector2, wide: float, color: Color) -> void:
	var thick := 24.0
	draw_style_box(
		Membrane.chip(color, thick * 0.5),
		Rect2(from - Vector2(0.0, thick * 0.5), Vector2(maxf(wide, thick), thick))
	)
