extends Node2D
## Touche ou bouton dessiné en petit capuchon. Un `Node2D` : l'encre adaptative du verre ne
## s'y applique pas, il reste lisible sur tout fond. Origine en haut à gauche.

const Fonts := preload("res://ui/fonts.gd")
const HIGH := 36.0
const FONT_PX := 20
const CAP := Color(0.11, 0.14, 0.13, 0.92)
const EDGE := Color(0.95, 0.97, 0.94, 0.85)
const DIM := Color(0.95, 0.97, 0.94, 0.30)
## Bras de la croix directionnelle, dans l'ordre des ébauches : gauche, haut, droite.
const ARMS: Array[Vector2] = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT]

var width := HIGH

var _kind: StringName
var _words: String
var _arm := 0
var _box := StyleBoxFlat.new()
var _font := Fonts.face(&"Value")


## `kind` : `key` (clavier), `pad` (bouton rond de manette) ou `dpad` (`arm` de `ARMS`).
func _init(kind: StringName, words := "", arm := 0) -> void:
	_kind = kind
	_words = words
	_arm = arm
	_box.bg_color = CAP
	_box.border_color = EDGE
	_box.set_border_width_all(2)
	_box.border_width_bottom = 4 if kind == &"key" else 2
	_box.set_corner_radius_all(int(HIGH * 0.5) if kind == &"pad" else 8)
	_box.anti_aliasing = true
	if kind == &"key":
		width = maxf(HIGH, _text_width() + 20.0)


func _draw() -> void:
	draw_style_box(_box, Rect2(0.0, 0.0, width, HIGH))
	if _kind == &"dpad":
		var middle := Vector2(width, HIGH) * 0.5
		for i in 4:
			var way := Vector2.from_angle(PI + i * PI * 0.5)
			var tone := EDGE if way.is_equal_approx(ARMS[_arm]) else DIM
			var side := way.orthogonal() * 4.0
			var arm := [way * 4.0 + side, way * 13.0 + side, way * 13.0 - side, way * 4.0 - side]
			draw_colored_polygon(
				PackedVector2Array(arm.map(func(p: Vector2) -> Vector2: return middle + p)), tone
			)
		return
	var at := Vector2((width - _text_width()) * 0.5, HIGH * 0.5 + FONT_PX * 0.36)
	draw_string(_font, at, _words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX, EDGE)


func _text_width() -> float:
	return _font.get_string_size(_words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_PX).x
