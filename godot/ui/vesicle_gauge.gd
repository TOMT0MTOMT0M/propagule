extends Label
## Jauge : un mot, puis une barre plate. Le mot n'est jamais posé sur la couleur.

const Membrane := preload("res://ui/membrane.gd")
const INSET := 22.0
const SPACE := 16.0
const THICK := 8.0

var _shown := -1.0
var _tween: Tween


func _init(words := "", height := 48.0, font_size := 20) -> void:
	text = words
	custom_minimum_size.y = height
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", font_size)
	var roomy := StyleBoxEmpty.new()
	roomy.content_margin_left = INSET
	add_theme_stylebox_override("normal", roomy)


func set_value(value: float) -> void:
	if _tween != null:
		_tween.kill()
	if _shown < 0.0 or Membrane.reduced:
		_pour(value)
		return
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_pour, _shown, value, 0.25)


func _pour(value: float) -> void:
	_shown = clampf(value, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_font("font")
	var tall := get_theme_font_size("font_size")
	var wide := font.get_string_size(tr(text), HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	var start := Vector2(INSET + wide + SPACE, size.y * 0.5)
	var end := Vector2(size.x - INSET - THICK * 0.5, size.y * 0.5)
	_bar(start, end, Color(Membrane.INK, 0.26))
	if _shown > 0.0:
		_bar(start, start.lerp(end, _shown), Membrane.AMBER)


func _bar(from: Vector2, to: Vector2, ink: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = ink
	box.set_corner_radius_all(int(THICK * 0.5))
	var half := Vector2.ONE * THICK * 0.5
	draw_style_box(box, Rect2(from - half, to - from + half * 2.0))
