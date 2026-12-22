extends Control
## L'étoffe : un capillaire. L'ambre est dépensé par le corps, le clair reste ; un choix refusé
## montre en rouge-orangé ce qu'il aurait demandé de plus.

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const Settings := preload("res://ui/settings.gd")
const FONT_PX := 22
const SHOWN := 4.0

var _budget := 100
var _price := 60
var _asked := 0
var _spare := 0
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
	_left = 0.0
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
	var words := "Étoffe : il reste %d %%" % (_budget - _price)
	if refused:
		words = "Pas assez d'étoffe : il manque %d %%" % (_asked - _budget)
	draw_string(_strong, Vector2(shake, px), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Membrane.INK)
	draw_string(
		_plain,
		Vector2(0.0, px),
		"sur %d %% · réserves au départ + %d %%" % [_budget, _spare],
		HORIZONTAL_ALIGNMENT_RIGHT,
		size.x,
		px,
		Color(Membrane.INK, 0.75)
	)
	var most := float(maxi(maxi(_budget, _asked), 1))
	var from := Vector2(shake, px + 30.0)
	_bar(from, size.x * _budget / most, Color(Membrane.INK, 0.14))
	if refused:
		_bar(from, size.x * _asked / most, Membrane.DANGER)
	_bar(from, size.x * _price / most, Color(0.07, 0.40, 0.44))
	var limit := from + Vector2(size.x * _budget / most, 0.0)
	draw_line(limit - Vector2(0, 18), limit + Vector2(0, 18), Membrane.INK, 3.0, true)


func _bar(from: Vector2, wide: float, color: Color) -> void:
	var thick := 24.0
	draw_style_box(
		Membrane.chip(color, thick * 0.5),
		Rect2(from - Vector2(0.0, thick * 0.5), Vector2(maxf(wide, thick), thick))
	)
