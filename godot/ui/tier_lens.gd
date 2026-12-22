extends Control
## Lentille du palier : le chiffre au centre, la progression sur une couronne graduée,
## comme le micromètre d'un oculaire.

const Membrane := preload("res://ui/membrane.gd")
const Fonts := preload("res://ui/fonts.gd")
const TICKS := 40
const NUMERALS: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

var _tier := 0
var _growth := 0.0


func _init(side := 136.0) -> void:
	size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_state(tier: int, growth: float) -> void:
	if tier == _tier and floori(growth * TICKS) == floori(_growth * TICKS):
		return
	_tier = tier
	_growth = growth
	queue_redraw()


static func numeral(tier: int) -> String:
	return NUMERALS[clampi(tier, 0, NUMERALS.size() - 1)]


func _draw() -> void:
	var middle := size * 0.5
	var reach := size.x * 0.5 - 15.0
	for i in TICKS:
		var way := Vector2.from_angle(TAU * i / TICKS - PI * 0.5)
		var done := i < floori(_growth * TICKS)
		var length := 9.0 if i % 10 == 0 or done else 5.0
		var ink := Color(Membrane.INK, 0.95 if done else 0.38)
		draw_line(
			middle + way * (reach - length), middle + way * reach, ink, 2.6 if done else 1.6, true
		)
	var font := Fonts.face(&"CardTitle")
	var words := numeral(_tier)
	var tall := 44
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	var base := middle.y + (font.get_ascent(tall) - font.get_descent(tall)) * 0.5
	draw_string(
		font,
		Vector2(middle.x - wide * 0.5, base),
		words,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		tall,
		Membrane.INK
	)
