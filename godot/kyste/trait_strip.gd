extends Control
## Aptitudes données par les organites : un pictogramme et une petite barre chacune.

const Membrane := preload("res://ui/membrane.gd")
const Pictogram := preload("res://ui/pictogram.gd")
const KINDS: Array[StringName] = [&"retort", &"garner", &"taster", &"creel"]
const WORDS: Array[String] = ["Digestion", "Réserve", "Flair", "Prise"]
const SIDE := 32.0

var _levels := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


func _init() -> void:
	custom_minimum_size.y = 104.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind in KINDS:
		var mark := Pictogram.new(kind, SIDE)
		mark.size = Vector2(SIDE, SIDE)
		add_child(mark)
	resized.connect(_layout)


func show_levels(levels: PackedFloat32Array) -> void:
	_levels = levels
	queue_redraw()


func _layout() -> void:
	for i in KINDS.size():
		get_child(i).position = Vector2(_middle(i) - SIDE * 0.5, 14.0)


func _middle(i: int) -> float:
	return 16.0 + (size.x - 32.0) * (i + 0.5) / KINDS.size()


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	for i in KINDS.size():
		var left := _middle(i) - 34.0
		draw_rect(Rect2(left, 54.0, 68.0, 6.0), Color(Membrane.INK, 0.24))
		var full := 68.0 * clampf(_levels[i], 0.0, 1.0)
		draw_rect(Rect2(left, 54.0, full, 6.0), Membrane.AMBER)
		var at := Vector2(left - 12.0, 84.0)
		draw_string(font, at, WORDS[i], HORIZONTAL_ALIGNMENT_CENTER, 92.0, 17, Membrane.INK)
