extends Control
## Ligne d'eau : le trajet prévu en nageant tout droit, et un écart brusque de chaque côté.
## Vue réduite, avant vers le haut.

const Membrane := preload("res://ui/membrane.gd")
const SCALE := 21.0

var _straight := PackedVector2Array()
var _turns: Array[PackedVector2Array] = []
var _words := ""


func _init() -> void:
	custom_minimum_size.y = 236.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_forecast(forecast: Dictionary, words: String) -> void:
	_words = words
	_straight = _placed(forecast["path"])
	_turns = [_placed(forecast["turn_paths"][0]), _placed(forecast["turn_paths"][1])]
	queue_redraw()


func _placed(path: PackedVector2Array) -> PackedVector2Array:
	var start := Vector2(size.x * 0.5, 172.0)
	var frame := Rect2(16.0, 14.0, size.x - 32.0, 178.0)
	var points := PackedVector2Array()
	for point in path:
		var at := start + point.rotated(-PI * 0.5) * SCALE
		if not frame.has_point(at):
			break
		points.append(at)
	return points


func _draw() -> void:
	for turn in _turns:
		if turn.size() > 1:
			draw_polyline(turn, Color(Membrane.INK, 0.55), 2.5, true)
	if _straight.size() > 1:
		draw_polyline(_straight, Membrane.INK, 6.5, true)
		draw_polyline(_straight, Membrane.AMBER, 4.0, true)
		draw_circle(_straight[-1], 5.5, Membrane.INK, true, -1.0, true)
	draw_circle(Vector2(size.x * 0.5, 172.0), 11.0, Membrane.INK, false, 2.5, true)
	var font := get_theme_font("font", "Label")
	var at := Vector2(16.0, 218.0)
	draw_string(font, at, _words, HORIZONTAL_ALIGNMENT_CENTER, size.x - 32.0, 20, Membrane.INK)
