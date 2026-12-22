extends Control
## Une mesure : nom, valeur, barre. Un repère garde la valeur d'avant le geste en cours.

const Membrane := preload("res://ui/membrane.gd")
const INSET := 24.0
const THICK := 8.0

var _name := ""
var _value := ""
var _level := 0.0
var _shown := 0.0
var _before := 0.0


func _init(words: String) -> void:
	_name = words
	custom_minimum_size.y = 78.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_value(value: String, level: float) -> void:
	_value = value
	_level = clampf(level, 0.0, 1.0)
	queue_redraw()


## À la fin d'un geste, la valeur du moment devient le nouveau repère.
func settle() -> void:
	_before = _level
	queue_redraw()


func _process(delta: float) -> void:
	if not is_equal_approx(_shown, _level):
		_shown = _level if Membrane.reduced else lerpf(_shown, _level, 1.0 - exp(-14.0 * delta))
		queue_redraw()


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var width := size.x - INSET * 2.0
	draw_string(font, Vector2(INSET, 33), _name, HORIZONTAL_ALIGNMENT_LEFT, width, 20, Membrane.INK)
	var value_at := Vector2(INSET, 34)
	draw_string(font, value_at, _value, HORIZONTAL_ALIGNMENT_RIGHT, width, 24, Membrane.INK)
	_bar(width, Color(Membrane.INK, 0.24))
	if _shown > 0.01:
		_bar(width * _shown, Membrane.AMBER)
	if absf(_before - _level) > 0.01:
		var x := INSET + width * _before
		draw_line(Vector2(x, 45), Vector2(x, 63), Membrane.INK, 3.0, true)


func _bar(length: float, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(THICK * 0.5))
	draw_style_box(box, Rect2(INSET, 50.0, maxf(length, THICK), THICK))
